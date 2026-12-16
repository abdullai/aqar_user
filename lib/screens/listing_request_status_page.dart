import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import '../core/utils/date_helper.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/listing/property_listing_display.dart';
import '../core/listing/listing_media_urls.dart';
import '../core/listing/deed_row_meta.dart';
import '../core/branding/branding_logo_image.dart';
import '../core/input/input_normalizers.dart';
import '../core/workflow/listing_workflow_copy.dart';
import '../core/workflow/listing_post_publish_ui_helper.dart';
import '../core/workflow/listing_workflow_ui_context.dart';
import '../core/workflow/listing_workflow_stage.dart';
import '../core/workflow/permit_owner_window.dart';
import '../services/marketing_workflow_automation_service.dart';
import '../core/navigation/post_auth_navigation.dart';
import 'submit_permits_page.dart';
import 'owner_offers_page.dart';
import '../models/property.dart';
import '../services/marketing_flow_service.dart';
import '../services/contract_pdf_service.dart';
import '../core/notifications/hub_workflow_sound.dart';
import '../core/haptics/app_haptics.dart';
import 'listing_contract_chat_page.dart';
import '../widgets/app_logo_loading.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/app_confirm_dialog.dart';
import '../widgets/listing/listing_data_fingerprint_strip.dart';
import '../widgets/listing/request_summary_table.dart';
import '../widgets/listing_pricing_breakdown.dart';
import '../core/marketing/marketing_workflow_ui_config.dart';
import '../widgets/listing_workflow_progress_strip.dart';
import '../widgets/my_page_cover_gallery.dart';
import '../shared/core/supabase_schema_selects.dart';
import '../core/utils/app_money.dart';
import '../core/utils/owner_display_lookup.dart';
import 'property_details_page.dart' as details;

class ListingRequestStatusPage extends StatefulWidget {
  final String requestId;
  final String lang;

  const ListingRequestStatusPage({
    super.key,
    required this.requestId,
    required this.lang,
  });

  @override
  State<ListingRequestStatusPage> createState() =>
      _ListingRequestStatusPageState();
}

class _ListingRequestStatusPageState extends State<ListingRequestStatusPage> {
  final _sb = Supabase.instance.client;
  late final MarketingFlowService _flow = MarketingFlowService(_sb);

  Map<String, dynamic>? _row;
  Map<String, dynamic>? _contract;
  String? _publishedPropertyId;
  bool _loading = true;
  String? _err;
  bool _relistBusy = false;
  bool _contractBusy = false;
  bool _permitBusy = false;
  bool _ackRegulatoryBusy = false;
  int _liveOfferCount = 0;
  bool _permitActionBusy = false;

  /// بيانات مدمجة من `payload_json` لعرض الصور والمساحة ونوع العقار.
  Map<String, dynamic> _payloadDetail = {};

  /// صف عقار مرتبط بنفس `request_id` (إن وُجد) لاستكمال العرض.
  Map<String, dynamic>? _propPreview;

  /// أحدث صف تصريح مرتبط بالطلب (للتحقق من حزمة REGA قبل النشر في الواجهة).
  Map<String, dynamic>? _latestPermit;

  /// العرض المقبول/المحدد لهذا الطلب فقط (مبلغ عمولة التسويق المعروض للمالك).
  Map<String, dynamic>? _selectedOffer;

  List<String> _heroImageUrls = const [];
  String? _heroVideoUrl;
  bool _coverPrefersVideo = false;

  /// اسم المعلن للعرض الداخلي (لوحة المسوق/المالك).
  String _ownerDisplayName = '';

