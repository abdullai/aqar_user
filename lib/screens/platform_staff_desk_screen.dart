import 'dart:async';

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:aqar_user/widgets/app_notice.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/auth/safe_sign_out_service.dart';
import '../core/platform/staff_desk_access.dart';
import '../core/branding/app_branding.dart';
import '../core/gestures/app_keyboard_popups.dart';
import '../core/l10n/locale_content.dart';
import '../core/notifications/in_app_notification_sound.dart';
import '../core/payment/platform_fee_catalog.dart';
import '../core/support/support_ticket_assist.dart';
import '../core/support/support_ticket_policy.dart';
import '../core/utils/date_helper.dart';
import '../core/utils/phone_display.dart';
import '../core/utils/profile_greeting_from_row.dart';
import '../core/utils/profile_verification_status.dart';
import '../core/workflow/app_role_helper.dart';
import '../l10n/app_localizations.dart';
import '../main.dart' show langNotifier, setAppLang, setAppTheme;
import '../models.dart';
import '../services/account_management_service.dart';
import '../services/ads_service.dart';
import '../services/development_payment_settings.dart';
import '../services/photographer_service.dart';
import '../services/platform_ad_media.dart';
import '../services/platform_notification_proposals_service.dart';
import '../services/report_service.dart';
import '../services/support_ticket_service.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/aqar_desktop_scrollbar.dart' show AqarScrollbarShell;
import '../widgets/aqar_text_field.dart';
import '../widgets/occasion_theme_admin_panel.dart';
import '../widgets/pdf_print_preview_overlay.dart';
import '../widgets/staff_listing_integrity_panel.dart';
import '../widgets/staff_offer_acks_panel.dart';
import '../widgets/staff_subscription_desk.dart';
import '../widgets/vat_admin_tab.dart';
import '../widgets/real_estate_tax_admin_tab.dart';
import '../widgets/support/support_labeled_table.dart';
import 'platform_notification_proposals_screen.dart';

class _DealCompletionGatePanel extends StatefulWidget {
  const _DealCompletionGatePanel({
    required this.service,
    required this.isAr,
    required this.isOwner,
    required this.canDelegate,
  });

  final AccountManagementService service;
  final bool isAr;
  final bool isOwner;
  final bool canDelegate;

  @override
  State<_DealCompletionGatePanel> createState() =>
      _DealCompletionGatePanelState();
}

