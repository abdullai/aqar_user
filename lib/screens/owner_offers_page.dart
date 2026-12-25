import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:aqar_user/core/platform/viewport_scroll_policy.dart';
import 'package:flutter/services.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../core/branding/branding_logo_image.dart';
import '../core/input/input_normalizers.dart';
import '../core/marketing/listing_request_marketing_price.dart';
import '../core/listing/offer_identity_tag.dart';
import '../core/tax/real_estate_tax_engine.dart';
import '../core/profile/publisher_identity_prefs.dart';
import '../core/utils/app_money.dart';
import '../core/utils/compound_display_name.dart';
import '../core/utils/geo_helper.dart';
import '../core/utils/date_helper.dart';
import '../core/utils/chat_display_initials.dart';
import '../core/workflow/listing_workflow_copy.dart';
import '../core/workflow/listing_workflow_stage.dart';
import '../core/workflow/listing_workflow_ui_context.dart';
import '../core/haptics/app_haptics.dart';
import '../core/notifications/in_app_notification_sound.dart';
import '../core/notifications/hub_workflow_sound.dart';
import '../core/listing/listing_media_hydration.dart';
import '../services/chat_peer_service.dart';
import '../services/marketing_flow_service.dart';
import '../services/marketing_workflow_automation_service.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/app_refresh_blocking_overlay.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/listing/request_summary_table.dart';
import '../widgets/listing_pricing_breakdown.dart';
import '../widgets/listing_media_preview.dart';
import '../widgets/listing_workflow_progress_strip.dart';
import '../widgets/user_presence_strip.dart';
import '../core/presence/presence_display_prefs.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// مراجعة عروض المسوقين وقبول عرض واحد عبر `accept_listing_offer`.
class OwnerOffersPage extends StatefulWidget {
  final String requestId;
  final String lang;

  /// عند فتح الصفحة من BottomSheet في «صفحتي».
  final bool embeddedInSheet;

  /// بعد قبول عرض بنجاح (إغلاق الورقة وتحريك تبويب التعاقد في الواجهة الأم).
  final VoidCallback? onOfferAccepted;

  /// لحظة النقر على موافق: تخفي زر العروض تحت البطاقة قبل عودة الخادم.
  final void Function(String offerId, String marketerId)? onMarketerChosen;

  /// فشل القبول بعد التحديث المحلي.
  final VoidCallback? onMarketerChoiceFailed;

  /// بعد رفض عرض. `true` عندما عاد الطلب إلى انتظار عروض المسوقين.
  final void Function(bool returnedToWaiting)? onOfferDeclined;

  /// صف الطلب الظاهر حالياً في «صفحتي» حتى تُفتح النافذة دون انتظار.
  final Map<String, dynamic>? seedRequest;

  /// عروض معروفة محلياً تُرسم فوراً ثم يُحدّثها الجلب في الخلفية.
  final List<Map<String, dynamic>>? seedOffers;

  const OwnerOffersPage({
    super.key,
    required this.requestId,
    this.lang = 'ar',
    this.embeddedInSheet = false,
    this.onOfferAccepted,
    this.onMarketerChosen,
    this.onMarketerChoiceFailed,
    this.onOfferDeclined,
    this.seedRequest,
    this.seedOffers,
  });

  @override
  State<OwnerOffersPage> createState() => _OwnerOffersPageState();
}

class _OwnerOffersPageState extends State<OwnerOffersPage> {
  final _svc = MarketingFlowService(Supabase.instance.client);

  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  Map<String, dynamic>? _request;
  Map<String, dynamic>? _linkedProperty;
  List<Map<String, dynamic>> _offers = const [];
  Map<String, ({double avg, int count})> _ratingByMarketerId = const {};
  String? _busyOfferId;
  bool _acceptInFlight = false;
  String _ownerName = '';
  final Set<String> _openOfferIds = <String>{};
  final Set<String> _hiddenOfferIds = <String>{};

  bool get _isAr => widget.lang.toLowerCase() != 'en';

  @override
  void initState() {
    super.initState();
    final seed = widget.seedOffers;
    if (seed != null && seed.isNotEmpty) {
      _offers = seed
          .map((e) => Map<String, dynamic>.from(e))
          .where(_offerStaysVisible)
          .toList();
      _loading = false;
    }
    final seedRequest = widget.seedRequest;
    if (seedRequest != null) {
      _request = Map<String, dynamic>.from(seedRequest);
    }
    _reload(initial: _offers.isEmpty);
  }

  bool _offerStaysVisible(Map<String, dynamic> o) {
    final id = (o['id'] ?? '').toString();
    if (id.isNotEmpty && _hiddenOfferIds.contains(id)) return false;
    final st = (o['status'] ?? '').toString().toLowerCase().trim();
    return !const {'declined', 'rejected', 'owner_declined'}.contains(st);
  }

  bool _requestPublished(Map<String, dynamic> req) {
    final stage =
        (req['workflow_stage'] ?? req['status'] ?? '').toString().toLowerCase();
    return stage == 'published' || stage == 'reserved' || stage == 'live';
  }

  DateTime? _selectionDeadlineOf(Map<String, dynamic> req) {
    for (final key in const [
      'permit_deadline_at',
      'permits_due_at',
      'marketer_response_deadline_at',
    ]) {
      final parsed = DateTime.tryParse('${req[key] ?? ''}');
      if (parsed != null) return parsed.toLocal();
    }
    final signed = DateTime.tryParse('${req['contract_signed_at'] ?? ''}');
    if (signed != null) return signed.toLocal().add(const Duration(hours: 72));
    final selected =
        (req['selected_offer_id'] ?? req['selected_marketer_id'] ?? '')
            .toString()
            .trim();
    if (selected.isEmpty) return null;
    final base = DateTime.tryParse(
      '${req['marketer_selected_at'] ?? req['contract_started_at'] ?? ''}',
    );
    return base?.toLocal().add(const Duration(hours: 72));
  }

  String _reopenCycleKey(Map<String, dynamic> req) {
    final marketer = (req['selected_marketer_id'] ?? '').toString().trim();
    final offer = (req['selected_offer_id'] ?? '').toString().trim();
    final at = (req['marketer_selected_at'] ?? req['contract_started_at'] ?? '')
        .toString()
        .trim();
    return '$marketer|$offer|$at';
  }

