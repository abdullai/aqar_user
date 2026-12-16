// ignore_for_file: unused_element

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/branding/branding_logo_image.dart';
import '../core/listing/listing_media_hydration.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/subscription/app_subscription_gate.dart';
import '../core/subscription/marketing_subscription_access.dart';
import '../core/subscription/subscription_gate_helper.dart';
import '../core/marketing/listing_request_marketing_price.dart';
import '../core/listing/offer_identity_tag.dart';
import '../core/profile/publisher_identity_prefs.dart';
import '../core/utils/app_money.dart';
import '../core/utils/owner_display_lookup.dart';
import '../core/utils/date_helper.dart';
import '../core/subscription/marketing_subscription_resume_intent.dart';
import '../core/workflow/listing_workflow_copy.dart';
import '../core/workflow/listing_workflow_ui_context.dart';
import '../services/account_completion_service.dart';
import '../core/network/supabase_interceptor.dart';
import '../services/marketing_flow_service.dart';
import '../services/marketing_workflow_automation_service.dart';
import '../services/photographer_service.dart';
import '../services/marketing_workflow_hub.dart';
import '../services/profile_compliance_service.dart';
import '../services/subscription_service.dart';
import '../screens/photographer_join_page.dart';
import '../screens/profile_signature_gate_screen.dart';
import '../screens/settings_page.dart';
import '../screens/subscriptions/subscriptions_root_screen.dart';
import 'app_shimmer.dart';
import 'listing_pricing_breakdown.dart';
import 'listing_media_preview.dart';
import 'aqar_text_field.dart';
import 'saudi_riyal_symbol_icon.dart';
import 'app_page_close_button.dart';

/// نافذة عرض التسويق: السعر يتبع مدخلات المعلن، والعمولة من المسوق إذا اختار «من المسوقين».
/// يُستخدم داخل حوار منبثق أو [SubmitOfferPage].
class MarketingOfferSubmitPanel extends StatefulWidget {
  final String requestId;
  final String? inviteId;
  final bool isAr;

  /// عند true: يُعرض مقبض سحب (للتوافق مع التخطيطات القديمة).
  final bool showDragHandle;

  /// عند الجلب من اللوحة: سعر الأساس المعروض على البطاقة إن لم يُعاد من الطلب في REST.
  final double? propertyBaseSarHint;
  final VoidCallback? onSuccess;

  /// عندما يكون `true` (الافتراضي): يلفّ المحتوى داخل `SingleChildScrollView`
  /// — مناسب للحوار المنبثق. عند `false`: نُستخدم Column مباشرة دون scroll
  /// داخلي، وهذا يَمنع التعطّل عند تضمين اللوحة داخل صفحة قابلة للتمرير.
  final bool useInnerScroll;

  const MarketingOfferSubmitPanel({
    super.key,
    required this.requestId,
    this.inviteId,
    required this.isAr,
    this.showDragHandle = false,
    this.propertyBaseSarHint,
    this.onSuccess,
    this.useInnerScroll = true,
  });

  @override
  State<MarketingOfferSubmitPanel> createState() =>
      _MarketingOfferSubmitPanelState();
}

class _MarketingOfferSubmitPanelState extends State<MarketingOfferSubmitPanel> {
  final _notes = TextEditingController();
  final _marketerCommission = TextEditingController();
  final _photographyNotes = TextEditingController();
  final _photographyAmount = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  late final MarketingFlowService _svc =
      MarketingFlowService(Supabase.instance.client);
  late final MarketingWorkflowAutomationService _autoSvc =
      MarketingWorkflowAutomationService(Supabase.instance.client);

  bool _loading = true;
  bool _submitting = false;
  bool _liabilityAck = false;
  String _advertiserLegalName = '';
  bool _sendingLastCall = false;
  Map<String, dynamic>? _request;
  Map<String, dynamic>? _linkedProperty;

  /// صف العرض الحيّ للمسوّق الحالي على هذا الطلب (إن وُجد). عند توفّره
  /// نُخفي حقل ملاحظات العرض وزر «إرسال العرض»، ونعرض حالة العرض مع
  /// زر «إشعار آخر للمالك» بعد 48 ساعة بحسب RPC الخادم.
  Map<String, dynamic>? _liveOffer;
  String? _loadError;
  PublicNameSource _offerNameSource = PublicNameSource.official;
  String _offerOfficialName = '';
  String _offerAliasName = '';

  static const Color _brandTeal = Color(0xFF0F766E);

  bool get _hasLiveOffer => _liveOffer != null;
  bool get _photographyRequired =>
      _request?['photography_required'] == true &&
      _request?['photography_fulfillment'] == 'marketer_bundle';

  ListingWorkflowUiContext? get _wfCtx => _request == null
      ? null
      : ListingWorkflowUiContext.fromListingRequest(_request!);

  /// المالك اختار مسوّقاً آخر؟ في هذه الحالة نُخفي العرض الكامل وكل الأزرار
  /// لأنه لا فائدة من تقديم أو تجديد عرض حالياً (سياسة موحَّدة).
  bool get _ownerSelectedOtherMarketer {
    final r = _request;
    if (r == null) return false;
    final selected = (r['selected_marketer_id'] ?? '').toString().trim();
    if (selected.isEmpty) return false;
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    return selected != uid;
  }

  @override
  void initState() {
    super.initState();
    _marketerCommission.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    _marketerCommission.dispose();
    _photographyNotes.dispose();
    _photographyAmount.dispose();
    super.dispose();
  }