class _DealCompletionGatePanelState extends State<_DealCompletionGatePanel> {
  bool _loading = true;
  bool _busy = false;
  bool subscriptionRequired = false;
  int revision = 0;
  List<Map<String, dynamic>> pending = const [];
  List<Map<String, dynamic>> history = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final gate = await widget.service.dealCompletionGate();
    final list = await widget.service.listDealCompletionGateRequests();
    if (!mounted) return;
    setState(() {
      subscriptionRequired =
          gate['subscription_required'] is bool
              ? gate['subscription_required'] as bool
              : gate['enabled'] == false;
      revision = int.tryParse('${gate['revision'] ?? 0}') ?? 0;
      pending = list['pending'] is List
          ? (list['pending'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const [];
      history = list['history'] is List
          ? (list['history'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const [];
      _loading = false;
    });
  }

  Future<void> _change(bool next) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await widget.service.requestDealCompletionGate(
      enabled: !next,
      subscriptionRequired: next,
      revision: revision,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result['ok'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(widget.isAr
            ? 'تعذر تحديث إتمام الصفقات.'
            : 'Could not update deal completion.'),
      ));
      return;
    }
    await _load();
  }

  Future<void> _review(
    Map<String, dynamic> request,
    bool approve,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final id = '${request['id'] ?? ''}'.trim();
    final result = await widget.service.reviewDealCompletionGate(
      requestId: id,
      approve: approve,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result['ok'] == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isAr
                        ? 'إتمام الصفقات في مرحلة التطوير'
                        : 'Development deal completion',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: widget.isAr ? 'تحديث' : 'Refresh',
                  onPressed: _busy ? null : () => unawaited(_load()),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            Text(
              widget.isAr
                  ? 'يعرض هذا المفتاح إعداد اشتراط الباقة المحفوظ. ربطه بعروض الطلبات يحتاج إلى إصلاح والتحقق من الخادم؛ لا تعتمد على تغيير المفتاح لإيقاف احتساب الحصص حاليًا. الإعلانات العقارية لها سياسة منفصلة.'
                  : 'This switch shows the saved subscription requirement setting. Its connection to request offers needs a server fix and verification; do not rely on it to disable quota enforcement yet. Property listings follow a separate policy.',
            ),
            const SizedBox(height: 8),
            if (_loading)
              const LinearProgressIndicator()
            else
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(widget.isAr
                    ? 'اشتراط باقة لإتمام الصفقات'
                    : 'Require a subscription for deal completion'),
                subtitle: Text(subscriptionRequired
                    ? (widget.isAr ? 'الإعداد المحفوظ: الاشتراط مفعّل' : 'Saved setting: requirement enabled')
                    : (widget.isAr ? 'الإعداد المحفوظ: الاشتراط متوقف' : 'Saved setting: requirement disabled')),
                value: subscriptionRequired,
                onChanged: !_busy && (widget.isOwner || widget.canDelegate)
                    ? (v) => unawaited(_change(v))
                    : null,
              ),
            if (_busy) const LinearProgressIndicator(),
            if (widget.isOwner && pending.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.isAr ? 'طلبات موافقة المدير' : 'Owner approval requests',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              for (final request in pending)
                Card(
                  child: ListTile(
                    title: Text(
                      request['requested_enabled'] == false
                          ? (widget.isAr
                              ? 'اشتراط باقة لإتمام الصفقات'
                              : 'Require subscription for deal completion')
                          : (widget.isAr
                              ? 'إلغاء اشتراط باقة إتمام الصفقات'
                              : 'Remove deal subscription requirement'),
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => unawaited(_review(request, false)),
                          child: Text(widget.isAr ? 'رفض' : 'Reject'),
                        ),
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => unawaited(_review(request, true)),
                          child: Text(widget.isAr ? 'موافقة' : 'Approve'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (history.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                widget.isAr
                    ? 'سجل تغييرات اشتراط الباقة'
                    : 'Subscription requirement history',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              for (final item in history)
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text(
                      item['subscription_required'] == true
                          ? (widget.isAr
                              ? 'تم اشتراط باقة إتمام الصفقة'
                              : 'Deal subscription requirement enabled')
                          : (widget.isAr
                              ? 'تم إلغاء اشتراط باقة إتمام الصفقة'
                              : 'Deal subscription requirement removed'),
                    ),
                    subtitle: Text(
                      '${item['status'] ?? ''} · ${item['source'] ?? ''} · '
                      '${item['created_at'] ?? ''}',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DevelopmentPaymentsPanel extends StatefulWidget {
  const _DevelopmentPaymentsPanel();

  @override
  State<_DevelopmentPaymentsPanel> createState() =>
      _DevelopmentPaymentsPanelState();
}

class _DevelopmentPaymentsPanelState extends State<_DevelopmentPaymentsPanel> {
  final _settings = DevelopmentPaymentSettings.instance;
  final _owner = Supabase.instance.client.auth.currentUser?.id;
  bool _busy = true;
  bool _failed = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _busy = false;
      unawaited(_apply());
    });
  }

  bool get _sameOwner =>
      _owner != null && _owner == Supabase.instance.client.auth.currentUser?.id;

  Future<void> _apply({bool? enabled, bool? cards}) async {
    if (_busy || !_sameOwner) return;
    final saving = enabled != null || cards != null;
    if (saving && (!_settings.ready || _failed)) return;
    setState(() {
      _busy = true;
      _saved = false;
      _failed = false;
    });
    var ok = false;
    try {
      final next = enabled ?? _settings.enabled;
      ok = saving
          ? await _settings.save(
              enabled: next,
              cardsVisible: next && (cards ?? _settings.cardsVisible),
            )
          : await _settings.refresh();
    } catch (_) {
      ok = false;
    }
    if (!mounted || !_sameOwner) return;
    setState(() {
      _busy = false;
      _failed = !ok;
      _saved = saving && ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        if (!_sameOwner) return const SizedBox.shrink();
        final ready = _settings.ready;
        final editable = ready && !_busy && !_failed;
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(l10n.opsDeskDevPaymentTitle,
                          style: theme.textTheme.titleMedium),
                    ),
                    IconButton(
                      tooltip: l10n.refreshLabel,
                      onPressed: _busy ? null : () => unawaited(_apply()),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Text(l10n.opsDeskDevPaymentHint),
                if (_busy && !ready)
                  const CartRowSkeleton()
                else if (ready) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.opsDeskDevPaymentEnable),
                    value: _settings.enabled,
                    onChanged: editable
                        ? (v) => unawaited(_apply(enabled: v))
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.opsDeskDevPaymentCards),
                    value: _settings.enabled && _settings.cardsVisible,
                    onChanged: editable && _settings.enabled
                        ? (v) => unawaited(_apply(cards: v))
                        : null,
                  ),
                  if (_busy) const LinearProgressIndicator(),
                ],
                if (!_busy && (_failed || !ready || _saved))
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _failed || !ready
                          ? l10n.opsDeskDevPaymentError
                          : l10n.opsDeskSaved,
                      style: TextStyle(
                        color: _failed || !ready
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// لوحة تشغيل المنصة — قرارات مالية/حظر عبر RPC + تدقيق فقط.
/// على ويندوز/`IS_ADMIN_APP` تُعرض حصراً عبر [PostLoginHome] مع [opsLocked].
class PlatformStaffDeskScreen extends StatefulWidget {
  const PlatformStaffDeskScreen({
    super.key,
    required this.lang,
    this.embedded = false,
    this.opsLocked = false,
  });

  final String lang;
  final bool embedded;
  final bool opsLocked;

  @override
  State<PlatformStaffDeskScreen> createState() =>
      _PlatformStaffDeskScreenState();
}

class _PlatformStaffDeskScreenState extends State<PlatformStaffDeskScreen> {
  final _acct = AccountManagementService(Supabase.instance.client);
  final _tickets = SupportTicketService(Supabase.instance.client);
  final _userQ = TextEditingController();
  final _adTitleAr = TextEditingController();
  final _adTitleEn = TextEditingController();
  final _adSubAr = TextEditingController();
  final _adSubEn = TextEditingController();
  final _adImage = TextEditingController();
  final _adLink = TextEditingController();
  final _adAltAr = TextEditingController();
  final _adAltEn = TextEditingController();
  final _adSocial = TextEditingController();
  String? _editingAdId;
  String? _adMediaPath;
  String? _adMediaKind;
  PlatformFile? _adFile;
  bool _adSaving = false;
  final _noticeTitleAr = TextEditingController();
  final _noticeTitleEn = TextEditingController();
  final _noticeBodyAr = TextEditingController();
  final _noticeBodyEn = TextEditingController();
  final _noticeUserId = TextEditingController();
  String _noticeTargetCaption = '';
  final _promoCode = TextEditingController();
  final _promoValue = TextEditingController();
  final _promoTitleAr = TextEditingController();
  final _promoTitleEn = TextEditingController();
  final _promoMax = TextEditingController();
  final _promoCampaign = TextEditingController();
  String _promoKind = 'percent_off';
  bool _promoActive = true;
  DateTime? _promoFrom;
  DateTime? _promoTo;
  final _feeCtrls = <String, TextEditingController>{};
  String _adPlacement = 'login';
  String _userFilter = 'all';
  String _teamFilter = 'all';
  String _campaignAudience = '';
  String _campDeepRoute = 'user_dashboard';
  DateTime? _campStart;
  DateTime? _campEnd;
  bool _campSendAll = false;
  bool _campIdleNudge = false;
  List<Map<String, dynamic>> _promos = const [];
  List<Map<String, dynamic>> _campaigns = const [];
  List<Map<String, dynamic>> _teamTime = const [];
  Map<String, dynamic> _intel = const {};
  Map<String, dynamic> _billingWatch = const {};
  String _watchKind = '';
  List<Map<String, dynamic>> _watchRows = const [];
  final _campTitleAr = TextEditingController();
  final _campTitleEn = TextEditingController();
  final _campBodyAr = TextEditingController();
  final _campBodyEn = TextEditingController();
  final _campMedia = TextEditingController();
  final _campTarget = TextEditingController();

  Timer? _poll;
  StreamSubscription<AuthState>? _authSub;
  Timer? _userSearchDebounce;
  bool _loading = true;
  int _deskGeneration = 0;
  int _searchGeneration = 0;
  String? _loadedUser;
  bool _pollingDesk = false;
  bool _verifyFailed = false;
  String _dest = '';
  Map<String, dynamic> _profile = const {'ok': false, 'is_staff': false};
  Map<String, bool> _notificationProposalCaps = const {};
  Map<String, dynamic> _marketRow = const {};
  List<SupportTicketRow> _complaints = const [];
  List<Map<String, dynamic>> _reports = const [];
  List<Map<String, dynamic>> _directory = const [];
  List<Map<String, dynamic>> _team = const [];
  List<Map<String, dynamic>> _audit = const [];
  List<Map<String, dynamic>> _roleChanges = const [];
  List<AdItem> _ads = const [];
  List<Map<String, dynamic>> _adReviews = const [];
  bool _adReviewsLoading = false;
  String? _adReviewsError;
  Set<String> _seenTicketIds = {};
  Set<String> _seenReportIds = {};
  bool _chimeReady = false;

  bool get _isAr => langNotifier.value != 'en';
  bool get _isStaff => _profile['is_staff'] == true;
  bool get _isOwner => _profile['is_owner'] == true;
  bool get _canGrant => _profile['can_grant'] == true || _isOwner;
  bool get _canSupport => _profile['can_support'] == true || _isOwner;
  bool get _canModerate => _profile['can_moderate'] == true || _isOwner;
  bool get _canFinance => _profile['can_finance'] == true || _isOwner;
  bool get _canAds => _profile['can_ads'] == true || _canModerate || _isOwner;
  bool get _canPromo =>
      _profile['can_promo'] == true || _canFinance || _isOwner;
  bool get _canBan => _profile['can_ban'] == true || _canModerate || _isOwner;
  bool get _canTeamComms => _profile['can_team_comms'] == true || _isOwner;
  bool get _canCampaigns => _canAds || _canTeamComms || _canFinance || _isOwner;
  bool get _canDirectory => _isOwner || _canGrant || _canSupport || _canBan;
  bool get _canPulse => _isOwner || _canGrant;
  bool get _canTeamTab => _isOwner || _canGrant;

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  void _startNewAdDraft() {
    for (final controller in [
      _adTitleAr,
      _adTitleEn,
      _adSubAr,
      _adSubEn,
      _adImage,
      _adLink,
      _adAltAr,
      _adAltEn,
      _adSocial,
    ]) {
      controller.clear();
    }
    setState(() {
      _adPlacement = 'login';
      _editingAdId = null;
      _adMediaPath = null;
      _adMediaKind = null;
      _adFile = null;
    });
  }

  void _onUserQueryChanged() {
    _userSearchDebounce?.cancel();
    _userSearchDebounce = Timer(const Duration(milliseconds: 320), () {
      unawaited(_searchUsers());
    });
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_onLang);
    final auth = Supabase.instance.client.auth;
    _loadedUser = auth.currentUser?.id;
    _authSub = auth.onAuthStateChange.listen((_) {
      if (!mounted || auth.currentUser?.id == _loadedUser) return;
      _loadedUser = auth.currentUser?.id;
      _resetAccountData();
      unawaited(_load());
    });
    for (final c in [
      _adTitleAr,
      _adTitleEn,
      _adSubAr,
      _adSubEn,
      _adImage,
      _adLink,
      _noticeTitleAr,
      _noticeTitleEn,
      _noticeBodyAr,
      _noticeBodyEn,
    ]) {
      c.addListener(_onDraftChanged);
    }
    _userQ.addListener(_onUserQueryChanged);
    unawaited(_load());
    var tick = 0;
    _poll = Timer.periodic(const Duration(seconds: 8), (_) async {
      if (!_isStaff || _pollingDesk || _loading) return;
      _pollingDesk = true;
      try {
        // القوائم (الفريق/الدليل/التدقيق/العروض/الحملات) كل ~32 ثانية.
        await _load(quiet: true, lists: ++tick % 4 == 0);
      } finally {
        _pollingDesk = false;
      }
    });
  }

  void _resetAccountData() {
    _deskGeneration++;
    _searchGeneration++;
    _startNewAdDraft();
    for (final controller in [
      _userQ, _noticeTitleAr, _noticeTitleEn, _noticeBodyAr, _noticeBodyEn,
      _noticeUserId, _promoCode, _promoValue, _promoTitleAr, _promoTitleEn,
      _promoMax, _promoCampaign, _campTitleAr, _campTitleEn, _campBodyAr,
      _campBodyEn, _campMedia, _campTarget,
    ]) {
      controller.clear();
    }
    _userSearchDebounce?.cancel();
    for (final controller in _feeCtrls.values) {
      controller.dispose();
    }
    _feeCtrls.clear();
    setState(() {
      _profile = const {'is_staff': false};
      _loading = true;
      _chimeReady = false;
      _noticeTargetCaption = '';
      _campaignAudience = '';
      _campSendAll = false;
      _campIdleNudge = false;
      _campStart = _campEnd = _promoFrom = _promoTo = null;
      _dest = _watchKind = '';
      _userFilter = _teamFilter = 'all';
      _marketRow = _intel = _billingWatch = const {};
      _notificationProposalCaps = const {};
      _ads = const [];
      _complaints = const [];
      _watchRows = _adReviews = _directory = _team = _audit = const [];
      _reports = _roleChanges = _promos = _campaigns = _teamTime = const [];
    });
  }

  void _onLang() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _poll?.cancel();
    _userSearchDebounce?.cancel();
    _authSub?.cancel();
    langNotifier.removeListener(_onLang);
    _userQ.dispose();
    _adTitleAr.dispose();
    _adTitleEn.dispose();
    _adSubAr.dispose();
    _adSubEn.dispose();
    _adImage.dispose();
    _adLink.dispose();
    _adAltAr.dispose();
    _adAltEn.dispose();
    _adSocial.dispose();
    _noticeTitleAr.dispose();
    _noticeTitleEn.dispose();
    _noticeBodyAr.dispose();
    _noticeBodyEn.dispose();
    _noticeUserId.dispose();
    _promoCode.dispose();
    _promoValue.dispose();
    _promoTitleAr.dispose();
    _promoTitleEn.dispose();
    _promoMax.dispose();
    _promoCampaign.dispose();
    _campTitleAr.dispose();
    _campTitleEn.dispose();
    _campBodyAr.dispose();
    _campBodyEn.dispose();
    _campMedia.dispose();
    _campTarget.dispose();
    for (final c in _feeCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool quiet = false, bool lists = false}) async {
    if (!mounted || (quiet && _loading)) return;
    final auth = Supabase.instance.client.auth;
    final uid = auth.currentUser?.id;
    final generation = ++_deskGeneration;
    final searchAtStart = _searchGeneration;
    bool current() => mounted &&
        generation == _deskGeneration &&
        auth.currentUser?.id == uid;
    if (!quiet && mounted) setState(() => _loading = true);
    final p = await _acct.myStaffProfile();
    if (!current()) return;
    // فشل الشبكة ليس سحباً للصلاحية: أبقِ اللوحة وأعد المحاولة في الدورة التالية.
    if (p['ok'] != true && quiet) return;
    _verifyFailed = p['ok'] != true;
    final access = StaffDeskAccess(p);
    final changed = !access.sameScope(StaffDeskAccess(_profile));
    if (changed) {
      _searchGeneration++;
      setState(() {
        _loading = true;
        _profile = const {'is_staff': false};
        _chimeReady = false;
      });
    }
    final refreshLists = !quiet || changed || lists;
    final market = await _acct.myMarketProfile();
    if (!current()) return;
    var complaints = <SupportTicketRow>[];
    var reports = <Map<String, dynamic>>[];
    var directory = <Map<String, dynamic>>[];
    var team = <Map<String, dynamic>>[];
    var ads = <AdItem>[];
    var audit = <Map<String, dynamic>>[];
    var roleChanges = <Map<String, dynamic>>[];
    var promos = <Map<String, dynamic>>[];
    var campaigns = <Map<String, dynamic>>[];
    var intel = <String, dynamic>{};
    var teamTime = <Map<String, dynamic>>[];
    var billingWatch = <String, dynamic>{};
    var notificationProposalCaps = <String, bool>{};
    if (access.staff) {
      try {
        notificationProposalCaps =
            await PlatformNotificationProposalsService(Supabase.instance.client)
                .capabilities();
      } catch (_) {
        // Hide this entry until its permissions can be verified.
      }
      if (!current()) return;
      if (access.support) complaints = await _tickets.listForStaff();
      if (!current()) return;
      if (access.moderation) reports = await _acct.listListingReports();
      if (!current()) return;
      if (access.team) {
        intel = await _acct.userIntel();
        if (!current()) return;
        teamTime = await _acct.teamTime();
      }
      if (!current()) return;
      if (access.finance) {
        billingWatch = await _acct.billingWatch();
      }
      if (!current()) return;
      if (refreshLists) {
        if (access.team) team = await _acct.teamList();
        if (!current()) return;
        try {
          if (access.ads) {
            ads = await AdsService.loadPlatformAds(lang: widget.lang);
          }
        } catch (_) {
          if (!changed && access.ads) ads = _ads;
        }
        if (!current()) return;
        if (access.directory) {
          directory = await _acct.directory(
            q: _userQ.text.trim(),
            filter: _userFilter,
          );
        }
        if (!current()) return;
        if (access.team) {
          audit = await _acct.listAudit();
          if (!current()) return;
          try {
            final raw = await Supabase.instance.client
                .from('account_role_changes')
                .select(
                  'id,display_name,username,from_type,to_type,direction,listing_count,subscription_carried,subscription_ends_at,credit_halala,difference_halala,created_at',
                )
                .order('created_at', ascending: false)
                .limit(30);
            roleChanges = (raw as List)
                .map((row) => Map<String, dynamic>.from(row as Map))
                .toList();
          } catch (_) {
            roleChanges = const [];
          }
        }
        if (!current()) return;
        if (access.promo) promos = await _acct.listPromos();
        if (!current()) return;
        if (access.campaigns) campaigns = await _acct.listCampaigns();
        if (!current()) return;
        if (access.campaigns && !quiet) await _acct.runDueCampaigns();
        if (mounted) {
          try {
            await context.read<PlatformFeeCatalog>().refresh();
          } catch (_) {}
        }
      } else {
        team = _team;
        ads = _ads;
        directory = _directory;
        audit = _audit;
        roleChanges = _roleChanges;
        promos = _promos;
        campaigns = _campaigns;
      }
    }
    if (!current()) return;
    final ids = complaints.map((e) => e.id).where((e) => e.isNotEmpty).toSet();
    final reportIds = reports
        .map((e) => '${e['id'] ?? ''}')
        .where((e) => e.isNotEmpty)
        .toSet();
    final isNew = _chimeReady &&
        (ids.any((id) => !_seenTicketIds.contains(id)) ||
            reportIds.any((id) => !_seenReportIds.contains(id)));
    if (isNew) {
      final newTicket = ids.any((id) => !_seenTicketIds.contains(id));
      playInAppNotificationChime(kind: newTicket ? 'support' : 'alert');
    }
    setState(() {
      _profile = access.staff ? p : const {'is_staff': false};
      _notificationProposalCaps = notificationProposalCaps;
      _marketRow = market;
      _complaints = complaints;
      _reports = reports;
      _team = team;
      _ads = ads;
      _audit = audit;
      _roleChanges = roleChanges;
      _promos = promos;
      _campaigns = campaigns;
      _intel = intel;
      _teamTime = teamTime;
      _billingWatch = billingWatch;
      if (changed || !access.directory || searchAtStart == _searchGeneration) {
        _directory = directory;
      }
      _seenTicketIds = ids;
      _seenReportIds = reportIds;
      _chimeReady = true;
      _loading = false;
    });
    if (refreshLists && _isStaff && _canAds) unawaited(_refreshAdReviews());
  }

  Future<void> _refreshAdReviews() async {
    if (_adReviewsLoading || !_canAds) return;
    final owner = _loadedUser;
    setState(() {
      _adReviewsLoading = true;
      _adReviewsError = null;
    });
    try {
      final rows = await _acct.pendingAdReviews();
      if (mounted && owner == _loadedUser && _canAds) {
        setState(() => _adReviews = rows);
      }
    } catch (e) {
      if (mounted) setState(() => _adReviewsError = e.toString());
    } finally {
      if (mounted) setState(() => _adReviewsLoading = false);
    }
  }

  Future<void> _reviewAd(String id, {required bool approve}) async {
    if (_adSaving || !_canAds || !(_isOwner || _canGrant)) return;
    setState(() => _adSaving = true);
    try {
      final result =
          await _acct.reviewPlatformAd(reviewId: id, approve: approve);
      await _snack(result,
          okText: _isAr
              ? (approve ? 'تمت الموافقة والنشر' : 'تم رفض الطلب')
              : (approve ? 'Approved and published' : 'Request rejected'));
      if (result['ok'] == true) await _load();
    } finally {
      if (mounted) setState(() => _adSaving = false);
    }
  }

  Future<void> _openAdReviewMedia(String path) async {
    try {
      final url = await Supabase.instance.client.storage
          .from('platform-ads')
          .createSignedUrl(path, 15 * 60);
      await _openExternal(url);
    } catch (e) {
      await _snack({'ok': false, 'error': e.toString()});
    }
  }

  Future<void> _searchUsers() async {
    if (!mounted || !_canDirectory) return;
    final request = ++_searchGeneration;
    final auth = Supabase.instance.client.auth;
    final uid = auth.currentUser?.id;
    if (uid == null) return;
    final query = _userQ.text.trim();
    final filter = _userFilter;
    final rows = await _acct.directory(q: query, filter: filter);
    if (!mounted || request != _searchGeneration || !_canDirectory ||
        auth.currentUser?.id != uid || _userFilter != filter ||
        _userQ.text.trim() != query) {
      return;
    }
    setState(() => _directory = rows);
  }

  String _displayName(AppLocalizations l10n) {
    final fromRow = ProfileGreetingFromRow.displayName(
      _marketRow,
      isAr: _isAr,
    );
    if (fromRow != null && fromRow.trim().isNotEmpty) return fromRow.trim();
    final meta = ProfileGreetingFromRow.displayNameFromAuthMetadata(
      Supabase.instance.client.auth.currentUser?.userMetadata,
    );
    if (meta != null && meta.trim().isNotEmpty) return meta.trim();
    return l10n.opsDeskDeniedHelloGuest;
  }

  String _marketTitle(AppLocalizations l10n) {
    switch (AppRoleHelper.fromAccountType(
      '${_marketRow['account_type'] ?? ''}',
    )) {
      case AppRoleKind.ownerIndividual:
        return l10n.opsTitleOwnerIndividual;
      case AppRoleKind.marketer:
        return l10n.opsTitleMarketer;
      case AppRoleKind.realEstateOffice:
        return l10n.opsTitleOffice;
      case AppRoleKind.realEstateCompany:
        return l10n.opsTitleCompany;
      case AppRoleKind.realEstateInstitution:
        return l10n.opsTitleInstitution;
      case AppRoleKind.agency:
        return l10n.opsTitleAgency;
      case AppRoleKind.publicUser:
        return l10n.opsTitleUser;
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _printTable({
    required String id,
    required String title,
    required List<String> columns,
    required List<List<String>> rows,
  }) async {
    final cfg = ReportConfig(
      id: id,
      title: title,
      columns: columns,
      rows: rows,
    );
    final bytes = await ReportService(
      Supabase.instance.client,
    ).exportToPdf(cfg, isAr: _isAr);
    await PdfPrintPreviewOverlay.show(
      context,
      title: _isAr ? 'معاينة التقرير' : 'Report preview',
      fileName: '${cfg.id}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  Future<void> _exportTable({
    required String id,
    required String title,
    required List<String> columns,
    required List<List<String>> rows,
  }) async {
    await ReportService(Supabase.instance.client).exportToCsv(
      ReportConfig(
        id: id,
        title: title,
        columns: columns,
        rows: rows,
      ),
      id,
      isAr: _isAr,
    );
  }

  Future<void> _exportExcelTable({
    required String id,
    required String title,
    required List<String> columns,
    required List<List<String>> rows,
  }) async {
    await ReportService(Supabase.instance.client).exportToExcel(
      ReportConfig(
        id: id,
        title: title,
        columns: columns,
        rows: rows,
      ),
      id,
      isAr: _isAr,
    );
  }

  Future<void> _printTickets(AppLocalizations l10n) async {
    await _printTable(
      id: 'ops_tickets',
      title: l10n.opsDeskPrintTickets,
      columns: _isAr
          ? const ['الحالة', 'النوع', 'الموضوع', 'التفاصيل', 'وقت الرفع']
          : const ['Status', 'Kind', 'Subject', 'Details', 'Submitted'],
      rows: _complaints
          .map(
            (r) => [
              _ticketStatusLabel(l10n, r.status),
              _ticketKindLabel(l10n, r.kind),
              r.subject,
              r.body,
              _opsWhen(r.createdAt),
            ],
          )
          .toList(),
    );
  }

  Future<void> _printAudit(AppLocalizations l10n) async {
    await _printTable(
      id: 'ops_audit',
      title: l10n.opsDeskPrintAudit,
      columns: _isAr
          ? const ['الوقت', 'الإجراء', 'الجدول', 'المعرف']
          : const ['Time', 'Action', 'Table', 'Id'],
      rows: _audit
          .map(
            (r) => [
              DateHelper.fmtCivilDateTimeRaw(r['created_at'], isAr: _isAr),
              '${r['action'] ?? ''}',
              '${r['target_table'] ?? ''}',
              '${r['target_id'] ?? ''}',
            ],
          )
          .toList(),
    );
  }

  Future<void> _printUsers(AppLocalizations l10n) async {
    await _printTable(
      id: 'ops_users',
      title: l10n.opsDeskPrintUsers,
      columns: _isAr
          ? const [
              'الاسم',
              'رقم الهوية / الإقامة',
              'الصفة',
              'التحقق',
              'الجوال',
              'دخول',
              'خروج',
              'مبيعات',
            ]
          : const [
              'Name',
              'National ID / Iqama',
              'Account type',
              'Verification',
              'Mobile',
              'Logins',
              'Logouts',
              'Sales',
            ],
      rows: _directory
          .map(
            (u) => [
              _opsPersonName(u),
              _opsNationalId(u),
              _accountTypeLabel(l10n, '${u['account_type'] ?? ''}'),
              _verificationLabel(l10n, '${u['verification'] ?? ''}'),
              _opsPhone(u),
              '${u['logins'] ?? ''}',
              '${u['logouts'] ?? ''}',
              '${u['sales'] ?? ''}',
            ],
          )
          .toList(),
    );
  }

  Future<void> _printIntel(AppLocalizations l10n) async {
    final logins = (_intel['most_logins'] is List)
        ? (_intel['most_logins'] as List).whereType<Map>()
        : const <Map>[];
    final sales = (_intel['most_sales'] is List)
        ? (_intel['most_sales'] as List).whereType<Map>()
        : const <Map>[];
    await _printTable(
      id: 'ops_intel',
      title: l10n.opsDeskPrintIntel,
      columns: _isAr
          ? const ['القائمة', 'الاسم', 'رقم الهوية / الإقامة', 'الصفة', 'العدد']
          : const [
              'List',
              'Name',
              'National ID / Iqama',
              'Account type',
              'Count'
            ],
      rows: [
        ...logins.map(
          (r) {
            final m = Map<String, dynamic>.from(r);
            return [
              l10n.opsDeskMostLogins,
              _opsPersonName(m),
              _opsNationalId(m),
              _accountTypeLabel(l10n, '${m['account_type'] ?? ''}'),
              '${m['cnt'] ?? ''}',
            ];
          },
        ),
        ...sales.map(
          (r) {
            final m = Map<String, dynamic>.from(r);
            return [
              l10n.opsDeskMostSales,
              _opsPersonName(m),
              _opsNationalId(m),
              _accountTypeLabel(l10n, '${m['account_type'] ?? ''}'),
              '${m['cnt'] ?? ''}',
            ];
          },
        ),
      ],
    );
  }

  Future<void> _printCampaigns(AppLocalizations l10n) async {
    await _printTable(
      id: 'ops_campaigns',
      title: l10n.opsDeskPrintCampaigns,
      columns: _isAr
          ? const ['العنوان', 'الجمهور', 'الحالة', 'أُرسل', 'البداية']
          : const ['Title', 'Audience', 'Status', 'Sent', 'Starts'],
      rows: _campaigns
          .map(
            (c) => [
              LocaleContent.pick(
                isAr: _isAr,
                ar: '${c['title_ar'] ?? ''}',
                en: '${c['title_en'] ?? ''}',
                fallback: '${c['title_ar'] ?? c['title_en'] ?? ''}',
              ),
              '${c['account_type'] ?? l10n.opsDeskCampaignAllTypes}',
              '${c['status'] ?? ''}',
              '${c['sent_count'] ?? ''}',
              DateHelper.fmtCivilDateTimeRaw(c['starts_at'], isAr: _isAr),
            ],
          )
          .toList(),
    );
  }

  Future<void> _printReports(AppLocalizations l10n) async {
    await _printTable(
      id: 'ops_listing_reports',
      title: l10n.opsDeskTabReports,
      columns: _isAr
          ? const ['العقار', 'الحالة', 'ملاحظة']
          : const ['Property', 'Status', 'Note'],
      rows: _reports
          .map(
            (r) => [
              '${r['property_id'] ?? ''}',
              '${r['status'] ?? ''}',
              '${r['note'] ?? ''}',
            ],
          )
          .toList(),
    );
  }

  Future<void> _resolveTicket(SupportTicketRow row) async {
    final res = await _tickets.staffReply(
      complaintId: row.id,
      reply: row.adminReply?.trim().isNotEmpty == true
          ? row.adminReply!.trim()
          : (_isAr ? 'تم إغلاق التذكرة.' : 'Ticket closed.'),
      status: 'resolved',
    );
    await _snack(res);
    await _load();
  }

  Future<void> _snack(Map<String, dynamic> res, {String? okText}) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    AppNotice.offer(
      context,
      SnackBar(
        content: Text(
          res['ok'] == true
              ? (okText ?? l10n.opsDeskSaved)
              : '${res['error'] ?? l10n.opsDeskForbidden}',
        ),
      ),
    );
  }

  Future<void> _reply(SupportTicketRow row) async {
    final l10n = AppLocalizations.of(context)!;
    await _tickets.staffOpenTicket(row.id);
    await _tickets.dismissTicketNotice(row.shortRef);
    await _load();
    if (!mounted) return;
    var latest = row;
    for (final t in _complaints) {
      if (t.id == row.id) {
        latest = t;
        break;
      }
    }
    final ctrl = TextEditingController(
      text: SupportTicketAssist.draftStaffReply(
        isAr: _isAr,
        subject: latest.subject,
        body: latest.body,
        kind: latest.kind,
      ),
    );
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        Widget cell(String t) => Text(
              t,
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
            );
        return AlertDialog(
          title: Text(l10n.opsTabTickets),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SupportLabeledTable(
                    rows: [
                      SupportLabeledRow(
                        label: l10n.supportComplaintSubjectLabel,
                        child: cell(latest.subject),
                      ),
                      SupportLabeledRow(
                        label: l10n.supportComplaintDetailsLabel,
                        child: cell(latest.body),
                      ),
                      SupportLabeledRow(
                        label: l10n.opsDeskTicketSubmittedAt,
                        child: cell(_opsWhen(latest.createdAt)),
                      ),
                      SupportLabeledRow(
                        label: l10n.opsDeskTicketRequester,
                        child: cell(
                          latest.submitterName.isEmpty
                              ? _ticketPerson(latest.details, requester: true)
                              : latest.submitterName,
                        ),
                      ),
                      if (latest.submitterPhone.isNotEmpty)
                        SupportLabeledRow(
                          label: l10n.supportSubmitterPhoneLabel,
                          child: Text(
                            PhoneDisplay.forUi(
                              latest.submitterPhone,
                              isAr: _isAr,
                            ),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      if (latest.receivedByName.isNotEmpty)
                        SupportLabeledRow(
                          label: l10n.supportTicketReceivedBy,
                          child: cell(
                            '${latest.receivedByName} · ${_opsWhen(latest.receivedAt)}',
                          ),
                        ),
                      SupportLabeledRow(
                        label: l10n.supportTicketStatusLabel,
                        child: cell(_ticketStatusLabel(l10n, latest.status)),
                      ),
                    ],
                  ),
                  if (latest.attachments.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SupportSectionCard(
                      title: l10n.supportAttachmentsLabel,
                      child: Column(
                        children: [
                          for (final a in latest.attachments)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: const Icon(Icons.attach_file_rounded),
                              title: Text(a.name),
                              trailing: TextButton(
                                onPressed: () async {
                                  final url =
                                      await _tickets.signedAttachmentUrl(a);
                                  if (url == null || url.isEmpty) return;
                                  final u = Uri.tryParse(url);
                                  if (u == null) return;
                                  await launchUrl(
                                    u,
                                    mode: LaunchMode.externalApplication,
                                  );
                                },
                                child:
                                    Text(l10n.supportTicketDownloadAttachment),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SupportSectionCard(
                    title: l10n.opsDeskTicketReplySection,
                    subtitle: SupportTicketPolicy.hasStaffReply(latest)
                        ? _opsWhen(
                            DateHelper.tryParse(
                                latest.details['admin_reply_at']),
                          )
                        : l10n.opsDeskTicketNoStaffReply,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if ((latest.adminReply ?? '').trim().isNotEmpty)
                          Text(latest.adminReply!),
                        ...latest.chatThread.map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '${m['role'] ?? ''}: ${m['text'] ?? ''}',
                              style: Theme.of(ctx).textTheme.bodySmall,
                            ),
                          ),
                        ),
                        AqarTextField(
                          controller: ctrl,
                          minLines: 4,
                          maxLines: 10,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            hintText: l10n.opsDeskReplyHint,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SupportSectionCard(
                    title: l10n.opsDeskTicketEscalationSection,
                    subtitle: SupportTicketPolicy.isEscalated(latest)
                        ? l10n.opsDeskTicketStatusEscalated
                        : (SupportTicketPolicy.slaElapsed(latest)
                            ? l10n.opsDeskSlaOverdue
                            : l10n.opsDeskSlaWaiting),
                    tone: SupportTicketPolicy.isEscalated(latest)
                        ? cs.error.withValues(alpha: 0.45)
                        : null,
                    child: Text(
                      l10n.supportTicketSlaHours,
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                ctrl.text = SupportTicketAssist.draftStaffReply(
                  isAr: _isAr,
                  subject: row.subject,
                  body: row.body,
                  kind: row.kind,
                );
              },
              child: Text(l10n.opsDeskAiDraft),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.opsDeskSendReply),
            ),
          ],
        );
      },
    );
    final text = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || !mounted) return;
    final res = await _tickets.staffReply(
      complaintId: row.id,
      reply: text,
    );
    await _snack(res);
    await _load();
  }

  Future<void> _reviewReport(Map<String, dynamic> row, String decision) async {
    final res = await _acct.reviewListingReport(
      reportId: '${row['id']}',
      decision: decision,
    );
    await _snack(res, okText: decision);
    await _load();
  }

  bool _teamWriting = false;

  Map<String, String> _teamLabels(AppLocalizations l10n) => {
        'can_grant': l10n.opsDeskRoleDeputy,
        'can_support': l10n.opsDeskRoleSupport,
        'can_moderate': l10n.opsDeskRoleCompliance,
        'can_finance': l10n.opsDeskRoleFinance,
        'can_ads': l10n.opsDeskRoleAds,
        'can_promo': l10n.opsDeskRolePromo,
        'can_ban': l10n.opsDeskRoleBan,
        'can_team_comms': l10n.opsDeskRoleTeam,
      };

  bool _hasTeamCap(Map<String, dynamic> user, String key) {
    if (user['is_active'] != false) return user[key] == true;
    final roles = user['roles'];
    const names = {
      'can_grant': 'deputy',
      'can_moderate': 'compliance',
      'can_team_comms': 'team',
    };
    return roles is List && roles.contains(names[key] ?? key.substring(4));
  }

  Future<void> _editMember(Map<String, dynamic> user,
      {bool revoke = false, bool adding = false}) async {
    final auth = Supabase.instance.client.auth;
    final actor = auth.currentUser?.id;
    final id = '${user['user_id'] ?? ''}';
    bool current() =>
        mounted && _isOwner && actor != null && auth.currentUser?.id == actor;
    if (_teamWriting || !current() || id.isEmpty || actor == id) return;
    final l10n = AppLocalizations.of(context)!;
    final labels = _teamLabels(l10n);
    if (adding && _team.any((row) => row['user_id'] == id)) {
      await _snack({'ok': false, 'error': l10n.opsDeskTeamFailure});
      return;
    }
    final active = adding || user['is_active'] == true;
    var enabled = active;
    final caps = {
      for (final key in labels.keys)
        key: !adding && _hasTeamCap(user, key),
    };
    if (!adding &&
        (user['is_owner'] != false ||
            user['is_active'] is! bool ||
            labels.keys.any((key) => user[key] is! bool))) {
      await _snack({'ok': false, 'error': l10n.opsDeskTeamFailure});
      return;
    }
    setState(() => _teamWriting = true);
    try {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
          final changed = enabled != active ||
              caps.entries.any((e) => e.value != _hasTeamCap(user, e.key));
          final valid = revoke ||
              ((adding || changed) &&
                  caps.containsValue(true) &&
                  (!adding || enabled));
          return AlertDialog(
            scrollable: true,
            title: Text(revoke ? l10n.opsDeskRevoke : l10n.opsDeskTeamEdit),
            content: SizedBox(
              width: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_opsPersonName(user),
                      style: Theme.of(ctx).textTheme.titleMedium),
                  if (revoke)
                    Text(l10n.opsDeskTeamConfirmRevoke)
                  else ...[
                    if (!adding)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(enabled
                            ? l10n.opsDeskTeamActive
                            : l10n.opsDeskTeamInactive),
                        value: enabled,
                        onChanged: (v) => update(() => enabled = v),
                      ),
                    Text(l10n.opsDeskTeamHint),
                    for (final entry in labels.entries)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: caps[entry.key],
                        title: Text(entry.value),
                        onChanged: (v) =>
                            update(() => caps[entry.key] = v == true),
                      ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(ctx, true) : null,
                child: Text(revoke ? l10n.opsDeskRevoke : l10n.opsDeskTeamSave),
              ),
            ],
          );
        }),
      );
      if (ok != true || !current()) return;
      final result = revoke
          ? await _acct.revokeOps(id)
          : await _acct.grantOps(
              userId: id,
              active: enabled,
              support: caps['can_support']!,
              moderate: caps['can_moderate']!,
              finance: caps['can_finance']!,
              grant: caps['can_grant']!,
              ads: caps['can_ads']!,
              promo: caps['can_promo']!,
              ban: caps['can_ban']!,
              teamComms: caps['can_team_comms']!,
            );
      if (!current()) return;
      await _snack({
        'ok': result['ok'] == true,
        'error': l10n.opsDeskTeamFailure,
      });
      if (!current()) return;
      await _load();
    } finally {
      if (mounted) setState(() => _teamWriting = false);
    }
  }

  Future<void> _publishAd() async {
    if (_adSaving || !_canAds) return;
    final hasMedia = _adFile != null || _adMediaPath != null;
    if (_adTitleAr.text.trim().isEmpty ||
        _adTitleEn.text.trim().isEmpty ||
        (hasMedia &&
            (_adAltAr.text.trim().isEmpty || _adAltEn.text.trim().isEmpty)) ||
        (!hasMedia && _adSocial.text.trim().isNotEmpty) ||
        !PlatformAdMedia.validHttps(_adLink.text) ||
        !PlatformAdMedia.validHttps(_adSocial.text) ||
        !PlatformAdMedia.validHttps(_adImage.text)) {
      await _snack({
        'ok': false,
        'error': _isAr
            ? 'العنوانان مطلوبان، والوصف البديل باللغتين مطلوب للملف. الروابط يجب أن تبدأ بـ HTTPS، والرابط الاجتماعي يتطلب ملفاً.'
            : 'Both titles and both media alt texts are required. Links must use HTTPS; a social link requires media.'
      });
      return;
    }
    setState(() => _adSaving = true);
    String? uploaded;
    try {
      if (_adFile != null) uploaded = await PlatformAdMedia.upload(_adFile!);
      final path = uploaded ?? _adMediaPath;
      final kind = _adFile == null
          ? _adMediaKind
          : PlatformAdMedia.forFile(_adFile!.name, _adFile!.size)!.kind;
      if (uploaded != null) {
        _adMediaPath = uploaded;
        _adMediaKind = kind;
        _adFile = null;
      }
      final res = await _acct.upsertLoginAd(
        titleAr: _adTitleAr.text.trim(),
        titleEn: _adTitleEn.text.trim(),
        subtitleAr: _adSubAr.text.trim(),
        subtitleEn: _adSubEn.text.trim(),
        imageUrl: path != null
            ? (kind == 'image'
                ? Supabase.instance.client.storage
                    .from('platform-ads')
                    .getPublicUrl(path)
                : null)
            : (_adImage.text.trim().isEmpty ? null : _adImage.text.trim()),
        linkUrl: _adLink.text.trim().isEmpty ? null : _adLink.text.trim(),
        placement: _adPlacement,
        id: _editingAdId,
        mediaKind: kind,
        mediaPath: path,
        mediaAltAr: _adAltAr.text.trim(),
        mediaAltEn: _adAltEn.text.trim(),
        socialUrl: _adSocial.text.trim().isEmpty ? null : _adSocial.text.trim(),
      );
      await _snack(res,
          okText: res['status'] == 'approved'
              ? (_isAr ? 'تمت الموافقة والنشر.' : 'Approved and published.')
              : (_isAr
                  ? 'أُرسل الإعلان للمراجعة؛ لم يُنشر بعد.'
                  : 'Submitted for review; not published yet.'));
      if (res['ok'] == true && mounted) {
        _startNewAdDraft();
        await _load();
      }
    } catch (e) {
      if (_adFile?.readStream != null) _adFile = null;
      await _snack({'ok': false, 'error': e.toString()});
    } finally {
      if (mounted) setState(() => _adSaving = false);
    }
  }

  Future<void> _pickAdMedia() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: PlatformAdMedia.extensions,
        withData: false,
        withReadStream: kIsWeb,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      if (PlatformAdMedia.forFile(file.name, file.size) == null) {
        await _snack({
          'ok': false,
          'error': _isAr
              ? 'نوع الملف أو حجمه غير مدعوم.'
              : 'Unsupported file type or size.'
        });
        return;
      }
      setState(() => _adFile = file);
    } catch (e) {
      await _snack({'ok': false, 'error': e.toString()});
    }
  }