  bool _payloadAckMatches(Map<String, dynamic> req, String cycle) {
    final raw = req['payload_json'] ?? req['payload'];
    Map<String, dynamic> payload = const {};
    if (raw is Map) {
      payload = Map<String, dynamic>.from(raw);
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return (payload['offers_reopen_ack_cycle'] ?? '').toString().trim() ==
        cycle;
  }

  bool _ownerChoseMarketer(Map<String, dynamic> req) {
    final offer = (req['selected_offer_id'] ?? '').toString().trim();
    final marketer = (req['selected_marketer_id'] ?? '').toString().trim();
    final owner = (req['owner_id'] ?? '').toString().trim();
    if (offer.isEmpty || marketer.isEmpty) return false;
    if (owner.isNotEmpty && marketer == owner) return false;
    return true;
  }

  Future<bool> _gateLateOffersReopen(Map<String, dynamic> req) async {
    final fresh = await _svc.ownerListingRequestSnapshot(widget.requestId) ??
        req;
    if (_requestPublished(fresh)) {
      if (mounted) {
        AppNotice.offer(
          context,
          SnackBar(
            content: Text(
              _isAr
                  ? 'الإعلان منشور في الرئيسية، ولا تُفتح العروض بعد النشر.'
                  : 'The listing is on Home, so offers stay closed.',
            ),
          ),
        );
      }
      return false;
    }
    if (!_ownerChoseMarketer(fresh)) return true;
    final deadline = _selectionDeadlineOf(fresh);
    // أثناء المرحلة المتقدمة تُفتح القائمة فوراً، وأزرار الموافقة تختفي من البطاقات الأخرى.
    if (deadline == null || DateTime.now().isBefore(deadline)) {
      return true;
    }
    final cycle = _reopenCycleKey(fresh);
    final prefs = await SharedPreferences.getInstance();
    final prefKey = 'aqar_offers_reopen_ack_${widget.requestId}';
    if (_payloadAckMatches(fresh, cycle) || prefs.getString(prefKey) == cycle) {
      return true;
    }
    final ownerId = (fresh['owner_id'] ?? '').toString().trim();
    final marketerId = (fresh['selected_marketer_id'] ?? '').toString().trim();
    var ownerName = '';
    var marketerName = '';
    try {
      ownerName =
          await _svc.displayNameForUserId(ownerId, preferArabic: _isAr);
    } catch (_) {}
    try {
      marketerName =
          await _svc.displayNameForUserId(marketerId, preferArabic: _isAr);
    } catch (_) {}
    if (ownerName.trim().isEmpty) {
      ownerName = _isAr ? 'المعلن' : 'the advertiser';
    }
    if (marketerName.trim().isEmpty) {
      marketerName = _isAr ? 'المسوق المختار' : 'the selected marketer';
    }
    if (!mounted) return false;
    final accepted = await _showLateReopenPledge(
      advertiserName: ownerName,
      marketerName: marketerName,
    );
    if (!accepted) return false;
    await prefs.setString(prefKey, cycle);
    try {
      await _svc.recordOffersReopenAck(
        requestId: widget.requestId,
        cycleKey: cycle,
      );
    } catch (_) {}
    return true;
  }

  Future<bool> _showLateReopenPledge({
    required String advertiserName,
    required String marketerName,
  }) async {
    var accepted = false;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            _isAr ? 'إقرار انتهاء مهلة التصريح' : 'Permit-window acknowledgment',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isAr
                      ? 'أنا $advertiserName، صاحب هذا الطلب. أقر أن مهلة 72 ساعة الممنوحة للمسوق $marketerName قد انقضت كاملة، دون استخراج التصريح ودون نشر الإعلان في الرئيسية، ودون اتخاذ إجراء خلال هذه المهلة.\n\n'
                          'أتعهد بأن أي ترخيص إعلان صدر، أو يصدر، من الجهة المختصة يبقى مسؤوليتي ومسؤولية المسوق، وأتواصل معه لإلغائه إن لزم قبل اختيار مسوق آخر.\n\n'
                          'أخلي مسؤولية منصة عقار، ومالكها، ومن في حكمه، من أي مطالبة أو ضرر أو تأخير أو نزاع ينشأ عن انتهاء المهلة، أو عن عدم النشر، أو عن اختيار مسوق آخر. ويُحفظ هذا الإقرار لدى الإدارة، ولا يُطلب مرة أخرى في هذه المهلة. ويُطلب من جديد فقط إذا تكررت المهلة مع مسوق مختار آخر.'
                      : 'I, $advertiserName, own this request. I acknowledge that the full 72 hours given to $marketerName have passed, with no permit issued, no publication on Home, and no action taken during that window.\n\n'
                          'Any advertising permit already issued, or later issued, by the competent authority remains my responsibility and the marketer\'s. I will contact them to cancel it if needed before choosing another marketer.\n\n'
                          'I release the Aqar platform, its owner, and anyone in that position from any claim, loss, delay, or dispute arising from the ended window, the lack of publication, or choosing another marketer. This acknowledgment is kept for administration and is not asked again for this window. It is asked again only if the same window occurs with another selected marketer.',
                  style: const TextStyle(height: 1.45, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: accepted,
                  onChanged: (value) =>
                      setLocal(() => accepted = value ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    _isAr
                        ? 'أقر وأتعهد بذلك، وأخلي مسؤولية المنصة.'
                        : 'I acknowledge this and release the platform.',
                    style: const TextStyle(fontSize: 13, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_isAr ? 'رجوع' : 'Back'),
            ),
            FilledButton(
              onPressed: accepted ? () => Navigator.pop(ctx, true) : null,
              child: Text(_isAr ? 'متابعة العروض' : 'Continue to offers'),
            ),
          ],
        ),
      ),
    );
    return ok == true && accepted;
  }

  bool _isOfflineError(String? err) {
    if (err == null || err.isEmpty) return false;
    final e = err.toLowerCase();
    return e.contains('socketexception') ||
        e.contains('failed host lookup') ||
        e.contains('connection reset') ||
        e.contains('connection refused') ||
        e.contains('network is unreachable') ||
        e.contains('timed out') ||
        e.contains('timeout') ||
        e.contains('clientexception') ||
        e.contains('handshake') ||
        e.contains('xmlhttprequest') ||
        e.contains('fetch') ||
        e.contains('offline');
  }

  Future<void> _reload({bool initial = false}) async {
    if (initial) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() {
        _refreshing = true;
        _error = null;
      });
    }

    Future<void> work() async {
      try {
        final req = await _svc.ownerListingRequestSnapshot(widget.requestId);
        if (initial && req != null) {
          final allowed = await _gateLateOffersReopen(req);
          if (!allowed) {
            if (mounted) Navigator.of(context).maybePop();
            return;
          }
        }
        final list = await _svc.ownerOffersEnriched(
          widget.requestId,
          preferArabicNames: _isAr,
        );
        final orderedOffers = [
          for (final row in list)
            if (_offerStaysVisible(row)) Map<String, dynamic>.from(row),
        ]..sort((a, b) {
            final aAt = DateTime.tryParse('${a['created_at'] ?? ''}');
            final bAt = DateTime.tryParse('${b['created_at'] ?? ''}');
            if (aAt == null) return bAt == null ? 0 : 1;
            if (bAt == null) return -1;
            return aAt.compareTo(bAt);
          });
        final prop =
            await _svc.linkedPropertyForListingRequest(widget.requestId);

        final mids = orderedOffers
            .map((e) => (e['marketer_id'] ?? '').toString().trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();
        final ratings = mids.isEmpty
            ? const <String, ({double avg, int count})>{}
            : await ChatPeerService.fetchRatingSummariesForUserIds(
                Supabase.instance.client,
                mids,
              );

        final uid = Supabase.instance.client.auth.currentUser?.id;
        if (uid != null && req != null) {
          final ownerId = (req['owner_id'] ?? '').toString().trim();
          if (ownerId.isNotEmpty && ownerId == uid) {
            unawaited(_svc.recordOwnerViewedListingOffers(widget.requestId));
          }
        }

        var ownerName = '';
        final ownerId = (req?['owner_id'] ?? '').toString().trim();
        if (ownerId.isNotEmpty) {
          try {
            ownerName = await _svc.displayNameForUserId(
              ownerId,
              preferArabic: _isAr,
            );
          } catch (_) {}
        }

        if (!mounted) return;
        setState(() {
          _request = req;
          _linkedProperty = prop;
          _offers = orderedOffers;
          _ratingByMarketerId = ratings;
          _ownerName = ownerName;
          _loading = false;
          _refreshing = false;
          _error = null;
        });
      } catch (e) {
        if (!mounted) return;
        final hadData = _offers.isNotEmpty || _request != null;
        setState(() {
          _loading = false;
          _refreshing = false;
          if (!hadData) {
            _error = e.toString();
          }
        });
        if (hadData && mounted) {
          final offline = _isOfflineError(e.toString());
          final t = AppLocalizations.of(context)!;
          AppNotice.offer(context, 
            SnackBar(
              content: Text(
                offline
                    ? t.noInternetConnectionTitle
                    : ListingWorkflowCopy.rpcFailedFriendly(_isAr, e),
              ),
            ),
          );
        }
      }
    }

    if (!initial && _offers.isEmpty && mounted) {
      await AppRefreshBlockingOverlay.run(
        context,
        isAr: _isAr,
        task: work,
      );
    } else {
      await work();
    }
  }

  ListingWorkflowUiContext? get _ctx => _request == null
      ? null
      : ListingWorkflowUiContext.fromListingRequest(_request!);

  String get _selectedOfferId =>
      (_request?['selected_offer_id'] ?? '').toString().trim();

  /// يمنع قبول عرض آخر إذا كان النظام قد ثبّت عرضًا (حتى قبل اكتمال التحديث).
  bool _anotherOfferWasSelected(String thisOfferId) {
    final sel = _selectedOfferId;
    if (sel.isEmpty) return false;
    return sel != thisOfferId;
  }

  bool _canOwnerDecide(Map<String, dynamic> o) {
    if (_requestBannedUnderReview) return false;
    final st = (o['status'] ?? '').toString().toLowerCase();
    if (const {'submitted', 'pending', ''}.contains(st)) return true;
    return (st == 'owner_rejected' || st == 'owner_accepted') &&
        _mayActAfterDeadline &&
        !_isAcceptedWinner(o);
  }

  /// المصدر الأساسي: `listing_requests.selected_offer_id`؛ ثم حالات الـ enum الفائزة.
  bool _isAcceptedWinner(Map<String, dynamic> o) {
    final id = (o['id'] ?? '').toString();
    final st = (o['status'] ?? '').toString().toLowerCase();
    final sel = _selectedOfferId;
    if (sel.isNotEmpty) return id == sel;
    return st == 'owner_accepted' || st == 'selected';
  }

  bool get _officiallyPublished {
    final st = (_request?['workflow_stage'] ?? _request?['status'] ?? '')
        .toString()
        .toLowerCase();
    return st == 'published' || st == 'reserved' || st == 'live';
  }

  /// مرحلة التصريح مع مسوّق مختار، والمهلة لم تنقضِ بعد.
  bool get _permitChoiceStillOpen {
    if (_officiallyPublished || _selectedOfferId.isEmpty) return false;
    final stage = _ctx?.stage;
    const advanced = {
      ListingWorkflowStage.marketerSelected,
      ListingWorkflowStage.contractPending,
      ListingWorkflowStage.contractSent,
      ListingWorkflowStage.contractReturned,
      ListingWorkflowStage.contractSigned,
      ListingWorkflowStage.permitPending,
      ListingWorkflowStage.permitIssued,
    };
    if (stage == null || !advanced.contains(stage)) return false;
    return !_deadlinePassed;
  }

  bool get _choiceClosedForOthers {
    if (_officiallyPublished || _selectedOfferId.isEmpty) return false;
    if (_mayActAfterDeadline) return false;
    return true;
  }

  bool _canTapAccept(Map<String, dynamic> o) {
    if (_acceptInFlight || _officiallyPublished) return false;
    if (_isAcceptedWinner(o)) return false;
    if (!_canOwnerDecide(o)) return false;
    if (_choiceClosedForOthers &&
        _anotherOfferWasSelected((o['id'] ?? '').toString())) {
      return false;
    }
    return true;
  }

  bool _canDeclineOffer(Map<String, dynamic> o) {
    if (_acceptInFlight || _officiallyPublished) return false;
    if (_isAcceptedWinner(o)) return false;
    if (!_canOwnerDecide(o)) return false;
    if (_choiceClosedForOthers || _permitChoiceStillOpen) return false;
    return true;
  }

  double? _asCoord(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse('$raw');
  }

  DateTime? get _selectionDeadline {
    final r = _request;
    if (r == null) return null;
    for (final k in const [
      'permit_deadline_at',
      'permits_due_at',
    ]) {
      final d = DateTime.tryParse('${r[k] ?? ''}');
      if (d != null) return d.toLocal();
    }
    final signed = DateTime.tryParse('${r['contract_signed_at'] ?? ''}');
    if (signed != null) {
      return signed.toLocal().add(const Duration(hours: 72));
    }
    if (_selectedOfferId.isNotEmpty) {
      final selectedAt = DateTime.tryParse(
        '${r['marketer_selected_at'] ?? r['updated_at'] ?? ''}',
      );
      if (selectedAt != null) {
        return selectedAt.toLocal().add(const Duration(hours: 72));
      }
    }
    return null;
  }

  bool _canNudgeMarketer(Map<String, dynamic> o) {
    if (!_canOwnerDecide(o)) return false;
    if (_deadlinePassed) return true;
    final created = DateTime.tryParse('${o['created_at']}')?.toLocal();
    if (created == null) return false;
    return DateTime.now().difference(created) >= const Duration(hours: 24);
  }

  Future<void> _returnLateRequestToMarket() async {
    final requestId = widget.requestId.trim();
    if (requestId.isEmpty) return;
    final ok = await _confirmLegalAcknowledgement(
      titleAr: 'إعادة إلى السوق العقاري',
      titleEn: 'Return to the market',
      bodyAr:
          'إذا استخرج المسوق ترخيص إعلان من الجهة المختصة فالتواصل معه لإلغائه واجب عليك. التأخير لا يلغي الترخيص تلقائياً، ويُحفظ إقرارك لدى الإدارة.',
      bodyEn:
          'If the marketer already obtained an advertising permit, you must contact them to cancel it. Being late does not revoke that permit. Your acknowledgment is kept for administration.',
      confirmAr: 'إعادة للسوق',
      confirmEn: 'Return to market',
    );
    if (!ok || !mounted) return;
    final res = await MarketingWorkflowAutomationService(
      Supabase.instance.client,
    ).returnRequestToMarket(
      requestId: requestId,
      allowSameMarketer: true,
      legalAcknowledged: true,
    );
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(
        content: Text(
          res['ok'] == true
              ? (_isAr
                  ? 'أُعيد الطلب إلى السوق، والإقرار محفوظ.'
                  : 'The request returned to the market and the acknowledgment was saved.')
              : ListingWorkflowCopy.rpcFailedFriendly(_isAr, res['error']),
        ),
      ),
    );
    if (res['ok'] == true) await _reload();
  }

  Future<void> _nudgeMarketer(Map<String, dynamic> o) async {
    final id = (o['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    try {
      await _svc.ownerNudgeOfferMarketer(id);
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr ? 'تم إرسال التنبيه إلى المسوق.' : 'The reminder was sent.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr
                ? 'يظهر التنبيه بعد 24 ساعة أو بعد انقضاء المهلة.'
                : 'The reminder appears after 24 hours or when the window ends.',
          ),
        ),
      );
    }
  }

  bool get _deadlinePassed {
    final d = _selectionDeadline;
    if (d == null) return false;
    return DateTime.now().isAfter(d);
  }

  bool get _mayActAfterDeadline =>
      _selectedOfferId.isNotEmpty &&
      !_officiallyPublished &&
      (_deadlinePassed || _ctx?.stage == ListingWorkflowStage.inactive72h);

  String _distanceLine(Map<String, dynamic> o) {
    final bits = <String>[];
    final km = _distanceKm(o);
    if (km != null) {
      bits.add(
        km < 1
            ? (_isAr ? 'أقل من 1 كم' : 'Under 1 km')
            : (_isAr
                ? '${km.toStringAsFixed(1)} كم'
                : '${km.toStringAsFixed(1)} km'),
      );
    }
    for (final key in const [
      '_marketer_region',
      '_marketer_city',
      '_marketer_district',
    ]) {
      final v = (o[key] ?? '').toString().trim();
      if (v.isNotEmpty && !bits.contains(v)) bits.add(v);
    }
    return bits.join(' • ');
  }

  double? _distanceKm(Map<String, dynamic> o) {
    final oLat = _asCoord(_request?['lat']);
    final oLng = _asCoord(_request?['lng']);
    final mLat = _asCoord(o['_marketer_lat']);
    final mLng = _asCoord(o['_marketer_lng']);
    if (oLat == null || oLng == null || mLat == null || mLng == null) {
      return null;
    }
    final km = GeoHelper.distanceKm(
      lat1: oLat,
      lon1: oLng,
      lat2: mLat,
      lon2: mLng,
    );
    return km.isFinite ? km : null;
  }

  Future<bool> _confirmLegalAcknowledgement({
    required String titleAr,
    required String titleEn,
    required String bodyAr,
    required String bodyEn,
    required String confirmAr,
    required String confirmEn,
  }) async {
    var legalAcknowledged = false;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(_isAr ? titleAr : titleEn),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_isAr ? bodyAr : bodyEn),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: legalAcknowledged,
                onChanged: (value) => setLocal(
                  () => legalAcknowledged = value ?? false,
                ),
                title: Text(
                  _isAr
                      ? 'أقر بالتواصل مع المسوق لإلغاء ترخيص الإعلان إن كان قد استخرجه من الجهة المختصة، ويُحفظ هذا الإقرار لدى الإدارة.'
                      : 'I acknowledge I will contact the marketer to cancel an advertising permit if one was issued, and this acknowledgment is kept for administration.',
                  style: const TextStyle(fontSize: 12, height: 1.3),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed:
                  legalAcknowledged ? () => Navigator.pop(ctx, true) : null,
              child: Text(_isAr ? confirmAr : confirmEn),
            ),
          ],
        ),
      ),
    );
    return ok == true && legalAcknowledged;
  }

  Future<void> _grantExclusiveChance(Map<String, dynamic> o) async {
    final reqId = widget.requestId.trim();
    if (reqId.isEmpty) return;
    final ok = await _confirmLegalAcknowledgement(
      titleAr: 'إتاحة فرصة',
      titleEn: 'Grant another chance',
      bodyAr:
          'تُعاد له فرصة ثانية ويظهر الطلب في عروضه. إن كان قد استخرج ترخيص إعلان من الجهة المختصة فتواصل معه لإلغائه قبل المتابعة، ويُحفظ إقرارك لدى الإدارة.',
      bodyEn:
          'He gets a second chance and the request returns to his offers. If he already obtained an advertising permit, contact him to cancel it first. Your acknowledgment is kept for administration.',
      confirmAr: 'إتاحة الفرصة',
      confirmEn: 'Grant chance',
    );
    if (!ok || !mounted) return;
    final res = await MarketingWorkflowAutomationService(
      Supabase.instance.client,
    ).grantExclusiveChance(
      requestId: reqId,
      legalAcknowledged: true,
    );
    if (!mounted) return;
    if (res['ok'] == true) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr
                ? 'أُعيد الطلب للسوق — معادة لهذا المسوّق فقط.'
                : 'Returned to market — exclusive to this marketer.',
          ),
        ),
      );
      widget.onOfferAccepted?.call();
      if (widget.embeddedInSheet) Navigator.of(context).pop();
    } else {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            ListingWorkflowCopy.rpcFailedFriendly(_isAr, res['error']),
          ),
        ),
      );
    }
  }

  Future<void> _excludeSelectedMarketer(Map<String, dynamic> o) async {
    final reqId = widget.requestId.trim();
    if (reqId.isEmpty) return;
    final ok = await _confirmLegalAcknowledgement(
      titleAr: 'استبعاد المسوّق',
      titleEn: 'Exclude marketer',
      bodyAr:
          'يظهر له أن الطلب تجاوز الوقت النظامي ولا يستطيع فتحه أو تقديم عرض، ما لم تمنحه فرصة لاحقاً. إن كان قد استخرج ترخيص إعلان فتواصل معه لإلغائه.',
      bodyEn:
          'He will see that the request passed the regulatory time and cannot open it or submit an offer unless you later grant a chance. If an advertising permit was issued, contact him to cancel it.',
      confirmAr: 'استبعاد',
      confirmEn: 'Exclude',
    );
    if (!ok || !mounted) return;
    final res = await MarketingWorkflowAutomationService(
      Supabase.instance.client,
    ).returnRequestToMarket(
      requestId: reqId,
      allowSameMarketer: false,
      legalAcknowledged: true,
    );
    if (!mounted) return;
    if (res['ok'] == true) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr
                ? 'تم الاستبعاد. الطلب لم يعد يظهر لهذا المسوّق.'
                : 'Excluded. The request no longer appears for this marketer.',
          ),
        ),
      );
      widget.onOfferAccepted?.call();
      if (widget.embeddedInSheet) Navigator.of(context).pop();
    } else {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            ListingWorkflowCopy.rpcFailedFriendly(_isAr, res['error']),
          ),
        ),
      );
    }
  }

  int get _distinctMarketerDeclines {
    final r = _request;
    if (r == null) return 0;
    final v = r['owner_distinct_marketer_declines'];
    if (v is num) return v.toInt().clamp(0, 99);
    return int.tryParse('$v') ?? 0;
  }

  bool get _requestBannedUnderReview {
    final r = _request;
    if (r == null) return false;
    final b = r['banned_under_review'];
    if (b == true) return true;
    if ('$b'.toLowerCase() == 'true') return true;
    return _distinctMarketerDeclines >= 3;
  }

  Widget _buildDeclineCapBanner(ColorScheme cs) {
    if (_request == null) return const SizedBox.shrink();
    if (_distinctMarketerDeclines >= 3 || _requestBannedUnderReview) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: cs.errorContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.block, color: cs.error, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ListingWorkflowCopy.ownerOfferDeclineLimitReached(_isAr),
                    style: TextStyle(
                      color: cs.onErrorContainer,
                      fontWeight: FontWeight.w800,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_distinctMarketerDeclines > 0) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: cs.secondaryContainer.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(appGlyph(Icons.warning_amber_rounded),
                    color: cs.secondary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ListingWorkflowCopy.ownerOfferDeclineCounter(
                      _isAr,
                      _distinctMarketerDeclines,
                      3,
                    ),
                    style: TextStyle(
                      color: cs.onSecondaryContainer,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> _accept(Map<String, dynamic> o) async {
    final id = (o['id'] ?? '').toString();
    if (id.isEmpty || !_canTapAccept(o)) return;
    final marketerId = (o['marketer_id'] ?? '').toString();

    setState(() {
      _busyOfferId = id;
      _acceptInFlight = true;
      _request = {
        ...?_request,
        'selected_offer_id': id,
        if (marketerId.trim().isNotEmpty)
          'selected_marketer_id': marketerId.trim(),
      };
    });
    widget.onMarketerChosen?.call(id, marketerId);
    try {
      AppHaptics.medium();
      await _svc.acceptListingOfferById(id);
      try {
        await _svc.markSelectionWindow(requestId: widget.requestId);
      } catch (_) {}
      if (!mounted) return;
      playHubWorkflowSound(HubWorkflowSoundKind.contractSuccess);
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(content: Text(ListingWorkflowCopy.snackOfferAccepted(_isAr))),
      );
      await _reload();
      if (!mounted) return;
      if (widget.embeddedInSheet) {
        Navigator.of(context).pop();
      }
      widget.onOfferAccepted?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final req = Map<String, dynamic>.from(_request ?? {});
        req.remove('selected_offer_id');
        req.remove('selected_marketer_id');
        _request = req;
      });
      widget.onMarketerChoiceFailed?.call();
      AppNotice.offer(context, 
        SnackBar(
            content: Text(ListingWorkflowCopy.rpcFailedFriendly(_isAr, e))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busyOfferId = null;
          _acceptInFlight = false;
        });
      }
    }
  }

  Future<void> _decline(Map<String, dynamic> o) async {
    final id = (o['id'] ?? '').toString();
    if (id.isEmpty || _acceptInFlight) return;

    final reasonCtl = TextEditingController();
    final allowRetryHolder = <bool>[false];
    final reasonErrorHolder = <String?>[null];
    final ok = await showAppDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text(
                ListingWorkflowCopy.t(_isAr, 'غير موافق', 'Decline'),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isAr
                          ? 'لن يُعتمد هذا العرض. أدخل سبب الرفض ليظهر للمسوّق.'
                          : 'This offer will be declined. Enter a reason so the marketer can see it.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      value: allowRetryHolder[0],
                      onChanged: (v) => setLocal(() => allowRetryHolder[0] = v),
                      title: Text(
                        _isAr
                            ? 'هل ترغب في إتاحة الفرصة للمسوق لرؤية إعلانك وإتمام صفقة أخرى؟'
                            : 'Allow this marketer to see your listing and submit another offer?',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          height: 1.35,
                        ),
                      ),
                      subtitle: Text(
                        _isAr
                            ? 'عند التفعيل: يُسجَّل الاعتذار ويُسمح بإعادة الظهور في «السوق العقاري» لهذا المسوّق عندما ينطبق ذلك على الطلب.'
                            : 'When enabled: softer decline and retry visibility for this marketer when allowed on the request.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AqarTextField(
                      controller: reasonCtl,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        labelText:
                            ListingWorkflowCopy.declineReasonLabel(_isAr),
                        hintText: _isAr
                            ? 'يظهر هذا السبب للمسوّق'
                            : 'Shown to the marketer',
                        errorText: reasonErrorHolder[0],
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ListingWorkflowCopy.t(_isAr, 'إلغاء', 'Cancel')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  ),
                  onPressed: () {
                    final t = reasonCtl.text.trim();
                    if (t.length < 3) {
                      setLocal(() {
                        reasonErrorHolder[0] =
                            ListingWorkflowCopy.declineReasonRequired(_isAr);
                      });
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: Text(ListingWorkflowCopy.btnDeclineOffer(_isAr)),
                ),
              ],
            );
          },
        );
      },
    );
    final reasonText = reasonCtl.text.trim();
    reasonCtl.dispose();
    if (ok != true || !mounted || reasonText.length < 3) return;

    final allowMarketerRetry = allowRetryHolder[0];
    final marketerId = (o['marketer_id'] ?? '').toString().trim();
    setState(() {
      _busyOfferId = id;
      _hiddenOfferIds.add(id);
      _offers = [
        for (final row in _offers)
          if ((row['id'] ?? '').toString() != id) row,
      ];
    });
    AppHaptics.medium();
    playInAppNotificationChime(kind: 'success');
    try {
      await _svc.ownerDeclineOffer(
        offerId: id,
        requestId: widget.requestId,
        ownerReason: reasonText,
        declineKind: allowMarketerRetry ? 'apology' : 'reject',
      );
      final returned = await _svc.settleOwnerDeclineVisibility(
        requestId: widget.requestId,
        marketerId: marketerId,
        allowRetry: allowMarketerRetry,
      );
      if (!mounted) return;
      final message = returned
          ? (allowMarketerRetry
              ? (_isAr
                  ? 'عاد الطلب للسوق: لهذا المسوق ولمن لم يقدّم عرضاً.'
                  : 'Back on the market for this marketer and for marketers who have not offered.')
              : (_isAr
                  ? 'عاد الطلب للسوق لمن لم يقدّم عرضاً، واختفى عن هذا المسوق.'
                  : 'Back on the market for marketers who have not offered. Hidden from this marketer.'))
          : (_isAr
              ? 'بقي في قائمة العروض.'
              : 'It stays in the offers list.');
      AppNotice.offer(
        context,
        SnackBar(content: Text(message)),
      );
      widget.onOfferDeclined?.call(returned);
      if (returned && widget.embeddedInSheet) {
        Navigator.of(context).pop();
        return;
      }
      await _reload();
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
            content: Text(ListingWorkflowCopy.rpcFailedFriendly(_isAr, e))),
      );
      await _reload();
    } finally {
      if (mounted) setState(() => _busyOfferId = null);
    }
  }

  String? _fmtDt(dynamic v) {
    if (v == null) return null;
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return null;
    return DateHelper.fmtCivilDateTime(dt.toLocal(), isAr: _isAr);
  }

  String? _fmtDateOnly(dynamic v) {
    if (v == null) return null;
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return null;
    return DateHelper.fmtCivilDate(dt.toLocal(), isAr: _isAr);
  }

  String? _fmtTimeOnly(dynamic v) {
    if (v == null) return null;
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return null;
    return DateHelper.fmtClock(dt.toLocal(), withSeconds: true);
  }

  static const Color _brandTeal = Color(0xFF0F766E);

  double get _propertyBasePriceSar {
    final r = _request;
    if (r == null) return 0;
    return effectivePropertyPriceSarForMarketingFee(r, _linkedProperty);
  }

  /// أرقام لاتينية دائماً في عروض المسوقين (ويب/تطبيق).
  String _fmtNumericUi(String s) => normalizeAsciiDigits(s);

  String _fmtMoney(num n) {
    final f = NumberFormat('#,##0', 'en');
    return _fmtNumericUi(f.format(n));
  }

  String _fmtDeedDate(dynamic raw) {
    if (raw == null) return '';
    final s = raw.toString().trim();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s);
    if (dt != null) {
      return DateHelper.fmtCivilDate(dt.toLocal(), isAr: _isAr);
    }
    return normalizeAsciiDigits(s);
  }

  String _pickDeedNumber() {
    final p = (_linkedProperty?['deed_number'] ?? '').toString().trim();
    if (p.isNotEmpty) return normalizeAsciiDigits(p);
    final req = _request;
    if (req == null) return '';
    for (final key in const ['deed_number', 'preview_deed_number']) {
      final v = (req[key] ?? '').toString().trim();
      if (v.isNotEmpty) return normalizeAsciiDigits(v);
    }
    final payload = req['payload_json'] ?? req['payload'];
    if (payload is Map) {
      final v = (payload['deed_number'] ?? '').toString().trim();
      if (v.isNotEmpty) return normalizeAsciiDigits(v);
    }
    return '';
  }

  String _pickDeedDate() {
    final p = _fmtDeedDate(_linkedProperty?['deed_date']);
    if (p.isNotEmpty) return p;
    final req = _request;
    if (req == null) return '';
    for (final key in const ['deed_date', 'preview_deed_date']) {
      final v = _fmtDeedDate(req[key]);
      if (v.isNotEmpty) return v;
    }
    final payload = req['payload_json'] ?? req['payload'];
    if (payload is Map) {
      final v = _fmtDeedDate(payload['deed_date']);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  String _accountTypeHuman(Map<String, dynamic> o) {
    final mt = (o['marketer_type'] ?? '').toString().trim();
    if (mt.isNotEmpty) return mt;
    final at =
        (o['_marketer_account_type'] ?? '').toString().trim().toLowerCase();
    if (_isAr) {
      switch (at) {
        case 'marketer':
        case 'mediator':
          return 'مسوّق عقاري فرد';
        case 'office':
          return 'مكتب عقاري';
        case 'company':
        case 'establishment':
          return 'شركة / مؤسسة عقارية';
        case 'org':
        case 'organization':
          return 'جهة عقارية';
        default:
          if (at.isNotEmpty) return at;
          return 'مسوّق عقاري';
      }
    }
    switch (at) {
      case 'marketer':
      case 'mediator':
        return 'Individual marketer';
      case 'office':
        return 'Real estate office';
      case 'company':
      case 'establishment':
        return 'Company / establishment';
      case 'org':
      case 'organization':
        return 'Real estate organization';
      default:
        if (at.isNotEmpty) return at;
        return 'Marketer';
    }
  }

  Object? _listingField(String key) {
    for (final src in [_linkedProperty, _request]) {
      if (src == null) continue;
      final direct = src[key];
      if (direct != null && direct.toString().trim().isNotEmpty) return direct;
      for (final bagKey in const ['payload_json', 'payload', 'details']) {
        final bag = src[bagKey];
        if (bag is Map && bag[key] != null && bag[key].toString().trim().isNotEmpty) {
          return bag[key];
        }
      }
    }
    return null;
  }

  bool? _asBool(Object? v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.trim().toLowerCase();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
    }
    return null;
  }

  double? _asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  Object? _adChoice(List<String> keys) {
    for (final src in [_request, _linkedProperty]) {
      if (src == null) continue;
      for (final key in keys) {
        final direct = src[key];
        if (direct != null && direct.toString().trim().isNotEmpty) {
          return direct;
        }
        for (final bagKey in const ['payload_json', 'payload', 'details']) {
          final bag = src[bagKey];
          if (bag is Map &&
              bag[key] != null &&
              bag[key].toString().trim().isNotEmpty) {
            return bag[key];
          }
        }
      }
    }
    return null;
  }

  /// اختيار المالك عند إنشاء الإعلان: none | percent | fixed.
  String _ownerCommissionKind() {
    final raw = (_adChoice(const [
              'marketing_commission_kind',
              'preview_marketing_commission_kind',
              'commission_kind',
            ]) ??
            'none')
        .toString()
        .trim()
        .toLowerCase();
    if (raw == 'percent' || raw == 'percentage') return 'percent';
    if (raw == 'fixed' || raw == 'flat') return 'fixed';
    return 'none';
  }

  ListingInvoiceModel? _listingInvoice({double? marketerOfferSar}) {
    final base = _propertyBasePriceSar;
    if (base <= 0) return null;
    final kind = _ownerCommissionKind();
    return ListingInvoiceModel(
      enteredPrice: base,
      priceIncludesVat: _asBool(_listingField('price_includes_vat')) ?? false,
      vatRate: _asDouble(_listingField('vat_rate')) ??
          RealEstateTaxEngine.rate,
      commissionKind: kind,
      commissionRate: _asDouble(_adChoice(const [
            'marketing_commission_rate',
            'preview_marketing_commission_rate',
          ])) ??
          0.025,
      commissionAmount: _asDouble(_adChoice(const [
            'marketing_commission_amount',
            'preview_marketing_commission_amount',
          ])) ??
          0,
      marketerOfferSar: kind == 'none' ? marketerOfferSar : null,
    );
  }

  int _attachmentCount() {
    for (final key in const ['property_images', 'images', 'attachments']) {
      final raw = _listingField(key);
      if (raw is List) {
        final n = raw
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .length;
        if (n > 0) return n;
      }
    }
    return 0;
  }

  String _place(List<String> keys) {
    for (final key in keys) {
      final v = (_listingField(key) ?? '').toString().trim();
      if (v.isNotEmpty && v != '-' && v.toLowerCase() != 'null') return v;
    }
    return '';
  }

  String _titleWithoutPlace(String raw) {
    var title = raw.trim();
    final cut = title.indexOf(' في ');
    if (cut > 0) title = title.substring(0, cut).trim();
    return title;
  }

  bool _isOrganization(Map<String, dynamic> o) {
    final at =
        (o['_marketer_account_type'] ?? '').toString().trim().toLowerCase();
    if (const {
      'office',
      'company',
      'establishment',
      'institution',
      'agency',
      'brokerage_office',
      'org',
      'organization',
    }.contains(at)) {
      return true;
    }
    final label = (o['_marketer_entity_label'] ?? '').toString();
    return label.contains('مكتب') ||
        label.contains('مؤسسة') ||
        label.contains('شركة');
  }

  String _foldPersonName(String raw) {
    return raw
        .replaceAll(RegExp(r'[\s\u0640]+'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .toLowerCase();
  }

  bool _sameAsOwner(String name) {
    final a = _foldPersonName(name);
    final b = _foldPersonName(_ownerName);
    if (a.isEmpty || b.isEmpty) return false;
    return a == b;
  }

  String _entityLabel(Map<String, dynamic> o) {
    if (_isOrganization(o)) {
      final raw = (o['_marketer_entity_label'] ?? '').toString().trim();
      if (raw.isNotEmpty) return raw;
      return _accountTypeHuman(o);
    }
    return _isAr ? 'مسوق عقاري فردي' : 'Individual marketer';
  }

  String _offerCardName(Map<String, dynamic> o, String taggedName) {
    final office = (o['_marketer_office_name'] ?? '').toString().trim();
    final profile = (o['_marketer_display_name'] ?? '').toString().trim();
    final ownerId = (_request?['owner_id'] ?? '').toString().trim();
    final mid = (o['marketer_id'] ?? '').toString().trim();
    if (mid.isNotEmpty && ownerId.isNotEmpty && mid == ownerId) return '';
    var name = _isOrganization(o) && office.isNotEmpty ? office : profile;
    if (_sameAsOwner(name)) name = '';
    if (name.isEmpty && office.isNotEmpty && !_sameAsOwner(office)) {
      name = office;
    }
    if (name.isEmpty && taggedName.isNotEmpty && !_sameAsOwner(taggedName)) {
      name = taggedName;
    }
    return name;
  }

  ({String label, double amount}) _offerFee(Map<String, dynamic> o) {
    final offered = _asDouble(o['offer_amount']) ?? _asDouble(o['price']) ?? 0;
    final kind = _ownerCommissionKind();
    final inv = _listingInvoice(marketerOfferSar: offered);
    if (kind == 'fixed') {
      final amt = inv?.commissionTotal ??
          _asDouble(_adChoice(const [
            'marketing_commission_amount',
            'preview_marketing_commission_amount',
          ])) ??
          0;
      return (
        label: _isAr ? 'مبلغ مقطوع' : 'Fixed amount',
        amount: amt,
      );
    }
    if (kind == 'percent') {
      final rate = inv?.commissionRate ?? 0;
      final pct = rate > 0 && rate <= 1 ? rate * 100 : rate;
      final pctText = pct <= 0
          ? ''
          : (pct == pct.roundToDouble()
              ? pct.toInt().toString()
              : pct.toStringAsFixed(1));
      return (
        label: pctText.isEmpty
            ? (_isAr ? 'نسبة' : 'Percentage')
            : (_isAr ? 'نسبة $pctText%' : '$pctText%'),
        amount: inv?.commissionTotal ?? 0,
      );
    }
    return (
      label: _isAr ? 'من المسوقين' : 'From marketers',
      amount: offered,
    );
  }

  Widget _collapsedOfferFacts(Map<String, dynamic> o, ColorScheme cs) {
    final fee = _offerFee(o);
    final date = _fmtDateOnly(o['created_at']) ?? '—';
    final style = TextStyle(
      color: cs.onSurfaceVariant,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );
    final amountText = fee.amount > 0
        ? AppMoney.formatNumber(fee.amount, isAr: _isAr, maxFractionDigits: 2)
        : '—';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _entityLabel(o),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cs.primary,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${_isAr ? 'تاريخ إرسال الطلب' : 'Submitted'} $date',
              style: style,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${fee.label} ', style: style),
                if (fee.amount > 0)
                  AppMoneyInline(
                    amountText: amountText,
                    isAr: _isAr,
                    style: style,
                  )
                else
                  Text(amountText, style: style),
              ],
            ),
          ],
        ),
      ],
    );
  }

  String _applicantShownName(String raw, Map<String, dynamic> o) {
    final units = CompoundDisplayName.units(raw);
    if (units.isEmpty) return '';
    if (_isOrganization(o)) return units.join(' ');
    final narrow = MediaQuery.sizeOf(context).width < 520;
    if (narrow) {
      if (units.length <= 3) return units.join(' ');
      return '${units.first} ${units[1]} ${units.last}';
    }
    if (units.length <= 4) return units.join(' ');
    return '${units[0]} ${units[1]} ${units[2]} ${units.last}';
  }

  Widget _scaledName(String text) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.end,
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
      ),
    );
  }

  String _phoneDigits(String raw) {
    var s = normalizeAsciiDigits(raw).replaceAll(RegExp(r'[^\d]'), '');
    if (s.startsWith('00')) s = s.substring(2);
    return s;
  }

  String _whatsappNumber(String digits) {
    if (digits.startsWith('966')) return digits;
    if (digits.startsWith('0') && digits.length >= 10) {
      return '966${digits.substring(1)}';
    }
    return digits;
  }

  Widget _alignedIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
    );
  }

  Widget _phoneValue(String raw) {
    final digits = _phoneDigits(raw);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _alignedIcon(
          icon: Icons.copy_rounded,
          tooltip: _isAr ? 'نسخ الرقم' : 'Copy number',
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: digits));
            if (!mounted) return;
            AppNotice.offer(context, 
              SnackBar(
                content: Text(_isAr ? 'تم نسخ الرقم' : 'Number copied'),
              ),
            );
          },
        ),
        _alignedIcon(
          icon: Icons.chat_rounded,
          tooltip: _isAr ? 'مراسلة واتساب' : 'WhatsApp',
          onPressed: () async {
            final uri = Uri.parse('https://wa.me/${_whatsappNumber(digits)}');
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          },
        ),
        Flexible(
          child: Text(
            digits,
            maxLines: 1,
            softWrap: false,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _moneyActions(double amount) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _alignedIcon(
          icon: Icons.receipt_long_outlined,
          tooltip: _isAr ? 'فاتورة مفصلة' : 'Detailed invoice',
          onPressed: _openInvoice,
        ),
        _alignedIcon(
          icon: appGlyph(Icons.subject_rounded),
          tooltip: _isAr ? 'تفاصيل الإجمالي' : 'Total details',
          onPressed: _openTotalNotes,
        ),
        Flexible(
          child: RequestSummaryMoneyValue(amount: amount, isAr: _isAr),
        ),
      ],
    );
  }

  Future<void> _openInvoice() async {
    final invoice = _listingInvoice();
    if (invoice == null || !mounted) return;
    await _showMoneyDetailSheet(
      title: _isAr ? 'فاتورة الإعلان' : 'Listing invoice',
      lines: _invoiceDetailLines(invoice),
      invoice: invoice,
    );
  }

  Future<void> _openTotalNotes() async {
    final invoice = _listingInvoice();
    if (invoice == null || !mounted) return;
    await _showMoneyDetailSheet(
      title: _isAr ? 'تفاصيل الإجمالي' : 'Total details',
      lines: _invoiceDetailLines(invoice),
      invoice: invoice,
    );
  }

  List<({String label, double amount, bool total})> _invoiceDetailLines(
    ListingInvoiceModel invoice,
  ) {
    final lines = <({String label, double amount, bool total})>[
      (
        label: _isAr ? 'قيمة العقار' : 'Property value',
        amount: invoice.enteredPrice,
        total: false,
      ),
    ];
    if (invoice.vatApplies) {
      lines.add((
        label: _isAr ? 'الضريبة المضافة ضمن السعر' : 'VAT included in the price',
        amount: invoice.vatAmount,
        total: false,
      ));
    }
    if (invoice.commissionTotal > 0) {
      lines.add((
        label: invoice.commissionKind == 'percent'
            ? (_isAr ? 'عمولة التسويق' : 'Marketing commission')
            : (invoice.commissionKind == 'fixed'
                ? (_isAr ? 'مبلغ مقطوع' : 'Fixed amount')
                : (_isAr ? 'من المسوقين' : 'From marketers')),
        amount: invoice.commissionTotal,
        total: false,
      ));
    }
    lines.add((
      label: _isAr ? 'الإجمالي' : 'Total',
      amount: invoice.finalTotal,
      total: true,
    ));
    return lines;
  }

  Future<void> _showMoneyDetailSheet({
    required String title,
    required List<({String label, double amount, bool total})> lines,
    required ListingInvoiceModel invoice,
  }) async {
    if (!mounted) return;
    await showAppDialog<void>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          backgroundColor: cs.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F766E),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                  ),
                  child: Row(
                    children: [
                      Icon(appGlyph(Icons.receipt_long_outlined), color: Colors.white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _isAr ? 'إغلاق' : 'Close',
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(appGlyph(Icons.close_rounded), color: Colors.white),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.62,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    child: Column(
                      children: [
                        for (final line in lines)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: line.total
                                  ? const Color(0xFF0F766E).withValues(alpha: 0.08)
                                  : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    line.label,
                                    textAlign: TextAlign.start,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: line.total ? 14.5 : 13,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                AppMoneyLine(
                                  amount: line.amount,
                                  currencyCode: 'SAR',
                                  isAr: _isAr,
                                  maxFractionDigits: 0,
                                  symbolColor: const Color(0xFF0F766E),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: line.total ? 16 : 14,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => Share.share(_invoiceShareText(invoice)),
                        icon: Icon(appGlyph(Icons.share_outlined), size: 18),
                        label: Text(_isAr ? 'مشاركة' : 'Share'),
                      ),
                      TextButton.icon(
                        onPressed: () => _printLines(title, _invoiceNoteLines(invoice)),
                        icon: Icon(appGlyph(Icons.print_outlined), size: 18),
                        label: Text(_isAr ? 'طباعة' : 'Print'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _moneyWords(double amount) {
    final n = AppMoney.formatNumber(amount, isAr: _isAr, maxFractionDigits: 0);
    return _isAr ? '$n ر.س' : '$n SAR';
  }

  List<String> _invoiceNoteLines(ListingInvoiceModel invoice) {
    final lines = <String>[
      _isAr
          ? 'قيمة العقار: ${_moneyWords(invoice.enteredPrice)}'
          : 'Property value: ${_moneyWords(invoice.enteredPrice)}',
    ];
    if (invoice.vatApplies) {
      lines.add(
        _isAr
            ? 'الضريبة المضافة ضمن السعر: ${_moneyWords(invoice.vatAmount)}'
            : 'VAT included in the price: ${_moneyWords(invoice.vatAmount)}',
      );
    }
    if (invoice.commissionKind == 'percent' && invoice.commissionTotal > 0) {
      final pct = invoice.commissionRate * 100;
      final pctLabel = pct == pct.roundToDouble()
          ? '${pct.toInt()}%'
          : '${pct.toStringAsFixed(1)}%';
      lines.add(
        _isAr
            ? 'عمولة التسويق $pctLabel: ${_moneyWords(invoice.commissionTotal)}'
            : 'Marketing commission $pctLabel: ${_moneyWords(invoice.commissionTotal)}',
      );
    } else if (invoice.commissionKind == 'fixed' &&
        invoice.commissionTotal > 0) {
      lines.add(
        _isAr
            ? 'عمولة مبلغ مقطوع: ${_moneyWords(invoice.commissionTotal)}'
            : 'Fixed commission: ${_moneyWords(invoice.commissionTotal)}',
      );
    }
    lines.add(
      _isAr
          ? 'الإجمالي: ${_moneyWords(invoice.finalTotal)}'
          : 'Total: ${_moneyWords(invoice.finalTotal)}',
    );
    return lines;
  }

  Future<void> _printLines(String title, List<String> lines) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('fonts/Cairo-Regular.ttf'),
    );
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        theme: pw.ThemeData.withFont(base: regular),
        textDirection: _isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: pw.TextStyle(font: regular, fontSize: 18)),
            pw.SizedBox(height: 14),
            for (final line in lines)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Text(
                  line,
                  style: pw.TextStyle(font: regular, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
    await Printing.layoutPdf(onLayout: (_) async => doc.save());
  }

  String _invoiceShareText(ListingInvoiceModel invoice) {
    final title = _titleWithoutPlace(
      (_linkedProperty?['title'] ?? _request?['title'] ?? '').toString(),
    );
    return [
      if (title.isNotEmpty) title,
      ..._invoiceNoteLines(invoice),
    ].join('\n');
  }

  Widget _buildPropertyHero(ColorScheme cs) {
    final req = _request;
    if (req == null) return const SizedBox.shrink();

    final title = _titleWithoutPlace(
      (_linkedProperty?['title'] ?? req['title'] ?? '').toString(),
    );
    final region = _place(const ['region', 'region_ar', 'rega_region']);
    final governorate =
        _place(const ['governorate', 'province', 'governorate_ar']);
    final city = _place(const ['city', 'city_ar']);
    final district = _place(const ['district', 'district_ar', 'neighborhood']);
    final price = _propertyBasePriceSar;
    final area = _asDouble(_listingField('area')) ??
        _asDouble(_listingField('area_sqm')) ??
        _asDouble(_listingField('rega_area_sqm'));
    final attachments = _attachmentCount();
    final deedNo = _pickDeedNumber();
    final deedDate = _pickDeedDate();
    final roundLabel = ListingWorkflowCopy.marketingRoundLabel(
      _isAr,
      req['marketing_round'],
    );
    final screenW = MediaQuery.sizeOf(context).width;
    final heroH = (screenW * 0.52).clamp(180.0, 280.0);

    final summaryRows = <RequestSummaryRow>[
      if (title.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'العنوان' : 'Title',
          value: title,
          emphasize: true,
          maxLines: 2,
        ),
      if (region.isNotEmpty)
        RequestSummaryRow(label: _isAr ? 'المنطقة' : 'Region', value: region),
      if (governorate.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'المحافظة' : 'Governorate',
          value: governorate,
        ),
      if (city.isNotEmpty)
        RequestSummaryRow(label: _isAr ? 'المدينة' : 'City', value: city),
      if (district.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'الحي' : 'District',
          value: district,
        ),
      if (price > 0)
        RequestSummaryRow(
          label: _isAr ? 'قيمة العقار' : 'Property value',
          valueWidget: _moneyActions(price),
          emphasize: true,
        ),
      if (area != null && area > 0)
        RequestSummaryRow(
          label: _isAr ? 'المساحة' : 'Area',
          value: _isAr
              ? '${_fmtMoney(area)} م²'
              : '${_fmtMoney(area)} m²',
        ),
      if (attachments > 0)
        RequestSummaryRow(
          label: _isAr ? 'المرفقات' : 'Attachments',
          value: _isAr ? '$attachments مرفق' : '$attachments',
        ),
      if (deedNo.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'رقم الصك' : 'Deed number',
          value: deedNo,
        ),
      if (deedDate.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'تاريخ الصك' : 'Deed date',
          value: deedDate,
        ),
      RequestSummaryRow(
        label: _isAr ? 'جولة التسويق' : 'Marketing round',
        value: roundLabel,
      ),
      RequestSummaryRow(
        label: _isAr ? 'عدد العروض' : 'Offers',
        value: _isAr ? '${_offers.length} عرض' : '${_offers.length} offer(s)',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) {
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * 10),
                child: child,
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: heroH,
              width: double.infinity,
              child: ListingMediaPreview(
                mediaRow: ListingMediaHydration.resolveRow(
                  property: _linkedProperty,
                  request: _request,
                ),
                isAr: _isAr,
                mediaOwnerKey: widget.requestId,
                aspectRatio: 16 / 9,
                maxHeight: heroH,
                emptyChild: ColoredBox(
                  color: _brandTeal.withValues(alpha: 0.12),
                  child: const BrandingLogoImage(
                    size: 132,
                    fit: BoxFit.contain,
                    errorIcon: Icons.apartment_rounded,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        RequestSummaryTable(
          title: _isAr ? 'بيانات العقار' : 'Property details',
          rows: summaryRows,
        ),
      ],
    );
  }

  Widget _buildEmptyState(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 56, color: cs.outline),
          const SizedBox(height: 16),
          Text(
            ListingWorkflowCopy.ownerOffersEmptyTitle(_isAr),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 17,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            ListingWorkflowCopy.ownerOffersEmptyBody(_isAr),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(ColorScheme cs) {
    final t = AppLocalizations.of(context)!;
    final offline = _isOfflineError(_error);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            offline ? Icons.wifi_off_rounded : Icons.cloud_off_outlined,
            size: 52,
            color: cs.error,
          ),
          const SizedBox(height: 16),
          Text(
            offline
                ? t.noInternetConnectionTitle
                : ListingWorkflowCopy.loadFailedTitle(_isAr),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 17,
              color: cs.onSurface,
            ),
          ),
          if (!offline) ...[
            const SizedBox(height: 8),
            SelectableText(
              _error ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.error, fontSize: 13),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            offline
                ? t.ensureInternetThenRetry
                : ListingWorkflowCopy.loadFailedBody(_isAr),
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.3),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: (_loading || _refreshing)
                ? null
                : () => _reload(initial: _offers.isEmpty && _request == null),
            icon: const Icon(Icons.refresh),
            label: Text(ListingWorkflowCopy.btnRetry(_isAr)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctxModel = _ctx;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: (widget.embeddedInSheet || Navigator.canPop(context))
              ? AppPageCloseButton(
                  isArabic: _isAr,
                )
              : null,
          title: Text(ListingWorkflowCopy.ownerOffersTitle(_isAr)),
          actions: [
            if (Navigator.of(context).canPop())
              IconButton(
                tooltip: ListingWorkflowCopy.btnDoneReview(_isAr),
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.check_circle_outline),
              ),
            IconButton(
              onPressed: (_loading || _refreshing) ? null : () => _reload(),
              icon: const Icon(Icons.refresh),
              tooltip: ListingWorkflowCopy.btnRefresh(_isAr),
            ),
          ],
        ),
        body: _loading && _offers.isEmpty && _request == null
            ? const PropertyCardSkeletonList(count: 4, topPadding: 16)
            : _error != null && _offers.isEmpty && _request == null
                ? _buildErrorState(cs)
                : Stack(
                    children: [
                      RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
                        onRefresh: () => _reload(),
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                              sliver: SliverList(
                                delegate: SliverChildListDelegate([
                                  if (ctxModel != null) ...[
                                    Text(
                                      _isAr
                                          ? ctxModel.statusLabelAr
                                          : ctxModel.statusLabelEn,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 17,
                                        color: _brandTeal,
                                      ),
                                    ),
                                    ListingWorkflowProgressStrip(
                                      stage: ctxModel.stage,
                                      compact: true,
                                      dense: true,
                                      deadline: ctxModel.primaryDeadline,
                                      permitSoundContextId: widget.requestId,
                                    ),
                                    const SizedBox(height: 12),
                                    _buildDeclineCapBanner(cs),
                                    const SizedBox(height: 4),
                                  ],
                                  _buildPropertyHero(cs),
                                  const SizedBox(height: 16),
                                  Text(
                                    _isAr
                                        ? (_offers.isEmpty
                                            ? 'بانتظار عروض الشركاء المسوّقين'
                                            : 'عروض الشركاء المسوّقين')
                                        : (_offers.isEmpty
                                            ? 'Waiting for partner marketer offers'
                                            : 'Partner marketer offers'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _isAr
                                        ? 'قارِن الجهات واختَر شريكاً موثوقاً واحداً للمتابعة.'
                                        : 'Compare parties and choose one trusted partner to proceed.',
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ]),
                              ),
                            ),
                            if (_offers.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: _buildEmptyState(cs),
                              )
                            else
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 28),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, i) => _buildOfferCard(
                                      _offers[i],
                                      cs,
                                      order: i + 1,
                                    ),
                                    childCount: _offers.length,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_refreshing && _offers.isNotEmpty)
                        const Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildOfferCard(
    Map<String, dynamic> o,
    ColorScheme cs, {
    required int order,
  }) {
    final id = (o['id'] ?? '').toString();
    final photography = o['_photography_component'] is Map
        ? Map<String, dynamic>.from(o['_photography_component'] as Map)
        : null;
    final notesRaw = (o['notes'] ?? '').toString();
    final identity = OfferIdentityTag.parse(notesRaw);
    final notes = identity.notes.trim();
    final taggedName = identity.displayName.trim();
    final usedAlias = identity.source == PublicNameSource.display &&
        taggedName.isNotEmpty &&
        !_sameAsOwner(taggedName);
    final name = _offerCardName(o, taggedName);
    final busy = _busyOfferId == id;
    final statusRaw = (o['status'] ?? '').toString();
    final winner = _isAcceptedWinner(o);
    final canAccept = _canTapAccept(o);
    final canDecline = _canDeclineOffer(o);
    final longStatus = ListingWorkflowCopy.offerStatusLong(_isAr, statusRaw);
    final mid = (o['marketer_id'] ?? '').toString().trim();
    final rating = mid.isEmpty ? null : _ratingByMarketerId[mid];
    final declineReason = (o['owner_decline_reason'] ?? '').toString().trim();
    final declineKind = (o['decline_kind'] ?? 'reject').toString().trim();

    final borderColor =
        winner ? _brandTeal : cs.outlineVariant.withValues(alpha: 0.45);

    final avatarUrl = (o['_marketer_avatar_url'] ?? '').toString().trim();
    final phone = winner ? (o['_marketer_phone'] ?? '').toString().trim() : '';
    final license = (o['_marketer_license_no'] ?? '').toString().trim();
    final exp =
        DateTime.tryParse((o['expires_at'] ?? '').toString())?.toLocal();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: winner ? 3 : 0.8,
      shadowColor: _brandTeal.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: winner ? 2.2 : 1),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        onExpansionChanged: (open) {
          setState(() {
            if (open) {
              _openOfferIds.add(id);
            } else {
              _openOfferIds.remove(id);
            }
          });
        },
        title: Row(
          children: [
            CircleAvatar(
              radius: 23,
              backgroundColor: _brandTeal.withValues(alpha: 0.18),
              backgroundImage: avatarUrl.isNotEmpty
                  ? CachedNetworkImageProvider(avatarUrl)
                  : null,
              child: avatarUrl.isEmpty
                  ? Text(
                      chatAvatarInitialLetter(
                        name.isNotEmpty ? name : (_isAr ? 'م' : 'P'),
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: _brandTeal,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _scaledName(
                    name.isNotEmpty
                        ? '${_isAr ? 'عرض $order' : 'Offer $order'} · ${_applicantShownName(name, o)}'
                        : (_isAr ? 'عرض $order' : 'Offer $order'),
                  ),
                  if (!_openOfferIds.contains(id)) ...[
                    const SizedBox(height: 3),
                    _collapsedOfferFacts(o, cs),
                  ],
                ],
              ),
            ),
          ],
        ),
        children: [
          if (winner) ...[
            Material(
              color: _brandTeal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(appGlyph(Icons.verified_rounded), color: cs.primary, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        ListingWorkflowCopy.ownerSelectedMarketerBadge(_isAr),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: cs.primary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_mayActAfterDeadline) ...[
              Text(
                _isAr
                    ? 'انتهت مهلة 72 ساعة دون إصدار التصريح والنشر. يمكنك إتاحة فرصة، أو الاستبعاد، أو اختيار مسوّق معلّق آخر.'
                    : 'The 72-hour window ended without a permit and publish. You can grant another chance, exclude this marketer, or pick another pending offer.',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () => unawaited(_grantExclusiveChance(o)),
                icon: const Icon(Icons.replay_circle_filled_outlined),
                label: Text(_isAr ? 'إتاحة فرصة' : 'Grant another chance'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => unawaited(_returnLateRequestToMarket()),
                icon: const Icon(Icons.storefront_outlined),
                label: Text(_isAr ? 'إعادة للسوق' : 'Return to market'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => unawaited(_excludeSelectedMarketer(o)),
                icon: const Icon(Icons.person_off_outlined),
                label: Text(_isAr ? 'إخفاء عن هذا المسوق' : 'Hide from this marketer'),
              ),
              const SizedBox(height: 12),
            ],
          ],
          RequestSummaryTable(
            title: _isAr ? 'بيانات المتقدم والعرض' : 'Applicant and offer',
            rows: [
              RequestSummaryRow(
                label: _isAr ? 'المتقدم' : 'Applicant',
                valueWidget: _scaledName(
                  name.isNotEmpty
                      ? _applicantShownName(name, o)
                      : ListingWorkflowCopy.t(
                          _isAr,
                          'مسوّق عقاري',
                          'Marketer',
                        ),
                ),
                emphasize: true,
              ),
              RequestSummaryRow(
                label: _isAr ? 'نوع الجهة' : 'Entity type',
                value: _entityLabel(o),
              ),
              if (_distanceLine(o).isNotEmpty)
                RequestSummaryRow(
                  label: _isAr ? 'المسافة عن المالك' : 'Distance from owner',
                  value: _distanceLine(o),
                ),
              if (usedAlias)
                RequestSummaryRow(
                  label: _isAr ? 'الاسم المستعار' : 'Alias',
                  value: taggedName,
                ),
              if (mid.isNotEmpty)
                RequestSummaryRow(
                  label: _isAr ? 'آخر ظهور' : 'Last seen',
                  valueWidget: UserPresenceStrip(
                    userId: mid,
                    isAr: _isAr,
                    compact: true,
                    plain: true,
                    surface: PresenceDisplaySurface.listingCards,
                  ),
                ),
              if (phone.isNotEmpty)
                RequestSummaryRow(
                  label: _isAr ? 'الجوال' : 'Phone',
                  valueWidget: _phoneValue(phone),
                ),
              if (license.isNotEmpty)
                RequestSummaryRow(
                  label: _isAr ? 'ترخيص المتقدم' : 'Applicant license',
                  value: normalizeAsciiDigits(license),
                ),
              RequestSummaryRow(
                label: _isAr ? 'حالة العرض' : 'Offer status',
                value: longStatus,
              ),
              RequestSummaryRow(
                label: _offerFee(o).label,
                valueWidget: _offerFee(o).amount > 0
                    ? RequestSummaryMoneyValue(
                        amount: _offerFee(o).amount,
                        isAr: _isAr,
                      )
                    : null,
                value: _offerFee(o).amount > 0 ? '' : '—',
                emphasize: true,
              ),
              if (photography != null &&
                  (((photography['amount_sar'] as num?) ?? 0) > 0))
                RequestSummaryRow(
                  label: _isAr ? 'أتعاب التصوير' : 'Photography fee',
                  valueWidget: RequestSummaryMoneyValue(
                    amount: ((photography['amount_sar'] as num?) ?? 0)
                        .toDouble(),
                    isAr: _isAr,
                  ),
                  emphasize: true,
                ),
              RequestSummaryRow(
                label: _isAr ? 'تاريخ التقديم' : 'Submitted date',
                value: _fmtDateOnly(o['created_at']) ?? '—',
              ),
              RequestSummaryRow(
                label: _isAr ? 'وقت التقديم' : 'Submitted time',
                value: _fmtTimeOnly(o['created_at']) ?? '—',
              ),
              if (rating != null && rating.count > 0)
                RequestSummaryRow(
                  label: _isAr ? 'تقييم المتقدم' : 'Applicant rating',
                  value: _isAr
                      ? '${_fmtNumericUi(rating.avg.toStringAsFixed(1))} • ${_fmtNumericUi('${rating.count}')} تقييم'
                      : '${rating.avg.toStringAsFixed(1)} • ${rating.count} ratings',
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _isAr ? 'تفاصيل العرض' : 'Offer details',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    notes,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: cs.onSurface,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if ((photography?['details'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _isAr ? 'تفاصيل التصوير' : 'Photography details',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              photography!['details'].toString(),
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
            ),
          ],
          if (declineReason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              ListingWorkflowCopy.t(
                _isAr,
                declineKind == 'apology'
                    ? 'سبب الاعتذار: $declineReason'
                    : 'سبب الرفض: $declineReason',
                declineKind == 'apology'
                    ? 'Apology note: $declineReason'
                    : 'Decline reason: $declineReason',
              ),
              style: TextStyle(
                color: declineKind == 'apology' ? cs.primary : cs.error,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
          if (exp != null) ...[
            const SizedBox(height: 4),
            Text(
              ListingWorkflowCopy.t(
                _isAr,
                'آخر موعد للرد: ${_fmtDt(o['expires_at'])}',
                'Respond by: ${_fmtDt(o['expires_at'])}',
              ),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.orange.shade900,
              ),
            ),
            _OfferExpiryCountdown(expiresAt: exp, isAr: _isAr),
          ],
          if (!canAccept &&
              !_isAcceptedWinner(o) &&
              _permitChoiceStillOpen &&
              _anotherOfferWasSelected(id)) ...[
            const SizedBox(height: 10),
            Text(
              ListingWorkflowCopy.t(
                _isAr,
                'معلّق. الأزرار تظهر بعد مهلة 72 ساعة إن لم يُصدَر التصريح ويُنشر الإعلان.',
                'Pending. Buttons return after the 72-hour window if the permit is not issued and published.',
              ),
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
          if (canAccept || canDecline) ...[
            const SizedBox(height: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canAccept)
                  FilledButton(
                    onPressed:
                        (_loading || _refreshing || busy || _acceptInFlight)
                            ? null
                            : () => _accept(o),
                    style: FilledButton.styleFrom(
                      backgroundColor: _brandTeal,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: busy
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: cs.onPrimary,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline, size: 22),
                              const SizedBox(width: 8),
                              Text(
                                photography != null
                                    ? (_isAr
                                        ? 'قبول عرض التسويق والتصوير'
                                        : 'Accept marketing and photography')
                                    : ListingWorkflowCopy.btnAcceptOffer(_isAr),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                  ),
                if (canAccept && canDecline) const SizedBox(height: 10),
                if (_canNudgeMarketer(o)) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: (_loading || _refreshing || busy)
                        ? null
                        : () => _nudgeMarketer(o),
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: Text(
                      _isAr ? 'تنبيه للمسوق' : 'Remind the marketer',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
                if (canDecline) ...[
                  OutlinedButton.icon(
                    onPressed:
                        (_loading || _refreshing || busy || _acceptInFlight)
                            ? null
                            : () => _decline(o),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cs.error,
                      side: BorderSide(
                        color: cs.error.withValues(alpha: 0.55),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: Icon(
                      Icons.cancel_outlined,
                      size: 22,
                      color: cs.error,
                    ),
                    label: Text(
                      ListingWorkflowCopy.btnDeclineOffer(_isAr),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                        color: cs.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OfferExpiryCountdown extends StatefulWidget {
  final DateTime expiresAt;
  final bool isAr;

  const _OfferExpiryCountdown({
    required this.expiresAt,
    required this.isAr,
  });

  @override
  State<_OfferExpiryCountdown> createState() => _OfferExpiryCountdownState();
}

class _OfferExpiryCountdownState extends State<_OfferExpiryCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final exp = widget.expiresAt;
    final cs = Theme.of(context).colorScheme;
    if (!exp.isAfter(now)) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          widget.isAr
              ? 'انتهى الوقت المحدد لهذا العرض.'
              : 'The response window for this offer has ended.',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: cs.error,
          ),
        ),
      );
    }

    final d = exp.difference(now);
    final days = d.inDays;
    final h = d.inHours.remainder(24);
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);

    final parts = widget.isAr
        ? [
            if (days > 0) '$days يوم',
            '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
          ]
        : [
            if (days > 0) '${days}d',
            '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
          ];

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              Colors.orange.shade100.withValues(alpha: 0.95),
              Colors.amber.shade50.withValues(alpha: 0.9),
            ],
          ),
          border:
              Border.all(color: Colors.orange.shade300.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.timer_outlined, color: Colors.orange.shade900, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.isAr
                    ? 'العد التنازلي: ${parts.join(' • ')}'
                    : 'Time left: ${parts.join(' • ')}',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  color: Colors.orange.shade900,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