  Future<bool> _ensurePhotographerPlan() async {
    PhotographerProfile? profile;
    try {
      profile = await PhotographerService(Supabase.instance.client).myProfile();
    } catch (_) {}
    if (profile?.isVerified != true) {
      if (!mounted) return false;
      final register = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(widget.isAr
              ? 'اعتماد المصوّر مطلوب'
              : 'Photographer approval required'),
          content: Text(widget.isAr
              ? 'هذا العرض يشمل التصوير. يجب اعتماد حسابك كمصوّر عقاري قبل تقديمه.'
              : 'This offer includes photography. Your photographer profile must be approved before you can submit it.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(widget.isAr ? 'لاحقًا' : 'Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                  widget.isAr ? 'التسجيل كمصوّر' : 'Register as photographer'),
            ),
          ],
        ),
      );
      if (register != true || !mounted) return false;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PhotographerJoinPage(
            lang: widget.isAr ? 'ar' : 'en',
          ),
        ),
      );
      if (!mounted) return false;
      profile = await PhotographerService(Supabase.instance.client).myProfile();
      if (profile?.isVerified != true) return false;
    }

    final service = SubscriptionService(Supabase.instance.client);
    var subscription = await service.getCurrentSubscriptionForPlanUserType(
      'photographer',
    );
    if (SubscriptionService.subscriptionRowInPaidAccess(subscription)) {
      return true;
    }
    if (!mounted) return false;
    final subscribe = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.isAr
            ? 'اشتراك المصوّر مطلوب'
            : 'Photographer plan required'),
        content: Text(widget.isAr
            ? 'طلب المالك يشترط مصوّرًا عقاريًا. اشترك في باقة المصوّر للعودة إلى هذا العرض وإرساله.'
            : 'The owner requires a photographer. Choose a photographer plan to return here and submit this offer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.subscriptions_outlined),
            label: Text(widget.isAr ? 'اشتراك المصوّر' : 'Photographer plans'),
          ),
        ],
      ),
    );
    if (subscribe != true || !mounted) return false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SubscriptionsRootScreen(
          lang: widget.isAr ? 'ar' : 'en',
          accountType: 'photographer',
          embedAppBar: false,
          resumeAfterPurchase: const MarketingSubscriptionResumeIntent(
            kind: MarketingSubscriptionResumeKind.postPaidUnlock,
          ),
        ),
      ),
    );
    if (!mounted) return false;
    SubscriptionService.invalidateSubscriptionCache();
    subscription = await service.getCurrentSubscriptionForPlanUserType(
      'photographer',
    );
    return SubscriptionService.subscriptionRowInPaidAccess(subscription);
  }

  double get _effectiveBaseSar => _basePropertySar;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final req = _svc.ownerListingRequestSnapshot(widget.requestId);
      final live = _svc.marketerLiveOfferRowForRequestRound(widget.requestId);
      final prop = _svc.linkedPropertyForListingRequest(widget.requestId);
      final results = await Future.wait<Object?>([req, live, prop]);
      if (!mounted) return;
      await PublisherIdentityPrefs.instance.ensureLoaded();
      if (!mounted) return;
      final id = PublisherIdentityPrefs.instance;
      final request = results[0] as Map<String, dynamic>?;
      var advertiser = (request?['owner_full_name'] ??
              request?['request_owner_full_name'] ??
              '')
          .toString()
          .trim();
      final oid = (request?['owner_id'] ?? '').toString().trim();
      if (advertiser.isEmpty && oid.isNotEmpty) {
        try {
          advertiser = await fetchOwnerDisplayName(
            Supabase.instance.client,
            ownerUserId: oid,
            isAr: widget.isAr,
          );
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _request = request;
        _liveOffer = results[1] as Map<String, dynamic>?;
        _linkedProperty = results[2] as Map<String, dynamic>?;
        _offerNameSource = id.nameSource;
        _offerOfficialName = id.officialName(isAr: widget.isAr);
        _offerAliasName = id.aliasName(isAr: widget.isAr);
        _advertiserLegalName = advertiser;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // «تنبيه آخر» — يظهر بعد 24 ساعة أو بعد انقضاء مهلة العرض.
  // ---------------------------------------------------------------------------
  DateTime? _liveOfferLastEventUtc() {
    final o = _liveOffer;
    if (o == null) return null;
    final lc = (o['last_call_at'] ?? '').toString();
    final cr = (o['created_at'] ?? '').toString();
    final raw = lc.isNotEmpty ? lc : cr;
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  bool get _lastCallReady {
    final exp = DateTime.tryParse('${_liveOffer?['expires_at'] ?? ''}')?.toUtc();
    if (exp != null && DateTime.now().toUtc().isAfter(exp)) return true;
    final ref = _liveOfferLastEventUtc();
    if (ref == null) return false;
    return DateTime.now().toUtc().difference(ref) >= const Duration(hours: 24);
  }

  Duration? get _lastCallRemaining {
    final ref = _liveOfferLastEventUtc();
    if (ref == null) return null;
    final eligibleAt = ref.add(const Duration(hours: 24));
    final remaining = eligibleAt.difference(DateTime.now().toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  String _formatRemaining(Duration d) {
    if (d.inMinutes <= 0) {
      return ListingWorkflowCopy.t(
        widget.isAr,
        'أقل من دقيقة',
        'less than a minute',
      );
    }
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    if (widget.isAr) {
      if (hours <= 0) return '$minutes دقيقة';
      if (minutes <= 0) return '$hours ساعة';
      return '$hoursس $minutesد';
    }
    if (hours <= 0) return '${minutes}m';
    if (minutes <= 0) return '${hours}h';
    return '${hours}h ${minutes}m';
  }

  Future<void> _sendLastCall() async {
    final offerId = (_liveOffer?['id'] ?? '').toString().trim();
    if (offerId.isEmpty) return;
    setState(() => _sendingLastCall = true);
    try {
      final pre = await _autoSvc.canSendLastCall(offerId);
      if (pre['allow'] != true) {
        final reason = (pre['reason'] ?? '').toString();
        String msg;
        if (reason == 'owner_selected_other') {
          msg = widget.isAr
              ? 'تعذّر الإشعار: المالك اختار مسوّقاً آخر.'
              : 'Owner has selected another marketer.';
        } else if (reason == 'cooldown' || reason == 'before_first_window') {
          msg = widget.isAr
              ? 'لا يمكن إرسال تنبيه آخر قبل مرور 24 ساعة.'
              : 'You can send another reminder only 24 hours later.';
        } else if (reason == 'offer_not_active') {
          msg = widget.isAr
              ? 'هذا العرض لم يَعد نشطاً.'
              : 'This offer is no longer active.';
        } else {
          msg = widget.isAr
              ? 'تعذّر إرسال إشعار آخر الآن.'
              : 'Cannot send a last-call right now.';
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      final res = await _autoSvc.sendLastCall(offerId);
      if (!mounted) return;
      if (res['ok'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isAr
                  ? 'تم إرسال تنبيه آخر للمالك.'
                  : 'Another reminder was sent to the owner.',
            ),
          ),
        );
        await _load();
        MarketingWorkflowHub.notifyBucketsChanged();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isAr
                  ? 'تعذّر إرسال الإشعار. حاول لاحقاً.'
                  : 'Could not send the alert. Try again later.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingLastCall = false);
    }
  }

  double get _basePropertySar {
    final r = _request;
    final fromRow = r == null
        ? 0.0
        : effectivePropertyPriceSarForMarketingFee(r, _linkedProperty);
    if (fromRow > 0) return fromRow;
    final hint = widget.propertyBaseSarHint;
    if (hint != null && hint > 0) return hint;
    return 0;
  }

  /// نموذج الفاتورة الكامل المشتقّ من بيانات الإعلان (v9):
  ///   * `enteredPrice` = السعر الذي أدخله المعلن.
  ///   * `priceIncludesVat` = إن كان شامل ضريبة 5% (افتراضي true).
  ///   * `commissionKind` = none/percent/fixed (افتراضي none).
  ///   * `commissionRate` و`commissionAmount`: حسب اختيار المعلن.
  ///
  /// — يعتمد على الأعمدة الجديدة من `listing_requests` (v9). إن لم تكن متوفّرة
  ///   (بيئة قديمة)، يعود للقيم الافتراضية الآمنة (شامل + بدون عمولة).
  ListingInvoiceModel? get _listingInvoice {
    final r = _request;
    if (r == null) return null;
    final base = _effectiveBaseSar;
    if (base <= 0) return null;

    bool? toB(Object? v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) {
        final s = v.trim().toLowerCase();
        if (s == 'true' || s == '1' || s == 'yes') return true;
        if (s == 'false' || s == '0' || s == 'no') return false;
      }
      return null;
    }

    double? toD(Object? v) {
      if (v is num) return v.toDouble();
      if (v is String) {
        final s = v.trim();
        if (s.isEmpty) return null;
        return double.tryParse(s);
      }
      return null;
    }

    final inclVat = toB(r['price_includes_vat']) ?? true;
    final vRate = toD(r['vat_rate']) ?? 0.05;
    final kindRaw = (r['marketing_commission_kind'] ?? 'none')
        .toString()
        .trim()
        .toLowerCase();
    final kind =
        const {'none', 'percent', 'fixed'}.contains(kindRaw) ? kindRaw : 'none';
    final cRate = toD(r['marketing_commission_rate']) ?? 0.025;
    final cAmount = toD(r['marketing_commission_amount']) ?? 0.0;

    return ListingInvoiceModel(
      enteredPrice: base,
      priceIncludesVat: inclVat,
      vatRate: vRate,
      commissionKind: kind,
      commissionRate: cRate,
      commissionAmount: cAmount,
      currencyCode: 'SAR',
    );
  }

  /// المبلغ المستحق من المسوّق للمالك حسب الإعلان نفسه:
  ///   * إن كانت العمولة `percent` أو `fixed` على الإعلان: نستخدم قيمتها فعلياً.
  ///   * إن كانت `none`: نَعود للقيمة القديمة (2.5% من المجموع شامل ضريبة)
  ///     حتى لا يتعطّل الإرسال على الإعلانات القديمة قبل أن يحدّث المالك السؤالين.
  bool get _commissionFromMarketer =>
      (_listingInvoice?.commissionKind ?? 'none') == 'none';

  double? get _marketerCommissionSar {
    final raw = _marketerCommission.text.trim().replaceAll(',', '');
    final n = double.tryParse(raw);
    if (n == null || n <= 0) return null;
    return n;
  }

  double get _autoTotalDueSar {
    final inv = _listingInvoice;
    if (inv == null) return 0;
    if (_commissionFromMarketer) return _marketerCommissionSar ?? 0;
    return inv.commissionTotal;
  }

  String _liabilityPledge() {
    final marketer = _offerOfficialName.trim().isEmpty
        ? (widget.isAr ? 'المسوق' : 'the marketer')
        : _offerOfficialName.trim();
    final owner = _advertiserLegalName.trim().isEmpty
        ? (widget.isAr ? 'المعلن صاحب هذا الطلب' : 'the advertiser on this request')
        : _advertiserLegalName.trim();
    if (widget.isAr) {
      return 'نعم أنا $marketer. أقر وأتعهد بعدم مطالبة مالك المنصة أو من في حكمه بأي حق إذا لم يقبل عرضي المعلن $owner. '
          'وأخلي مسؤولية المنصة عن عدم اختياري بين المسوقين، ويُحفظ هذا الإقرار لدى الإدارة.';
    }
    return 'Yes, I am $marketer. I acknowledge and pledge not to claim anything from the platform owner, or anyone in that position, if my offer is not accepted by the advertiser $owner. '
        'I release the platform from liability for not being selected among marketers, and this acknowledgment is kept for administration.';
  }

  Widget _submitFooter() {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _liabilityAck,
              onChanged: _submitting
                  ? null
                  : (v) => setState(() => _liabilityAck = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                _liabilityPledge(),
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_liabilityAck)
              FilledButton(
                onPressed: (_submitting || _effectiveBaseSar <= 0) ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _brandTeal,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        ListingWorkflowCopy.btnSendOffer(widget.isAr),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  String? _blockedExplanation() {
    return ListingWorkflowCopy.marketerSubmitBlockedExplanation(
      widget.isAr,
      hasLiveOfferThisRound: _hasLiveOffer,
      ctx: _wfCtx,
    );
  }

  Future<void> _submit() async {
    final block = _blockedExplanation();
    if (block != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(block)));
      }
      return;
    }

    final base = _effectiveBaseSar;
    if (base <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ListingWorkflowCopy.t(
                widget.isAr,
                'لا يمكن إرسال العرض قبل تحديد قيمة العقار من المالك داخل الطلب.',
                'Offer cannot be submitted until the owner sets the property price in the request.',
              ),
            ),
          ),
        );
      }
      return;
    }

    // المبلغ المُرسَل للمالك: عمولة الإعلان الفعلية (نسبة/مقطوع) إن كانت محدّدة،
    // وإلا نرجع للنموذج القديم (2.5% من المجموع شامل الضريبة) للإعلانات التي
    // لم يَختر فيها المالك نوع العمولة بعد.
    final total = _autoTotalDueSar;
    final photoAmount = _photographyRequired
        ? double.tryParse(_photographyAmount.text.trim())
        : null;
    final photoDetails = _photographyNotes.text.trim();
    if (_photographyRequired &&
        (photoAmount == null || photoAmount < 0 || photoDetails.length < 3)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isAr
              ? 'أدخل مبلغ التصوير وتفاصيله قبل إرسال العرض.'
              : 'Enter the photography amount and details before submitting.'),
        ),
      );
      return;
    }
    if (_photographyRequired && !await _ensurePhotographerPlan()) return;
    if (!_liabilityAck) return;
    if (_commissionFromMarketer && _marketerCommissionSar == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isAr
                  ? 'سجّل العمولة التي تريدها قبل الإرسال.'
                  : 'Enter the commission you want before sending.',
            ),
          ),
        );
      }
      return;
    }

    setState(() => _submitting = true);
    try {
      final offerSource = _offerAliasName.trim().isEmpty
          ? PublicNameSource.official
          : _offerNameSource;
      final resolvedName = offerSource == PublicNameSource.display
          ? _offerAliasName.trim()
          : (_offerOfficialName.trim().isNotEmpty
              ? _offerOfficialName.trim()
              : _offerAliasName.trim());
      final offerId = await _svc.marketerSubmitOffer(
        requestId: widget.requestId,
        price: total,
        notes: OfferIdentityTag.wrap(
          source: offerSource,
          displayName: resolvedName,
          notes: _notes.text.trim(),
          liabilityAck:
              '${_offerOfficialName.trim()}|${_advertiserLegalName.trim()}|${DateTime.now().toUtc().toIso8601String()}',
        ),
        photographyAmountSar: photoAmount,
        photographyDetails: _photographyRequired ? photoDetails : null,
      );
      final iid = (widget.inviteId ?? '').trim();
      if (iid.isNotEmpty) {
        try {
          await Supabase.instance.client
              .from('listing_request_invites')
              .update({
            'status': 'seen',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', iid);
        } catch (_) {}
      }
      try {
        final oid = offerId.trim();
        if (RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(oid)) {
          await Supabase.instance.client.rpc(
            'record_listing_offer_liability_ack',
            params: {
              'p_request_id': widget.requestId,
              'p_offer_id': oid,
              'p_marketer_legal_name': _offerOfficialName.trim(),
              'p_advertiser_legal_name': _advertiserLegalName.trim(),
            },
          );
        }
      } catch (_) {}
      try {
        await _svc.notifyOwnerNewMarketingOffer(requestId: widget.requestId);
      } catch (_) {}

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(ListingWorkflowCopy.snackOfferSubmitted(widget.isAr))),
      );
      MarketingWorkflowHub.notifyBucketsChanged();
      await _load();
      if (!mounted) return;
      widget.onSuccess?.call();
    } on ListingOfferConflictException catch (_) {
      if (mounted) {
        SupabaseRequestInterceptor.showIfHandled(
            context, const ListingOfferConflictException(),
            isAr: widget.isAr);
      }
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('duplicate_offer_same_round')) {
        final iid = (widget.inviteId ?? '').trim();
        if (iid.isNotEmpty) {
          try {
            await Supabase.instance.client
                .from('listing_request_invites')
                .update({
              'status': 'seen',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }).eq('id', iid);
          } catch (_) {}
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ListingWorkflowCopy.t(
                  widget.isAr,
                  'تم إرسال عرضك مسبقًا لهذه الجولة.',
                  'Your offer is already submitted for this round.',
                ),
              ),
            ),
          );
          MarketingWorkflowHub.notifyBucketsChanged();
          await _load();
          if (mounted) widget.onSuccess?.call();
        }
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text(ListingWorkflowCopy.rpcFailedFriendly(widget.isAr, e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _feeRow(
    String label,
    Widget value,
    ColorScheme cs, {
    bool emphasize = false,
  }) {
    final labelWidget = Text(
      label,
      style: TextStyle(
        fontWeight: emphasize ? FontWeight.w900 : FontWeight.w700,
        fontSize: emphasize ? 15 : 13,
        color: cs.onSurface,
      ),
    );
    // — متكيّف: على الشاشات الضيّقة (< 280) نضع التسمية فوق القيمة بدل
    //   صفّ واحد قد يُجبر النص على الالتفاف.
    return LayoutBuilder(
      builder: (ctx, c) {
        final narrow = c.maxWidth.isFinite && c.maxWidth < 280;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              labelWidget,
              const SizedBox(height: 4),
              Align(
                alignment:
                    widget.isAr ? Alignment.centerLeft : Alignment.centerRight,
                child: FittedBox(fit: BoxFit.scaleDown, child: value),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: labelWidget),
            const SizedBox(width: 8),
            FittedBox(fit: BoxFit.scaleDown, child: value),
          ],
        );
      },
    );
  }

  Widget _feeAmount(double amount, ColorScheme cs, {bool emphasize = false}) {
    return AppMoneyLine(
      amount: amount,
      currencyCode: 'SAR',
      isAr: widget.isAr,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: emphasize ? 16 : 13,
        color: emphasize ? _brandTeal : cs.onSurface,
      ),
    );
  }

  /// نموذج فاتورة احتياطي للإعلانات القديمة التي لم يَختر فيها المعلن نوع
  /// العمولة (`marketing_commission_kind = none`) حسب صفحة «نشر الإعلان»
  /// الجديدة. يحافظ على نموذج 2.5٪ من المجموع شامل الضريبة 5٪ الموحَّد
  /// المُستخدَم سابقاً، حتى لا يتعطّل الإرسال على هذه الإعلانات.
  Widget _legacyFeeBox({
    required ColorScheme cs,
    required double base,
    required double propVat,
    required double subtotal,
    required double fee,
    required double total,
    required String feePctLabel,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _brandTeal.withValues(alpha: 0.28)),
        color: _brandTeal.withValues(alpha: 0.06),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _feeRow(
            widget.isAr ? 'قيمة العقار' : 'Property value',
            _feeAmount(base, cs),
            cs,
          ),
          const SizedBox(height: 8),
          _feeRow(
            widget.isAr
                ? 'ضريبة القيمة المضافة 5٪ على قيمة العقار'
                : '5% VAT on property value',
            _feeAmount(propVat, cs),
            cs,
          ),
          const SizedBox(height: 8),
          _feeRow(
            widget.isAr
                ? 'المجموع شامل ضريبة القيمة المضافة 5٪'
                : 'Subtotal incl. 5% VAT',
            _feeAmount(subtotal, cs),
            cs,
          ),
          const SizedBox(height: 8),
          _feeRow(
            widget.isAr
                ? 'نسبة التسويق $feePctLabel من المجموع الإجمالي المستحق'
                : 'Marketing rate $feePctLabel of total due',
            _feeAmount(fee, cs),
            cs,
          ),
          const Divider(height: 22),
          _feeRow(
            widget.isAr ? 'الإجمالي المستحق' : 'Total due',
            _feeAmount(total, cs, emphasize: true),
            cs,
            emphasize: true,
          ),
        ],
      ),
    );
  }

  /// بطاقة موحَّدة: صورة العقار في الأعلى ثم البيانات (عمودان: يمين/يسار).
  /// تستبدل البانر القديم ذي النصوص فوق الصورة.
  Widget _buildPropertySnapshot(ColorScheme cs) {
    final r = _request;
    if (r == null) return const SizedBox.shrink();
    final lp = _linkedProperty;

    final title = (lp?['title'] ?? r['title'] ?? '').toString().trim();
    final city = (lp?['city'] ?? r['city'] ?? '').toString().trim();
    final loc = [
      (lp?['location'] ?? r['location'] ?? '').toString().trim(),
      (lp?['address_line'] ?? r['address_line'] ?? '').toString().trim(),
      (r['district'] ?? '').toString().trim(),
    ].where((s) => s.isNotEmpty).join(' · ');
    final code = (lp?['listing_public_code'] ?? '').toString().trim();
    final mediaRow = ListingMediaHydration.resolveRow(
      property: lp,
      request: r,
    );
    final deedNumber = (mediaRow['deed_number'] ?? '').toString().trim();
    final deedDate = DateTime.tryParse(
      (mediaRow['deed_date'] ?? '').toString(),
    );
    final payload = r['payload_json'] is Map
        ? Map<String, dynamic>.from(r['payload_json'] as Map)
        : r['payload'] is Map
            ? Map<String, dynamic>.from(r['payload'] as Map)
            : const <String, dynamic>{};
    final ownerName = (r['request_owner_full_name'] ??
            r['preview_owner_full_name'] ??
            r['owner_full_name'] ??
            r['request_owner_legal_name'] ??
            r['preview_owner_legal_name'] ??
            r['owner_legal_name'] ??
            r['request_owner_name'] ??
            r['preview_owner_name'] ??
            r['owner_name'] ??
            payload['owner_full_name'] ??
            payload['owner_name'] ??
            payload['full_name'] ??
            '')
        .toString()
        .trim();
    // عناصر العمودين: نُرتّب البيانات يمين/يسار بدل التكديس فوق بعض.
    final entries = <_SnapshotEntry>[];
    if (title.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.title_outlined,
        label: ListingWorkflowCopy.t(widget.isAr, 'العنوان', 'Title'),
        value: title,
      ));
    }
    if (city.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.location_city_outlined,
        label: ListingWorkflowCopy.t(widget.isAr, 'المدينة', 'City'),
        value: city,
      ));
    }
    if (loc.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.map_outlined,
        label:
            ListingWorkflowCopy.t(widget.isAr, 'الموقع والعنوان', 'Location'),
        value: loc,
      ));
    }
    if (ownerName.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.person_outline,
        label: ListingWorkflowCopy.t(widget.isAr, 'صاحب الإعلان', 'Advertiser'),
        value: ownerName,
      ));
    }
    if (code.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.qr_code_2_outlined,
        label: ListingWorkflowCopy.t(widget.isAr, 'رقم الإعلان', 'Listing no.'),
        value: code,
      ));
    }
    if (deedNumber.isNotEmpty) {
      entries.add(_SnapshotEntry(
        icon: Icons.verified_outlined,
        label: ListingWorkflowCopy.t(widget.isAr, 'رقم الصك', 'Deed number'),
        value: deedNumber,
      ));
    }
    if (deedDate != null) {
      entries.add(_SnapshotEntry(
        icon: Icons.event_outlined,
        label: ListingWorkflowCopy.t(widget.isAr, 'تاريخ الصك', 'Deed date'),
        value: DateHelper.fmtCivilDate(deedDate.toLocal(), isAr: widget.isAr),
      ));
    }
    // لا نُكرّر «قيمة العقار» هنا — تظهر في تفصيل الفاتورة أسفل اللوحة.

    return RepaintBoundary(
      child: Material(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ListingMediaPreview(
              mediaRow: ListingMediaHydration.resolveRow(
                property: lp,
                request: r,
              ),
              isAr: widget.isAr,
              mediaOwnerKey: widget.requestId,
              aspectRatio: 16 / 9,
              maxHeight: 280,
              emptyChild: ColoredBox(
                color: _brandTeal.withValues(alpha: 0.12),
                child: const BrandingLogoImage(
                  fit: BoxFit.cover,
                  errorIcon: Icons.apartment_rounded,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ListingWorkflowCopy.t(
                      widget.isAr,
                      'ملخص سريع للعقار',
                      'Property snapshot',
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildSnapshotGrid(entries, cs),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شبكة عمودين (يمين/يسار) للبيانات. على الشاشات الضيقة جداً تتحوّل لعمود
  /// واحد كي لا تُكسّر النصوص.
  Widget _buildSnapshotGrid(
    List<_SnapshotEntry> entries,
    ColorScheme cs,
  ) {
    if (entries.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (_, c) {
        final mw = c.maxWidth.isFinite && c.maxWidth > 0 ? c.maxWidth : 400.0;
        final twoCols = mw >= 340;
        const gap = 10.0;
        if (!twoCols) {
          return Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const SizedBox(height: gap),
                _snapshotTile(entries[i], cs),
              ],
            ],
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < entries.length; i += 2) {
          final left = entries[i];
          final right = (i + 1 < entries.length) ? entries[i + 1] : null;
          rows.add(
            Padding(
              padding: EdgeInsets.only(top: rows.isEmpty ? 0 : gap),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _snapshotTile(left, cs)),
                  const SizedBox(width: gap),
                  Expanded(
                    child: right == null
                        ? const SizedBox.shrink()
                        : _snapshotTile(right, cs),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }

  Widget _snapshotTile(_SnapshotEntry e, ColorScheme cs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(e.icon, size: 18, color: _brandTeal),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              if (e.valueWidget != null)
                e.valueWidget!
              else
                Text(
                  e.value ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    height: 1.3,
                    color: cs.onSurface,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wf = _wfCtx;
    final blocked = _blockedExplanation();
    final autoBase = _basePropertySar;

    Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 24),
        child: PropertyCardSkeleton(),
      );
    } else if (_loadError != null) {
      body = Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: cs.error),
            const SizedBox(height: 10),
            Text(
              ListingWorkflowCopy.loadFailedTitle(widget.isAr),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            SelectableText(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: Text(ListingWorkflowCopy.btnRetry(widget.isAr)),
            ),
          ],
        ),
      );
    } else {
      // عند التضمين داخل صفحة قابلة للتمرير (مثل MarketerRequestDetailsPage)
      // نُعطّل الـScrollView الداخلي لتجنّب التداخل والتعطّل عند السحب.
      final slack = AppKeyboardInset.scrollContentBottomOf(context);
      final EdgeInsets contentPadding = widget.useInnerScroll
          ? EdgeInsets.fromLTRB(20, 0, 20, 28 + slack)
          : EdgeInsets.only(bottom: slack);
      final innerContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showDragHandle) ...[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(
              ListingWorkflowCopy.t(
                widget.isAr,
                _photographyRequired
                    ? 'إرسال عرض تسويق وتصوير'
                    : 'إرسال عرض تسويقي',
                _photographyRequired
                    ? 'Send marketing and photography offer'
                    : 'Send marketing offer',
              ),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            const SizedBox(height: 8),
          ],
          if (wf != null) ...[
            Text(
              widget.isAr ? wf.statusLabelAr : wf.statusLabelEn,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: _brandTeal,
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),

          // ---------------------------------------------------------------
          // مسارات العرض الثلاثة:
          //
          // (1) المالك اختار مسوّقاً آخر: لا فائدة من تقديم/تجديد عرض، نُخفي
          //     ملخّص الأتعاب وحقل العرض والزر تماماً ونعرض إشعاراً واحداً.
          // (2) لدى المسوّق عرض حيّ: نُخفي حقل العرض وزر «إرسال العرض»،
          //     ونعرض حالة العرض + زر «إشعار آخر» (مفعَّل بعد 48 ساعة).
          // (3) لا يوجد عرض حيّ بعد: المسار الأصلي — ملخص الأتعاب + حقل
          //     ملاحظات + زر إرسال العرض.
          //
          // ملاحظة: شاشة المسوّق تعرض هذه المنطقة كما هي بعد أن يُتيح المالك
          // فرصة ثانية بعد انقضاء 72 ساعة (تُرجع الحالة لـ waiting_marketers
          // وتُسحب العروض القديمة، فيختفي _liveOffer ويُعاد إظهار الحقل).
          // ---------------------------------------------------------------
          if (_ownerSelectedOtherMarketer)
            _noticeCard(
              cs: cs,
              icon: Icons.info_outline,
              background: cs.surfaceContainerHighest.withValues(alpha: 0.6),
              iconColor: cs.onSurfaceVariant,
              text: widget.isAr
                  ? 'تم اختيار مسوّق آخر لهذا الطلب. لا تظهر هنا أي أزرار أو حقول حتى يُعيد المالك الطلب للسوق ويمنحك فرصة جديدة بعد 72 ساعة.'
                  : 'Another marketer has been selected for this request. Buttons and fields are hidden until the owner re-opens the request to the market after 72 hours.',
            )
          else if (_hasLiveOffer) ...[
            _buildLiveOfferStatusCard(cs, blocked),
            const SizedBox(height: 10),
            _buildLastCallSection(cs),
          ] else ...[
            if (blocked != null)
              _noticeCard(
                cs: cs,
                icon: Icons.info_outline,
                background: cs.errorContainer.withValues(alpha: 0.35),
                iconColor: cs.error,
                text: blocked,
              ),
            if (blocked != null) const SizedBox(height: 14),
            if (autoBase <= 0)
              _noticeCard(
                cs: cs,
                icon: appGlyph(Icons.warning_amber_rounded),
                background: cs.errorContainer.withValues(alpha: 0.35),
                iconColor: cs.error,
                text: ListingWorkflowCopy.t(
                  widget.isAr,
                  'سعر العقار غير مضبوط في الطلب. يجب على المالك تحديد السعر أولاً، ثم يمكنك إرسال العرض تلقائياً.',
                  'Property price is missing on this request. The owner must set it first, then you can submit the offer automatically.',
                ),
              ),
            const SizedBox(height: 18),
            Text(
              ListingWorkflowCopy.t(
                widget.isAr,
                'كيف يظهر اسمك للمالك عند تقديم العرض',
                'How your name appears to the owner on this offer',
              ),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              ListingWorkflowCopy.t(
                widget.isAr,
                'الاسم الرباعي أو اسم المكتب/المؤسسة/الشركة، أو الاسم المستعار. رقم الجوال وواتساب والدردشة لا يظهران إلا بعد موافقة المالك للمسوّق المختار فقط، وحتى النشر أو انتهاء مهلة 72 ساعة.',
                'Official quad / office / institution / company name, or an alias. Phone and chat stay hidden until the owner accepts — then in contracting and permit tabs.',
              ),
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Builder(
              builder: (context) {
                final hasAlias = _offerAliasName.trim().isNotEmpty;
                final source = hasAlias
                    ? _offerNameSource
                    : PublicNameSource.official;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasAlias)
                      SegmentedButton<PublicNameSource>(
                        segments: [
                          ButtonSegment(
                            value: PublicNameSource.official,
                            label: Text(
                              widget.isAr ? 'المعتمد' : 'Official',
                              maxLines: 1,
                            ),
                          ),
                          ButtonSegment(
                            value: PublicNameSource.display,
                            label: Text(
                              widget.isAr ? 'المستعار' : 'Alias',
                              maxLines: 1,
                            ),
                          ),
                        ],
                        selected: {source},
                        onSelectionChanged: (s) {
                          if (s.isEmpty) return;
                          setState(() => _offerNameSource = s.first);
                        },
                      )
                    else
                      Text(
                        widget.isAr ? 'المعتمد' : 'Official',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      source == PublicNameSource.official
                          ? (widget.isAr
                              ? 'سيظهر: ${_offerOfficialName.trim().isEmpty ? '—' : _offerOfficialName}'
                              : 'Shows: ${_offerOfficialName.trim().isEmpty ? '—' : _offerOfficialName}')
                          : (widget.isAr
                              ? 'سيظهر: ${_offerAliasName.trim()}'
                              : 'Shows: ${_offerAliasName.trim()}'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            if (_listingInvoice != null) ...[
              ListingPricingBreakdown(
                invoice: ListingInvoiceModel(
                  enteredPrice: _listingInvoice!.enteredPrice,
                  priceIncludesVat: _listingInvoice!.priceIncludesVat,
                  vatRate: _listingInvoice!.vatRate,
                  commissionKind: _listingInvoice!.commissionKind,
                  commissionRate: _listingInvoice!.commissionRate,
                  commissionAmount: _listingInvoice!.commissionAmount,
                  marketerOfferSar: _marketerCommissionSar,
                ),
                isAr: widget.isAr,
              ),
              const SizedBox(height: 14),
            ],
            if (_commissionFromMarketer) ...[
              AqarTextField(
                controller: _marketerCommission,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: widget.isAr
                      ? 'عمولتك لهذا الإعلان'
                      : 'Your commission for this listing',
                  helperText: widget.isAr
                      ? 'تظهر ضمن تفصيل السعر بعد اختيارك، وفي الفاتورة حتى النشر.'
                      : 'Shown in the price detail after you are chosen, and on the invoice through publish.',
                  suffixIcon: AqarCurrencyMark(
                    isAr: widget.isAr,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 40,
                    maxWidth: 56,
                    maxHeight: 40,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            AqarTextField(
              controller: _notes,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 3,
              maxLines: 6,
              maxLength: 400,
              decoration: InputDecoration(
                labelText: ListingWorkflowCopy.offerNotesToOwnerLabel(
                  widget.isAr,
                ),
                hintText: ListingWorkflowCopy.offerNotesToOwnerHint(
                  widget.isAr,
                ),
                alignLabelWithHint: true,
              ),
            ),
            if (_photographyRequired) ...[
              const SizedBox(height: 14),
              _noticeCard(
                cs: cs,
                icon: Icons.photo_camera_outlined,
                background: cs.tertiaryContainer.withValues(alpha: 0.55),
                iconColor: cs.onTertiaryContainer,
                text: widget.isAr
                    ? 'هذا الطلب يتضمن التصوير. أدخل أتعاب التصوير وتفاصيل تنفيذه بشكل منفصل عن عرض التسويق.'
                    : 'Photography is required. Enter its fee and delivery details separately from the marketing offer.',
              ),
              const SizedBox(height: 10),
              AqarTextField(
                controller: _photographyAmount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: widget.isAr
                      ? 'أتعاب التصوير'
                      : 'Photography fee',
                  suffixIcon: AqarCurrencyMark(
                    isAr: widget.isAr,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AqarTextField(
                controller: _photographyNotes,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: widget.isAr
                      ? 'تفاصيل الصور والفيديو والجولة وموعد التسليم'
                      : 'Media scope and delivery timing',
                ),
              ),
            ],
          ],
        ],
      );

      final scroll = SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: contentPadding,
        child: innerContent,
      );
      body = Form(
        key: _formKey,
        child: widget.useInnerScroll
            ? Column(
                children: [
                  Expanded(child: scroll),
                  _submitFooter(),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(padding: contentPadding, child: innerContent),
                  _submitFooter(),
                ],
              ),
      );
    }

    return Directionality(
      textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
      child: body,
    );
  }

  /// بطاقة إشعار موحَّدة (تجنّب تكرار `Material(...)` في كل مكان).
  Widget _noticeCard({
    required ColorScheme cs,
    required IconData icon,
    required Color background,
    required Color iconColor,
    required String text,
  }) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color: cs.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// بطاقة حالة العرض الحيّ — تُعرض حين يكون للمسوّق عرض نشط في هذه الجولة.
  Widget _buildLiveOfferStatusCard(ColorScheme cs, String? blocked) {
    final text =
        blocked ?? ListingWorkflowCopy.marketerOfferAlreadyInRound(widget.isAr);
    return _noticeCard(
      cs: cs,
      icon: Icons.check_circle_outline,
      background: cs.primaryContainer.withValues(alpha: 0.4),
      iconColor: cs.primary,
      text: text,
    );
  }

  /// قسم زر «إشعار آخر للمالك» — يحلّ محلّ زر «إرسال العرض» بعد التقديم.
  /// قواعد العرض:
  ///   • يظهر فقط عند وجود عرض حيّ ولم يَختَر المالك مسوّقاً آخر.
  ///   • مُعطَّل قبل مرور 48 ساعة على آخر تواصل، مع توضيح المدة المتبقّية.
  ///   • بعد 48 ساعة: مُفعَّل ويُجدّد العرض تلقائياً عبر RPC.
  Widget _buildLastCallSection(ColorScheme cs) {
    final ready = _lastCallReady;
    if (!ready) return const SizedBox.shrink();
    final remaining = _lastCallRemaining;
    final count = (_liveOffer?['last_call_count'] as num?)?.toInt() ?? 0;

    final label = ready
        ? (count > 0
            ? ListingWorkflowCopy.t(
                widget.isAr,
                'تنبيه آخر (${count + 1})',
                'Another reminder (${count + 1})',
              )
            : ListingWorkflowCopy.t(
                widget.isAr,
                'تنبيه آخر',
                'Another reminder',
              ))
        : ListingWorkflowCopy.t(
            widget.isAr,
            'تنبيه آخر',
            'Another reminder',
          );

    final hint = ready
        ? ListingWorkflowCopy.t(
            widget.isAr,
            'تذكير للمالك بأن عرضك ما زال بانتظاره.',
            'A reminder that your offer is still waiting.',
          )
        : (remaining != null && remaining > Duration.zero
            ? ListingWorkflowCopy.t(
                widget.isAr,
                'يمكنك إرسال «تنبيه آخر» بعد ${_formatRemaining(remaining)}.',
                'You can send another reminder in ${_formatRemaining(remaining)}.',
              )
            : ListingWorkflowCopy.t(
                widget.isAr,
                'يظهر «تنبيه آخر» بعد 24 ساعة أو بعد انقضاء المهلة.',
                'Another reminder appears after 24 hours or when the window ends.',
              ));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: (!ready || _sendingLastCall)
              ? null
              : () => unawaited(_sendLastCall()),
          icon: _sendingLastCall
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.notifications_active_outlined),
          style: FilledButton.styleFrom(
            backgroundColor: ready ? _brandTeal : cs.outlineVariant,
            foregroundColor: ready ? Colors.white : cs.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          label: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          hint,
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// حوار منبثق متمركز — مناسب للويب والجوال.
Future<void> showMarketingOfferSubmitSheet(
  BuildContext context, {
  required String requestId,
  String? inviteId,
  required bool isAr,
  Future<void> Function()? onAfterSubmit,
  double? propertyBaseSarHint,
}) async {
  final sb = Supabase.instance.client;
  if (sb.auth.currentUser == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr ? 'سجّل الدخول لإتمام الصفقة.' : 'Sign in to complete a deal.',
          ),
        ),
      );
    }
    return;
  }
  if (!await SubscriptionGateHelper.ensure(
    context,
    isAr: isAr,
    action: SubscriptionGateAction.marketingPaidWorkflow,
    onGoSubscribe: () async {
      if (!context.mounted) return;
      final (at, oid) =
          await MarketingSubscriptionAccess.loadBillingContext(sb);
      if (!context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/marketingOffer/subscriptions'),
          builder: (_) => SubscriptionsRootScreen(
            lang: isAr ? 'ar' : 'en',
            accountType: at,
            organizationId: oid,
            embedAppBar: false,
          ),
        ),
      );
      if (context.mounted) {
        await SubscriptionGateHelper.refresh(context, force: true);
      }
    },
  )) {
    return;
  }

  final profile = await ProfileComplianceService.loadProfileRow(sb);
  if (profile == null) {
    if (context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const SettingsPage(),
        ),
      );
    }
    return;
  }
  final displayName = (profile['username'] ?? '').toString().trim();
  if (displayName.isEmpty) {
    if (context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const SettingsPage(),
        ),
      );
    }
    return;
  }
  if (AccountCompletionService.needsUnifiedNationalCompletion(profile)) {
    if (context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const SettingsPage(),
        ),
      );
    }
    return;
  }
  final at = profile['account_type']?.toString();
  if (AccountCompletionService.accountTypeNeedsUnifiedNational(at) &&
      ProfileComplianceService.needsSignature(profile)) {
    if (!context.mounted) return;
    final lang = isAr ? 'ar' : 'en';
    final choice = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isAr ? 'اكتمال الملف' : 'Complete profile',
        ),
        content: Text(
          isAr
              ? 'يلزم إدخال الرقم الوطني الموحّد (700…) والتوقيع الرسمي قبل إتمام الصفقة. اختر أيهما تريد إكماله أولاً.'
              : 'You need the unified national number (700…) and your official signature before completing a deal. Choose which to complete first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'unified'),
            child: Text(isAr ? 'الرقم الموحّد' : 'Unified number'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'signature'),
            child: Text(isAr ? 'التوقيع' : 'Signature'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isAr ? 'إلغاء' : 'Cancel'),
          ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'unified') {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
      );
    } else if (choice == 'signature') {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (sigCtx) => ProfileSignatureGateScreen(
            lang: lang,
            onDone: () => Navigator.of(sigCtx).pop(),
          ),
        ),
      );
    }
    return;
  }

  if (ProfileComplianceService.needsSignature(profile)) {
    if (!context.mounted) return;
    final lang = isAr ? 'ar' : 'en';
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (sigCtx) => ProfileSignatureGateScreen(
          lang: lang,
          onDone: () => Navigator.of(sigCtx).pop(),
        ),
      ),
    );
    return;
  }

  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final mq = MediaQuery.of(ctx);
      final w = mq.size.width;
      final h = mq.size.height;
      final padding = MediaQuery.paddingOf(ctx);
      final availableH = (h - padding.vertical).clamp(240.0, 2000.0);
      final sidePad = w < 400 ? 10.0 : 20.0;
      final landscape = w > h;
      final maxW = math.min(landscape ? 920.0 : 560.0, w - sidePad * 2);
      final maxH = math.min(availableH * (landscape ? 0.96 : 0.92), 820.0);
      return Dialog(
        insetPadding: EdgeInsets.fromLTRB(sidePad, 10, sidePad, 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: maxW,
          height: maxH,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: Theme.of(ctx)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.4),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          ListingWorkflowCopy.t(
                            isAr,
                            'إرسال عرض تسويقي',
                            'Send marketing offer',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                          textAlign: isAr ? TextAlign.right : TextAlign.left,
                        ),
                      ),
                      AppPageCloseButton(
                        tooltip: ListingWorkflowCopy.t(isAr, 'إغلاق', 'Close'),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: MarketingOfferSubmitPanel(
                  requestId: requestId,
                  inviteId: inviteId,
                  isAr: isAr,
                  showDragHandle: false,
                  propertyBaseSarHint: propertyBaseSarHint,
                  onSuccess: () {
                    Navigator.of(ctx).pop();
                    onAfterSubmit?.call();
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// عنصر بيان في «ملخص سريع للعقار» (يمين/يسار).
class _SnapshotEntry {
  _SnapshotEntry({
    required this.icon,
    required this.label,
    this.value,
    this.valueWidget,
  }) : assert(value != null || valueWidget != null);

  final IconData icon;
  final String label;
  final String? value;
  final Widget? valueWidget;
}