  Future<void> _savePromo() async {
    final v = double.tryParse(_promoValue.text.trim()) ?? 0;
    final maxRaw = _promoMax.text.trim();
    final res = await _acct.upsertPromo(
      code: _promoCode.text.trim(),
      kind: _promoKind,
      value: v,
      titleAr: _promoTitleAr.text.trim(),
      titleEn: _promoTitleEn.text.trim(),
      active: _promoActive,
      maxRedemptions: maxRaw.isEmpty ? null : int.tryParse(maxRaw),
      validFrom: _promoFrom,
      validTo: _promoTo,
      campaignKey: _promoCampaign.text.trim(),
    );
    await _snack(res);
    await _load();
  }

  String _promoKindLabel(AppLocalizations l10n, String kind) {
    switch (kind) {
      case 'fixed_off':
        return l10n.opsDeskPromoKindFixed;
      case 'trial_days':
        return l10n.opsDeskPromoKindTrial;
      case 'first_payment_bonus':
        return l10n.opsDeskPromoKindBonus;
      default:
        return l10n.opsDeskPromoKindPercent;
    }
  }

  Future<void> _sharePromoCode(String code) async {
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    AppNotice.offer(
      context,
      SnackBar(content: Text(l10n.opsDeskPromoCopied)),
    );
    try {
      await Share.share(code, subject: l10n.opsDeskPromoCode);
    } catch (_) {}
  }