  bool get _isAr => widget.lang == 'ar';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });

    try {
      final r = await _sb
          .from('listing_requests')
          .select(SupabaseSchemaSelects.listingRequestsLookup)
          .eq('id', widget.requestId)
          .maybeSingle();

      if (r == null) {
        if (!mounted) return;
        setState(() {
          _err = _isAr
              ? 'تعذر تحميل الطلب. قد يكون غير موجود أو ليست لديك صلاحية عرضه (سياسات RLS في Supabase).'
              : 'Could not load this request. It may not exist or your account may lack access (Supabase RLS).';
          _loading = false;
        });
        return;
      }

      final rowMap = Map<String, dynamic>.from(r);

      final payload = <String, dynamic>{};
      void mergePayload(dynamic v) {
        if (v is Map) {
          payload.addAll(Map<String, dynamic>.from(v));
          return;
        }
        if (v is String && v.trim().isNotEmpty) {
          try {
            final d = jsonDecode(v);
            if (d is Map) {
              payload.addAll(Map<String, dynamic>.from(d));
            }
          } catch (_) {}
        }
      }

      mergePayload(rowMap['payload_json']);
      mergePayload(rowMap['payload']);

      Map<String, dynamic>? propPreview;
      String? publishedPid;
      try {
        final pr = await _sb
            .from('properties')
            .select(SupabaseSchemaSelects.propertiesPreviewByRequestId)
            .eq('request_id', widget.requestId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (pr != null) {
          propPreview = Map<String, dynamic>.from(pr);
          publishedPid = (propPreview['id'] ?? '').toString().trim();
          if (publishedPid.isEmpty) publishedPid = null;
        }
      } catch (_) {}

      final bucket = _sb.storage.from('property-images');
      String toPublic(String path) {
        final p = path.trim();
        if (p.isEmpty) return '';
        return p.startsWith('http://') || p.startsWith('https://')
            ? p
            : bucket.getPublicUrl(p);
      }

      final urls = <String>[];
      void addUrl(String u) {
        final s = u.trim();
        if (s.isEmpty) return;
        if (!urls.contains(s)) urls.add(s);
      }

      if (propPreview != null) {
        final propMap = Map<String, dynamic>.from(propPreview);
        try {
          final p = Property.fromJson(propMap);
          for (final im in p.images) {
            addUrl(toPublic(im));
          }
        } catch (_) {}
      }

      void addPathsFromPayload(dynamic raw) {
        if (raw is! List) return;
        for (final e in raw) {
          addUrl(toPublic(e.toString()));
        }
      }

      for (final key in const [
        'request_image_paths',
        'image_paths',
        'image_urls',
        'images',
      ]) {
        addPathsFromPayload(payload[key]);
      }
      final prim = (payload['primary_image'] ?? payload['primaryImage'] ?? '')
          .toString()
          .trim();
      if (prim.isNotEmpty) addUrl(toPublic(prim));

      var ownerName = '';
      final oid = (rowMap['owner_id'] ?? '').toString().trim();
      if (oid.isNotEmpty) {
        try {
          ownerName = await fetchOwnerDisplayName(
            _sb,
            ownerUserId: oid,
            isAr: widget.lang == 'ar',
          );
        } catch (_) {}
      }

      Map<String, dynamic>? cRow;
      final cid = (rowMap['contract_id'] ?? '').toString().trim();
      if (cid.isNotEmpty) {
        try {
          cRow = await _flow.contractById(cid);
        } catch (_) {
          cRow = null;
        }
      }

      Map<String, dynamic>? permitRow;
      try {
        final pr = await _sb
            .from('listing_permits')
            .select('id,status,payload,permit_no,marketer_id,created_at')
            .eq('request_id', widget.requestId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (pr != null) {
          permitRow = Map<String, dynamic>.from(pr);
        }
      } catch (_) {}

      Map<String, dynamic>? selectedOffer;
      try {
        final soid = (rowMap['selected_offer_id'] ?? '').toString().trim();
        if (soid.isNotEmpty) {
          final o = await _sb
              .from('listing_offers')
              .select('id,request_id,offer_amount,price,status')
              .eq('id', soid)
              .eq('request_id', widget.requestId)
              .maybeSingle();
          if (o != null) selectedOffer = Map<String, dynamic>.from(o);
        }
        if (selectedOffer == null) {
          final o = await _sb
              .from('listing_offers')
              .select('id,request_id,offer_amount,price,status')
              .eq('request_id', widget.requestId)
              .inFilter('status', const [
                'owner_accepted',
                'accepted',
                'selected',
              ])
              .order('updated_at', ascending: false)
              .limit(1)
              .maybeSingle();
          if (o != null) selectedOffer = Map<String, dynamic>.from(o);
        }
      } catch (_) {}

      String? heroVideo;
      var coverVid = false;
      if (propPreview != null) {
        try {
          final p = Property.fromJson(Map<String, dynamic>.from(propPreview));
          heroVideo = ListingMediaUrls.videoPlayableUrl(_sb, p.videoUrl);
          coverVid = p.coverPrimaryPrefersVideo;
        } catch (_) {}
      }
      heroVideo ??= ListingMediaUrls.videoPlayableUrl(
        _sb,
        (payload['request_video_path'] ?? payload['video_url'] ?? '').toString(),
      );
      final lg = payload['listing_guidance'];
      if (lg is Map) {
        coverVid = (lg['cover_primary'] ?? '').toString().toLowerCase() ==
                'video' ||
            coverVid;
      }

      var liveOffers = 0;
      try {
        final offerRows = await _sb
            .from('listing_offers')
            .select('id,status')
            .eq('request_id', widget.requestId);
        for (final raw in (offerRows as List)) {
          if (raw is! Map) continue;
          final st = (raw['status'] ?? '').toString().toLowerCase().trim();
          if (const {
            'submitted',
            'pending',
            'owner_accepted',
            'accepted',
            'selected',
          }.contains(st)) {
            liveOffers++;
          }
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _liveOfferCount = liveOffers;
        _row = rowMap;
        _contract = cRow;
        _publishedPropertyId = publishedPid;
        _payloadDetail = payload;
        _propPreview = propPreview;
        _heroImageUrls = urls;
        _heroVideoUrl = heroVideo;
        _coverPrefersVideo = coverVid;
        _ownerDisplayName = ownerName;
        _latestPermit = permitRow;
        _selectedOffer = selectedOffer;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Directionality(
      textDirection: _isAr ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: Navigator.canPop(context)
              ? AppPageCloseButton(
                  isArabic: _isAr,
                )
              : null,
          title: Text(_isAr ? 'حالة طلب التسويق' : 'Request Status'),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _loading
                ? const Center(child: AppLogoLoading())
                : _err != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isAr ? 'حدث خطأ' : 'Error',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 8),
                          Text(_err!, style: TextStyle(color: cs.error)),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: Text(_isAr ? 'إعادة المحاولة' : 'Retry'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_row != null && _needsOwnerRegulatoryAck(_row!))
                            _ownerRegulatoryAckBanner(cs),
                          Expanded(child: _buildBody()),
                        ],
                      ),
          ),
        ),
      ),
    );
  }

  bool _canRelistForMarketing() {
    if (_row == null) return false;
    return ListingWorkflowUiContext.fromListingRequest(
      Map<String, dynamic>.from(_row!),
    ).showOwnerRelist;
  }

  Future<void> _relistForMarketing() async {
    final opts = <String, dynamic>{'allow': false};
    final confirm = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setLocal) {
          return AlertDialog(
            title: Text(_isAr ? 'إعادة طرحه للتسويق' : 'Relist for marketing'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isAr
                      ? 'سيتم فتح الطلب لعروض مسوقين جدد حسب الجولة التالية.'
                      : 'The request will reopen for new marketer offers.',
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _isAr
                        ? 'السماح للمسوقين السابقين بالتقديم'
                        : 'Allow previous marketers to submit again',
                  ),
                  value: opts['allow'] == true,
                  onChanged: (v) => setLocal(() => opts['allow'] = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(_isAr ? 'إلغاء' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(_isAr ? 'تأكيد' : 'Confirm'),
              ),
            ],
          );
        },
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _relistBusy = true);
    try {
      await _flow.relistListingRequestForMarketing(
        requestId: widget.requestId,
        allowPreviousMarketersRetry: opts['allow'] == true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.snackRelistSuccess(_isAr))),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(ListingWorkflowCopy.rpcFailedFriendly(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _relistBusy = false);
    }
  }

  bool _isOwner(Map<String, dynamic> row) {
    final u = (_sb.auth.currentUser?.id ?? '').trim();
    return u.isNotEmpty && u == (row['owner_id'] ?? '').toString().trim();
  }

  /// طلبات قديمة: owner_regulatory_ack_at فارغ — يحتاج المالك إقراراً تنظيمياً لمرة واحدة.
  /// الطلبات الجديدة تُملأ تلقائياً من التطبيق/المحفّز ولا تمر هنا.
  bool _needsOwnerRegulatoryAck(Map<String, dynamic> row) {
    if (!_isOwner(row)) return false;
    final v = row['owner_regulatory_ack_at'];
    if (v == null) return true;
    return v.toString().trim().isEmpty;
  }

  Future<void> _onOwnerRegulatoryAck() async {
    setState(() => _ackRegulatoryBusy = true);
    try {
      await _flow.ownerAckListingRequestRegulatoryAck(
        requestId: widget.requestId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isAr ? 'تم تسجيل الإقرار' : 'Acknowledgment saved'),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ListingWorkflowCopy.rpcFailedFriendly(_isAr, e)),
        ),
      );
    } finally {
      if (mounted) setState(() => _ackRegulatoryBusy = false);
    }
  }

  Widget _ownerRegulatoryAckBanner(ColorScheme cs) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: cs.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isAr
                  ? 'مطلوب إقرار تنظيمي (طلب قديم)'
                  : 'Regulatory acknowledgment (legacy request)',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            ),
            const SizedBox(height: 8),
            Text(
              _isAr
                  ? 'طلبات الإعلان الجديدة لا تحتاج هذه الخطوة. هذا الطلب أقدم من حدّ الترحيل ويحتاج تأكيداً واحداً منك قبل المتابعة.'
                  : 'New listing requests skip this. This request predates compliance backfill and needs a one-time acknowledgment.',
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _ackRegulatoryBusy ? null : _onOwnerRegulatoryAck,
              child: _ackRegulatoryBusy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isAr ? 'أقر وأتابع' : 'Acknowledge and continue'),
            ),
          ],
        ),
      ),
    );
  }

  bool _isPartyMarketer(Map<String, dynamic> row) {
    final u = (_sb.auth.currentUser?.id ?? '').trim();
    if (u.isEmpty) return false;
    final mid = (row['selected_marketer_id'] ?? row['marketer_id'] ?? '')
        .toString()
        .trim();
    return u == mid;
  }

  bool _regaPermitPackageReady(Map<String, dynamic>? permit) {
    if (permit == null) return false;
    final pn = (permit['permit_no'] ?? '').toString().trim();
    if (pn.isEmpty) return false;
    final raw = permit['payload'];
    Map<String, dynamic> m = {};
    if (raw is Map) {
      m = Map<String, dynamic>.from(raw);
    }
    final qr = (m['ad_qr_storage_path'] ?? '').toString().trim();
    final pdf = (m['rega_pdf_storage_path'] ?? '').toString().trim();
    return qr.isNotEmpty || pdf.isNotEmpty;
  }

  /// العقد «موقَّع» إذا كانت الحالة signed أو وُجد توقيع الطرفين.
  bool _contractIsSigned(Map<String, dynamic> c) {
    final st = (c['status'] ?? '').toString().toLowerCase().trim();
    if (st == 'signed') return true;
    return _contractRowFullySigned(c);
  }

  /// النشر من العقد — للمسوّق فقط؛ المالك لا ينشر الإعلان العام.
  bool _canPublishFromContract(
      Map<String, dynamic> row, Map<String, dynamic> c) {
    final u = (_sb.auth.currentUser?.id ?? '').trim();
    if (u.isEmpty) return false;
    if (!_contractIsSigned(c)) return false;
    final stage = ListingWorkflowStage.resolve(
      workflowStage: (row['workflow_stage'] ?? '').toString(),
      legacyStatus: (row['status'] ?? '').toString(),
      publishedAt: null,
    );
    if (stage == ListingWorkflowStage.published ||
        stage == ListingWorkflowStage.reserved) {
      return false;
    }
    if (stage == ListingWorkflowStage.permitPending ||
        stage == ListingWorkflowStage.permitIssued) {
      return false;
    }
    final mid = (c['marketer_id'] ??
            row['selected_marketer_id'] ??
            '')
        .toString()
        .trim();
    return u == mid;
  }

  bool _ownerPastContractSign(Map<String, dynamic> row) {
    if (!_isOwner(row)) return false;
    final wf = ListingWorkflowUiContext.fromListingRequest(
      Map<String, dynamic>.from(row),
    ).stage;
    if (wf == ListingWorkflowStage.contractSigned ||
        wf == ListingWorkflowStage.permitPending ||
        wf == ListingWorkflowStage.permitIssued ||
        wf == ListingWorkflowStage.published ||
        wf == ListingWorkflowStage.reserved) {
      return true;
    }
    if (_contract != null && _contractIsSigned(_contract!)) return true;
    return false;
  }

  String _contractBodyDisplay(Map<String, dynamic> c) {
    final b =
        (c['contract_body'] ?? c['contract_text'] ?? '').toString().trim();
    return b.isEmpty
        ? (_isAr ? '(لا يوجد نص للعقد بعد)' : '(No contract text yet)')
        : b;
  }

  Future<void> _runContractAction(
    Future<void> Function() fn, {
    void Function()? onSuccess,
  }) async {
    if (_contractBusy) return;
    setState(() => _contractBusy = true);
    try {
      await fn();
      if (!mounted) return;
      onSuccess?.call();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _contractBusy = false);
    }
  }

  Future<void> _showReviewContractDialog(Map<String, dynamic> c) async {
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ListingWorkflowCopy.btnReviewContract(_isAr)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(_contractBodyDisplay(c)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_isAr ? 'إغلاق' : 'Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _promptReturnContract(String contractId) async {
    final go = await showAppConfirmDialog(
      context: context,
      title: ListingWorkflowCopy.btnReturnContract(_isAr),
      message: _isAr
          ? 'سيتم إرجاع العقد للمسوّق للتعديل. هل تريد المتابعة؟'
          : 'The contract will be returned to the marketer for edits. Continue?',
      confirmLabel: _isAr ? 'متابعة' : 'Continue',
      cancelLabel: _isAr ? 'إلغاء' : 'Cancel',
    );
    if (!go || !mounted) return;

    final ctrl = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ListingWorkflowCopy.btnReturnContract(_isAr)),
        content: AqarTextField(
          controller: ctrl,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: ListingWorkflowCopy.lblReturnReason(_isAr),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'إرسال' : 'Submit'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _runContractAction(() => _flow.ownerReturnListingContract(
          contractId: contractId,
          reason: ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
        ));
  }

  Future<bool> _currentUserHasKycSignature() async {
    final uid = (_sb.auth.currentUser?.id ?? '').trim();
    if (uid.isEmpty) return false;
    try {
      final row = await _sb
          .from('users_profiles')
          .select('signature_storage_path')
          .eq('user_id', uid)
          .maybeSingle();
      final p = (row?['signature_storage_path'] ?? '').toString().trim();
      return p.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _confirmSignContract(String contractId) async {
    if (_contractBusy) return;
    final hasSig = await _currentUserHasKycSignature();
    if (!hasSig) {
      if (!mounted) return;
      await showAppConfirmDialog(
        context: context,
        title: _isAr ? 'التوقيع غير جاهز' : 'Signature not set up',
        message: _isAr
            ? 'أكمل توقيعك الرقمي من ملفك الشخصي (التحقق / KYC) قبل توقيع عقد التسويق.'
            : 'Add your digital signature in your profile (KYC) before signing the marketing contract.',
        confirmLabel: _isAr ? 'حسناً' : 'OK',
        cancelLabel: _isAr ? 'إغلاق' : 'Close',
      );
      return;
    }

    final ok = await showAppConfirmDialog(
      context: context,
      title: ListingWorkflowCopy.btnSignContract(_isAr),
      message: _isAr
          ? 'هل تؤكد توقيعك على عقد التسويق؟'
          : 'Confirm signing the marketing contract?',
      confirmLabel: ListingWorkflowCopy.btnSignContract(_isAr),
      cancelLabel: _isAr ? 'إلغاء' : 'Cancel',
    );
    if (!ok || !mounted) return;
    await _runContractAction(
      () => _flow.ownerSignListingContract(contractId),
      onSuccess: () {
        // تنبيه المسوّق عبر إشعار Realtime؛ هنا نغطي أيضاً وضع المالك بعد التوقيع.
        playHubWorkflowSound(HubWorkflowSoundKind.contractSuccess);
        AppHaptics.medium();
      },
    );
  }

  Future<void> _promptCancelContract(String contractId) async {
    final go = await showAppConfirmDialog(
      context: context,
      title: ListingWorkflowCopy.btnCancelContract(_isAr),
      message: _isAr
          ? 'سيتم إلغاء عقد التسويق الحالي. هذا إجراء مهم — هل أنت متأكد؟'
          : 'This will cancel the current marketing contract. Are you sure?',
      confirmLabel: ListingWorkflowCopy.btnCancelContract(_isAr),
      cancelLabel: _isAr ? 'تراجع' : 'Back',
      isDanger: true,
    );
    if (!go || !mounted) return;

    final ctrl = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ListingWorkflowCopy.btnCancelContract(_isAr)),
        content: AqarTextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: _isAr ? 'السبب (اختياري)' : 'Reason (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ListingWorkflowCopy.btnCancelContract(_isAr)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _runContractAction(() => _flow.cancelListingContract(
          contractId: contractId,
          reason: ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
        ));
  }

  Future<void> _runPublishFromContract(String contractId) async {
    setState(() => _contractBusy = true);
    try {
      await _flow.publishListingDispatch(
        requestId: widget.requestId,
        preferPermitPath: false,
        contractId: contractId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ListingWorkflowCopy.snackPublishedFromContract(_isAr)),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _contractBusy = false);
    }
  }

  Future<void> _runPublishAfterPermit() async {
    final ok = await showAppConfirmDialog(
      context: context,
      title: ListingWorkflowCopy.btnPublishAd(_isAr),
      message: _isAr
          ? 'سيتم نشر الإعلان على الرئيسية للجمهور. هل تؤكد؟'
          : 'This will publish the listing on the public home feed. Confirm?',
      confirmLabel: _isAr ? 'نشر' : 'Publish',
      cancelLabel: _isAr ? 'إلغاء' : 'Cancel',
    );
    if (!ok || !mounted) return;

    setState(() => _permitBusy = true);
    try {
      final raw = _latestPermit?['payload'];
      if (raw is Map) {
        await _flow.syncPropertyMarketingLicenseSnapshot(
          requestId: widget.requestId,
          permitPayload: Map<String, dynamic>.from(raw),
        );
      }
      await _flow.publishListingDispatch(
        requestId: widget.requestId,
        preferPermitPath: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(ListingWorkflowCopy.snackPublishedFromContract(_isAr))),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      if (msg.contains('permit_not_approved')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  ListingWorkflowCopy.errCannotPublishBeforePermit(_isAr))),
        );
      } else if (msg.contains('permit_rega_package_incomplete')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text(ListingWorkflowCopy.errRegaPackageIncomplete(_isAr))),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
        );
      }
    } finally {
      if (mounted) setState(() => _permitBusy = false);
    }
  }

  Future<void> _openSubmitPermitsLocal() async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SubmitPermitsPage(
          requestId: widget.requestId,
          lang: widget.lang,
        ),
      ),
    );
    if (mounted) unawaited(_load());
  }

  bool _contractRowFullySigned(Map<String, dynamic> c) {
    final o = c['owner_signed_at'];
    final m = c['marketer_signed_at'];
    return o != null &&
        o.toString().trim().isNotEmpty &&
        m != null &&
        m.toString().trim().isNotEmpty;
  }

  Future<void> _openStoredContractPdfUrl(String raw) async {
    final url = raw.trim();
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isAr ? 'رابط PDF غير صالح' : 'Invalid PDF link')),
      );
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'تعذّر فتح ملف PDF. جرّب من المتصفح.'
                : 'Could not open PDF. Try in browser.',
          ),
        ),
      );
    }
  }

  Future<void> _openContractPdfAction(
    String contractId,
    Map<String, dynamic> c,
  ) async {
    final stored = (c['contract_pdf_url'] ?? '').toString().trim();
    if (stored.isNotEmpty) {
      await _openStoredContractPdfUrl(stored);
      return;
    }
    if (_contractIsSigned(c) || _contractRowFullySigned(c)) {
      await _exportContractPdf(contractId, c);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isAr
              ? 'ملف PDF غير جاهز بعد — يُنشأ بعد اكتمال توقيع الطرفين.'
              : 'PDF not ready yet — available after both parties sign.',
        ),
      ),
    );
  }

  Future<void> _exportContractPdf(
      String contractId, Map<String, dynamic> c) async {
    if (!_contractIsSigned(c) && !_contractRowFullySigned(c)) return;
    final body = (c['contract_body'] ?? c['contract_text'] ?? '').toString();
    try {
      final ownerId = (c['owner_id'] ?? '').toString().trim();
      final mkId = (c['marketer_id'] ?? '').toString().trim();
      final ownerSig = ownerId.isNotEmpty
          ? await ContractPdfService.downloadUserSignaturePng(_sb, ownerId)
          : null;
      final mkSig = mkId.isNotEmpty
          ? await ContractPdfService.downloadUserSignaturePng(_sb, mkId)
          : null;
      final vt = (c['verify_public_token'] ?? '').toString().trim();
      final bytes = await ContractPdfService.buildListingContractFullPdf(
        contractId: contractId,
        isAr: _isAr,
        contractBody: body,
        ownerSignedAtIso: c['owner_signed_at']?.toString(),
        marketerSignedAtIso: c['marketer_signed_at']?.toString(),
        marketerSignaturePng: mkSig,
        ownerSignaturePng: ownerSig,
        verifyQrToken: vt.isEmpty ? null : vt,
      );
      await Share.shareXFiles(
        [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: 'listing_contract_$contractId.pdf',
          ),
        ],
        text: _isAr ? 'مرجعية عقد' : 'Contract reference',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _runSendContractToOwner(String contractId) async {
    await _runContractAction(
        () => _flow.sendListingContractToOwner(contractId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isAr ? 'تم إرسال العقد للمالك' : 'Contract sent to owner',
        ),
      ),
    );
  }

  bool _hasMarketingEscalationRequest(Map<String, dynamic> row) {
    final v = row['marketing_cancel_request_at'];
    return v != null && v.toString().trim().isNotEmpty;
  }

  bool _needsComplianceBanner(Map<String, dynamic> row) {
    final b = row['banned_under_review'];
    final m = row['needs_manual_review'];
    if (b == true) return true;
    if (m == true) return true;
    if (b is String && b.toLowerCase() == 'true') return true;
    if (m is String && m.toLowerCase() == 'true') return true;
    return false;
  }

  Widget _buildComplianceReviewBanner(
    Map<String, dynamic> row,
    ColorScheme cs,
  ) {
    final banned = row['banned_under_review'] == true ||
        '${row['banned_under_review']}'.toLowerCase() == 'true';
    final declineN = int.tryParse(
          '${row['owner_distinct_marketer_declines'] ?? 0}',
        ) ??
        0;
    final offerDeclineBan = declineN >= 3;
    return Material(
      color: cs.errorContainer.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              banned
                  ? (_isAr
                      ? 'الإعلان موقوف للمراجعة'
                      : 'Listing paused for review')
                  : (_isAr
                      ? 'يُنصح بمراجعة إدارية'
                      : 'Administrative review recommended'),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              offerDeclineBan
                  ? (_isAr
                      ? 'وصل الطلب لحد رفض ثلاثة مسوّقين مميزين في الجولة الحالية. يحتاج قرار إداري قبل المتابعة.'
                      : 'This request hit the limit of three declined marketers in the current round. Ops review is required to continue.')
                  : (_isAr
                      ? 'سُجّلت عدة إلغاءات/إرجاعات للعقود أو تنبيهات امتثال. قد تتدخل الإدارة قبل متابعة التسويق.'
                      : 'Multiple contract cancellations/returns or compliance flags were recorded. Ops review may apply before marketing continues.'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarketingEscalationBanner(
    Map<String, dynamic> row,
    ColorScheme cs,
  ) {
    final reason =
        (row['marketing_cancel_request_reason'] ?? '').toString().trim();
    return Material(
      color: cs.errorContainer.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isAr
                  ? 'طلب مراجعة إدارية مسجّل'
                  : 'Admin review has been requested',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            if (reason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(reason),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _promptMarketingAdminEscalation() async {
    final ctrl = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          _isAr
              ? 'طلب مراجعة إدارية / إيقاف التسويق'
              : 'Request admin review / stop marketing',
        ),
        content: AqarTextField(
          controller: ctrl,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: _isAr ? 'السبب (مستحسن)' : 'Reason (recommended)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'إرسال الطلب' : 'Submit request'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _contractBusy = true);
    try {
      await _flow.ownerRequestMarketingAdminEscalation(
        requestId: widget.requestId,
        reason: ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'تم تسجيل طلبك. ستتابع الإدارة.'
                : 'Your request was recorded for admin review.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _contractBusy = false);
    }
  }

  Widget _buildOwnerContractSection(
      Map<String, dynamic> row, Map<String, dynamic> c) {
    final isOwner = _isOwner(row);
    final isMarketer = _isPartyMarketer(row);
    final st = (c['status'] ?? '').toString().toLowerCase().trim();
    final ownerSignedAt = c['owner_signed_at'];
    final ownerAlreadySigned = ownerSignedAt != null &&
        ownerSignedAt.toString().trim().isNotEmpty;
    final contractId = (c['id'] ?? '').toString().trim();
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isAr ? 'عقد التسويق' : 'Marketing contract',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            '${_isAr ? 'الحالة' : 'Status'}: ${_trMarketingStatusForContract(st)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: cs.primary,
            ),
          ),
          if (st == 'draft')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(ListingWorkflowCopy.ownerDraftContractHint(_isAr)),
            ),
          if (st == 'pending_marketer')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(ListingWorkflowCopy.ownerAwaitingMarketerEdit(_isAr)),
            ),
          if (st == 'signed')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(ListingWorkflowCopy.contractSignedDone(_isAr)),
            ),
          if (st == 'cancelled')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(ListingWorkflowCopy.contractCancelledDone(_isAr)),
            ),
          if (isMarketer &&
              contractId.isNotEmpty &&
              (st == 'draft' || st == 'pending_marketer')) ...[
            const SizedBox(height: 12),
            if (_contractBusy)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLogoLoading(),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _showReviewContractDialog(c),
                    icon: const Icon(Icons.article_outlined),
                    label: Text(
                      _isAr ? 'مراجعة نص العقد' : 'Review contract text',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _runSendContractToOwner(contractId),
                    icon: const Icon(Icons.send_outlined),
                    label: Text(
                      st == 'pending_marketer'
                          ? ListingWorkflowCopy.btnResendContract(_isAr)
                          : ListingWorkflowCopy.btnSendContract(_isAr),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _promptCancelContract(contractId),
                    icon: Icon(Icons.cancel_outlined, color: cs.error),
                    label: Text(
                      ListingWorkflowCopy.btnCancelContract(_isAr),
                      style: TextStyle(color: cs.error),
                    ),
                  ),
                ],
              ),
          ],
          if (contractId.isNotEmpty &&
              st != 'cancelled' &&
              (isOwner || isMarketer)) ...[
            const SizedBox(height: 10),
            if (st == 'signed' && isOwner)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _isAr
                      ? 'تم توقيع العقد. يُكمّل المسوّق إصدار التصريح ثم نشر الإعلان — يمكنك فتح نسخة PDF أدناه.'
                      : 'Contract signed. The marketer completes the permit and publishes the ad. Open the PDF below.',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // بعد التوقيع: تُخفى «محادثة العقد» لكلا الطرفين.
                // التواصل ينتقل إلى دردشة الإعلان (أيقونة على البطاقة في
                // تبويب «تصاريح 72 ساعة»).
                if (st != 'signed' && (isOwner || isMarketer))
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          fullscreenDialog: true,
                          builder: (_) => ListingContractChatPage(
                            contractId: contractId,
                            lang: widget.lang,
                            embedAppBar: false,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.chat_outlined),
                    label: Text(_isAr ? 'محادثة العقد' : 'Contract chat'),
                  ),
                OutlinedButton.icon(
                  onPressed: _contractIsSigned(c) ||
                          (c['contract_pdf_url'] ?? '')
                              .toString()
                              .trim()
                              .isNotEmpty
                      ? () => _openContractPdfAction(contractId, c)
                      : null,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(_isAr ? 'عقد PDF' : 'Contract PDF'),
                ),
              ],
            ),
          ],
          if (isOwner && st == 'pending_owner' && !ownerAlreadySigned) ...[
            const SizedBox(height: 12),
            if (_contractBusy)
              const Center(
                  child: Padding(
                padding: EdgeInsets.all(12),
                child: AppLogoLoading(),
              ))
            else ...[
              LayoutBuilder(
                builder: (ctx, cts) {
                  final wide = cts.maxWidth >= 560;
                  final reviewBtn = SizedBox(
                    width: wide ? double.infinity : null,
                    child: OutlinedButton.icon(
                      onPressed: contractId.isEmpty
                          ? null
                          : () => _showReviewContractDialog(c),
                      icon: const Icon(Icons.article_outlined),
                      label: Text(ListingWorkflowCopy.btnReviewContract(_isAr)),
                    ),
                  );
                  final signBtn = SizedBox(
                    width: wide ? double.infinity : null,
                    child: FilledButton.icon(
                      onPressed: contractId.isEmpty
                          ? null
                          : () => _confirmSignContract(contractId),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: Icon(appGlyph(Icons.draw_outlined)),
                      label: Text(ListingWorkflowCopy.btnSignContract(_isAr)),
                    ),
                  );
                  if (wide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: reviewBtn),
                            const SizedBox(width: 10),
                            Expanded(child: signBtn),
                          ],
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: contractId.isEmpty
                              ? null
                              : () => _promptReturnContract(contractId),
                          icon: const Icon(Icons.undo_outlined),
                          label: Text(
                              ListingWorkflowCopy.btnReturnContract(_isAr)),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: contractId.isEmpty
                              ? null
                              : () => _promptCancelContract(contractId),
                          icon: Icon(Icons.cancel_outlined, color: cs.error),
                          label: Text(
                            ListingWorkflowCopy.btnCancelContract(_isAr),
                            style: TextStyle(color: cs.error),
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      reviewBtn,
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: contractId.isEmpty
                            ? null
                            : () => _promptReturnContract(contractId),
                        icon: const Icon(Icons.undo_outlined),
                        label: Text(
                            ListingWorkflowCopy.btnReturnContract(_isAr)),
                      ),
                      const SizedBox(height: 8),
                      signBtn,
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: contractId.isEmpty
                            ? null
                            : () => _promptCancelContract(contractId),
                        icon: Icon(Icons.cancel_outlined, color: cs.error),
                        label: Text(
                          ListingWorkflowCopy.btnCancelContract(_isAr),
                          style: TextStyle(color: cs.error),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
          if (_canPublishFromContract(row, c)) ...[
            const SizedBox(height: 12),
            if (_contractBusy)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLogoLoading(),
                ),
              )
            else
              FilledButton.icon(
                onPressed: contractId.isEmpty
                    ? null
                    : () => _runPublishFromContract(contractId),
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.public_outlined),
                label: Text(ListingWorkflowCopy.btnPublishFromContract(_isAr)),
              ),
          ],
        ],
      ),
    );
  }

  String _trMarketingStatusForContract(String st) {
    switch (st) {
      case 'draft':
        return _isAr ? 'مسودة' : 'Draft';
      case 'pending_owner':
        return _isAr ? 'بانتظار مراجعتك' : 'Awaiting your review';
      case 'pending_marketer':
        return _isAr ? 'بانتظار تعديل المسوق' : 'Awaiting marketer';
      case 'signed':
        return _isAr ? 'موقَّع' : 'Signed';
      case 'cancelled':
        return _isAr ? 'ملغى' : 'Cancelled';
      default:
        return st;
    }
  }

  Map<String, dynamic> _syntheticRowForLabels() {
    final row = Map<String, dynamic>.from(_row!);
    final pay = _payloadDetail;
    final prop = _propPreview;

    void copyIfEmpty(String colKey, dynamic v) {
      if ((row[colKey] ?? '').toString().trim().isNotEmpty) return;
      if (v == null) return;
      final s = v.toString().trim();
      if (s.isNotEmpty) row[colKey] = v;
    }

    copyIfEmpty('title', pay['title']);
    copyIfEmpty('city', pay['city']);
    copyIfEmpty('description', pay['description']);

    if (prop != null) {
      row['preview_title'] = prop['title'];
      row['preview_city'] = prop['city'];
      row['preview_price'] = prop['price'];
      row['preview_area'] = prop['area'];
      row['preview_type'] = prop['type'];
      row['preview_purpose'] = prop['purpose'];
      row['preview_is_auction'] = prop['is_auction'];
    }
    if (pay.isNotEmpty) {
      row['payload_json'] = pay;
    }
    if (_ownerDisplayName.trim().isNotEmpty) {
      row['preview_owner_name'] = _ownerDisplayName;
      row['request_owner_name'] = _ownerDisplayName;
    }
    return row;
  }

  double _pickNumeric(dynamic a, dynamic b, dynamic c) {
    for (final v in [a, b, c]) {
      if (v is num && v.toDouble() > 0) return v.toDouble();
      final n = num.tryParse('${v ?? ''}');
      if (n != null && n.toDouble() > 0) return n.toDouble();
    }
    return 0;
  }

  double _dynNum(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}'.trim()) ?? 0;
  }

  String _commissionKindOf() {
    String from(dynamic v) {
      final raw = (v ?? '').toString().trim().toLowerCase();
      if (const {'none', 'percent', 'fixed'}.contains(raw)) return raw;
      return '';
    }

    for (final src in [
      from(_propPreview?['marketing_commission_kind']),
      from(_row?['marketing_commission_kind']),
      from(_payloadDetail['marketing_commission_kind']),
    ]) {
      if (src.isNotEmpty) return src;
    }
    final lg = _payloadDetail['listing_guidance'];
    if (lg is Map) {
      final pricing = lg['pricing'];
      if (pricing is Map) {
        final k = from(pricing['marketing_commission_kind']);
        if (k.isNotEmpty) return k;
      }
    }
    return 'none';
  }

  ListingInvoiceModel _statusInvoice(double enteredPrice, String currency) {
    double rate() {
      for (final v in [
        _propPreview?['marketing_commission_rate'],
        _row?['marketing_commission_rate'],
        _payloadDetail['marketing_commission_rate'],
      ]) {
        final n = _dynNum(v);
        if (n > 0) return n > 1 ? n / 100.0 : n;
      }
      return 0.025;
    }

    double fixedAmt() {
      for (final v in [
        _propPreview?['marketing_commission_amount'],
        _row?['marketing_commission_amount'],
        _payloadDetail['marketing_commission_amount'],
      ]) {
        final n = _dynNum(v);
        if (n > 0) return n;
      }
      return 0;
    }

    bool inclVat() {
      for (final v in [
        _propPreview?['price_includes_vat'],
        _row?['price_includes_vat'],
        _payloadDetail['price_includes_vat'],
      ]) {
        if (v is bool) return v;
        if (v is num) return v != 0;
        final s = (v ?? '').toString().trim().toLowerCase();
        if (s == 'true' || s == '1') return true;
        if (s == 'false' || s == '0') return false;
      }
      return true;
    }

    double vat() {
      for (final v in [
        _propPreview?['vat_rate'],
        _row?['vat_rate'],
        _payloadDetail['vat_rate'],
      ]) {
        final n = _dynNum(v);
        if (n > 0) return n > 1 ? n / 100.0 : n;
      }
      return 0.05;
    }

    final kind = _commissionKindOf();
    final offered = _dynNum(
      _selectedOffer?['offer_amount'] ?? _selectedOffer?['price'],
    );
    return ListingInvoiceModel(
      enteredPrice: enteredPrice,
      priceIncludesVat: inclVat(),
      vatRate: vat(),
      commissionKind: kind,
      commissionRate: rate(),
      commissionAmount: fixedAmt(),
      marketerOfferSar: kind == 'none' && offered > 0 ? offered : null,
      currencyCode: currency.trim().isEmpty ? 'SAR' : currency,
    );
  }

  DateTime? _tryDeedDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  String _fmtDeedGregorian(DateTime dt) {
    final local = dt.toLocal();
    return DateHelper.fmtCivilDate(local, isAr: _isAr);
  }

  String _fmtDeedHijri(DateTime dt) {
    return DateHelper.fmtHijriDate(dt.toLocal(), isAr: _isAr);
  }

  String _pickDeedNumber(Map<String, dynamic> syn) {
    for (final src in <Map<String, dynamic>?>[
      _propPreview,
      syn,
      _payloadDetail,
      _row,
    ]) {
      if (src == null) continue;
      final v = normalizeAsciiDigits(DeedRowMeta.number(src));
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  DateTime? _pickDeedDateTime(Map<String, dynamic> syn) {
    for (final src in <Map<String, dynamic>?>[
      _propPreview,
      syn,
      _payloadDetail,
      _row,
    ]) {
      if (src == null) continue;
      final dt = _tryDeedDateTime(DeedRowMeta.date(src));
      if (dt != null) return dt;
    }
    return null;
  }

  String _pickHijriStored() {
    for (final src in <dynamic>[
      _propPreview?['deed_date_hijri'],
      _payloadDetail['deed_date_hijri'],
      _payloadDetail['hijri_deed_date'],
      _row?['deed_date_hijri'],
    ]) {
      final v = normalizeAsciiDigits((src ?? '').toString().trim());
      if (v.isNotEmpty && DateTime.tryParse(v) == null) return v;
    }
    return '';
  }

  Widget _heroImageBlock(ColorScheme cs) {
    final urls = _heroImageUrls;
    final video = (_heroVideoUrl ?? '').trim();
    if (urls.isEmpty && video.isEmpty) {
      final screenW = MediaQuery.sizeOf(context).width;
      final heroH = (screenW * 0.52).clamp(180.0, 300.0);
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: heroH,
          width: double.infinity,
          color: cs.primary.withValues(alpha: 0.08),
          alignment: Alignment.center,
          child: BrandingLogoImage(
            size: (heroH * 0.55).clamp(96.0, 160.0),
            fit: BoxFit.contain,
            errorIcon: Icons.apartment_rounded,
          ),
        ),
      );
    }
    return MyPageCoverGallery(
      imageUrls: urls,
      videoUrl: video.isEmpty ? null : video,
      coverPrefersVideo: _coverPrefersVideo,
      isAr: _isAr,
    );
  }

  Widget _buildBody() {
    final row = _row!;
    final cs = Theme.of(context).colorScheme;
    final syn = _syntheticRowForLabels();
    final wfCtx = ListingWorkflowUiContext.fromListingRequest(
      Map<String, dynamic>.from(row),
    );
    final uiDecision = ListingPostPublishUiHelper.decideFromRequestRow(
        Map<String, dynamic>.from(row));
    final isPublished =
        uiDecision.kind == ListingUiEntityKind.publishedProperty;
    final previewPropertyId = (_publishedPropertyId ?? '').trim();

    final currency = (() {
      final c1 = (_propPreview?['currency'] ?? '').toString().trim();
      if (c1.isNotEmpty) return c1;
      final c2 = (_payloadDetail['currency'] ?? '').toString().trim();
      if (c2.isNotEmpty) return c2;
      return 'SAR';
    })();

    var priceVal = _pickNumeric(
      _propPreview?['price'],
      _payloadDetail['preview_price'],
      _payloadDetail['listing_price'],
    );
    if (priceVal <= 0) {
      priceVal = _pickNumeric(_payloadDetail['price'], row['price'], null);
    }

    final areaVal = _pickNumeric(
      _propPreview?['area'],
      _payloadDetail['area'],
      _payloadDetail['sqm'],
    );
    final areaLine = areaVal > 0
        ? (_isAr
            ? '${normalizeAsciiDigits(areaVal.toStringAsFixed(areaVal == areaVal.roundToDouble() ? 0 : 2))} م²'
            : '${normalizeAsciiDigits(areaVal.toStringAsFixed(areaVal == areaVal.roundToDouble() ? 0 : 2))} sqm')
        : '';

    final typeLabel = PropertyListingDisplay.typeLabelForRequestRow(syn, _isAr);
    final purposeLabel =
        PropertyListingDisplay.purposeLabelForRequestRow(syn, _isAr);
    final usageTuples =
        PropertyListingDisplay.usageTuplesFromPayload(_payloadDetail, _isAr);
    final typeCore = typeLabel.toLowerCase();
    final extraUse = usageTuples
        .map((t) => t.$2.trim())
        .where(
          (s) =>
              s.isNotEmpty &&
              !typeCore.contains(s.toLowerCase()) &&
              !purposeLabel.toLowerCase().contains(s.toLowerCase()),
        )
        .join(' · ');
    final loc = PropertyListingDisplay.locationSlotsFromMaps(
      property: _propPreview,
      payload: _payloadDetail,
      request: row,
    );
    final typeForHeadline = [
      typeLabel,
      extraUse,
    ].where((s) => s.trim().isNotEmpty).join(' ');
    final headline = PropertyListingDisplay.composeListingHeadline(
      typeLabel: typeForHeadline.isNotEmpty ? typeForHeadline : typeLabel,
      purposeBit: purposeLabel,
      city: loc.city,
      isAr: _isAr,
    ).trim();
    final locJoined = [
      loc.region,
      loc.governorate,
      loc.city,
      loc.district,
    ].where((s) => s.trim().isNotEmpty).join(' — ');

    var address = (_propPreview?['address_line'] ??
            _payloadDetail['address_line'] ??
            row['address_line'] ??
            '')
        .toString()
        .trim();
    if (address.isNotEmpty) {
      final folded = locJoined.replaceAll(' — ', ' ').toLowerCase();
      if (folded.contains(address.toLowerCase()) ||
          address.toLowerCase() == loc.city.toLowerCase() ||
          address.toLowerCase() == loc.district.toLowerCase()) {
        address = '';
      }
    }

    final description =
        (syn['description'] ?? row['description'] ?? '').toString().trim();
    final descShow = description.isNotEmpty &&
        description.trim() != headline.trim();

    final invoice = _statusInvoice(priceVal > 0 ? priceVal : 0, currency);
    final kind = invoice.commissionKind;
    final fromOffer = _pickNumeric(
      _selectedOffer?['offer_amount'],
      _selectedOffer?['price'],
      null,
    );
    var marketingAmt = 0.0;
    var marketingIsFixed = kind == 'fixed';
    if (marketingIsFixed) {
      marketingAmt = invoice.commissionTotal > 0
          ? invoice.commissionTotal
          : invoice.commissionAmount;
    } else if (fromOffer > 0) {
      marketingAmt = fromOffer;
    } else if (kind == 'percent' && invoice.commissionTotal > 0) {
      final mid = (row['selected_marketer_id'] ?? row['marketer_id'] ?? '')
          .toString()
          .trim();
      if (mid.isNotEmpty || (_selectedOffer != null)) {
        marketingAmt = invoice.commissionTotal;
      }
    }
    if (marketingAmt > 0 &&
        priceVal > 0 &&
        (marketingAmt - priceVal).abs() < 0.5 &&
        !marketingIsFixed) {
      // لا نخلط سعر العقار مع مبلغ العرض إن تطابقا بالخطأ من عمود السعر.
      marketingAmt = kind == 'percent' ? invoice.commissionTotal : 0;
      if (marketingAmt > 0 && (marketingAmt - priceVal).abs() < 0.5) {
        marketingAmt = 0;
      }
    }
    final marketingLabel = marketingIsFixed
        ? (_isAr ? 'المبلغ المقطوع' : 'Fixed amount')
        : (_isAr ? 'العرض المقدم لك' : 'Offer presented to you');

    final deedNo = _pickDeedNumber(syn);
    final deedDt = _pickDeedDateTime(syn);
    final deedGregorian = deedDt != null ? _fmtDeedGregorian(deedDt) : '';
    var deedHijri = _pickHijriStored();
    if (deedHijri.isEmpty && deedDt != null) {
      deedHijri = _fmtDeedHijri(deedDt);
    }
    final publicCode = (row['listing_request_public_code'] ??
            _propPreview?['listing_public_code'] ??
            '')
        .toString()
        .trim();
    final roundLabel = ListingWorkflowCopy.marketingRoundLabel(
      _isAr,
      row['marketing_round'],
    );
    final propertyId =
        (_propPreview?['id'] ?? previewPropertyId).toString().trim();

    final summaryRows = <RequestSummaryRow>[
      if (publicCode.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'رقم الإعلان' : 'Listing no.',
          value: normalizeAsciiDigits(publicCode),
          emphasize: true,
        ),
      if (loc.region.isNotEmpty &&
          !PropertyListingDisplay.headlineContainsFact(headline, loc.region) &&
          loc.region.trim() != loc.city.trim())
        RequestSummaryRow(
          label: _isAr ? 'المنطقة' : 'Region',
          value: loc.region,
        ),
      if (loc.governorate.isNotEmpty &&
          !PropertyListingDisplay.headlineContainsFact(
              headline, loc.governorate) &&
          loc.governorate.trim() != loc.city.trim())
        RequestSummaryRow(
          label: _isAr ? 'المحافظة' : 'Governorate',
          value: loc.governorate,
        ),
      if (loc.city.isNotEmpty &&
          !PropertyListingDisplay.headlineContainsFact(headline, loc.city))
        RequestSummaryRow(
          label: _isAr ? 'المدينة' : 'City',
          value: loc.city,
        ),
      if (loc.district.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'الحي' : 'District',
          value: loc.district,
        ),
      if (priceVal > 0)
        RequestSummaryRow(
          label: _isAr ? 'السعر الأساسي' : 'Base price',
          emphasize: true,
          valueWidget: RequestSummaryMoneyValue(
            amount: priceVal,
            isAr: _isAr,
            currencyCode: currency,
          ),
        ),
      if (marketingAmt > 0)
        RequestSummaryRow(
          label: marketingLabel,
          emphasize: true,
          valueWidget: RequestSummaryMoneyValue(
            amount: marketingAmt,
            isAr: _isAr,
            currencyCode: currency,
          ),
        ),
      if (areaLine.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'المساحة' : 'Area',
          value: areaLine,
        ),
      if (address.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'العنوان التفصيلي' : 'Street address',
          value: address,
        ),
      if (deedNo.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'رقم الصك' : 'Deed number',
          value: deedNo,
        ),
      if (deedGregorian.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'تاريخ الصك الميلادي' : 'Deed date (Gregorian)',
          value: deedGregorian,
        ),
      if (deedHijri.isNotEmpty)
        RequestSummaryRow(
          label: _isAr ? 'تاريخ الصك الهجري' : 'Deed date (Hijri)',
          value: deedHijri,
        ),
      RequestSummaryRow(
        label: _isAr ? 'جولة التسويق' : 'Marketing round',
        value: roundLabel,
      ),
      RequestSummaryRow(
        label: _isAr ? 'حالة الطلب' : 'Request status',
        value: _isAr ? wfCtx.statusLabelAr : wfCtx.statusLabelEn,
      ),
      if (descShow)
        RequestSummaryRow(
          label: _isAr ? 'الوصف' : 'Description',
          value: description,
          maxLines: null,
        ),
    ];

    final priceShare = priceVal > 0
        ? AppMoney.formatWithCurrencyCode(
            priceVal,
            isAr: _isAr,
            currencyCode: currency,
            maxFractionDigits: 0,
          )
        : '';
    final marketingShare = marketingAmt > 0
        ? AppMoney.formatWithCurrencyCode(
            marketingAmt,
            isAr: _isAr,
            currencyCode: currency,
            maxFractionDigits: 0,
          )
        : '';
    final identityCard = [
      headline,
      locJoined,
      if (priceShare.isNotEmpty) priceShare,
      if (marketingShare.isNotEmpty) marketingShare,
      if (publicCode.isNotEmpty) publicCode,
    ].where((s) => s.trim().isNotEmpty).join('\n');
    final fingerprintSeed = [
      widget.requestId,
      propertyId,
      publicCode,
      priceVal.toStringAsFixed(0),
      marketingAmt.toStringAsFixed(0),
      deedNo,
      deedGregorian,
      locJoined,
    ].join('|');

    final topSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroImageBlock(cs),
        if (headline.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            headline,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              height: 1.25,
            ),
          ),
        ],
        const SizedBox(height: 14),
        RequestSummaryTable(
          title: _isAr ? 'بيانات هذا العقار' : 'This listing’s details',
          rows: summaryRows,
        ),
        const SizedBox(height: 12),
        ListingDataFingerprintStrip(
          isAr: _isAr,
          seed: fingerprintSeed,
          identityCard: identityCard,
        ),
      ],
    );

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          topSection,
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.4),
            ),
            child: isPublished
                ? FilledButton.icon(
                    onPressed: previewPropertyId.isEmpty
                        ? null
                        : () =>
                            _openPublishedPropertyDetails(previewPropertyId),
                    icon: const Icon(Icons.open_in_full),
                    label: Text(
                        ListingWorkflowCopy.btnOpenPublishedProperty(_isAr)),
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  )
                : ListingWorkflowProgressStrip(
                    stage: wfCtx.stage,
                    compact: false,
                    dense: true,
                    deadline: wfCtx.primaryDeadline,
                    permitSoundContextId: widget.requestId,
                  ),
          ),
          if (_hasMarketingEscalationRequest(row)) ...[
            const SizedBox(height: 12),
            _buildMarketingEscalationBanner(row, cs),
          ],
          if (_needsComplianceBanner(row)) ...[
            const SizedBox(height: 12),
            _buildComplianceReviewBanner(row, cs),
          ],
          if (MarketingWorkflowUiConfig.contractsSigningEnabled &&
              _contract != null) ...[
            const SizedBox(height: 14),
            _buildOwnerContractSection(row, _contract!),
          ],
          if (!isPublished) ...[
            const SizedBox(height: 14),
            Builder(builder: (_) {
              final uid = (_sb.auth.currentUser?.id ?? '').trim();
              final isOwner = _isOwner(row);
              final isMarketer = _isPartyMarketer(row);
              final wf = wfCtx.stage;

              final mid =
                  (row['selected_marketer_id'] ?? row['marketer_id'] ?? '')
                      .toString()
                      .trim();
              final canPublishAfterPermit =
                  uid.isNotEmpty && uid == mid;

              if (wf == ListingWorkflowStage.contractSigned && isMarketer) {
                return FilledButton.icon(
                  onPressed: () {
                    unawaited(_openSubmitPermitsLocal());
                  },
                  // `Icons.edit_document_outlined` غير متوفر في Flutter الحالي،
                  // لذلك نستخدم أيقونة بديلة موجودة.
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(ListingWorkflowCopy.btnEnterPermitDetails(_isAr)),
                );
              }

              if (wf == ListingWorkflowStage.permitPending) {
                final regaReady = _regaPermitPackageReady(_latestPermit);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isOwner
                          ? (_isAr
                              ? 'التصريح قيد المراجعة'
                              : 'Permit is under review')
                          : ListingWorkflowCopy.txtPermitPending(_isAr),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isOwner
                          ? (_isAr
                              ? 'بانتظار المسوق لاستخراج رقم ترخيص الإعلان من الهيئة العامة للعقار.'
                              : 'Waiting for the marketer to obtain the advertising license number from the Real Estate General Authority.')
                          : (regaReady
                              ? ListingWorkflowCopy.txtWaitingRegaProof(_isAr)
                              : ListingWorkflowCopy.txtWaitingRegaProof(_isAr)),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    if (isOwner) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _permitActionBusy
                            ? null
                            : () => unawaited(_ownerMessageMarketer(row)),
                        icon: const Icon(Icons.forum_outlined),
                        label: Text(_isAr ? 'مراسلة' : 'Message'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _permitActionBusy
                                  ? null
                                  : () => unawaited(_ownerPromptGrace(row)),
                              child: Text(
                                _isAr ? 'إمهال' : 'Grace',
                                style: const TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _permitActionBusy
                                  ? null
                                  : () => unawaited(_ownerPromptCancel(row)),
                              child: Text(
                                _isAr ? 'إلغاء' : 'Cancel',
                                style: const TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              }

              if (wf == ListingWorkflowStage.permitIssued) {
                final regaReady = _regaPermitPackageReady(_latestPermit);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      ListingWorkflowCopy.txtPermitIssued(_isAr),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    if (!regaReady) ...[
                      const SizedBox(height: 8),
                      Text(
                        ListingWorkflowCopy.errRegaPackageIncomplete(_isAr),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (canPublishAfterPermit) ...[
                      if (regaReady)
                        FilledButton.icon(
                          onPressed:
                              _permitBusy ? null : _runPublishAfterPermit,
                          icon: const Icon(Icons.public_outlined),
                          label: Text(ListingWorkflowCopy.btnPublishAd(_isAr)),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        )
                      else
                        Tooltip(
                          message: ListingWorkflowCopy.errRegaPackageIncomplete(
                              _isAr),
                          child: OutlinedButton.icon(
                            onPressed: _permitBusy
                                ? null
                                : () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ListingWorkflowCopy
                                              .errRegaPackageIncomplete(_isAr),
                                        ),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.public_outlined),
                            label:
                                Text(ListingWorkflowCopy.btnPublishAd(_isAr)),
                          ),
                        ),
                    ],
                  ],
                );
              }

              // For other stages, permit section is hidden.
              return const SizedBox.shrink();
            }),
          ],
          const SizedBox(height: 14),
          if (wfCtx.showOwnerOffersEntry && _liveOfferCount > 0)
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context)
                    .push<void>(
                  MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) => OwnerOffersPage(
                      requestId: widget.requestId,
                      lang: widget.lang,
                    ),
                  ),
                )
                    .then((_) {
                  if (mounted) _load();
                });
              },
              icon: const Icon(Icons.local_offer_outlined),
              label: Text(_isAr ? 'عروض المسوقين' : 'Marketer offers'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          if (_canRelistForMarketing()) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _relistBusy ? null : _relistForMarketing,
              icon: _relistBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_outlined),
              label:
                  Text(_isAr ? 'إعادة طرحه للتسويق' : 'Relist for marketing'),
            ),
          ],
          if (_isOwner(row) &&
              !isPublished &&
              !_hasMarketingEscalationRequest(row) &&
              !_ownerPastContractSign(row)) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _contractBusy ? null : _promptMarketingAdminEscalation,
              icon: Icon(appGlyph(Icons.support_agent_outlined)),
              label: Text(_isAr ? 'طلب مراجعة إدارية' : 'Request admin review'),
            ),
          ],
          if (_showStatusHomeButton(wfCtx)) ...[
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: () => unawaited(
                  PostAuthNavigation.openDashboard(context),
                ),
              icon: const Icon(Icons.home_outlined),
              label: Text(_isAr ? 'العودة للرئيسية' : 'Back to Home'),
            ),
          ],
        ],
      ),
    );
  }

  bool _showStatusHomeButton(ListingWorkflowUiContext wfCtx) {
    if (wfCtx.stage == ListingWorkflowStage.waitingMarketers) return false;
    if (wfCtx.stage == ListingWorkflowStage.permitPending) return false;
    if (wfCtx.showOwnerOffersEntry && _liveOfferCount > 0) return false;
    return true;
  }

  String _linkedPropertyId() => (_propPreview?['id'] ?? '').toString().trim();

  String _selectedMarketerId(Map<String, dynamic> row) =>
      (row['selected_marketer_id'] ?? row['marketer_id'] ?? '')
          .toString()
          .trim();

  Future<void> _ownerMessageMarketer(Map<String, dynamic> row) async {
    final code = PermitOwnerWindow.listingCode(row);
    final title = PermitOwnerWindow.listingTitle(row);
    final chatTitle = _isAr
        ? (code.isEmpty ? 'إعلان عقاري' : 'إعلان رقم $code')
        : (code.isEmpty ? 'Property listing' : 'Listing no. $code');
    try {
      await PermitOwnerWindow.openEditableChat(
        context,
        isAr: _isAr,
        propertyId: _linkedPropertyId(),
        title: chatTitle,
        draft: PermitOwnerWindow.messageDraft(
          isAr: _isAr,
          code: code,
          title: title,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr ? 'تعذر فتح المحادثة.' : 'Could not open the chat.',
          ),
        ),
      );
    }
  }

  Future<void> _ownerPromptGrace(Map<String, dynamic> row) async {
    final mode = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'إمهال 24 ساعة' : '24-hour grace'),
        content: Text(
          _isAr
              ? 'تبدأ المهلة من تاريخ ووقت الخادم فور التأكيد، وتنتهي بعد 24 ساعة.'
              : 'The grace period starts from the server time the moment you confirm, and ends after 24 hours.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_isAr ? 'تراجع' : 'Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'only'),
            child: Text(_isAr ? 'إمهال فقط' : 'Grace only'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'message'),
            child: Text(_isAr ? 'إمهال مع رسالة' : 'Grace with a message'),
          ),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    setState(() => _permitActionBusy = true);
    try {
      final until = await PermitOwnerWindow.grantGrace24h(
        _sb,
        requestId: widget.requestId,
      );
      final deadline = until ?? DateTime.now().add(const Duration(hours: 24));
      final code = PermitOwnerWindow.listingCode(row);
      final title = PermitOwnerWindow.listingTitle(row);
      final chatTitle = _isAr
          ? (code.isEmpty ? 'إعلان عقاري' : 'إعلان رقم $code')
          : (code.isEmpty ? 'Property listing' : 'Listing no. $code');
      final body = PermitOwnerWindow.graceDraft(
        isAr: _isAr,
        code: code,
        title: title,
        until: deadline,
      );
      if (mode == 'message') {
        await PermitOwnerWindow.notifyMarketer(
          _sb,
          isAr: _isAr,
          propertyId: _linkedPropertyId(),
          marketerId: _selectedMarketerId(row),
          title: chatTitle,
          body: body,
          requestId: widget.requestId,
          notifType: 'permit_grace_deadline',
          notifTitleAr: 'مهلة 24 ساعة لاستخراج الترخيص',
          notifTitleEn: '24 hours to obtain the license',
          notifBodyAr: body,
          notifBodyEn: PermitOwnerWindow.graceDraft(
            isAr: false,
            code: code,
            title: title,
            until: deadline,
          ),
        );
        if (!mounted) return;
        final pid = _linkedPropertyId();
        if (pid.isNotEmpty) {
          await PermitOwnerWindow.openEditableChat(
            context,
            isAr: _isAr,
            propertyId: pid,
            title: chatTitle,
            draft: '',
          );
        }
      } else {
        await PermitOwnerWindow.notifyMarketer(
          _sb,
          isAr: _isAr,
          propertyId: '',
          marketerId: _selectedMarketerId(row),
          title: chatTitle,
          body: body,
          requestId: widget.requestId,
          notifType: 'permit_grace_deadline',
          notifTitleAr: 'مهلة 24 ساعة لاستخراج الترخيص',
          notifTitleEn: '24 hours to obtain the license',
          notifBodyAr: body,
          notifBodyEn: PermitOwnerWindow.graceDraft(
            isAr: false,
            code: code,
            title: title,
            until: deadline,
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'بدأت مهلة 24 ساعة من الآن.'
                : 'The 24-hour grace period has started.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _permitActionBusy = false);
    }
  }

  Future<void> _ownerPromptCancel(Map<String, dynamic> row) async {
    final choice = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'إلغاء التسويق' : 'Cancel marketing'),
        content: Text(
          _isAr
              ? 'اختر إن كان هذا المسوق يحصل على فرصة أخرى بعد الإلغاء.'
              : 'Choose whether this marketer gets another chance after cancellation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_isAr ? 'تراجع' : 'Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'no'),
            child: Text(
              _isAr ? 'إلغاء وعدم إعطاء فرصة' : 'Cancel without a chance',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'yes'),
            child: Text(
              _isAr ? 'إلغاء وإعطاء فرصة' : 'Cancel and grant a chance',
            ),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'no') {
      await _ownerCancelWithoutChance(row);
      return;
    }
    final dest = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'الفرصة المتاحة' : 'Available chance'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_isAr ? 'تراجع' : 'Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'market'),
            child: Text(_isAr ? 'إعادته إلى السوق العقاري' : 'Return to the market'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'offers'),
            child: Text(_isAr ? 'إعادته إلى عروضي' : 'Return to My offers'),
          ),
        ],
      ),
    );
    if (dest == null || !mounted) return;
    await _ownerCancelWithChance(row, toMarket: dest == 'market');
  }

  Future<void> _ownerCancelWithoutChance(Map<String, dynamic> row) async {
    final mid = _selectedMarketerId(row);
    final name = await PermitOwnerWindow.marketerLegalName(
      _sb,
      marketerId: mid,
      isAr: _isAr,
    );
    if (!mounted) return;
    final ok = await PermitOwnerWindow.confirmLegalCancel(
      context,
      isAr: _isAr,
      legalName: name,
    );
    if (!ok || !mounted) return;
    setState(() => _permitActionBusy = true);
    try {
      final res = await MarketingWorkflowAutomationService(_sb)
          .returnRequestToMarket(
        requestId: widget.requestId,
        allowSameMarketer: false,
        legalAcknowledged: true,
      );
      if (res['ok'] != true && res['ok'] != 'true') {
        throw Exception('${res['error'] ?? 'cancel_failed'}');
      }
      final code = PermitOwnerWindow.listingCode(row);
      await PermitOwnerWindow.notifyMarketer(
        _sb,
        isAr: _isAr,
        propertyId: _linkedPropertyId(),
        marketerId: mid,
        title: _isAr ? 'إعلان رقم $code' : 'Listing no. $code',
        body: _isAr
            ? 'أُلغي التسويق على الإعلان رقم $code، دون فرصة جديدة. الاسم المسجّل لدى الإدارة: $name.'
            : 'Marketing for listing no. $code was cancelled with no new chance. The name kept for administration: $name.',
        requestId: widget.requestId,
        notifType: 'permit_cancel_marketer',
        notifTitleAr: 'أُلغي التسويق دون فرصة',
        notifTitleEn: 'Marketing cancelled without a chance',
        notifBodyAr:
            'أُلغي التسويق على الإعلان رقم $code. لا يمكن فتحه أو تقديم عرض عليه.',
        notifBodyEn:
            'Marketing for listing no. $code was cancelled. It cannot be opened or offered on.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'حُفظ الإقرار وأُلغي التسويق مع $name.'
                : 'The acknowledgment was saved and marketing with $name was cancelled.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _permitActionBusy = false);
    }
  }

  Future<void> _ownerCancelWithChance(
    Map<String, dynamic> row, {
    required bool toMarket,
  }) async {
    final ok = await PermitOwnerWindow.confirmChance(
      context,
      isAr: _isAr,
      toMarket: toMarket,
    );
    if (!ok || !mounted) return;
    setState(() => _permitActionBusy = true);
    try {
      final auto = MarketingWorkflowAutomationService(_sb);
      final Map<String, dynamic> res;
      if (toMarket) {
        res = await auto.returnRequestToMarket(
          requestId: widget.requestId,
          allowSameMarketer: true,
          legalAcknowledged: true,
        );
      } else {
        res = await auto.grantExclusiveChance(
          requestId: widget.requestId,
          legalAcknowledged: true,
        );
      }
      if (res['ok'] != true && res['ok'] != 'true') {
        throw Exception('${res['error'] ?? 'chance_failed'}');
      }
      final code = PermitOwnerWindow.listingCode(row);
      final mid = _selectedMarketerId(row);
      await PermitOwnerWindow.notifyMarketer(
        _sb,
        isAr: _isAr,
        propertyId: _linkedPropertyId(),
        marketerId: mid,
        title: _isAr ? 'إعلان رقم $code' : 'Listing no. $code',
        body: toMarket
            ? (_isAr
                ? 'أُغلق تتبع الجولة السابقة على الإعلان رقم $code. يمكنكم تقديم عرض جديد من السوق العقاري.'
                : 'The previous round on listing no. $code is closed. You may send a new offer from the market.')
            : (_isAr
                ? 'أُعيد الإعلان رقم $code إلى عروضكم كجولة جديدة. أرقام الجولة السابقة أُغلقت حتى مرحلة لاحقة.'
                : 'Listing no. $code is back in your offers as a new round. Previous numbers stay closed until a later stage.'),
        requestId: widget.requestId,
        notifType: 'permit_cancel_marketer',
        notifTitleAr: toMarket ? 'فرصة من السوق العقاري' : 'أُعيد إلى عروضكم',
        notifTitleEn: toMarket ? 'A market chance' : 'Back in your offers',
        notifBodyAr: toMarket
            ? 'يمكنكم تقديم عرض جديد على الإعلان رقم $code. التتبع السابق أُغلق.'
            : 'الإعلان رقم $code عاد إلى عروضكم بمرحلة جديدة.',
        notifBodyEn: toMarket
            ? 'You can send a new offer on listing no. $code. Prior tracking is closed.'
            : 'Listing no. $code is back in your offers at a new stage.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            toMarket
                ? (_isAr
                    ? 'أُعيد الطلب إلى السوق، والإقرار محفوظ.'
                    : 'The request returned to the market and the acknowledgment was saved.')
                : (_isAr
                    ? 'أُعيد إلى عروض المسوق كجولة جديدة.'
                    : 'It returned to the marketer’s offers as a new round.'),
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e))),
      );
    } finally {
      if (mounted) setState(() => _permitActionBusy = false);
    }
  }

  Future<void> _openPublishedPropertyDetails(String propertyId) async {
    try {
      final uid = _sb.auth.currentUser?.id ?? 'guest';
      final data = await _sb
          .from('properties')
          .select(SupabaseSchemaSelects.propertiesListing)
          .eq('id', propertyId)
          .maybeSingle();

      if (data == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isAr
                ? 'تعذر فتح الإعلان المنشور'
                : 'Failed to open published listing'),
          ),
        );
        return;
      }

      final p = Property.fromJson(Map<String, dynamic>.from(data));

      if (!mounted) return;
      final row = _row;
      final isPartyMk = row != null &&
          _isPartyMarketer(row) &&
          uid != 'guest' &&
          uid != p.ownerId;

      final String? ownerForDetails;
      if (uid == 'guest') {
        ownerForDetails = null;
      } else if (uid == p.ownerId) {
        final raw = (p.ownerDisplayName ?? '').trim();
        ownerForDetails = raw.isNotEmpty ? p.ownerDisplayName : null;
      } else if (isPartyMk &&
          p.effectiveWorkflowStage != ListingWorkflowStage.published) {
        final od = (p.ownerDisplayName ?? '').trim();
        final fb = _ownerDisplayName.trim();
        ownerForDetails = od.isNotEmpty
            ? p.ownerDisplayName
            : (fb.isNotEmpty ? _ownerDisplayName : null);
      } else {
        final vis = p.visibleAdvertiserName.trim();
        ownerForDetails = vis.isNotEmpty ? p.visibleAdvertiserName : null;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => details.PropertyDetailsPage(
            property: p,
            isAr: _isAr,
            currentUserId: uid,
            ownerUsername: ownerForDetails,
            isFavorite: false,
            canManageProperty: false,
            showOwnerLegalNameToViewer: isPartyMk &&
                uid != 'guest' &&
                p.effectiveWorkflowStage != ListingWorkflowStage.published,
            onToggleFavorite: () async {},
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ListingWorkflowCopy.rpcFailed(_isAr, e)),
        ),
      );
    }
  }
}
