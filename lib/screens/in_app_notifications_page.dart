// lib/screens/in_app_notifications_page.dart
import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';
import 'dart:convert';

import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/branding/app_branding.dart';
import '../core/platform/viewport_scroll_policy.dart';
import '../widgets/app_refresh_blocking_overlay.dart';
import '../core/l10n/locale_content.dart';
import '../core/utils/search_normalize.dart';
import '../core/utils/users_profiles_safe_select.dart';
import '../core/notifications/in_app_notification_catalog.dart';
import '../core/input/locale_text_input_guard.dart';
import '../models.dart';
import '../l10n/app_localizations.dart';
import '../services/ads_service.dart';
import '../services/communication_hub_service.dart';
import '../services/in_app_notification_hub.dart';
import '../services/in_app_notification_router.dart';
import '../services/marketing_flow_service.dart';
import '../services/notification_service.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/inbox_bulk_toolbar.dart';
import '../widgets/inbox_surface_chrome.dart';
import '../widgets/swipe_actions_tile.dart';
import 'package:aqar_user/widgets/app_notice.dart';

class InAppNotificationsPage extends StatefulWidget {
  final String lang;

  /// بدون [Scaffold]/[AppBar] — للتضمين داخل مركز الإشعارات والمحادثات.
  final bool embedMode;

  /// يُستدعى بعد تحديث قائمة الصندوق (مثلاً لتحديث شارة تبويب «الإشعارات» في [CommunicationHubPage]).
  final VoidCallback? onInboxSurfaceChanged;

  /// تبويب إعلانات المنصة وحملات الدفع داخل مركز الجرس.
  final bool campaignsOnly;

  const InAppNotificationsPage({
    super.key,
    required this.lang,
    this.embedMode = false,
    this.onInboxSurfaceChanged,
    this.campaignsOnly = false,
  });

  @override
  State<InAppNotificationsPage> createState() => _InAppNotificationsPageState();
}

enum _NotifSort { recent, unreadFirst }