  Future<void> _openPromoRedemptions(Map<String, dynamic> promo) async {
    final l10n = AppLocalizations.of(context)!;
    final id = '${promo['id'] ?? ''}';
    if (id.isEmpty) return;
    final filter = TextEditingController();
    var rows = await _acct.promoRedemptions(id);
    if (!mounted) return;
    var generation = 0;

    Future<void> refresh(StateSetter setLocal) async {
      final request = ++generation;
      final next = await _acct.promoRedemptions(id, q: filter.text.trim());
      if (request != generation) return;
      rows = next;
      setLocal(() {});
    }

    List<String> cols() => _isAr
        ? const ['الاسم', 'رقم الهوية / الإقامة', 'الصفة', 'الوقت', 'المبلغ']
        : const [
            'Name',
            'National ID / Iqama',
            'Account type',
            'Time',
            'Amount'
          ];
    List<List<String>> table() => rows
        .map(
          (r) => [
            _opsPersonName(r),
            _opsNationalId(r),
            _accountTypeLabel(l10n, '${r['account_type'] ?? ''}'),
            _opsWhen(r['created_at']),
            '${r['amount'] ?? ''}',
          ],
        )
        .toList();

    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.75,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Text(
                      '${l10n.opsDeskPromoRedemptions} · ${promo['code'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    AqarTextField(
                      controller: filter,
                      decoration: InputDecoration(
                        hintText: l10n.opsDeskPromoFilterHint,
                        suffixIcon: IconButton(
                          icon: Icon(appGlyph(Icons.search_rounded)),
                          onPressed: () => unawaited(refresh(setLocal)),
                        ),
                      ),
                      onChanged: (_) => unawaited(refresh(setLocal)),
                      onSubmitted: (_) => unawaited(refresh(setLocal)),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: rows.isEmpty
                              ? null
                              : () => unawaited(
                                    _printTable(
                                      id: 'ops_promo_used',
                                      title:
                                          '${l10n.opsDeskPromoRedemptions} ${promo['code'] ?? ''}',
                                      columns: cols(),
                                      rows: table(),
                                    ),
                                  ),
                          icon: const Icon(Icons.print_outlined),
                          label: Text(l10n.opsDeskPrint),
                        ),
                        OutlinedButton.icon(
                          onPressed: rows.isEmpty
                              ? null
                              : () => unawaited(
                                    _exportTable(
                                      id: 'ops_promo_used',
                                      title:
                                          '${l10n.opsDeskPromoRedemptions} ${promo['code'] ?? ''}',
                                      columns: cols(),
                                      rows: table(),
                                    ),
                                  ),
                          icon: const Icon(Icons.table_view_outlined),
                          label: Text(l10n.opsDeskPromoExport),
                        ),
                        OutlinedButton.icon(
                          onPressed: rows.isEmpty
                              ? null
                              : () => unawaited(
                                    _exportExcelTable(
                                      id: 'ops_promo_used',
                                      title:
                                          '${l10n.opsDeskPromoRedemptions} ${promo['code'] ?? ''}',
                                      columns: cols(),
                                      rows: table(),
                                    ),
                                  ),
                          icon: const Icon(Icons.grid_on_outlined),
                          label: Text(l10n.opsDeskExportExcel),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (rows.isEmpty) Text(l10n.opsDeskNoUsers),
                    ...rows.map(
                      (r) => Card(
                        child: ListTile(
                          title: Text(_opsPersonName(r)),
                          subtitle: Text(
                            '${l10n.opsDeskNationalId}: ${_opsNationalId(r).isEmpty ? '—' : _opsNationalId(r)} · '
                            '${_accountTypeLabel(l10n, '${r['account_type'] ?? ''}')}\n'
                            '${_opsWhen(r['created_at'])} · ${r['amount'] ?? ''}',
                          ),
                          isThreeLine: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    filter.dispose();
  }

  Future<void> _grantPlan(Map<String, dynamic> u) async {
    final l10n = AppLocalizations.of(context)!;
    final userId = '${u['user_id'] ?? ''}';
    if (userId.isEmpty) return;
    final suggested = await _acct.suggestedPlans(userId);
    if (!mounted) return;
    if (suggested['ok'] != true) {
      await _snack(suggested);
      return;
    }
    final free = suggested['free_tier'] == true;
    final plans = (suggested['rows'] is List)
        ? (suggested['rows'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    String? planId = plans.isEmpty ? null : '${plans.first['id']}';
    var months = 12;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text(l10n.opsDeskGrantPlan),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_opsPersonName(u)}\n'
                      '${l10n.opsDeskNationalId}: ${_opsNationalId(u).isEmpty ? '—' : _opsNationalId(u)}\n'
                      '${_accountTypeLabel(l10n, '${u['account_type'] ?? ''}')}',
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.opsDeskGrantPlanHint),
                    const SizedBox(height: 12),
                    if (free)
                      Text(
                        l10n.opsDeskGrantIndividualWhy,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, height: 1.4),
                      )
                    else ...[
                      DropdownButtonFormField<String>(
                        initialValue: planId,
                        decoration: InputDecoration(
                          labelText: l10n.opsDeskGrantPlan,
                        ),
                        items: [
                          for (final p in plans)
                            DropdownMenuItem(
                              value: '${p['id']}',
                              child: Text(
                                LocaleContent.pick(
                                  isAr: _isAr,
                                  ar: '${p['name_ar'] ?? ''}',
                                  en: '${p['name_en'] ?? ''}',
                                ),
                              ),
                            ),
                        ],
                        onChanged: (v) => setLocal(() => planId = v),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: months,
                        decoration: InputDecoration(
                          labelText: l10n.opsDeskGrantMonths,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 1,
                            child: Text(l10n.opsDeskGrantMonth1),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text(l10n.opsDeskGrantMonth3),
                          ),
                          DropdownMenuItem(
                            value: 6,
                            child: Text(l10n.opsDeskGrantMonth6),
                          ),
                          DropdownMenuItem(
                            value: 12,
                            child: Text(l10n.opsDeskGrantMonth12),
                          ),
                        ],
                        onChanged: (v) => setLocal(() => months = v ?? 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
              ),
              if (!free)
                FilledButton(
                  onPressed:
                      planId == null ? null : () => Navigator.pop(ctx, true),
                  child: Text(l10n.opsDeskGrantConfirm),
                ),
            ],
          ),
        );
      },
    );
    if (ok != true || free || planId == null || !mounted) return;
    final res = await _acct.grantPlan(
      userId: userId,
      planId: planId!,
      months: months,
    );
    await _snack(res, okText: l10n.opsDeskGrantOk);
  }

  Future<void> _broadcastTeam() async {
    final res = await _acct.broadcastTeam(
      titleAr: _noticeTitleAr.text.trim(),
      titleEn: _noticeTitleEn.text.trim(),
      bodyAr: _noticeBodyAr.text.trim(),
      bodyEn: _noticeBodyEn.text.trim(),
    );
    await _snack(res);
  }

  Future<void> _banUser(String userId) async {
    final l10n = AppLocalizations.of(context)!;
    final ctrl = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.opsDeskBan),
        content: AqarTextField(
          controller: ctrl,
          decoration: InputDecoration(labelText: l10n.opsDeskBanReason),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.opsDeskBan),
          ),
        ],
      ),
    );
    final reason = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || !mounted) return;
    final res = await _acct.platformBanUser(userId: userId, reason: reason);
    await _snack(res);
    await _searchUsers();
  }

  Future<void> _liftBan(String userId) async {
    final res = await _acct.platformLiftBan(userId);
    await _snack(res);
    await _searchUsers();
  }

  Future<void> _terminateSessions(String userId) async {
    final res = await _acct.platformTerminateUserSessions(userId);
    await _snack(res);
  }

  Future<void> _noticeToUser(Map<String, dynamic> u) async {
    final l10n = AppLocalizations.of(context)!;
    _noticeUserId.text = '${u['user_id'] ?? ''}';
    final nid = _opsNationalId(u);
    final name = _opsPersonName(u);
    setState(() {
      _noticeTargetCaption = [
        name,
        if (nid.isNotEmpty) '${l10n.opsDeskNationalId}: $nid',
      ].where((e) => e.trim().isNotEmpty).join(' · ');
    });
    if (!mounted) return;
    AppNotice.offer(
      context,
      SnackBar(content: Text(l10n.opsDeskSendNoticeTo)),
    );
  }

  String _opsPersonName(Map<String, dynamic> u) {
    final fromRow = ProfileGreetingFromRow.displayName(u, isAr: _isAr);
    if (fromRow != null && fromRow.trim().isNotEmpty) return fromRow.trim();
    return LocaleContent.pick(
      isAr: _isAr,
      ar: '${u['name_ar'] ?? u['name'] ?? ''}',
      en: '${u['name_en'] ?? ''}',
      fallback: '${u['office_name'] ?? ''}',
    );
  }

  String _opsNationalId(Map<String, dynamic> u) {
    for (final k in const [
      'national_id',
      'unified_national_number',
      'username',
    ]) {
      final digits = '${u[k] ?? ''}'.replaceAll(RegExp(r'\D'), '');
      if (digits.length == 10) return digits;
    }
    final nid = '${u['national_id'] ?? ''}'.trim();
    if (nid.isNotEmpty && !nid.contains('-')) return nid;
    return '';
  }

  String _opsPhone(Map<String, dynamic> u) => '${u['phone'] ?? ''}'.trim();

  String _opsWhen(dynamic v) {
    final d = DateHelper.tryParse(v);
    if (d == null) return '—';
    return DateHelper.fmtCivilDateTime(d, isAr: _isAr);
  }

  String _verificationLabel(AppLocalizations l10n, String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (isProfileVerificationComplete(v)) return l10n.badgeVerifiedShort;
    if (v.contains('pending')) return l10n.opsDeskVerifyPending;
    if (v.contains('reject')) return l10n.opsDeskVerifyRejected;
    return l10n.opsDeskVerifyNone;
  }

  String _staffCapsLabel(AppLocalizations l10n, Map<String, dynamic> u) {
    if (u['is_owner'] == true) return l10n.opsDeskRoleOwner;
    final parts = [
      for (final e in _teamLabels(l10n).entries)
        if (_hasTeamCap(u, e.key)) e.value,
    ];
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  String _ticketKindLabel(AppLocalizations l10n, String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'suggestion':
        return l10n.opsDeskTicketKindSuggestion;
      default:
        return l10n.opsDeskTicketKindComplaint;
    }
  }

  String _ticketStatusLabel(AppLocalizations l10n, String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'resolved':
      case 'closed':
        return l10n.opsDeskTicketStatusResolved;
      case 'escalated':
        return l10n.opsDeskTicketStatusEscalated;
      default:
        return l10n.opsDeskTicketStatusOpen;
    }
  }

  String _ticketPerson(Map<String, dynamic> details,
      {required bool requester}) {
    if (requester) {
      return LocaleContent.pick(
        isAr: _isAr,
        ar: '${details['requester_name_ar'] ?? details['requester_name'] ?? ''}',
        en: '${details['requester_name_en'] ?? ''}',
        fallback: '${details['requester_name'] ?? ''}',
      );
    }
    return LocaleContent.pick(
      isAr: _isAr,
      ar: '${details['assigned_name_ar'] ?? details['assigned_name'] ?? ''}',
      en: '${details['assigned_name_en'] ?? ''}',
      fallback: '${details['assigned_name'] ?? ''}',
    );
  }

  String _feeKeyLabel(String key) {
    switch (key) {
      case PlatformFeeCatalog.instantMarketRequest:
        return _isAr ? 'الطلب الفوري' : 'Instant request';
      case PlatformFeeCatalog.saveCardVerify:
        return _isAr ? 'توثيق بطاقة محفوظة' : 'Saved-card verification';
      case PlatformFeeCatalog.guestOneTimeDeal:
        return _isAr ? 'صفقة زائر لمرة واحدة' : 'Guest one-time deal';
      default:
        return LocaleContent.forUi(key.replaceAll('_', ' '), isAr: _isAr);
    }
  }

  String _accountTypeLabel(AppLocalizations l10n, String? raw) {
    switch (AppRoleHelper.fromAccountType(raw)) {
      case AppRoleKind.ownerIndividual:
        return l10n.opsTitleOwnerIndividual;
      case AppRoleKind.marketer:
        return l10n.opsTitleMarketer;
      case AppRoleKind.realEstateOffice:
        return l10n.opsTitleOffice;
      case AppRoleKind.realEstateCompany:
        return l10n.opsTitleCompany;
      case AppRoleKind.realEstateInstitution:
        return l10n.opsTitleInstitution;
      case AppRoleKind.agency:
        return l10n.opsTitleAgency;
      case AppRoleKind.publicUser:
        return l10n.opsTitleUser;
    }
  }

  Future<DateTime?> _pickDateTime(DateTime? current) async {
    final date = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return current;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current ?? DateTime.now()),
    );
    if (time == null) return DateTime(date.year, date.month, date.day);
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _saveCampaign() async {
    final res = await _acct.upsertCampaign(
      titleAr: _campTitleAr.text.trim(),
      titleEn: _campTitleEn.text.trim(),
      bodyAr: _campBodyAr.text.trim(),
      bodyEn: _campBodyEn.text.trim(),
      mediaUrl: _campMedia.text.trim().isEmpty ? null : _campMedia.text.trim(),
      deepRoute: _campDeepRoute,
      accountType: _campaignAudience,
      targetQ: _campTarget.text.trim(),
      startsAt: _campStart,
      endsAt: _campEnd,
      sendAll: _campSendAll,
      kind: _campIdleNudge ? 'idle_nudge' : 'broadcast',
    );
    await _snack(res);
    await _load();
  }

  Future<void> _dispatchCampaign(String id) async {
    final res = await _acct.dispatchCampaign(id);
    await _snack(res);
    await _load();
  }

  String _fmtHours(dynamic seconds) {
    final n =
        seconds is num ? seconds.toInt() : int.tryParse('${seconds ?? 0}') ?? 0;
    final h = n ~/ 3600;
    final m = (n % 3600) ~/ 60;
    return '${h}h ${m}m';
  }

  Future<void> _openReceipts(String id) async {
    final l10n = AppLocalizations.of(context)!;
    final res = await _acct.campaignReceipts(id);
    if (!mounted) return;
    final rows = (res['rows'] is List)
        ? (res['rows'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  '${l10n.opsDeskCampaignReceipts} · ${l10n.opsDeskReceiptDelivered}: ${res['delivered'] ?? 0} · ${l10n.opsDeskReceiptRead}: ${res['read'] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: rows.isEmpty
                        ? null
                        : () => unawaited(
                              _printTable(
                                id: 'ops_receipts',
                                title: l10n.opsDeskCampaignReceipts,
                                columns: _isAr
                                    ? const [
                                        'الاسم',
                                        'رقم الهوية / الإقامة',
                                        'وُصل',
                                        'قُرئ'
                                      ]
                                    : const [
                                        'Name',
                                        'National ID / Iqama',
                                        'Delivered',
                                        'Read',
                                      ],
                                rows: rows
                                    .map(
                                      (r) => [
                                        _opsPersonName(r),
                                        _opsNationalId(r),
                                        _opsWhen(r['delivered_at']),
                                        _opsWhen(r['read_at']),
                                      ],
                                    )
                                    .toList(),
                              ),
                            ),
                    icon: const Icon(Icons.print_outlined),
                    label: Text(l10n.opsDeskPrint),
                  ),
                ),
                ...rows.map(
                  (r) => Card(
                    child: ListTile(
                      title: Text(_opsPersonName(r)),
                      subtitle: Text(
                        '${l10n.opsDeskNationalId}: ${_opsNationalId(r).isEmpty ? '—' : _opsNationalId(r)}\n'
                        '${l10n.opsDeskReceiptDelivered}: ${_opsWhen(r['delivered_at'])}\n'
                        '${l10n.opsDeskReceiptRead}: ${_opsWhen(r['read_at'])}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _filterChip(
    AppLocalizations l10n,
    String value,
    String label,
  ) {
    return FilterChip(
      label: Text(label),
      selected: _userFilter == value,
      onSelected: (_) {
        setState(() => _userFilter = _userFilter == value ? 'all' : value);
        unawaited(_searchUsers());
      },
    );
  }

  Widget _opsDataTable({
    required List<String> columns,
    required List<List<String>> rows,
    void Function(int index)? onTap,
  }) {
    return AqarScrollbarShell(
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            headingRowHeight: 40,
            dataRowMinHeight: 44,
            dataRowMaxHeight: 52,
            columns: [
              for (final c in columns)
                DataColumn(
                  label: Text(
                    c,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
            ],
            rows: [
              for (var i = 0; i < rows.length; i++)
                DataRow(
                  onSelectChanged: onTap == null ? null : (_) => onTap(i),
                  cells: [
                    for (final cell in rows[i])
                      DataCell(Text(cell,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _watchChip(String label, String value) {
    return Chip(
      label: Text('$label: $value'),
    );
  }

  Widget _opsStrip(AppLocalizations l10n) {
    final onlineUsers = _acct.lastUsersOnlineCount;
    final staffOnline = _teamTime.where((u) => u['online'] == true).length;
    return Material(
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              l10n.opsDeskOnlineNow(onlineUsers),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(l10n.opsDeskStaffOnline(staffOnline)),
            if (_canFinance && _billingWatch['ok'] == true)
              Text(
                '${l10n.opsDeskSubsActive}: ${_billingWatch['subs_active'] ?? 0}',
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openUserActions(Map<String, dynamic> u) async {
    final l10n = AppLocalizations.of(context)!;
    final id = '${u['user_id'] ?? ''}';
    if (id.isEmpty) return;
    final staff = u['is_staff'] == true;
    final banned = u['banned'] == true;
    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(_opsPersonName(u)),
                subtitle: Text(
                  '${l10n.opsDeskNationalId}: ${_opsNationalId(u).isEmpty ? '—' : _opsNationalId(u)}\n'
                  '${_accountTypeLabel(l10n, '${u['account_type'] ?? ''}')}'
                  '${_opsPhone(u).isEmpty ? '' : '\n${l10n.opsDeskPhone}: ${_opsPhone(u)}'}'
                  '${'${u['license_no'] ?? ''}'.trim().isEmpty ? '' : '\n${l10n.opsDeskLicense}: ${u['license_no']}'}'
                  '\n${l10n.opsDeskVerification}: ${_verificationLabel(l10n, '${u['verification'] ?? ''}')}\n'
                  '${l10n.opsDeskLogins}: ${u['logins'] ?? 0} · ${l10n.opsDeskLogouts}: ${u['logouts'] ?? 0}\n'
                  '${l10n.opsDeskLastLogin}: ${_opsWhen(u['last_login'])}\n'
                  '${l10n.opsDeskLastLogout}: ${_opsWhen(u['last_logout'])}\n'
                  '${l10n.opsDeskSales}: ${u['sales'] ?? 0}',
                ),
                isThreeLine: true,
              ),
              if (_isOwner && !staff && id != Supabase.instance.client.auth.currentUser?.id &&
                  !_team.any((row) => row['user_id'] == id))
                ListTile(
                  leading: const Icon(Icons.group_add_outlined),
                  title: Text(l10n.opsDeskAddToTeam),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_editMember({...u, 'user_id': id}, adding: true));
                  },
                ),
              if (_canSupport || _canModerate)
                ListTile(
                  leading: Icon(appGlyph(Icons.edit_note_outlined)),
                  title: Text(l10n.opsDeskPatchProfile),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_patchProfile(u));
                  },
                ),
              if (_canFinance)
                ListTile(
                  leading: const Icon(Icons.card_membership_outlined),
                  title: Text(l10n.opsDeskGrantPlan),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_grantPlan(u));
                  },
                ),
              if (_canBan && !banned)
                ListTile(
                  leading: const Icon(Icons.block_outlined),
                  title: Text(l10n.opsDeskBan),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_banUser(id));
                  },
                ),
              if (_canBan && banned)
                ListTile(
                  leading: const Icon(Icons.lock_open_outlined),
                  title: Text(l10n.opsDeskLiftBan),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_liftBan(id));
                  },
                ),
              if (_canBan || _canGrant)
                ListTile(
                  leading: const Icon(Icons.logout_outlined),
                  title: Text(l10n.opsDeskTerminateSessions),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_terminateSessions(id));
                  },
                ),
              if (_canSupport || _isOwner)
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(l10n.opsDeskSendNoticeTo),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_noticeToUser(u));
                  },
                ),
              if (_opsNationalId(u).isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: Text(l10n.opsDeskCopyId),
                  onTap: () {
                    Clipboard.setData(
                      ClipboardData(text: _opsNationalId(u)),
                    );
                    Navigator.pop(ctx);
                    AppNotice.offer(
                      context,
                      SnackBar(content: Text(l10n.opsDeskCopiedNationalId)),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _sendNotice() async {
    final res = await _acct.sendNotice(
      userId: _noticeUserId.text.trim(),
      titleAr: _noticeTitleAr.text.trim(),
      titleEn: _noticeTitleEn.text.trim(),
      bodyAr: _noticeBodyAr.text.trim(),
      bodyEn: _noticeBodyEn.text.trim(),
    );
    await _snack(res);
  }

  Future<void> _saveFee(String key) async {
    final raw = _feeCtrls[key]?.text.trim() ?? '';
    final amt = double.tryParse(raw);
    if (amt == null) return;
    final res = await _acct.setFee(feeKey: key, amountSar: amt);
    await _snack(res);
    if (!mounted) return;
    try {
      await context.read<PlatformFeeCatalog>().refresh();
    } catch (_) {}
  }

  Future<void> _exitDenied() async {
    if (!mounted) return;
    await SafeSignOutService.signOutAndNavigateToLogin(context);
    if (!kIsWeb) {
      try {
        await SystemNavigator.pop();
      } catch (_) {}
    }
  }

  Future<void> _logout() async {
    if (!mounted) return;
    await SafeSignOutService.signOutAndNavigateToLogin(context);
  }

  void _onMenu(String value) {
    switch (value) {
      case 'lang_ar':
        unawaited(setAppLang('ar'));
        break;
      case 'lang_en':
        unawaited(setAppLang('en'));
        break;
      case 'theme_system':
        unawaited(setAppTheme(ThemeMode.system));
        break;
      case 'theme_light':
        unawaited(setAppTheme(ThemeMode.light));
        break;
      case 'theme_dark':
        unawaited(setAppTheme(ThemeMode.dark));
        break;
      case 'logout':
        unawaited(_logout());
        break;
    }
  }

  Widget _menu(AppLocalizations l10n, ColorScheme cs) {
    return PopupMenuButton<String>(
      tooltip: l10n.opsDeskOptions,
      icon: Icon(Icons.more_vert_rounded, color: cs.primary),
      onSelected: _onMenu,
      itemBuilder: (ctx) => [
        PopupMenuItem(value: 'lang_ar', child: Text(l10n.languageArabic)),
        PopupMenuItem(value: 'lang_en', child: Text(l10n.languageEnglish)),
        PopupMenuItem(value: 'theme_system', child: Text(l10n.themeSystem)),
        PopupMenuItem(value: 'theme_light', child: Text(l10n.themeLight)),
        PopupMenuItem(value: 'theme_dark', child: Text(l10n.themeDark)),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'logout', child: Text(l10n.logoutLabel)),
      ],
    );
  }

  Widget _ticketsTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _complaints.isEmpty
                  ? null
                  : () => unawaited(_printTickets(l10n)),
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.opsDeskPrintTickets),
            ),
            OutlinedButton.icon(
              onPressed: _complaints.isEmpty
                  ? null
                  : () => unawaited(
                        _exportExcelTable(
                          id: 'ops_tickets',
                          title: l10n.opsDeskPrintTickets,
                          columns: _isAr
                              ? const [
                                  'الحالة',
                                  'النوع',
                                  'الموضوع',
                                  'التفاصيل',
                                  'وقت الرفع',
                                ]
                              : const [
                                  'Status',
                                  'Kind',
                                  'Subject',
                                  'Details',
                                  'Submitted',
                                ],
                          rows: _complaints
                              .map(
                                (r) => [
                                  _ticketStatusLabel(l10n, r.status),
                                  _ticketKindLabel(l10n, r.kind),
                                  r.subject,
                                  r.body,
                                  _opsWhen(r.createdAt),
                                ],
                              )
                              .toList(),
                        ),
                      ),
              icon: const Icon(Icons.grid_on_outlined),
              label: Text(l10n.opsDeskExportExcel),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_complaints.isEmpty) Text(l10n.opsDeskNoTickets),
        ..._complaints.map((r) {
          final slaOverdue = SupportTicketPolicy.slaElapsed(r) &&
              !SupportTicketPolicy.isResolved(r);
          final escalated = SupportTicketPolicy.isEscalated(r);
          final hasReply = SupportTicketPolicy.hasStaffReply(r);
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SupportLabeledTable(
                    rows: [
                      SupportLabeledRow(
                        label: l10n.supportComplaintSubjectLabel,
                        child: Text(
                          r.subject,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      SupportLabeledRow(
                        label: l10n.supportComplaintDetailsLabel,
                        child: Text(
                          r.body,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SupportLabeledRow(
                        label: l10n.opsDeskTicketSubmittedAt,
                        child: Text(_opsWhen(r.createdAt)),
                      ),
                      SupportLabeledRow(
                        label: l10n.supportTicketStatusLabel,
                        child: Text(_ticketStatusLabel(l10n, r.status)),
                      ),
                      SupportLabeledRow(
                        label: l10n.opsDeskTicketRequester,
                        child: Text(
                          _ticketPerson(r.details, requester: true).isEmpty
                              ? (r.submitterName.isEmpty
                                  ? '—'
                                  : r.submitterName)
                              : _ticketPerson(r.details, requester: true),
                        ),
                      ),
                      if (r.submitterPhone.isNotEmpty)
                        SupportLabeledRow(
                          label: l10n.supportSubmitterPhoneLabel,
                          child: Text(
                            PhoneDisplay.forUi(r.submitterPhone, isAr: _isAr),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      if (r.receivedByName.isNotEmpty)
                        SupportLabeledRow(
                          label: l10n.supportTicketReceivedBy,
                          child: Text(
                            '${r.receivedByName}'
                            '${r.receivedAt == null ? '' : ' · ${_opsWhen(r.receivedAt)}'}',
                          ),
                        ),
                      if (r.attachments.isNotEmpty)
                        SupportLabeledRow(
                          label: l10n.supportAttachmentsLabel,
                          child: Text(
                            r.attachments.map((e) => e.name).join(' · '),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(
                        label: Text(
                          hasReply
                              ? l10n.opsDeskTicketReplySection
                              : l10n.opsDeskTicketNoStaffReply,
                        ),
                      ),
                      Chip(
                        label: Text(
                          escalated
                              ? l10n.opsDeskTicketStatusEscalated
                              : (slaOverdue
                                  ? l10n.opsDeskSlaOverdue
                                  : l10n.opsDeskSlaWaiting),
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: () => unawaited(_reply(r)),
                          child: Text(l10n.opsDeskSendReply),
                        ),
                        TextButton(
                          onPressed: r.status == 'resolved'
                              ? null
                              : () => unawaited(_resolveTicket(r)),
                          child: Text(l10n.opsDeskResolve),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _auditTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed:
                _audit.isEmpty ? null : () => unawaited(_printAudit(l10n)),
            icon: const Icon(Icons.print_outlined),
            label: Text(l10n.opsDeskPrintAudit),
          ),
        ),
        const SizedBox(height: 8),
        if (_audit.isEmpty) Text(l10n.opsDeskNoAudit),
        ..._audit.map(
          (r) => Card(
            child: ListTile(
              title: Text('${r['action'] ?? ''}'),
              subtitle: Text(
                '${r['target_table'] ?? ''} · ${r['target_id'] ?? ''}\n${DateHelper.fmtCivilDateTimeRaw(r['created_at'], isAr: _isAr)}',
              ),
              isThreeLine: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _reportsTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed:
                _reports.isEmpty ? null : () => unawaited(_printReports(l10n)),
            icon: const Icon(Icons.print_outlined),
            label: Text(l10n.opsDeskTabReports),
          ),
        ),
        const SizedBox(height: 8),
        if (_reports.isEmpty) Text(l10n.opsDeskNoReports),
        ..._reports.map(
          (r) => Card(
            child: ListTile(
              title: Text('${r['property_id'] ?? ''}'),
              subtitle: Text('${r['status']} · ${r['note'] ?? ''}'),
              trailing: Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: () => unawaited(_reviewReport(r, 'accepted')),
                    child: Text(l10n.opsDeskAccept),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_reviewReport(r, 'dismissed')),
                    child: Text(l10n.opsDeskDismiss),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _roleWord(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'individual_seller' ||
      'owner_individual' ||
      'individual' ||
      'user' ||
      'owner' =>
        _isAr ? 'مالك فرد' : 'Individual owner',
      'marketer' => _isAr ? 'مسوّق' : 'Marketer',
      'office' || 'agency' => _isAr ? 'مكتب' : 'Office',
      'institution' => _isAr ? 'مؤسسة' : 'Institution',
      'company' => _isAr ? 'شركة عقارية' : 'Company',
      'photographer' => _isAr ? 'مصور' : 'Photographer',
      _ => raw,
    };
  }

  Widget _roleChangeLog() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _isAr ? 'سجل تغيير نوع الحساب' : 'Account type changes',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        if (_roleChanges.isEmpty)
          Text(
            _isAr
                ? 'لا توجد ترقيات أو تنزيلات مسجّلة بعد.'
                : 'No upgrades or downgrades are recorded yet.',
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
              shrinkWrap: true,
              children: _roleChanges.map(_roleChangeTile).toList(),
            ),
          ),
      ],
    );
  }

  Widget _roleChangeTile(Map<String, dynamic> row) {
    final direction = '${row['direction'] ?? ''}';
    final directionLabel = switch (direction) {
      'upgrade' => _isAr ? 'ترقية' : 'Upgrade',
      'downgrade' => _isAr ? 'تنزيل' : 'Downgrade',
      _ => _isAr ? 'تحويل' : 'Switch',
    };
    final display = '${row['display_name'] ?? ''}'.trim();
    final username = '${row['username'] ?? ''}'.trim();
    final name = display.isNotEmpty ? display : username;
    final carried = row['subscription_carried'] == true;
    final creditHalala = int.tryParse('${row['credit_halala'] ?? 0}') ?? 0;
    final diffHalala = int.tryParse('${row['difference_halala'] ?? 0}') ?? 0;
    final moneyLine = creditHalala == 0 && diffHalala == 0
        ? ''
        : '\n${_isAr ? 'المتبقى بالهللة' : 'Remaining halala'}: $creditHalala'
            ' · ${_isAr ? 'الفرق' : 'Difference'}: $diffHalala';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        title: Text(
          name.isEmpty ? (_isAr ? 'مستخدم' : 'User') : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$directionLabel · ${_roleWord('${row['from_type'] ?? ''}')} → ${_roleWord('${row['to_type'] ?? ''}')}\n'
          '${_isAr ? 'إعلانات' : 'Listings'}: ${row['listing_count'] ?? 0}'
          ' · ${carried ? (_isAr ? 'نُقلت القيمة المتبقية' : 'Remaining value moved') : (_isAr ? 'بلا نقل اشتراك' : 'No subscription move')}'
          '$moneyLine'
          '\n${DateHelper.fmtCivilDateTimeRaw(row['created_at'], isAr: _isAr)}',
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _usersTab(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AqarTextField(
            controller: _userQ,
            decoration: InputDecoration(
              hintText: l10n.opsDeskSearchHint,
              suffixIcon: IconButton(
                icon: Icon(appGlyph(Icons.search_rounded)),
                onPressed: () => unawaited(_searchUsers()),
              ),
            ),
            onSubmitted: (_) => unawaited(_searchUsers()),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.opsDeskUsersHint,
            style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _roleChangeLog(),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _filterChip(l10n, 'all', l10n.opsDeskFilterAll),
              _filterChip(l10n, 'online', l10n.opsDeskFilterOnline),
              _filterChip(l10n, 'offline', l10n.opsDeskFilterOffline),
              _filterChip(l10n, 'active', l10n.opsDeskFilterActive),
              _filterChip(l10n, 'inactive', l10n.opsDeskFilterInactive),
              _filterChip(l10n, 'idle', l10n.opsDeskFilterIdle),
              _filterChip(l10n, 'pending', l10n.opsDeskFilterPending),
              _filterChip(l10n, 'banned', l10n.opsDeskFilterBanned),
              _filterChip(l10n, 'locked', l10n.opsDeskFilterLocked),
              _filterChip(l10n, 'staff', l10n.opsDeskFilterStaff),
              _filterChip(l10n, 'owner', l10n.opsDeskFilterOwner),
              _filterChip(l10n, 'marketer', l10n.opsDeskFilterMarketer),
              _filterChip(l10n, 'office', l10n.opsDeskFilterOffice),
              _filterChip(l10n, 'company', l10n.opsDeskFilterCompany),
              _filterChip(l10n, 'institution', l10n.opsDeskFilterInstitution),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _directory.isEmpty
                  ? null
                  : () => unawaited(_printUsers(l10n)),
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.opsDeskPrintUsers),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _directory.isEmpty
                ? Text(l10n.opsDeskNoUsers)
                : _opsDataTable(
                    columns: [
                      l10n.opsDeskColName,
                      l10n.opsDeskColType,
                      l10n.opsDeskColOps,
                      l10n.opsDeskNationalId,
                      l10n.opsDeskFilterOnline,
                      l10n.opsDeskLogins,
                      l10n.opsDeskSales,
                      l10n.opsDeskLastLogin,
                    ],
                    rows: _directory
                        .map(
                          (u) => [
                            _opsPersonName(u),
                            _accountTypeLabel(
                              l10n,
                              '${u['account_type'] ?? ''}',
                            ),
                            u['is_staff'] == true ? l10n.opsDeskOnTeam : '—',
                            _opsNationalId(u).isEmpty ? '—' : _opsNationalId(u),
                            u['online'] == true
                                ? l10n.opsDeskFilterOnline
                                : l10n.opsDeskFilterOffline,
                            '${u['logins'] ?? 0}',
                            '${u['sales'] ?? 0}',
                            _opsWhen(u['last_login']),
                          ],
                        )
                        .toList(),
                    onTap: (i) => unawaited(_openUserActions(_directory[i])),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _teamTab(AppLocalizations l10n) {
    final timeById = {
      for (final t in _teamTime) '${t['user_id'] ?? ''}': t,
    };
    final merged = _team.map((u) {
      final id = '${u['user_id'] ?? ''}';
      final extra = timeById[id] ?? const <String, dynamic>{};
      return {...extra, ...u};
    }).where((u) {
      if (_teamFilter == 'active') return u['is_active'] == true;
      if (_teamFilter == 'inactive') return u['is_active'] != true;
      if (_teamFilter == 'online') return u['online'] == true;
      return true;
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(l10n.opsDeskTeamTimeHint),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            FilterChip(
              label: Text(l10n.opsDeskFilterAll),
              selected: _teamFilter == 'all',
              onSelected: (_) => setState(() => _teamFilter = 'all'),
            ),
            FilterChip(
              label: Text(l10n.opsDeskFilterOnline),
              selected: _teamFilter == 'online',
              onSelected: (on) =>
                  setState(() => _teamFilter = on ? 'online' : 'all'),
            ),
            FilterChip(
              label: Text(l10n.opsDeskTeamActive),
              selected: _teamFilter == 'active',
              onSelected: (on) =>
                  setState(() => _teamFilter = on ? 'active' : 'all'),
            ),
            FilterChip(
              label: Text(l10n.opsDeskTeamInactive),
              selected: _teamFilter == 'inactive',
              onSelected: (on) =>
                  setState(() => _teamFilter = on ? 'inactive' : 'all'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: merged.isEmpty
                ? null
                : () => unawaited(
                      _printTable(
                        id: 'ops_team_time',
                        title: l10n.opsDeskTabTeam,
                        columns: _isAr
                            ? const [
                                'الاسم',
                                'رقم الهوية / الإقامة',
                                'الصلاحية',
                                'متصل',
                                'اليوم',
                                '7 أيام',
                                'آخر خروج',
                              ]
                            : const [
                                'Name',
                                'National ID / Iqama',
                                'Role',
                                'Online',
                                'Today',
                                '7d',
                                'Last logout',
                              ],
                        rows: merged
                            .map(
                              (u) => [
                                _opsPersonName(u),
                                _opsNationalId(u),
                                _staffCapsLabel(l10n, u),
                                u['online'] == true
                                    ? l10n.opsDeskFilterOnline
                                    : l10n.opsDeskFilterOffline,
                                _fmtHours(u['seconds_today']),
                                _fmtHours(u['seconds_7d']),
                                _opsWhen(u['last_logout']),
                              ],
                            )
                            .toList(),
                      ),
                    ),
            icon: const Icon(Icons.print_outlined),
            label: Text(l10n.opsDeskPrint),
          ),
        ),
        const SizedBox(height: 8),
        ...merged.map((u) {
          final id = '${u['user_id'] ?? ''}';
          final owner = u['is_owner'] == true;
          return Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(
              leading: Icon(
                u['online'] == true ? Icons.circle : Icons.circle_outlined,
                color: u['online'] == true
                    ? Theme.of(context).colorScheme.primary
                    : null,
                size: 14,
              ),
              title: Text(_opsPersonName(u)),
              subtitle: Text(
                '${_staffCapsLabel(l10n, u)} · ${u['is_active'] == true ? l10n.opsDeskTeamActive : l10n.opsDeskTeamInactive}\n'
                '${l10n.opsDeskNationalId}: ${_opsNationalId(u).isEmpty ? '—' : _opsNationalId(u)}\n'
                '${l10n.opsDeskHoursToday}: ${_fmtHours(u['seconds_today'])} · '
                '${l10n.opsDeskHours7d}: ${_fmtHours(u['seconds_7d'])}\n'
                '${l10n.opsDeskLastLogin}: ${_opsWhen(u['last_login'])} · '
                '${l10n.opsDeskLastLogout}: ${_opsWhen(u['last_logout'])}',
              ),
              isThreeLine: true,
              ),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  if (_canFinance)
                    IconButton(
                      tooltip: l10n.opsDeskGrantPlan,
                      icon: const Icon(Icons.card_membership_outlined),
                      onPressed:
                          id.isEmpty ? null : () => unawaited(_grantPlan(u)),
                    ),
                  if (_isOwner && !owner && id.isNotEmpty &&
                      id != Supabase.instance.client.auth.currentUser?.id) ...[
                    TextButton(
                      onPressed: _teamWriting ? null : () => unawaited(_editMember(u)),
                      child: Text(l10n.opsDeskTeamEdit),
                    ),
                    TextButton(
                      onPressed: _teamWriting
                          ? null
                          : () => unawaited(_editMember(u, revoke: true)),
                      child: Text(l10n.opsDeskRevoke),
                    ),
                  ],
                ],
              ),
            ]),
          );
        }),
      ],
    );
  }

  Future<void> _openWatch(String kind) async {
    final owner = _loadedUser;
    final rows = await _acct.watchList(kind);
    if (!mounted || owner != _loadedUser || !_canPulse) return;
    setState(() {
      _watchKind = kind;
      _watchRows = rows;
    });
  }

  Future<void> _notifyWatch(AppLocalizations l10n, String kind) async {
    final titleAr = TextEditingController();
    final titleEn = TextEditingController();
    final bodyAr = TextEditingController();
    final bodyEn = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.opsDeskWatchNotify),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AqarTextField(
                  controller: titleAr,
                  decoration:
                      InputDecoration(labelText: l10n.opsDeskNoticeTitleAr),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: titleEn,
                  decoration:
                      InputDecoration(labelText: l10n.opsDeskNoticeTitleEn),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: bodyAr,
                  maxLines: 3,
                  decoration:
                      InputDecoration(labelText: l10n.opsDeskNoticeBodyAr),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: bodyEn,
                  maxLines: 3,
                  decoration:
                      InputDecoration(labelText: l10n.opsDeskNoticeBodyEn),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.opsDeskDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.opsDeskWatchNotify),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final res = await _acct.notifyWatch(
      kind: kind,
      titleAr: titleAr.text.trim(),
      titleEn: titleEn.text.trim(),
      bodyAr: bodyAr.text.trim(),
      bodyEn: bodyEn.text.trim(),
    );
    await _snack(res);
  }

  Future<void> _patchProfile(Map<String, dynamic> u) async {
    final l10n = AppLocalizations.of(context)!;
    final id = '${u['user_id'] ?? ''}';
    if (id.isEmpty) return;
    final nameAr =
        TextEditingController(text: '${u['name_ar'] ?? u['name'] ?? ''}');
    final nameEn = TextEditingController(text: '${u['name_en'] ?? ''}');
    final phone = TextEditingController(text: _opsPhone(u));
    final nid = TextEditingController(text: _opsNationalId(u));
    final office = TextEditingController(text: '${u['office_name'] ?? ''}');
    final license = TextEditingController(text: '${u['license_no'] ?? ''}');
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.opsDeskPatchProfile),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AqarTextField(
                  controller: nameAr,
                  decoration: InputDecoration(
                    labelText: _isAr ? 'الاسم بالعربية' : 'Name (Arabic)',
                  ),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: nameEn,
                  decoration: InputDecoration(
                    labelText: _isAr ? 'الاسم بالإنجليزية' : 'Name (English)',
                  ),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: nid,
                  decoration:
                      InputDecoration(labelText: l10n.opsDeskNationalId),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: phone,
                  decoration: InputDecoration(labelText: l10n.opsDeskPhone),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: office,
                  decoration: InputDecoration(
                    labelText: _isAr ? 'اسم المنشأة' : 'Office name',
                  ),
                ),
                const SizedBox(height: 8),
                AqarTextField(
                  controller: license,
                  decoration: InputDecoration(labelText: l10n.opsDeskLicense),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.opsDeskDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.opsDeskPatchSaved),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final res = await _acct.patchProfile(
      userId: id,
      fullNameAr: nameAr.text.trim(),
      fullNameEn: nameEn.text.trim(),
      phone: phone.text.trim(),
      nationalId: nid.text.trim(),
      officeName: office.text.trim(),
      licenseNo: license.text.trim(),
    );
    await _snack(res);
    if (res['ok'] == true) unawaited(_searchUsers());
  }

  Widget _intelTab(AppLocalizations l10n) {
    final logins = (_intel['most_logins'] is List)
        ? (_intel['most_logins'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    final sales = (_intel['most_sales'] is List)
        ? (_intel['most_sales'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: (logins.isEmpty && sales.isEmpty && _intel['ok'] != true)
                ? null
                : () => unawaited(_printIntel(l10n)),
            icon: const Icon(Icons.print_outlined),
            label: Text(l10n.opsDeskPrintIntel),
          ),
        ),
        const SizedBox(height: 8),
        _opsStrip(l10n),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseTotal}: ${_intel['users_total'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('incomplete')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseOnline}: ${_intel['online_now'] ?? '—'}'),
              onPressed: () {
                _userFilter = 'online';
                setState(() => _dest = 'users');
                unawaited(_searchUsers());
              },
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseIdle}: ${_intel['idle_30d'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('idle')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseIncomplete}: ${_intel['incomplete'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('incomplete')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseFalExpired}: ${_intel['fal_expired'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('fal_expired')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseFalExpiring}: ${_intel['fal_expiring'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('fal_expiring')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseSubExpired}: ${_intel['subs_expired'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('sub_expired')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseSubExpiring}: ${_intel['subs_expiring'] ?? '—'}'),
              onPressed: () => unawaited(_openWatch('sub_expiring')),
            ),
            ActionChip(
              label: Text(
                  '${l10n.opsDeskPulseGuests}: ${_intel['guests_7d'] ?? '—'}'),
              onPressed: null,
            ),
          ],
        ),
        if (_watchKind.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.opsDeskWatchList}: $_watchKind',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton(
                onPressed: _watchRows.isEmpty
                    ? null
                    : () => unawaited(_notifyWatch(l10n, _watchKind)),
                child: Text(l10n.opsDeskWatchNotify),
              ),
            ],
          ),
          ..._watchRows.map(
            (r) => Card(
              child: ListTile(
                title: Text(_opsPersonName(r)),
                subtitle: Text(
                  '${l10n.opsDeskNationalId}: ${_opsNationalId(r).isEmpty ? '—' : _opsNationalId(r)} · '
                  '${_accountTypeLabel(l10n, '${r['account_type'] ?? ''}')}',
                ),
                onTap: () => unawaited(_openUserActions(r)),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          l10n.opsDeskMostLogins,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (logins.isEmpty)
          Text(l10n.opsDeskNoIntel)
        else
          _opsDataTable(
            columns: [
              l10n.opsDeskColName,
              l10n.opsDeskColType,
              l10n.opsDeskNationalId,
              l10n.opsDeskLogins,
            ],
            rows: logins
                .map(
                  (r) => [
                    _opsPersonName(r),
                    _accountTypeLabel(l10n, '${r['account_type'] ?? ''}'),
                    _opsNationalId(r).isEmpty ? '—' : _opsNationalId(r),
                    '${r['cnt'] ?? 0}',
                  ],
                )
                .toList(),
            onTap: (i) {
              final r = logins[i];
              _userQ.text = _opsNationalId(r).isNotEmpty
                  ? _opsNationalId(r)
                  : _opsPersonName(r);
              setState(() => _dest = 'users');
              unawaited(_searchUsers());
            },
          ),
        const SizedBox(height: 16),
        Text(
          l10n.opsDeskMostSales,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (sales.isEmpty)
          Text(l10n.opsDeskNoIntel)
        else
          _opsDataTable(
            columns: [
              l10n.opsDeskColName,
              l10n.opsDeskColType,
              l10n.opsDeskNationalId,
              l10n.opsDeskSales,
            ],
            rows: sales
                .map(
                  (r) => [
                    _opsPersonName(r),
                    _accountTypeLabel(l10n, '${r['account_type'] ?? ''}'),
                    _opsNationalId(r).isEmpty ? '—' : _opsNationalId(r),
                    '${r['cnt'] ?? 0}',
                  ],
                )
                .toList(),
            onTap: (i) {
              final r = sales[i];
              _userQ.text = _opsNationalId(r).isNotEmpty
                  ? _opsNationalId(r)
                  : _opsPersonName(r);
              setState(() => _dest = 'users');
              unawaited(_searchUsers());
            },
          ),
      ],
    );
  }

  Widget _campaignsTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        AqarTextField(
          controller: _campTitleAr,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeTitleAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _campTitleEn,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeTitleEn),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _campBodyAr,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeBodyAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _campBodyEn,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeBodyEn),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _campMedia,
          decoration: InputDecoration(labelText: l10n.opsDeskCampaignMedia),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _campTarget,
          decoration: InputDecoration(labelText: l10n.opsDeskCampaignTarget),
        ),
        const SizedBox(height: 8),
        Text(l10n.opsDeskIdleHint),
        CheckboxListTile(
          value: _campSendAll,
          onChanged: (v) => setState(() => _campSendAll = v ?? false),
          title: Text(l10n.opsDeskCampaignSendAll),
          contentPadding: EdgeInsets.zero,
        ),
        CheckboxListTile(
          value: _campIdleNudge,
          onChanged: (v) => setState(() => _campIdleNudge = v ?? false),
          title: Text(l10n.opsDeskCampaignIdleNudge),
          contentPadding: EdgeInsets.zero,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _campaignAudience,
          decoration: InputDecoration(labelText: l10n.opsDeskCampaignAudience),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text(l10n.opsDeskCampaignAllTypes),
            ),
            DropdownMenuItem(
              value: 'owner_individual',
              child: Text(l10n.opsTitleOwnerIndividual),
            ),
            DropdownMenuItem(
              value: 'marketer',
              child: Text(l10n.opsTitleMarketer),
            ),
            DropdownMenuItem(
              value: 'office',
              child: Text(l10n.opsTitleOffice),
            ),
            DropdownMenuItem(
              value: 'company',
              child: Text(l10n.opsTitleCompany),
            ),
            DropdownMenuItem(
              value: 'institution',
              child: Text(l10n.opsTitleInstitution),
            ),
          ],
          onChanged: (v) => setState(() => _campaignAudience = v ?? ''),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _campDeepRoute,
          decoration: InputDecoration(labelText: l10n.opsDeskCampaignDeep),
          items: [
            DropdownMenuItem(
              value: 'user_dashboard',
              child: Text(l10n.opsDeskModeMarket),
            ),
            DropdownMenuItem(
              value: 'in_app_notifications',
              child: Text(l10n.opsDeskTabNotices),
            ),
            DropdownMenuItem(
              value: 'subscriptions_hub',
              child: Text(l10n.opsDeskTabBilling),
            ),
            DropdownMenuItem(
              value: 'settings',
              child: Text(l10n.opsDeskTabOpsSettings),
            ),
          ],
          onChanged: (v) =>
              setState(() => _campDeepRoute = v ?? 'user_dashboard'),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.opsDeskCampaignStarts),
          subtitle: Text('${_campStart ?? l10n.opsDeskCampaignSendNow}'),
          trailing: IconButton(
            icon: const Icon(Icons.schedule_outlined),
            onPressed: () async {
              final d = await _pickDateTime(_campStart);
              if (mounted) setState(() => _campStart = d);
            },
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.opsDeskCampaignEnds),
          subtitle: Text('${_campEnd ?? '—'}'),
          trailing: IconButton(
            icon: const Icon(Icons.event_busy_outlined),
            onPressed: () async {
              final d = await _pickDateTime(_campEnd);
              if (mounted) setState(() => _campEnd = d);
            },
          ),
        ),
        FilledButton(
          onPressed: () => unawaited(_saveCampaign()),
          child: Text(l10n.opsDeskCampaignSave),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _campaigns.isEmpty
                ? null
                : () => unawaited(_printCampaigns(l10n)),
            icon: const Icon(Icons.print_outlined),
            label: Text(l10n.opsDeskPrintCampaigns),
          ),
        ),
        const SizedBox(height: 8),
        if (_campaigns.isEmpty) Text(l10n.opsDeskNoCampaigns),
        ..._campaigns.map((c) {
          final id = '${c['id'] ?? ''}';
          final title = LocaleContent.pick(
            isAr: _isAr,
            ar: '${c['title_ar'] ?? ''}',
            en: '${c['title_en'] ?? ''}',
            fallback: '${c['title_ar'] ?? ''}',
          );
          return Card(
            child: ListTile(
              title: Text(title.isEmpty ? id : title),
              subtitle: Text(
                '${c['status'] ?? ''} · ${l10n.opsDeskCampaignSent}: ${c['sent_count'] ?? 0}'
                '${c['send_all'] == true ? ' · all' : ''}'
                '${c['kind'] == 'idle_nudge' ? ' · idle' : ''}'
                '${c['inbox_purged_at'] != null ? ' · ${l10n.opsDeskPurged}' : ''}\n'
                '${c['account_type'] ?? l10n.opsDeskCampaignAllTypes}'
                '${'${c['target_q'] ?? ''}'.trim().isEmpty ? '' : ' · ${c['target_q']}'}',
              ),
              isThreeLine: true,
              trailing: Wrap(
                children: [
                  TextButton(
                    onPressed:
                        id.isEmpty ? null : () => unawaited(_openReceipts(id)),
                    child: Text(l10n.opsDeskCampaignReceipts),
                  ),
                  TextButton(
                    onPressed: id.isEmpty
                        ? null
                        : () => unawaited(_dispatchCampaign(id)),
                    child: Text(l10n.opsDeskCampaignSendNow),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _adsTab(AppLocalizations l10n) {
    final form = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: _startNewAdDraft,
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.opsDeskAdNew),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _isAr
              ? 'تُنشر تغييرات المالك لإعلانات الدخول فوراً. تُرسل تغييرات الموظفين وبقية المواضع للمراجعة؛ يلزم اعتماد مسؤول مخوّل.'
              : 'Owner changes to login ads publish immediately. Staff changes and other placements require an authorized administrator’s review.',
          style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey(_adPlacement),
          initialValue: _adPlacement,
          decoration: InputDecoration(labelText: l10n.opsDeskAdPlacement),
          items: [
            DropdownMenuItem(
              value: 'login',
              child: Text(l10n.opsDeskAdPlaceLogin),
            ),
            DropdownMenuItem(
              value: 'in_app',
              child: Text(l10n.opsDeskAdPlaceInApp),
            ),
            DropdownMenuItem(
              value: 'team',
              child: Text(l10n.opsDeskAdPlaceTeam),
            ),
            DropdownMenuItem(
              value: 'support_card',
              child: Text(l10n.opsDeskAdPlaceSupport),
            ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _adPlacement = v);
          },
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adTitleAr,
          decoration: InputDecoration(labelText: l10n.opsDeskAdTitleAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adTitleEn,
          decoration: InputDecoration(labelText: l10n.opsDeskAdTitleEn),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adSubAr,
          decoration: InputDecoration(labelText: l10n.opsDeskAdSubAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adSubEn,
          decoration: InputDecoration(labelText: l10n.opsDeskAdSubEn),
        ),
        const SizedBox(height: 8),
        Text(_editingAdId == null
            ? (_isAr ? 'إعلان جديد' : 'New ad')
            : (_isAr ? 'تعديل إعلان موجود' : 'Editing existing ad')),
        Text(_isAr
            ? 'ملف واحد لكل إعلان: صور JPG/PNG/WebP أو PDF حتى 10 م.ب، وفيديو MP4/WebM حتى 25 م.ب. لا يُشغّل الفيديو تلقائياً.'
            : 'One file per ad: JPG/PNG/WebP images or PDF up to 10 MiB, MP4/WebM video up to 25 MiB. Video never plays automatically.'),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            onPressed: _adSaving ? null : () => unawaited(_pickAdMedia()),
            icon: const Icon(Icons.upload_file),
            label: Text(_isAr ? 'اختيار ملف' : 'Choose media'),
          ),
          if (_adFile != null || _adMediaPath != null)
            TextButton.icon(
              onPressed: _adSaving
                  ? null
                  : () => setState(() {
                        _adFile = null;
                        _adMediaPath = null;
                        _adMediaKind = null;
                        _adImage.clear();
                        _adSocial.clear();
                      }),
              icon: const Icon(Icons.delete_outline),
              label: Text(_isAr ? 'إزالة الملف' : 'Remove media'),
            ),
        ]),
        if (_adFile != null || _adMediaPath != null)
          Text(_adFile?.name ?? _adMediaPath!),
        AqarTextField(
          controller: _adAltAr,
          decoration: InputDecoration(
              labelText: _isAr
                  ? 'وصف الملف بالعربية (مطلوب)'
                  : 'Arabic media alt text (required)'),
        ),
        AqarTextField(
          controller: _adAltEn,
          decoration: InputDecoration(
              labelText: _isAr
                  ? 'وصف الملف بالإنجليزية (مطلوب)'
                  : 'English media alt text (required)'),
        ),
        AqarTextField(
          controller: _adSocial,
          decoration: InputDecoration(
              labelText: _isAr
                  ? 'رابط اجتماعي أصلي اختياري (HTTPS)'
                  : 'Optional original social link (HTTPS)'),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adImage,
          decoration: InputDecoration(
              labelText: _isAr
                  ? 'رابط صورة قديم اختياري (HTTPS)'
                  : 'Optional legacy image URL (HTTPS)'),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _adLink,
          decoration: InputDecoration(labelText: l10n.opsDeskAdLink),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _adSaving ? null : () => unawaited(_publishAd()),
          child: Text(_isOwner && _adPlacement == 'login'
              ? (_isAr ? 'نشر الآن' : 'Publish now')
              : (_isAr ? 'إرسال للمراجعة' : 'Submit for review')),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: Text(_isAr ? 'طلبات المراجعة' : 'Pending reviews',
                  style: Theme.of(context).textTheme.titleMedium)),
          IconButton(
            tooltip: _isAr ? 'تحديث الطلبات' : 'Refresh reviews',
            onPressed:
                _adReviewsLoading ? null : () => unawaited(_refreshAdReviews()),
            icon: const Icon(Icons.refresh),
          ),
        ]),
        if (_adReviewsLoading) const LinearProgressIndicator(),
        if (_adReviewsError != null)
          Text(_isAr
              ? 'تعذّر تحميل الطلبات: $_adReviewsError'
              : 'Could not load reviews: $_adReviewsError'),
        if (!_adReviewsLoading && _adReviewsError == null && _adReviews.isEmpty)
          Text(_isAr ? 'لا توجد طلبات معلقة.' : 'No pending requests.'),
        ..._adReviews.map(_adReviewCard),
        const SizedBox(height: 16),
        Text(_isAr ? 'الإعلانات المنشورة' : 'Published ads',
            style: Theme.of(context).textTheme.titleMedium),
        ..._ads.map(
          (a) => Card(
            child: ListTile(
              title: Text(_isAr ? a.titleAr : a.titleEn),
              subtitle: Text(_isAr ? a.subtitleAr : a.subtitleEn),
              onTap: () {
                setState(() {
                  _editingAdId = a.id;
                  _adPlacement = a.placement ?? 'login';
                  _adFile = null;
                  _adMediaPath = a.mediaPath;
                  _adMediaKind = a.mediaKind;
                });
                _adTitleAr.text = a.titleAr;
                _adTitleEn.text = a.titleEn;
                _adSubAr.text = a.subtitleAr;
                _adSubEn.text = a.subtitleEn;
                _adImage.text = a.imageUrl ?? '';
                _adLink.text = a.linkUrl ?? '';
                _adAltAr.text = a.mediaAltAr ?? '';
                _adAltEn.text = a.mediaAltEn ?? '';
                _adSocial.text = a.socialUrl ?? '';
              },
            ),
          ),
        ),
      ],
    );
    return _previewSplit(
      preview: _loginAdPreview(l10n),
      form: IgnorePointer(ignoring: _adSaving, child: form),
    );
  }

  Widget _adReviewCard(Map<String, dynamic> review) {
    final path = review['object_path']?.toString();
    final links = <String, String?>{
      _isAr ? 'الملف' : 'Media': path ?? review['image_url']?.toString(),
      _isAr ? 'رابط الإعلان' : 'Clickthrough': review['link_url']?.toString(),
      _isAr ? 'المصدر الاجتماعي' : 'Social source':
          review['social_url']?.toString(),
    };
    final id = review['id'].toString();
    return Card(
      child: ExpansionTile(
        title: Text('${review['title_ar']} / ${review['title_en']}'),
        subtitle: Text(
            '${review['placement']} · ${review['kind'] ?? (_isAr ? 'بدون ملف' : 'No media')}'),
        childrenPadding: const EdgeInsets.all(12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AR: ${review['subtitle_ar']}\nEN: ${review['subtitle_en']}'),
          Text(
              '${_isAr ? 'الوصف البديل' : 'Alt text'}: ${review['alt_ar'] ?? ''} / ${review['alt_en'] ?? ''}'),
          Text(
              '${_isAr ? 'مقدم الطلب' : 'Submitted by'}: ${review['submitted_by']}'),
          for (final entry in links.entries)
            if (entry.value != null && entry.value!.isNotEmpty) ...[
              SelectableText('${entry.key}: ${entry.value}'),
              if (entry.key == (_isAr ? 'الملف' : 'Media') && path != null)
                TextButton.icon(
                  onPressed: _adSaving
                      ? null
                      : () => unawaited(_openAdReviewMedia(path)),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(_isAr ? 'فتح للمراجعة' : 'Open for review'),
                )
              else if (PlatformAdMedia.validHttps(entry.value!))
                TextButton.icon(
                  onPressed: () => unawaited(_openExternal(entry.value!)),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(_isAr ? 'فتح للمراجعة' : 'Open for review'),
                ),
            ],
          if (_isOwner || _canGrant)
            Wrap(spacing: 8, children: [
              FilledButton(
                onPressed: _adSaving
                    ? null
                    : () => unawaited(_reviewAd(id, approve: true)),
                child: Text(_isAr ? 'موافقة ونشر' : 'Approve and publish'),
              ),
              OutlinedButton(
                onPressed: _adSaving
                    ? null
                    : () => unawaited(_reviewAd(id, approve: false)),
                child: Text(_isAr ? 'رفض' : 'Reject'),
              ),
            ]),
        ],
      ),
    );
  }

  Widget _billingTab(AppLocalizations l10n, PlatformFeeCatalog? fees) {
    final entries = fees?.entries ?? const <MapEntry<String, double>>[];
    for (final e in entries) {
      _feeCtrls.putIfAbsent(
        e.key,
        () => TextEditingController(text: '${e.value}'),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_isOwner) const _DevelopmentPaymentsPanel(),
        if (_isOwner || _canGrant || _canFinance)
          _DealCompletionGatePanel(
            service: _acct,
            isAr: _isAr,
            isOwner: _isOwner,
            canDelegate: _canGrant || _canFinance,
          ),
        Text(l10n.opsDeskWatchHint),
        const SizedBox(height: 8),
        if (_billingWatch['ok'] == true)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _watchChip(l10n.opsDeskSubsActive,
                  '${_billingWatch['subs_active'] ?? 0}'),
              _watchChip(l10n.opsDeskSubsPending,
                  '${_billingWatch['subs_pending'] ?? 0}'),
              _watchChip(l10n.opsDeskDupGateway,
                  '${_billingWatch['dup_gateway'] ?? 0}'),
              _watchChip(
                  l10n.opsDeskPayStuck, '${_billingWatch['pay_pending'] ?? 0}'),
            ],
          ),
        const SizedBox(height: 12),
        ...entries.map((e) {
          final ctrl = _feeCtrls[e.key]!;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: AqarTextField(
                    controller: ctrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _feeKeyLabel(e.key),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => unawaited(_saveFee(e.key)),
                  child: Text(l10n.opsDeskFeeSave),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _noticesTab(AppLocalizations l10n) {
    final form = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          l10n.opsDeskDraftLive,
          style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.opsDeskNoticeUserId,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          _noticeTargetCaption.isEmpty
              ? l10n.opsDeskNoticePickHint
              : _noticeTargetCaption,
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _noticeTitleAr,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeTitleAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _noticeTitleEn,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeTitleEn),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _noticeBodyAr,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeBodyAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _noticeBodyEn,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.opsDeskNoticeBodyEn),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _noticeUserId.text.trim().isEmpty
              ? null
              : () => unawaited(_sendNotice()),
          child: Text(
            (_isOwner || _canGrant)
                ? l10n.opsDeskApprovePublish
                : l10n.opsDeskNoticeSend,
          ),
        ),
        if (_canTeamComms) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => unawaited(_broadcastTeam()),
            child: Text(l10n.opsDeskBroadcastTeam),
          ),
        ],
      ],
    );
    return _previewSplit(preview: _noticePreview(l10n), form: form);
  }

  Widget _promoTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          l10n.opsDeskPromoHint,
          style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        AqarTextField(
          controller: _promoCode,
          decoration: InputDecoration(
            labelText: l10n.opsDeskPromoCode,
            helperText: l10n.opsDeskPromoCodeHint,
            helperMaxLines: 4,
          ),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _promoCampaign,
          decoration: InputDecoration(
            labelText: l10n.opsDeskPromoCampaign,
            helperText: l10n.opsDeskPromoCampaignHint,
            helperMaxLines: 4,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _promoKind,
          decoration: InputDecoration(labelText: l10n.opsDeskPromoKind),
          items: [
            DropdownMenuItem(
              value: 'percent_off',
              child: Text(l10n.opsDeskPromoKindPercent),
            ),
            DropdownMenuItem(
              value: 'fixed_off',
              child: Text(l10n.opsDeskPromoKindFixed),
            ),
            DropdownMenuItem(
              value: 'first_payment_bonus',
              child: Text(l10n.opsDeskPromoKindBonus),
            ),
            DropdownMenuItem(
              value: 'trial_days',
              child: Text(l10n.opsDeskPromoKindTrial),
            ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _promoKind = v);
          },
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _promoValue,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: l10n.opsDeskPromoValue,
            helperText: l10n.opsDeskPromoValueHint,
            helperMaxLines: 3,
          ),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _promoMax,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.opsDeskPromoMax),
        ),
        const SizedBox(height: 8),
        Text(l10n.opsDeskPromoWindowHint),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.opsDeskPromoStarts),
          subtitle: Text('${_promoFrom ?? l10n.opsDeskCampaignSendNow}'),
          trailing: IconButton(
            icon: const Icon(Icons.schedule_outlined),
            onPressed: () async {
              final d = await _pickDateTime(_promoFrom);
              if (mounted) setState(() => _promoFrom = d);
            },
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.opsDeskPromoEnds),
          subtitle: Text('${_promoTo ?? '—'}'),
          trailing: IconButton(
            icon: const Icon(Icons.event_busy_outlined),
            onPressed: () async {
              final d = await _pickDateTime(_promoTo);
              if (mounted) setState(() => _promoTo = d);
            },
          ),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _promoTitleAr,
          decoration: InputDecoration(labelText: l10n.opsDeskAdTitleAr),
        ),
        const SizedBox(height: 8),
        AqarTextField(
          controller: _promoTitleEn,
          decoration: InputDecoration(labelText: l10n.opsDeskAdTitleEn),
        ),
        SwitchListTile(
          value: _promoActive,
          onChanged: (v) => setState(() => _promoActive = v),
          title: Text(
            _promoActive ? l10n.opsDeskPromoActive : l10n.opsDeskPromoInactive,
          ),
        ),
        FilledButton(
          onPressed: () => unawaited(_savePromo()),
          child: Text(l10n.opsDeskPromoSave),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _promos.isEmpty
                  ? null
                  : () => unawaited(
                        _printTable(
                          id: 'ops_promos',
                          title: l10n.opsDeskTabPromos,
                          columns: _isAr
                              ? const [
                                  'الكود',
                                  'النوع',
                                  'القيمة',
                                  'مستخدم',
                                  'مفعّل'
                                ]
                              : const [
                                  'Code',
                                  'Kind',
                                  'Value',
                                  'Used',
                                  'Active'
                                ],
                          rows: _promos
                              .map(
                                (p) => [
                                  '${p['code'] ?? ''}',
                                  '${p['kind'] ?? ''}',
                                  '${p['value'] ?? ''}',
                                  '${p['used'] ?? 0}',
                                  '${p['is_active']}',
                                ],
                              )
                              .toList(),
                        ),
                      ),
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.opsDeskPrint),
            ),
            OutlinedButton.icon(
              onPressed: _promos.isEmpty
                  ? null
                  : () => unawaited(
                        _exportTable(
                          id: 'ops_promos',
                          title: l10n.opsDeskTabPromos,
                          columns: _isAr
                              ? const [
                                  'الكود',
                                  'النوع',
                                  'القيمة',
                                  'مستخدم',
                                  'مفعّل'
                                ]
                              : const [
                                  'Code',
                                  'Kind',
                                  'Value',
                                  'Used',
                                  'Active'
                                ],
                          rows: _promos
                              .map(
                                (p) => [
                                  '${p['code'] ?? ''}',
                                  '${p['kind'] ?? ''}',
                                  '${p['value'] ?? ''}',
                                  '${p['used'] ?? 0}',
                                  '${p['is_active']}',
                                ],
                              )
                              .toList(),
                        ),
                      ),
              icon: const Icon(Icons.table_view_outlined),
              label: Text(l10n.opsDeskPromoExport),
            ),
            OutlinedButton.icon(
              onPressed: _promos.isEmpty
                  ? null
                  : () => unawaited(
                        _exportExcelTable(
                          id: 'ops_promos',
                          title: l10n.opsDeskTabPromos,
                          columns: _isAr
                              ? const [
                                  'الكود',
                                  'النوع',
                                  'القيمة',
                                  'مستخدم',
                                  'مفعّل'
                                ]
                              : const [
                                  'Code',
                                  'Kind',
                                  'Value',
                                  'Used',
                                  'Active'
                                ],
                          rows: _promos
                              .map(
                                (p) => [
                                  '${p['code'] ?? ''}',
                                  '${p['kind'] ?? ''}',
                                  '${p['value'] ?? ''}',
                                  '${p['used'] ?? 0}',
                                  '${p['is_active']}',
                                ],
                              )
                              .toList(),
                        ),
                      ),
              icon: const Icon(Icons.grid_on_outlined),
              label: Text(l10n.opsDeskExportExcel),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ..._promos.map((p) {
          final code = '${p['code'] ?? ''}';
          final used = p['used'] ?? 0;
          final title = LocaleContent.pick(
            isAr: _isAr,
            ar: '${p['title_ar'] ?? ''}',
            en: '${p['title_en'] ?? ''}',
          );
          return Card(
            child: ListTile(
              title: Text(code),
              subtitle: Text(
                '${_promoKindLabel(l10n, '${p['kind'] ?? ''}')} · ${p['value'] ?? ''} · '
                '${l10n.opsDeskPromoUsed}: $used'
                '${title.isEmpty ? '' : '\n$title'}',
              ),
              isThreeLine: title.isNotEmpty,
              trailing: Wrap(
                spacing: 0,
                children: [
                  IconButton(
                    tooltip: l10n.opsDeskPromoShare,
                    icon: const Icon(Icons.share_outlined),
                    onPressed: code.isEmpty
                        ? null
                        : () => unawaited(_sharePromoCode(code)),
                  ),
                  IconButton(
                    tooltip: l10n.opsDeskPromoRedemptions,
                    icon: const Icon(Icons.people_outline),
                    onPressed: () => unawaited(_openPromoRedemptions(p)),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _opsSettingsTab(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.opsDeskSettingsHint,
          style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        ListTile(
          title: Text(l10n.languageArabic),
          onTap: () => unawaited(setAppLang('ar')),
        ),
        ListTile(
          title: Text(l10n.languageEnglish),
          onTap: () => unawaited(setAppLang('en')),
        ),
        ListTile(
          title: Text(l10n.themeSystem),
          onTap: () => unawaited(setAppTheme(ThemeMode.system)),
        ),
        ListTile(
          title: Text(l10n.themeLight),
          onTap: () => unawaited(setAppTheme(ThemeMode.light)),
        ),
        ListTile(
          title: Text(l10n.themeDark),
          onTap: () => unawaited(setAppTheme(ThemeMode.dark)),
        ),
        const SizedBox(height: 18),
        Text(
          widget.lang == 'en' ? 'Occasion themes' : 'مظاهر المناسبات',
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        const SizedBox(height: 6),
        Text(
          widget.lang == 'en'
              ? 'Published themes appear under Appearance → Custom. National Day, Founding Day, and later occasions are managed here.'
              : 'المظاهر المنشورة تظهر تحت المظهر ثم مخصص. اليوم الوطني ويوم التأسيس والمناسبات اللاحقة تُدار من هنا.',
          style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
        ),
        OccasionThemeAdminPanel(isAr: widget.lang != 'en'),
      ],
    );
  }

  Widget _denied(AppLocalizations l10n) {
    final name = _displayName(l10n);
    final title = _marketTitle(l10n);
    final hello = name == l10n.opsDeskDeniedHelloGuest
        ? l10n.opsDeskDeniedHelloGuest
        : l10n.opsDeskDeniedHello(name);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: cs.primaryContainer,
                    child: Icon(
                      appGlyph(_verifyFailed
                          ? Icons.wifi_off_rounded
                          : Icons.lock_outline_rounded),
                      size: 36,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    hello,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  if (!_verifyFailed) ...[
                    const SizedBox(height: 4),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    _verifyFailed
                        ? (_isAr
                            ? 'تعذّر التحقق من صلاحيتك. تأكد من الاتصال ثم أعد المحاولة.'
                            : 'We could not verify your access. Check the connection and retry.')
                        : l10n.opsDeskDeniedPolite,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        height: 1.5, fontWeight: FontWeight.w600),
                  ),
                  if (!_verifyFailed) ...[
                    const SizedBox(height: 8),
                    Text(
                      _isAr
                          ? 'إن كنت من موظفي المنصة فراجع مدير المنصة لتفعيل صلاحيتك، ثم اضغط إعادة التحقق.'
                          : 'If you are platform staff, ask the platform manager to activate your access, then check again.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          height: 1.4, fontWeight: FontWeight.w800),
                    ),
                  ],
                  const SizedBox(height: 22),
                  if (!_verifyFailed) ...[
                    FilledButton.icon(
                      onPressed: () =>
                          unawaited(_openExternal(AppBranding.websiteUrl)),
                      icon: Icon(appGlyph(Icons.language_rounded)),
                      label: Text(l10n.opsDeskOpenWeb),
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(
                    onPressed: () => unawaited(_load()),
                    icon: Icon(appGlyph(Icons.refresh_rounded)),
                    label: Text(_isAr ? 'إعادة التحقق' : 'Check again'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => unawaited(
                      _openExternal('mailto:${AppBranding.supportEmail}'),
                    ),
                    icon: Icon(appGlyph(Icons.support_agent_outlined)),
                    label: Text(_isAr ? 'مراسلة المنصة' : 'Contact platform'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => unawaited(_logout()),
                    child: Text(l10n.logoutLabel),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_exitDenied()),
                    child: Text(l10n.opsDeskExit),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _previewSplit({required Widget preview, required Widget form}) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    if (!wide) {
      return Column(
        children: [
          SizedBox(height: 280, child: preview),
          const Divider(height: 1),
          Expanded(child: form),
        ],
      );
    }
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        Expanded(flex: 5, child: preview),
        const VerticalDivider(width: 1),
        Expanded(flex: 6, child: form),
      ],
    );
  }

  String _adPlacementLabel(AppLocalizations l10n) {
    switch (_adPlacement) {
      case 'in_app':
        return l10n.opsDeskAdPlaceInApp;
      case 'team':
        return l10n.opsDeskAdPlaceTeam;
      case 'support_card':
        return l10n.opsDeskAdPlaceSupport;
      default:
        return l10n.opsDeskAdPlaceLogin;
    }
  }

  Widget _loginAdPreview(AppLocalizations l10n) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final title = _isAr ? _adTitleAr.text.trim() : _adTitleEn.text.trim();
    final sub = _isAr ? _adSubAr.text.trim() : _adSubEn.text.trim();
    final img = _adImage.text.trim();
    return ColoredBox(
      color: isLight ? const Color(0xFFF2F6FF) : const Color(0xFF0B1020),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.opsDeskPreviewBeforePublish,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            '${l10n.opsDeskPreviewWhere}: ${_adPlacementLabel(l10n)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 160,
                  child: img.isEmpty
                      ? ColoredBox(
                          color: isLight
                              ? const Color(0xFFEFF3FF)
                              : const Color(0xFF101A33),
                          child: const Center(
                            child: Icon(Icons.image_outlined, size: 40),
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: img,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? '—' : title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        sub.isEmpty ? '—' : sub,
                        style: const TextStyle(height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _noticePreview(AppLocalizations l10n) {
    final title =
        _isAr ? _noticeTitleAr.text.trim() : _noticeTitleEn.text.trim();
    final body = _isAr ? _noticeBodyAr.text.trim() : _noticeBodyEn.text.trim();
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.opsDeskNoticePreview,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            _noticeTargetCaption.isEmpty
                ? l10n.opsDeskNoticePickHint
                : _noticeTargetCaption,
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(
                title.isEmpty ? '—' : title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                body.isEmpty ? '—' : body,
                style: const TextStyle(height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identityTitle(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _displayName(l10n),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        Text(
          _staffCapsLabel(l10n, _profile),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    PlatformFeeCatalog? fees;
    try {
      fees = context.watch<PlatformFeeCatalog>();
    } catch (_) {}

    Widget body;
    if (_loading) {
      body = const CartRowSkeletonList(count: 6, topPadding: 12);
    } else if (!_isStaff) {
      body = _denied(l10n);
    } else {
      final dests = <({String id, IconData icon, String label, Widget page})>[
        if (_canSupport)
          (
            id: 'tickets',
            icon: appGlyph(Icons.support_agent_outlined),
            label: l10n.opsTabTickets,
            page: _ticketsTab(l10n),
          ),
        if (_canModerate)
          (
            id: 'reports',
            icon: Icons.flag_outlined,
            label: l10n.opsDeskTabReports,
            page: _reportsTab(l10n),
          ),
        if (_canModerate)
          (
            id: 'integrity',
            icon: Icons.verified_outlined,
            label: _isAr ? 'سلامة الإعلانات' : 'Listing integrity',
            page: StaffListingIntegrityPanel(isAr: _isAr),
          ),
        if (_canDirectory)
          (
            id: 'users',
            icon: Icons.people_outline,
            label: l10n.opsDeskTabUsers,
            page: _usersTab(l10n),
          ),
        if (_canDirectory)
          (
            id: 'photographers',
            icon: Icons.photo_camera_outlined,
            label: l10n.opsDeskTabPhotographers,
            page: const _StaffPhotographerReviewPanel(),
          ),
        if (_canPulse)
          (
            id: 'intel',
            icon: Icons.insights_outlined,
            label: l10n.opsDeskTabIntel,
            page: _intelTab(l10n),
          ),
        if (_canTeamTab)
          (
            id: 'team',
            icon: Icons.verified_user_outlined,
            label: l10n.opsDeskTabTeam,
            page: _teamTab(l10n),
          ),
        if (_canAds)
          (
            id: 'ads',
            icon: Icons.campaign_outlined,
            label: l10n.opsDeskTabLoginAds,
            page: _adsTab(l10n),
          ),
        if (canAccessPlatformNotificationProposals(_notificationProposalCaps))
          (
            id: 'notification_proposals',
            icon: Icons.rule_outlined,
            label: _isAr
                ? 'طلبات الإشعارات — للمراجعة فقط'
                : 'Notification proposals — review only',
            page: PlatformNotificationProposalsScreen(
              lang: _isAr ? 'ar' : 'en',
              canSubmit: _notificationProposalCaps['can_submit'] == true,
              canReview: _notificationProposalCaps['can_review'] == true,
              embedded: true,
            ),
          ),
        if (_canSupport || _isOwner)
          (
            id: 'notices',
            icon: Icons.notifications_outlined,
            label: l10n.opsDeskTabNotices,
            page: _noticesTab(l10n),
          ),
        if (_canCampaigns)
          (
            id: 'campaigns',
            icon: appGlyph(Icons.cell_tower_outlined),
            label: l10n.opsDeskTabCampaigns,
            page: _campaignsTab(l10n),
          ),
        if (_canPromo)
          (
            id: 'promos',
            icon: Icons.local_offer_outlined,
            label: l10n.opsDeskTabPromos,
            page: _promoTab(l10n),
          ),
        if (_isOwner || _canFinance || _canSupport)
          (
            id: 'acks',
            icon: Icons.gavel_outlined,
            label: _isAr ? 'الإقرارات' : 'Acknowledgments',
            page: StaffOfferAcksPanel(isAr: _isAr),
          ),
        if (_canFinance)
          (
            id: 'subscription_admin',
            icon: Icons.manage_accounts_outlined,
            label: l10n.opsSubTitle,
            page: StaffSubscriptionDesk(isAr: _isAr),
          ),
        if (_canFinance)
          (
            id: 'billing',
            icon: Icons.payments_outlined,
            label: l10n.opsDeskTabBilling,
            page: _billingTab(l10n, fees),
          ),
        if (_isOwner || _canFinance)
          (
            id: 'vat',
            icon: Icons.receipt_long_outlined,
            label: _isAr
                ? 'ضريبة القيمة المضافة والفوترة الإلكترونية'
                : 'VAT and e-invoicing',
            page: VatAdminTab(service: _acct, isAr: _isAr),
          ),
        if (_isOwner || _canFinance)
          (
            id: 'real_estate_tax',
            icon: Icons.home_work_outlined,
            label: _isAr
                ? 'ضريبة التصرفات العقارية'
                : 'Real Estate Transaction Tax',
            page: RealEstateTaxAdminTab(service: _acct, isAr: _isAr),
          ),
        if (_isOwner || _canGrant)
          (
            id: 'audit',
            icon: Icons.fact_check_outlined,
            label: l10n.opsDeskTabAudit,
            page: _auditTab(l10n),
          ),
        (
          id: 'settings',
          icon: Icons.settings_outlined,
          label: l10n.opsDeskTabOpsSettings,
          page: _opsSettingsTab(l10n),
        ),
      ];
      if (dests.isEmpty) {
        body = Center(child: Text(l10n.opsDeskForbidden));
      } else {
        var idx = dests.indexWhere((d) => d.id == _dest);
        if (idx < 0) idx = 0;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        body = Row(
          children: [
            SizedBox(
              width: wide ? 228 : 168,
              child: ListView.builder(
                itemCount: dests.length,
                itemBuilder: (context, i) {
                  final d = dests[i];
                  final selected = i == idx;
                  return ListTile(
                    selected: selected,
                    leading: Icon(d.icon),
                    title: Text(
                      d.label,
                      maxLines: wide ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: wide ? 13 : 10),
                    ),
                    dense: !wide,
                    onTap: () => setState(() => _dest = d.id),
                  );
                },
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: dests[idx].page),
          ],
        );
      }
    }

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: _isStaff ? _identityTitle(l10n) : Text(l10n.opsDeskTitle),
        actions: [
          if (_isStaff) _menu(l10n, cs),
        ],
      ),
      body: SafeArea(child: body),
    );
  }
}

class _StaffPhotographerReviewPanel extends StatefulWidget {
  const _StaffPhotographerReviewPanel();

  @override
  State<_StaffPhotographerReviewPanel> createState() =>
      _StaffPhotographerReviewPanelState();
}

class _StaffPhotographerReviewPanelState
    extends State<_StaffPhotographerReviewPanel> {
  final _svc = PhotographerService(Supabase.instance.client);
  List<PhotographerProfile> _rows = const [];
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _svc.staffPending();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_loading) return const CartRowSkeletonList(count: 5, topPadding: 12);
    if (_rows.isEmpty) {
      return Center(child: Text(l10n.photographerEmptyTab));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final p = _rows[i];
        return Card(
          child: ListTile(
            title: Text(p.displayName,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              [
                if (p.joinSlaOverdue) l10n.photographerSlaOverdue,
                p.city,
                p.nationalId,
                p.commercialRegister,
              ].where((s) => s.trim().isNotEmpty).join(' · '),
            ),
            trailing: Wrap(
              spacing: 6,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    await _svc.staffReview(userId: p.userId, approve: false);
                    await _load();
                  },
                  child: Text(l10n.photographerDecline),
                ),
                FilledButton(
                  onPressed: () async {
                    await _svc.staffReview(userId: p.userId, approve: true);
                    await _load();
                  },
                  child: Text(l10n.photographerAccept),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