class _InAppNotificationsPageState extends State<InAppNotificationsPage>
    with SingleTickerProviderStateMixin {
  final _svc = MarketingFlowService(Supabase.instance.client);
  late final TabController _tabCtrl;
  final _inboxSearch = TextEditingController();

  bool _loading = true;
  String? _err;
  List<Map<String, dynamic>> _items = const [];
  List<AdItem> _hubAds = const [];
  final Map<String, String> _actorAvatars = {};
  final Set<String> _readAdIds = {};
  final Set<String> _hiddenAdIds = {};
  bool _selectMode = false;
  bool _searchOpen = false;
  final Set<String> _selectedIds = {};
  final Set<String> _goneIds = {};
  _NotifSort _sort = _NotifSort.recent;

  String get _lang {
    final fromRoute =
        (ModalRoute.of(context)?.settings.arguments as Map?)?['lang'];
    if (fromRoute is String && fromRoute.trim().isNotEmpty) {
      return fromRoute.trim().toLowerCase() == 'en' ? 'en' : 'ar';
    }
    return widget.lang.toLowerCase() == 'en' ? 'en' : 'ar';
  }

  bool get _isAr => _lang != 'en';
  int get _archiveIndex => widget.campaignsOnly ? 1 : 3;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: widget.campaignsOnly ? 2 : 4,
      vsync: this,
      initialIndex: 0,
    )
      ..addListener(() {
        if (mounted) setState(() {});
      });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadAdInboxPrefs();
      try {
        await NotificationService.clearOsApplicationIconBadge();
      } catch (_) {}
      if (mounted) await _load();
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _inboxSearch.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final rows = await _svc.myInAppNotificationsInbox(includeArchived: true);
      final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
      final owned = rows.where((r) {
        final rowUid = (r['user_id'] ?? '').toString().trim();
        if (uid.isNotEmpty && rowUid == uid) return true;
        return rowUid.isEmpty &&
            InAppNotificationCatalog.isPlatformBroadcast(r);
      });
      final filtered = widget.campaignsOnly
          ? owned.where((r) {
              return MarketingFlowService.isOpsCampaignNotificationRow(r) ||
                  InAppNotificationCatalog.isPlatformBroadcast(r);
            }).toList()
          : owned.toList();
      setState(() {
        _items = filtered
            .where((r) => !_goneIds.contains((r['id'] ?? '').toString()))
            .toList();
      });
      unawaited(_loadActorAvatars(filtered));
      if (widget.campaignsOnly) {
        final ads = await AdsService.loadAds(
          lang: widget.lang,
          fallbackDemo: false,
        );
        if (mounted) setState(() => _hubAds = ads);
      }
    } catch (_) {
      if (!mounted) return;
      final en = widget.lang.toLowerCase() == 'en';
      setState(() => _err = en
          ? 'Could not load notifications. Check your connection and retry.'
          : 'تعذر تحميل الإشعارات. تحقق من الاتصال ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted) {
      widget.onInboxSurfaceChanged?.call();
      InAppNotificationHub.onInboxInvalidate?.call();
    }
  }

  Map<String, dynamic> _dataMap(Map<String, dynamic> row) {
    final raw = row['data'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return Map<String, dynamic>.from(d);
      } catch (_) {}
    }
    return {};
  }

  /// 0=يظهر في الكل فقط، 1=الإعلان العقاري، 2=الطلبات.
  /// دردشة المستخدمين تُدار من تبويب المحادثات لا من هنا.
  int _categoryForRow(Map<String, dynamic> n) {
    if (MarketingFlowService.isChatStyleNotificationRow(n)) return -1;
    if (MarketingFlowService.isOpsCampaignNotificationRow(n) ||
        InAppNotificationCatalog.isPlatformBroadcast(n)) {
      return 0;
    }
    final type = (n['type'] ?? '').toString().toLowerCase().trim();
    final data = _dataMap(n);
    final ent = (n['entity_type'] ?? data['entity_type'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    final lane = (data['inbox_lane'] ?? '').toString().toLowerCase().trim();
    if (lane == 'request' || _isPropertyRequestNotice(type, ent, data)) {
      return 2;
    }
    if (lane == 'listing' || _isPropertyListingNotice(type, ent, data)) {
      return 1;
    }
    return 0;
  }

  bool _isPropertyRequestNotice(
    String type,
    String ent,
    Map<String, dynamic> data,
  ) {
    if (ent == InAppEntityTypes.listingRequest ||
        ent == InAppEntityTypes.listingOffer ||
        ent == InAppEntityTypes.listingContract) {
      return true;
    }
    if ((data['market_request_id'] ?? data['request_id'] ?? '')
        .toString()
        .trim()
        .isNotEmpty &&
        (data['property_id'] ?? '').toString().trim().isEmpty) {
      return true;
    }
    if (type.contains('market_request') || type.contains('listing_request')) {
      return true;
    }
    if (type.startsWith('offer_') || type.contains('contract')) return true;
    return false;
  }

  bool _isPropertyListingNotice(
    String type,
    String ent,
    Map<String, dynamic> data,
  ) {
    if (ent == InAppEntityTypes.property ||
        ent == InAppEntityTypes.listingPermit) {
      return true;
    }
    if ((data['property_id'] ?? data['preview_property_id'] ?? '')
        .toString()
        .trim()
        .isNotEmpty) {
      return true;
    }
    const listingTypes = <String>{
      InAppNotifTypes.listingPublished,
      InAppNotifTypes.propertyCreated,
      InAppNotifTypes.reservation,
      InAppNotifTypes.permitSubmitted,
      InAppNotifTypes.permitPackageSubmitted,
      InAppNotifTypes.photoShootRequested,
      InAppNotifTypes.photoShootAccepted,
      InAppNotifTypes.photoShootRejected,
      InAppNotifTypes.photoShootDelivered,
    };
    if (listingTypes.contains(type)) return true;
    if (type.startsWith('viewing_')) return true;
    if (type.contains('permit') || type.contains('listing')) return true;
    if (type == 'booking' || type == 'reservation') return true;
    return false;
  }

  List<Map<String, dynamic>> _visibleItems() {
    final i = _tabCtrl.index;
    Iterable<Map<String, dynamic>> base;
    final archiveIndex = widget.campaignsOnly ? 1 : 3;
    if (i == archiveIndex) {
      base = _items.where(MarketingFlowService.isArchivedNotificationRow);
    } else {
      base = _items.where((n) {
        if (!MarketingFlowService.isVisibleInMainInbox(n)) return false;
        return !MarketingFlowService.isChatStyleNotificationRow(n);
      });
      if (!widget.campaignsOnly && i != 0) {
        base = base.where((n) => _categoryForRow(n) == i);
      }
    }
    final list = base.map((e) => Map<String, dynamic>.from(e)).toList();
    list.sort((a, b) {
      if (_sort == _NotifSort.unreadFirst) {
        final ua = _isUnread(a) ? 1 : 0;
        final ub = _isUnread(b) ? 1 : 0;
        if (ua != ub) return ub.compareTo(ua);
      }
      return _rowTime(b).compareTo(_rowTime(a));
    });
    final seenIds = <String>{};
    final seenTopics = <String>{};
    final unique = <Map<String, dynamic>>[];
    for (final n in list) {
      final id = (n['id'] ?? '').toString().trim();
      if (id.isNotEmpty && !seenIds.add(id)) continue;
      final data = _dataMap(n);
      final entity = (n['entity_id'] ??
              data['entity_id'] ??
              data['request_id'] ??
              data['property_id'] ??
              '')
          .toString()
          .trim();
      final topic =
          '${(n['type'] ?? '').toString().trim()}|$entity|${_titleForRow(n)}';
      if (entity.isNotEmpty && !seenTopics.add(topic)) continue;
      unique.add(n);
    }
    return unique;
  }

  DateTime _rowTime(Map<String, dynamic> row) {
    for (final key in const ['created_at', 'updated_at', 'sent_at']) {
      final parsed = DateTime.tryParse((row[key] ?? '').toString());
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _titleForRow(Map<String, dynamic> row) {
    final data = _dataMap(row);
    final picked = LocaleContent.pick(
      isAr: _isAr,
      ar: (data['title_ar'] ?? '').toString(),
      en: (data['title_en'] ?? '').toString(),
      fallback: (data['title'] ?? row['title'] ?? row['type'] ?? '').toString(),
    );
    return AppBranding.normalizeUserFacing(
      LocaleContent.forUi(picked, isAr: _isAr),
      isAr: _isAr,
    );
  }

  Widget _mediaThumb(String url) {
    final lower = url.toLowerCase();
    final isVideo = lower.contains('.mp4') ||
        lower.contains('.webm') ||
        lower.contains('.mov') ||
        lower.contains('video');
    if (isVideo) {
      return Row(
        children: [
          Icon(appGlyph(Icons.play_circle_outline_rounded), size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        url,
        height: 88,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Row(
          children: [
            const Icon(Icons.image_outlined, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isUnread(Map<String, dynamic> row) =>
      MarketingFlowService.isUnreadNotificationRow(row);

  int _mainInboxCount() =>
      _items.where(MarketingFlowService.isVisibleInMainInbox).length;

  int _unreadCountForTab(int tabIndex) {
    return _items.where((n) {
      if (!_isUnread(n)) return false;
      if (MarketingFlowService.isSecurityNoiseNotificationRow(n)) return false;
      if (MarketingFlowService.isChatStyleNotificationRow(n)) return false;
      if (tabIndex == _archiveIndex) {
        return MarketingFlowService.isArchivedNotificationRow(n);
      }
      if (MarketingFlowService.isArchivedNotificationRow(n)) return false;
      if (tabIndex == 0) return true;
      return _categoryForRow(n) == tabIndex;
    }).length;
  }

  String _bodyForRow(Map<String, dynamic> row) {
    final data = _dataMap(row);
    if (_isAr) {
      final b = (data['body_ar'] ??
              data['body'] ??
              row['body'] ??
              row['message'] ??
              '')
          .toString()
          .trim();
      if (b.isNotEmpty) {
        return AppBranding.normalizeUserFacing(b, isAr: true);
      }
    } else {
      final b = (data['body_en'] ??
              data['body'] ??
              row['body'] ??
              row['message'] ??
              '')
          .toString()
          .trim();
      if (b.isNotEmpty) {
        return AppBranding.normalizeUserFacing(b, isAr: false);
      }
    }
    return AppBranding.normalizeUserFacing(
      (row['body'] ?? row['message'] ?? '').toString(),
      isAr: _isAr,
    );
  }

  void _removeLocalById(String id) {
    if (id.isEmpty) return;
    _goneIds.add(id);
    setState(() {
      _items = _items
          .where((e) => (e['id']?.toString() ?? '') != id)
          .toList();
      _selectedIds.remove(id);
    });
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
  }

  void _markLocalRead(String id) {
    if (id.isEmpty) return;
    setState(() {
      _items = [
        for (final e in _items)
          if ((e['id']?.toString() ?? '') == id)
            {...e, 'is_read': true}
          else
            e,
      ];
    });
  }

  /// على الشاشة اللمسية الضيقة يظل السحب متاحاً قبل التحديد. بعد تحديد صف واحد تظهر أزراره بجانبه، وبعد أكثر من صف تنتقل إلى الشريط العلوي.
  bool get _isCompactTouch => ViewportScrollPolicy.isCompactTouchLike(context);

  Future<void> _runDelete(String id) async {
    if (id.isEmpty) return;
    _removeLocalById(id);
    try {
      await _svc.deleteInAppNotification(id);
    } catch (_) {}
  }

  Future<void> _runArchive(String id) async {
    if (id.isEmpty) return;
    _removeLocalById(id);
    try {
      await _svc.archiveInAppNotification(id);
    } catch (_) {}
  }

  Future<void> _runMarkRead(String id) async {
    if (id.isEmpty) return;
    _markLocalRead(id);
    try {
      await _svc.markNotificationRead(id);
    } catch (_) {}
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
  }

  Future<void> _runMarkUnread(String id) async {
    if (id.isEmpty) return;
    setState(() {
      _items = [
        for (final e in _items)
          if ((e['id'] ?? '').toString() == id)
            {...e, 'is_read': false}
          else
            e,
      ];
    });
    try {
      await _svc.markNotificationUnread(id);
    } catch (_) {}
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
  }

  Future<void> _toggleArchiveOne(String id) async {
    if (_tabCtrl.index == _archiveIndex) {
      try {
        await _svc.unarchiveInAppNotification(id);
      } catch (_) {}
      if (!mounted) return;
      _removeLocalById(id);
      InAppNotificationHub.onInboxInvalidate?.call();
      return;
    }
    await _runArchive(id);
  }

  ({List<String> notes, List<String> ads}) _splitSelected(List<String> ids) {
    final notes = <String>[];
    final ads = <String>[];
    for (final id in ids) {
      if (id.startsWith('ad:')) {
        final bare = id.substring(3).trim();
        if (bare.isNotEmpty) ads.add(bare);
      } else if (id.trim().isNotEmpty) {
        notes.add(id);
      }
    }
    return (notes: notes, ads: ads);
  }

  Future<void> _runBulkArchive() async {
    final split = _splitSelected(_selectedIds.toList());
    final ids = split.notes;
    if (split.ads.isNotEmpty) {
      setState(() => _hiddenAdIds.addAll(split.ads));
      await _persistAdInboxPrefs();
    }
    if (ids.isEmpty) {
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
      return;
    }
    for (final id in ids) {
      _removeLocalById(id);
    }
    if (mounted) {
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
    }
    if (_tabCtrl.index == _archiveIndex) {
      for (final id in ids) {
        try {
          await _svc.unarchiveInAppNotification(id);
        } catch (_) {}
      }
    } else {
      unawaited(CommunicationHubService.archiveNotificationsBulk(
        Supabase.instance.client,
        ids,
      ));
    }
  }

  Future<void> _runBulkDelete() async {
    final split = _splitSelected(_selectedIds.toList());
    final ids = split.notes;
    if (split.ads.isNotEmpty) {
      setState(() => _hiddenAdIds.addAll(split.ads));
      await _persistAdInboxPrefs();
    }
    if (ids.isEmpty) {
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
      return;
    }
    for (final id in ids) {
      _removeLocalById(id);
    }
    if (mounted) {
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
    }
    unawaited(CommunicationHubService.deleteNotificationsBulk(
      Supabase.instance.client,
      ids,
    ));
  }

  String get _readAdsKey {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'anon';
    return 'hub_campaign_read_ad_ids_$uid';
  }

  String get _hiddenAdsKey {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'anon';
    return 'hub_campaign_hidden_ad_ids_$uid';
  }

  Future<void> _loadAdInboxPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _readAdIds
        ..clear()
        ..addAll(prefs.getStringList(_readAdsKey) ?? const []);
      _hiddenAdIds
        ..clear()
        ..addAll(prefs.getStringList(_hiddenAdsKey) ?? const []);
    } catch (_) {}
  }

  Future<void> _persistAdInboxPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_readAdsKey, _readAdIds.toList());
      await prefs.setStringList(_hiddenAdsKey, _hiddenAdIds.toList());
    } catch (_) {}
  }

  List<AdItem> _visibleAds() {
    if (!widget.campaignsOnly || _tabCtrl.index != 0) return const [];
    return _hubAds.where((a) => !_hiddenAdIds.contains(a.id)).toList();
  }

  bool _adSelected(String id) => _selectedIds.contains('ad:$id');

  Future<void> _loadActorAvatars(List<Map<String, dynamic>> rows) async {
    final self = Supabase.instance.client.auth.currentUser?.id ?? '';
    final ids = <String>{};
    for (final row in rows) {
      final id = _actorId(row);
      if (id != null && id != self) ids.add(id);
    }
    if (ids.isEmpty) return;
    try {
      final profiles = await UsersProfilesSafeSelect.fetchProfilesByIds(
        Supabase.instance.client,
        ids,
      );
      if (!mounted) return;
      final next = <String, String>{};
      for (final id in ids) {
        final url = (profiles[id]?['avatar_url'] ?? '').toString().trim();
        if (url.isNotEmpty) next[id] = url;
      }
      setState(() => _actorAvatars.addAll(next));
    } catch (_) {}
  }

  String? _actorId(Map<String, dynamic> row) {
    final data = _dataMap(row);
    const keys = [
      'actor_user_id',
      'from_user_id',
      'sender_id',
      'counterparty_id',
      'marketer_user_id',
      'owner_user_id',
      'publisher_id',
      'requester_id',
      'offerer_id',
    ];
    for (final key in keys) {
      final value = (data[key] ?? row[key] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  Widget _actorAvatar({
    required Map<String, dynamic> row,
    required Color accent,
    required IconData icon,
  }) {
    final id = _actorId(row);
    final url = id == null ? '' : (_actorAvatars[id] ?? '');
    if (url.isEmpty) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(icon, color: accent),
      );
    }
    return ClipOval(
      child: Image.network(
        url,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Icon(icon, color: accent),
        ),
      ),
    );
  }

  Future<void> _openCampaignAd(AdItem ad) async {
    setState(() => _readAdIds.add(ad.id));
    await _persistAdInboxPrefs();
    if (!mounted) return;
    final link = (ad.linkUrl ?? '').trim();
    final fromLink = RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    ).firstMatch(link)?.group(0);
    final propertyId = (ad.propertyId ?? fromLink ?? '').trim();
    final nav = Navigator.of(context, rootNavigator: true);
    final onHub =
        (ModalRoute.of(context)?.settings.name ?? '') == '/app_communication_hub';
    if (propertyId.isNotEmpty) {
      if (onHub && nav.canPop()) nav.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        InAppDashboardDeepLink.pending.value = {
          'id': 'ad-${ad.id}',
          'type': 'listing',
          'data': {
            'deep_route': 'property_details',
            'property_id': propertyId,
            'preview_property_id': propertyId,
          },
        };
      });
      return;
    }
    final uri = Uri.tryParse(link);
    if (uri != null && uri.hasScheme) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(
        content: Text(
          _isAr
              ? 'هذا الإعلان بلا وجهة داخل التطبيق.'
              : 'This ad has no in-app destination.',
        ),
      ),
    );
  }

  Widget _adTile(AdItem ad, AppLocalizations l10n) {
    final unread = !_readAdIds.contains(ad.id);
    final selected = _adSelected(ad.id);
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = ad.title(_lang);
    final sub = ad.subtitle(_lang);
    final cover = ad.bestCoverUrl();
    return ListTile(
      tileColor: selected
          ? cs.primaryContainer.withValues(alpha: 0.28)
          : unread
              ? (dark ? const Color(0xFF16352C) : const Color(0xFFD7EFE4))
              : (dark ? const Color(0xFF121816) : const Color(0xFFF3F5F4)),
      leading: _selectMode
          ? Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected ? cs.primary : cs.outline,
            )
          : cover != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                cover,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.campaign_outlined),
              ),
            )
          : const Icon(Icons.campaign_outlined),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sub.trim().isNotEmpty) Text(sub),
          const SizedBox(height: 4),
          Text(
            unread
                ? (_isAr ? 'غير مقروء' : 'Unread')
                : (_isAr ? 'مقروء' : 'Read'),
            style: TextStyle(
              color: unread ? cs.primary : cs.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          if (!_selectMode)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: InboxRowActions(
                isAr: _isAr,
                onRead: () {
                  setState(() => _readAdIds.add(ad.id));
                  unawaited(_persistAdInboxPrefs());
                },
                onUnread: () {
                  setState(() => _readAdIds.remove(ad.id));
                  unawaited(_persistAdInboxPrefs());
                },
                onArchive: () {
                  setState(() => _hiddenAdIds.add(ad.id));
                  unawaited(_persistAdInboxPrefs());
                },
                onDelete: () {
                  setState(() => _hiddenAdIds.add(ad.id));
                  unawaited(_persistAdInboxPrefs());
                },
              ),
            ),
        ],
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: cs.outline),
      onTap: () {
        if (_selectMode) {
          setState(() {
            final key = 'ad:${ad.id}';
            if (_selectedIds.contains(key)) {
              _selectedIds.remove(key);
            } else {
              _selectedIds.add(key);
            }
          });
          return;
        }
        unawaited(_openCampaignAd(ad));
      },
    );
  }

  Widget _buildTile(Map<String, dynamic> n, AppLocalizations l10n) {
    final id = (n['id'] ?? '').toString();
    final type = (n['type'] ?? '').toString();
    final dataMap = _dataMap(n);
    final ent = (n['entity_type'] ?? dataMap['entity_type'] ?? '')
        .toString();
    final title = _titleForRow(n);
    final body = _bodyForRow(n);
    final accent = InAppNotificationHub.accentForType(
      type,
      entityType: ent,
    );
    final icon = InAppNotificationHub.iconForType(
      type,
      entityType: ent,
    );
    final cs = Theme.of(context).colorScheme;
    final unread = _isUnread(n);
    final selected = _selectedIds.contains(id);
    final singleActions =
        _selectMode && _selectedIds.length == 1 && selected;
    final dark = Theme.of(context).brightness == Brightness.dark;

    final tile = ListTile(
      tileColor: selected
          ? cs.primaryContainer.withValues(alpha: 0.28)
          : unread
              ? (dark ? const Color(0xFF16352C) : const Color(0xFFD7EFE4))
              : (dark ? const Color(0xFF121816) : const Color(0xFFF3F5F4)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: _selectMode
          ? Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected ? cs.primary : cs.outline,
            )
          : Stack(
        clipBehavior: Clip.none,
        children: [
          _actorAvatar(row: n, accent: accent, icon: icon),
          if (unread)
            PositionedDirectional(
              top: -2,
              start: -2,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: cs.surface,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
      title: Row(
        children: [
          if (unread) ...[
            Icon(Icons.mark_chat_unread_rounded, size: 16, color: cs.primary),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title.isEmpty ? l10n.notificationDefaultTitle : title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: unread ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              unread
                  ? (_isAr ? 'غير مقروء' : 'Unread')
                  : (_isAr ? 'مقروء' : 'Read'),
              style: TextStyle(
                color: unread ? cs.primary : cs.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
            if (body.trim().isNotEmpty) Text(body),
            if ((dataMap['media_url'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _mediaThumb((dataMap['media_url'] ?? '').toString().trim()),
            ],
            if (!_selectMode || singleActions)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: InboxRowActions(
                  isAr: _isAr,
                  archiveIsRestore: _tabCtrl.index == _archiveIndex,
                  onRead: () => unawaited(_runMarkRead(id)),
                  onUnread: () => unawaited(_runMarkUnread(id)),
                  onArchive: () => unawaited(_toggleArchiveOne(id)),
                  onDelete: () => unawaited(_runDelete(id)),
                ),
              ),
          ],
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: cs.outline,
      ),
      onTap: () async {
        if (_selectMode) {
          setState(() {
            if (_selectedIds.contains(id)) {
              _selectedIds.remove(id);
            } else {
              _selectedIds.add(id);
            }
          });
          return;
        }
        _markLocalRead(id);
        try {
          await _svc.markNotificationRead(id);
        } catch (_) {}
        widget.onInboxSurfaceChanged?.call();
        InAppNotificationHub.onInboxInvalidate?.call();
        if (!mounted) return;
        await InAppNotificationRouter.open(
          context,
          n,
          lang: _lang,
          markAsRead: true,
        );
        if (mounted) await _load();
      },
    );

    // على الشاشات الكبيرة/سطح المكتب: نُبقي الإجراءات الصريحة وأي Dismissible
    // قد يلتقط حركات الـ trackpad بطريقة مزعجة، لذا لا نُغلِّف بـ Slidable.
    if (!_isCompactTouch || _selectMode) {
      return tile;
    }

    // على الجوّال/متصفّح الجوّال: نُمكِّن السحب يميناً لإظهار «أرشفة + حذف».
    return SwipeActionsTile(
      key: ValueKey<String>('inapp_swipe_$id'),
      actions: [
        SwipeAction(
          icon: Icons.archive_outlined,
          label: _isAr ? 'أرشفة' : 'Archive',
          color: cs.tertiary,
          onPressed: () => _runArchive(id),
        ),
        SwipeAction(
          icon: Icons.delete_outline,
          label: _isAr ? 'حذف' : 'Delete',
          color: cs.error,
          onPressed: () => _runDelete(id),
        ),
      ],
      child: tile,
    );
  }

  List<Map<String, dynamic>> _filteredInbox(List<Map<String, dynamic>> rows) {
    final q = normalizeForListSearch(_inboxSearch.text);
    if (q.isEmpty) return rows;
    return rows.where((n) {
      final title = normalizeForListSearch(_titleForRow(n));
      final body = normalizeForListSearch(_bodyForRow(n));
      final type = normalizeForListSearch((n['type'] ?? '').toString());
      return title.contains(q) || body.contains(q) || type.contains(q);
    }).toList();
  }

  List<InboxFilterTab> _filterTabs() {
    final labels = widget.campaignsOnly
        ? (_isAr ? const ['الكل', 'الأرشيف'] : const ['All', 'Archive'])
        : (_isAr
            ? const ['الكل', 'الإعلان العقاري', 'الطلبات', 'الأرشيف']
            : const ['All', 'Listings', 'Requests', 'Archive']);
    return List.generate(labels.length, (i) {
      return InboxFilterTab(
        label: labels[i],
        selected: _tabCtrl.index == i,
        badge: i != _archiveIndex ? _unreadCountForTab(i) : 0,
        onTap: () {
          if (_tabCtrl.index == i) return;
          _tabCtrl.animateTo(i);
          setState(() {});
        },
      );
    });
  }

  Future<void> _markAllNotificationsRead() async {
    setState(() {
      _items = [
        for (final e in _items) {...e, 'is_read': true},
      ];
    });
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    await CommunicationHubService.markAllNotificationsRead(
      Supabase.instance.client,
    );
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    if (mounted) await _load();
  }

  Future<void> _runBulkMarkRead() async {
    final split = _splitSelected(_selectedIds.toList());
    if (split.ads.isNotEmpty) {
      setState(() => _readAdIds.addAll(split.ads));
      await _persistAdInboxPrefs();
    }
    final ids = split.notes;
    if (ids.isEmpty) {
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
      return;
    }
    setState(() {
      _items = [
        for (final e in _items)
          if (ids.contains((e['id'] ?? '').toString()))
            {...e, 'is_read': true}
          else
            e,
      ];
      _selectedIds.clear();
      _selectMode = false;
    });
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    await CommunicationHubService.markNotificationsReadBulk(
      Supabase.instance.client,
      ids,
    );
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    if (mounted) await _load();
  }

  Future<void> _runBulkMarkUnread() async {
    final split = _splitSelected(_selectedIds.toList());
    if (split.ads.isNotEmpty) {
      setState(() => _readAdIds.removeAll(split.ads));
      await _persistAdInboxPrefs();
    }
    final ids = split.notes;
    if (ids.isEmpty) {
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
      });
      return;
    }
    setState(() {
      _items = [
        for (final e in _items)
          if (ids.contains((e['id'] ?? '').toString()))
            {...e, 'is_read': false}
          else
            e,
      ];
      _selectedIds.clear();
      _selectMode = false;
    });
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    await CommunicationHubService.markNotificationsUnreadBulk(
      Supabase.instance.client,
      ids,
    );
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
    if (mounted) await _load();
  }

  void _onOverflow(String value) {
    switch (value) {
      case 'mark_all':
        unawaited(_markAllNotificationsRead());
        break;
      case 'select':
        setState(() {
          _selectMode = !_selectMode;
          if (!_selectMode) _selectedIds.clear();
        });
        break;
      case 'refresh':
        unawaited(AppRefreshBlockingOverlay.run(
          context,
          isAr: _isAr,
          task: _load,
        ));
        break;
      case 'sort':
        setState(() {
          _sort = _sort == _NotifSort.recent
              ? _NotifSort.unreadFirst
              : _NotifSort.recent;
        });
        break;
    }
  }

  Widget _surfaceHeader(AppLocalizations l10n) {
    final visible = _filteredInbox(_visibleItems());
    final adsNow = _visibleAds();
    final hasItems = !_loading && (_items.isNotEmpty || adsNow.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_searchOpen)
          InboxSearchBar(
            controller: _inboxSearch,
            hintText: l10n.inboxSearchHint,
            onChanged: (_) => setState(() {}),
            onClose: () {
              setState(() {
                _searchOpen = false;
                _inboxSearch.clear();
              });
            },
            closeTooltip: _isAr ? 'إغلاق البحث' : 'Close search',
            fieldBuilder: ({
              required controller,
              required hintText,
              required onChanged,
            }) {
              return AqarTextField(
                controller: controller,
                autofocus: true,
                localeScript: localeScriptFromLang(_lang),
                decoration: InputDecoration(
                  hintText: hintText,
                  prefixIcon: Icon(appGlyph(Icons.search_rounded)),
                  isDense: true,
                ),
                onChanged: onChanged,
              );
            },
          ),
        InboxSurfaceChrome(
          filters: _filterTabs(),
          searchOpen: _searchOpen,
          searchTooltip: _isAr ? 'بحث' : 'Search',
          onToggleSearch: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) _inboxSearch.clear();
            });
          },
          overflowTooltip: _isAr ? 'المزيد' : 'More',
          overflowActions: [
            if (hasItems)
              InboxOverflowAction(
                value: 'mark_all',
                icon: Icons.mark_email_read_outlined,
                label: _isAr ? 'قراءة الكل' : 'Mark all read',
              ),
            if (hasItems)
              InboxOverflowAction(
                value: 'select',
                icon: _selectMode
                    ? Icons.close_rounded
                    : Icons.checklist_rounded,
                label: _selectMode
                    ? (_isAr ? 'إنهاء التحديد' : 'Done')
                    : (_isAr ? 'تحديد' : 'Select'),
              ),
            InboxOverflowAction(
              value: 'sort',
              icon: appGlyph(Icons.sort_rounded),
              label: _sort == _NotifSort.unreadFirst
                  ? (_isAr ? 'الأحدث أولاً' : 'Most recent')
                  : (_isAr ? 'غير المقروء أولاً' : 'Unread first'),
            ),
            InboxOverflowAction(
              value: 'refresh',
              icon: appGlyph(Icons.refresh_rounded),
              label: _isAr ? 'تحديث' : 'Refresh',
            ),
          ],
          onOverflowSelected: _onOverflow,
        ),
        if (_selectMode && _selectedIds.isNotEmpty)
          InboxBulkToolbar(
            isAr: _isAr,
            selectedCount: _selectedIds.length,
            totalCount: visible.length + adsNow.length,
            onSelectAll: () {
              setState(() {
                _selectedIds
                  ..clear()
                  ..addAll(
                    visible
                        .map((e) => (e['id'] ?? '').toString())
                        .where((s) => s.isNotEmpty),
                  )
                  ..addAll(adsNow.map((a) => 'ad:${a.id}'));
              });
            },
            onClearSelection: () => setState(() => _selectedIds.clear()),
            onMarkRead: _runBulkMarkRead,
            onMarkUnread: _runBulkMarkUnread,
            onArchive: _runBulkArchive,
            onDelete: _runBulkDelete,
            showArchive: true,
          ),
      ],
    );
  }

  Widget _inboxBody(AppLocalizations l10n) {
    final visible = _filteredInbox(_visibleItems());
    if (_loading) {
      return const CartRowSkeletonList(count: 7, topPadding: 12);
    }
    if (_err != null) {
      final cs = Theme.of(context).colorScheme;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 40, color: cs.onSurface),
              const SizedBox(height: 12),
              Text(
                _err!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: _load,
                child: Text(_isAr ? 'إعادة المحاولة' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final ads = _visibleAds();
    if (_items.isEmpty && ads.isEmpty) {
      return Center(child: Text(l10n.noNewNotifications));
    }
    final mainCount = _mainInboxCount();
    if (visible.isEmpty && ads.isEmpty && mainCount > 0 && _tabCtrl.index != _archiveIndex) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isAr
                    ? 'لا توجد إشعارات في هذا التصفية — جرّب «الكل» أو «الأرشيف».'
                    : 'No notifications in this filter — try All or Archive.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  _tabCtrl.animateTo(0);
                  _inboxSearch.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.inbox_outlined),
                label: Text(_isAr ? 'عرض الكل ($mainCount)' : 'Show all ($mainCount)'),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: visible.isEmpty && ads.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _isAr
                          ? 'لا توجد إشعارات في هذا التبويب.'
                          : 'No notifications in this tab.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: ads.length + visible.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      if (i < ads.length) {
                        return _adTile(ads[i], l10n);
                      }
                      return _buildTile(visible[i - ads.length], l10n);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (widget.embedMode) {
      return Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _surfaceHeader(l10n),
            Expanded(child: _inboxBody(l10n)),
          ],
        ),
      );
    }

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: Navigator.canPop(context)
              ? AppPageCloseButton(
                  isArabic: _isAr,
                )
              : null,
          title: Text(l10n.notificationsTitle),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _surfaceHeader(l10n),
            Expanded(child: _inboxBody(l10n)),
          ],
        ),
      ),
    );
  }
}
