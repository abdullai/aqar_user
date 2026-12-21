// ignore_for_file: unused_element, unused_field, unnecessary_null_comparison

part of 'user_dashboard.dart';

// === ملف: user_dashboard.ui.dart ===
// الهدف: يحتوي تعريف UserDashboard و _UserDashboardState
// (الحقول الأساسية + init/dispose وربط التبويبات).

/// مكان اللوحة لحظة فتح صفحة: التبويب الرئيسي وتبويبات صفحتي.
class _DashboardPlace {
  const _DashboardPlace({
    required this.tab,
    this.role,
    this.owner,
    this.marketer,
  });

  final int tab;
  final int? role;
  final int? owner;
  final int? marketer;
}

class UserDashboard extends StatefulWidget {
  final String lang;

  const UserDashboard({
    super.key,
    required this.lang,
  });

  /// تحديد اللغة العربية — من المُنبّه الحي حتى تُطبَّق من الإعدادات فوراً.
  bool get isAr => langNotifier.value != 'en';

  @override
  State<UserDashboard> createState() => _UserDashboardState();
}

class _UserDashboardState extends State<UserDashboard>
    with TickerProviderStateMixin, MarketingStateMixin, WidgetsBindingObserver {
  // =========================
  // ✅ Loading watchdog (UI only)
  // =========================
  DateTime? _homeLoadingSince;
  DateTime? _marketRequestsLoadingSince;
  DateTime? _mineLoadingSince;
  DateTime? _favLoadingSince;
  DateTime? _cartLoadingSince;
  DateTime? _offersLoadingSince;

  static const Duration _loadingWarnAfter = Duration(seconds: 12);

  bool _loadingTooLong(DateTime? since) {
    if (since == null) return false;
    return DateTime.now().difference(since) > _loadingWarnAfter;
  }

  // =========================
  // ✅ GPS (Nearest)
  // =========================
  double? _myLat;
  double? _myLng;

  // =========================
  // ثابتات/مراجع
  // =========================
  static const int homeFeedFetchLimit = 48;
  static const int homeFeedFetchLimitWeb = 24;
  static const int marketHomeRequestsFetchLimit = 40;
  static const int marketHomeRequestsFetchLimitWeb = 20;
  static const int minePropertiesFetchLimit = 200;
  static const int minePropertiesFetchLimitWeb = 80;
  static const int mapDiscoveryFetchLimit = 500;

  /// لون التمييز الحي من الثيم (إعدادات + الوضع الليلي).
  Color get _brandPrimary => Theme.of(context).colorScheme.primary;
  @override
  final _sb = Supabase.instance.client;
  final TextEditingController _homeSearchCtrl = TextEditingController();
  final TextEditingController _myPageSearchCtrl = TextEditingController();
  final TextEditingController _submissionsSearchCtrl = TextEditingController();

  /// حقل التبويب الظاهر فقط. كل تبويب يحتفظ بنصه ولا ينسخه إلى تبويب آخر.
  TextEditingController get _inlineSearchCtrl => switch (_tabIndex) {
        1 => _myPageSearchCtrl,
        2 => _submissionsSearchCtrl,
        _ => _homeSearchCtrl,
      };
  final ScrollController _filterChipsHScrollCtrl = ScrollController();

  /// تمرير فيد الرئيسية — يُثبَّت أعلى البطاقة الجديدة بعد النشر.
  final ScrollController _homeFeedScrollCtrl = ScrollController();

  /// يُربَط بقائمة المحتوى أثناء جولة التعريف لتمرير العجلة من فوق الخلفية المعتمة.
  final ScrollController _dashboardOnboardingBackdropScroll =
      ScrollController();

  /// مساحة عرض تحت شريط التطبيق وفوق الشريط السفلي: تكديس الصفحات هنا يبقي التبويبات ظاهرة.
  final GlobalKey<NavigatorState> _dashboardBodyNavKey =
      GlobalKey<NavigatorState>();

  late final NavigatorObserver _dashboardBodyNavObserver =
      _DashboardBodyNavObserver(
    onChange: () {
      if (!mounted) return;
      // بعد push/pop: حدّث عنوان الشريط من أعلى مسار الجسم.
      _syncNestedShellTitleFromNavigator();
    },
  );

  /// بعد اختيار المستخدم تبويباً: لا يخطفه إغلاق مسار قديم إلى الرئيسية.
  DateTime? _tabUserLockUntil;

  /// إن أُعيد بناء اللوحة أثناء الإغلاق، ابقَ على التبويب المفتوح لا الرئيسية.
  void _restorePinnedDashboardTab() {
    final held = DashboardReturnMemory.pinnedTab;
    final until = DashboardReturnMemory.pinUntil;
    if (held == null || until == null || !DateTime.now().isBefore(until)) {
      return;
    }
    if (held < 0 || held >= _kDashboardTabCount || _tabIndex == held) return;
    _tabIndex = held;
    _previousDashboardTabIndex = held;
    _webVisitedTabs.add(held);
  }

  void _applyReturnedDashboardTab(int saved) {
    if (!mounted || _userChoseDashboardTab) return;
    // ذاكرة المسار لا تنقل المستخدم إلى الرئيسية. الرئيسية اختيار صريح فقط.
    if (saved == 0 && _tabIndex != 0) return;
    if (DashboardReturnMemory.blocks(saved)) return;
    final lock = _tabUserLockUntil;
    if (lock != null && DateTime.now().isBefore(lock) && saved != _tabIndex) {
      return;
    }
    if (_tabIndex == saved) return;
    _suppressFeedReloadUntil = DateTime.now().add(const Duration(seconds: 2));
    _ss(() {
      _tabIndex = saved.clamp(0, _kDashboardTabCount - 1);
      _bottomNavTransientIndex = null;
      if (kIsWeb) _webVisitedTabs.add(_tabIndex);
    });
  }

  /// عناوين المسارات المضمّنة تحت التحية (إدارتي / إعدادات / …).
  final List<String?> _nestedTitleStack = <String?>[];

  /// أسماء مسارات الجسم المضمّن (لإخفاء X في تبويب إدارتي الرئيسي).
  final List<String> _nestedRouteNameStack = <String>[];

  Offset? _dashboardSwipeStart;
  bool _swipeBackEnabled = true;
  bool _edgeOnlySwipeBack = false;
  bool _keyboardBackEnabled = true;

  // =========================
  // Auth + reload guards
  // =========================
  StreamSubscription<AuthState>? _authSub;
  Timer? _orgJoinBadgeTimer;
  Timer? _greetingTimer;
  Timer? _permitLaneTimer;
  final Set<String> _ownerPermitForfeitRouted = <String>{};
  final Set<String> _permitForfeitLaneIds = <String>{};
  bool _forfeitPageHideHooked = false;
  int _orgPendingJoinCount = 0;
  RealtimeChannel? _workflowRtChannel;
  Timer? _workflowRtDebounce;
  RealtimeChannel? _homeFeedRealtimeChannel;
  Timer? _homeFeedRealtimeDebounce;
  bool _didInitialLoad = false;
  bool _shortsRouteOpen = false;
  int? _tabBeforeShorts;
  bool _dashboardMapRouteOpen = false;
  bool _resumeQuickBrowseHandled = false;
  bool _reloading = false;
  int _dashboardAccountEpoch = 0;
  bool _homeFeedIdentityReady = false;
  bool _homeCartVisibilityLoaded = false;
  bool _homeRequestTrackingLoaded = false;
  bool _homeHiddenPreferencesLoaded = false;
  String? _homeFeedIdentityError;
  String? _lastAuthUserId;
  int _plusComposerPhotographerRequestCount = 0;

  // =========================
  // Tabs + filters
  // =========================
  @override
  int _tabIndex = 0;

  int _previousDashboardTabIndex = 0;

  /// التبويب الذي كان مفتوحاً قبل زر + حتى الإغلاق يعيد المستخدم إليه.
  int? _tabBeforePlusComposer;

  /// 0 الرئيسية، 1 صفحتي، 2 طلباتي، 3 صفقاتي، 4 الدعم، 5 إدارتي.
  static const int _kDashboardTabCount = 6;

  /// مسارات صفقاتي المنفصلة. لا يُخلط وارد طلب مع وارد إعلان، ولا عرض طلب مع عرض إعلان.
  static const int dealPaneRequests = 0;
  static const int dealPaneListings = 1;
  static const int dealPaneCompleted = 2;
  static const int dealPaneExcluded = 3;
  static const int dealSideMine = 0;
  static const int dealSideSubmitted = 1;
  static const int dealAssetRequests = 0;
  static const int dealAssetListings = 1;

  /// أثناء طبقة مفتوحة: لا تُعد التبويب إذا اختار المستخدم تبويباً من الشريط.
  bool _userChoseDashboardTab = false;
  @override
  int _overlayNavDepth = 0;

  /// أماكن الفتح المتداخلة (خريطة ثم تفاصيل…) حتى كل X يعيد طبقته فقط.
  final List<_DashboardPlace> _dashboardPlaceStack = <_DashboardPlace>[];

  /// بعد الإغلاق: ارفض القفز إلى الرئيسية لبضع مئات من الملّي ثانية.
  int? _closeReturnTab;
  DateTime? _closeReturnUntil;
  _DashboardPlace? _closeReturnPlace;

  /// كتابة تبويب مقصودة (نشر، تبديل حساب، زر الرئيسية) لا يُعاد قفلها.
  bool _dashboardTabWriteAllowed = false;

  /// تمييز مؤقت لشريط التنقل أثناء شورتز (لا يُعاد للرئيسية بصرياً).
  int? _bottomNavTransientIndex;

  /// ويب: تبويبات زِيرت + قائمة أبناء ثابتة لـ [IndexedStack].
  /// عند تبديل التبويب فقط نُعيد نفس مثيلات الـ Widget فلا تُعاد بناء الرئيسية (تجمّد).
  /// عند تغيّر بيانات الفيد نُحدّث الأبناء فتظهر البطاقات (كاش قديم كان يُبقي الرئيسية فارغة).
  final Set<int> _webVisitedTabs = <int>{0};
  final Set<int> _webMaterializedTabs = <int>{};
  List<Widget>? _webTabChildren;
  int _webTabChildrenFeedSig = -1;
  int _webTabChildrenHubSig = -1;
  int _webTabChildrenCartSig = -1;
  int _webBuiltActiveTab = -1;

  /// آخر رسم للرئيسية كان فارغاً (هياكل). إن وصلت البطاقات بعدها نُعيد الرسم حتى وهي نفس التبويب.
  bool _homeSlotWasEmpty = true;
  String? _lastWebHomePaintSig;

  /// يُستخدم سابقاً لتشخيص «كتالوج ملكك فقط» — أُزيل مسار الإظهار الاحتياطي.
  final int _webSelfOwnedPoolLogLen = -1;

  /// تبويب «التعاقد» للمسوّق: 0 = تمت الموافقة، 1 = بانتظار التعاقد.
  int _marketerContractHubSegment = 0;

  /// تمييز بطاقة طلب في «صفحتي» بعد فتح إشعار (يُفرغ تلقائياً).
  String? _hubHighlightRequestId;

  /// مفاتيح بطاقات «صفحتي» لـ [Scrollable.ensureVisible] بعد إشعار FCM.
  final Map<String, GlobalKey> _hubRequestCardKeys = {};

  GlobalKey _hubCardKeyForRequest(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return GlobalKey();
    return _hubRequestCardKeys.putIfAbsent(id, GlobalKey.new);
  }

  void _scrollHubCardIntoView(String requestId, {int attempt = 0}) {
    final id = requestId.trim();
    if (id.isEmpty || !mounted) return;
    final box = _hubRequestCardKeys[id]?.currentContext;
    if (box != null) {
      Scrollable.ensureVisible(
        box,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOutCubic,
        alignment: 0.12,
      );
      return;
    }
    if (attempt > 14) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future<void>.delayed(
        Duration(milliseconds: 60 + attempt * 35),
        () => _scrollHubCardIntoView(id, attempt: attempt + 1),
      );
    });
  }

  void _setMarketerContractHubSegment(int v) {
    if (_marketerContractHubSegment == v) return;
    setState(() => _marketerContractHubSegment = v);
  }

  bool _showDashboardOnboarding = false;
  bool _commandPaletteOpen = false;
  bool _savedSearchesOpen = false;

  /// إعادة الجولة من الإعدادات فقط — بعدها يُعرض اختيار الألوان مرة.
  bool _offerAccentAfterTourReplay = false;
  final GlobalKey _tourHomeTargetKey =
      GlobalKey(debugLabel: 'tour-home-destination');
  final GlobalKey _tourMyAdsTargetKey =
      GlobalKey(debugLabel: 'tour-my-ads-destination');
  final GlobalKey _tourSubmissionsTargetKey =
      GlobalKey(debugLabel: 'tour-submissions-destination');
  final GlobalKey _tourQuickBrowseTargetKey =
      GlobalKey(debugLabel: 'tour-quick-browse-destination');
  final GlobalKey _tourQuickBrowseRailTargetKey =
      GlobalKey(debugLabel: 'tour-quick-browse-rail-icon');
  final GlobalKey _tourMyDeskTargetKey =
      GlobalKey(debugLabel: 'tour-my-desk-destination');
  final GlobalKey _tourDealsTargetKey =
      GlobalKey(debugLabel: 'tour-deals-destination');
  final GlobalKey _tourSupportTargetKey =
      GlobalKey(debugLabel: 'tour-support-destination');
  final GlobalKey _tourFiltersTargetKey =
      GlobalKey(debugLabel: 'tour-home-search-filters');
  final GlobalKey _tourSavedSearchTargetKey =
      GlobalKey(debugLabel: 'tour-saved-search');
  final GlobalKey _tourMapTargetKey =
      GlobalKey(debugLabel: 'tour-listings-map');
  final GlobalKey _tourAudienceTargetKey =
      GlobalKey(debugLabel: 'tour-live-audience');
  final GlobalKey _tourNotificationsTargetKey =
      GlobalKey(debugLabel: 'tour-communications');
  final GlobalKey _tourActionsTargetKey =
      GlobalKey(debugLabel: 'tour-more-options');
  String _searchQuery = '';
  String _submissionsSearchQuery = '';
  final _DashboardAdvDraftHolder _submissionsAdvanced =
      _DashboardAdvDraftHolder.fresh();

  /// يُفعَّل فقط عند انتقال المستخدم إلى تبويب، فيبدأ ذلك التبويب من أول زر.
  bool _arriveClean = false;
  int? _liveAdvancedTab;
  String _cityFilter = 'all';
  String _regionFilter = '';
  String _governorateFilter = '';
  String _districtFilter = '';
  bool _didApplyPreferredExploreCity = false;
  PropertyType? _typeFilter;

  /// بيع / إيجار (مجمّع) / مزاد / استثمار — يطابق [PropertyListingDisplay.matchesPurposeFilter].
  String? _purposeFilter;

  /// طلبات مدفوعة / ذات أولوية فقط (إطار ذهبي + أعلى القائمة).
  bool _paidPriorityOnlyFilter = false;

  /// `null` = الكل، `true` = مفروش فقط، `false` = غير مفروش (يشمل غير المحدد).
  bool? _furnishedFilter;
  double? _priceMinFilter;
  double? _priceMaxFilter;
  double? _areaMinFilter;
  double? _areaMaxFilter;
  @override
  final _DashboardAdvDraftHolder _myPageAdvancedFilters =
      _DashboardAdvDraftHolder(
    query: '',
    city: 'all',
    type: null,
    purpose: null,
    furnished: null,
    priceMin: '',
    priceMax: '',
    areaMin: '',
    areaMax: '',
    sort: 'latest',
    homeKind: HomeFeedKind.all,
    hidden: false,
  );
  HomeFeedKind _homeFeedKind = HomeFeedKind.all;
  String _sortBy = 'latest';
  Timer? _debounce;
  Timer? _advancedSearchDraftTimer;
  Timer? _appAudiencePollTimer;
  Timer? _presenceHeartbeatTimer;

  /// تقدير «متصل الآن» من الخادم (get_app_audience_stats.online_now).
  int? _appAudienceOnlineApprox;

  /// True while debounced search text is catching up to the applied query.
  bool _feedFilterBusy = false;
  bool _toolbarRefreshBusy = false;

  /// عنوان مختصر لصفحة الجسم الداخلي (إعدادات، اشتراكات، …) عند فتحها فوق جذر اللوحة.
  String? _nestedShellTitle;

  /// إظهار شريط اللوحة العلوي والسفلي أثناء التصفح باللمس.
  bool _bottomNavSlideVisible = true;
  bool _dashboardTouchScrollActive = false;
  Timer? _dashboardChromeRevealTimer;
  DateTime? _lastChromeToggleAt;

  /// للضيف: عرض رقم الإصدار في شريط الرئيسية.
  String _packageVersionLine = '';

  /// إعلانات/طلبات أخفاها المستخدم محلياً (تظهر عند تفعيل شريط «المخفية»).
  bool _homeShowHiddenOnly = false;
  Set<String> _hiddenPropertyIds = {};
  Set<String> _hiddenMarketRequestIds = {};
  Set<String> _hiddenCompletedDealPropertyIds = {};

  /// يمنع إعادة فلترة الرئيسية في كل `build` — يُحدَّث عند تغيّر المدخلات فقط.
  int _homeFeedDataEpoch = 0;

  /// يُجبر جسم التبويبات (داخل المسار الداخلي) على إعادة الرسم بعد أي setState.
  /// المسار لا يُعاد بناؤه من تلقاء نفسه، فكان تبديل التبويب الشرط الوحيد لظهور البطاقات.
  int _dashboardBodyEpoch = 0;
  int _shownDashboardFeedKey = -1;
  List<Property> _shownHomeItems = const [];
  List<MarketPropertyRequestRow> _shownHomeRequests = const [];
  List<HomeMixedFeedEntry> _shownMixed = const [];
  int _shownMySubmissionsCount = 0;
  int _shownSubmissionsKey = -1;
  int _shownHomePoolSize = 0;
  int _nestedDashboardFeedCacheBuiltKey = -1;
  int _nestedDashboardHomePropertyPoolSize = 0;
  List<Property> _nestedDashboardHomeItems = const [];
  List<MarketPropertyRequestRow> _nestedDashboardHomeRequests = const [];
  int? _nestedDashboardMixedHomeCount;
  int _nestedDashboardMySubmissionsCount = 0;
  Future<List<SupportTicketRow>>? _mySupportTicketsFuture;
  String _supportTicketCacheUserId = '';
  int _supportHubRefreshToken = 0;
  final Map<String, Future<int>> _propertyEditTicketCountFutures = {};
  List<HomeMixedFeedEntry> _nestedDashboardMixedEntries = const [];
  ({int server, int filtered, int shown}) _nestedDashboardPipelineL =
      (server: 0, filtered: 0, shown: 0);
  ({int server, int filtered, int shown}) _nestedDashboardPipelineR =
      (server: 0, filtered: 0, shown: 0);
  bool _nestedDashboardFeedCacheRebuildPending = false;

  /// يمنع تداخل استدعاءات مباشرة لـ [_runNestedDashboardFeedCacheRebuildAsync].
  bool _nestedDashboardFeedCacheRebuildRunning = false;
  bool _feedPaintScheduled = false;
  Timer? _feedCacheRebuildDebounce;

  bool _homeFeedPaintPending = false;
  final List<VoidCallback> _homeFeedPendingMutations = [];

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isArabic => widget.isAr;
  String get _lang => widget.lang;
  String get _uid => _sb.auth.currentUser?.id ?? '';

  bool _isCurrentDashboardAccount(String uid, int epoch) {
    return mounted && _uid == uid && _dashboardAccountEpoch == epoch;
  }

  void _tryReleaseHomeFeedIdentity(int accountEpoch) {
    if (!mounted || accountEpoch != _dashboardAccountEpoch) return;
    if (_isGuest) {
      _homeFeedIdentityReady = true;
      _homeFeedIdentityError = null;
      _ssHomeFeed(() {});
      return;
    }
    final ready = _accountRoleLoaded &&
        _homeCartVisibilityLoaded &&
        _homeRequestTrackingLoaded &&
        _homeHiddenPreferencesLoaded;
    _homeFeedIdentityReady = ready;
    if (ready) _homeFeedIdentityError = null;
    _ssHomeFeed(() {});
  }

  void _failHomeFeedIdentity(int accountEpoch) {
    if (!mounted ||
        accountEpoch != _dashboardAccountEpoch ||
        _homeFeedIdentityReady) {
      return;
    }
    _homeFeedIdentityError = _isArabic
        ? 'تعذّر التحقق من صفقات وفلاتر هذا الحساب.'
        : 'Could not verify this account’s deal and feed filters.';
    _ssHomeFeed(() {});
  }

  Future<void> _retryHomeFeedIdentity() async {
    final requestUid = _uid;
    final accountEpoch = _dashboardAccountEpoch;
    if (_isGuest || requestUid.isEmpty) return;
    _homeFeedIdentityError = null;
    _homeFeedIdentityReady = false;
    _homeCartVisibilityLoaded = false;
    _homeRequestTrackingLoaded = false;
    _homeHiddenPreferencesLoaded = false;
    _ss(() {});
    await Future.wait([
      _loadAccountRole(),
      _loadCart(force: true, silent: true),
      _loadMyMarketRequestOfferTracking(),
      _loadMarketHomeRequests(force: true, silent: true),
      _reloadHiddenFeedPreferences(),
      _maybeApplyPreferredExploreCity(),
    ]);
    if (!_isCurrentDashboardAccount(requestUid, accountEpoch)) return;
    _tryReleaseHomeFeedIdentity(accountEpoch);
  }

  @override
  bool get _isGuest {
    // مصدر الحقيقة: جلسة Supabase. prefs الضيف المتأخرة كانت تُصنّف المستخدم ضيفاً
    // رغم وجود uid → مسح الفيد + auth.reload skipped + إعادة إقلاع مزدوجة.
    final authUid = _sb.auth.currentUser?.id ?? '';
    if (authUid.isNotEmpty) return false;
    try {
      return context.read<AppSession>().isGuest;
    } catch (_) {
      return true;
    }
  }

  bool get _isNearestMode => _sortBy == 'nearest';

  bool get _myPageFilterScope => _tabIndex == 1;

  String get _activeInlineSearchQuery => switch (_tabIndex) {
        1 => _myPageAdvancedFilters.query,
        2 => _submissionsSearchQuery,
        _ => _searchQuery,
      };

  double? _parseFilterNumber(String raw) {
    final normalized = raw
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9')
        .replaceAll('۰', '0')
        .replaceAll('۱', '1')
        .replaceAll('۲', '2')
        .replaceAll('۳', '3')
        .replaceAll('۴', '4')
        .replaceAll('۵', '5')
        .replaceAll('۶', '6')
        .replaceAll('۷', '7')
        .replaceAll('۸', '8')
        .replaceAll('۹', '9')
        .replaceAll(',', '')
        .replaceAll('٬', '')
        .trim();
    if (normalized.isEmpty) return null;
    final v = double.tryParse(normalized);
    if (v == null || v <= 0) return null;
    return v;
  }

  bool get _hasActiveTopFilters => switch (_tabIndex) {
        1 => _myPageAdvancedFilters.hasActiveFind,
        2 => _submissionsAdvanced.hasActiveFind,
        _ => _searchQuery.trim().isNotEmpty ||
            (_cityFilter.trim().isNotEmpty && _cityFilter != 'all') ||
            _typeFilter != null ||
            _purposeFilter != null ||
            _furnishedFilter != null ||
            _priceMinFilter != null ||
            _priceMaxFilter != null ||
            _areaMinFilter != null ||
            _areaMaxFilter != null ||
            _regionFilter.trim().isNotEmpty ||
            _governorateFilter.trim().isNotEmpty ||
            _districtFilter.trim().isNotEmpty ||
            _sortBy != 'latest' ||
            _homeFeedKind != HomeFeedKind.all ||
            _paidPriorityOnlyFilter ||
            _homeShowHiddenOnly,
      };

  String? _shortUserFacingApiError(String? raw, {int maxLen = 260}) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    var line = t.split('\n').first.trim();
    if (line.length > maxLen) {
      line = '${line.substring(0, maxLen)}…';
    }
    return line;
  }

  /// نصوص دقيقة لسبب عدم ظهور بطاقات الرئيسية (إعلانات / طلبات سوق).
  List<Widget> _homeFeedEmptyDiagnosticBlocks({
    required bool showListings,
    required bool showRequests,
    required Color textColor,
  }) {
    final isAr = _isArabic;
    final pipeL = _nestedDashboardPipelineL;
    final pipeR = _nestedDashboardPipelineR;

    String listingsLine() {
      if (pipeL.server == 0) {
        return isAr
            ? 'الإعلانات: الخادم لم يُرجع أي صفوف للرئيسية بعد آخر تحديث ناجح (العدد 0). إن كنت تتوقع بيانات، راجع الجدول وسياسات RLS واستعلام الرئيسية في Supabase؛ وإلا فالمشكلة ليست من فلاتر التطبيق.'
            : 'Listings: the server returned 0 home-feed rows after the last successful refresh. If you expected data, check your table data, RLS policies, and the home-feed query in Supabase; otherwise this is not an in-app filter issue.';
      }
      if (pipeL.filtered == 0) {
        return isAr
            ? 'الإعلانات: وصل ${pipeL.server} سجلًا من الخادم، لكن 0 يظهر في بطاقات الرئيسية. تُعرض هناك الإعلانات بعد النشر/العرض العام فقط؛ فلاتر البحث/المدينة/النوع/الغرض/المفروش تنطبق أيضاً، وما قبل النشر يبقى في «صفحتي».'
            : 'Listings: ${pipeL.server} row(s) arrived, but 0 appear on Home cards. Home shows publicly published listings only; search/city/type/purpose/furnished filters still apply, and pre-publish pipeline stays under My Page.';
      }
      if (_homeShowHiddenOnly) {
        if (_hiddenPropertyIds.isEmpty) {
          return isAr
              ? 'الإعلانات: وضع «المخفية فقط» مفعّل وقائمة الإخفاء المحلية فارغة، لذلك لا توجد بطاقات.'
              : 'Listings: “Hidden only” is on, but your local hide list is empty, so there are no cards.';
        }
        if (pipeL.shown == 0) {
          return isAr
              ? 'الإعلانات: يوجد ${pipeL.filtered} إعلان يمرّ بالفلاتر، لكن لا أحد منه ضمن قائمة «إخفاء من الرئيسية» التي طلبت عرضها فقط.'
              : 'Listings: ${pipeL.filtered} item(s) match filters, but none are in your “hide from home” list while “Hidden only” is on.';
        }
        if (pipeL.shown > 0) {
          return isAr
              ? 'الإعلانات: وضع «المخفية فقط» — ${pipeL.shown} عنصرًا من قائمة الإخفاء يمرّ بالفلاتر.'
              : 'Listings: Hidden-only mode — ${pipeL.shown} hide-list item(s) match filters.';
        }
      }
      if (pipeL.shown == 0) {
        return isAr
            ? 'الإعلانات: ${pipeL.filtered} إعلان يطابق الفلاتر لكنه مُستبعد لأنه في قائمة «إخفاء من الرئيسية» المحلية (${_hiddenPropertyIds.length} معرّفًا).'
            : 'Listings: ${pipeL.filtered} item(s) match filters but are hidden locally from home (${_hiddenPropertyIds.length} id(s) on your hide list).';
      }
      return isAr
          ? 'الإعلانات: حالة غير متوقعة (يرجى التحديث).'
          : 'Listings: unexpected empty state (try refresh).';
    }

    String requestsLine() {
      if (pipeR.server == 0) {
        return isAr
            ? 'طلبات السوق: الخادم لم يُرجع أي طلب ضمن حالات الرئيسية بعد آخر تحديث (العدد 0). راجع الجدول والـ RLS والمهاجرات SQL إن لم يُنشأ الجدول بعد.'
            : 'Market requests: the server returned 0 home-feed request rows. Check table data/RLS/SQL migrations if the feature is new.';
      }
      if (pipeR.filtered == 0) {
        return isAr
            ? 'طلبات السوق: وصل ${pipeR.server} طلبًا من الخادم، لكن 0 يمرّ بفلاتر الرئيسية (بحث، مدينة، نوع، غرض) أو بحالة غير مناسبة للعرض العام.'
            : 'Market requests: ${pipeR.server} row(s) arrived, but 0 pass home filters (search, city, type, purpose) or public home status rules.';
      }
      if (_homeShowHiddenOnly) {
        if (_hiddenMarketRequestIds.isEmpty) {
          return isAr
              ? 'طلبات السوق: وضع «المخفية فقط» مفعّل وقائمة إخفاء الطلبات فارغة.'
              : 'Market requests: “Hidden only” is on, but your request hide list is empty.';
        }
        if (pipeR.shown == 0) {
          return isAr
              ? 'طلبات السوق: يوجد ${pipeR.filtered} طلب يمرّ بالفلاتر، لكن لا أحد منه ضمن قائمة إخفاء الطلبات التي طلبت عرضها فقط.'
              : 'Market requests: ${pipeR.filtered} match filters, but none are in your hidden-requests list while “Hidden only” is on.';
        }
        if (pipeR.shown > 0) {
          return isAr
              ? 'طلبات السوق: وضع «المخفية فقط» — ${pipeR.shown} طلبًا من قائمة الإخفاء يمرّ بالفلاتر.'
              : 'Market requests: Hidden-only — ${pipeR.shown} hide-list request(s) match filters.';
        }
      }
      if (pipeR.shown == 0) {
        return isAr
            ? 'طلبات السوق: ${pipeR.filtered} طلب يطابق الفلاتر لكنه مُستبعد لأنه في قائمة إخفاء الطلبات (${_hiddenMarketRequestIds.length} معرّفًا).'
            : 'Market requests: ${pipeR.filtered} match filters but are hidden locally (${_hiddenMarketRequestIds.length} id(s)).';
      }
      return isAr
          ? 'طلبات السوق: حالة غير متوقعة (يرجى التحديث).'
          : 'Market requests: unexpected empty state (try refresh).';
    }

    final blocks = <Widget>[];
    TextStyle style() => TextStyle(
          color: textColor,
          height: 1.42,
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
        );

    final cf = _cityFilter.trim();
    if (cf.isNotEmpty && cf != 'all') {
      final cityUi = _cityLabel(cf);
      blocks.add(
        Text(
          isAr
              ? 'تنبيه: فلتر المدينة مفعّل («$cityUi»). إن اخترت «مدينة الاستكشاف الافتراضية» من الإعدادات (منطقة/محافظة/مدينة أو خريطة)، تُطبَّق تلقائياً عند فتح الرئيسية وتُبقي فقط ما يطابق المدينة.'
              : 'Note: city filter is on (“$cityUi”). Settings → default explore city (region/governorate/city or map) applies automatically when Home opens and keeps only matching listings.',
          textAlign: TextAlign.center,
          style: style().copyWith(fontSize: 12.7, fontWeight: FontWeight.w800),
        ),
      );
      blocks.add(const SizedBox(height: 12));
    }
    final refLat = _myLat;
    final refLng = _myLng;
    if (_isNearestMode &&
        (refLat == null ||
            refLng == null ||
            !refLat.isFinite ||
            !refLng.isFinite)) {
      blocks.add(
        Text(
          isAr
              ? 'ترتيب «الأقرب» مفعّل دون نقطة مرجعية محفوظة (موقع من الخريطة في إعدادات الاستكشاف أو صلاحيات الموقع). حتى تتوفر الإحداثيات، الترتيب قد لا يعكس المسافة الفعلية.'
              : '“Nearest” sort is on without a saved anchor (pick on map under explore settings, or grant location). Until coordinates exist, ordering may not reflect real distance.',
          textAlign: TextAlign.center,
          style: style().copyWith(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      );
      blocks.add(const SizedBox(height: 12));
    }

    if (showListings) {
      blocks.add(
        Text(
          listingsLine(),
          textAlign: TextAlign.center,
          style: style(),
        ),
      );
    }
    if (showRequests) {
      if (blocks.isNotEmpty) {
        blocks.add(const SizedBox(height: 12));
      }
      blocks.add(
        Text(
          requestsLine(),
          textAlign: TextAlign.center,
          style: style(),
        ),
      );
    }
    return blocks;
  }

  ScrollController? _scrollControllerForOnboardingTab(int tabIndex) {
    if (!_showDashboardOnboarding || _tabIndex != tabIndex) return null;
    return _dashboardOnboardingBackdropScroll;
  }

  void _scrollHomeFeedToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller =
          _scrollControllerForOnboardingTab(0) ?? _homeFeedScrollCtrl;
      if (!controller.hasClients) return;
      unawaited(controller.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      ));
    });
  }

  void _onOnboardingBackdropPointerScroll(double dy) {
    final c = _dashboardOnboardingBackdropScroll;
    if (!c.hasClients) return;
    final p = c.position;
    final next = (p.pixels + dy).clamp(0.0, p.maxScrollExtent).toDouble();
    c.jumpTo(next);
  }

  // =========================
  // Internet Guard wrapper
  // =========================
  Future<T?> _net<T>(
    Future<T> Function() action, {
    bool showDialog = true,
    Duration timeout = const Duration(seconds: 15),
    String tag = 'NET',
  }) async {
    final session = context.read<AppSession>();
    final sw = Stopwatch()..start();
    final effectiveTimeout = kIsWeb ? const Duration(seconds: 45) : timeout;

    try {
      final fut = session.runNetworkGuarded<T>(
        context: context,
        isAr: _isArabic,
        showDialogOnNoInternet: showDialog,
        action: action,
      );

      final res = await fut.timeout(effectiveTimeout);

      if (kDebugMode) {
        print(
          '[DBG][NET][$tag] ok ${sw.elapsedMilliseconds}ms null=${res == null}',
        );
      }
      return res;
    } on TimeoutException catch (e) {
      if (kDebugMode) {
        print('[DBG][NET][$tag] TIMEOUT ${sw.elapsedMilliseconds}ms $e');
      }
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        print('[DBG][NET][$tag] ERR ${sw.elapsedMilliseconds}ms $e');
      }
      rethrow;
    }
  }

  // =========================
  // Shared helpers
  // =========================
  double _op(num v) {
    final d = v.toDouble();
    if (d <= 1.0) return d.clamp(0.0, 1.0);
    return (d / 255.0).clamp(0.0, 1.0);
  }

  void _ss(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  @override
  void setState(VoidCallback fn) {
    final tabBefore = _tabIndex;
    final paneBefore = _cartPaneIndex;
    final sideBefore = _dealSide;
    final assetBefore = _dealAsset;
    final dealsTypeBefore = _dealsTypeFilter;
    final dealsSortBefore = _dealsSortFilter;
    super.setState(() {
      fn();
      _holdDashboardTabAgainstStrayHome();
      final tabChanged = _tabIndex != tabBefore;
      if (!tabChanged &&
          _overlayNavDepth == 0 &&
          !_holdTabPaint &&
          (_cartPaneIndex != paneBefore ||
              _dealSide != sideBefore ||
              _dealAsset != assetBefore ||
              _dealsTypeFilter != dealsTypeBefore ||
              _dealsSortFilter != dealsSortBefore)) {
        _quietPaint++;
      }
      // إغلاق صفحة لا يُعد وصولاً لتبويب جديد: لا مسح فلاتر ولا قفز لأول تبويب فرعي.
      if (_arriveClean && tabChanged) {
        _arriveClean = false;
        _resetFindForArrivingTab(_tabIndex);
      } else if (_arriveClean) {
        // لا يُترك العلم معلّقاً فيلتقطه إغلاق لاحق ويمسح البحث ويحدّث البطاقات.
        _arriveClean = false;
      }
      // إعادة بناء جسم اللوحة فقط عند تبديل التبويب. كل setState كان
      // يعيد رسم البطاقات فيتجمد الشريط حتى ينتهي التحديث.
      if (tabChanged) _dashboardBodyEpoch++;
    });
  }

  /// التبويب الذي يُفتح يبدأ بلا بحث أو فلتر أو فرز من التبويب السابق.
  void _resetFindForArrivingTab(int tab) {
    _debounce?.cancel();
    _feedFilterBusy = false;
    switch (tab) {
      case 0:
        _homeSearchCtrl.clear();
        _searchQuery = '';
        _cityFilter = 'all';
        _typeFilter = null;
        _purposeFilter = null;
        _furnishedFilter = null;
        _paidPriorityOnlyFilter = false;
        _priceMinFilter = null;
        _priceMaxFilter = null;
        _areaMinFilter = null;
        _areaMaxFilter = null;
        _regionFilter = '';
        _governorateFilter = '';
        _districtFilter = '';
        _homeFeedKind = HomeFeedKind.all;
        _sortBy = 'latest';
        _homeShowHiddenOnly = false;
        _markDashboardFeedDirty();
        break;
      case 1:
        _myPageAdvancedFilters.resetAll();
        _myPageSearchCtrl.clear();
        _marketerPhotographyMarketFilter = 'all';
        break;
      case 2:
        _submissionsSearchCtrl.clear();
        _submissionsSearchQuery = '';
        _submissionsAdvanced.resetAll();
        break;
      case 3:
        _dealsSortFilter = 'newest';
        _dealsTypeFilter = 'all';
        _incomingDealSortNewest = true;
        _dealsOngoingStatusFilter = 'all';
        _dealsExclusionRoleFilter = 'all';
        _cartPaneIndex = dealPaneListings;
        _dealSide = dealSideMine;
        _dealAsset = dealAssetListings;
        break;
    }
  }

  void _releaseDashboardReturnLock() {
    _closeReturnTab = null;
    _closeReturnUntil = null;
    _closeReturnPlace = null;
  }

  void _armCloseReturn(_DashboardPlace place) {
    _closeReturnPlace = place;
    _closeReturnTab = place.tab;
    // يبقى حتى يختار المستخدم تبويباً بنفسه. المهلة القصيرة كانت تنتهي
    // فيُكمل رجوع المتصفح القفز إلى الرئيسية وتحديث بطاقاتها.
    _closeReturnUntil = DateTime.now().add(const Duration(days: 30));
  }

  /// إغلاق الصفحة لا ينقل المستخدم إلى الرئيسية، واختياره الصريح يُحترم.
  void _holdDashboardTabAgainstStrayHome() {
    if (_userChoseDashboardTab || _dashboardTabWriteAllowed) {
      _dashboardTabWriteAllowed = false;
      _releaseDashboardReturnLock();
      DashboardReturnMemory.clearPin();
      return;
    }
    final pin = DashboardReturnMemory.pinnedTab;
    final pinUntil = DashboardReturnMemory.pinUntil;
    final pinLive =
        pin != null && pinUntil != null && DateTime.now().isBefore(pinUntil);
    if (_overlayNavDepth > 0 && pinLive && _tabIndex != pin) {
      _tabIndex = pin;
      return;
    }
    final locked = _closeReturnTab;
    final until = _closeReturnUntil;
    if (locked == null || until == null || !DateTime.now().isBefore(until)) {
      return;
    }
    if (locked != 0 && _tabIndex == 0) {
      _tabIndex = locked;
    }
  }

  void _goDashboardHome() {
    _dashboardTabWriteAllowed = true;
    _userChoseDashboardTab = true;
    _ss(() {
      _arriveClean = _tabIndex != 0;
      _tabIndex = 0;
      _bottomNavTransientIndex = null;
      _webVisitedTabs.add(0);
    });
    _userChoseDashboardTab = false;
  }

  DateTime? _suppressFeedReloadUntil;

  /// أثناء إغلاق صفحة: أبقِ بطاقات التبويب كما هي. التحديث يُكمَل في الخلفية.
  bool _holdTabPaint = false;
  bool _homeSlotStale = false;
  bool _cartSlotStale = false;
  final Set<int> _hubSlotStale = <int>{};
  int _returnBreathSerial = 0;
  int _quietPaint = 0;
  bool _quietPaintDeferred = false;

  /// يعيد رسم البطاقات الظاهرة دون هيكل تحميل، ويتجاهل ذلك أثناء صفحة مفتوحة.
  void _requestQuietPaint() {
    if (!mounted) return;
    if (_overlayNavDepth > 0 || _holdTabPaint) {
      if (_homeSlotWasEmpty) _quietPaintDeferred = true;
      return;
    }
    _quietPaint++;
  }

  void _flushDeferredQuietPaint() {
    if (!mounted ||
        !_quietPaintDeferred ||
        _holdTabPaint ||
        _overlayNavDepth > 0) {
      return;
    }
    _quietPaintDeferred = false;
    _quietPaint++;
    _ss(() {});
  }

  Future<T?> _keepCurrentTab<T>(Future<T?> Function() action) async {
    final place = _captureDashboardPlace();
    if (_overlayNavDepth == 0) {
      DashboardReturnMemory.pin(place.tab);
    } else {
      DashboardReturnMemory.extendPin(place.tab);
    }
    _dashboardPlaceStack.add(place);
    _overlayNavDepth++;
    try {
      return await action();
    } finally {
      _overlayNavDepth--;
      if (_dashboardPlaceStack.isNotEmpty) {
        _dashboardPlaceStack.removeLast();
      }
      _suppressFeedReloadUntil = DateTime.now().add(const Duration(seconds: 2));
      final userMoved = _userChoseDashboardTab;
      if (_overlayNavDepth <= 0) {
        _holdTabPaint = true;
        _returnBreathSerial++;
        Future<void>.delayed(const Duration(milliseconds: 420), () {
          if (!mounted) return;
          _holdTabPaint = false;
          _flushDeferredQuietPaint();
        });
      }
      final tabBeforeReturn = _tabIndex;
      final transientBeforeReturn = _bottomNavTransientIndex;
      if (mounted) {
        if (userMoved) {
          if (_overlayNavDepth <= 0) {
            _userChoseDashboardTab = false;
          }
        } else {
          _restoreDashboardPlace(place);
        }
        if (_overlayNavDepth <= 0 && _bottomNavTransientIndex != null) {
          _ss(() => _bottomNavTransientIndex = null);
        }
      }
      if (_overlayNavDepth <= 0 &&
          mounted &&
          _tabIndex == tabBeforeReturn &&
          _bottomNavTransientIndex == transientBeforeReturn) {
        _ss(() {});
      }
      if (_overlayNavDepth <= 0 && mounted && !userMoved) {
        _armCloseReturn(place);
        _schedulePlaceReapply(place);
      }
    }
  }

  _DashboardPlace _captureDashboardPlace() {
    return _DashboardPlace(
      tab: _tabIndex,
      role: _myPageRoleTabsCtrl?.index,
      owner: _ownerTabsCtrl?.index,
      marketer: _marketerTabsCtrl?.index,
    );
  }

  DashboardReturnPlace _dashboardReturnPlace() {
    final place = _captureDashboardPlace();
    return DashboardReturnPlace(
      tab: place.tab,
      role: place.role,
      owner: place.owner,
      marketer: place.marketer,
    );
  }

  /// إغلاق أي صفحة يُبقي التبويب الرئيسي إن انحرف، ولا يمس تبويبات صفحتي
  /// ولا يعيد تحميل البطاقات. التبويب الفرعي والتمرير يبقيان كما تركهما المستخدم.
  void _applyReturnedDashboardPlace(DashboardReturnPlace place) {
    if (!mounted || _userChoseDashboardTab) return;
    if (place.tab == 0 && _tabIndex != 0) return;
    if (_tabIndex == place.tab && _bottomNavTransientIndex == null) return;
    _ss(() {
      _tabIndex = place.tab.clamp(0, _kDashboardTabCount - 1);
      _bottomNavTransientIndex = null;
      _webVisitedTabs.add(_tabIndex);
    });
  }

  void _restoreDashboardPlace(_DashboardPlace place) {
    if (_userChoseDashboardTab) return;
    if (_tabIndex == place.tab && _bottomNavTransientIndex == null) return;
    _ss(() {
      _tabIndex = place.tab.clamp(0, _kDashboardTabCount - 1);
      _bottomNavTransientIndex = null;
      _webVisitedTabs.add(_tabIndex);
    });
  }

  void _jumpTabController(TabController? controller, int? index) {
    if (controller == null || index == null) return;
    if (index < 0 || index >= controller.length) return;
    if (controller.index == index) return;
    controller.index = index;
  }

  void _schedulePlaceReapply(_DashboardPlace place) {
    void apply() {
      if (!mounted || _overlayNavDepth > 0) return;
      if (_userChoseDashboardTab || _dashboardTabWriteAllowed) return;
      final until = _closeReturnUntil;
      if (until == null || !DateTime.now().isBefore(until)) return;
      if (_tabIndex == 0 && place.tab != 0) {
        _ss(() {
          _tabIndex = place.tab.clamp(0, _kDashboardTabCount - 1);
          _bottomNavTransientIndex = null;
          _webVisitedTabs.add(_tabIndex);
        });
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    Future<void>.delayed(const Duration(milliseconds: 280), apply);
  }

  Future<T?> _pushRootOverlay<T extends Object?>(Route<T> route) {
    return _keepCurrentTab(
      () => Navigator.of(context, rootNavigator: true).push<T>(route),
    );
  }

  void _jumpMyPageHubTabs({int? ownerTabIndex, int? marketerTabIndex}) {
    if (ownerTabIndex != null) {
      final c = _ownerTabsCtrl;
      if (c != null && ownerTabIndex >= 0 && ownerTabIndex < c.length) {
        c.animateTo(ownerTabIndex);
      }
    }
    if (marketerTabIndex != null) {
      final c = _marketerTabsCtrl;
      if (c != null && marketerTabIndex >= 0 && marketerTabIndex < c.length) {
        c.animateTo(marketerTabIndex);
      }
    }
  }

  void _markDashboardFeedDirty() {
    _nestedDashboardFeedCacheBuiltKey = -1;
    // نفس العدد مع محتوى جديد (تحديث) يجب أن يعيد الفلترة رغم ثبات الطول.
    _shownDashboardFeedKey = -1;
    _shownSubmissionsKey = -1;
  }

  void _flushHomeFeedMutations() {
    if (!mounted) return;
    _homeFeedPaintPending = false;
    final pending = List<VoidCallback>.from(_homeFeedPendingMutations);
    _homeFeedPendingMutations.clear();
    if (pending.isEmpty) return;
    _nestedDashboardFeedCacheBuiltKey = -1;
    _shownDashboardFeedKey = -1;
    _shownSubmissionsKey = -1;
    _requestQuietPaint();
    setState(() {
      for (final mutate in pending) {
        mutate();
      }
    });
  }

  /// على الويب: طبّق طابور الرئيسية فوراً (بعد الجلب) حتى لا يبقى `_all` فارغاً
  /// بينما التشخيص والفيد يعملان على بيانات قديمة → بانر «الفلاتر تخفي النتائج».
  void _flushHomeFeedMutationsSync() {
    if (!kIsWeb || _homeFeedPendingMutations.isEmpty) return;
    _flushHomeFeedMutations();
  }

  /// على الويب: دمج تحديثات الرئيسية المتتالية في إطار واحد.
  void _ssHomeFeed(VoidCallback fn) {
    if (!mounted) return;
    // كل المنصات: الرسم بعد إطار النقرة حتى تُفتح قائمة النقاط أثناء تحديث البطاقات.
    _homeFeedPendingMutations.add(fn);
    if (!_homeFeedPaintPending) {
      _homeFeedPaintPending = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _flushHomeFeedMutations();
      });
    }
  }

  /// بعد إتمام/إلغاء صفقة: أعد رسم الرئيسية و«صفقاتي» فوراً (ويب IndexedStack كان يُبقي التبويب قديماً).
  void _bumpDealFeedSurfaces({bool openCart = false}) {
    _homeFeedDataEpoch++;
    _nestedDashboardFeedCacheBuiltKey = -1;
    if (kIsWeb) {
      _webTabChildrenFeedSig = -1;
      _webTabChildrenHubSig = -1;
      _webTabChildrenCartSig = -1;
      _webVisitedTabs.add(3);
      _webMaterializedTabs.remove(3);
      _webMaterializedTabs.remove(0);
    }
    if (openCart && _showBottomNavCart) {
      _tabIndex = 3;
    }
  }

  void _applyLocalListingDealToCart(Property p, {double? basePrice}) {
    final pid = p.id.trim();
    if (pid.isEmpty) return;
    final now = DateTime.now().toUtc();
    final row = <String, dynamic>{
      'id': 'local-$pid',
      'property_id': pid,
      'user_id': _uid,
      'status': 'pending',
      'created_at': now.toIso8601String(),
      'expires_at': now.add(const Duration(hours: 72)).toIso8601String(),
      'base_price': basePrice ?? p.price,
      'platform_fee_amount': 0,
      'extra_fee_amount': 0,
      'total_amount': 0,
    };
    _cart = [
      row,
      ..._cart.where((r) => (r['property_id'] ?? '').toString().trim() != pid),
    ];
    _cartPropertyById = {..._cartPropertyById, pid: p};
    _propertyCache[pid] = p;
    _cartCount = _cart.length;
    _loadingCart = false;
    _errorCart = null;
  }

  void _applyLocalMarketRequestDealToCart(
    MarketPropertyRequestRow row, {
    String message = '',
    double? price,
  }) {
    final rid = row.id.trim();
    if (rid.isEmpty) return;
    _marketRequestIdsWithMyPendingOffer = {
      ..._marketRequestIdsWithMyPendingOffer,
      rid,
    };
    final offer = <String, dynamic>{
      'id': 'local-$rid',
      'market_request_id': rid,
      'status': 'submitted',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'message': message,
      if (price != null) 'price_offer': price,
      '_request_title': row.title,
    };
    _myPendingMarketOffersForCart = [
      offer,
      ..._myPendingMarketOffersForCart.where(
        (m) => (m['market_request_id'] ?? '').toString().trim() != rid,
      ),
    ];
  }

  /// بعد نجاح الإتمام: البطاقة تغادر رئيسية هذا المستخدم فقط، وتظهر في «عروضي».
  /// مستخدم آخر لا يتأثر لأن الإخفاء مربوط بعرضه أو حجزه هو.
  void _commitDealCardOffHome({
    Property? listing,
    MarketPropertyRequestRow? request,
    String message = '',
    double? price,
    bool openCart = true,
  }) {
    if (listing != null) {
      final pid = listing.id.trim();
      if (pid.isNotEmpty) {
        _cancelledListingIdsAwaitingServer.remove(pid);
        _dealListingIdsAwaitingServer.add(pid);
      }
      _applyLocalListingDealToCart(listing, basePrice: price);
    }
    if (request != null) {
      final rid = request.id.trim();
      if (rid.isNotEmpty) {
        _withdrawnRequestIdsAwaitingServer.remove(rid);
        _dealRequestIdsAwaitingServer.add(rid);
      }
      _applyLocalMarketRequestDealToCart(
        request,
        message: message,
        price: price,
      );
    }
    _markDashboardFeedDirty();
    _bumpDealFeedSurfaces(openCart: openCart && _showBottomNavCart);
    if (openCart && _showBottomNavCart) {
      _dashboardTabWriteAllowed = true;
      _cartPaneIndex = listing != null ? dealPaneListings : dealPaneRequests;
      _dealSide = dealSideSubmitted;
      _dealAsset = listing != null ? dealAssetListings : dealAssetRequests;
    }
    _requestQuietPaint();
  }

  /// بعد السحب: البطاقة تعود لرئيسية هذا المستخدم فوراً، ما لم تكن السحبة الثانية.
  void _commitDealCardBackToHome({
    String? requestId,
    String? propertyId,
    bool hideRequestFinally = false,
  }) {
    final rid = (requestId ?? '').trim();
    final pid = (propertyId ?? '').trim();
    if (rid.isNotEmpty) {
      _dealRequestIdsAwaitingServer.remove(rid);
      _withdrawnRequestIdsAwaitingServer.add(rid);
      _marketRequestIdsWithMyPendingOffer = {
        ..._marketRequestIdsWithMyPendingOffer,
      }..remove(rid);
      _myPendingMarketOffersForCart = _myPendingMarketOffersForCart
          .where((m) => (m['market_request_id'] ?? '').toString().trim() != rid)
          .toList();
      if (hideRequestFinally) {
        _marketRequestIdsHiddenAfterTwoWithdrawals = {
          ..._marketRequestIdsHiddenAfterTwoWithdrawals,
          rid,
        };
      } else {
        _marketRequestIdsHiddenAfterTwoWithdrawals = {
          ..._marketRequestIdsHiddenAfterTwoWithdrawals,
        }..remove(rid);
        _marketRequestIdsPreviouslyOffered = {
          ..._marketRequestIdsPreviouslyOffered,
          rid,
        };
        _hiddenMarketRequestIds = {..._hiddenMarketRequestIds}..remove(rid);
      }
    }
    if (pid.isNotEmpty) {
      _dealListingIdsAwaitingServer.remove(pid);
      _cancelledListingIdsAwaitingServer.add(pid);
      _cart = _cart
          .where((r) => (r['property_id'] ?? '').toString().trim() != pid)
          .toList();
      _cartCount = _cart.length;
      _activeReservationByPropertyId.remove(pid);
    }
    _markDashboardFeedDirty();
    _bumpDealFeedSurfaces();
    _dashboardTabWriteAllowed = true;
    _tabIndex = 0;
    _requestQuietPaint();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    AppNotice.show(msg, error: isError, success: !isError);
  }

  // =========================
  // Nearest distance in KM
  // =========================
  double _distanceFor(Property p) {
    final lat = p.latitude;
    final lng = p.longitude;
    final myLat = _myLat;
    final myLng = _myLng;

    if (lat == null || lng == null || myLat == null || myLng == null) {
      return double.infinity;
    }

    return GeoHelper.distanceKm(
      lat1: myLat,
      lon1: myLng,
      lat2: lat,
      lon2: lng,
    );
  }

  // === DASH_HELPERS_BEGIN ===
  double? _toDouble(dynamic v) => NumberHelper.toDouble(v);

  double _toDouble0(dynamic v, [double fallback = 0.0]) =>
      NumberHelper.toDouble0(v, fallback);

  DateTime? _tryParseDt(dynamic v) => DateHelper.tryParse(v);

  String _fmtDateTime(DateTime dt) =>
      DateHelper.fmtCivilDateTime(dt.toLocal(), isAr: _isArabic);

  String _timeAgo(DateTime dt, [bool? isArabic]) {
    final ar = isArabic ?? _isArabic;
    return DateHelper.timeAgo(dt, isAr: ar);
  }

  String _fmtDealEnd(DateTime dt) =>
      DateHelper.fmtCivilDateTime(dt.toLocal(), isAr: _isArabic);

  List<String> _myDealKeysChronological() {
    final rows = <(String, DateTime)>[];
    void add(String id, dynamic created) {
      final k = id.trim();
      if (k.isEmpty) return;
      rows.add(
          (k, _tryParseDt(created) ?? DateTime.fromMillisecondsSinceEpoch(0)));
    }

    for (final r in _cart) {
      add((r['id'] ?? '').toString(), r['created_at']);
    }
    for (final o in _myPendingMarketOffersForCart) {
      add((o['id'] ?? '').toString(), o['created_at']);
    }
    for (final o in _visibleArchivedMarketOffersForCart) {
      add((o['id'] ?? '').toString(), o['created_at']);
    }
    for (final r in _completedCart) {
      add((r['id'] ?? '').toString(), r['created_at']);
    }
    rows.sort((a, b) {
      final c = a.$2.compareTo(b.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    final seen = <String>{};
    final out = <String>[];
    for (final r in rows) {
      if (seen.add(r.$1)) out.add(r.$1);
    }
    return out;
  }

  int _myDealOrdinal(String id) {
    final keys = _myDealKeysChronological();
    final i = keys.indexOf(id.trim());
    return i < 0 ? keys.length + 1 : i + 1;
  }

  Widget _smartDealInvoice(Property? p, {double fallbackBase = 0}) {
    final entered = (p != null && p.price > 0) ? p.price : fallbackBase;
    final kind = (p?.marketingCommissionKind ?? 'none').trim().toLowerCase();
    final commissionAmt = p?.marketingCommissionTotal ?? 0;
    final showCommission =
        commissionAmt > 0.009 && (kind == 'percent' || kind == 'fixed');
    final inv = ListingInvoiceModel(
      enteredPrice: entered,
      priceIncludesVat: p?.priceIncludesVat ?? false,
      vatRate: (p?.priceIncludesVat == true) ? (p?.vatRate ?? 0) : 0,
      commissionKind: showCommission ? kind : 'none',
      commissionRate: p?.marketingCommissionRate ?? 0,
      commissionAmount: p?.marketingCommissionAmount ?? 0,
      currencyCode: ((p?.currency ?? 'SAR').trim().isEmpty)
          ? 'SAR'
          : (p?.currency ?? 'SAR').trim(),
    );
    return ListingPricingBreakdown(
      invoice: inv,
      isAr: _isArabic,
      showTitle: false,
    );
  }

  bool _dealOfferAllowsMessaging(String? status) =>
      DealMessagingGate.offerApprovedByOwner(status);

  bool _dealReservationAllowsMessaging(String? status) =>
      DealMessagingGate.reservationApprovedByOwner(status);

  bool _propertyHasAcceptedBuyer(String propertyId) {
    final pid = propertyId.trim();
    if (pid.isEmpty) return false;
    for (final o in _offers) {
      if ((o['property_id'] ?? '').toString().trim() != pid) continue;
      if (_dealReservationAllowsMessaging((o['status'] ?? '').toString())) {
        return true;
      }
    }
    return false;
  }

  Widget _dealJourneyStrip({required bool chattingHint}) {
    final cs = Theme.of(context).colorScheme;
    final steps = _isArabic
        ? const ['صفقة مفتوحة', 'تواصل', 'إتمام']
        : const ['Open deal', 'Chat', 'Complete'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  color: cs.primary.withValues(alpha: i == 2 ? 0.18 : 0.45),
                ),
              ),
            Column(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == 0 || (i == 1 && chattingHint)
                        ? cs.primary
                        : cs.outlineVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  steps[i],
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
  // === DASH_HELPERS_END ===

  // =========================
  // Chat Context
  // =========================
  String? _chatPropertyId;
  String? _chatReservationId;
  String? _chatTitle;
  String _chatMode = 'property';

  String _savedDealChatDraft({
    required String note,
    required bool request,
    String title = '',
  }) {
    final written = note.trim();
    if (written.isNotEmpty) return written;
    final subject = title.trim();
    if (_isArabic) {
      final about = request
          ? (subject.isEmpty ? 'الطلب العقاري' : 'الطلب العقاري «$subject»')
          : (subject.isEmpty
              ? 'الإعلان العقاري'
              : 'الإعلان العقاري «$subject»');
      return 'السلام عليكم، بخصوص $about. أرغب بمتابعة إتمام الصفقة معكم من هذه المحادثة. يمكن إرسال هذه الرسالة كما هي أو تعديلها ثم إرسالها.';
    }
    final about = request
        ? (subject.isEmpty
            ? 'the property request'
            : 'the property request “$subject”')
        : (subject.isEmpty ? 'the listing' : 'the listing “$subject”');
    return 'Hello — about $about. I would like to continue this deal in this chat. You can send this message as it is, or edit it and then send.';
  }

  void _openChat({
    required String mode,
    String? propertyId,
    String? reservationId,
    String? title,
    String? marketRequestId,
    ConversationKind? kind,
    String? counterpartyId,
    String? initialDraft,
    bool seedComposerOnly = false,
  }) {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }

    setState(() {
      _chatMode = mode;
      _chatPropertyId = propertyId;
      _chatReservationId = reservationId;
      _chatTitle = title;
      _dashboardChromeRevealTimer?.cancel();
      _dashboardTouchScrollActive = false;
      _bottomNavSlideVisible = true;
    });
    final isRequest = mode == 'market_request' ||
        kind == ConversationKind.marketRequest ||
        (marketRequestId ?? '').trim().isNotEmpty;
    final isListing = !isRequest &&
        (mode == 'property' ||
            kind == ConversationKind.property ||
            (propertyId ?? '').trim().isNotEmpty ||
            (reservationId ?? '').trim().isNotEmpty);
    if (isRequest || isListing) {
      ChatInboxLaunch.arm(
        isRequest ? ChatInboxLane.request : ChatInboxLane.listing,
      );
    }
    unawaited(
      _keepCurrentTab(
        () => ChatNavigation.push(
          context,
          isAr: _isArabic,
          propertyId: propertyId,
          reservationId: reservationId,
          title: title,
          marketRequestId: marketRequestId,
          kind: kind,
          counterpartyId: counterpartyId,
          initialDraftMessage: initialDraft,
          seedComposerOnly: seedComposerOnly,
        ),
      ),
    );
  }

  void _showLoginDialog() {
    if (_isGuest) {
      unawaited(_showGuestAuthRequiredFromSheet());
      return;
    }
    showAppDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(
            l10n.loginRequiredDialogTitle,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          content: Text(l10n.loginRequiredDialogMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.laterLabel),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _navigateToLogin();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
              ),
              child: Text(l10n.userSignIn),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showGuestAuthRequiredFromSheet() async {
    final res = await showGuestAuthRequiredSheet(
      context: context,
      isAr: _isArabic,
    );
    if (!mounted || res == null) return;
    if (res == GuestAuthRequiredResult.login) {
      _navigateToLogin();
    } else {
      await Navigator.of(context, rootNavigator: true).pushNamed('/register');
    }
  }

  void _navigateToLogin() {
    Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
      '/login',
      (route) => false,
    );
  }

  // =========================
  // Notifications
  // =========================
  final List<Map<String, dynamic>> _notifications = [];
  bool _loadingNotifications = false;

  void _showNotification(
    String title,
    String message, {
    bool isError = false,
    bool playSound = false,
  }) {
    if (playSound) {
      playInAppNotificationChime();
    }
    if (!mounted) return;
    AppNotice.show(
      message,
      title: title,
      error: isError,
      success: !isError,
    );
  }

  void _openNotificationsPage() {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    AppHaptics.selection();
    unawaited(
      _keepCurrentTab(
        () => CommunicationHubNavigation.push(
          context,
          lang: widget.lang,
          isAr: _isArabic,
        ),
      ).then((_) {
        if (mounted) unawaited(_loadNotifications());
      }),
    );
  }

  Future<void> _openFavoritesFromAppBar() async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    await _loadFavoritesList(force: true);
    if (!mounted) return;
    final favItems = filterListDashboard(
      _favoritesList,
      excludePropertiesInCart: true,
    );
    await _pushBody<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/dashboard/favorites'),
        builder: (routeCtx) {
          final loc = AppLocalizations.of(routeCtx)!;
          return Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              leading: AppPageCloseButton(
                isArabic: _isArabic,
                onPressed: _popDashboardBodyRoute,
              ),
              title: Text(loc.navFavorites),
            ),
            body: Builder(
              builder: (inner) {
                final host =
                    inner.findAncestorStateOfType<_UserDashboardState>();
                if (host == null) return const SizedBox.shrink();
                return host._buildFavoritesBody(favItems);
              },
            ),
          );
        },
      ),
    );
  }

  int _ownerSubTabFromStatus(String status) {
    return ListingWorkflowMapper.ownerSubTabIndex(status);
  }

  int _marketerSubTabFromStatus(String status) {
    return ListingWorkflowMapper.marketerSubTabIndex(status);
  }

  /// إشعارات كُتبت عندما كان للمسوّق 7 تبويبات (مخطط 4) تُفتح على الفهرس الجديد.
  int _remapLegacyMarketerHubTab(int idx, String schema) {
    final v = int.tryParse(schema.trim()) ?? 4;
    if (v >= 5) return idx;
    return switch (idx) {
      0 => 0,
      1 => 1,
      2 || 3 || 4 => 2,
      5 => 3,
      _ => 4,
    };
  }

  String _pickNotifValue(
    Map<String, dynamic> notif,
    List<String> keys,
  ) {
    for (final k in keys) {
      final v = (notif[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  Map<String, dynamic> _notifDataMap(Map<String, dynamic> notif) {
    final raw = notif['data'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return <String, dynamic>{};
  }

  Future<void> _markInAppNotifReadAndRefresh(Map<String, dynamic> notif) async {
    final id = (notif['id'] ?? '').toString().trim();
    if (id.isNotEmpty) {
      try {
        await MarketingFlowService(_sb).markNotificationRead(id);
      } catch (_) {}
    }
    if (mounted) {
      unawaited(_loadNotifications());
    }
  }

  List<SavedSearchMatchItem> _visibleSavedSearchMatches() {
    final out = <SavedSearchMatchItem>[];
    for (final row in _notifications) {
      final type = (row['type'] ?? '').toString().toLowerCase();
      if (type != 'saved_search_match') continue;
      final data = _notifDataMap(row);
      if (data['archived'] == true) continue;
      final title = (row['title'] ?? data['title_ar'] ?? '').toString().trim();
      out.add(
        SavedSearchMatchItem(
          notificationId: (row['id'] ?? '').toString(),
          title: title.isEmpty
              ? (_isArabic ? 'نتيجة مطابقة' : 'Matching result')
              : title,
          propertyId: (data['property_id'] ?? data['preview_property_id'] ?? '')
              .toString(),
          requestId: (data['market_request_id'] ?? '').toString(),
          savedSearchId: (data['saved_search_id'] ?? '').toString(),
        ),
      );
    }
    return out;
  }

  int get _savedSearchUnreadCount {
    var n = 0;
    for (final row in _notifications) {
      if ((row['type'] ?? '').toString().toLowerCase() !=
          'saved_search_match') {
        continue;
      }
      if (row['is_read'] == true) continue;
      if (_notifDataMap(row)['archived'] == true) continue;
      n++;
    }
    return n;
  }

  Future<void> _openSavedSearchesPopover() async {
    if (_isGuest || !mounted || _savedSearchesOpen) return;
    if (_tabIndex != 0) {
      _ss(() {
        _dashboardTabWriteAllowed = true;
        _tabIndex = 0;
        _bottomNavTransientIndex = null;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final ctx = _tourSavedSearchTargetKey.currentContext;
    if (ctx == null) return;
    final matches = _visibleSavedSearchMatches();
    final unreadIds = <String>[
      for (final row in _notifications)
        if ((row['type'] ?? '').toString().toLowerCase() ==
                'saved_search_match' &&
            row['is_read'] != true)
          (row['id'] ?? '').toString(),
    ].where((id) => id.isNotEmpty).toList();
    try {
      await showSavedSearchesSheet(
        ctx,
        arabic: _isArabic,
        matches: matches,
        onOpened: () async {
          if (mounted) {
            _ss(() {
              _savedSearchesOpen = true;
              for (final row in _notifications) {
                if (unreadIds.contains((row['id'] ?? '').toString())) {
                  row['is_read'] = true;
                }
              }
            });
          }
          for (final id in unreadIds) {
            try {
              await MarketingFlowService(_sb).markNotificationRead(id);
            } catch (_) {}
          }
          if (mounted) unawaited(_loadNotifications());
        },
        onApply: (q) {
          _homeSearchCtrl.text = q;
          _setSearchQuery(q);
        },
        onOpenMatch: (item) async {
          if (item.requestId.trim().isNotEmpty) {
            await _openMarketRequestDetailById(item.requestId);
            return;
          }
          await _openPropertyFromNotification(item.propertyId);
        },
        onHideMatch: (item) async {
          try {
            await MarketingFlowService(_sb)
                .archiveInAppNotification(item.notificationId);
          } catch (_) {}
          if (mounted) unawaited(_loadNotifications());
        },
        onDeleteMatch: (item) async {
          try {
            await MarketingFlowService(_sb)
                .deleteInAppNotification(item.notificationId);
          } catch (_) {}
          if (mounted) unawaited(_loadNotifications());
        },
      );
    } finally {
      if (mounted) _ss(() => _savedSearchesOpen = false);
    }
  }

  Future<void> _onNotificationTap(Map<String, dynamic> notif) async {
    final data = _notifDataMap(notif);

    String from(List<String> keys) {
      for (final k in keys) {
        final dv = (data[k] ?? '').toString().trim();
        if (dv.isNotEmpty) return dv;
      }
      return _pickNotifValue(notif, keys);
    }

    final role = from([
      WorkflowNotificationKeys.role,
      WorkflowNotificationKeys.targetRole,
    ]).toLowerCase();
    final status = from([
      WorkflowNotificationKeys.status,
      WorkflowNotificationKeys.requestStatus,
      WorkflowNotificationKeys.stage,
    ]).toLowerCase();
    final mainTab = from([
      WorkflowNotificationKeys.mainTab,
      WorkflowNotificationKeys.tab,
      WorkflowNotificationKeys.section,
    ]).toLowerCase();
    final deepRoute = from([
      WorkflowNotificationKeys.deepRoute,
      'deep_route',
    ]).toLowerCase();
    final requestId = from([WorkflowNotificationKeys.requestId, 'request_id']);

    final notificationType = (notif['type'] ?? '').toString().toLowerCase();
    if (notificationType == 'saved_search_match' ||
        deepRoute == 'saved_searches') {
      await _markInAppNotifReadAndRefresh(notif);
      if (!mounted) return;
      await _openSavedSearchesPopover();
      return;
    }
    if (notificationType == 'support_ticket' || deepRoute == 'support') {
      await _markInAppNotifReadAndRefresh(notif);
      final ticketRef = from(['public_ref']);
      if (ticketRef.isNotEmpty) {
        unawaited(SupportTicketService(_sb).dismissTicketNotice(ticketRef));
      }
      if (!mounted) return;
      _supportHubRefreshToken++;
      await _openSupportHubOverlay();
      return;
    }
    if (deepRoute == InAppDeepRoutes.photographerHub ||
        const {
          InAppNotifTypes.photoShootRequested,
          InAppNotifTypes.photoShootAccepted,
          InAppNotifTypes.photoShootRejected,
          InAppNotifTypes.photoShootDelivered,
          InAppNotifTypes.photoShootApproved,
          InAppNotifTypes.photoShootRevisionRequested,
          InAppNotifTypes.photoShootMediaAuthorized,
          InAppNotifTypes.photoShootExpired,
          InAppNotifTypes.photoShootOfferReceived,
          InAppNotifTypes.photoShootOfferAccepted,
          InAppNotifTypes.photoShootOfferDeclined,
          InAppNotifTypes.photographerVerified,
          InAppNotifTypes.photographerRejected,
          InAppNotifTypes.photographerRated,
        }.contains(notificationType)) {
      final inferredRole = const {
        InAppNotifTypes.photoShootAccepted,
        InAppNotifTypes.photoShootRejected,
      }.contains(notificationType)
          ? 'requester'
          : 'photographer';
      final photographerMode =
          (data['photographer_mode'] ?? (role.isNotEmpty ? role : inferredRole))
              .toString()
              .trim()
              .toLowerCase();
      await _markInAppNotifReadAndRefresh(notif);
      if (!mounted) return;
      _myPageRoleKind = 2;
      _ss(() {
        _tabIndex = 1;
        _bottomNavTransientIndex = null;
      });
      _ensureMyPageRoleTabsCtrl();
      final roleIndex = _myPageRoleKinds.indexOf(2);
      final roleController = _myPageRoleTabsCtrl;
      if (roleIndex >= 0 && roleController != null) {
        roleController.animateTo(roleIndex);
      }
      PhotographerHubPage.openDeepLink({
        ...data,
        'photographer_mode': photographerMode,
        'shoot_request_id':
            requestId.isNotEmpty ? requestId : data['shoot_request_id'],
      });
      return;
    }

    if (deepRoute == 'market_request' && requestId.isNotEmpty) {
      setState(() => _tabIndex = mainTab == WorkflowMainSections.cart ? 3 : 2);
      await _markInAppNotifReadAndRefresh(notif);
      await _openMarketRequestDetailById(requestId);
      return;
    }

    if (deepRoute == InAppDeepRoutes.subscriptionsHub ||
        deepRoute == 'subscriptions_hub') {
      await _markInAppNotifReadAndRefresh(notif);
      if (!mounted) return;
      final at = from(['account_type']).trim();
      final acct = at.isEmpty ? _accountType : at;
      final oid = await _orgUnitIdForSubscriptionsMenu();
      if (!mounted) return;
      await _pushBody<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/dashboard/subscriptions'),
          builder: (_) => SubscriptionsRootScreen(
            lang: widget.lang,
            accountType: acct,
            organizationId: oid,
            initialIndex: 0,
            embedAppBar: false,
          ),
        ),
      );
      return;
    }

    if (mainTab == WorkflowMainSections.home || mainTab == 'main') {
      setState(() {
        _dashboardTabWriteAllowed = true;
        _tabIndex = 0;
      });
      await _markInAppNotifReadAndRefresh(notif);
      return;
    }
    if (mainTab == WorkflowMainSections.favorites ||
        mainTab == WorkflowMainSections.mySubmissions) {
      setState(() => _tabIndex = 2);
      await _markInAppNotifReadAndRefresh(notif);
      return;
    }

    if (mainTab == WorkflowMainSections.chat) {
      await _markInAppNotifReadAndRefresh(notif);
      if (!mounted) return;
      await ChatNavigation.push(context, isAr: _isArabic);
      return;
    }
    if (mainTab == WorkflowMainSections.cart) {
      setState(() {
        _dashboardTabWriteAllowed = _isGuest;
        _tabIndex = !_isGuest ? 3 : 0;
      });
      await _markInAppNotifReadAndRefresh(notif);
      return;
    }
    if (mainTab == WorkflowMainSections.reservations) {
      setState(() => _tabIndex = 1);
      await _markInAppNotifReadAndRefresh(notif);
      return;
    }

    setState(() => _tabIndex = 1);
    _ensureSubTabControllers();

    final explicitMyAdsTab = int.tryParse(
      (data[WorkflowNotificationKeys.myAdsSubTab] ?? '').toString().trim(),
    );

    final ownsRequest = requestId.isNotEmpty &&
        _ownerListingRequests.any((r) {
          final id = (r['id'] ?? r['request_id'] ?? '').toString().trim();
          return id.isNotEmpty && id == requestId;
        });
    final wantsPublisher =
        role == 'owner' || role == 'publisher' || ownsRequest;

    if (_usesMarketerMyPageHub &&
        wantsPublisher &&
        (_hasOwnerRequestsData || ownsRequest || role == 'owner')) {
      setState(() => _setMarketerPublisherHubMode(1, resetSubTab: false));
      unawaited(_loadOwnerRequestsBuckets(force: true, silent: true));
      _ensureSubTabControllers();
      final idx = explicitMyAdsTab ?? _ownerSubTabFromStatus(status);
      if (_ownerTabsCtrl != null && idx >= 0 && idx < _ownerTabsCtrl!.length) {
        _ownerTabsCtrl!.animateTo(idx);
      }
    } else if (_isMarketerRole || role == 'marketer') {
      if (_usesMarketerMyPageHub) {
        setState(() => _setMarketerPublisherHubMode(0, resetSubTab: false));
      }
      final schema =
          (data[WorkflowNotificationKeys.hubTabSchemaV] ?? '').toString();
      final idx = explicitMyAdsTab == null
          ? _marketerSubTabFromStatus(status)
          : _remapLegacyMarketerHubTab(explicitMyAdsTab, schema);
      if (_marketerTabsCtrl != null &&
          idx >= 0 &&
          idx < _marketerTabsCtrl!.length) {
        _marketerTabsCtrl!.animateTo(idx);
      }
    } else {
      final idx = explicitMyAdsTab ?? _ownerSubTabFromStatus(status);
      if (_ownerTabsCtrl != null && idx >= 0 && idx < _ownerTabsCtrl!.length) {
        _ownerTabsCtrl!.animateTo(idx);
      }
    }

    await _markInAppNotifReadAndRefresh(notif);

    final propertyId = from([
      WorkflowNotificationKeys.previewPropertyId,
      WorkflowNotificationKeys.propertyId,
      WorkflowNotificationKeys.listingId,
      WorkflowNotificationKeys.entityId,
    ]);
    // FCM / لوحة: عند وجود معرّف طلب وعقار، مرّر للتبويب ثم مرّر للبطاقة حتى لو لم يُرسل my_ads_sub_tab.
    final focusHubRequestCard = requestId.isNotEmpty && propertyId.isNotEmpty;
    if (focusHubRequestCard) {
      setState(() => _hubHighlightRequestId = requestId);
      MarketingWorkflowHub.requestHubHighlight(requestId);
      _scrollHubCardIntoView(requestId);
      Future<void>.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        setState(() {
          if (_hubHighlightRequestId == requestId) {
            _hubHighlightRequestId = null;
          }
        });
        if (MarketingWorkflowHub.hubHighlightRequestId.value == requestId) {
          MarketingWorkflowHub.hubHighlightRequestId.value = null;
        }
      });
      return;
    }
    if (propertyId.isNotEmpty) {
      await _openPropertyFromNotification(propertyId);
      return;
    }

    if (requestId.isNotEmpty) {
      await _openPropertyFromNotificationByRequestId(requestId);
    }
  }

  Future<void> _openPropertyFromNotification(String propertyId) async {
    if (propertyId.trim().isEmpty) return;

    Property? p =
        _propertyCache[propertyId] ?? _propertyFromLocalCaches(propertyId);

    if (p == null) {
      await _loadHome(force: true);
      await _loadMineAndOffers(force: true);
      p = _propertyCache[propertyId] ?? _propertyFromLocalCaches(propertyId);
    }

    if (!mounted || p == null) return;
    _openDetails(p);
  }

  Future<void> _openPropertyFromNotificationByRequestId(
      String requestId) async {
    if (requestId.trim().isEmpty) return;
    try {
      final row = await _sb
          .from('properties')
          .select('id')
          .eq('request_id', requestId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return;
      final id = (row['id'] ?? '').toString().trim();
      if (id.isEmpty) return;
      await _openPropertyFromNotification(id);
    } catch (_) {}
  }

  // =========================
  // Caching
  // =========================
  static String get _propertiesSelect =>
      SupabaseSchemaSelects.propertiesListing;

  final Map<String, Map<String, dynamic>> _profileCache = {};
  final Map<String, Property> _propertyCache = {};
  DateTime? _lastHomeFetch;
  DateTime? _lastMineFetch;
  DateTime? _lastCartFetch;
  DateTime? _lastFavoritesFetch;
  static const Duration _cacheDuration = Duration(minutes: 1);

  // =========================
  // Loading / error states
  // =========================
  bool _loadingHome = false;
  bool _loadingMine = false;
  bool _loadingOffers = false;
  bool _loadingCart = false;
  bool _loadingFavorites = false;

  String? _errorHome;
  String? _errorMine;
  String? _errorOffers;
  String? _errorCart;
  String? _errorFavorites;

  // =========================
  // Data
  // =========================
  List<Property> _all = <Property>[];
  List<MarketPropertyRequestRow> _marketHomeRequests =
      <MarketPropertyRequestRow>[];
  bool _loadingMarketRequests = false;
  String? _errorMarketRequests;

  /// بعد النشر: إظهار إعلان/طلب الناشر نفسه في أعلى الرئيسية لثوانٍ دون شاشة بيضاء.
  String? _homeRevealOwnPropertyId;
  String? _homeRevealOwnMarketRequestId;
  DateTime? _homeRevealOwnUntil;

  bool get _homeRevealOwnActive =>
      _homeRevealOwnUntil != null &&
      DateTime.now().isBefore(_homeRevealOwnUntil!);

  bool _isFreshPublishRevealProperty(String id) {
    final want = (_homeRevealOwnPropertyId ?? '').trim();
    return _homeRevealOwnActive && want.isNotEmpty && want == id;
  }

  bool _isFreshPublishRevealRequest(String id) {
    final want = (_homeRevealOwnMarketRequestId ?? '').trim();
    return _homeRevealOwnActive && want.isNotEmpty && want == id;
  }

  /// طلبات سوق قدّمتُ عليها عرضاً نشطاً — تُخفى من رئيسيتي وتُعرض في السلة للمتابعة.
  Set<String> _marketRequestIdsWithMyPendingOffer = <String>{};

  /// صفقة قُدّمت للتو ولم يؤكدها الخادم بعد. تمنع إعادة البطاقة للرئيسية قبل وصول الصف.
  final Set<String> _dealRequestIdsAwaitingServer = <String>{};
  final Set<String> _dealListingIdsAwaitingServer = <String>{};

  /// سحب تم محلياً والخادم ما زال يعيد الصف القديم. لا تُخفِ البطاقة من جديد.
  final Set<String> _withdrawnRequestIdsAwaitingServer = <String>{};
  final Set<String> _cancelledListingIdsAwaitingServer = <String>{};

  List<Map<String, dynamic>> _myPendingMarketOffersForCart =
      <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _myArchivedMarketOffersForCart =
      <Map<String, dynamic>>[];

  List<Map<String, dynamic>> get _visibleArchivedMarketOffersForCart {
    return _myArchivedMarketOffersForCart.where((o) {
      final id = (o['id'] ?? '').toString().trim();
      if (id.isEmpty) return false;
      return !_hiddenCartMarketOfferIds.contains(id);
    }).toList(growable: false);
  }

  bool _marketOfferLostToOtherPartner(Map<String, dynamic> o) {
    final oid = (o['id'] ?? '').toString().trim();
    final selected = (o['_selected_offer_id'] ?? '').toString().trim();
    final reqSt = (o['_request_status'] ?? '').toString().toLowerCase().trim();
    final st = (o['status'] ?? '').toString().toLowerCase().trim();
    if (selected.isNotEmpty && oid.isNotEmpty && selected != oid) {
      return reqSt == 'completed' ||
          reqSt == 'closed' ||
          st == 'lost' ||
          st == 'rejected' ||
          st == 'declined' ||
          st == 'superseded';
    }
    return st == 'lost' || st == 'rejected' || st == 'declined';
  }

  Set<String> _marketRequestIdsHiddenAfterTwoWithdrawals = <String>{};

  /// سحب مرة واحدة: الطلب يعود للرئيسية مع علامة «سبق أن قدّمت عرضاً».
  Set<String> _marketRequestIdsPreviouslyOffered = <String>{};
  Set<String> _hiddenCartMarketOfferIds = <String>{};
  List<MarketPropertyRequestRow> _myMarketSubmissions =
      <MarketPropertyRequestRow>[];
  List<Map<String, dynamic>> _incomingMarketOffersOnMine =
      <Map<String, dynamic>>[];
  Map<String, int> _homeRequestApplicantCounts = <String, int>{};
  bool _loadingMyMarketSubmissions = false;
  bool _expiringPromptShown = false;

  List<Property> _mine = <Property>[];
  List<Property> _favoritesList = <Property>[];
  Map<String, Property> _myPropertyById = {};

  List<Map<String, dynamic>> _offers = <Map<String, dynamic>>[];

  List<Map<String, dynamic>> _cart = <Map<String, dynamic>>[];
  Map<String, Property> _cartPropertyById = {};
  List<Map<String, dynamic>> _completedCart = <Map<String, dynamic>>[];
  Map<String, Property> _completedCartPropertyById = {};
  List<Map<String, dynamic>> _excludedUserReservationsForCart =
      <Map<String, dynamic>>[];
  int _cartCount = 0;
  int _cartPaneIndex = dealPaneListings;
  int _dealSide = dealSideMine;
  int _dealAsset = dealAssetListings;
  bool _incomingDealSortNewest = true;
  String _dealsTypeFilter = 'all';
  String _dealsSortFilter = 'newest';
  String _dealsExclusionRoleFilter = 'all';
  String _dealsOngoingStatusFilter = 'all';
  String? _dealActionBusyId;
  bool _dealCompletionPromptOpen = false;
  bool _dealCompletionPromptConsumedThisVisit = false;
  DateTime? _lastAppHiddenAt;

  final Map<String, Map<String, dynamic>> _activeReservationByPropertyId = {};

  int _offersCount = 0;
  int _unreadNotificationsCount = 0;
  int _chatUnreadTotal = 0;
  bool _chatUnreadPrimed = false;
  RealtimeChannel? _chatBadgeChannel;
  final Set<String> _seenNotificationIds = <String>{};
  bool _notificationWatchReady = false;
  Timer? _notificationPoll;

  final Set<String> _favoriteIds = <String>{};
  bool _favoritesLoaded = false;

  bool _loggingOut = false;

  // =========================
  // Filter helpers
  // =========================
  void _setSearchQuery(String v) {
    final next = FindInputGuard.clamp(v);
    if (_tabIndex == 1) {
      if (_myPageAdvancedFilters.query == next || !mounted) return;
      _requestQuietPaint();
      setState(() => _myPageAdvancedFilters.query = next);
      return;
    }
    if (_tabIndex == 2) {
      if (_submissionsSearchQuery == next || !mounted) return;
      _requestQuietPaint();
      setState(() {
        _submissionsSearchQuery = next;
        _submissionsAdvanced.query = next;
      });
      return;
    }
    if (_searchQuery == next || !mounted) return;
    _markDashboardFeedDirty();
    _requestQuietPaint();
    setState(() => _searchQuery = next);
  }

  /// كل حرف أو رقم يصفّي قائمة التبويب الظاهر في نفس الإطار.
  void _scheduleInlineSearchApply() {
    _flushInlineSearchNow();
  }

  void _flushInlineSearchNow() {
    _debounce?.cancel();
    if (!mounted) return;
    _setSearchQuery(_inlineSearchCtrl.text);
    setState(() => _feedFilterBusy = false);
  }

  void _commitAdvancedDraft(_DashboardAdvDraftHolder sheet, int tab) {
    if (!mounted) return;
    sheet.query = FindInputGuard.clamp(sheet.query);
    _requestQuietPaint();
    if (tab == 1) {
      setState(() {
        _myPageAdvancedFilters.absorb(sheet);
        _myPageSearchCtrl.text = _myPageAdvancedFilters.query;
        _marketerPhotographyMarketFilter = sheet.photoFilter;
        _feedFilterBusy = false;
      });
      return;
    }
    if (tab == 2) {
      setState(() {
        _submissionsAdvanced.absorb(sheet);
        _submissionsSearchQuery = _submissionsAdvanced.query;
        _submissionsSearchCtrl.text = _submissionsSearchQuery;
        _feedFilterBusy = false;
      });
      return;
    }
    _markDashboardFeedDirty();
    setState(() {
      _searchQuery = sheet.query.trim();
      _cityFilter = sheet.city.trim().isEmpty ? 'all' : sheet.city.trim();
      _typeFilter = sheet.type;
      _purposeFilter = sheet.purpose;
      _furnishedFilter = sheet.furnished;
      _priceMinFilter = _parseFilterNumber(sheet.priceMin);
      _priceMaxFilter = _parseFilterNumber(sheet.priceMax);
      _areaMinFilter = _parseFilterNumber(sheet.areaMin);
      _areaMaxFilter = _parseFilterNumber(sheet.areaMax);
      _sortBy = sheet.sort.trim().isEmpty ? 'latest' : sheet.sort.trim();
      _homeFeedKind = sheet.homeKind;
      _homeShowHiddenOnly = sheet.hidden;
      _regionFilter = sheet.region.trim();
      _governorateFilter = sheet.governorate.trim();
      _districtFilter = sheet.district.trim();
      _homeSearchCtrl.text = _searchQuery;
      _feedFilterBusy = false;
    });
  }

  void _setCityFilter(String v) {
    final value = v.trim().isEmpty ? 'all' : v.trim();
    if (_cityFilter == value) return;
    if (!mounted) return;
    _markDashboardFeedDirty();
    setState(() => _cityFilter = value);
  }

  void _setSortBy(String v) {
    if (!mounted) return;
    final next = (v.trim().isEmpty) ? 'latest' : v.trim();
    if (_sortBy == next) return;
    _markDashboardFeedDirty();
    setState(() => _sortBy = next);
  }

  void _setTypeFilter(PropertyType? value) {
    if (!mounted) return;
    final next = _typeFilter == value ? null : value;
    if (_myPageFilterScope) {
      if (_myPageAdvancedFilters.type == next) return;
      setState(() => _myPageAdvancedFilters.type = next);
      return;
    }
    if (_typeFilter == next) return;
    _markDashboardFeedDirty();
    setState(() => _typeFilter = next);
  }

  void _setPurposeFilter(String? value) {
    if (!mounted) return;
    final next = _purposeFilter == value ? null : value;
    if (_myPageFilterScope) {
      if (_myPageAdvancedFilters.purpose == next) return;
      setState(() => _myPageAdvancedFilters.purpose = next);
      return;
    }
    if (_purposeFilter == next) return;
    _markDashboardFeedDirty();
    setState(() => _purposeFilter = next);
  }

  Widget _instantFilterBar({
    required String selected,
    required List<({String value, String label})> items,
    required ValueChanged<String> onSelect,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _brandPrimary.withValues(alpha: _op(22)),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Material(
                color:
                    selected == item.value ? _brandPrimary : Colors.transparent,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => onSelect(item.value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: selected == item.value
                              ? Colors.white
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _setHomeFeedKind(HomeFeedKind value) {
    if (!mounted) return;
    // ضغطة ثانية على نفس التبويب تُنهي الفلترة وتعود للكل — بدون إعادة فلترة الشبكة.
    final next = _homeFeedKind == value ? HomeFeedKind.all : value;
    if (next == _homeFeedKind) return;
    _requestQuietPaint();
    setState(() => _homeFeedKind = next);
  }

  void _clearNearestMode() {
    if (!mounted) return;
    _markDashboardFeedDirty();
    setState(() {
      _sortBy = 'latest';
      _cityFilter = 'all';
    });
  }

  void _clearAllTopFilters() {
    _debounce?.cancel();
    _advancedSearchDraftTimer?.cancel();
    if (_tabIndex == 1) {
      _resetMyPageAdvancedFilters();
      FocusScope.of(context).unfocus();
      return;
    }
    if (_tabIndex == 2) {
      _submissionsSearchCtrl.clear();
      _submissionsAdvanced.resetAll();
      if (!mounted) return;
      setState(() {
        _submissionsSearchQuery = '';
        _feedFilterBusy = false;
      });
      FocusScope.of(context).unfocus();
      return;
    }
    _homeSearchCtrl.clear();
    if (!mounted) return;
    _markDashboardFeedDirty();
    setState(() {
      _searchQuery = '';
      _cityFilter = 'all';
      _typeFilter = null;
      _purposeFilter = null;
      _furnishedFilter = null;
      _paidPriorityOnlyFilter = false;
      _priceMinFilter = null;
      _priceMaxFilter = null;
      _areaMinFilter = null;
      _areaMaxFilter = null;
      _homeFeedKind = HomeFeedKind.all;
      _sortBy = 'latest';
      _homeShowHiddenOnly = false;
      _myLat = null;
      _myLng = null;
      _feedFilterBusy = false;
    });
    unawaited(_clearAdvSearchDraftPrefs());
    FocusScope.of(context).unfocus();
    unawaited(() async {
      try {
        final p = await SharedPreferences.getInstance();
        await p.remove(AppConfig.prefPreferredExploreCityKey);
        await p.remove(AppConfig.prefPreferredExploreLatKey);
        await p.remove(AppConfig.prefPreferredExploreLngKey);
      } catch (_) {}
      try {
        await UserListingPreferencesService.clearHomeFeedHideSets();
        if (!mounted) return;
        await _reloadHiddenFeedPreferences();
      } catch (_) {}
    }());
  }

  String _typeLabel(PropertyType? t) {
    if (t == null) {
      return _isArabic ? 'كل الأنواع' : 'All types';
    }

    switch (t) {
      case PropertyType.villa:
        return _isArabic ? 'فيلا' : 'Villa';
      case PropertyType.apartment:
        return _isArabic ? 'شقة' : 'Apartment';
      case PropertyType.land:
        return _isArabic ? 'أرض' : 'Land';
    }
  }

  Future<void> _refreshAppAudienceOnlineApprox() async {
    try {
      final key = await PresenceHeartbeatService.clientKey(_sb);
      final raw = await _sb.rpc(
        'get_app_audience_stats',
        params: {'p_exclude_client_key': key},
      ).timeout(const Duration(seconds: 6));
      if (!mounted) return;
      final n = (raw is Map) ? (raw['online_now'] as num?)?.toInt() : null;
      setState(() => _appAudienceOnlineApprox = n);
    } catch (_) {
      // توافق: إن لم تُنشر الوسيطة بعد.
      try {
        final raw = await _sb
            .rpc('get_app_audience_stats')
            .timeout(const Duration(seconds: 6));
        if (!mounted) return;
        final n = (raw is Map) ? (raw['online_now'] as num?)?.toInt() : null;
        setState(() => _appAudienceOnlineApprox = n);
      } catch (_) {}
    }
  }

  /// عنوان موحّد لكل المنصات: شركاء عقاريون متصلون الآن.
  String _audiencePartnersTitle({required bool isAr}) {
    return isAr
        ? 'الشركاء العقاريين المتصلون حاليا'
        : 'Real-estate partners currently online';
  }

  String _audienceOnlineNowLabel({required bool isAr}) {
    return isAr ? 'المتصلون الآن' : 'Online now';
  }

  String _audienceGuestsLabel({required bool isAr}) {
    return isAr ? 'الشركاء المتصلين كضيف' : 'Guests connected now';
  }

  Future<void> _exitAdvancedSearchModeFull() async {
    _debounce?.cancel();
    _advancedSearchDraftTimer?.cancel();
    _homeSearchCtrl.clear();
    if (!mounted) return;
    setState(() {
      _searchQuery = '';
      _cityFilter = 'all';
      _typeFilter = null;
      _purposeFilter = null;
      _furnishedFilter = null;
      _paidPriorityOnlyFilter = false;
      _priceMinFilter = null;
      _priceMaxFilter = null;
      _areaMinFilter = null;
      _areaMaxFilter = null;
      _homeFeedKind = HomeFeedKind.all;
      _sortBy = 'latest';
      _homeShowHiddenOnly = false;
      _feedFilterBusy = false;
    });
    await _clearAdvSearchDraftPrefs();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
  }

  void _resetSubmissionsFind() {
    _debounce?.cancel();
    _submissionsSearchCtrl.clear();
    _submissionsAdvanced.resetAll();
    if (mounted) {
      setState(() {
        _submissionsSearchQuery = '';
        _feedFilterBusy = false;
      });
    }
  }

  void _resetMyPageAdvancedFilters() {
    _debounce?.cancel();
    _myPageAdvancedFilters.resetAll();
    _myPageSearchCtrl.clear();
    if (mounted) setState(() => _feedFilterBusy = false);
  }

  Future<void> _openSearchFiltersSheet() async {
    final cs = Theme.of(context).colorScheme;

    // ويب: لا تفكّ مدن JSON عند فتح الورقة — كان يجمّد الواجهة.
    await Future<void>.delayed(Duration.zero); // let tap complete
    if (!mounted) return;

    final findTab = _tabIndex;
    final myPageScope = findTab == 1;
    final sheet = switch (findTab) {
      1 => (_myPageAdvancedFilters.copy()..persistDraft = false),
      2 => (_submissionsAdvanced.copy()..persistDraft = false),
      _ => _DashboardAdvDraftHolder.fromState(this),
    };
    if (findTab == 0) await sheet.mergePersistedIfAny();
    if (!mounted) return;
    _liveAdvancedTab = findTab;

    if (kIsWeb) {
      unawaited(
          Future<void>.delayed(const Duration(milliseconds: 300), () async {
        if (!mounted) return;
        await _loadCities(includeExtra: false);
      }));
    }

    try {
      await showAppModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AqarBrandColors.surface(cs),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (context) {
          final bottomInset = AppKeyboardInset.bottomOf(context);
          final sheetScrollCtrl = ScrollController();

          return StatefulBuilder(
            builder: (context, setModalState) {
              Widget actionChip({
                required bool selected,
                required String label,
                required IconData icon,
                required VoidCallback onTap,
              }) {
                return InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AqarBrandColors.primary.withValues(alpha: 0.12)
                          : cs.surfaceContainerHighest.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? AqarBrandColors.primary.withValues(alpha: 0.45)
                            : AqarBrandColors.frame(cs).withValues(alpha: 0.85),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 15,
                          color: selected
                              ? AqarBrandColors.primary
                              : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: selected
                                ? AqarBrandColors.ink(cs)
                                : cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final sheetMaxH = MediaQuery.sizeOf(context).height * 0.94;
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: sheetMaxH),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Expanded(
                        child: AqarDesktopScrollbar(
                          controller: sheetScrollCtrl,
                          alwaysShowThumb: true,
                          child: SingleChildScrollView(
                            controller: sheetScrollCtrl,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.manual,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(
                                  child: Container(
                                    width: 42,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: AqarBrandColors.frame(cs)
                                          .withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: AqarBrandColors.wash(cs),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: AqarBrandColors.gold
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Icon(
                                        appGlyph(Icons.tune_rounded),
                                        color: AqarBrandColors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _isArabic
                                            ? 'نظام التصفية والفلاتر الذكي'
                                            : 'Smart filters',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                              fontFamily: 'Cairo',
                                              color: AqarBrandColors.ink(cs),
                                            ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        Navigator.pop(context);
                                        if (findTab == 1) {
                                          _resetMyPageAdvancedFilters();
                                        } else if (findTab == 2) {
                                          _resetSubmissionsFind();
                                        } else {
                                          await _exitAdvancedSearchModeFull();
                                        }
                                      },
                                      child: Text(
                                        _isArabic ? 'إعادة ضبط' : 'Reset',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                if (findTab == 0) ...[
                                  Text(
                                    _isArabic ? 'محتوى الرئيسية' : 'Home feed',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'Cairo',
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      actionChip(
                                        selected:
                                            sheet.homeKind == HomeFeedKind.all,
                                        label: _isArabic ? 'الكل' : 'All',
                                        icon: Icons.grid_view_rounded,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.all);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      actionChip(
                                        selected: sheet.homeKind ==
                                            HomeFeedKind.listings,
                                        label:
                                            _isArabic ? 'إعلانات' : 'Listings',
                                        icon: Icons.home_work_outlined,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.listings);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      actionChip(
                                        selected: sheet.homeKind ==
                                            HomeFeedKind.requests,
                                        label: _isArabic
                                            ? 'طلبات السوق'
                                            : 'Requests',
                                        icon: Icons.request_quote_outlined,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.requests);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      actionChip(
                                        selected: _paidPriorityOnlyFilter,
                                        label: _isArabic
                                            ? 'مدفوع / أولوية'
                                            : 'Paid / Priority',
                                        icon: appGlyph(
                                            Icons.workspace_premium_rounded),
                                        onTap: () {
                                          setModalState(() {
                                            _paidPriorityOnlyFilter =
                                                !_paidPriorityOnlyFilter;
                                          });
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      if (!_isGuest)
                                        actionChip(
                                          selected: sheet.hidden,
                                          label:
                                              _isArabic ? 'المخفية' : 'Hidden',
                                          icon: Icons.visibility_off_outlined,
                                          onTap: () {
                                            setModalState(() =>
                                                sheet.hidden = !sheet.hidden);
                                            _scheduleAdvSearchDraftSave(sheet);
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                if (myPageScope) ...[
                                  Text(
                                    _isArabic
                                        ? 'محتوى صفحتي'
                                        : 'My Page content',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'Cairo',
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      actionChip(
                                        selected:
                                            sheet.homeKind == HomeFeedKind.all,
                                        label: _isArabic ? 'الكل' : 'All',
                                        icon: Icons.grid_view_rounded,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.all);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      actionChip(
                                        selected: sheet.homeKind ==
                                            HomeFeedKind.listings,
                                        label:
                                            _isArabic ? 'إعلانات' : 'Listings',
                                        icon: Icons.home_work_outlined,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.listings);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      actionChip(
                                        selected: sheet.homeKind ==
                                            HomeFeedKind.requests,
                                        label: _isArabic
                                            ? 'طلبات التسويق'
                                            : 'Marketing requests',
                                        icon: Icons.request_quote_outlined,
                                        onTap: () {
                                          setModalState(() => sheet.homeKind =
                                              HomeFeedKind.requests);
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                      ),
                                      if (_isMarketingAccountType) ...[
                                        actionChip(
                                          selected: sheet.photoFilter == 'all',
                                          label: _isArabic
                                              ? 'كل حالات التصوير'
                                              : 'All photo statuses',
                                          icon:
                                              Icons.photo_camera_back_outlined,
                                          onTap: () {
                                            setModalState(() =>
                                                sheet.photoFilter = 'all');
                                            _scheduleAdvSearchDraftSave(sheet);
                                          },
                                        ),
                                        actionChip(
                                          selected:
                                              sheet.photoFilter == 'required',
                                          label: _isArabic
                                              ? 'بحاجة تصوير'
                                              : 'Needs photography',
                                          icon: Icons.camera_alt_outlined,
                                          onTap: () {
                                            setModalState(() =>
                                                sheet.photoFilter = 'required');
                                            _scheduleAdvSearchDraftSave(sheet);
                                          },
                                        ),
                                        actionChip(
                                          selected: sheet.photoFilter ==
                                              'not_required',
                                          label: _isArabic
                                              ? 'بلا تصوير'
                                              : 'No photography',
                                          icon: Icons.no_photography_outlined,
                                          onTap: () {
                                            setModalState(() => sheet
                                                .photoFilter = 'not_required');
                                            _scheduleAdvSearchDraftSave(sheet);
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                if (findTab == 2) ...[
                                  Text(
                                    _isArabic
                                        ? 'تصفية طلباتي وإعلاناتي'
                                        : 'Filter my requests and ads',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'Cairo',
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                AqarTextFormField(
                                  initialValue: sheet.query,
                                  onChanged: (v) {
                                    sheet.query = v;
                                    _scheduleAdvSearchDraftSave(sheet);
                                  },
                                  textInputAction: TextInputAction.search,
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.search),
                                    hintText: _isArabic
                                        ? 'ابحث برقم الإعلان/الطلب، السعر، المساحة، الاسم، المسوق، المكتب...'
                                        : 'Search by ID, price, area, name, marketer, office...',
                                    filled: true,
                                    fillColor: cs.surfaceContainerHighest
                                        .withValues(alpha: 0.22),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide(
                                        color: cs.outlineVariant
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide(
                                        color: cs.outlineVariant
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide(
                                        color: _brandPrimary.withValues(
                                            alpha: 0.70),
                                        width: 1.4,
                                      ),
                                    ),
                                  ),
                                ),
                                if (findTab == 0) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    _isArabic ? 'الموقع' : 'Location',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  AqarTextFormField(
                                    initialValue: sheet.region,
                                    onChanged: (v) {
                                      sheet.region = FindInputGuard.clamp(v);
                                      _scheduleAdvSearchDraftSave(sheet);
                                    },
                                    decoration: InputDecoration(
                                      prefixIcon:
                                          const Icon(Icons.map_outlined),
                                      hintText:
                                          _isArabic ? 'المنطقة' : 'Region',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  AqarTextFormField(
                                    initialValue:
                                        sheet.city == 'all' ? '' : sheet.city,
                                    onChanged: (v) {
                                      final next = FindInputGuard.clamp(v);
                                      sheet.city = next.isEmpty ? 'all' : next;
                                      _scheduleAdvSearchDraftSave(sheet);
                                    },
                                    decoration: InputDecoration(
                                      prefixIcon: const Icon(
                                          Icons.location_city_outlined),
                                      hintText: _isArabic ? 'المدينة' : 'City',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  AqarTextFormField(
                                    initialValue: sheet.district,
                                    onChanged: (v) {
                                      sheet.district = FindInputGuard.clamp(v);
                                      _scheduleAdvSearchDraftSave(sheet);
                                    },
                                    decoration: InputDecoration(
                                      prefixIcon:
                                          const Icon(Icons.place_outlined),
                                      hintText: _isArabic ? 'الحي' : 'District',
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                AqarMoneyRangeField(
                                  isAr: _isArabic,
                                  label: _isArabic
                                      ? 'المبلغ المحدد / السعر'
                                      : 'Specified amount / Price',
                                  minInitial: sheet.priceMin,
                                  maxInitial: sheet.priceMax,
                                  minHint: _isArabic ? 'من' : 'From',
                                  maxHint: _isArabic ? 'إلى' : 'To',
                                  onMinChanged: (v) {
                                    sheet.priceMin = v;
                                    _scheduleAdvSearchDraftSave(sheet);
                                  },
                                  onMaxChanged: (v) {
                                    sheet.priceMax = v;
                                    _scheduleAdvSearchDraftSave(sheet);
                                  },
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isArabic ? 'المساحة' : 'Area',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: AqarTextFormField(
                                        initialValue: sheet.areaMin,
                                        keyboardType: TextInputType.number,
                                        inputFormatters:
                                            latinDecimalNumberFormatters(),
                                        onChanged: (v) {
                                          sheet.areaMin = v;
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                        decoration: InputDecoration(
                                          prefixIcon:
                                              const Icon(Icons.square_foot),
                                          hintText:
                                              _isArabic ? 'من م²' : 'From m2',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: AqarTextFormField(
                                        initialValue: sheet.areaMax,
                                        keyboardType: TextInputType.number,
                                        inputFormatters:
                                            latinDecimalNumberFormatters(),
                                        onChanged: (v) {
                                          sheet.areaMax = v;
                                          _scheduleAdvSearchDraftSave(sheet);
                                        },
                                        decoration: InputDecoration(
                                          prefixIcon:
                                              const Icon(Icons.straighten),
                                          hintText:
                                              _isArabic ? 'إلى م²' : 'To m2',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isArabic ? 'نوع العقار' : 'Property type',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    actionChip(
                                      selected: sheet.type == null,
                                      label: _isArabic ? 'الكل' : 'All',
                                      icon: Icons.apps_outlined,
                                      onTap: () {
                                        setModalState(() => sheet.type = null);
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected:
                                          sheet.type == PropertyType.villa,
                                      label: _isArabic ? 'فيلا' : 'Villa',
                                      icon: Icons.home_work_outlined,
                                      onTap: () {
                                        setModalState(() {
                                          sheet.type =
                                              sheet.type == PropertyType.villa
                                                  ? null
                                                  : PropertyType.villa;
                                        });
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected:
                                          sheet.type == PropertyType.apartment,
                                      label: _isArabic ? 'شقة' : 'Apartment',
                                      icon: Icons.apartment_outlined,
                                      onTap: () {
                                        setModalState(() {
                                          sheet.type = sheet.type ==
                                                  PropertyType.apartment
                                              ? null
                                              : PropertyType.apartment;
                                        });
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.type == PropertyType.land,
                                      label: _isArabic ? 'أرض' : 'Land',
                                      icon: Icons.landscape_outlined,
                                      onTap: () {
                                        setModalState(() {
                                          sheet.type =
                                              sheet.type == PropertyType.land
                                                  ? null
                                                  : PropertyType.land;
                                        });
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isArabic ? 'غرض الإعلان' : 'Listing purpose',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    actionChip(
                                      selected: sheet.purpose == null,
                                      label: _isArabic ? 'الكل' : 'All',
                                      icon: Icons.layers_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.purpose = null);
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.purpose == 'sale',
                                      label: _isArabic ? 'بيع' : 'Sale',
                                      icon: Icons.sell_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.purpose = 'sale');
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.purpose == 'rent',
                                      label: _isArabic ? 'إيجار' : 'Rent',
                                      icon: appGlyph(
                                          Icons.calendar_month_outlined),
                                      onTap: () {
                                        setModalState(
                                            () => sheet.purpose = 'rent');
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.purpose == 'auction',
                                      label: _isArabic ? 'مزاد' : 'Auction',
                                      icon: Icons.gavel_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.purpose = 'auction');
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.purpose == 'investment',
                                      label:
                                          _isArabic ? 'استثمار' : 'Investment',
                                      icon: Icons.trending_up_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.purpose = 'investment');
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isArabic ? 'التأثيث' : 'Furnishing',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    actionChip(
                                      selected: sheet.furnished == null,
                                      label: _isArabic ? 'الكل' : 'All',
                                      icon: Icons.layers_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.furnished = null);
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.furnished == true,
                                      label: _isArabic ? 'مفروش' : 'Furnished',
                                      icon: Icons.chair_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.furnished = true);
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.furnished == false,
                                      label: _isArabic
                                          ? 'غير مفروش'
                                          : 'Unfurnished',
                                      icon: Icons.event_seat_outlined,
                                      onTap: () {
                                        setModalState(
                                            () => sheet.furnished = false);
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isArabic ? 'الترتيب' : 'Sort',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    actionChip(
                                      selected: sheet.sort == 'latest',
                                      label: _isArabic ? 'الأحدث' : 'Newest',
                                      icon: appGlyph(Icons.schedule_rounded),
                                      onTap: () {
                                        setModalState(
                                            () => sheet.sort = 'latest');
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.sort == 'nearest',
                                      label: _isArabic ? 'الأقرب' : 'Nearest',
                                      icon: Icons.near_me_outlined,
                                      onTap: () {
                                        setModalState(
                                          () => sheet.sort = 'nearest',
                                        );
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.sort == 'price_asc',
                                      label: _isArabic
                                          ? 'السعر الأقل'
                                          : 'Lowest price',
                                      icon: Icons.arrow_downward_rounded,
                                      onTap: () {
                                        setModalState(
                                          () => sheet.sort = 'price_asc',
                                        );
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                    actionChip(
                                      selected: sheet.sort == 'price_desc',
                                      label: _isArabic
                                          ? 'السعر الأعلى'
                                          : 'Highest price',
                                      icon: Icons.arrow_upward_rounded,
                                      onTap: () {
                                        setModalState(
                                          () => sheet.sort = 'price_desc',
                                        );
                                        _scheduleAdvSearchDraftSave(sheet);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: TextButton.icon(
                                    onPressed: () async {
                                      FocusScope.of(context).unfocus();
                                      Navigator.pop(context);
                                      if (findTab == 1) {
                                        _resetMyPageAdvancedFilters();
                                      } else if (findTab == 2) {
                                        _resetSubmissionsFind();
                                      } else {
                                        await _exitAdvancedSearchModeFull();
                                      }
                                    },
                                    icon: Icon(appGlyph(
                                        Icons.filter_alt_off_outlined)),
                                    label: Text(
                                      _isArabic
                                          ? 'إنهاء البحث المتقدم'
                                          : 'End advanced search',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SafeArea(
                        top: false,
                        minimum: EdgeInsets.zero,
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.pop(context);
                                },
                                icon: const Icon(Icons.close),
                                label: Text(_isArabic ? 'إغلاق' : 'Close'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: _brandPrimary,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                ),
                                onPressed: () async {
                                  if (!mounted) return;
                                  _debounce?.cancel();
                                  _commitAdvancedDraft(sheet, findTab);

                                  if (findTab == 0 &&
                                      _sortBy == 'nearest' &&
                                      (_myLat == null || _myLng == null)) {
                                    _showNotification(
                                      _isArabic
                                          ? 'تم تفعيل الأقرب'
                                          : 'Nearest enabled',
                                      _isArabic
                                          ? 'سيتم استخدام الترتيب الأقرب عند توفر موقعك.'
                                          : 'Nearest sorting will be used when your location is available.',
                                    );
                                  }

                                  final nav = Navigator.of(context);
                                  nav.pop();
                                  if (findTab == 0) {
                                    await _clearAdvSearchDraftPrefs();
                                  }
                                  FocusManager.instance.primaryFocus?.unfocus();
                                },
                                icon: const Icon(Icons.check_circle_outline),
                                label: Text(_isArabic ? 'تطبيق' : 'Apply'),
                              ),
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
        },
      );
    } finally {
      _liveAdvancedTab = null;
    }
  }

  Widget _buildActiveFilterChips() {
    final cs = Theme.of(context).colorScheme;
    final List<Widget> chips = [];

    Widget item({
      required String text,
      required IconData icon,
      required VoidCallback onRemove,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: _brandPrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: onRemove,
              borderRadius: BorderRadius.circular(999),
              child: Icon(
                Icons.close,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    if (_searchQuery.trim().isNotEmpty) {
      final intent = ArabicSearchIntent.parse(_searchQuery);
      chips.add(
        item(
          text: intent.isStructured
              ? (_isArabic
                  ? 'فهمنا بحثك: ${intent.describe(arabic: true).join(' · ')}'
                  : 'Understood: ${intent.describe(arabic: false).join(' · ')}')
              : (_isArabic
                  ? 'بحث: ${_searchQuery.trim()}'
                  : 'Search: ${_searchQuery.trim()}'),
          icon: intent.isStructured ? Icons.auto_awesome : Icons.search,
          onRemove: () {
            _homeSearchCtrl.clear();
            if (_tabIndex == 0) {
              _setSearchQuery('');
            } else if (mounted) {
              _markDashboardFeedDirty();
              setState(() => _searchQuery = '');
            }
          },
        ),
      );
      if (intent.nearWork) {
        if (!WorkLocationPrefs.loaded) {
          WorkLocationPrefs.load().then((_) {
            if (mounted) setState(() {});
          });
        }
        chips.add(
          ActionChip(
            avatar: Icon(
              WorkLocationPrefs.isSet
                  ? appGlyph(Icons.work_outline_rounded)
                  : Icons.add_location_alt_outlined,
              size: 16,
            ),
            label: Text(
              WorkLocationPrefs.isSet
                  ? (_isArabic
                      ? 'ضمن ${(intent.workRadiusKm ?? WorkLocationPrefs.defaultRadiusKm).round()} كم من عملك — تغيير'
                      : 'Within ${(intent.workRadiusKm ?? WorkLocationPrefs.defaultRadiusKm).round()} km of work — change')
                  : (_isArabic
                      ? 'حدّد موقع عملك لتفعيل «قريب من عملي»'
                      : 'Set your work location'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(_isArabic ? 'موقع العمل' : 'Work location'),
                  content: Text(
                    _isArabic
                        ? 'سنستخدم موقعك الحالي كموقع عملك. يُحفظ على جهازك فقط ولا يُرسل لأي جهة.'
                        : 'Your current location will be saved on this device only.',
                  ),
                  actions: [
                    if (WorkLocationPrefs.isSet)
                      TextButton(
                        onPressed: () async {
                          await WorkLocationPrefs.clear();
                          if (ctx.mounted) Navigator.pop(ctx, false);
                        },
                        child: Text(_isArabic ? 'مسح الموقع' : 'Clear'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(_isArabic ? 'إلغاء' : 'Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                        _isArabic ? 'أنا في عملي الآن' : 'Use current location',
                      ),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                final err = await WorkLocationPrefs.saveFromCurrentPosition();
                if (!mounted) return;
                if (err != null) {
                  _showNotification(
                    _isArabic ? 'موقع العمل' : 'Work location',
                    err == 'permission'
                        ? (_isArabic
                            ? 'يلزم السماح بالموقع لتحديد عملك.'
                            : 'Location permission is required.')
                        : (_isArabic
                            ? 'تعذر تحديد الموقع الآن.'
                            : 'Could not get your location.'),
                  );
                }
              }
              if (mounted) setState(() {});
            },
          ),
        );
      }
      chips.add(
        ActionChip(
          avatar: const Icon(Icons.notifications_active_outlined, size: 16),
          label: Text(
            _isArabic ? 'نبّهني بمطابقات جديدة' : 'Alert me on new matches',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          onPressed: () async {
            double? wLat, wLng, wRadius;
            if (intent.nearWork) {
              if (!WorkLocationPrefs.isSet) {
                _showNotification(
                  _isArabic ? 'قريب من عملي' : 'Near my work',
                  _isArabic
                      ? 'حدّد موقع عملك أولاً من الشريحة المجاورة ليعمل التنبيه بالقرب منه.'
                      : 'Set your work location first so alerts can match nearby listings.',
                );
                return;
              }
              final agree = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(
                      _isArabic ? 'تنبيه قريب من عملك' : 'Near-work alerts'),
                  content: Text(
                    _isArabic
                        ? 'لنُنبّهك عند ظهور عقار قريب من عملك سنحفظ موقع عملك مع هذا البحث بدقة تقريبية (نحو 1 كم) داخل حسابك فقط، ويمكنك حذف البحث في أي وقت.'
                        : 'To alert you about listings near your work we will store an approximate (~1 km) work location with this search in your account only. You can delete it anytime.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(_isArabic ? 'إلغاء' : 'Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(_isArabic ? 'موافق وحفظ' : 'Agree & save'),
                    ),
                  ],
                ),
              );
              if (agree != true) return;
              wLat = WorkLocationPrefs.lat;
              wLng = WorkLocationPrefs.lng;
              wRadius =
                  intent.workRadiusKm ?? WorkLocationPrefs.defaultRadiusKm;
            }
            final err = await SavedSearchService.save(
              intent,
              _searchQuery,
              workLat: wLat,
              workLng: wLng,
              workRadiusKm: wRadius,
            );
            if (!mounted) return;
            _showNotification(
              _isArabic ? 'عمليات البحث' : 'Saved searches',
              switch (err) {
                null => _isArabic
                    ? 'تم حفظ البحث، وسيصلك تنبيه داخل التطبيق عند نشر إعلان مطابق.'
                    : 'Search saved. You will get an in-app alert on new matches.',
                'not_signed_in' => _isArabic
                    ? 'سجّل الدخول لحفظ البحث وتفعيل التنبيهات.'
                    : 'Sign in to save searches.',
                'limit' => _isArabic
                    ? 'وصلت للحد الأقصى (20 بحثاً). احذف بحثاً قديماً أولاً.'
                    : 'Limit reached (20). Delete an old search first.',
                _ => _isArabic
                    ? 'تعذر حفظ البحث الآن، حاول لاحقاً.'
                    : 'Could not save the search.',
              },
            );
          },
        ),
      );
    }

    if (_typeFilter != null) {
      chips.add(
        item(
          text: _typeLabel(_typeFilter),
          icon: Icons.home_work_outlined,
          onRemove: () => _setTypeFilter(null),
        ),
      );
    }

    if (_purposeFilter != null) {
      final label = switch (_purposeFilter!) {
        'sale' => _isArabic ? 'بيع' : 'Sale',
        'rent' => _isArabic ? 'إيجار' : 'Rent',
        'auction' => _isArabic ? 'مزاد' : 'Auction',
        'investment' => _isArabic ? 'استثمار' : 'Investment',
        _ => _purposeFilter!,
      };
      chips.add(
        item(
          text: label,
          icon: Icons.filter_list_alt,
          onRemove: () => _setPurposeFilter(null),
        ),
      );
    }

    if (_paidPriorityOnlyFilter) {
      chips.add(
        item(
          text: _isArabic ? 'مدفوع / أولوية' : 'Paid / Priority',
          icon: appGlyph(Icons.workspace_premium_rounded),
          onRemove: () => setState(() => _paidPriorityOnlyFilter = false),
        ),
      );
    }

    if (_furnishedFilter != null) {
      chips.add(
        item(
          text: _furnishedFilter!
              ? (_isArabic ? 'مفروش' : 'Furnished')
              : (_isArabic ? 'غير مفروش' : 'Unfurnished'),
          icon: Icons.chair_outlined,
          onRemove: () {
            if (!mounted) return;
            setState(() => _furnishedFilter = null);
          },
        ),
      );
    }

    if (_sortBy != 'latest') {
      chips.add(
        item(
          text: _isArabic ? 'ترتيب مخصص' : 'Custom sort',
          icon: Icons.sort,
          onRemove: () => _setSortBy('latest'),
        ),
      );
    }

    if (_tabIndex == 0 && !_isGuest && _homeShowHiddenOnly) {
      chips.add(
        item(
          text: _isArabic ? 'عرض المخفية' : 'Hidden only',
          icon: Icons.visibility_off_outlined,
          onRemove: () => setState(() => _homeShowHiddenOnly = false),
        ),
      );
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SingleChildScrollView(
        controller: _filterChipsHScrollCtrl,
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < chips.length; i++) ...[
                if (i != 0) const SizedBox(width: 8),
                chips[i],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _maybeApplyPreferredExploreCity() async {
    if (_didApplyPreferredExploreCity) return;
    _didApplyPreferredExploreCity = true;
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(AppConfig.prefPreferredExploreCityKey)?.trim();
      final lat = p.getDouble(AppConfig.prefPreferredExploreLatKey);
      final lng = p.getDouble(AppConfig.prefPreferredExploreLngKey);
      if (!mounted) return;
      final hasCity = v != null && v.isNotEmpty && v != 'all';
      final hasAnchor = lat != null &&
          lng != null &&
          lat.isFinite &&
          lng.isFinite &&
          lat.abs() > 1e-6 &&
          lng.abs() > 1e-6;
      if (!hasCity && !hasAnchor) return;
      if (kIsWeb) {
        await _webYieldUi();
      }
      _markDashboardFeedDirty();
      setState(() {
        if (hasCity) {
          _cityFilter = v;
        }
        // استخدم نقطة الموقع حتى عند عدم اختيار مدينة نصياً لترتيب الأولوية المحلية.
        if (hasAnchor) {
          _myLat = lat;
          _myLng = lng;
        }
      });
    } catch (_) {}
  }

  Future<void> _webYieldUi() async {
    // جوال + ويب: فسح خيط الواجهة بين مراحل التحميل بعد الدخول.
    await Future<void>.delayed(
      const Duration(milliseconds: kIsWeb ? 32 : 16),
    );
  }

  /// ويب: `#/userDashboard?tab=4` يفتح تبويباً غير الرئيسية (لتجاوز تجمّد الرئيسية).
  void _applyWebDashboardTabFromUrl() {
    if (!kIsWeb) return;
    try {
      final frag = Uri.base.fragment.trim();
      if (frag.isEmpty) return;
      final path = frag.startsWith('/') ? frag : '/$frag';
      final uri = Uri.parse('https://local$path');
      final raw = uri.queryParameters['tab'] ?? uri.queryParameters['t'];
      final idx = int.tryParse((raw ?? '').trim());
      if (idx == null || idx < 0 || idx > 5) return;
      if (idx == 3 && _isGuest) {
        WebBootstrapDiag.warn('dashboard.tab', 'tab=3 cart ignored for guest');
        return;
      }
      if (_tabIndex == idx) return;
      _tabIndex = idx;
      WebBootstrapDiag.log('dashboard.tab', 'opened from url tab=$idx');
    } catch (_) {}
  }

  // =========================
  // Initial load
  // =========================
  Future<void> _runInitialLoad() async {
    if (!mounted) return;
    if (_didInitialLoad) return;

    _didInitialLoad = true;
    final initialAccountEpoch = _dashboardAccountEpoch;
    _lastAuthUserId = _sb.auth.currentUser?.id;
    _homeSearchCtrl.text = _searchQuery;

    _ss(() {
      _homeFeedIdentityReady = _isGuest;
      _homeCartVisibilityLoaded = _isGuest;
      _homeRequestTrackingLoaded = _isGuest;
      _homeHiddenPreferencesLoaded = _isGuest;
      _homeFeedIdentityError = null;
      _errorHome = null;
      _errorMarketRequests = null;
      _errorMine = null;
      _errorFavorites = null;
      _errorCart = null;
      _errorOffers = null;

      _homeLoadingSince = DateTime.now();
      _mineLoadingSince = DateTime.now();
      _favLoadingSince = DateTime.now();
      _cartLoadingSince = DateTime.now();
      _offersLoadingSince = DateTime.now();

      if (_isGuest) {
        _favoritesLoaded = true;
        _mine = <Property>[];
        _favoritesList = <Property>[];
        _cart = <Map<String, dynamic>>[];
        _offers = <Map<String, dynamic>>[];
        _offersCount = 0;
        _myPropertyById = {};
        _resetOwnerRequestBuckets();
        _resetMarketerBuckets();
        // ضيف: ابدأ بدون فلاتر/مدينة محفوظة من جلسة سابقة على نفس الجهاز.
        _searchQuery = '';
        _cityFilter = 'all';
        _typeFilter = null;
        _purposeFilter = null;
        _furnishedFilter = null;
        _paidPriorityOnlyFilter = false;
        _priceMinFilter = null;
        _priceMaxFilter = null;
        _areaMinFilter = null;
        _areaMaxFilter = null;
        _regionFilter = '';
        _governorateFilter = '';
        _districtFilter = '';
        _homeFeedKind = HomeFeedKind.all;
        _sortBy = 'latest';
        _homeShowHiddenOnly = false;
        _hiddenPropertyIds = {};
        _hiddenMarketRequestIds = {};
        _myLat = null;
        _myLng = null;
        _submissionsSearchQuery = '';
        _myPageAdvancedFilters.resetAll();
        _homeSearchCtrl.clear();
        _myPageSearchCtrl.clear();
        _submissionsSearchCtrl.clear();
      }
    });

    try {
      PropertiesHomeFeedService.resetCircuit();
      SupabasePublicReadGuard.clearAuthFailureCooldown();
      if (!_isGuest) {
        unawaited(_ensureMyAdsHubDataLoaded());
      }
      // المرحلة 1: الرئيسية + طلبات السوق (+ إعلاناتي بالتوازي على الويب) ثم ارسم فوراً.
      final phase1 = <Future<void>>[
        _loadHome(force: true, userInitiated: true, silent: true),
        _loadMarketHomeRequests(force: true, silent: true),
      ];
      // ويب: سخّن mine + طلباتي مع الرئيسية حتى طلباتي/إعلاناتي فوري عند أول نقرة.
      if (!_isGuest && kIsWeb) {
        phase1.add(_loadMineAndOffers(force: true));
        phase1.add(_loadMyMarketSubmissions(force: false));
      }
      if (!_isGuest) {
        phase1.addAll([
          _loadAccountRole(),
          _loadCart(force: true, silent: true),
          _loadMyMarketRequestOfferTracking(),
          _reloadHiddenFeedPreferences(),
          _maybeApplyPreferredExploreCity(),
        ]);
      }
      await Future.wait(phase1);
      _tryReleaseHomeFeedIdentity(initialAccountEpoch);
      _flushHomeFeedMutationsSync();
      WebBootstrapDiag.log(
        'initial_load',
        'home painted listings=${_all.length} requests=${_marketHomeRequests.length} mine=${_mine.length}',
      );
      unawaited(_maybeResumeShortsSession());
      if (!_isGuest && _accountRoleLoaded) {
        unawaited(_warmSubscriptionCatalog());
        unawaited(_warmOrgContext(initialAccountEpoch));
      }

      // الدخول دائماً على الرئيسية — لا تُحوّل تلقائياً إلى صفحتي.
      if (!_isGuest) {
        // صفّر أي طلب قديم لفتح صفحتي حتى لا يخطف التبويب عند إعادة التحميل.
        unawaited(AccountCompletionService.consumeOpenMyPageOnce());
      }

      // المرحلة 2: دور + إشعارات؛ الدلاء الثقيلة في الخلفية دون حجب اللمس.
      if (!_isGuest) {
        Future<void> loadRest() async {
          if (!mounted) return;
          final roleLoad =
              _accountRoleLoaded ? Future<void>.value() : _loadAccountRole();
          final otherLoads = Future.wait([
            _loadNotifications(),
            _refreshAppAudienceOnlineApprox(),
            if (!kIsWeb) _loadMineAndOffers(force: true),
            _loadFavoritesForUid(),
          ]);
          await roleLoad;
          if (!mounted) return;
          // ابدأ تسخين «صفحتي» و«إدارتي» فور معرفة الدور، دون انتظار الشبكات الأخرى.
          unawaited(_prefetchMyDeskWarm());
          if (kIsWeb) {
            unawaited(_ensureMyAdsHubDataLoaded());
          }
          await otherLoads;
          if (!mounted) return;
          _ensureSubTabControllers();
          if (!kIsWeb) {
            await Future.wait([
              _loadFavoritesList(force: true),
              if (_usesMarketerMyPageHub) ...[
                _loadMarketerBuckets(force: true),
                _loadOwnerRequestsBuckets(force: true),
              ] else
                _loadOwnerRequestsBuckets(force: true),
            ]);
          } else {
            unawaited(_loadFavoritesList(force: false));
          }
          if (mounted) {
            _ensureWorkflowRealtimeChannel();
            _ensureHomeFeedRealtimeChannel();
            setState(() {});
            _scheduleDealCompletionPrompt();
          }
        }

        if (kIsWeb) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(loadRest());
          });
        } else {
          await loadRest();
        }
      } else if (mounted) {
        _ensureHomeFeedRealtimeChannel();
      }

      // المدن على الويب مؤجّلة — كانت decode أثناء الدخول يجمّد الإطار.
      if (!kIsWeb) {
        unawaited(() async {
          try {
            await _loadCities(includeExtra: false);
            await _maybeApplyPreferredExploreCity();
            if (mounted) setState(() {});
          } catch (_) {}
        }());
      } else {
        Future<void>.delayed(const Duration(seconds: 5), () async {
          if (!mounted) return;
          try {
            await _loadCities(includeExtra: false);
            await _maybeApplyPreferredExploreCity();
            // لا setState إن لم تتغيّر الفلاتر — يمنع عاصفة home.paint.
            if (mounted && _cityFilter != 'all') setState(() {});
          } catch (_) {}
        });
      }
    } catch (e) {
      debugPrint('Initial load error: $e');
    }
  }

  bool _webDeferredTabsScheduled = false;

  void _scheduleWebDeferredTabs() {
    if (_isGuest || _webDeferredTabsScheduled) return;
    _webDeferredTabsScheduled = true;
    // ويب: بعد إصلاح الازدواج — تأخير قصير فقط لترك إطار الرئيسية يستقر (كان 6ث يُشعر بالتعليق).
    const delay =
        kIsWeb ? Duration(milliseconds: 700) : Duration(milliseconds: 600);
    WebBootstrapDiag.log(
      'deferred_tabs',
      'scheduled in ${delay.inMilliseconds}ms',
    );
    Future<void>.delayed(delay, () {
      if (!mounted || _isGuest) return;
      unawaited(_runInitialLoadLoggedInDeferred());
    });
  }

  /// باقي التبويبات بعد الرئيسية — خفيف جداً على الويب (لا buckets/mine عند الإقلاع).
  Future<void> _runInitialLoadLoggedInDeferred() async {
    if (!mounted || _isGuest) return;
    WebBootstrapDiag.start('deferred_tabs');
    try {
      await _webYieldUi();
      WebBootstrapDiag.start('deferred.account_role');
      await _loadAccountRole().timeout(
        const Duration(seconds: 12),
        onTimeout: () =>
            WebBootstrapDiag.warn('deferred.account_role', 'timeout'),
      );
      WebBootstrapDiag.end('deferred.account_role');
      await _webYieldUi();
      WebBootstrapDiag.start('deferred.notifications');
      await _loadNotifications().timeout(
        const Duration(seconds: 12),
        onTimeout: () =>
            WebBootstrapDiag.warn('deferred.notifications', 'timeout'),
      );
      WebBootstrapDiag.end('deferred.notifications');

      // ويب — كل الأدوار (مالك/مسوّق/مكتب/مؤسسة/شركة/وكالة):
      // إقلاع خفيف فوري، ثم تسخين صفحتي/السلة في الخلفية دون حجب اللمس.
      if (kIsWeb) {
        if (mounted) {
          _ensureSubTabControllers();
          _ensureHomeFeedRealtimeChannel(deferMs: 2500);
        }
        WebBootstrapDiag.end(
          'deferred_tabs',
          'web light complete role=${_accountType.trim().isEmpty ? "pending" : _accountType}',
        );
        // بعد استقرار الرئيسية: سخّن «إعلاناتي» لكل الصلاحيات في الخلفية.
        Future<void>.delayed(const Duration(milliseconds: 1600), () {
          if (!mounted || _isGuest) return;
          unawaited(_ensureMyAdsHubDataLoaded());
        });
        Future<void>.delayed(const Duration(milliseconds: 2800), () {
          if (!mounted || _isGuest) return;
          unawaited(
            _loadCart(force: false).timeout(
              const Duration(seconds: 12),
              onTimeout: () {},
            ),
          );
        });
        return;
      }

      await _webYieldUi();
      WebBootstrapDiag.start('deferred.cart');
      await _loadCart(force: true).timeout(
        const Duration(seconds: 12),
        onTimeout: () => WebBootstrapDiag.warn('deferred.cart', 'timeout'),
      );
      WebBootstrapDiag.end('deferred.cart');
      await _webYieldUi();
      WebBootstrapDiag.start('deferred.mine');
      await _loadMineAndOffers(force: true).timeout(
        const Duration(seconds: 15),
        onTimeout: () => WebBootstrapDiag.warn('deferred.mine', 'timeout'),
      );
      WebBootstrapDiag.end('deferred.mine');
      await _loadFavoritesForUid().timeout(
        const Duration(seconds: 10),
        onTimeout: () => WebBootstrapDiag.warn('deferred.favorites', 'timeout'),
      );
      if (!mounted) return;
      _ensureSubTabControllers();
      await _webYieldUi();
      await _loadFavoritesList(force: true);
      // نفس معيار الواجهة: نوع الحساب لا verified فقط.
      if (_usesMarketerMyPageHub) {
        await Future.wait([
          _loadMarketerBuckets(force: true),
          _loadOwnerRequestsBuckets(force: true),
        ]);
      } else {
        await _loadOwnerRequestsBuckets(force: true);
      }
      if (mounted) {
        _ensureWorkflowRealtimeChannel();
        _ensureHomeFeedRealtimeChannel(deferMs: 800);
      }
      WebBootstrapDiag.end('deferred_tabs', 'complete');
    } catch (e) {
      WebBootstrapDiag.warn('deferred_tabs', '$e');
      debugPrint('Deferred initial load error: $e');
    }
  }

  bool _myAdsHubDataLoadStarted = false;
  DateTime? _lastMyAdsHubEnsureAt;

  Future<void> _ensureMyAdsHubDataLoaded({bool force = false}) async {
    if (_isGuest || !mounted) return;
    final now = DateTime.now();
    if (!force &&
        _myAdsHubDataLoadStarted &&
        _lastMyAdsHubEnsureAt != null &&
        now.difference(_lastMyAdsHubEnsureAt!) < const Duration(seconds: 3)) {
      return;
    }
    if (!force && _myAdsHubDataLoadStarted) return;
    _myAdsHubDataLoadStarted = true;
    _lastMyAdsHubEnsureAt = now;
    WebBootstrapDiag.start('my_ads.lazy');
    try {
      _ensureSubTabControllers();
      // لا setState فوري هنا — يمنع وميض/إعادة بناء قبل وصول الدلاء.
      WebBootstrapDiag.log(
        'my_ads.lazy',
        'instant paint n=${_mine.length} hub=${_usesMarketerMyPageHub ? "marketer" : "owner"}',
      );
      WebBootstrapDiag.end('my_ads.lazy', 'ui ready (bg load)');
      unawaited(_loadMyAdsHubDataInBackground(force: force));
    } catch (e) {
      WebBootstrapDiag.warn('my_ads.lazy', '$e');
      _myAdsHubDataLoadStarted = false;
    }
  }

  Future<void> _refreshCurrentMyPageRole() async {
    if (_isGuest || !mounted) return;
    final role = _myPageRoleKind;
    if (role == 2) {
      PhotographerHubPage.refreshCurrentPage();
      return;
    }
    if (role == 0 && _isMarketingAccountType) {
      await Future.wait([
        _loadMarketerBuckets(force: true, silent: true),
        if (_hasOwnerRequestsData)
          _loadOwnerRequestsBuckets(force: true, silent: true),
      ]);
    } else {
      await Future.wait([
        _loadMineAndOffers(force: true, silent: true),
        _loadOwnerRequestsBuckets(force: true, silent: true),
      ]);
    }
    if (mounted) setState(() {});
  }

  Future<void>? _myAdsHubBgInFlight;

  Future<void> _loadMyAdsHubDataInBackground({required bool force}) async {
    if (_isGuest || !mounted) return;
    if (_myAdsHubBgInFlight != null && !force) {
      return _myAdsHubBgInFlight;
    }
    final fut = _runMyAdsHubDataInBackground(force: force);
    _myAdsHubBgInFlight = fut;
    try {
      await fut;
    } finally {
      if (identical(_myAdsHubBgInFlight, fut)) {
        _myAdsHubBgInFlight = null;
      }
    }
  }

  Future<void> _runMyAdsHubDataInBackground({required bool force}) async {
    try {
      final roleFut = _accountRoleLoaded
          ? Future<void>.value()
          : _loadAccountRole().timeout(
              const Duration(seconds: 4),
              onTimeout: () {},
            );
      final mineFut = (!force && _mine.isNotEmpty && !_loadingMine)
          ? Future<void>.value()
          : _loadMineAndOffers(force: force || _mine.isEmpty).timeout(
              const Duration(seconds: 8),
              onTimeout: () =>
                  WebBootstrapDiag.warn('my_ads.lazy', 'mine timeout'),
            );
      final firstGuess = _usesMarketerMyPageHub;
      final bucketsFut = firstGuess
          ? Future.wait([
              _loadMarketerBuckets(force: force),
              _loadOwnerRequestsBuckets(force: force),
            ])
          : _loadOwnerRequestsBuckets(force: force);
      await Future.wait([roleFut, mineFut, bucketsFut]);
      if (!mounted) return;
      _ensureSubTabControllers();
      WebBootstrapDiag.log(
        'my_ads.lazy',
        'mine ready n=${_mine.length} hub=${_usesMarketerMyPageHub ? "marketer" : "owner"}',
      );
      try {
        if (_usesMarketerMyPageHub != firstGuess) {
          if (_usesMarketerMyPageHub) {
            await _loadMarketerBuckets(force: false);
          } else {
            await _loadOwnerRequestsBuckets(force: false);
          }
        }
        if (!kIsWeb) {
          _ensureWorkflowRealtimeChannel();
        }
        if (mounted) setState(() {});
        WebBootstrapDiag.log(
          'my_ads.lazy',
          'hub=${_usesMarketerMyPageHub ? "marketer" : "owner"} buckets=done',
        );
      } catch (e) {
        WebBootstrapDiag.warn('my_ads.lazy', 'buckets $e');
        if (mounted) setState(() {});
      }
    } catch (e) {
      WebBootstrapDiag.warn('my_ads.lazy.bg', '$e');
      // أبقِ العلم true إن وُجد كاش حتى لا تُعاد الحلقة عند كل دخول لصفحتي.
      if (!_hasMarketingData && !_hasOwnerRequestsData && _mine.isEmpty) {
        _myAdsHubDataLoadStarted = false;
      }
    }
  }

  void _scheduleHomeFeedRealtimeRefresh() {
    _homeFeedRealtimeDebounce?.cancel();
    _homeFeedRealtimeDebounce = Timer(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      unawaited(Future.wait([
        _loadMarketHomeRequests(force: true, silent: true),
        _loadHome(force: true, silent: true),
        if (!_isGuest) _loadMyMarketRequestOfferTracking(),
        if (!_isGuest) _loadCart(force: true, silent: true),
        if (!_isGuest && _tabIndex == 2) _ensureMyAdsHubDataLoaded(force: true),
      ]).whenComplete(() {
        if (!mounted || !_shortsRouteOpen) return;
        HomeShortsFeedPage.externalFeedTick.value++;
      }));
    });
  }

  void _ensureHomeFeedRealtimeChannel({int deferMs = 0}) {
    void subscribe() {
      if (!mounted) return;
      try {
        _homeFeedRealtimeChannel?.unsubscribe();
        _homeFeedRealtimeChannel = null;
        final ch = _sb.channel(
            'home_feed_listings_${_sb.auth.currentUser?.id ?? "anon"}');
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'market_property_requests',
          callback: (_) => _scheduleHomeFeedRealtimeRefresh(),
        );
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'properties',
          callback: (_) => _scheduleHomeFeedRealtimeRefresh(),
        );
        if (!_isGuest) {
          ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'market_request_offers',
            callback: (_) => _scheduleHomeFeedRealtimeRefresh(),
          );
          ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'reservations',
            callback: (_) => _scheduleHomeFeedRealtimeRefresh(),
          );
        }
        ch.subscribe();
        _homeFeedRealtimeChannel = ch;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('home feed realtime bind failed: $e');
        }
      }
    }

    if (deferMs > 0 && kIsWeb) {
      Future<void>.delayed(Duration(milliseconds: deferMs), subscribe);
      return;
    }
    subscribe();
  }

  void _disposeHomeFeedRealtimeChannel() {
    _homeFeedRealtimeDebounce?.cancel();
    _homeFeedRealtimeDebounce = null;
    try {
      _homeFeedRealtimeChannel?.unsubscribe();
    } catch (_) {}
    _homeFeedRealtimeChannel = null;
  }

  /// تسلسل أول دخول مسجّل: جولة التبويبات → لون التمييز.
  /// الشروط الإلزامية تُعالَج في [PostAuthShell] قبل اللوحة — لا حوار مكرر هنا.
  Future<void> _runLoggedInFirstRunPrompts() async {
    if (!mounted || _isGuest) return;
    try {
      await OneTimePromptCoordinator.migrateLegacyOnboardingKeysIfNeeded();
      await DeviceFirstRunPrefs.syncLegacyOneTimeIntoDeviceFlags();
      if (!mounted || _isGuest) return;
      if (await DeviceFirstRunPrefs.consumeReplayPending()) {
        await DeviceFirstRunPrefs.clearTourAndAccentForReplay();
        if (mounted) {
          setState(() {
            _offerAccentAfterTourReplay = true;
            _showDashboardOnboarding = true;
          });
        }
        return;
      }
      if (_sb.auth.currentUser != null) {
        final eligibleCoach =
            await LegalTermsPromptService.isEligibleForLegalTermsCoach(_sb);
        if (eligibleCoach) {
          await _maybeShowLegalTermsCoach();
        } else {
          final uid = _uid.trim().isEmpty ? null : _uid.trim();
          final coachId = OneTimePromptCoordinator.idForUser(
            'legal_terms_policy_coach_v2',
            uid,
          );
          await OneTimePromptCoordinator.markSeen(coachId);
        }
      }
      if (!mounted || _isGuest) return;
      await _maybeShowDashboardOnboarding();
    } catch (_) {}
  }

  /// جولة تعريفية لمرة واحدة لكل حساب — الضغط خارج الفقاعة = التالي؛ الإغلاق من الأزرار فقط.
  Future<void> _maybeShowDashboardOnboarding() async {
    if (!mounted || _isGuest) return;
    try {
      await OneTimePromptCoordinator.migrateLegacyOnboardingKeysIfNeeded();
      await DeviceFirstRunPrefs.syncLegacyOneTimeIntoDeviceFlags();
      if (await DeviceFirstRunPrefs.isDashboardTourDone()) {
        await _maybeShowAccentColorPrompt();
        await _offerPublishedAppearance();
        return;
      }
      if (!mounted) return;
      setState(() {
        _showDashboardOnboarding = true;
      });
    } catch (_) {}
  }

  String _partnerOnboardingLine() {
    if (_isGuest) {
      return partnerRealtorLine(isArabic: _isArabic, rawFullName: '');
    }
    final raw = _resolvedGreetingDisplayName();
    return partnerRealtorLine(isArabic: _isArabic, rawFullName: raw);
  }

  Future<void> _completeDashboardOnboarding(
      {bool resetTabToHome = false}) async {
    final uid = _uid.trim().isEmpty ? null : _uid.trim();
    await DeviceFirstRunPrefs.setDashboardTourDone(userId: uid);
    if (!mounted) return;
    final offerAccentAfterReplay = _offerAccentAfterTourReplay;
    _offerAccentAfterTourReplay = false;
    setState(() {
      _dashboardTabWriteAllowed = resetTabToHome;
      _showDashboardOnboarding = false;
      if (resetTabToHome) _tabIndex = 0;
    });
    if (offerAccentAfterReplay) {
      // إعادة الجولة من الإعدادات: اعرض الألوان بعدها إن لزم.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_maybeShowAccentColorPrompt());
      });
    } else {
      // أول دخول: تخطّي/إغلاق/إكمال الجولة ⇒ لا جولة ولا ألوان مرة أخرى.
      await DeviceFirstRunPrefs.setAccentPromptDone(userId: uid);
    }
    await _offerPublishedAppearance();
  }

  Future<void> _offerPublishedAppearance() async {
    if (!mounted || _isGuest) return;
    final theme = await OccasionThemeCatalog.peekAnnouncement();
    if (!mounted || theme == null) return;
    await showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OccasionThemeAnnounceDialog(
        theme: theme,
        isAr: _isArabic,
      ),
    );
  }

  Future<void> _maybeShowAccentColorPrompt() async {
    if (!mounted || _isGuest) return;
    try {
      final uid = _uid.trim().isEmpty ? null : _uid.trim();
      if (await DeviceFirstRunPrefs.isAccentPromptDone(userId: uid)) return;
      // لا تُعرض قبل إنهاء الجولة (إن كانت معلّقة لهذا الحساب).
      if (!await DeviceFirstRunPrefs.isDashboardTourDone(userId: uid)) return;
      if (!mounted) return;
      await showAccentColorFirstRunDialog(context);
      if (mounted) {
        await DeviceFirstRunPrefs.setAccentPromptDone(userId: uid);
      }
    } catch (_) {}
  }

  /// إقرار الشروط لمرة واحدة لكل حساب: مربع صح إلزامي + رابط منبثق.
  /// لا يُغلق إلا بعد التأشير وزر المتابعة؛ لا يُورَّث بين الحسابات.
  Future<void> _maybeShowLegalTermsCoach() async {
    if (!mounted || _isGuest) return;
    try {
      final uid = _uid.trim().isEmpty ? null : _uid.trim();
      final coachId = OneTimePromptCoordinator.idForUser(
        'legal_terms_policy_coach_v2',
        uid,
      );
      if (await OneTimePromptCoordinator.hasSeen(coachId)) return;

      final eligible =
          await LegalTermsPromptService.isEligibleForLegalTermsCoach(
        _sb,
      );
      if (!eligible) return;
      if (!mounted) return;

      final ok = await showLegalTermsAckDialog(
        context,
        isAr: _isArabic,
      );
      if (!mounted) return;
      if (ok) {
        await OneTimePromptCoordinator.markSeen(coachId);
      }
    } catch (_) {}
  }

  void _tourFocusMyPage({int? ownerTab, int? marketerTab}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = marketerTab != null ? _marketerTabsCtrl : _ownerTabsCtrl;
      final index = marketerTab ?? ownerTab;
      if (ctrl == null || index == null) return;
      if (index < 0 || index >= ctrl.length) return;
      ctrl.animateTo(index);
    });
  }

  List<DashboardOnboardingStepData> _buildDashboardOnboardingSteps(
    AppLocalizations l10n,
  ) {
    const isWeb = kIsWeb;
    final steps = <DashboardOnboardingStepData>[];

    void homeStep({
      required String title,
      required String body,
      GlobalKey? targetKey,
      bool compact = false,
      DashboardCoachArrow arrow = DashboardCoachArrow.down,
    }) {
      steps.add(
        DashboardOnboardingStepData(
          title: title,
          body: body,
          tabIndex: 0,
          targetKey: targetKey,
          compactTarget: compact,
          arrow: arrow,
        ),
      );
    }

    homeStep(
      title: isWeb
          ? l10n.onboardingWelcomeTitleWeb
          : l10n.onboardingWelcomeTitleApp,
      body:
          isWeb ? l10n.onboardingWelcomeBodyWeb : l10n.onboardingWelcomeBodyApp,
      arrow: DashboardCoachArrow.none,
    );
    homeStep(
      title: l10n.onboardingHomeTitle,
      body: l10n.onboardingHomeBody,
      targetKey: _tourHomeTargetKey,
      compact: true,
    );
    homeStep(
      title: l10n.onboardingFiltersTitle,
      body: l10n.onboardingFiltersBody,
      targetKey: _tourFiltersTargetKey,
    );
    if (!_isGuest) {
      homeStep(
        title: l10n.onboardingSavedSearchTitle,
        body: l10n.onboardingSavedSearchBody,
        targetKey: _tourSavedSearchTargetKey,
        compact: true,
      );
    }
    homeStep(
      title: l10n.onboardingMapTitle,
      body: l10n.onboardingMapBody,
      targetKey: _tourMapTargetKey,
      arrow: DashboardCoachArrow.up,
    );
    homeStep(
      title: l10n.onboardingAudienceTitle,
      body: l10n.onboardingAudienceBody,
      targetKey: _tourAudienceTargetKey,
      arrow: DashboardCoachArrow.up,
    );
    homeStep(
      title: l10n.onboardingCommunicationsTitle,
      body: l10n.onboardingCommunicationsBody,
      targetKey: _tourNotificationsTargetKey,
      arrow: DashboardCoachArrow.up,
    );
    homeStep(
      title: l10n.onboardingOptionsTitle,
      body: l10n.onboardingOptionsBody,
      targetKey: _tourActionsTargetKey,
      arrow: DashboardCoachArrow.up,
    );
    homeStep(
      title: l10n.onboardingQuickBrowseTitle,
      body: l10n.onboardingQuickBrowseBody,
      targetKey: AppLayout.useDashboardSideNavigation(context)
          ? _tourQuickBrowseRailTargetKey
          : _tourQuickBrowseTargetKey,
      compact: true,
    );

    void myPageStep({
      required String title,
      required String body,
      int? ownerTab,
      int? marketerTab,
    }) {
      steps.add(
        DashboardOnboardingStepData(
          title: title,
          body: body,
          tabIndex: 1,
          targetKey: _tourMyAdsTargetKey,
          compactTarget: true,
          arrow: DashboardCoachArrow.down,
          onShow: () => _tourFocusMyPage(
            ownerTab: ownerTab,
            marketerTab: marketerTab,
          ),
        ),
      );
    }

    if (_isMarketingAccountType) {
      final intro = AppRoleHelper.isOrgEntity(_accountType)
          ? l10n.onboardingMyAdsBodyOffice
          : l10n.onboardingMyAdsBodyMarketer;
      myPageStep(title: l10n.onboardingMyAdsTitle, body: intro);
      myPageStep(
        title: l10n.onboardingMarketerTabMarketTitle,
        body: l10n.onboardingMarketerTabMarketBody,
        marketerTab: 0,
      );
      myPageStep(
        title: l10n.onboardingMarketerTabOffersTitle,
        body: l10n.onboardingMarketerTabOffersBody,
        marketerTab: 1,
      );
      myPageStep(
        title: l10n.onboardingMarketerTabPermit72Title,
        body: l10n.onboardingMarketerTabPermit72Body,
        marketerTab: 2,
      );
      myPageStep(
        title: l10n.onboardingMarketerTabInactiveTitle,
        body: l10n.onboardingMarketerTabInactiveBody,
        marketerTab: 3,
      );
      myPageStep(
        title: l10n.onboardingMarketerTabTerminatedTitle,
        body: l10n.onboardingMarketerTabTerminatedBody,
        marketerTab: 4,
      );
    } else {
      myPageStep(
        title: l10n.onboardingMyAdsTitle,
        body: l10n.onboardingMyAdsBodyOwner,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabWaitingTitle,
        body: l10n.onboardingOwnerTabWaitingBody,
        ownerTab: 0,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabOffersTitle,
        body: l10n.onboardingOwnerTabOffersBody,
        ownerTab: 1,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabPermitTitle,
        body: l10n.onboardingOwnerTabPermitBody,
        ownerTab: 2,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabInactiveTitle,
        body: l10n.onboardingOwnerTabInactiveBody,
        ownerTab: 3,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabCancelledTitle,
        body: l10n.onboardingOwnerTabCancelledBody,
        ownerTab: 4,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabReservedTitle,
        body: l10n.onboardingOwnerTabReservedBody,
        ownerTab: 5,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabCompletedTitle,
        body: l10n.onboardingOwnerTabCompletedBody,
        ownerTab: 6,
      );
      myPageStep(
        title: l10n.onboardingOwnerTabListingsTitle,
        body: l10n.onboardingOwnerTabListingsBody,
        ownerTab: 7,
      );
    }

    steps.add(
      DashboardOnboardingStepData(
        title: l10n.onboardingMySubmissionsTitle,
        body: l10n.onboardingMySubmissionsBody,
        tabIndex: 2,
        targetKey: _tourSubmissionsTargetKey,
        compactTarget: true,
        arrow: DashboardCoachArrow.down,
      ),
    );

    if (!_isGuest && _cartReservationFeaturesEnabled) {
      steps.add(
        DashboardOnboardingStepData(
          title: l10n.onboardingCartTitle,
          body: l10n.onboardingCartBody,
          tabIndex: 3,
          targetKey: _tourDealsTargetKey,
          compactTarget: true,
          arrow: DashboardCoachArrow.down,
        ),
      );
    }

    if (_showBottomNavMyDeskSlot) {
      final deskBody = _isMarketingAccountType
          ? l10n.onboardingMyDeskBodyMarketing
          : AppRoleHelper.isOwnerIndividual(_accountType)
              ? l10n.onboardingMyDeskBodyOwnerIndividual
              : l10n.onboardingMyDeskBodyOrgMember;
      steps.add(
        DashboardOnboardingStepData(
          title: l10n.onboardingMyDeskTitle,
          body: deskBody,
          tabIndex: 5,
          targetKey: _tourMyDeskTargetKey,
          compactTarget: true,
          arrow: DashboardCoachArrow.down,
        ),
      );
    }

    steps.add(
      DashboardOnboardingStepData(
        title: l10n.onboardingSupportTitle,
        body: l10n.onboardingSupportBody,
        tabIndex: 4,
        targetKey: _tourSupportTargetKey,
        compactTarget: true,
        arrow: DashboardCoachArrow.down,
      ),
    );

    return steps;
  }

  void _onLiveAppearanceChanged() {
    if (!mounted) return;
    // إعادة بناء فورية للغة/الثيم + تحديث اسم التحية حسب لغة الواجهة.
    unawaited(_hydrateGreetingNameCache());
    setState(() {});
  }

  // =========================
  // Auth reload
  // =========================
  void _handleAuthReloadIfNeeded({AuthChangeEvent? event}) {
    if (SessionManager.duringPublicSessionReset) {
      WebBootstrapDiag.warn('auth.reload', 'skipped — public session reset');
      return;
    }
    if (event == AuthChangeEvent.tokenRefreshed ||
        event == AuthChangeEvent.userUpdated) {
      return;
    }

    // فضّل الجلسة إن وُجدت — currentUser قد يكون null لحظة عابرة دون signedOut.
    final uid = _sb.auth.currentUser?.id ?? _sb.auth.currentSession?.user.id;
    if ((uid == null || uid.isEmpty) && event != AuthChangeEvent.signedOut) {
      WebBootstrapDiag.warn(
        'auth.reload',
        'ignored transient uid null (not signedOut)',
      );
      return;
    }
    if (_lastAuthUserId == uid) return;
    WebBootstrapDiag.warn(
      'auth.reload',
      'uid change ${_lastAuthUserId ?? "null"} → ${uid ?? "null"}',
    );
    final previousUid = _lastAuthUserId;
    _lastAuthUserId = uid;
    final reloadEpoch = ++_dashboardAccountEpoch;
    _notificationWatchReady = false;
    _seenNotificationIds.clear();
    _chatUnreadPrimed = false;

    if (!mounted) return;
    if (!_didInitialLoad) return;
    _reloading = true;

    // يشمل الانتقال من ضيف إلى حساب، وليس فقط A→B.
    final switchedAccounts =
        previousUid != uid && uid != null && uid.isNotEmpty;
    final signedOut =
        event == AuthChangeEvent.signedOut || uid == null || uid.isEmpty;
    if (switchedAccounts || signedOut) {
      AccountWarmStore.clear();
      InAppNotificationHub.clearQueueAndToast();
      MarketingBucketsCache.instance.clearAll();
      MarketingWorkflowHub.hubHighlightRequestId.value = null;
      _hubHighlightRequestId = null;
      _disposeWorkflowRealtimeChannel();
    }

    _ss(() {
      _dashboardTabWriteAllowed = true;
      _homeFeedIdentityReady = signedOut;
      _homeCartVisibilityLoaded = signedOut;
      _homeRequestTrackingLoaded = signedOut;
      _homeHiddenPreferencesLoaded = signedOut;
      _homeFeedIdentityError = null;
      _errorHome = null;
      _errorMarketRequests = null;
      _errorMine = null;
      _errorFavorites = null;
      _errorCart = null;
      _errorOffers = null;

      _homeLoadingSince = DateTime.now();
      _mineLoadingSince = DateTime.now();
      _favLoadingSince = DateTime.now();
      _cartLoadingSince = DateTime.now();
      _offersLoadingSince = DateTime.now();

      if (signedOut || switchedAccounts) {
        _loadingHome = false;
        _loadingMarketRequests = false;
        _loadingMine = false;
        _loadingOffers = false;
        _loadingCart = false;
        _loadingFavorites = false;
        _loadingNotifications = false;
        _homeFeedPendingMutations.clear();
        _homeFeedPaintPending = false;
        _hiddenPropertyIds = <String>{};
        _hiddenMarketRequestIds = <String>{};
        _hiddenCompletedDealPropertyIds = <String>{};
        _hiddenCartMarketOfferIds = <String>{};
        _searchQuery = '';
        _typeFilter = null;
        _purposeFilter = null;
        _furnishedFilter = null;
        _priceMinFilter = null;
        _priceMaxFilter = null;
        _areaMinFilter = null;
        _areaMaxFilter = null;
        _cityFilter = 'all';
        _regionFilter = '';
        _governorateFilter = '';
        _districtFilter = '';
        _homeFeedKind = HomeFeedKind.all;
        _sortBy = 'latest';
        _paidPriorityOnlyFilter = false;
        _homeShowHiddenOnly = false;
        _activeReservationByPropertyId.clear();
        _tabIndex = 0;
        _previousDashboardTabIndex = 0;
        _bottomNavTransientIndex = null;
        _submissionsSearchQuery = '';
        _submissionsAdvanced.resetAll();
        _myPageAdvancedFilters.resetAll();
        _marketerPhotographyMarketFilter = 'all';
        _dealsSortFilter = 'newest';
        _dealsTypeFilter = 'all';
        _incomingDealSortNewest = true;
        _dealsOngoingStatusFilter = 'all';
        _dealsExclusionRoleFilter = 'all';
        _cartPaneIndex = dealPaneListings;
        _dealSide = dealSideMine;
        _dealAsset = dealAssetListings;
        _homeSearchCtrl.clear();
        _myPageSearchCtrl.clear();
        _submissionsSearchCtrl.clear();
        _accountType = 'user';
        _verified = false;
        _accountRoleLoaded = false;
        _orgNavResolved = false;
        _orgNavIsOwner = false;
        _orgMembershipPermissions = null;
        _favoritesLoaded = true;
        _favoriteIds.clear();
        _favoritesList = <Property>[];
        _all = <Property>[];
        _mine = <Property>[];
        _myPropertyById = <String, Property>{};
        _propertyCache.clear();
        _profileCache.clear();
        _nestedDashboardHomeItems = const <Property>[];
        _nestedDashboardHomeRequests = const <MarketPropertyRequestRow>[];
        _nestedDashboardMixedEntries = const <HomeMixedFeedEntry>[];
        _nestedDashboardMixedHomeCount = null;
        _nestedDashboardMySubmissionsCount = 0;
        _nestedDashboardFeedCacheBuiltKey = -1;
        _webTabChildren = null;
        _webVisitedTabs
          ..clear()
          ..add(0);
        _webMaterializedTabs.clear();
        _webTabChildrenFeedSig = -1;
        _webTabChildrenHubSig = -1;
        _webTabChildrenCartSig = -1;
        _webBuiltActiveTab = -1;
        _homeFeedDataEpoch++;
        _marketHomeRequests = <MarketPropertyRequestRow>[];
        _loadingMyMarketSubmissions = false;
        _myMarketSubmissions = <MarketPropertyRequestRow>[];
        _incomingMarketOffersOnMine = <Map<String, dynamic>>[];
        _homeRequestApplicantCounts = <String, int>{};
        _marketRequestIdsWithMyPendingOffer = <String>{};
        _dealRequestIdsAwaitingServer.clear();
        _dealListingIdsAwaitingServer.clear();
        _withdrawnRequestIdsAwaitingServer.clear();
        _cancelledListingIdsAwaitingServer.clear();
        _marketRequestIdsHiddenAfterTwoWithdrawals = <String>{};
        _marketRequestIdsPreviouslyOffered = <String>{};
        _hiddenCartMarketOfferIds = <String>{};
        _myPendingMarketOffersForCart = <Map<String, dynamic>>[];
        _myArchivedMarketOffersForCart = <Map<String, dynamic>>[];
        _lastMineFetch = null;
        _lastHomeFetch = null;
        _lastCartFetch = null;
        _myAdsHubDataLoadStarted = false;
        _cart = <Map<String, dynamic>>[];
        _cartPropertyById = {};
        _completedCart = <Map<String, dynamic>>[];
        _completedCartPropertyById = {};
        _excludedUserReservationsForCart = <Map<String, dynamic>>[];
        _cartCount = 0;
        _offers = <Map<String, dynamic>>[];
        _offersCount = 0;
        _marketRequestIdsWithMyPendingOffer = <String>{};
        _myPendingMarketOffersForCart = const [];
        _homeRevealOwnPropertyId = null;
        _homeRevealOwnMarketRequestId = null;
        _homeRevealOwnUntil = null;
        _notifications.clear();
        _clearMarketingStateOnLogout();
        _myAdsHubDataLoadStarted = false;
      }
    });

    // خروج بلا uid: لا تُعد تحميل لوحة مستخدم — اترك الحارس يوجّه للدخول.
    if (signedOut && (uid == null || uid.isEmpty)) {
      unawaited(_clearAdvSearchDraftPrefs());
      if (_dashboardAccountEpoch == reloadEpoch) _reloading = false;
      return;
    }

    () async {
      try {
        await Future.wait([
          _reloadAll(silent: true, deferTabs: false),
          _loadAccountRole(),
          _loadMineAndOffers(force: true, silent: true),
          _reloadHiddenFeedPreferences(),
          _maybeApplyPreferredExploreCity(),
          _loadNotifications(),
          _loadFavoritesForUid(),
        ]);
        if (!mounted || _dashboardAccountEpoch != reloadEpoch || uid != _uid) {
          return;
        }
        _ensureSubTabControllers();
        _tryReleaseHomeFeedIdentity(reloadEpoch);
        await Future.wait([
          _loadOwnerRequestsBuckets(force: true, silent: true),
          if (_usesMarketerMyPageHub)
            _loadMarketerBuckets(force: true, silent: true),
          if (_favoriteIds.isNotEmpty) _loadFavoritesList(force: true),
        ]);
        if (!mounted || _dashboardAccountEpoch != reloadEpoch || uid != _uid) {
          return;
        }
        _ensureWorkflowRealtimeChannel();
        _ensureHomeFeedRealtimeChannel();
      } catch (e) {
        debugPrint('Auth reload error: $e');
      } finally {
        if (_dashboardAccountEpoch == reloadEpoch) _reloading = false;
      }
    }();
  }

  void _onMarketingWorkflowBucketsRevision() {
    if (!mounted || _isGuest) return;
    _ss(() {});
    final pendingTab = MarketingWorkflowHub.takePendingMarketerTab();
    if (pendingTab != null && _isMarketerRole) {
      _jumpMyPageHubTabs(marketerTabIndex: pendingTab);
    }
    // كان يحدّث المسوّق فقط — المالك يبقى ببطاقات قديمة في التبويبات بعد الموافقة/الإعادة.
    if (_isMarketerRole) {
      MarketingBucketsCache.instance.invalidateMarketer(_uid);
      unawaited(_loadMarketerBuckets(force: true));
    } else {
      MarketingBucketsCache.instance.invalidateOwner(_uid);
      unawaited(_loadOwnerRequestsBuckets(force: true));
      unawaited(_loadMineAndOffers(force: true));
    }
  }

  void _scheduleWorkflowDataRefresh() {
    _workflowRtDebounce?.cancel();
    _workflowRtDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      unawaited(() async {
        if (_isMarketerRole) {
          await _loadMarketerBuckets(force: true);
          await _loadOwnerRequestsBuckets(force: true, silent: true);
        } else if (!_isGuest) {
          await _loadOwnerRequestsBuckets(force: true);
        }
        if (!_isGuest) {
          await _loadCart(force: true);
          await _loadMyMarketRequestOfferTracking();
        }
        if (!kIsWeb) {
          await Future.wait([
            _loadHome(force: true),
            _loadMarketHomeRequests(force: true),
          ]);
        }
      }());
    });
  }

  void _ensureWorkflowRealtimeChannel() {
    if (kIsWeb) return;
    if (_isGuest || _uid.isEmpty) return;
    try {
      _workflowRtChannel?.unsubscribe();
      _workflowRtChannel = null;
      final uid = _uid;
      final ch = _sb.channel('dashboard_workflow_$uid');

      void bindEq(String table, String column) {
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: column,
            value: uid,
          ),
          callback: (_) => _scheduleWorkflowDataRefresh(),
        );
      }

      if (_isMarketerRole) {
        bindEq('listing_request_invites', 'marketer_id');
        bindEq('listing_offers', 'marketer_id');
        bindEq('listing_contracts', 'marketer_id');
        bindEq('listing_permits', 'marketer_id');
        bindEq('listing_requests', 'owner_id');
      } else {
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'listing_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner_id',
            value: uid,
          ),
          callback: (_) => _scheduleWorkflowDataRefresh(),
        );
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'market_property_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'requester_id',
            value: uid,
          ),
          callback: (_) => _scheduleWorkflowDataRefresh(),
        );
      }

      if (!_isGuest) {
        bindEq('reservations', 'user_id');
        bindEq('market_request_offers', 'offerer_id');
      }

      ch.subscribe();
      _workflowRtChannel = ch;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('workflow realtime bind failed: $e');
      }
    }
  }

  void _disposeWorkflowRealtimeChannel() {
    _workflowRtDebounce?.cancel();
    _workflowRtDebounce = null;
    try {
      _workflowRtChannel?.unsubscribe();
    } catch (_) {}
    _workflowRtChannel = null;
  }

  // =========================
  // init / dispose
  // =========================
  void _hydrateAccountRoleFromCache() {
    final uid = _sb.auth.currentUser?.id ?? '';
    final snap = AccountRoleCache.snapshot;
    if (snap != null &&
        snap.userId.isNotEmpty &&
        uid.isNotEmpty &&
        snap.userId != uid) {
      unawaited(AccountRoleCache.clear());
      return;
    }
    if (uid.isEmpty || snap == null || snap.userId != uid) return;
    _accountType = snap.accountType.trim();
    if (_accountType.isEmpty) _accountType = 'user';
    _verified = snap.verified;
    _accountRoleLoaded = true;
    _orgNavResolved = snap.orgNavResolved;
    _orgNavIsOwner = snap.orgNavIsOwner;
    _orgMembershipPermissions = snap.orgPermissions;
  }

  Future<void> _hydrateGreetingNameCache() async {
    if (_isGuest || _uid.isEmpty) return;
    final mem = DashboardGreetingCache.memoryFor(_uid);
    if (mem != null && mem.isNotEmpty) {
      _greetingNameCache = mem;
    }
    final cached = await DashboardGreetingCache.read(_uid);
    if (!mounted) return;
    if (cached != null && cached.isNotEmpty && cached != _greetingNameCache) {
      setState(() => _greetingNameCache = cached);
    }
    // جلب الملف الشخصي فوراً (لا تنتظر دفعة الإشعارات).
    unawaited(_warmOwnProfileForGreeting());
  }

  /// تسخين إدارتي في الخلفية بعد جاهزية الدور — يقلّل انتظار أول فتح.
  Future<void> _prefetchMyDeskWarm() async {
    if (_isGuest || _uid.isEmpty) return;
    try {
      final at = _accountType.trim().toLowerCase();
      final marketing = AppRoleHelper.isMarketingRole(
            AppRoleHelper.fromAccountType(at),
          ) ||
          AppRoleHelper.isOrgEntity(at) ||
          _orgNavIsOwner ||
          AppRoleHelper.orgPermissionsOpenDeskShell(_orgMembershipPermissions);
      if (!marketing && !AppRoleHelper.isOwnerIndividual(at)) return;
      unawaited(_ensureMyAdsHubDataLoaded());
      final svc = OrgTeamService(_sb);
      if (AppRoleHelper.isOrgEntity(at) ||
          AppRoleHelper.isMarketingRole(
            AppRoleHelper.fromAccountType(at),
          ) ||
          _orgNavIsOwner) {
        await svc.ensureMyOrgUnit().timeout(const Duration(seconds: 8));
        await svc.myOrgContext().timeout(const Duration(seconds: 8));
      }
    } catch (_) {}
  }

  Future<void> _warmOwnProfileForGreeting() async {
    if (_isGuest || _uid.isEmpty) return;
    try {
      await _fetchProfilesByUserIds([_uid]);
      if (!mounted) return;
      final name = _displayNameFromProfile(_profileCache[_uid]).trim();
      if (name.isEmpty) return;
      unawaited(DashboardGreetingCache.save(_uid, name));
      if (name != _greetingNameCache) {
        setState(() => _greetingNameCache = name);
      }
      final av = (_profileCache[_uid]?['avatar_url'] ?? '').toString().trim();
      ProfileAvatarHub.publish(_uid, av);
    } catch (_) {}
  }

  bool _onDashboardCommandKey(KeyEvent event) {
    if (!dashboardCommandPaletteKey(event) || !mounted) return false;
    if (_commandPaletteOpen) {
      Navigator.of(context, rootNavigator: true).maybePop();
      return true;
    }
    unawaited(_openCommandPalette());
    return true;
  }

  void _jumpDashboardTab(int tab) {
    if (!mounted || tab < 0 || tab >= _kDashboardTabCount) return;
    final fromTab = _tabIndex;
    if (_tabIndex != tab) {
      setState(() {
        _arriveClean = true;
        _dashboardTabWriteAllowed = true;
        _previousDashboardTabIndex = _tabIndex;
        _tabIndex = tab;
        _bottomNavTransientIndex = null;
        _webVisitedTabs.add(tab);
        if (tab == 3 && fromTab != 3) {
          _cartPaneIndex = dealPaneListings;
          _dealSide = dealSideMine;
          _dealAsset = dealAssetListings;
        }
      });
    }
    if (tab == 0) _scrollHomeFeedToTop();
    if (tab == 1) {
      _focusMyPageFirstSubTab();
      unawaited(_ensureMyAdsHubDataLoaded());
    }
  }

  Future<void> _openCommandPalette() async {
    if (_commandPaletteOpen || !mounted || _isGuest) return;
    _commandPaletteOpen = true;
    final isAr = _isArabic;
    try {
      await showDashboardCommandPalette(
        context: context,
        isAr: isAr,
        commands: [
          DashboardCommand(
            titleAr: 'الرئيسية',
            titleEn: 'Home',
            hintAr: 'بطاقات الإعلانات والطلبات',
            hintEn: 'Listing and request cards',
            icon: Icons.home_outlined,
            onTap: () => _jumpDashboardTab(0),
          ),
          DashboardCommand(
            titleAr: 'صفحتي',
            titleEn: 'My page',
            hintAr: 'عروضك وطلباتك ومراحلها',
            hintEn: 'Your offers, requests, and stages',
            icon: Icons.dashboard_customize_outlined,
            onTap: () => _jumpDashboardTab(1),
          ),
          DashboardCommand(
            titleAr: 'طلباتي',
            titleEn: 'My submissions',
            hintAr: 'ما قدّمته من إعلانات وطلبات',
            hintEn: 'Listings and requests you submitted',
            icon: Icons.inventory_2_outlined,
            onTap: () => _jumpDashboardTab(2),
          ),
          DashboardCommand(
            titleAr: 'الصفقات',
            titleEn: 'Deals',
            hintAr: 'السلة والعروض الواردة',
            hintEn: 'Cart and incoming offers',
            icon: Icons.shopping_bag_outlined,
            onTap: () => _jumpDashboardTab(3),
          ),
          DashboardCommand(
            titleAr: 'الدعم',
            titleEn: 'Support',
            hintAr: 'تذكرة أو متابعة',
            hintEn: 'Open or follow a ticket',
            icon: appGlyph(Icons.support_agent_outlined),
            onTap: () => unawaited(_openSupportHubOverlay()),
          ),
          DashboardCommand(
            titleAr: 'الإعدادات',
            titleEn: 'Settings',
            hintAr: 'الحساب والأمان والمظهر',
            hintEn: 'Account, security, and appearance',
            icon: Icons.settings_outlined,
            onTap: () => unawaited(_openSettings()),
          ),
          DashboardCommand(
            titleAr: 'الخريطة',
            titleEn: 'Map',
            hintAr: 'الإعلانات والطلبات على الخريطة',
            hintEn: 'Listings and requests on the map',
            icon: Icons.map_outlined,
            onTap: () => unawaited(_openMapDiscovery()),
          ),
        ],
      );
    } finally {
      _commandPaletteOpen = false;
    }
  }

  String _resolvedGreetingDisplayName() {
    final fromProfile = _displayNameFromProfile(_profileCache[_uid]).trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    return _greetingNameCache.trim();
  }

  /// سابقاً كان يضبط الصلاحيات «محمّلة» بنوع افتراضي user فيُخفي إدارتي/إعلاناتي.
  /// التبويبات تبقى متفائلة حتى [_loadAccountRole] الحقيقي.
  void _primeWebAccountRoleForInteraction() {}

  void _onDashboardDeepLinkPending() {
    final row = InAppDashboardDeepLink.pending.value;
    if (row == null || !mounted) return;
    InAppDashboardDeepLink.pending.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_onNotificationTap(Map<String, dynamic>.from(row)));
    });
  }

  @override
  void initState() {
    super.initState();
    _restorePinnedDashboardTab();

    WebInAppNav.nestedNavigatorKey = _dashboardBodyNavKey;
    WebInAppNav.popNested = _popDashboardBodyRoute;
    DashboardReturnMemory.readTab = () => mounted ? _tabIndex : null;
    DashboardReturnMemory.writeTab = _applyReturnedDashboardTab;
    DashboardReturnMemory.readPlace =
        () => mounted ? _dashboardReturnPlace() : null;
    DashboardReturnMemory.writePlace = _applyReturnedDashboardPlace;
    SafeOverlayPop.nestedNavigatorKey = _dashboardBodyNavKey;
    SafeOverlayPop.popNested = _popDashboardBodyRoute;
    SafeOverlayPop.canPopNested =
        () => _dashboardBodyNavKey.currentState?.canPop() ?? false;

    _lastAuthUserId = _sb.auth.currentUser?.id;
    _hydrateAccountRoleFromCache();
    unawaited(_hydrateGreetingNameCache());
    HardwareKeyboard.instance.addHandler(_onDashboardCommandKey);
    _homeSearchCtrl.text = _searchQuery;

    langNotifier.addListener(_onLiveAppearanceChanged);
    themeModeNotifier.addListener(_onLiveAppearanceChanged);
    accentSeedNotifier.addListener(_onLiveAppearanceChanged);

    _ensureSubTabControllers();
    unawaited(_refreshOrgJoinRequestBadge());
    _ensureOrgJoinBadgePolling();

    unawaited(touchWebSessionActivity());
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      listenDocumentVisibilityHidden(() {
        _lastAppHiddenAt = DateTime.now();
      });
      listenDocumentVisibilityShown(() {
        if (mounted) _onAppSurfaceEntered();
      });
    }
    if (context.read<AppSession>().isGuest) {
      unawaited(touchWebGuestActivity());
    }

    InAppNotificationHub.onInboxInvalidate = () {
      if (!mounted) return;
      unawaited(_loadNotifications());
      if (!_isGuest) {
        unawaited(_loadOwnerRequestsBuckets(force: true, silent: true));
      }
    };
    InAppNotificationHub.onMarkedRead = (id) {
      if (!mounted || id.isEmpty) return;
      var changed = false;
      for (final row in _notifications) {
        if ((row['id'] ?? '').toString() != id) continue;
        if (row['is_read'] == true) continue;
        row['is_read'] = true;
        changed = true;
      }
      if (!changed) return;
      setState(() {
        if (_unreadNotificationsCount > 0) _unreadNotificationsCount--;
      });
    };

    InAppDashboardDeepLink.pending.addListener(_onDashboardDeepLinkPending);
    if (kIsWeb) {
      _notificationPoll ??= Timer.periodic(const Duration(seconds: 8), (_) {
        if (!mounted || _isGuest || _uid.isEmpty) return;
        unawaited(_loadNotifications());
      });
    } else {
      _ensureChatBadgeRealtime();
    }

    MarketingWorkflowHub.bucketsRevision
        .addListener(_onMarketingWorkflowBucketsRevision);

    unawaited(_loadDashboardGesturePreferences());

    if (kIsWeb) {
      AppWebSoftRefresh.register(() async {
        if (!mounted) return;
        // لا تحجب الواجهة عند العودة من الخلفية / F5 — حدّث في الخلفية فوراً.
        unawaited(_reloadAll(silent: true));
        unawaited(PresenceHeartbeatService.ping(_sb));
        unawaited(_refreshAppAudienceOnlineApprox());
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (DashboardReturnMemory.blocks(_tabIndex)) {
        setState(_restorePinnedDashboardTab);
      }
      if (kIsWeb) _applyWebDashboardTabFromUrl();
      unawaited(_maybeWarmUpWebLocationPermission());
      await _runInitialLoad();
      if (!mounted) return;
      unawaited(ListingDeepLink.openIfQueued(context, lang: widget.lang));
      await _runLoggedInFirstRunPrompts();
      if (!mounted) return;
      unawaited(_refreshAppAudienceOnlineApprox());
      _appAudiencePollTimer?.cancel();
      _appAudiencePollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (!mounted) return;
        unawaited(_refreshAppAudienceOnlineApprox());
      });

      _presenceHeartbeatTimer?.cancel();
      _presenceHeartbeatTimer =
          Timer.periodic(const Duration(seconds: 55), (_) {
        if (!mounted) return;
        unawaited(PresenceHeartbeatService.ping(_sb));
      });
      _greetingTimer?.cancel();
      _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
      unawaited(PresenceHeartbeatService.ping(_sb));
    });

    unawaited(_loadPackageVersionLine());

    _authSub = _sb.auth.onAuthStateChange.listen((data) async {
      if (!mounted) return;
      if (data.event == AuthChangeEvent.tokenRefreshed) return;
      _handleAuthReloadIfNeeded(event: data.event);
    });
  }

  Future<void> _runWebBootstrapAfterFirstFrame() async {
    if (!mounted) return;
    WebBootstrapDiag.log('dashboard.bootstrap', 'first frame');
    if (kIsWeb) {
      WebInteractionRecovery.dismissStuckOverlaysOnce();
    }
    if (kIsWeb && !WebDashboardBootstrapGuard.tryStart()) {
      // ثانوية دائماً: لا تحميل مزدوج (كان يفرّغ الرئيسية ويجمّد التبويبات).
      WebBootstrapDiag.warn(
        'dashboard.bootstrap',
        'duplicate instance — abort load',
      );
      return;
    }
    _primeWebAccountRoleForInteraction();
    _applyWebDashboardTabFromUrl();
    await _webYieldUi();

    _ensureSubTabControllers();
    unawaited(_refreshOrgJoinRequestBadge());
    _ensureOrgJoinBadgePolling();

    unawaited(touchWebSessionActivity());
    if (_isGuest) {
      unawaited(touchWebGuestActivity());
    }

    InAppNotificationHub.onInboxInvalidate = () {
      if (!mounted) return;
      unawaited(_loadNotifications());
      if (!_isGuest) {
        unawaited(_loadOwnerRequestsBuckets(force: true, silent: true));
      }
    };
    InAppNotificationHub.onMarkedRead = (id) {
      if (!mounted || id.isEmpty) return;
      var changed = false;
      for (final row in _notifications) {
        if ((row['id'] ?? '').toString() != id) continue;
        if (row['is_read'] == true) continue;
        row['is_read'] = true;
        changed = true;
      }
      if (!changed) return;
      setState(() {
        if (_unreadNotificationsCount > 0) _unreadNotificationsCount--;
      });
    };

    InAppDashboardDeepLink.pending.addListener(_onDashboardDeepLinkPending);
    if (kIsWeb) {
      _notificationPoll ??= Timer.periodic(const Duration(seconds: 8), (_) {
        if (!mounted || _isGuest || _uid.isEmpty) return;
        unawaited(_loadNotifications());
      });
    } else {
      _ensureChatBadgeRealtime();
    }

    MarketingWorkflowHub.bucketsRevision
        .addListener(_onMarketingWorkflowBucketsRevision);

    unawaited(_loadDashboardGesturePreferences());
    unawaited(_loadPackageVersionLine());

    if (kIsWeb) {
      AppWebSoftRefresh.register(() async {
        if (!mounted) return;
        // لا تحجب الواجهة عند العودة من الخلفية / F5 — حدّث في الخلفية فوراً.
        unawaited(_reloadAll(silent: true));
        unawaited(PresenceHeartbeatService.ping(_sb));
        unawaited(_refreshAppAudienceOnlineApprox());
      });
    }

    await _runInitialLoad();
    if (!mounted) return;
    await _webYieldUi();
    WebBootstrapDiag.log('dashboard.bootstrap', 'initial load finished');
    // لا إعادة feed.cache هنا — [_runInitialLoad] جدولها مرة واحدة.

    unawaited(ListingDeepLink.openIfQueued(context, lang: widget.lang));
    // بعد اكتمال الرئيسية — لا ننافس طلبات التحميل بـ get_active_legal_version.
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (!mounted) return;
      unawaited(_runLoggedInFirstRunPrompts());
    });

    _appAudiencePollTimer?.cancel();
    _appAudiencePollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted) return;
      unawaited(_refreshAppAudienceOnlineApprox());
    });
    unawaited(_refreshAppAudienceOnlineApprox());

    _authSub = _sb.auth.onAuthStateChange.listen((data) async {
      if (!mounted) return;
      if (data.event == AuthChangeEvent.tokenRefreshed) return;
      _handleAuthReloadIfNeeded(event: data.event);
    });
  }

  Widget _webTabSlot(int index, Widget child) {
    return KeyedSubtree(
      key: ValueKey<String>('web-tab-$index'),
      child: child,
    );
  }

  List<Widget> _buildWebTabChildren({
    required List<Property> homeItems,
    required List<MarketPropertyRequestRow> homeRequestsFiltered,
    required int homeLoadedPropertyRows,
  }) {
    Widget slot(int i, Widget Function() build) {
      if (!_webVisitedTabs.contains(i)) {
        return _webTabSlot(i, const SizedBox.shrink());
      }
      return _webTabSlot(i, build());
    }

    return <Widget>[
      slot(
        0,
        () => _buildHomeBody(
          homeItems,
          homeRequestsFiltered,
          loadedPropertyRows: homeLoadedPropertyRows,
          loadedRequestRows: _marketHomeRequests.length,
        ),
      ),
      slot(1, _buildMyAdsHub),
      slot(2, _buildMySubmissionsBody),
      slot(3, _buildCartBody),
      slot(4, _buildSupportHubBody),
      slot(5, _buildDeskBody),
    ];
  }

  Widget _buildDashboardTabBody({
    required List<Property> homeItems,
    required List<MarketPropertyRequestRow> homeRequestsFiltered,
    required int homeLoadedPropertyRows,
  }) {
    // IndexedStack ذكي على كل المنصات: لا تُهدم صفحتي عند مغادرة التبويب والعودة.
    _webVisitedTabs.add(_tabIndex);
    if (_webTabChildren != null &&
        _webTabChildren!.length != _kDashboardTabCount) {
      _webTabChildren = null;
      _webMaterializedTabs.clear();
    }
    final feedSig = Object.hash(
      Object.hash(
        _nestedDashboardFeedCacheBuiltKey,
        _searchQuery,
        homeItems.length,
        homeRequestsFiltered.length,
        homeLoadedPropertyRows,
        _marketHomeRequests.length,
        _nestedDashboardMixedEntries.length,
        _errorHome,
        _homeFeedKind,
        _homeFeedDataEpoch,
        _homeRevealOwnPropertyId,
        _homeRevealOwnMarketRequestId,
        _marketRequestIdsPreviouslyOffered.length,
        _homeShowHiddenOnly,
        _paidPriorityOnlyFilter,
        homeItems.isEmpty ? 0 : identityHashCode(homeItems.first),
        homeRequestsFiltered.isEmpty
            ? 0
            : identityHashCode(homeRequestsFiltered.first),
      ),
      Object.hash(
        _loadingHome,
        _loadingMarketRequests,
        _homeFeedIdentityReady,
        _lastHomeFetch == null,
        _errorMarketRequests,
      ),
    );
    final feedChanged = _webTabChildrenFeedSig != feedSig;
    // بيانات إعلاناتي/طلباتي — منفصلة عن عاصفة home.paint.
    final hubSig = Object.hash(
      Object.hash(
        _mine.length,
        _offers.length,
        _loadingMine,
        _loadingMarketing,
        _loadingOwnerRequests,
        _accountType,
        _myAdsHubDataLoadStarted,
        _errorMine,
        _hasMarketingData,
        _hasOwnerRequestsData,
        _mkInvites.length,
        _mkOffers.length,
        _mkContracts.length,
        _mkPermits.length,
        _mkPublished.length,
        _ownerListingRequests.length,
        // لا تُدخل identityHashCode لكنترولر التبويب — إعادة إنشائه كانت تهدم الـ hub وتسبب Null check.
        _usesMarketerMyPageHub,
        _hasOwnerRequestsData,
        _marketerPublisherHubMode,
        _mkInvites.isNotEmpty ||
            _mkOffers.isNotEmpty ||
            _mkContracts.isNotEmpty ||
            _mkPermits.isNotEmpty ||
            _mkPublished.isNotEmpty,
      ),
      Object.hashAll([
        _submissionsSearchQuery,
        _submissionsAdvanced.city,
        _submissionsAdvanced.type,
        _submissionsAdvanced.purpose,
        _submissionsAdvanced.sort,
        _submissionsAdvanced.homeKind,
        _submissionsAdvanced.priceMin,
        _submissionsAdvanced.priceMax,
        _myPageAdvancedFilters.query,
        _myPageAdvancedFilters.sort,
        _cityFilter,
        _typeFilter,
        _purposeFilter,
        _furnishedFilter,
        _priceMinFilter,
        _priceMaxFilter,
        _areaMinFilter,
        _areaMaxFilter,
        _sortBy,
        _paidPriorityOnlyFilter,
        _myPageAdvancedFilters.photoFilter,
        _bucketPaintKey(_mkInvites),
        _bucketPaintKey(_mkOffers),
        _bucketPaintKey(_mkContracts),
        _bucketPaintKey(_mkPermits),
        _bucketPaintKey(_mkPublished),
        _bucketPaintKey(_ownerListingRequests),
        _myPageAdvancedFilters.homeKind,
        _myPageAdvancedFilters.city,
        _myPageAdvancedFilters.type,
        _myPageAdvancedFilters.purpose,
        _marketerPhotographyMarketFilter,
        _myPageRoleKind,
      ]),
    );
    final hubChanged = _webTabChildrenHubSig != hubSig;
    final cartSig = Object.hashAll([
      _cart.length,
      _cartCount,
      _loadingCart,
      _errorCart,
      _completedCart.length,
      _completedMarketOffersForCart.length,
      _incomingListingReservationsForCart.length,
      _incomingMarketOffersOnMine.length,
      _completedOwnedMarketRequests.length,
      _cartPaneIndex,
      _incomingDealSortNewest,
      _dealsTypeFilter,
      _dealsSortFilter,
      _dealsOngoingStatusFilter,
      _dealsExclusionRoleFilter,
      _myPendingMarketOffersForCart.length,
      _myArchivedMarketOffersForCart.length,
      _marketRequestIdsWithMyPendingOffer.length,
      _homeFeedDataEpoch,
      _cart.isEmpty ? 0 : identityHashCode(_cart.first),
      _myPendingMarketOffersForCart.isEmpty
          ? 0
          : identityHashCode(_myPendingMarketOffersForCart.first),
    ]);
    final cartChanged = _webTabChildrenCartSig != cartSig;
    final active = _tabIndex.clamp(0, _kDashboardTabCount - 1);
    final tabSwitched = _webBuiltActiveTab != active;
    Widget buildSlot(int i) {
      switch (i) {
        case 1:
          return _webTabSlot(i, _buildMyAdsHub());
        case 2:
          return _webTabSlot(i, _buildMySubmissionsBody());
        case 3:
          return _webTabSlot(i, _buildCartBody());
        case 4:
          return _webTabSlot(i, _buildSupportHubBody());
        case 5:
          return _webTabSlot(i, _buildDeskBody());
        case 0:
        default:
          return _webTabSlot(
            i,
            KeyedSubtree(
              key: ValueKey(_homeFeedKind),
              child: _buildHomeBody(
                homeItems,
                homeRequestsFiltered,
                loadedPropertyRows: homeLoadedPropertyRows,
                loadedRequestRows: _marketHomeRequests.length,
              ),
            ),
          );
      }
    }

    final prev = _webTabChildren;
    final next = List<Widget>.generate(_kDashboardTabCount, (i) {
      if (!_webVisitedTabs.contains(i)) {
        return _webTabSlot(i, const SizedBox.shrink());
      }
      final isActive = i == active;
      if (_holdTabPaint &&
          prev != null &&
          i < prev.length &&
          _webMaterializedTabs.contains(i)) {
        if (i == 0 && feedChanged) _homeSlotStale = true;
        if (i == 3 && cartChanged) _cartSlotStale = true;
        if ((i == 1 || i == 2 || i == 4 || i == 5) && hubChanged) {
          _hubSlotStale.add(i);
        }
        return prev[i];
      }
      if (i == 0) {
        final hasCards = homeItems.isNotEmpty ||
            homeRequestsFiltered.isNotEmpty ||
            _all.isNotEmpty ||
            _marketHomeRequests.isNotEmpty;
        final cardsArrived = _homeSlotWasEmpty && hasCards;
        // لا نُعيد رسم الرئيسية لمجرد الرجوع إليها أو إغلاق صفحة.
        // الرسم يتم عند تغيّر البيانات، أو عندما كانت هياكل ووصلت البطاقات.
        if (prev == null ||
            !_webMaterializedTabs.contains(0) ||
            (isActive &&
                (feedChanged ||
                    cardsArrived ||
                    (tabSwitched && _homeSlotStale)))) {
          _homeSlotStale = false;
          _webMaterializedTabs.add(0);
          _homeSlotWasEmpty = !hasCards;
          return buildSlot(0);
        }
        return prev[0];
      }
      // صفقاتي: توقيع مستقل — تغيّر السلة/العروض لا يمر عبر hubSig فكان التبويب يبقى فارغاً.
      if (i == 3) {
        if (cartChanged ||
            prev == null ||
            !_webMaterializedTabs.contains(3) ||
            (isActive && tabSwitched && (_cartSlotStale || cartChanged))) {
          _cartSlotStale = false;
          _webMaterializedTabs.add(3);
          return buildSlot(3);
        }
        if (prev.length > 3) return prev[3];
        return buildSlot(3);
      }
      // صفحتي/طلباتي/الدعم/إدارتي: الإبقاء على المثيل عند العودة — بلا وميض تحميل.
      if (i == 1 || i == 2 || i == 4 || i == 5) {
        if (hubChanged ||
            prev == null ||
            !_webMaterializedTabs.contains(i) ||
            (isActive && tabSwitched && _hubSlotStale.contains(i))) {
          _hubSlotStale.remove(i);
          _webMaterializedTabs.add(i);
          return buildSlot(i);
        }
        if (i < prev.length) return prev[i];
        return buildSlot(i);
      }
      if (isActive) {
        _webMaterializedTabs.add(i);
        return buildSlot(i);
      }
      return _webTabSlot(i, const SizedBox.shrink());
    });
    final homePainted =
        next.isNotEmpty && prev != null && !identical(next[0], prev[0]);
    if (_holdTabPaint || homePainted || prev == null || !feedChanged) {
      _webTabChildrenFeedSig = feedSig;
    }
    _webTabChildrenHubSig = hubSig;
    _webTabChildrenCartSig = cartSig;
    _webBuiltActiveTab = active;
    _webTabChildren = next;
    return PrimaryScrollController.none(
      child: IndexedStack(
        index: active,
        sizing: StackFit.expand,
        children: _webTabChildren!,
      ),
    );
  }

  Future<void> _loadDashboardGesturePreferences() async {
    final values = await Future.wait<bool>([
      AppGesturePreferences.swipeBackEnabled(),
      AppGesturePreferences.edgeOnlySwipeBack(),
      AppGesturePreferences.keyboardBackEnabled(),
    ]);
    if (!mounted) return;
    setState(() {
      _swipeBackEnabled = values[0];
      _edgeOnlySwipeBack = values[1];
      _keyboardBackEnabled = values[2];
    });
  }

  Future<void> _loadPackageVersionLine() async {
    try {
      final p = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _packageVersionLine = '${p.version} (${p.buildNumber})';
      });
    } catch (_) {}
  }

  void _showGuestAboutAppDialog() {
    AppAboutCredits.show(
      context,
      isAr: _isArabic,
      versionLine: _packageVersionLine,
    );
  }

  bool _dashboardCanGoBack() =>
      _dashboardBodyNavKey.currentState?.canPop() ?? false;

  bool get _isMainShellHubRoute {
    if (_nestedRouteNameStack.isNotEmpty) {
      return DashboardEmbeddedRoute.isMainShellHub(_nestedRouteNameStack.last);
    }
    // احتياط إن فُرغت كدسة الأسماء أثناء إعادة البناء.
    return _isHubShellTitle(_nestedShellTitle);
  }

  bool _isHubShellTitle(String? title) {
    final t = (title ?? '').trim();
    if (t.startsWith('الاشتراكات') ||
        t.toLowerCase().startsWith('subscription')) {
      return true;
    }
    switch (t) {
      case 'الإعدادات':
      case 'Settings':
      case 'المفضلة':
      case 'Favorites':
      case 'إدارتي':
      case 'My desk':
      case 'رؤى السوق':
      case 'Market insights':
      case 'الإشعارات':
      case 'Notifications':
        return true;
      default:
        return false;
    }
  }

  String? _nestedTitleForRouteSettings(RouteSettings settings) {
    final n = (settings.name ?? '').trim();
    if (n.isEmpty) return null;
    if (n == '/dashboard/settings') {
      return _isArabic ? 'الإعدادات' : 'Settings';
    }
    if (n == '/dashboard/subscriptions') {
      return AppLocalizations.of(context)?.subscriptionsTitle ??
          (_isArabic ? 'الاشتراكات' : 'Subscriptions');
    }
    if (n == AppRoutes.marketInsights) {
      return AppLocalizations.of(context)?.marketInsightsTitle ??
          (_isArabic ? 'رؤى السوق' : 'Market insights');
    }
    if (n == '/desk/organization' || n == '/desk/owner') {
      return _isArabic ? 'إدارتي' : 'My desk';
    }
    if (n == '/dashboard/favorites') {
      return AppLocalizations.of(context)?.navFavorites ??
          (_isArabic ? 'المفضلة' : 'Favorites');
    }
    if (n == AppRoutes.inAppNotifications || n.contains('communication')) {
      return _isArabic ? 'الإشعارات' : 'Notifications';
    }
    return null;
  }

  void _syncNestedShellTitleFromNavigator() {
    if (!mounted) return;
    final canPop = _dashboardBodyNavKey.currentState?.canPop() ?? false;
    if (!canPop) {
      final hadChrome = _nestedShellTitle != null ||
          _nestedTitleStack.isNotEmpty ||
          _nestedRouteNameStack.isNotEmpty;
      _nestedTitleStack.clear();
      _nestedRouteNameStack.clear();
      if (hadChrome && _nestedShellTitle != null) {
        setState(() => _nestedShellTitle = null);
      }
      return;
    }
    final nextTitle = _nestedTitleStack.isEmpty ? null : _nestedTitleStack.last;
    if (nextTitle == _nestedShellTitle) return;
    setState(() => _nestedShellTitle = nextTitle);
  }

  int _bucketPaintKey(List<Map<String, dynamic>> rows) {
    var hash = rows.length;
    final take = rows.length < 16 ? rows.length : 16;
    for (var i = 0; i < take; i++) {
      final row = rows[i];
      hash = Object.hash(
        hash,
        row['id'] ?? row['request_id'] ?? row['property_id'],
        row['status'] ?? row['request_status'],
        row['updated_at'],
      );
    }
    return hash;
  }

  bool _onDashboardScrollForBottomNav(ScrollNotification n) {
    if (_dashboardMapRouteOpen || _shortsRouteOpen) {
      _showDashboardChromeImmediately();
      return false;
    }
    if (AppKeyboardInset.isOpen(context)) {
      return false;
    }
    if (n.metrics.axis != Axis.vertical) {
      return false;
    }

    if (n is ScrollStartNotification) {
      final kind = n.dragDetails?.kind;
      _dashboardTouchScrollActive =
          kind != null && ViewportScrollPolicy.isTouchPointerKind(kind);
      return false;
    }

    if (n is ScrollUpdateNotification) {
      // تجاهل تمرير التخطيط/الكيبورد — فقط سحب اللمس يُخفي الشريط.
      if (n.dragDetails == null) return false;
      final kind = n.dragDetails?.kind;
      if (kind != null) {
        _dashboardTouchScrollActive =
            ViewportScrollPolicy.isTouchPointerKind(kind);
      }
      if (!_dashboardTouchScrollActive) return false;

      final delta = n.scrollDelta;
      if (delta == null) return false;
      if (delta > 12) {
        _setDashboardChromeVisible(false);
      } else if (delta < -12) {
        _setDashboardChromeVisible(true);
      }
      return false;
    }

    if (n is ScrollEndNotification) {
      _dashboardTouchScrollActive = false;
    }
    return false;
  }

  void _setDashboardChromeVisible(bool visible) {
    _dashboardChromeRevealTimer?.cancel();
    if (_bottomNavSlideVisible == visible || !mounted) return;
    final last = _lastChromeToggleAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(milliseconds: 280)) {
      return;
    }
    _lastChromeToggleAt = DateTime.now();
    setState(() => _bottomNavSlideVisible = visible);
  }

  void _showDashboardChromeImmediately() {
    _dashboardChromeRevealTimer?.cancel();
    _dashboardTouchScrollActive = false;
    _lastChromeToggleAt = null;
    if (!_bottomNavSlideVisible && mounted) {
      setState(() => _bottomNavSlideVisible = true);
    }
  }

  bool _popDashboardBodyRoute() {
    final bodyNav = _dashboardBodyNavKey.currentState;
    if (bodyNav == null || !bodyNav.canPop()) return false;
    bodyNav.pop();
    if (mounted) {
      _showDashboardChromeImmediately();
    }
    return true;
  }

  bool _handleDashboardBack() {
    // X / رجوع: طبقة واحدة فقط — لا تُبدّل تبويب صفحتي إلى الرئيسية ولا تُحدّث الفيد.
    if (_popDashboardBodyRoute()) return true;
    return SafeOverlayPop.pop(context);
  }

  void _returnToPreviousDashboardTab() {
    final current = _tabIndex;
    final previous = _previousDashboardTabIndex;
    final target = previous == current ? 0 : previous;
    _ss(() {
      _previousDashboardTabIndex = current;
      _tabIndex = target;
      _bottomNavTransientIndex = null;
      if (kIsWeb) _webVisitedTabs.add(target);
    });
  }

  /// شورتز بملء الشاشة — خارج فلاتر الكل/طلبات/إعلانات.
  List<HomeShortsItem> _collectShortsItems() {
    var listings = _nestedDashboardHomeItems.isNotEmpty
        ? List<Property>.from(_nestedDashboardHomeItems)
        : List<Property>.from(_all);
    var requests = _nestedDashboardHomeRequests.isNotEmpty
        ? List<MarketPropertyRequestRow>.from(_nestedDashboardHomeRequests)
        : List<MarketPropertyRequestRow>.from(_marketHomeRequests);

    final mineProps = _propertiesOwnedOrPublishedByMe();
    final mineReqSource = _myMarketSubmissions.isNotEmpty
        ? _myMarketSubmissions
        : _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList();

    final seenP =
        listings.map((p) => p.id).where((id) => id.isNotEmpty).toSet();
    for (final p in mineProps) {
      if (p.id.isEmpty || seenP.contains(p.id)) continue;
      seenP.add(p.id);
      listings.add(p);
    }
    final seenR =
        requests.map((r) => r.id).where((id) => id.isNotEmpty).toSet();
    for (final r in mineReqSource) {
      if (r.id.isEmpty || seenR.contains(r.id)) continue;
      seenR.add(r.id);
      requests.add(r);
    }

    final dealLocked = <String>{};
    if (!_isGuest && _uid.isNotEmpty) {
      for (final r in _cart) {
        final id = (r['property_id'] ?? '').toString().trim();
        if (id.isNotEmpty) dealLocked.add(id);
      }
      for (final r in _completedCart) {
        final id = (r['property_id'] ?? '').toString().trim();
        if (id.isNotEmpty) dealLocked.add(id);
      }
    }

    final merged = <HomeShortsItem>[
      for (final p in listings)
        if (!dealLocked.contains(p.id)) HomeShortsItem.property(p),
      for (final r in requests) HomeShortsItem.request(r),
    ];
    merged.sort((a, b) => _shortsItemWhen(b).compareTo(_shortsItemWhen(a)));
    return merged;
  }

  DateTime _shortsItemWhen(HomeShortsItem item) {
    final property = item.property;
    if (property != null) return property.displayDate;
    return item.request?.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  Set<String> _collectShortsMineIds() {
    final mineProps = _propertiesOwnedOrPublishedByMe();
    final mineReqSource = _myMarketSubmissions.isNotEmpty
        ? _myMarketSubmissions
        : _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList();
    return {
      for (final p in mineProps)
        if (p.id.isNotEmpty) p.id,
      for (final r in mineReqSource)
        if (r.id.isNotEmpty) r.id,
    };
  }

  Future<void> _maybeResumeShortsSession() async {
    if (!mounted || _shortsRouteOpen) return;
    if (ShortsFeedPrefs.userClosedThisSession) return;
    try {
      final root = Navigator.of(context, rootNavigator: true);
      if (SafeOverlayPop.peekTopName(root) == '/dashboard/shorts') return;
    } catch (_) {}
    try {
      if (!await ShortsFeedPrefs.isSessionActiveFor(
        _uid.isNotEmpty ? _uid : 'guest',
      )) {
        return;
      }
    } catch (_) {
      return;
    }
    unawaited(_openHomeShortsFeed());
  }

  Future<void> _openHomeShortsFeed({int? slotsIndex}) async {
    if (_shortsRouteOpen) return;
    _shortsRouteOpen = true;
    _tabBeforeShorts = _tabIndex;
    ShortsFeedPrefs.clearUserClosed();
    unawaited(ShortsFeedPrefs.setSessionActive(
      true,
      uid: _uid.isNotEmpty ? _uid : 'guest',
    ));
    final items = _collectShortsItems();
    final mineIds = _collectShortsMineIds();
    if (!mounted) {
      _shortsRouteOpen = false;
      _tabBeforeShorts = null;
      return;
    }
    if (slotsIndex != null) {
      setState(() => _bottomNavTransientIndex = slotsIndex);
    }
    try {
      await _pushRootOverlay<void>(
        PageRouteBuilder<void>(
          opaque: true,
          barrierDismissible: false,
          settings: const RouteSettings(name: '/dashboard/shorts'),
          pageBuilder: (_, __, ___) => HomeShortsFeedPage(
            items: items,
            isAr: _isArabic,
            isGuest: _isGuest,
            viewerUserId: _uid,
            favoriteIds: Set<String>.from(_favoriteIds),
            mineIds: mineIds,
            onPeekCatalog: _collectShortsItems,
            onReloadCatalog: () async {
              await _loadHome(force: true, silent: true);
              await _loadMarketHomeRequests(force: true, silent: true);
              if (!_isGuest) {
                try {
                  await _loadCart(force: true);
                } catch (_) {}
              }
              if (!mounted) return const <HomeShortsItem>[];
              return _collectShortsItems();
            },
            onShare: (item) {
              final p = item.property;
              if (p != null) {
                unawaited(_shareListingFromCard(p));
                return;
              }
              final r = item.request;
              if (r != null) unawaited(_shareMarketRequestFromCard(r));
            },
            onToggleFavorite: (id) => unawaited(_toggleFav(id)),
            onRequireLogin: _showLoginDialog,
            onOpenProperty: (p) async {
              await _openDetails(p);
            },
            onOpenRequest: (r) async {
              await _openMarketRequestDetail(r, useRootNavigator: true);
            },
            onCompleteDeal: (item) async {
              final p = item.property;
              if (p != null) {
                await _addToCart(p, preserveTab: true);
                return;
              }
              final r = item.request;
              if (r != null) {
                await _openMarketRequestDetail(
                  r,
                  useRootNavigator: true,
                );
              }
            },
          ),
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );
    } finally {
      _shortsRouteOpen = false;
      final back = _tabBeforeShorts;
      _tabBeforeShorts = null;
      if (mounted &&
          back != null &&
          (_tabIndex != back || _bottomNavTransientIndex != null)) {
        _holdTabPaint = true;
        setState(() {
          _bottomNavTransientIndex = null;
          _tabIndex = back;
          _webVisitedTabs.add(back);
        });
      }
    }
  }

  /// رجوع عند جذر اللوحة: ابقَ داخل المشروع — لا تغادر المتصفح ولا تسجّل خروجاً.
  Future<void> _handleDashboardRootBrowserBack() async {
    return;
  }

  Future<void> _onDashboardPopInvoked(bool didPop) async {
    if (didPop) return;
    if (!mounted) return;
    if (!context.read<AppSession>().hasInternet) return;
    // ويب: سهم المتصفح يمر عبر [WebInAppNav.handleBack] فقط — لا إغلاق مزدوج.
    if (kIsWeb) return;
    if (_handleDashboardBack()) return;
    SafeOverlayPop.pop(context);
  }

  Future<void> _refreshOrgJoinRequestBadge() async {
    if (!mounted) return;
    if (_isGuest || !_orgNavIsOwner) {
      if (_orgPendingJoinCount != 0 && mounted) {
        setState(() => _orgPendingJoinCount = 0);
      }
      return;
    }
    try {
      final n = (await OrgTeamService(_sb).listPendingJoinRequests()).length;
      if (!mounted) return;
      if (n != _orgPendingJoinCount) {
        setState(() => _orgPendingJoinCount = n);
      }
    } catch (_) {}
  }

  void _ensureOrgJoinBadgePolling() {
    _orgJoinBadgeTimer?.cancel();
    _orgJoinBadgeTimer = null;
    if (_isGuest || !_orgNavIsOwner) return;
    _orgJoinBadgeTimer = Timer.periodic(const Duration(minutes: 4), (_) {
      unawaited(_refreshOrgJoinRequestBadge());
    });
  }

  void _handleDashboardSwipeStart(DragStartDetails details) {
    _dashboardSwipeStart = details.globalPosition;
  }

  void _handleDashboardSwipeEnd(DragEndDetails details) {
    if (!_swipeBackEnabled ||
        !AppGesturePreferences.supportsTouchBack ||
        !_dashboardCanGoBack()) {
      return;
    }
    final start = _dashboardSwipeStart;
    _dashboardSwipeStart = null;
    if (start == null) return;
    final width = MediaQuery.sizeOf(context).width;
    if (_edgeOnlySwipeBack && start.dx > 32 && start.dx < width - 32) return;
    if (details.primaryVelocity == null ||
        details.primaryVelocity!.abs() < 220) {
      return;
    }
    AppHaptics.selection();
    _handleDashboardBack();
  }

  KeyEventResult _handleDashboardKeyEvent(FocusNode node, KeyEvent event) {
    if (!_keyboardBackEnabled ||
        !AppGesturePreferences.supportsKeyboardBack ||
        event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.escape &&
        key != LogicalKeyboardKey.browserBack &&
        key != LogicalKeyboardKey.goBack) {
      return KeyEventResult.ignored;
    }
    return (_handleDashboardBack() || SafeOverlayPop.pop(context))
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  Future<void> _maybeWarmUpWebLocationPermission() async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const promptedKey = 'web_location_permission_prompted_v1';
      final alreadyPrompted = prefs.getBool(promptedKey) ?? false;
      if (alreadyPrompted) return;
      await prefs.setBool(promptedKey, true);
      final outcome = await detectMapPickerLocation(isWeb: true);
      final pos = outcome.position;
      if (outcome.status == MapPickerLocateStatus.ok && pos != null) {
        await prefs.setDouble(
            AppConfig.prefPreferredExploreLatKey, pos.latitude);
        await prefs.setDouble(
            AppConfig.prefPreferredExploreLngKey, pos.longitude);
        if (!mounted) return;
        setState(() {
          _myLat = pos.latitude;
          _myLng = pos.longitude;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (identical(WebInAppNav.nestedNavigatorKey, _dashboardBodyNavKey)) {
      WebInAppNav.nestedNavigatorKey = null;
      WebInAppNav.popNested = null;
    }
    if (identical(SafeOverlayPop.popNested, _popDashboardBodyRoute)) {
      SafeOverlayPop.popNested = null;
      SafeOverlayPop.canPopNested = null;
      SafeOverlayPop.nestedNavigatorKey = null;
    }
    if (identical(DashboardReturnMemory.writeTab, _applyReturnedDashboardTab)) {
      DashboardReturnMemory.readTab = null;
      DashboardReturnMemory.writeTab = null;
      DashboardReturnMemory.readPlace = null;
      DashboardReturnMemory.writePlace = null;
      DashboardReturnMemory.clearPin();
    }
    HardwareKeyboard.instance.removeHandler(_onDashboardCommandKey);
    langNotifier.removeListener(_onLiveAppearanceChanged);
    themeModeNotifier.removeListener(_onLiveAppearanceChanged);
    accentSeedNotifier.removeListener(_onLiveAppearanceChanged);
    WidgetsBinding.instance.removeObserver(this);
    MarketingWorkflowHub.bucketsRevision
        .removeListener(_onMarketingWorkflowBucketsRevision);
    _disposeWorkflowRealtimeChannel();
    _disposeHomeFeedRealtimeChannel();
    InAppNotificationHub.onInboxInvalidate = null;
    InAppNotificationHub.onMarkedRead = null;
    InAppDashboardDeepLink.pending.removeListener(_onDashboardDeepLinkPending);
    _notificationPoll?.cancel();
    _chatBadgeChannel?.unsubscribe();
    _chatBadgeChannel = null;
    _debounce?.cancel();
    _feedCacheRebuildDebounce?.cancel();
    _advancedSearchDraftTimer?.cancel();
    _appAudiencePollTimer?.cancel();
    _presenceHeartbeatTimer?.cancel();
    _greetingTimer?.cancel();
    _permitLaneTimer?.cancel();
    _authSub?.cancel();
    _orgJoinBadgeTimer?.cancel();
    _dashboardChromeRevealTimer?.cancel();
    _homeSearchCtrl.dispose();
    _myPageSearchCtrl.dispose();
    _submissionsSearchCtrl.dispose();
    _filterChipsHScrollCtrl.dispose();
    _homeFeedScrollCtrl.dispose();
    _dashboardOnboardingBackdropScroll.dispose();
    _ownerTabsCtrl?.dispose();
    _marketerTabsCtrl?.dispose();
    _myPageRoleTabsCtrl?.dispose();
    // ويب: بعد الخروج/تبديل الضيف يُسمح لـ UserDashboard التالي بالـ bootstrap.
    if (kIsWeb) {
      AppWebSoftRefresh.unregister();
      WebDashboardBootstrapGuard.reset();
    }
    super.dispose();
  }

  /// المحتوى الرئيسي للوحة (تحت AppBar) داخل أول مسار في [_dashboardBodyNavKey].
  Widget _buildDashboardRootStack({
    required AppLocalizations l10n,
    required List<Property> homeItems,
    required int mySubmissionsCount,
    required List<MarketPropertyRequestRow> homeRequestsFiltered,
    int? mixedHomeTimelineCount,
    required int homeLoadedPropertyRows,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        SafeArea(
          // الشريط السفلي منفصل في Scaffold — لا تُضاعف المساحة الآمنة السفلية فوقه.
          bottom: false,
          child: Column(
            children: [
              if (_tabIndex == 0 || _tabIndex == 1 || _tabIndex == 2)
                KeyedSubtree(
                  key: _tourFiltersTargetKey,
                  child: _buildTopFilters(
                    // الرئيسية فقط: الكل / الطلبات / الإعلانات.
                    // صفحتي وطلباتي/إعلاناتي: بحث + تحديث + متقدم (بدون تبويبات الرئيسية).
                    compactForMyPage: _tabIndex == 1 || _tabIndex == 2,
                    onRefresh: () async {
                      if (_tabIndex == 1) {
                        await _refreshCurrentMyPageRole();
                      } else if (_tabIndex == 2) {
                        await Future.wait([
                          _loadMineAndOffers(force: true, silent: true),
                          _loadMyMarketSubmissions(force: true, silent: true),
                        ]);
                      } else {
                        await Future.wait([
                          _loadHome(
                            force: true,
                            silent: true,
                            userInitiated: true,
                          ),
                          _loadMarketHomeRequests(force: true, silent: true),
                        ]);
                      }
                    },
                    showResultCount: _tabIndex == 0,
                    resultCount: _tabIndex == 0
                        ? (_homeFeedKind == HomeFeedKind.listings
                            ? homeItems.length
                            : _homeFeedKind == HomeFeedKind.requests
                                ? homeRequestsFiltered.length
                                : homeItems.length +
                                    homeRequestsFiltered.length)
                        : _tabIndex == 2
                            ? mySubmissionsCount
                            : 0,
                  ),
                ),
              Expanded(
                // ويب: IndexedStack ذكي (لا يهدم إعلاناتي مع كل home.paint).
                // KeyedSubtree(tabIndex) السابق كان يعيد بناء الجسم بالكامل → عاصفة + Uncaught Error.
                child: _buildDashboardTabBody(
                  homeItems: homeItems,
                  homeRequestsFiltered: homeRequestsFiltered,
                  homeLoadedPropertyRows: homeLoadedPropertyRows,
                ),
              ),
            ],
          ),
        ),
        if (_feedFilterBusy &&
            (_tabIndex == 0 || _tabIndex == 1 || _tabIndex == 2))
          Positioned.directional(
            textDirection: Directionality.of(context),
            end: 14,
            bottom: MediaQuery.viewPaddingOf(context).bottom + 12,
            child: IgnorePointer(
              child: Material(
                elevation: 8,
                shadowColor: Colors.black38,
                shape: const CircleBorder(),
                color: Theme.of(context).colorScheme.surface,
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _brandPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// جسم التبويبات داخل [Navigator] — يُستدعى من [Builder] تحت المسار حتى يُحدَّث بعد [_loadHome].
  /// (بدون ذلك يبقى [onGenerateInitialRoutes] ببناء أول إطار فقط وقوائم فارغة للأبد على الويب/الجوال.)
  Widget _buildNestedDashboardBody(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // الفلترة ثقيلة. لا تُعاد عند تبديل التبويب أو نبض الحضور إن لم تتغيّر المدخلات.
    final shownKey = Object.hash(
      _nestedDashboardFeedCacheKey(),
      _homeRevealOwnPropertyId,
      _homeRevealOwnMarketRequestId,
    );
    // بطاقات الرئيسية تُفلتر فقط وهي ظاهرة. إغلاق صفحة من تبويب آخر كان
    // يعيد الفلترة على خيط النقرة فيجمّد زر النقاط ويومض تحديث الرئيسية.
    if (_tabIndex == 0 && _shownDashboardFeedKey != shownKey) {
      final homePropertyPool = _mergedHomePropertyPool();
      final filteredItems = _applyHiddenFeedFilterToProperties(
        filterListDashboard(
          homePropertyPool,
          excludePropertiesInCart: !_isGuest && _uid.isNotEmpty,
          homeDiscoveryListingCardsOnly: true,
        ),
      );
      final filteredRequests = _applyHiddenFeedFilterToRequests(
        filterMarketRequests(
          _isGuest || _uid.isEmpty
              ? _marketHomeRequests
              : _marketHomeRequests.where((r) {
                  if (r.requesterId != _uid) return true;
                  return _isFreshPublishRevealRequest(r.id);
                }).toList(),
        ),
      );
      final mixed = buildMixedHomeTimeline(filteredItems, filteredRequests);
      final submissions = buildMixedHomeTimeline(
        filterListDashboard(_mine, excludePropertiesInCart: true),
        _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList(),
      ).length;
      _shownHomeItems = filteredItems;
      _shownHomeRequests = filteredRequests;
      _shownMixed = mixed;
      _shownMySubmissionsCount = submissions;
      _shownHomePoolSize = homePropertyPool.length;
      _shownDashboardFeedKey = shownKey;
      _nestedDashboardHomeItems = filteredItems;
      _nestedDashboardHomeRequests = filteredRequests;
      _nestedDashboardHomePropertyPoolSize = homePropertyPool.length;
      _nestedDashboardMixedEntries = mixed;
      _nestedDashboardMySubmissionsCount = submissions;
      _shownSubmissionsKey = shownKey;
    } else if (_tabIndex == 2 && _shownSubmissionsKey != shownKey) {
      final submissions = buildMixedHomeTimeline(
        filterListDashboard(_mine, excludePropertiesInCart: true),
        _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList(),
      ).length;
      _shownMySubmissionsCount = submissions;
      _nestedDashboardMySubmissionsCount = submissions;
      _shownSubmissionsKey = shownKey;
    }
    final homeItems = _pinRevealedPropertyFirst(_shownHomeItems);
    final homeRequestsFiltered = _pinRevealedRequestFirst(_shownHomeRequests);
    final mixedTimeline = _pinRevealedMixedFirst(_shownMixed);
    final mixedHomeCount = _tabIndex == 0 && _homeFeedKind == HomeFeedKind.all
        ? mixedTimeline.length
        : null;
    final mySubmissionsCount = _shownMySubmissionsCount;
    return _buildDashboardRootStack(
      l10n: l10n,
      homeItems: homeItems,
      mySubmissionsCount: mySubmissionsCount,
      homeRequestsFiltered: homeRequestsFiltered,
      mixedHomeTimelineCount: mixedHomeCount,
      homeLoadedPropertyRows: _shownHomePoolSize,
    );
  }

  // =========================
  // BUILD
  // =========================
  PopupMenuItem<String> _dashboardActionMenuItem({
    required String value,
    required IconData icon,
    required String label,
    Color? color,
    bool enabled = true,
    int badge = 0,
  }) {
    final cs = Theme.of(context).colorScheme;
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 20, color: color ?? cs.primary),
              if (badge > 0)
                PositionedDirectional(
                  top: -7,
                  end: -7,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: cs.error,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        color: cs.onError,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: enabled ? null : cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dashboardActionsMenu(AppLocalizations l10n, ColorScheme cs) {
    return PopupMenuButton<String>(
      tooltip: _isArabic ? 'الخيارات' : 'Options',
      useRootNavigator: true,
      requestFocus: false,
      position: PopupMenuPosition.under,
      popUpAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 180),
        reverseDuration: Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      icon: Icon(Icons.more_vert_rounded, color: cs.primary),
      onSelected: (value) {
        AppRefreshBlockingOverlay.dismiss();
        AppHaptics.light();
        switch (value) {
          case 'about_app':
            _showGuestAboutAppDialog();
            break;
          case 'market':
            unawaited(_openMarketInsights());
            break;
          case 'favorites':
            if (_isGuest) {
              _showLoginDialog();
            } else {
              unawaited(_openFavoritesFromAppBar());
            }
            break;
          case 'settings':
            if (_isGuest) {
              _showLoginDialog();
            } else {
              unawaited(_openSettings());
            }
            break;
          case 'reports_dashboard':
            if (_isGuest) {
              _showLoginDialog();
            } else {
              final can = OrgPermissionManager.can(
                    _orgMembershipPermissions,
                    OrgPermissionKeys.viewReports,
                  ) ||
                  OrgPermissionManager.can(
                    _orgMembershipPermissions,
                    OrgPermissionKeys.viewAnalytics,
                  );
              if (!can) {
                AppHaptics.heavy();
                AppNotice.offer(
                  context,
                  SnackBar(
                    content: Text(
                      _isArabic
                          ? 'لا تملك صلاحية التقارير.'
                          : 'No permission to view reports.',
                    ),
                  ),
                );
                break;
              }
              unawaited(_pushBody<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const ReportsDashboardScreen(),
                ),
              ));
            }
            break;
          case 'subscriptions_hub':
            if (_isGuest) {
              _showLoginDialog();
            } else {
              _openSubscriptionsHub(initialIndex: 0);
            }
            break;
          case 'login':
            _navigateToLogin();
            break;
          case 'logout':
            unawaited(_logout());
            break;
        }
      },
      itemBuilder: (context) => [
        _dashboardActionMenuItem(
          value: 'about_app',
          icon: Icons.info_outline_rounded,
          label: _isArabic ? 'عن التطبيق' : 'About the app',
        ),
        _dashboardActionMenuItem(
          value: 'market',
          icon: Icons.insights_outlined,
          label: l10n.marketInsightsTitle,
        ),
        if (!_isGuest)
          _dashboardActionMenuItem(
            value: 'favorites',
            icon: Icons.favorite_outline,
            label: l10n.navFavorites,
            color: cs.error,
            badge: _favoriteIds.length,
          ),
        _dashboardActionMenuItem(
          value: 'settings',
          icon: Icons.settings_outlined,
          label: l10n.settingsLabel,
        ),
        if (!_isGuest) ...[
          _dashboardActionMenuItem(
            value: 'subscriptions_hub',
            icon: Icons.subscriptions_outlined,
            label: l10n.subscriptionsMenuHub,
            badge: _subscriptionMenuBadge,
          ),
          if (!(AppRoleHelper.isMarketingAccountType(_accountType) &&
                  OrgPermissionManager.can(
                    _orgMembershipPermissions,
                    OrgPermissionKeys.viewReports,
                  )) &&
              (OrgPermissionManager.can(
                    _orgMembershipPermissions,
                    OrgPermissionKeys.viewReports,
                  ) ||
                  OrgPermissionManager.can(
                    _orgMembershipPermissions,
                    OrgPermissionKeys.viewAnalytics,
                  )))
            _dashboardActionMenuItem(
              value: 'reports_dashboard',
              icon: Icons.assessment_outlined,
              label: _isArabic ? 'التقارير المتقدمة' : 'Reports',
            ),
        ],
        const PopupMenuDivider(),
        if (!_isGuest && _packageVersionLine.isNotEmpty)
          _dashboardActionMenuItem(
            value: '__version_line__',
            icon: appGlyph(Icons.tag_rounded),
            label: _isArabic
                ? 'الإصدار: $_packageVersionLine'
                : 'Version: $_packageVersionLine',
            enabled: false,
          ),
        if (!_isGuest && _packageVersionLine.isNotEmpty)
          const PopupMenuDivider(),
        _dashboardActionMenuItem(
          value: _isGuest ? 'login' : 'logout',
          icon: _isGuest ? Icons.login : Icons.logout,
          label: _isGuest ? l10n.userSignIn : l10n.logoutLabel,
          color: _isGuest ? cs.primary : cs.error,
          enabled: !(_loggingOut && !_isGuest),
        ),
      ],
    );
  }

  Future<void> _openLiveAudienceStatsDialog() async {
    final ar = _isArabic;
    int? online;
    int? guests;
    Object? rpcError;
    unawaited(PresenceHeartbeatService.ping(_sb));
    try {
      final key = await PresenceHeartbeatService.clientKey(_sb);
      final raw = await _sb.rpc(
        'get_app_audience_stats',
        params: {'p_exclude_client_key': key},
      ).timeout(const Duration(seconds: 6));
      if (raw is Map) {
        online = (raw['online_now'] as num?)?.toInt();
        guests = (raw['online_guests'] as num?)?.toInt();
      }
    } catch (e) {
      try {
        final raw = await _sb
            .rpc('get_app_audience_stats')
            .timeout(const Duration(seconds: 6));
        if (raw is Map) {
          online = (raw['online_now'] as num?)?.toInt();
          guests = (raw['online_guests'] as num?)?.toInt();
        }
      } catch (e2) {
        rpcError = e2;
      }
    }
    if (!mounted) return;
    if (online != null) {
      setState(() => _appAudienceOnlineApprox = online);
    }

    final cs = Theme.of(context).colorScheme;
    final title = _audiencePartnersTitle(isAr: ar);
    final grad = LinearGradient(
      begin: AlignmentDirectional.topStart,
      end: AlignmentDirectional.bottomEnd,
      colors: [
        Color.lerp(cs.primaryContainer, cs.surface, 0.35)!,
        Color.lerp(cs.tertiaryContainer, cs.surface, 0.2)!,
      ],
    );

    await showAppDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: grad,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.45),
                ),
                boxShadow: [
                  BoxShadow(
                    blurRadius: 28,
                    offset: const Offset(0, 16),
                    color: Colors.black.withValues(alpha: 0.18),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(
                              appGlyph(Icons.groups_2_rounded),
                              color: cs.primary,
                              size: 26,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  height: 1.15,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (rpcError != null)
                      Text(
                        ar
                            ? 'تعذّر استرجاع الأعداد من الخادم. أعد المحاولة بعد لحظات.'
                            : 'Could not load live counts. Please try again shortly.',
                        style: TextStyle(
                          color: cs.error,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      )
                    else ...[
                      _audienceStatTile(
                        ctx,
                        cs,
                        icon: appGlyph(Icons.online_prediction_rounded),
                        label: _audienceOnlineNowLabel(isAr: ar),
                        value: online?.toString() ?? '—',
                        highlight: true,
                      ),
                      const SizedBox(height: 12),
                      _audienceStatTile(
                        ctx,
                        cs,
                        icon: appGlyph(Icons.person_outline_rounded),
                        label: _audienceGuestsLabel(isAr: ar),
                        value: guests?.toString() ?? '—',
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                          ar ? 'حسناً' : 'OK',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _audienceStatTile(
    BuildContext ctx,
    ColorScheme cs, {
    required IconData icon,
    required String label,
    required String value,
    bool highlight = false,
  }) {
    final bg = highlight
        ? cs.primary.withValues(alpha: 0.12)
        : cs.surface.withValues(alpha: 0.55);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (highlight ? cs.primary : cs.outline)
              .withValues(alpha: highlight ? 0.35 : 0.22),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: cs.primary, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
              ),
            ),
            Text(
              value,
              style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.primary,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashboardLiveAudienceButton(ColorScheme cs) {
    final n = _appAudienceOnlineApprox;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: Tooltip(
        message: _audiencePartnersTitle(isAr: _isArabic),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: cs.primary.withValues(alpha: 0.10),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  AppHaptics.light();
                  unawaited(_openLiveAudienceStatsDialog());
                },
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    appGlyph(Icons.groups_2_rounded),
                    color: cs.primary,
                    size: 22,
                  ),
                ),
              ),
            ),
            if (n != null && n > 0)
              PositionedDirectional(
                end: -2,
                top: -2,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: n > 0 ? cs.error : cs.outline,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: cs.surface, width: 1.2),
                  ),
                  child: Text(
                    n > 99 ? '99+' : '$n',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: n > 0 ? cs.onError : cs.onSurface,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                      height: 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dashboardNotificationsButton(AppLocalizations l10n, ColorScheme cs) {
    final attentionCount = _unreadNotificationsCount + _chatUnreadTotal;

    // لون الجرس ثابت (هوية التطبيق) — الشارة الحمراء وحدها للتنبيه.
    // سابقاً: error عند وجود غير مقروء → أحمر لبعض المستخدمين وأسود/أساسي لآخرين.
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: _IconBadgeButton(
        tooltip: l10n.communicationHubTitle,
        icon: attentionCount > 0
            ? Icons.notifications_active_outlined
            : Icons.notifications_outlined,
        badge: attentionCount,
        color: cs.primary,
        onPressed: () {
          _openNotificationsPage();
        },
      ),
    );
  }

  Widget _dashboardMapButton(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: Tooltip(
        message: widget.isAr ? 'خريطة الإعلانات والطلبات' : 'Listings map',
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.light();
              unawaited(_openMapDiscovery());
            },
            child: Ink(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(Icons.map_outlined, color: cs.onSurface),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _readArgsInBuildOnce(context);
    final l10n = AppLocalizations.of(context)!;
    final hasInternet =
        context.select<AppSession, bool>((session) => session.hasInternet);
    final networkCheckBusy =
        context.select<AppSession, bool>((session) => session.networkCheckBusy);

    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final bottomSlots = _dashboardBottomSlots();
    final navIndex = _bottomNavSelectedIndex(bottomSlots);
    final useSideNav = AppLayout.useDashboardSideNavigation(context);
    final bodyNavCanPop = _dashboardCanGoBack();
    final isMyPageRoot = _tabIndex == 1 && !bodyNavCanPop;

    Widget buildBottomNavBar(BoxConstraints constraints) {
      final w = constraints.maxWidth;
      final slotCount = bottomSlots.isEmpty ? 1 : bottomSlots.length;
      final perSlot = w / slotCount;
      final phoneLike = ViewportScrollPolicy.isMobileWebUserAgent() ||
          (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS));
      final hideBottomLabels = phoneLike || perSlot < 88;
      final compactBottomNav = hideBottomLabels || w < 680;
      final bar = NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: Colors.transparent,
          elevation: 0,
          indicatorShape: const StadiumBorder(),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            return TextStyle(
              fontSize: hideBottomLabels ? 0.01 : (perSlot < 112 ? 10.5 : 12),
              height: 1.05,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            );
          }),
        ),
        child: NavigationBar(
          height: hideBottomLabels ? 64 : 72,
          animationDuration: const Duration(milliseconds: 520),
          labelBehavior: hideBottomLabels
              ? NavigationDestinationLabelBehavior.alwaysHide
              : NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: navIndex,
          indicatorColor: _brandPrimary.withValues(alpha: _op(28)),
          onDestinationSelected: (i) {
            AppHaptics.selection();
            _onDashboardBottomNavSelected(bottomSlots, i);
          },
          destinations: _dashboardBottomDestinations(
            l10n,
            bottomSlots,
            compact: compactBottomNav,
            selectedIndex: navIndex,
            hideLabels: hideBottomLabels,
          ),
        ),
      );
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          child: Material(
            color: cs.surface,
            elevation: 10,
            shadowColor: cs.shadow.withValues(alpha: 0.18),
            shape: StadiumBorder(
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: bar,
          ),
        ),
      );
    }

    final dashboardAppBar = (bodyNavCanPop || isMyPageRoot)
        ? null
        : AppBar(
            primary: false,
            elevation: 0,
            toolbarHeight: _isGuest
                ? 68
                : (MediaQuery.sizeOf(context).width < 720 ? 96 : 76),
            automaticallyImplyLeading: false,
            title: _dashboardHomeAppBarTitle(l10n),
            actions: [
              if (!_isGuest &&
                  _orgNavIsOwner &&
                  _accountRoleLoaded &&
                  _orgPendingJoinCount > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 2),
                  child: _IconBadgeButton(
                    tooltip: l10n.appBarOrgJoinRequestsTooltip,
                    icon: Icons.how_to_reg_outlined,
                    badge: _orgPendingJoinCount,
                    color: cs.primary,
                    onPressed: () {
                      unawaited(
                        _pushBody<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => MyOrganizationScreen(
                              lang: widget.lang,
                              initialTab: MyOrganizationTabKey.joinRequests,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              KeyedSubtree(
                key: _tourMapTargetKey,
                child: _dashboardMapButton(cs),
              ),
              KeyedSubtree(
                key: _tourAudienceTargetKey,
                child: _dashboardLiveAudienceButton(cs),
              ),
              KeyedSubtree(
                key: _tourNotificationsTargetKey,
                child: _dashboardNotificationsButton(l10n, cs),
              ),
              KeyedSubtree(
                key: _tourActionsTargetKey,
                child: _dashboardActionsMenu(l10n, cs),
              ),
            ],
          );

    final dashboardScaffold = Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: cs.surface,
      body: SafeArea(
        left: false,
        right: false,
        bottom: false,
        child: Column(
          children: [
            if (_returnBreathSerial > 0)
              _ReturnBreathLine(key: ValueKey<int>(_returnBreathSerial)),
            if (dashboardAppBar != null)
              ClipRect(
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(
                    begin: 1,
                    end: _bottomNavSlideVisible ? 1 : 0,
                  ),
                  builder: (context, factor, child) {
                    return Align(
                      alignment: Alignment.topCenter,
                      heightFactor: factor,
                      child: child,
                    );
                  },
                  child: IgnorePointer(
                    ignoring: !_bottomNavSlideVisible,
                    child: dashboardAppBar,
                  ),
                ),
              ),
            Expanded(
              key: const ValueKey('dashboard-body-nav'),
              child: NotificationListener<ScrollNotification>(
                onNotification: _onDashboardScrollForBottomNav,
                child: _DashboardTabScope(
                  tabIndex: _tabIndex,
                  bodyEpoch: _dashboardBodyEpoch,
                  quietPaint: _quietPaint,
                  child: Navigator(
                    key: _dashboardBodyNavKey,
                    observers: <NavigatorObserver>[_dashboardBodyNavObserver],
                    onGenerateInitialRoutes: (nav, initialRoute) => [
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/dashboard/root'),
                        builder: (routeContext) => const _LiveDashboardBody(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _showBottomNavAddSlot &&
              !_bottomNavSlideVisible &&
              MediaQuery.viewInsetsOf(context).bottom < 80 &&
              !_showDashboardOnboarding &&
              !_savedSearchesOpen &&
              !_shortsRouteOpen &&
              !_dashboardMapRouteOpen &&
              !bodyNavCanPop &&
              _tabIndex == 0
          ? Builder(
              builder: (_) {
                final unreadPhotoAlerts = _notifications.where((row) {
                  final type = (row['type'] ?? '').toString().toLowerCase();
                  return (type.contains('photo') ||
                          type.contains('photographer')) &&
                      MarketingFlowService.countsForInboxUnreadBadge(row);
                }).length;
                final addIcon = Badge(
                  isLabelVisible: unreadPhotoAlerts > 0,
                  backgroundColor: cs.error,
                  textColor: cs.onError,
                  label: Text(
                      unreadPhotoAlerts > 99 ? '99+' : '$unreadPhotoAlerts'),
                  child: const Icon(Icons.add_rounded, size: 28),
                );
                return FloatingActionButton(
                  tooltip:
                      _isArabic ? 'إضافة / إتمام صفقة' : 'Add / Complete deal',
                  onPressed: () {
                    AppHaptics.medium();
                    _openCenterPlus();
                  },
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  child: addIcon,
                );
              },
            )
          : null,
      bottomNavigationBar:
          (useSideNav || bodyNavCanPop) && !_dashboardMapRouteOpen
              ? null
              : ClipRect(
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    tween: Tween<double>(
                      begin: 1,
                      end: _bottomNavSlideVisible ? 1 : 0,
                    ),
                    builder: (context, factor, child) {
                      return Align(
                        alignment: Alignment.bottomCenter,
                        heightFactor: factor.clamp(0.0, 1.0),
                        child: child,
                      );
                    },
                    child: IgnorePointer(
                      ignoring: !_bottomNavSlideVisible,
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            buildBottomNavBar(constraints),
                      ),
                    ),
                  ),
                ),
    );

    final framedDashboard = ColoredBox(
      color: cs.surface,
      child: AppLayout.frameWideContent(child: dashboardScaffold),
    );

    final mainChrome = useSideNav && !bodyNavCanPop
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NavigationRailTheme(
                data: NavigationRailThemeData(
                  indicatorColor: _brandPrimary.withValues(alpha: _op(28)),
                ),
                child: NavigationRail(
                  selectedIndex: navIndex,
                  onDestinationSelected: (i) {
                    AppHaptics.selection();
                    _onDashboardBottomNavSelected(bottomSlots, i);
                  },
                  labelType: NavigationRailLabelType.all,
                  destinations: _dashboardRailDestinations(l10n, bottomSlots),
                ),
              ),
              VerticalDivider(width: 1, thickness: 1, color: cs.outlineVariant),
              Expanded(child: framedDashboard),
            ],
          )
        : framedDashboard;

    final dashboardWithOnboarding = Stack(
      fit: StackFit.expand,
      children: [
        mainChrome,
        if (_showDashboardOnboarding)
          Positioned.fill(
            child: DashboardOnboardingOverlay(
              l10n: l10n,
              partnerLine: _partnerOnboardingLine(),
              steps: _buildDashboardOnboardingSteps(l10n),
              onTabChange: (i) {
                if (mounted) setState(() => _tabIndex = i);
              },
              onComplete: () {
                unawaited(
                  _completeDashboardOnboarding(resetTabToHome: false),
                );
              },
              onBackdropPointerScroll: _onOnboardingBackdropPointerScroll,
            ),
          ),
      ],
    );

    if (kIsWeb) {
      return Focus(
        autofocus: true,
        onKeyEvent: _handleDashboardKeyEvent,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            unawaited(_onDashboardPopInvoked(didPop));
          },
          child: dashboardWithOnboarding,
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        unawaited(_onDashboardPopInvoked(didPop));
      },
      child: Focus(
        autofocus: AppGesturePreferences.supportsKeyboardBack,
        onKeyEvent: _handleDashboardKeyEvent,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _handleDashboardSwipeStart,
          onHorizontalDragEnd: _handleDashboardSwipeEnd,
          child: Stack(
            fit: StackFit.expand,
            children: [
              dashboardWithOnboarding,
              if (!hasInternet && !kIsWeb)
                Positioned.fill(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AbsorbPointer(
                        child: ColoredBox(
                          color: cs.scrim.withValues(alpha: 0.55),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      SafeArea(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Card(
                              margin: const EdgeInsets.all(18),
                              elevation: 12,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(appGlyph(Icons.wifi_off_rounded),
                                        size: 52, color: cs.onSurface),
                                    const SizedBox(height: 10),
                                    Text(
                                      l10n.offlineNoInternetTitle,
                                      textAlign: TextAlign.center,
                                      style:
                                          theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      l10n.offlineGlobalOverlayHint,
                                      textAlign: TextAlign.center,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        height: 1.35,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: cs.primary,
                                          foregroundColor: cs.onPrimary,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        onPressed: networkCheckBusy
                                            ? null
                                            : () => context
                                                .read<AppSession>()
                                                .refreshConnectivity(
                                                  userInitiated: true,
                                                ),
                                        icon: networkCheckBusy
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child: AppLogoLoading(
                                                  compact: true,
                                                  size: 20,
                                                ),
                                              )
                                            : Icon(appGlyph(
                                                Icons.refresh_rounded)),
                                        label: Text(l10n.retryLabel),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================
  // Bottom navigation (ديناميكي حسب account_type — عالمي، بدون تكرار مع AppBar)
  // =========================
  List<DashboardBottomSlot> _dashboardBottomSlots() {
    // ضيف ومسجّل: نفس التبويبات دائماً — الحماية عبر شيت الدخول عند الضغط.
    return const <DashboardBottomSlot>[
      DashboardBottomSlot.home,
      DashboardBottomSlot.myAds,
      DashboardBottomSlot.mySubmissions,
      DashboardBottomSlot.addListing,
      DashboardBottomSlot.myDesk,
      DashboardBottomSlot.cart,
      DashboardBottomSlot.support,
    ];
  }

  String _dashboardNavLabel(String label, {bool allowWrap = false}) {
    // مسافات غير قابلة للكسر + وصلة غير قابلة للكسر حول "/" حتى لا يلتف «طلباتي/إعلاناتي».
    var s = label.replaceAll(' ', '\u00A0');
    s = s.replaceAll('/', '\u2060/\u2060');
    if (!allowWrap) {
      s = s.replaceAll('-', '\u2011');
    }
    return s;
  }

  int _bottomNavSelectedIndex(List<DashboardBottomSlot> slots) {
    final transient = _bottomNavTransientIndex;
    if (transient != null && transient >= 0 && transient < slots.length) {
      return transient;
    }
    for (var i = 0; i < slots.length; i++) {
      switch (slots[i]) {
        case DashboardBottomSlot.home:
          if (_tabIndex == 0) return i;
          break;
        case DashboardBottomSlot.myAds:
          if (_tabIndex == 1) return i;
          break;
        case DashboardBottomSlot.mySubmissions:
          if (_tabIndex == 2) return i;
          break;
        case DashboardBottomSlot.cart:
          // أبرز التبويب حتى لو كانت صلاحية السلة متغيّرة — يمنع الرجوع البصري للرئيسية.
          if (_tabIndex == 3) return i;
          break;
        case DashboardBottomSlot.support:
          if (_tabIndex == 4) return i;
          break;
        case DashboardBottomSlot.myDesk:
          if (_tabIndex == 5) return i;
          break;
        case DashboardBottomSlot.shorts:
        case DashboardBottomSlot.addListing:
          break;
      }
    }
    return 0;
  }

  bool _ensureAccountRoleLoadedForNav() {
    if (_accountRoleLoaded) return true;
    // لا تحجب النقرة — حمّل الصلاحيات في الخلفية وافتح التبويب فوراً.
    unawaited(_loadAccountRole());
    return true;
  }

  void _onDashboardBottomNavSelected(List<DashboardBottomSlot> slots, int i) {
    AppRefreshBlockingOverlay.dismiss();
    _userChoseDashboardTab = true;
    _tabUserLockUntil = DateTime.now().add(const Duration(seconds: 3));
    final tabBeforeSelection = _tabIndex;
    final previousTabBeforeSelection = _previousDashboardTabIndex;
    // ويب: لا unfocus متزامن على شجرة ضخمة — كان يزيد تأخير النقرة.
    if (!kIsWeb) {
      FocusScope.of(context).unfocus();
    }
    _showDashboardChromeImmediately();
    final slot = slots[i];
    // ثبّت التمييز فوراً للتبويبات الحقيقية حتى لا يومض ثم يعود للرئيسية.
    final instantTab = switch (slot) {
      DashboardBottomSlot.home => 0,
      DashboardBottomSlot.myAds => 1,
      DashboardBottomSlot.mySubmissions => 2,
      DashboardBottomSlot.cart => 3,
      DashboardBottomSlot.myDesk => 5,
      _ => null,
    };
    final guestBlocked = _isGuest &&
        slot != DashboardBottomSlot.home &&
        slot != DashboardBottomSlot.support &&
        slot != DashboardBottomSlot.shorts &&
        slot != DashboardBottomSlot.addListing;
    if (!guestBlocked && instantTab != null && _tabIndex != instantTab) {
      setState(() {
        _arriveClean = true;
        _previousDashboardTabIndex = _tabIndex;
        _tabIndex = instantTab;
        _bottomNavTransientIndex = null;
        _webVisitedTabs.add(instantTab);
      });
    } else if (slot == DashboardBottomSlot.shorts) {
      setState(() => _bottomNavTransientIndex = i);
    }

    // الشورتز طبقة فوق المكان الحالي. تبديل التبويب فقط يغلق مسارات الجسم.
    unawaited(() async {
      final opensShorts = slot == DashboardBottomSlot.shorts ||
          slot == DashboardBottomSlot.addListing;
      if (!opensShorts) {
        final ok = await _popBodyRoutesWithFormGuard();
        if (!ok || !mounted) {
          if (mounted) {
            setState(() {
              _tabIndex = tabBeforeSelection;
              _previousDashboardTabIndex = previousTabBeforeSelection;
              _bottomNavTransientIndex = null;
              _userChoseDashboardTab = false;
            });
          }
          return;
        }
      }
      _applyDashboardBottomNavSelection(slots, i);
      if (mounted) _userChoseDashboardTab = false;
    }());
  }

  void _applyDashboardBottomNavSelection(
    List<DashboardBottomSlot> slots,
    int i,
  ) {
    // إن كانت جولة التعريف تغطي الشاشة — أغلقها عند تنقّل يدوي دون إعادة التبويب للرئيسية.
    if (_showDashboardOnboarding) {
      unawaited(_completeDashboardOnboarding(resetTabToHome: false));
    }

    if (_isGuest) {
      final slot = slots[i];
      if (slot != DashboardBottomSlot.home &&
          slot != DashboardBottomSlot.support &&
          slot != DashboardBottomSlot.shorts &&
          slot != DashboardBottomSlot.addListing) {
        unawaited(() async {
          final res = await showGuestAuthRequiredSheet(
            context: context,
            isAr: _isArabic,
          );
          if (!mounted || res == null) return;
          if (res == GuestAuthRequiredResult.login) {
            _navigateToLogin();
          } else {
            await Navigator.of(context, rootNavigator: true)
                .pushNamed('/register');
          }
        }());
        return;
      }
    }

    void goTab(int tab) {
      if (_tabIndex == tab) return;
      WebBootstrapDiag.log('nav.tab', '→ $tab');
      // ويب: حدّث المؤشر فوراً — الجسم IndexedStack لا يهدم الرئيسية.
      setState(() {
        _previousDashboardTabIndex = _tabIndex;
        _tabIndex = tab;
        _bottomNavTransientIndex = null;
        _webVisitedTabs.add(tab);
      });
    }

    switch (slots[i]) {
      case DashboardBottomSlot.home:
        goTab(0);
        _scrollHomeFeedToTop();
        break;
      case DashboardBottomSlot.shorts:
        unawaited(_openHomeShortsFeed(slotsIndex: i));
        break;
      case DashboardBottomSlot.myAds:
        _ensureAccountRoleLoadedForNav();
        if (_accountRoleLoaded && !_isGuest && !_showBottomNavMyAdsSlot) {
          _showNotification(
            _isArabic ? 'تنبيه' : 'Notice',
            _isArabic
                ? 'تبويب إعلاناتي غير متاح بصلاحياتك الحالية.'
                : 'My ads tab is not available with your current permissions.',
            isError: false,
          );
          return;
        }
        // أول ما يُفتح صفحتي من الشريط: أول تبويب فرعي فوراً (لا يعتمد على _tabIndex بعد instantTab).
        _focusMyPageFirstSubTab();
        goTab(1);
        if (!_isGuest) {
          _ensureSubTabControllers();
          unawaited(_ensureMyAdsHubDataLoaded());
        }
        break;
      case DashboardBottomSlot.mySubmissions:
        _ensureAccountRoleLoadedForNav();
        if (_accountRoleLoaded &&
            !_isGuest &&
            !_showBottomNavMySubmissionsSlot) {
          _showNotification(
            _isArabic ? 'تنبيه' : 'Notice',
            _isArabic
                ? 'تبويب طلباتي غير متاح بصلاحياتك الحالية.'
                : 'My requests tab is not available with your current permissions.',
            isError: false,
          );
          return;
        }
        if (kIsWeb) _ensureSubTabControllers();
        goTab(2);
        // طلباتي: حمّل mine + طلباتي السوق المخصّصة فوراً.
        if (!_isGuest) {
          unawaited(() async {
            await Future.wait([
              _loadMineAndOffers(force: true, silent: true),
              _loadMyMarketSubmissions(force: true, silent: true),
            ]);
            if (mounted) setState(() {});
          }());
        }
        break;
      case DashboardBottomSlot.addListing:
        AppHaptics.medium();
        unawaited(_openHomeShortsFeed(slotsIndex: i));
        break;
      case DashboardBottomSlot.myDesk:
        _ensureAccountRoleLoadedForNav();
        if (_accountRoleLoaded && !_showBottomNavMyDeskSlot) {
          if (mounted) setState(() => _bottomNavTransientIndex = null);
          _showNotification(
            _isArabic ? 'تنبيه' : 'Notice',
            _isArabic
                ? 'إدارتي غير متاحة لهذا الحساب أو بصلاحياتك الحالية.'
                : 'My desk is not available for this account or your current permissions.',
            isError: false,
          );
          return;
        }
        unawaited(_prefetchMyDeskWarm());
        goTab(5);
        break;
      case DashboardBottomSlot.cart:
        _ensureAccountRoleLoadedForNav();
        if (_isGuest) return;
        if (_tabIndex != 3) {
          _cartPaneIndex = dealPaneListings;
          _dealSide = dealSideMine;
          _dealAsset = dealAssetListings;
        }
        goTab(3);
        unawaited(_loadCart(force: true, silent: true));
        unawaited(_loadMyMarketRequestOfferTracking());
        unawaited(_loadMineAndOffers(force: true, silent: true));
        unawaited(_loadMyMarketSubmissions(force: true, silent: true));
        break;
      case DashboardBottomSlot.support:
        unawaited(_openSupportHubOverlay());
        break;
    }
  }

  List<NavigationDestination> _dashboardBottomDestinations(
      AppLocalizations l10n, List<DashboardBottomSlot> slots,
      {bool compact = false, int selectedIndex = 0, bool hideLabels = false}) {
    var i = 0;
    return slots.map((slot) {
      final selected = i++ == selectedIndex;
      Widget wrap(Widget child) =>
          MotionSelectedIcon(selected: selected, child: child);
      String lab(String raw) =>
          hideLabels ? '' : _dashboardNavLabel(raw, allowWrap: false);
      // تعطيل تلميح Material عند ظهور الاسم تحت الرمز (تجنب نصّين عند المرور).
      const noTip = '';
      switch (slot) {
        case DashboardBottomSlot.home:
          return NavigationDestination(
            key: _tourHomeTargetKey,
            icon: wrap(const Icon(Icons.home_outlined)),
            selectedIcon: wrap(const Icon(Icons.home)),
            label: lab(l10n.navHome),
            tooltip: noTip,
          );
        case DashboardBottomSlot.shorts:
          return NavigationDestination(
            icon: wrap(const Icon(Icons.smart_display_outlined)),
            selectedIcon: wrap(const Icon(Icons.smart_display)),
            label: lab(_isArabic ? 'شورتز' : 'Shorts'),
            tooltip: noTip,
          );
        case DashboardBottomSlot.myAds:
          return NavigationDestination(
            key: _tourMyAdsTargetKey,
            icon: wrap(const Icon(Icons.list_alt_outlined)),
            selectedIcon: wrap(const Icon(Icons.list_alt)),
            label: lab(l10n.navMyAds),
            tooltip: noTip,
          );
        case DashboardBottomSlot.mySubmissions:
          return NavigationDestination(
            key: _tourSubmissionsTargetKey,
            icon: wrap(const Icon(Icons.assignment_turned_in_outlined)),
            selectedIcon: wrap(const Icon(Icons.assignment_turned_in)),
            label: lab(l10n.navMySubmissions),
            tooltip: noTip,
          );
        case DashboardBottomSlot.addListing:
          final csAdd = Theme.of(context).colorScheme;
          final addSize = compact ? 40.0 : 46.0;
          final addIconSize = compact ? 27.0 : 30.0;
          Widget addChip({required bool filled}) {
            return Material(
              elevation: filled ? 12 : 8,
              surfaceTintColor: Colors.transparent,
              shadowColor: Colors.black38,
              shape: const CircleBorder(),
              color: csAdd.primary,
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: addSize,
                height: addSize,
                child: Icon(
                  appGlyph(Icons.smart_display_rounded),
                  size: addIconSize,
                  color: csAdd.onPrimary,
                ),
              ),
            );
          }

          return NavigationDestination(
            key: _tourQuickBrowseTargetKey,
            icon: wrap(addChip(filled: false)),
            selectedIcon: wrap(addChip(filled: true)),
            label: lab(_isArabic ? 'تصفح سريع' : 'Quick browse'),
            tooltip: noTip,
          );
        case DashboardBottomSlot.myDesk:
          final deskAlert = !_isGuest &&
              _orgNavIsOwner &&
              _accountRoleLoaded &&
              _orgPendingJoinCount > 0;
          // بلا Tooltip عند المرور — الاسم تحت الرمز كافٍ (ويب ويندوز/جوال/تطبيق).
          return NavigationDestination(
            key: _tourMyDeskTargetKey,
            icon: wrap(
              _DeskNavBottomIcon(
                icon: Icons.dashboard_outlined,
                showDot: deskAlert,
              ),
            ),
            selectedIcon: wrap(
              _DeskNavBottomIcon(
                icon: Icons.dashboard,
                showDot: deskAlert,
                filled: true,
              ),
            ),
            label: lab(l10n.navMyDesk),
            tooltip: noTip,
          );
        case DashboardBottomSlot.cart:
          final cartCs = Theme.of(context).colorScheme;
          return NavigationDestination(
            key: _tourDealsTargetKey,
            icon: wrap(
              _BadgeIcon(
                icon: Icons.people_outline,
                mark: DealClaspIcon(
                  size: 24,
                  color:
                      _dealsAttentionCount > 0 ? cartCs.error : _brandPrimary,
                ),
                badge: _dealsAttentionCount,
                color: _dealsAttentionCount > 0 ? cartCs.error : _brandPrimary,
              ),
            ),
            selectedIcon: wrap(
              _BadgeIcon(
                icon: Icons.people,
                mark: DealClaspIcon(
                  size: 26,
                  color:
                      _dealsAttentionCount > 0 ? cartCs.error : _brandPrimary,
                ),
                badge: _dealsAttentionCount,
                color: _dealsAttentionCount > 0 ? cartCs.error : _brandPrimary,
              ),
            ),
            label: lab(l10n.navCart),
            tooltip: noTip,
          );
        case DashboardBottomSlot.support:
          return NavigationDestination(
            key: _tourSupportTargetKey,
            icon: wrap(Icon(appGlyph(Icons.support_agent_outlined))),
            selectedIcon: wrap(const Icon(Icons.support_agent)),
            label: lab(_isArabic ? 'الدعم الفني' : l10n.navSupport),
            tooltip: noTip,
          );
      }
    }).toList();
  }

  List<NavigationRailDestination> _dashboardRailDestinations(
    AppLocalizations l10n,
    List<DashboardBottomSlot> slots,
  ) {
    final selected = _bottomNavSelectedIndex(slots);
    final nav = _dashboardBottomDestinations(
      l10n,
      slots,
      selectedIndex: selected,
    );
    return nav.map(
      (d) {
        final isQuickBrowse = identical(d.key, _tourQuickBrowseTargetKey);
        return NavigationRailDestination(
          icon: isQuickBrowse
              ? KeyedSubtree(
                  key: _tourQuickBrowseRailTargetKey,
                  child: d.icon,
                )
              : d.icon,
          selectedIcon: isQuickBrowse
              ? d.selectedIcon ?? d.icon
              : KeyedSubtree(
                  key: d.key,
                  child: d.selectedIcon ?? d.icon,
                ),
          label: Text(
            d.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        );
      },
    ).toList();
  }

  // =========================
  // App bar (greeting on Home)
  // =========================
  String _dashboardAppBarTitle(AppLocalizations l10n) {
    if (_tabIndex != 0) {
      return _tabTitle();
    }
    if (_isGuest) {
      return l10n.navHome;
    }
    final raw = _resolvedGreetingDisplayName();
    if (raw.isEmpty) {
      return l10n.navHome;
    }
    final piece = _displayNameForDashboardTitle(raw);
    final display =
        piece.isNotEmpty ? piece : DashboardGreeting.firstChunk(raw);
    return DashboardGreeting.appBarLine(
      isAr: _isArabic,
      displayName: display,
    );
  }

  /// عنوان الرئيسية: تحية → الاسم → مسمّى الصفحة (ذكي بلا التفاف على الشاشات الصغيرة).
  Widget _dashboardHomeAppBarTitle(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final compactChrome = width < 720;
    final tabTitle = _tabTitle();

    if (_isGuest) {
      final title = _tabIndex == 0 ? l10n.navHome : tabTitle;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _isArabic ? 'تصفّح كضيف' : 'Browsing as guest',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: cs.onSurfaceVariant,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: _isArabic ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              title,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17,
                height: 1.15,
              ),
            ),
          ),
        ],
      );
    }

    final salute = DashboardGreeting.partnerSalutationLine(isAr: _isArabic);
    final raw = _resolvedGreetingDisplayName();
    final nameLine = _displayNameForDashboardTitle(raw);
    final nested = (_nestedShellTitle ?? '').trim();
    final pageLine =
        compactChrome ? (nested.isNotEmpty ? nested : tabTitle) : '';

    final subStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      color: cs.onSurfaceVariant,
      height: 1.15,
    );

    return Row(
      children: [
        Tooltip(
          message: _isArabic ? 'تنقّل فوري  Ctrl+K' : 'Quick jump  Ctrl+K',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => unawaited(_openCommandPalette()),
            child: ValueListenableBuilder<String>(
              valueListenable: ProfileAvatarHub.url,
              builder: (context, avatar, _) {
                final mine =
                    ProfileAvatarHub.uid == _uid && avatar.trim().isNotEmpty;
                return CircleAvatar(
                  radius: compactChrome ? 16 : 18,
                  backgroundColor: cs.primary.withValues(alpha: 0.12),
                  backgroundImage: mine ? NetworkImage(avatar) : null,
                  child: mine
                      ? null
                      : Icon(
                          Icons.person,
                          size: compactChrome ? 16 : 18,
                          color: cs.primary,
                        ),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final nameSize = constraints.maxWidth < 200
                  ? 13.5
                  : (constraints.maxWidth < 280 ? 15.0 : 16.5);
              final pageSize = constraints.maxWidth < 220 ? 11.0 : 12.5;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: _isArabic
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Text(
                      salute,
                      maxLines: 1,
                      softWrap: false,
                      style: subStyle,
                    ),
                  ),
                  const SizedBox(height: 2),
                  ReadableIdentityName(
                    name: nameLine.isNotEmpty
                        ? nameLine
                        : (_tabIndex == 0 ? l10n.navHome : tabTitle),
                    fontSize: nameSize < 15 ? 15 : nameSize,
                    align: _isArabic ? TextAlign.right : TextAlign.left,
                    color: cs.onSurface,
                  ),
                  if (pageLine.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: _isArabic
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Text(
                        pageLine,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: _isArabic ? TextAlign.right : TextAlign.left,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: pageSize,
                          height: 1.1,
                          color: cs.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  String _displayNameForDashboardTitle(String fullName) {
    return CompoundDisplayName.forIdentity(
      fullName,
      tradeName: AppRoleHelper.isOrgEntity(_accountType),
    );
  }

  // =========================
  // Tab title
  // =========================
  String _tabTitle() {
    final l10n = AppLocalizations.of(context)!;
    switch (_tabIndex) {
      case 0:
        return l10n.navHome;
      case 1:
        return l10n.navMyAds;
      case 2:
        return l10n.navMySubmissions;
      case 3:
        return l10n.navCart;
      case 4:
        return l10n.navSupport;
      case 5:
        return l10n.navMyDesk;
      default:
        return '';
    }
  }

  // =========================
  // Fail load messages
  // =========================
  String _failLoadTitle() {
    return _isArabic ? 'فشل التحميل' : 'Failed to load';
  }

  String _failLoadSubtitle() {
    return _isArabic
        ? 'حدث خطأ أثناء التحميل'
        : 'An error occurred while loading';
  }

  String _marketOfferStatusLabel(String raw) {
    final s = raw.trim().toLowerCase();
    if (_isArabic) {
      switch (s) {
        case '':
        case 'pending':
        case 'submitted':
          return 'قيد الانتظار';
        case 'accepted':
        case 'approved':
        case 'owner_accepted':
        case 'selected':
          return 'مقبول';
        case 'rejected':
        case 'declined':
        case 'owner_rejected':
          return 'مرفوض';
        case 'withdrawn':
          return 'مسحوب';
        case 'expired':
          return 'منتهي';
        case 'cancelled':
        case 'canceled':
          return 'ملغى';
        default:
          return raw.trim().isEmpty ? '—' : raw.trim();
      }
    }
    switch (s) {
      case '':
        return 'Pending';
      case 'owner_accepted':
        return 'Owner accepted';
      case 'owner_rejected':
        return 'Not selected';
      default:
        return raw.trim().isEmpty ? 'N/A' : raw.trim();
    }
  }

  // =========================
  // Open settings
  // =========================
  Future<void> _maybeConsumeDashboardTourReplayFromPrefs() async {
    if (!mounted || _isGuest) return;
    try {
      if (!await DeviceFirstRunPrefs.consumeReplayPending()) return;
      await DeviceFirstRunPrefs.clearTourAndAccentForReplay();
      if (!mounted) return;
      setState(() {
        _offerAccentAfterTourReplay = true;
        _showDashboardOnboarding = true;
      });
    } catch (_) {}
  }

  Future<void> _openSettings() async {
    if (!mounted) return;

    final upgraded = await _pushBody<bool>(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: '/dashboard/settings'),
        builder: (_) => const SettingsPage(embedAppBar: false),
      ),
    );
    if (!mounted || upgraded != true) return;
    SubscriptionService.invalidateSubscriptionCache();
    await _loadAccountRole();
    unawaited(_refreshPhotographerPlanFlag());
    unawaited(_loadOwnerRequestsBuckets(force: true, silent: true));
    unawaited(_loadMarketerBuckets(force: true));
  }

  Future<void> _openMarketInsights() async {
    if (!mounted) return;
    await _pushBody<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.marketInsights),
        builder: (_) =>
            MarketInsightsPage(lang: widget.lang, embedAppBar: false),
      ),
    );
  }

  // =========================
  // Price row widget
  // =========================
  Widget _priceRow(
    BuildContext context, {
    required String label,
    required double value,
    bool bold = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        AppMoneyLine(
          amount: value,
          currencyCode: 'SAR',
          isAr: _isArabic,
          maxFractionDigits: 0,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: bold ? _brandPrimary : cs.onSurface,
          ),
        ),
      ],
    );
  }

  // =========================
  // Open add request
  // =========================
  Future<void> _openAddRequest() async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    await _openCreateMarketRequestOnly();
  }

  // =========================
  // Build top filters
  // =========================
  Widget _buildTopFilters({
    required Future<void> Function() onRefresh,
    required int resultCount,
    bool showResultCount = true,
    bool compactForMyPage = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final searchHint = switch (_tabIndex) {
      1 => _isArabic
          ? 'بحث في صفحتي (عنوان، موقع، وصف…)'
          : 'Search My page (title, location, description…)',
      2 => _isArabic
          ? 'بحث في طلباتي / إعلاناتي'
          : 'Search My requests / listings',
      _ => _isArabic
          ? 'بحث سريع بالعنوان أو الموقع أو الوصف'
          : 'Quick search by title, location or description',
    };

    final compactFilledStyle = FilledButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
    );
    final compactOutlinedStyle = OutlinedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
    );

    final clearNearestBtn = OutlinedButton.icon(
      onPressed: _clearNearestMode,
      style: compactOutlinedStyle,
      icon: const Icon(Icons.close),
      label: Text(
        _isArabic ? 'إلغاء الأقرب' : 'Cancel nearest',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    final clearAllBtn = OutlinedButton.icon(
      onPressed: _clearAllTopFilters,
      style: compactOutlinedStyle,
      icon: Icon(appGlyph(Icons.filter_alt_off_outlined)),
      label: Text(
        _isArabic ? 'مسح الفلاتر' : 'Clear filters',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    Future<void> runToolbarRefresh() async {
      if (!mounted || _toolbarRefreshBusy) return;
      setState(() => _toolbarRefreshBusy = true);
      try {
        await AppRefreshBlockingOverlay.run(
          context,
          isAr: _isArabic,
          task: () => _retryWithOfflineHint(onRefresh),
        );
      } finally {
        if (mounted) setState(() => _toolbarRefreshBusy = false);
      }
    }

    final refreshBtn = FilledButton.icon(
      onPressed:
          _toolbarRefreshBusy ? null : () => unawaited(runToolbarRefresh()),
      style: compactFilledStyle,
      icon: _toolbarRefreshBusy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh),
      label: Text(
        _isArabic ? 'تحديث' : 'Refresh',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    final advActive = _hasActiveTopFilters;
    final advancedSearchActiveStyle = FilledButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
    );
    final advancedSearchBtn = advActive
        ? FilledButton.icon(
            onPressed: _openSearchFiltersSheet,
            style: advancedSearchActiveStyle,
            icon: const Icon(Icons.tune),
            label: Text(
              _isArabic ? 'متقدم' : 'Advanced',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          )
        : OutlinedButton.icon(
            onPressed: _openSearchFiltersSheet,
            style: compactOutlinedStyle,
            icon: const Icon(Icons.tune),
            label: Text(
              _isArabic ? 'متقدم' : 'Advanced',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );

    final resultChip = showResultCount
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: cs.outlineVariant.withValues(alpha: 0.35)),
            ),
            child: Text(
              _isArabic ? 'النتائج: $resultCount' : 'Results: $resultCount',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
                fontSize: 12,
              ),
            ),
          )
        : const SizedBox.shrink();

    Widget buildSearchField() {
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: _inlineSearchCtrl,
        builder: (context, val, _) {
          final hasDraft = val.text.trim().isNotEmpty;
          return AqarTextField(
            key: ValueKey<int>(_tabIndex),
            controller: _inlineSearchCtrl,
            onChanged: (_) => _scheduleInlineSearchApply(),
            onSubmitted: (_) {
              _flushInlineSearchNow();
              FocusScope.of(context).unfocus();
            },
            textInputAction: TextInputAction.search,
            maxLines: 1,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_isGuest && _tabIndex == 0)
                    IconButton(
                      key: _tourSavedSearchTargetKey,
                      tooltip: _isArabic ? 'عمليات بحثي' : 'Saved searches',
                      onPressed: () => unawaited(_openSavedSearchesPopover()),
                      icon: Badge(
                        isLabelVisible: _savedSearchUnreadCount > 0,
                        label: Text(
                          _savedSearchUnreadCount > 99
                              ? '99+'
                              : '$_savedSearchUnreadCount',
                        ),
                        child: const Icon(Icons.bookmarks_outlined),
                      ),
                    ),
                  if (hasDraft)
                    IconButton(
                      tooltip: _isArabic ? 'مسح' : 'Clear',
                      onPressed: () {
                        _debounce?.cancel();
                        _inlineSearchCtrl.clear();
                        _setSearchQuery('');
                        if (mounted) setState(() => _feedFilterBusy = false);
                      },
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              hintText: searchHint,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.20),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: _brandPrimary.withValues(alpha: 0.70),
                  width: 1.3,
                ),
              ),
            ),
          );
        },
      );
    }

    Widget buildHomeKindTabs({required bool compact}) {
      final items = <({HomeFeedKind kind, IconData icon, String label})>[
        (
          kind: HomeFeedKind.all,
          icon: Icons.grid_view_rounded,
          label: _isArabic ? 'الكل' : 'All',
        ),
        (
          kind: HomeFeedKind.requests,
          icon: Icons.request_quote_outlined,
          label: _isArabic ? 'الطلبات' : 'Requests',
        ),
        (
          kind: HomeFeedKind.listings,
          icon: Icons.home_work_outlined,
          label: _isArabic ? 'الإعلانات' : 'Listings',
        ),
      ];

      return Semantics(
        label: _isArabic ? 'فلتر بطاقات الرئيسية' : 'Home cards filter',
        button: false,
        child: Container(
          height: compact ? 38 : 42,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _brandPrimary.withValues(alpha: _op(22)),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                Expanded(
                  child: Material(
                    color: _homeFeedKind == items[i].kind
                        ? _brandPrimary
                        : Colors.transparent,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) => _setHomeFeedKind(items[i].kind),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 4 : 8,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              items[i].icon,
                              size: compact ? 15 : 17,
                              color: _homeFeedKind == items[i].kind
                                  ? Colors.white
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                items[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 11.5 : 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: _homeFeedKind == items[i].kind
                                      ? Colors.white
                                      : cs.onSurfaceVariant,
                                  height: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    Widget stretchRow(List<Widget> children) {
      return Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            Expanded(child: children[i]),
            if (i != children.length - 1) const SizedBox(width: 6),
          ],
        ],
      );
    }

    Widget wrapToolbarActions(List<Widget> children) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
    }

    Widget liveCaption() {
      final q = _activeInlineSearchQuery.trim();
      if (q.isEmpty) return const SizedBox.shrink();
      final empty = _tabIndex != 1 && resultCount == 0;
      final line = _tabIndex == 1
          ? (_isArabic
              ? 'صفحتي تُصفّى الآن حسب «$q»'
              : 'My page is filtered by “$q”')
          : empty
              ? (_isArabic ? 'لا نتائج لـ «$q»' : 'No results for “$q”')
              : (_isArabic
                  ? '$resultCount نتيجة تطابق «$q»'
                  : '$resultCount matches for “$q”');
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Align(
            key: ValueKey<String>('$q|$resultCount|$_tabIndex'),
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: empty ? cs.error : _brandPrimary,
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: cs.surface,
      elevation: 0,
      child: Container(
        width: double.infinity,
        padding: compactForMyPage
            ? const EdgeInsets.fromLTRB(12, 4, 12, 4)
            : const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(
            bottom:
                BorderSide(color: cs.outlineVariant.withValues(alpha: 0.25)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, c) {
                final isNarrow = c.maxWidth < 880;

                if (compactForMyPage) {
                  if (isNarrow) {
                    final primaryActions = <Widget>[
                      refreshBtn,
                      advancedSearchBtn,
                      if (_hasActiveTopFilters) clearAllBtn,
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        buildSearchField(),
                        liveCaption(),
                        const SizedBox(height: 6),
                        stretchRow(primaryActions),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            buildSearchField(),
                            liveCaption(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      refreshBtn,
                      const SizedBox(width: 8),
                      advancedSearchBtn,
                      if (_hasActiveTopFilters) ...[
                        const SizedBox(width: 8),
                        clearAllBtn,
                      ],
                    ],
                  );
                }

                final searchField = buildSearchField();
                final feedKindTabs = buildHomeKindTabs(compact: isNarrow);

                if (isNarrow) {
                  final topActions = <Widget>[
                    if (showResultCount) resultChip,
                    advancedSearchBtn,
                    refreshBtn,
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      searchField,
                      liveCaption(),
                      const SizedBox(height: 8),
                      feedKindTabs,
                      const SizedBox(height: 8),
                      stretchRow(topActions),
                      if (_isNearestMode || _hasActiveTopFilters) ...[
                        const SizedBox(height: 6),
                        stretchRow([
                          if (_isNearestMode) clearNearestBtn,
                          if (_hasActiveTopFilters) clearAllBtn,
                        ]),
                      ],
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          searchField,
                          liveCaption(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(width: _isArabic ? 292 : 274, child: feedKindTabs),
                    const SizedBox(width: 10),
                    resultChip,
                    const SizedBox(width: 10),
                    advancedSearchBtn,
                    if (_isNearestMode) ...[
                      const SizedBox(width: 10),
                      clearNearestBtn,
                    ],
                    if (_hasActiveTopFilters) ...[
                      const SizedBox(width: 10),
                      clearAllBtn,
                    ],
                    const SizedBox(width: 10),
                    refreshBtn,
                  ],
                );
              },
            ),
            if (!compactForMyPage) ...[
              _buildActiveFilterChips(),
            ],
          ],
        ),
      ),
    );
  }

  // =========================
  // Offline error check
  // =========================
  bool _isOfflineErrorStr(String? err) {
    if (err == null) return false;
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

  // =========================
  // Retry with offline hint
  // =========================
  Future<void> _retryWithOfflineHint(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      final msg = e.toString();
      final offline = _isOfflineErrorStr(msg);
      if (!mounted) return;

      _showNotification(
        offline
            ? (_isArabic ? 'لا يوجد اتصال' : 'No connection')
            : (_isArabic ? 'فشل التحديث' : 'Refresh failed'),
        offline
            ? (_isArabic
                ? 'تحقق من الإنترنت ثم أعد المحاولة.'
                : 'Check your internet connection then try again.')
            : (_isArabic ? 'حدث خطأ: $msg' : 'Error: $msg'),
        isError: true,
      );
    }
  }

  // =========================
  // Loading with fallback
  // =========================
  Widget _loadingWithFallback({
    required bool loading,
    required DateTime? since,
    required String title,
    required String subtitle,
    required VoidCallback onRetry,
  }) {
    if (!loading) return const SizedBox.shrink();

    final tooLong = _loadingTooLong(since);
    if (!tooLong) {
      return const PropertyCardSkeletonList(count: 6, topPadding: 16);
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      children: [
        const SizedBox(height: 40),
        Icon(Icons.info_outline, size: 54, color: _brandPrimary),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: () {
            AppHaptics.light();
            onRetry();
          },
          icon: const Icon(Icons.refresh),
          label: Text(_isArabic ? 'إعادة المحاولة' : 'Retry'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _brandPrimary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  // =========================
  // Build home body
  // =========================
  Widget _buildMarketRequestsHomeSection(
    List<MarketPropertyRequestRow> items, {
    bool alwaysShowSectionTitle = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_homeFeedKind == HomeFeedKind.all || alwaysShowSectionTitle)
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: Row(
                children: [
                  Icon(Icons.request_quote_outlined, color: _brandPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isArabic ? 'طلبات السوق' : 'Market requests',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final r in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Builder(
                builder: (ctx) {
                  final dealBlocked = ctx.select<AppSubscriptionGate, bool>(
                    (g) => g.shouldShowSubscribeInsteadOfDeal,
                  );
                  return _MarketRequestListingStyleCard(
                    request: r,
                    isAr: _isArabic,
                    bankColor: _brandPrimary,
                    currentUserId: _uid.isEmpty ? 'guest' : _uid,
                    timeAgo: _timeAgo,
                    priorityLabel: _marketRequestPriorityL10nLabel(
                      l10n,
                      r.requestPriority,
                    ),
                    dealApplicantCount: _homeRequestApplicantCounts[r.id] ?? 0,
                    previouslyOffered:
                        _marketRequestIdsPreviouslyOffered.contains(r.id),
                    onOpen: () => _openMarketRequestDetail(r),
                    onSubmitOffer: () => _isGuest
                        ? _showLoginDialog()
                        : _openMarketRequestDetail(
                            r,
                          ),
                    dealSubscriptionBlocked: dealBlocked,
                    onSubscribeForDeal: _isGuest || !dealBlocked
                        ? null
                        : () => unawaited(
                              _openSubscriptionsFromGate(
                                SubscriptionGateAction.completeMarketDeal,
                                resume: MarketingSubscriptionResumeIntent(
                                  kind: MarketingSubscriptionResumeKind
                                      .submitOffer,
                                  requestId: r.id,
                                ),
                              ),
                            ),
                    homeFeedShowsHiddenOnly: _homeShowHiddenOnly,
                    onRestoreMarketRequest:
                        _isGuest ? null : _onRestoreMarketRequest,
                    onHomeHideMarketRequest: _isGuest
                        ? (r) async => _showLoginDialog()
                        : _onHomeHideMarketRequest,
                    onHomeReportMarketRequest:
                        _isGuest ? null : _onHomeReportMarketRequest,
                    onCopyMarketRequestWebLink: _copyMarketRequestPublicLink,
                    onShareMarketRequestFromCard: _shareMarketRequestFromCard,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _wrapFreshPublishGlow({
    required bool active,
    required Widget child,
  }) {
    if (!active) return child;
    const accent = Color(0xFF0F766E);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.72), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _simpleErrorBox({
    required String title,
    required String err,
    required VoidCallback onRetry,
  }) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 80),
        Icon(Icons.error_outline, size: 44, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Center(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            _isOfflineErrorStr(err)
                ? (_isArabic
                    ? 'تأكد من اتصال الإنترنت ثم أعد المحاولة.'
                    : 'Make sure you are online, then retry.')
                : (_isArabic
                    ? 'أعد المحاولة بعد قليل.'
                    : 'Please try again shortly.'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
            textAlign: TextAlign.center,
          ),
        ),
        if (kDebugMode) ...[
          const SizedBox(height: 10),
          Text(err, textAlign: TextAlign.center),
        ],
        const SizedBox(height: 14),
        Center(
          child: ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(_isArabic ? 'إعادة المحاولة' : 'Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _brandPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHomeBody(
    List<Property> homeItems,
    List<MarketPropertyRequestRow> homeRequestsFiltered, {
    required int loadedPropertyRows,
    required int loadedRequestRows,
  }) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) {
      return const SizedBox.shrink();
    }
    if (!_isGuest && !_homeFeedIdentityReady) {
      final waitingForFirstCards =
          _all.isEmpty && _marketHomeRequests.isEmpty && _lastHomeFetch == null;
      if (waitingForFirstCards) {
        final identityError = _homeFeedIdentityError;
        if (identityError != null) {
          return _simpleErrorBox(
            title: _isArabic
                ? 'تعذّر تجهيز الرئيسية لهذا الحساب'
                : 'Could not prepare this account’s home feed',
            err: identityError,
            onRetry: () => unawaited(_retryHomeFeedIdentity()),
          );
        }
        return const PropertyCardSkeletonList(count: 6, topPadding: 16);
      }
    }
    final onboardingScroll =
        _scrollControllerForOnboardingTab(0) ?? _homeFeedScrollCtrl;
    final dealSubBlocked = context.select<AppSubscriptionGate, bool>(
      (g) => g.shouldShowSubscribeInsteadOfDeal,
    );
    void openDealSubscribe(String requestId) {
      unawaited(
        _openSubscriptionsFromGate(
          SubscriptionGateAction.completeMarketDeal,
          resume: MarketingSubscriptionResumeIntent(
            kind: MarketingSubscriptionResumeKind.submitOffer,
            requestId: requestId,
          ),
        ),
      );
    }

    final showListings = _homeFeedKind == HomeFeedKind.all ||
        _homeFeedKind == HomeFeedKind.listings;
    final showRequests = _homeFeedKind == HomeFeedKind.all ||
        _homeFeedKind == HomeFeedKind.requests;

    // «الكل»: انتظر الإعلانات وطلبات السوق. سابقاً كان loading=_loadingHome فقط
    // فيُرجع SizedBox.shrink() أثناء تحميل الطلبات → شاشة رئيسية فارغة/معلّقة.
    final homeFeedStillLoading = switch (_homeFeedKind) {
      HomeFeedKind.listings => _loadingHome,
      HomeFeedKind.requests => _loadingMarketRequests,
      HomeFeedKind.all => _loadingHome || _loadingMarketRequests,
    };
    final homeFeedLoadingSince =
        _loadingHome ? _homeLoadingSince : _marketRequestsLoadingSince;

    final fallback = _loadingWithFallback(
      loading: homeFeedStillLoading,
      since: homeFeedLoadingSince,
      title: _isArabic ? 'جارٍ التحميل…' : 'Loading…',
      subtitle: _isArabic
          ? 'إذا استمر التحميل، اضغط تحديث.'
          : 'If loading continues, tap refresh.',
      onRetry: () => _retryWithOfflineHint(_reloadAll),
    );

    if (_homeFeedKind == HomeFeedKind.requests) {
      if (_loadingMarketRequests &&
          homeRequestsFiltered.isEmpty &&
          _marketHomeRequests.isEmpty) {
        return const PropertyCardSkeletonList(count: 6, topPadding: 16);
      }
    } else if (_homeFeedKind == HomeFeedKind.all) {
      // لا نُجمّد الرئيسية بالكامل إن وُجدت طلبات سوق أو إعلانات جاهزة لأحد المصدرين.
      final hasAnyFeedContent = homeItems.isNotEmpty ||
          homeRequestsFiltered.isNotEmpty ||
          _all.isNotEmpty ||
          _marketHomeRequests.isNotEmpty;
      if (!hasAnyFeedContent &&
          homeFeedStillLoading &&
          _lastHomeFetch == null) {
        return fallback;
      }
    } else if (_loadingHome &&
        homeItems.isEmpty &&
        _all.isEmpty &&
        _marketHomeRequests.isEmpty &&
        _lastHomeFetch == null) {
      return fallback;
    }

    final listingFeedFailed =
        _errorHome != null && _all.isEmpty && homeItems.isEmpty;
    final suppressFullPageHomeListingError = listingFeedFailed &&
        _homeFeedKind == HomeFeedKind.all &&
        homeRequestsFiltered.isNotEmpty;

    if (listingFeedFailed &&
        _homeFeedKind != HomeFeedKind.requests &&
        !suppressFullPageHomeListingError) {
      final offline = _isOfflineErrorStr(_errorHome);

      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 80),
          Icon(Icons.wifi_off_outlined, size: 44, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Center(
            child: Text(
              offline
                  ? (_isArabic
                      ? 'لا يوجد اتصال بالإنترنت'
                      : 'No Internet Connection')
                  : _failLoadTitle(),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              offline
                  ? (_isArabic
                      ? 'تأكد من اتصال الإنترنت ثم أعد المحاولة.'
                      : 'Make sure you are online, then retry.')
                  : _failLoadSubtitle(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          if (kDebugMode) Text(_errorHome!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: () => _retryWithOfflineHint(_reloadAll),
              icon: const Icon(Icons.refresh),
              label: Text(_isArabic ? 'إعادة المحاولة' : 'Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final listingsEmpty = !showListings || homeItems.isEmpty;
    final requestsEmpty = !showRequests || homeRequestsFiltered.isEmpty;
    final filtersHidePassedCards = homeItems.isEmpty &&
        homeRequestsFiltered.isEmpty &&
        _hasActiveTopFilters;
    final mixedReady = _homeFeedKind == HomeFeedKind.all &&
        _nestedDashboardMixedEntries.isNotEmpty &&
        !filtersHidePassedCards;

    // لا تُظهر «لا توجد بطاقات» إن وُجدت تسليمة مختلطة جاهزة (كان يسبق رسم البطاقات).
    // ولا أثناء أول تحميل قبل اكتمال الجلب — الهيكل العظمي بدل رسالة فارغة مضلّلة.
    final homeFetchNeverCompleted = _lastHomeFetch == null &&
        (_loadingHome ||
            _loadingMarketRequests ||
            homeFeedStillLoading ||
            (_all.isEmpty && _marketHomeRequests.isEmpty));
    if (listingsEmpty &&
        requestsEmpty &&
        !mixedReady &&
        homeFetchNeverCompleted) {
      return const PropertyCardSkeletonList(count: 6, topPadding: 16);
    }
    if (listingsEmpty && requestsEmpty && !mixedReady) {
      final icon = _homeFeedKind == HomeFeedKind.requests
          ? Icons.request_quote_outlined
          : Icons.home_outlined;
      final title = switch (_homeFeedKind) {
        HomeFeedKind.all =>
          _isArabic ? 'لا توجد بطاقات في الرئيسية' : 'No cards on Home',
        HomeFeedKind.listings =>
          _isArabic ? 'لا توجد بطاقات إعلانات' : 'No listing cards',
        HomeFeedKind.requests =>
          _isArabic ? 'لا توجد بطاقات طلبات' : 'No request cards',
      };
      final pipeL = _nestedDashboardPipelineL;
      final pipeR = _nestedDashboardPipelineR;
      final likelyHasServerDataButFiltered =
          loadedPropertyRows > 0 || loadedRequestRows > 0;
      final canBenefitFromReset = _hasActiveTopFilters ||
          _hiddenPropertyIds.isNotEmpty ||
          _hiddenMarketRequestIds.isNotEmpty ||
          (showListings && pipeL.server > 0 && pipeL.shown == 0) ||
          (showRequests && pipeR.server > 0 && pipeR.shown == 0);
      final marketReqErr = _shortUserFacingApiError(_errorMarketRequests);

      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                  icon,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Text(
                  _isArabic
                      ? 'جرّب تعديل البحث أو مسح الفلاتر ثم التحديث.'
                      : 'Try adjusting search, clearing filters, or pull to refresh.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 14),
                  ..._homeFeedEmptyDiagnosticBlocks(
                    showListings: showListings,
                    showRequests: showRequests,
                    textColor: cs.onSurfaceVariant,
                  ),
                ],
                if (_hasActiveTopFilters) ...[
                  const SizedBox(height: 10),
                  Text(
                    _isArabic
                        ? 'فلاتر علوية نشطة — قد تقلّل النتائج الظاهرة.'
                        : 'Some top filters are on — they may reduce visible results.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                  ),
                ],
                if (showRequests &&
                    marketReqErr != null &&
                    marketReqErr.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Material(
                    color: cs.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.cloud_off_outlined,
                            size: 20,
                            color: cs.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isArabic
                                  ? 'خطأ أثناء تحميل طلبات السوق: $marketReqErr'
                                  : 'Market requests load error: $marketReqErr',
                              style: TextStyle(
                                color: cs.onErrorContainer,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (likelyHasServerDataButFiltered || canBenefitFromReset) ...[
                  const SizedBox(height: 14),
                  Text(
                    _isArabic
                        ? 'إن كان السبب فلاتر التطبيق أو الإخفاء المحلي، استخدم الزر أدناه ثم أعد التحديث.'
                        : 'If filters or local hide rules caused this, use the button below and refresh.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      AppHaptics.light();
                      _clearAllTopFilters();
                      unawaited(AppRefreshBlockingOverlay.run(
                        context,
                        isAr: _isArabic,
                        task: () => _retryWithOfflineHint(_reloadAll),
                      ));
                    },
                    icon: Icon(appGlyph(Icons.restart_alt_rounded)),
                    label: Text(
                      _isArabic
                          ? 'إعادة ضبط الفلاتر وتحديث'
                          : 'Reset filters & refresh',
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: () => unawaited(AppRefreshBlockingOverlay.run(
                    context,
                    isAr: _isArabic,
                    task: () => _retryWithOfflineHint(_reloadAll),
                  )),
                  icon: const Icon(Icons.refresh),
                  label: Text(_isArabic ? 'تحديث' : 'Refresh'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // في «الكل»، وحّد الإعلانات والطلبات زمنياً على كل المنصات.
    final useMergedTimeline =
        _homeFeedKind == HomeFeedKind.all && showListings && showRequests;

    // ابنِ التسليمة دائماً من القوائم الممرَّرة — لا تعتمد على كاش قد يفرغ الإطار.
    var mixedEntries = useMergedTimeline
        ? (homeItems.isNotEmpty || homeRequestsFiltered.isNotEmpty
            ? buildMixedHomeTimeline(homeItems, homeRequestsFiltered)
            : (filtersHidePassedCards
                ? const <HomeMixedFeedEntry>[]
                : _nestedDashboardMixedEntries))
        : const <HomeMixedFeedEntry>[];
    if (useMergedTimeline &&
        mixedEntries.isEmpty &&
        (homeItems.isNotEmpty || homeRequestsFiltered.isNotEmpty)) {
      mixedEntries = <HomeMixedFeedEntry>[
        ...homeItems.map(HomeMixedFeedEntry.listing),
        ...homeRequestsFiltered.map(HomeMixedFeedEntry.request),
      ];
    }
    mixedEntries = _pinRevealedMixedFirst(mixedEntries);

    final localPaidRequestsAtTop =
        _homeFeedKind == HomeFeedKind.all && !useMergedTimeline
            ? homeRequestsFiltered
                .where(
                  (request) => InstantMarketRequestFeed.isLocalPaidPriorityPin(
                    request,
                    viewerRegion: _regionFilter.trim().isNotEmpty
                        ? _regionFilter.trim()
                        : _cityFilter.trim(),
                    viewerLat: _myLat,
                    viewerLng: _myLng,
                  ),
                )
                .toList(growable: false)
            : const <MarketPropertyRequestRow>[];
    final localPaidRequestIdsAtTop =
        localPaidRequestsAtTop.map((request) => request.id).toSet();
    final remainingHomeRequests = localPaidRequestIdsAtTop.isEmpty
        ? homeRequestsFiltered
        : homeRequestsFiltered
            .where((request) => !localPaidRequestIdsAtTop.contains(request.id))
            .toList(growable: false);
    final localPaidRequestBlock = localPaidRequestsAtTop.isEmpty
        ? const SizedBox.shrink()
        : _buildMarketRequestsHomeSection(localPaidRequestsAtTop);
    final webHomeHasRequestsBlock = !useMergedTimeline &&
        (showRequests &&
            (localPaidRequestsAtTop.isNotEmpty ||
                remainingHomeRequests.isNotEmpty));
    final gridStandaloneScrollOnWeb = kIsWeb &&
        !useMergedTimeline &&
        showListings &&
        homeItems.isNotEmpty &&
        !webHomeHasRequestsBlock;

    final mixedBlock = (!useMergedTimeline || mixedEntries.isEmpty)
        ? const SizedBox.shrink()
        : RepaintBoundary(
            child: _HomeMixedTimeline(
              entries: mixedEntries,
              // ويب: مرّر المتحكم صراحة وprimaryScroll=false — primary:true كان يُظهر النتائج بلا بطاقات.
              scrollController: onboardingScroll,
              primaryScroll: true,
              currentUserId: _uid.isEmpty ? 'guest' : _uid,
              isAr: _isArabic,
              bankColor: _brandPrimary,
              isFav: (id) => _isFav(id),
              onToggleFav: (id) => _toggleFav(id),
              onOpenDetails: (p) => _openDetails(p),
              activeHoldCount: (pid) => _activeReservationHoldCount(pid),
              isReserved: (pid) => _isReservedByAnyone(pid),
              reservedUntil: (pid) => _reservedUntil(pid),
              reservedByName: (pid) => _reservedByName(pid),
              onAddToCart: (p) => _addToCart(p),
              onEditProperty: _editProperty,
              onDeleteProperty: (p) => _requestDeleteProperty(p),
              timeAgo: _timeAgo,
              canShowCartButton: _isGuest || _cartReservationFeaturesEnabled,
              onPropertyViewsInteraction: (ctx, p, isOwner) {
                final pubId = (p.publishedByMarketerId ?? '').trim();
                final isPm = !_isGuest && _uid.isNotEmpty && pubId == _uid;
                PropertyViewService.showSheet(
                  context: ctx,
                  sb: _sb,
                  propertyId: p.id,
                  viewsCount: p.views,
                  isOwner: isOwner,
                  isPublishingMarketer: isPm,
                  isAr: _isArabic,
                );
              },
              onCopyListingWebLink: _copyListingPublicLink,
              onOpenMarketRequest: _openMarketRequestDetail,
              onEditMarketRequest: _editMarketRequest,
              onSubmitMarketRequestOffer: _isGuest
                  ? (r) => _showLoginDialog()
                  : (r) => _openMarketRequestDetail(r),
              marketRequestPriorityLabel: (r) =>
                  _marketRequestPriorityL10nLabel(l10n, r.requestPriority),
              previouslyOfferedRequest: (id) =>
                  _marketRequestIdsPreviouslyOffered.contains(id),
              suppressPublicOwnerIdentityOnCards: true,
              onShareListingFromCard: _shareListingFromCard,
              onHomeHideFromFeed: _isGuest
                  ? (p) async => _showLoginDialog()
                  : _onHomeHideProperty,
              onHomeReportListing: _isGuest
                  ? (p) async => _showLoginDialog()
                  : _onHomeReportProperty,
              onHomeHideMarketRequest: _isGuest
                  ? (r) async => _showLoginDialog()
                  : _onHomeHideMarketRequest,
              onHomeReportMarketRequest: _isGuest
                  ? (r) async => _showLoginDialog()
                  : _onHomeReportMarketRequest,
              homeFeedShowsHiddenOnly: _homeShowHiddenOnly,
              onRestorePropertyToHome:
                  _isGuest ? null : _onRestorePropertyToHome,
              onWithdrawPropertyReport:
                  _isGuest ? null : _onWithdrawPropertyReport,
              onRestoreMarketRequest: _isGuest ? null : _onRestoreMarketRequest,
              onCopyMarketRequestWebLink: _copyMarketRequestPublicLink,
              onShareMarketRequestFromCard: _shareMarketRequestFromCard,
              marketRequestApplicantCount: (id) =>
                  _homeRequestApplicantCounts[id] ?? 0,
            ),
          );

    final grid = useMergedTimeline
        ? const SizedBox.shrink()
        : ((!showListings || homeItems.isEmpty)
            ? const SizedBox.shrink()
            : RepaintBoundary(
                child: _PropertyGrid(
                  items: homeItems,
                  scrollController:
                      gridStandaloneScrollOnWeb ? onboardingScroll : null,
                  primaryScroll: gridStandaloneScrollOnWeb,
                  currentUserId: _uid.isEmpty ? 'guest' : _uid,
                  isAr: _isArabic,
                  bankColor: _brandPrimary,
                  isFav: (id) => _isFav(id),
                  onToggleFav: (id) => _toggleFav(id),
                  onOpenDetails: (p) => _openDetails(p),
                  activeHoldCount: (pid) => _activeReservationHoldCount(pid),
                  isReserved: (pid) => _isReservedByAnyone(pid),
                  reservedUntil: (pid) => _reservedUntil(pid),
                  reservedByName: (pid) => _reservedByName(pid),
                  onAddToCart: (p) => _addToCart(p),
                  // الرئيسية للاستكشاف: كالنسخة القديمة — لا تعديل/حذف من الشبكة (يُدار من «إعلاناتي»).
                  showEditDelete: false,
                  onEditProperty: _editProperty,
                  onDeleteProperty: (p) => _requestDeleteProperty(p),
                  timeAgo: _timeAgo,
                  canShowCartButton:
                      _isGuest || _cartReservationFeaturesEnabled,
                  showListingQuickActions: false,
                  onCopyListingWebLink: _copyListingPublicLink,
                  suppressPublicOwnerIdentityOnCards: true,
                  onShareListingFromCard: _shareListingFromCard,
                  onHomeHideFromFeed: _isGuest
                      ? (p) async => _showLoginDialog()
                      : _onHomeHideProperty,
                  onHomeReportListing: _isGuest
                      ? (p) async => _showLoginDialog()
                      : _onHomeReportProperty,
                  homeFeedShowsHiddenOnly: _homeShowHiddenOnly,
                  onRestorePropertyToHome:
                      _isGuest ? null : _onRestorePropertyToHome,
                  onWithdrawPropertyReport:
                      _isGuest ? null : _onWithdrawPropertyReport,
                  onPropertyViewsInteraction: (ctx, p, isOwner) {
                    final pubId = (p.publishedByMarketerId ?? '').trim();
                    final isPm = !_isGuest && _uid.isNotEmpty && pubId == _uid;
                    PropertyViewService.showSheet(
                      context: ctx,
                      sb: _sb,
                      propertyId: p.id,
                      viewsCount: p.views,
                      isOwner: isOwner,
                      isPublishingMarketer: isPm,
                      isAr: _isArabic,
                    );
                  },
                ),
              ));

    final requestBlock = useMergedTimeline
        ? const SizedBox.shrink()
        : ((!showRequests || remainingHomeRequests.isEmpty)
            ? const SizedBox.shrink()
            : _buildMarketRequestsHomeSection(remainingHomeRequests));

    final listingsHiddenByFilters = showListings &&
        homeItems.isEmpty &&
        loadedPropertyRows > 0 &&
        _errorHome == null;
    final requestsHiddenByFilters = showRequests &&
        homeRequestsFiltered.isEmpty &&
        loadedRequestRows > 0 &&
        (_errorMarketRequests == null || _errorMarketRequests!.trim().isEmpty);

    // وضع «الكل»: لا تُظهر بانر الفلاتر إن وُجدت نتائج ظاهرة من أحد المصدرين
    // (كان يظهر «البيانات موجودة لكن الفلاتر…» رغم listings=1 في الويب).
    final anyVisibleFeed =
        homeItems.isNotEmpty || homeRequestsFiltered.isNotEmpty;
    final showFilterHint = _homeFeedKind == HomeFeedKind.all
        ? (!anyVisibleFeed &&
            (listingsHiddenByFilters || requestsHiddenByFilters))
        : (listingsHiddenByFilters || requestsHiddenByFilters);

    final filterHintBanner = showFilterHint
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Material(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.filter_alt_outlined,
                          color: cs.onSecondaryContainer,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isArabic
                                ? 'البيانات موجودة لكن الفلاتر أو الإخفاء المحلي قد يخفيان بعض النتائج.'
                                : 'Data is loaded, but filters or your local hide-from-home list may be hiding items.',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: cs.onSecondaryContainer,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_hasActiveTopFilters ||
                        _hiddenPropertyIds.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (_hiddenPropertyIds.isNotEmpty)
                            Chip(
                              label: Text(
                                _isArabic
                                    ? 'إعلانات مخفية محلياً: ${_hiddenPropertyIds.length}'
                                    : 'Locally hidden listings: ${_hiddenPropertyIds.length}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          if (_hiddenMarketRequestIds.isNotEmpty)
                            Chip(
                              label: Text(
                                _isArabic
                                    ? 'طلبات مخفية: ${_hiddenMarketRequestIds.length}'
                                    : 'Hidden requests: ${_hiddenMarketRequestIds.length}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        AppHaptics.light();
                        _clearAllTopFilters();
                      },
                      icon: Icon(appGlyph(Icons.restart_alt_rounded)),
                      label: Text(
                        _isArabic ? 'إعادة ضبط الفلاتر' : 'Reset filters',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        : const SizedBox.shrink();

    const homeIdentityBanner = SizedBox.shrink();

    final mainColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        homeIdentityBanner,
        filterHintBanner,
        if (suppressFullPageHomeListingError && !_isGuest) ...[
          Material(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    appGlyph(Icons.warning_amber_rounded),
                    color: cs.onErrorContainer,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isArabic
                          ? 'تعذّر تحديث إعلانات العقارات؛ طلبات السوق تظهر أدناه. اضغط تحديث لإعادة المحاولة.'
                          : 'Property listings could not be refreshed; market requests are shown below. Tap refresh to retry.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onErrorContainer,
                        height: 1.35,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(AppRefreshBlockingOverlay.run(
                      context,
                      isAr: _isArabic,
                      task: () => _retryWithOfflineHint(() async {
                        await _loadHome(force: true);
                      }),
                    )),
                    child: Text(_isArabic ? 'تحديث' : 'Refresh'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        mixedBlock,
        localPaidRequestBlock,
        grid,
        requestBlock,
      ],
    );

    // ويب: قائمة واحدة قابلة للتمرير داخل Expanded — تجنّب ListView shrinkWrap داخل SingleChildScrollView.
    if (kIsWeb && useMergedTimeline && mixedEntries.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          homeIdentityBanner,
          filterHintBanner,
          if (suppressFullPageHomeListingError && !_isGuest) ...[
            Material(
              color: cs.errorContainer,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      appGlyph(Icons.warning_amber_rounded),
                      color: cs.onErrorContainer,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isArabic
                            ? 'تعذّر تحديث إعلانات العقارات؛ طلبات السوق تظهر أدناه.'
                            : 'Property listings could not refresh; market requests below.',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: cs.onErrorContainer,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Expanded(child: mixedBlock),
        ],
      );
    }

    // ويب: ارسم البطاقات مباشرة — تجنّب LayoutBuilder/grid shrink داخل ListView.
    if (kIsWeb) {
      var paintListings = showListings ? homeItems : const <Property>[];
      var paintRequests = showRequests
          ? homeRequestsFiltered
          : const <MarketPropertyRequestRow>[];
      if (paintListings.isEmpty &&
          paintRequests.isEmpty &&
          (loadedPropertyRows > 0 || loadedRequestRows > 0)) {
        // لا تُرجع القوائم الخام: كانت تُظهر لصاحب الصفقة بطاقات أخفاها فلتر السلة/العرض.
        WebBootstrapDiag.warn(
          'home.paint',
          'filter emptied UI — keep filtered empty '
              'rawListings=${_all.length} rawRequests=${_marketHomeRequests.length} '
              'cart=${_cart.length} myOffers=${_marketRequestIdsWithMyPendingOffer.length}',
        );
      }
      // لا تُغرق الـ Console — سجّل عند تغيّر العدد فقط.
      final paintSig =
          '${paintListings.length}|${paintRequests.length}|$_homeFeedKind';
      if (_lastWebHomePaintSig != paintSig) {
        _lastWebHomePaintSig = paintSig;
        WebBootstrapDiag.log(
          'home.paint',
          'direct listings=${paintListings.length} requests=${paintRequests.length} kind=$_homeFeedKind',
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          homeIdentityBanner,
          filterHintBanner,
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // شاشات كبيرة ≥600: أعمدة متعددة؛ جوال/ضيّق: عمود واحد — دون GridView shrink.
                final cross = _homeListingGridCrossAxisCount(
                    constraints.maxWidth, context);
                const spacing = 12.0;
                final equalH = _homeListingGridEqualCardHeight(
                  maxWidth: constraints.maxWidth,
                  crossAxisCount: cross,
                  horizontalPadding: 24,
                  spacing: spacing,
                );
                // خليط مرتّب: المستعجل/الفوري المدفوع أولاً ثم الأحدث.
                final mixedPaint = _pinRevealedMixedFirst(
                  buildMixedHomeTimeline(
                    paintListings,
                    paintRequests,
                    limit: paintListings.length + paintRequests.length,
                  ),
                );
                final totalCards = mixedPaint.length;
                if (totalCards == 0) {
                  // أثناء التحميل أو قبل أول جلب ناجح: لا رسالة فارغة مضلّلة.
                  if (homeFeedStillLoading &&
                      _lastHomeFetch == null &&
                      loadedPropertyRows == 0 &&
                      loadedRequestRows == 0) {
                    return const PropertyCardSkeletonList(
                      count: 6,
                      topPadding: 16,
                    );
                  }
                  return ListView(
                    controller: onboardingScroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 48, 12, 24),
                    children: [
                      Text(
                        _isArabic ? 'لا توجد بطاقات للعرض' : 'No cards to show',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                }

                Widget listingCard(Property p) {
                  final isOwner = p.ownerId == _uid;
                  return _wrapFreshPublishGlow(
                    active: _isFreshPublishRevealProperty(p.id),
                    child: _RealEstateCard(
                      property: p,
                      isOwner: isOwner,
                      isAr: _isArabic,
                      bankColor: _brandPrimary,
                      favorite: !_isGuest && _isFav(p.id),
                      onToggleFav: () => _toggleFav(p.id),
                      onOpenDetails: () => _openDetails(p),
                      activeCartHoldsCount: _activeReservationHoldCount(p.id),
                      isReserved: _isReservedByAnyone(p.id),
                      reservedUntil: _reservedUntil(p.id),
                      reservedByName: _reservedByName(p.id),
                      onAddToCart: (_isGuest || _cartReservationFeaturesEnabled)
                          ? () => _addToCart(p)
                          : null,
                      currentUserId: _uid.isEmpty ? 'guest' : _uid,
                      showEditDelete: false,
                      onEditProperty: null,
                      onDeleteProperty: null,
                      timeAgo: _timeAgo,
                      canShowCartButton:
                          _isGuest || _cartReservationFeaturesEnabled,
                      showListingQuickActions: false,
                      suppressPublicOwnerIdentity: true,
                      // الضيف: لا بيانات مسوّق على بطاقة الرئيسية.
                      showRegulatoryIdentityOnCard: false,
                      omitMarketingLicenseEntriesOnCard: true,
                      preferStaticPrimaryImage: true,
                      onCopyListingWebLink: _copyListingPublicLink,
                      onShareListingFromCard: () => _shareListingFromCard(p),
                      onHomeHideFromFeed: _isGuest
                          ? (x) async => _showLoginDialog()
                          : _onHomeHideProperty,
                      onHomeReportListing: _isGuest
                          ? (x) async => _showLoginDialog()
                          : _onHomeReportProperty,
                      homeFeedShowsHiddenOnly: _homeShowHiddenOnly,
                      onRestorePropertyToHome:
                          _isGuest ? null : _onRestorePropertyToHome,
                      onWithdrawPropertyReport:
                          _isGuest ? null : _onWithdrawPropertyReport,
                    ),
                  );
                }

                Widget requestCard(MarketPropertyRequestRow r) {
                  return _wrapFreshPublishGlow(
                    active: _isFreshPublishRevealRequest(r.id),
                    child: _MarketRequestListingStyleCard(
                      request: r,
                      isAr: _isArabic,
                      bankColor: _brandPrimary,
                      currentUserId: _uid.isEmpty ? 'guest' : _uid,
                      timeAgo: _timeAgo,
                      priorityLabel: _marketRequestPriorityL10nLabel(
                        l10n,
                        r.requestPriority,
                      ),
                      dealApplicantCount:
                          _homeRequestApplicantCounts[r.id] ?? 0,
                      previouslyOffered:
                          _marketRequestIdsPreviouslyOffered.contains(r.id),
                      onOpen: () => _openMarketRequestDetail(r),
                      onSubmitOffer: () => _isGuest
                          ? _showLoginDialog()
                          : _openMarketRequestDetail(
                              r,
                            ),
                      dealSubscriptionBlocked: dealSubBlocked,
                      onSubscribeForDeal: _isGuest || !dealSubBlocked
                          ? null
                          : () => openDealSubscribe(r.id),
                      homeFeedShowsHiddenOnly: _homeShowHiddenOnly,
                      onRestoreMarketRequest:
                          _isGuest ? null : _onRestoreMarketRequest,
                      onHomeHideMarketRequest: _isGuest
                          ? (row) async => _showLoginDialog()
                          : _onHomeHideMarketRequest,
                      onHomeReportMarketRequest:
                          _isGuest ? null : _onHomeReportMarketRequest,
                      onCopyMarketRequestWebLink: _copyMarketRequestPublicLink,
                      onShareMarketRequestFromCard: _shareMarketRequestFromCard,
                    ),
                  );
                }

                Widget cardAt(int i) {
                  final e = mixedPaint[i];
                  final p = e.listing;
                  if (p != null) return listingCard(p);
                  final req = e.request;
                  if (req == null) return const SizedBox.shrink();
                  return requestCard(req);
                }

                final rowCount = (totalCards + cross - 1) ~/ cross;
                return ListView.separated(
                  cacheExtent: 420,
                  controller: onboardingScroll,
                  primary: false,
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.manual,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  itemCount: rowCount,
                  separatorBuilder: (_, __) => const SizedBox(height: spacing),
                  itemBuilder: (context, row) {
                    final start = row * cross;
                    return _listingFeedCardsRow(
                      cross: cross,
                      start: start,
                      total: totalCards,
                      spacing: spacing,
                      equalH: equalH,
                      cardAt: cardAt,
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      controller: onboardingScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      child: mainColumn,
    );
  }

  // =========================
  // Build my ads body (محسّنة)
  // =========================
  Widget _buildMyAdsHub() {
    _ensureSubTabControllers();
    final publisherPage = _buildMyAdsMarketingHub(sortedMineForHub());
    if (_isGuest) return publisherPage;

    final cs = Theme.of(context).colorScheme;
    final options = _myPageRoleOptions;
    _ensureMyPageRoleTabsCtrl();
    final roleCtrl = _myPageRoleTabsCtrl;
    if (roleCtrl == null) return publisherPage;
    final narrow = MediaQuery.sizeOf(context).width < 380;
    final myItems = sortedMineForHub();

    Widget ownerPage() {
      if (!_isMarketingAccountType) return publisherPage;
      if (kIsWeb && !_hasOwnerRequestsData) {
        return _buildOwnerDirectMineCards(cs, myItems);
      }
      final ownerCtrl = _ownerTabsCtrl;
      if (ownerCtrl == null) return publisherPage;
      return _buildOwnerMyAds(cs, myItems, ownerCtrl);
    }

    Widget pageForRole(int kind) => switch (kind) {
          0 => publisherPage,
          1 => ownerPage(),
          _ => PhotographerHubPage(
              lang: widget.lang,
              embedAppBar: true,
              matchesMyPageFilters: _matchesMyPageRequestFilters,
            ),
        };

    return Column(
      children: [
        Material(
          color: cs.surface,
          child: TabBar(
            controller: roleCtrl,
            isScrollable: false,
            labelPadding: EdgeInsets.zero,
            labelColor: cs.primary,
            unselectedLabelColor: cs.onSurfaceVariant,
            indicatorColor: cs.primary,
            tabs: [
              for (final kind in options)
                Tab(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        switch (kind) {
                          0 => Icons.business_center_outlined,
                          1 => Icons.home_work_outlined,
                          _ => Icons.photo_camera_outlined,
                        },
                        size: narrow ? 15 : 17,
                      ),
                      SizedBox(width: narrow ? 3 : 6),
                      Flexible(
                        child: Text(
                          switch (kind) {
                            0 => _isArabic ? 'كمسوّق' : 'Marketer',
                            1 => _isArabic ? 'كمعلن' : 'Advertiser',
                            _ => _isArabic ? 'كمصور' : 'Photographer',
                          },
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: narrow ? 11 : 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (kind == 1 && _advertiserRoleBadgeCount() > 0) ...[
                        const SizedBox(width: 4),
                        Container(
                          constraints: const BoxConstraints(minWidth: 16),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: cs.error,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${_advertiserRoleBadgeCount()}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onError,
                              fontSize: narrow ? 9 : 10,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (_isMarketingAccountType)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Semantics(
              label: _isArabic ? 'فلتر التصوير' : 'Photography filter',
              child: _instantFilterBar(
                selected: _myPageAdvancedFilters.photoFilter,
                items: [
                  (value: 'all', label: _isArabic ? 'الكل' : 'All'),
                  (
                    value: 'required',
                    label: _isArabic ? 'بحاجة تصوير' : 'Needs photos',
                  ),
                  (
                    value: 'not_required',
                    label: _isArabic ? 'بلا تصوير' : 'No photos',
                  ),
                ],
                onSelect: (value) {
                  if (_myPageAdvancedFilters.photoFilter == value &&
                      _marketerPhotographyMarketFilter == value) {
                    return;
                  }
                  setState(() {
                    _myPageAdvancedFilters.photoFilter = value;
                    _marketerPhotographyMarketFilter = value;
                  });
                },
              ),
            ),
          ),
        Expanded(
          child: TabBarView(
            controller: roleCtrl,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final kind in options)
                KeyedSubtree(
                  key: ValueKey<String>('my-page-role-$kind'),
                  child: pageForRole(kind),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<List<SupportTicketRow>> _loadMySupportTickets() {
    if (_supportTicketCacheUserId != _uid) {
      _supportTicketCacheUserId = _uid;
      _mySupportTicketsFuture = null;
      _propertyEditTicketCountFutures.clear();
    }
    return _mySupportTicketsFuture ??= SupportTicketService(_sb).listMine(_uid);
  }

  Future<int> _propertyEditTicketCount(String propertyId) {
    return _propertyEditTicketCountFutures.putIfAbsent(propertyId, () async {
      final tickets = await _loadMySupportTickets();
      return tickets.where((ticket) {
        return ticket.details['ticket_category'] == 'property_edit_request' &&
            ticket.details['property_id']?.toString() == propertyId;
      }).length;
    });
  }

  Future<void> _requestPropertyEditBySupport(Property property) async {
    if (_isGuest || _uid.isEmpty) {
      _showLoginDialog();
      return;
    }

    final tickets = await _loadMySupportTickets();
    final count = tickets.where((ticket) {
      return ticket.details['ticket_category'] == 'property_edit_request' &&
          ticket.details['property_id']?.toString() == property.id;
    }).length;
    if (count >= SupportTicketService.maxPropertyEditRequests) {
      _propertyEditTicketCountFutures[property.id] = Future<int>.value(count);
      if (mounted) setState(() {});
      _toast(
        _isArabic
            ? 'استخدمت جميع طلبات التعديل المتاحة لهذا الإعلان.'
            : 'All edit requests for this listing have been used.',
        isError: true,
      );
      return;
    }

    final requestNotesController = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final notesReady = requestNotesController.text.trim().length >= 5;
          return AlertDialog(
            title: Text(
              _isArabic ? 'طلب تعديل الإعلان' : 'Request listing changes',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isArabic
                        ? 'لا يمكن تعديل الإعلان مباشرة من هذا المسار. اشرح التغيير المطلوب وسيراجعه فريق الإدارة، ويمكنك متابعة التذكرة من تبويب الدعم الفني.'
                        : 'Direct editing is unavailable here. Describe the requested change for review by the support team; track the ticket in Technical Support.',
                    style: const TextStyle(height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _isArabic
                        ? 'المتبقي: ${SupportTicketService.maxPropertyEditRequests - count} من ${SupportTicketService.maxPropertyEditRequests} طلبات'
                        : 'Remaining: ${SupportTicketService.maxPropertyEditRequests - count} of ${SupportTicketService.maxPropertyEditRequests} requests',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: requestNotesController,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 1000,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: _isArabic
                          ? 'ما التعديل المطلوب؟'
                          : 'What change do you need?',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_isArabic ? 'إلغاء' : 'Cancel'),
              ),
              FilledButton.icon(
                onPressed: notesReady
                    ? () => Navigator.pop(dialogContext, true)
                    : null,
                icon: Icon(appGlyph(Icons.support_agent_outlined)),
                label: Text(_isArabic ? 'رفع الطلب' : 'Submit request'),
              ),
            ],
          );
        },
      ),
    );
    final requestNotes = requestNotesController.text.trim();
    requestNotesController.dispose();
    if (accepted != true || !mounted) return;

    final submitted = await SupportTicketService(_sb).submit(
      kind: 'complaint',
      subject:
          _isArabic ? 'طلب تعديل إعلان عقاري' : 'Property listing edit request',
      body: '${property.title.trim()}\n$requestNotes',
      contactChannel: 'in_app',
      extraDetails: {
        'ticket_category': 'property_edit_request',
        'property_id': property.id,
        'property_title': property.title.trim(),
        'edit_request_number': count + 1,
      },
      allowFallback: false,
    );
    if (!mounted) return;
    if (submitted == null) {
      _toast(
        _isArabic
            ? 'تعذّر رفع الطلب. تحقّق من الاتصال ثم أعد المحاولة.'
            : 'Could not submit the request. Check your connection and try again.',
        isError: true,
      );
      return;
    }

    _mySupportTicketsFuture = Future<List<SupportTicketRow>>.value([
      ...tickets,
      submitted,
    ]);
    _propertyEditTicketCountFutures[property.id] = Future<int>.value(count + 1);
    _supportHubRefreshToken++;
    setState(() {});
    _toast(
      _isArabic
          ? 'تم رفع طلب التعديل. يمكنك متابعة حالته في الدعم الفني.'
          : 'Edit request submitted. Track its status in Technical Support.',
    );
    await _openSupportHubOverlay();
  }

  Widget _mySubmissionPropertyActions(Property property) {
    final detailsButton = OutlinedButton.icon(
      onPressed: () => _openDetails(property),
      icon: Icon(appGlyph(Icons.open_in_new_rounded), size: 18),
      label: Text(
        _isArabic ? 'تفاصيل العقار' : 'Property details',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
    );
    if (property.ownerId != _uid || _uid.isEmpty) {
      return SizedBox(width: double.infinity, child: detailsButton);
    }

    return FutureBuilder<int>(
      future: _propertyEditTicketCount(property.id),
      builder: (context, snapshot) {
        final count = snapshot.data;
        if (count != null &&
            count >= SupportTicketService.maxPropertyEditRequests) {
          return SizedBox(width: double.infinity, child: detailsButton);
        }
        final editButton = OutlinedButton.icon(
          onPressed: count == null
              ? null
              : () => unawaited(_requestPropertyEditBySupport(property)),
          icon: count == null
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.edit_outlined, size: 18),
          label: Text(
            count == null
                ? (_isArabic ? 'جارٍ التحقق' : 'Checking')
                : (_isArabic ? 'تعديل الإعلان' : 'Request edit'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          ),
        );
        return Row(
          children: [
            Expanded(child: detailsButton),
            const SizedBox(width: 8),
            Expanded(child: editButton),
          ],
        );
      },
    );
  }

  // =========================
  // Build «طلباتي»: إعلاناتي + طلبات السوق التي قدّمتها (بطاقات كالرئيسية)
  // =========================
  Widget _buildMySubmissionsBody() {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final onboardingScroll = _scrollControllerForOnboardingTab(2);

    if (_isGuest) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'سجّل الدخول لعرض طلباتك'
                      : 'Log in to view your submissions',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _navigateToLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                  ),
                  child: Text(
                    l10n.loginNowLabel,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // طلباتي/إعلاناتي: ملكي + ما نشرتُه — بدون فلتر الظهور العام للرئيسية.
    final mineFiltered = filterListDashboard(
      _propertiesOwnedOrPublishedByMe(),
      includeMyPipelineListings: true,
      searchQuery: _submissionsSearchQuery,
      facets: _submissionsAdvanced,
    );
    // طلبات السوق التي قدّمتها أنا (مسار مخصّص) — لا تعتمد على فيد الرئيسية فقط.
    final myReqSource = _myMarketSubmissions.isNotEmpty
        ? _myMarketSubmissions
        : _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList();
    final myReq = filterMarketRequests(
      myReqSource,
      forMySubmissions: true,
      searchQuery: _submissionsSearchQuery,
      facets: _submissionsAdvanced,
    );

    final loading = _loadingMine ||
        (_uid.isNotEmpty &&
            (_loadingMarketRequests || _loadingMyMarketSubmissions));
    final hasPartialSubmissions = mineFiltered.isNotEmpty || myReq.isNotEmpty;

    // ويب: لا تبقَ على الهيكل العظمي أكثر من اللازم — اعرض ما توفر فوراً.
    if (loading && !hasPartialSubmissions && !kIsWeb) {
      return const PropertyCardSkeletonList(
        count: 6,
        topPadding: 16,
      );
    }
    if (kIsWeb && loading && !hasPartialSubmissions) {
      // إن كانت mine جاهزة عبر مسار آخر ستظهر أعلاه؛ وإلا هيكل قصير جداً.
      return const PropertyCardSkeletonList(
        count: 2,
        topPadding: 16,
      );
    }

    if (_errorMine != null &&
        _mine.isEmpty &&
        mineFiltered.isEmpty &&
        myReq.isEmpty) {
      final offline = _isOfflineErrorStr(_errorMine);
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 80),
          Icon(Icons.wifi_off_outlined, size: 44, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Center(
            child: Text(
              offline ? l10n.noInternetConnectionTitle : _failLoadTitle(),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              offline ? l10n.ensureInternetThenRetry : _failLoadSubtitle(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: () => _retryWithOfflineHint(
                () async {
                  await _loadMineAndOffers(force: true);
                  await _loadMyMarketSubmissions(force: true);
                },
              ),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retryLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (mineFiltered.isEmpty && myReq.isEmpty) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.assignment_turned_in_outlined,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'لا توجد طلبات أو إعلانات مرسلة بعد'
                      : 'No submitted requests or listings yet',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurface,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _isArabic
                      ? 'أضف إعلانًا أو طلبًا عقاريًا، ثم ستظهر حالته وتفاصيله هنا.'
                      : 'Create a listing or a property request, then its status and details will appear here.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: _goDashboardHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text(l10n.navHome),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final marketErr = (_errorMarketRequests ?? '').trim();
    // ويب/سطح مكتب: صفوف شبكة ذكية (1 أو 2 أو 3 أعمدة) — بدون shrinkWrap GridView.
    return LayoutBuilder(
      builder: (context, constraints) {
        final layoutW =
            constraints.maxWidth.isFinite && constraints.maxWidth > 80
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
        final cross = _homeListingGridCrossAxisCount(layoutW, context);
        const spacing = 12.0;
        final equalH = _homeListingGridEqualCardHeight(
          maxWidth: layoutW,
          crossAxisCount: cross,
          horizontalPadding: 24,
          spacing: spacing,
        );
        final invUsed = _activeInventoryCardCount;
        const invMax = DealInventoryPolicy.maxActiveListingsAndRequests;
        final countBar = Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l10n.cartActiveCount(invUsed, invMax),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
          ),
        );
        final errBanner = marketErr.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: cs.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline,
                            size: 20, color: cs.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _isArabic
                                ? 'تعذّر تحديث بعض طلبات السوق: $marketErr'
                                : 'Some market requests could not refresh: $marketErr',
                            style: TextStyle(
                              color: cs.onErrorContainer,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : null;
        final kindTabs = <({HomeFeedKind kind, IconData icon, String label})>[
          (
            kind: HomeFeedKind.all,
            icon: Icons.grid_view_rounded,
            label: _isArabic ? 'الكل' : 'All',
          ),
          (
            kind: HomeFeedKind.requests,
            icon: Icons.request_quote_outlined,
            label: _isArabic ? 'الطلبات' : 'Requests',
          ),
          (
            kind: HomeFeedKind.listings,
            icon: Icons.home_work_outlined,
            label: _isArabic ? 'الإعلانات' : 'Listings',
          ),
        ];
        final kindFilter = Semantics(
          label: _isArabic ? 'فلتر بطاقات صفحتي' : 'My page cards filter',
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _brandPrimary.withValues(alpha: _op(22)),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                for (final item in kindTabs)
                  Expanded(
                    child: Material(
                      color: _homeFeedKind == item.kind
                          ? _brandPrimary
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () => _setHomeFeedKind(item.kind),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.icon,
                                size: 17,
                                color: _homeFeedKind == item.kind
                                    ? Colors.white
                                    : cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: _homeFeedKind == item.kind
                                        ? Colors.white
                                        : cs.onSurfaceVariant,
                                    height: 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: kindFilter,
            ),
            countBar,
            if (errBanner != null) errBanner,
          ],
        );

        Widget listingCard(Property p) {
          final isOwner = p.ownerId == _uid;
          final card = _RealEstateCard(
            property: p,
            isOwner: isOwner,
            isAr: _isArabic,
            bankColor: _brandPrimary,
            favorite: !_isGuest && _isFav(p.id),
            onToggleFav: () => _toggleFav(p.id),
            onOpenDetails: () => _openDetails(p),
            activeCartHoldsCount: _activeReservationHoldCount(p.id),
            isReserved: _isReservedByAnyone(p.id),
            reservedUntil: _reservedUntil(p.id),
            reservedByName: _reservedByName(p.id),
            onAddToCart:
                _cartReservationFeaturesEnabled ? () => _addToCart(p) : null,
            currentUserId: _uid.isEmpty ? 'guest' : _uid,
            showEditDelete: isOwner,
            onEditProperty: null,
            onDeleteProperty: isOwner ? () => _requestDeleteProperty(p) : null,
            timeAgo: _timeAgo,
            canShowCartButton: _cartReservationFeaturesEnabled,
            showListingQuickActions: !isOwner,
            cardBelowMainRow: isOwner ? _mySubmissionPropertyActions(p) : null,
            onCopyListingWebLink: _copyListingPublicLink,
            suppressPublicOwnerIdentity: true,
            showRegulatoryIdentityOnCard: false,
            omitMarketingLicenseEntriesOnCard: true,
            showMyPageCardMetrics: true,
            onShareListingFromCard: () => _shareListingFromCard(p),
            preferStaticPrimaryImage: true,
            relaxTextTruncation: true,
          );
          return _wrapMinePublishedListingCard(
            card: card,
            property: p,
            currentUserId: _uid,
            isAr: _isArabic,
          );
        }

        Widget requestCard(MarketPropertyRequestRow r) {
          return _MarketRequestListingStyleCard(
            request: r,
            isAr: _isArabic,
            bankColor: _brandPrimary,
            currentUserId: _uid.isEmpty ? 'guest' : _uid,
            timeAgo: _timeAgo,
            priorityLabel: _marketRequestPriorityL10nLabel(
              l10n,
              r.requestPriority,
            ),
            dealApplicantCount: _homeRequestApplicantCounts[r.id] ?? 0,
            onOpen: () => _openMarketRequestDetail(r),
            onEditMarketRequest: _editMarketRequest,
            onSubmitOffer: () =>
                _isGuest ? _showLoginDialog() : _openMarketRequestDetail(r),
            onCopyMarketRequestWebLink: _copyMarketRequestPublicLink,
            onShareMarketRequestFromCard: _shareMarketRequestFromCard,
          );
        }

        final showListings = _homeFeedKind == HomeFeedKind.all ||
            _homeFeedKind == HomeFeedKind.listings;
        final showRequests = _homeFeedKind == HomeFeedKind.all ||
            _homeFeedKind == HomeFeedKind.requests;
        final visibleListings =
            showListings ? mineFiltered : const <Property>[];
        final visibleRequests =
            showRequests ? myReq : const <MarketPropertyRequestRow>[];
        final mixedMine = buildMixedHomeTimeline(
          visibleListings,
          visibleRequests,
          limit: visibleListings.length + visibleRequests.length,
          pinPaidRequests: false,
        )..sort((a, b) {
            final fa = a.listing?.isFeatured == true;
            final fb = b.listing?.isFeatured == true;
            if (fa != fb) return fa ? -1 : 1;
            return b.sortAt.compareTo(a.sortAt);
          });
        final totalCards = mixedMine.length;
        Widget cardAt(int i) {
          final e = mixedMine[i];
          final p = e.listing;
          if (p != null) return listingCard(p);
          return requestCard(e.request!);
        }

        final rowCount =
            totalCards == 0 ? 0 : (totalCards + cross - 1) ~/ cross;
        final itemCount =
            (header != null ? 1 : 0) + (totalCards == 0 ? 1 : rowCount);

        return ListView.separated(
          cacheExtent: 420,
          controller: onboardingScroll,
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          itemCount: itemCount,
          separatorBuilder: (_, __) => const SizedBox(height: spacing),
          itemBuilder: (context, i) {
            if (header != null && i == 0) return header;
            final rowIdx = i - (header != null ? 1 : 0);
            if (totalCards == 0) {
              return Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  _isArabic
                      ? 'لا توجد إعلانات أو طلبات هنا بعد'
                      : 'No listings or requests here yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              );
            }
            final start = rowIdx * cross;
            return _listingFeedCardsRow(
              cross: cross,
              start: start,
              total: totalCards,
              spacing: spacing,
              equalH: equalH,
              cardAt: cardAt,
            );
          },
        );
      },
    );
  }

  // =========================
  // Build favorites body
  // =========================
  Widget _buildFavoritesBody(List<Property> favItems) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final onboardingScroll = _scrollControllerForOnboardingTab(2);

    if (_loadingFavorites && favItems.isEmpty) {
      return const PropertyCardSkeletonList(count: 6, topPadding: 16);
    }

    if (_errorFavorites != null) {
      final offline = _isOfflineErrorStr(_errorFavorites);

      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 80),
          Icon(Icons.wifi_off_outlined, size: 44, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Center(
            child: Text(
              offline ? l10n.noInternetConnectionTitle : _failLoadTitle(),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              offline ? l10n.ensureInternetThenRetry : _failLoadSubtitle(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          if (kDebugMode) Text(_errorFavorites!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: () => _retryWithOfflineHint(
                () => _loadFavoritesList(force: true),
              ),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retryLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_isGuest) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'سجّل الدخول لعرض المفضلة'
                      : 'Login to view favorites',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Center(
                  child: ElevatedButton(
                    onPressed: _navigateToLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                    child: Text(
                      l10n.loginNowLabel,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (favItems.isEmpty) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.favorite_border,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic ? 'لا توجد عناصر في المفضلة' : 'No favorites yet',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: _goDashboardHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text(
                    _isArabic ? 'استعرض الإعلانات' : 'Browse Listings',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return _PropertyGrid(
      items: favItems,
      currentUserId: _uid.isEmpty ? 'guest' : _uid,
      isAr: _isArabic,
      bankColor: _brandPrimary,
      isFav: (id) => _isFav(id),
      onToggleFav: (id) => _toggleFav(id),
      onOpenDetails: (p) => _openDetails(p),
      activeHoldCount: (pid) => _activeReservationHoldCount(pid),
      isReserved: (pid) => _isReservedByAnyone(pid),
      reservedUntil: (pid) => _reservedUntil(pid),
      reservedByName: (pid) => _reservedByName(pid),
      onAddToCart: (p) => _addToCart(p),
      showEditDelete: true,
      onEditProperty: _editProperty,
      onDeleteProperty: (p) => _requestDeleteProperty(p),
      timeAgo: _timeAgo,
      canShowCartButton: _cartReservationFeaturesEnabled,
      showListingQuickActions: false,
      onCopyListingWebLink: _copyListingPublicLink,
      suppressPublicOwnerIdentityOnCards: false,
      onShareListingFromCard: _shareListingFromCard,
      onHomeHideFromFeed:
          _isGuest ? (p) async => _showLoginDialog() : _onHomeHideProperty,
      onHomeReportListing:
          _isGuest ? (p) async => _showLoginDialog() : _onHomeReportProperty,
      homeFeedShowsHiddenOnly: false,
      onRestorePropertyToHome: null,
      onWithdrawPropertyReport: null,
      onPropertyViewsInteraction: (ctx, p, isOwner) {
        final pubId = (p.publishedByMarketerId ?? '').trim();
        final isPm = !_isGuest && _uid.isNotEmpty && pubId == _uid;
        PropertyViewService.showSheet(
          context: ctx,
          sb: _sb,
          propertyId: p.id,
          viewsCount: p.views,
          isOwner: isOwner,
          isPublishingMarketer: isPm,
          isAr: _isArabic,
        );
      },
    );
  }

  Widget _buildDeskBody() {
    if (_isGuest) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _isArabic ? 'سجّل الدخول لفتح إدارتي.' : 'Sign in to open My desk.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
          ),
        ),
      );
    }

    if (!_accountRoleLoaded) {
      _hydrateAccountRoleFromCache();
    }
    if (!_accountRoleLoaded) {
      unawaited(_loadAccountRole());
      unawaited(_prefetchMyDeskWarm());
      return const DetailPageSkeleton();
    }

    const deskShellBack = true;
    if (AppRoleHelper.isMarketingRole(
            AppRoleHelper.fromAccountType(_accountType)) ||
        AppRoleHelper.isOrgEntity(_accountType)) {
      return AppKeyboardPad(
        child: MyOrganizationScreen(
          lang: widget.lang,
          suppressImpliedLeading: deskShellBack,
          embedAppBar: true,
        ),
      );
    }

    if (AppRoleHelper.isOwnerIndividual(_accountType)) {
      return AppKeyboardPad(
        child: OwnerIndividualDeskPage(
          lang: widget.lang,
          userId: _uid,
          accountType: _accountType,
          suppressImpliedLeading: deskShellBack,
          embedAppBar: true,
        ),
      );
    }

    if (_orgNavIsOwner ||
        AppRoleHelper.orgPermissionsOpenDeskShell(_orgMembershipPermissions)) {
      return AppKeyboardPad(
        child: MyOrganizationScreen(
          lang: widget.lang,
          suppressImpliedLeading: deskShellBack,
          embedAppBar: true,
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _isArabic
              ? 'تحقق من ربط حسابك بالمؤسسة ثم أعد المحاولة.'
              : 'Check your organization link and try again.',
          textAlign: TextAlign.center,
          style:
              const TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  void _returnFromExactMapLocation() {
    if (!_popDashboardBodyRoute() && mounted) {
      _ss(() => _bottomNavTransientIndex = null);
    }
  }

  Future<void> _openSupportHubOverlay() async {
    AppHaptics.light();
    if (!mounted) return;
    await _pushRootOverlay<void>(
      MaterialPageRoute<void>(
        builder: (_) => SupportHubScreen(
          userId: _isGuest ? '' : _uid,
          isAr: _isArabic,
          accentColor: _brandPrimary,
          onLogin: _navigateToLogin,
        ),
      ),
    );
  }

  // =========================
  // Build support hub (الدعم الفني)
  // =========================
  Widget _buildSupportHubBody() {
    final onboardingScroll = _scrollControllerForOnboardingTab(4);
    return AppKeyboardPad(
      child: SupportHubBody(
        userId: _isGuest ? '' : _uid,
        isAr: _isArabic,
        accentColor: _brandPrimary,
        refreshToken: _supportHubRefreshToken,
        onLogin: _navigateToLogin,
        helpScrollController: onboardingScroll,
      ),
    );
  }

  // =========================
  // Build cart body
  // =========================
  int get _activeDealCardCount =>
      _cart.length + _myPendingMarketOffersForCart.length;

  String _dealRatioLabel(int used, int max) =>
      DateHelper.ltrIsolate('$used/$max');

  List<Map<String, dynamic>> get _completedMarketOffersForCart {
    return _myArchivedMarketOffersForCart
        .where(MarketingFlowService.marketOfferIsCompletedWin)
        .toList(growable: false);
  }

  List<Map<String, dynamic>> get _incomingListingReservationsForCart {
    return _offers.where((r) {
      final st = (r['status'] ?? '').toString().toLowerCase().trim();
      final buyer = (r['user_id'] ?? '').toString();
      return buyer.isNotEmpty &&
          buyer != _uid &&
          (st == 'pending' || st == 'paid' || st == 'accepted');
    }).toList(growable: false);
  }

  DateTime? _incomingDealCreatedAt(Map<String, dynamic> row) =>
      _tryParseDt(row['created_at']);

  DateTime? _dealCreatedAt(Map<String, dynamic> row) =>
      _tryParseDt(row['created_at']) ??
      _tryParseDt(row['submitted_at']) ??
      _tryParseDt(row['updated_at']);

  int _compareDealDates(DateTime? a, DateTime? b) {
    final fallback = DateTime.fromMillisecondsSinceEpoch(0);
    final da = a ?? fallback;
    final db = b ?? fallback;
    return _dealsSortFilter == 'oldest' ? da.compareTo(db) : db.compareTo(da);
  }

  Property? _dealPropertyById(String propertyId) {
    final id = propertyId.trim();
    if (id.isEmpty) return null;
    return _cartPropertyById[id] ?? _myPropertyById[id] ?? _propertyCache[id];
  }

  bool _listingGuidanceOn(Property? p, String key) {
    final v = p?.listingGuidance?[key];
    return v == true || v == 1 || v == 'true' || v == '1';
  }

  /// المالك يتابع صفقة نشرها مسوّق فقط إذا طلب الاطلاع أو فعّل المسوّق السماح.
  bool _ownerMayFollowSharedListing(Property? p) {
    if (p == null) return false;
    return _listingGuidanceOn(p, 'include_owner_in_chat') ||
        _listingGuidanceOn(p, 'owner_requests_deal_view');
  }

  bool _hideSharedListingFromMe(String propertyId) {
    final p = _dealPropertyById(propertyId);
    if (p == null || _uid.isEmpty) return false;
    final publisher = (p.publishedByMarketerId ?? '').trim();
    if (publisher.isEmpty || publisher == _uid) return false;
    if (p.ownerId.trim() != _uid) return false;
    return !_ownerMayFollowSharedListing(p);
  }

  /// المالك يشاهد فقط بعد طلب الاطلاع أو سماح المسوّق.
  bool _ownerWatchesMarketerListing(String propertyId) {
    final p = _dealPropertyById(propertyId);
    if (p == null || _uid.isEmpty) return false;
    final publisher = (p.publishedByMarketerId ?? '').trim();
    if (publisher.isEmpty || publisher == _uid) return false;
    if (p.ownerId.trim() != _uid) return false;
    return _ownerMayFollowSharedListing(p);
  }

  int get _dealsAttentionCount {
    if (_isGuest || _uid.isEmpty) return 0;
    var n = 0;
    for (final r in _cart) {
      if (!_dealRowIsInactive(r)) n++;
    }
    for (final o in _myPendingMarketOffersForCart) {
      if (!_dealRowIsInactive(o)) n++;
    }
    for (final o in _incomingMarketOffersOnMine) {
      if (_dealRowIsInactive(o) || _incomingDealAccepted(o)) continue;
      if ((o['owner_rejection_reason'] ?? '').toString().trim().isNotEmpty) {
        continue;
      }
      n++;
    }
    for (final r in _incomingListingReservationsForCart) {
      final pid = (r['property_id'] ?? '').toString();
      if (_hideSharedListingFromMe(pid) || _ownerWatchesMarketerListing(pid)) {
        continue;
      }
      if (_incomingDealAccepted(r)) continue;
      n++;
    }
    return n;
  }

  bool _incomingDealAccepted(Map<String, dynamic> row) {
    final st = (row['status'] ?? '').toString().toLowerCase().trim();
    return DealMessagingGate.offerApprovedByOwner(st) ||
        DealMessagingGate.reservationApprovedByOwner(st);
  }

  bool _dealStatusIsInactive(String raw) {
    final st = raw.toLowerCase().trim();
    return const {
      'withdrawn',
      'cancelled',
      'canceled',
      'rejected',
      'excluded',
      'declined',
      'lost',
      'superseded',
      'completed',
      'closed',
      'done',
      'expired',
      'refunded',
    }.contains(st);
  }

  bool _dealRowIsInactive(Map<String, dynamic> row) {
    return _dealStatusIsInactive((row['status'] ?? '').toString());
  }

  String _dealParentKey(Map<String, dynamic> row, {required bool listing}) {
    if (listing) {
      return 'prop:${(row['property_id'] ?? '').toString().trim()}';
    }
    return 'req:${(row['market_request_id'] ?? '').toString().trim()}';
  }

  Set<String> get _lockedDealParentKeys {
    final keys = <String>{};
    for (final o in _incomingMarketOffersOnMine) {
      if (_incomingDealAccepted(o) && !_dealRowIsInactive(o)) {
        final k = _dealParentKey(o, listing: false);
        if (!k.endsWith(':')) keys.add(k);
      }
    }
    for (final r in _offers) {
      final buyer = (r['user_id'] ?? '').toString().trim();
      if (buyer.isEmpty || buyer == _uid) continue;
      if (_incomingDealAccepted(r) && !_dealRowIsInactive(r)) {
        final k = _dealParentKey(r, listing: true);
        if (!k.endsWith(':')) keys.add(k);
      }
    }
    return keys;
  }

  List<Map<String, dynamic>> _filteredIncomingDeals(
    List<Map<String, dynamic>> src,
  ) {
    final list = List<Map<String, dynamic>>.from(src)
        .where((e) => !_dealRowIsInactive(e))
        .toList();
    list.sort((a, b) {
      final da =
          _incomingDealCreatedAt(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          _incomingDealCreatedAt(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return _incomingDealSortNewest ? db.compareTo(da) : da.compareTo(db);
    });
    return list;
  }

  String _dealPartyRoleLabel(dynamic raw) {
    final type = (raw ?? '').toString().trim().toLowerCase();
    switch (type) {
      case 'marketer':
      case 'marketer_pro':
        return _isArabic ? 'مسوّق عقاري' : 'Marketer';
      case 'office':
        return _isArabic ? 'مكتب عقاري' : 'Real estate office';
      case 'institution':
        return _isArabic ? 'مؤسسة عقارية' : 'Real estate institution';
      case 'company':
        return _isArabic ? 'شركة عقارية' : 'Real estate company';
      case 'agency':
        return _isArabic ? 'وكالة عقارية' : 'Real estate agency';
      case 'owner':
      case 'individual_seller':
      case 'owner_individual':
        return _isArabic ? 'مالك عقار' : 'Property owner';
      default:
        return _isArabic ? 'مستخدم عقاري' : 'Real estate user';
    }
  }

  ({int index, int total}) _incomingQueueRank(
    Map<String, dynamic> row, {
    required bool listing,
  }) {
    final idKey = listing ? 'property_id' : 'market_request_id';
    final id = (row[idKey] ?? '').toString();
    final pool = listing
        ? _incomingListingReservationsForCart
        : _incomingMarketOffersOnMine;
    final same = pool.where((e) => (e[idKey] ?? '').toString() == id).toList()
      ..sort((a, b) {
        final da =
            _incomingDealCreatedAt(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db =
            _incomingDealCreatedAt(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return da.compareTo(db);
      });
    final rid = (row['id'] ?? '').toString();
    final i = same.indexWhere((e) => (e['id'] ?? '').toString() == rid);
    return (index: i < 0 ? same.length : i + 1, total: same.length);
  }

  DateTime? _incomingApprovedAt(Map<String, dynamic> row) {
    return _tryParseDt(row['owner_accepted_at']) ??
        (_incomingDealAccepted(row) ? _tryParseDt(row['updated_at']) : null);
  }

  String _ownerDisplayNameForDeals() {
    final n = _displayNameFromProfile(_profileCache[_uid]).trim();
    if (n.isNotEmpty) return n;
    return _greetingNameCache.trim();
  }

  Widget _dealsSharedFilterBar() {
    final l10n = AppLocalizations.of(context)!;
    Widget chip(String label, bool selected, VoidCallback onTap) {
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, maxLines: 1),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            chip(
              l10n.cartFilterNewest,
              _dealsSortFilter == 'newest',
              () => setState(() {
                _dealsSortFilter = 'newest';
                _incomingDealSortNewest = true;
              }),
            ),
            const SizedBox(width: 8),
            chip(
              l10n.cartFilterOldest,
              _dealsSortFilter == 'oldest',
              () => setState(() {
                _dealsSortFilter = 'oldest';
                _incomingDealSortNewest = false;
              }),
            ),
          ],
        ),
      ),
    );
  }

  List<MapEntry<String, List<Map<String, dynamic>>>> _groupIncomingDeals(
    List<Map<String, dynamic>> rows, {
    required bool listing,
  }) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final key = listing
          ? (row['property_id'] ?? '').toString().trim()
          : (row['market_request_id'] ?? '').toString().trim();
      if (key.isEmpty) continue;
      grouped.putIfAbsent(key, () => []).add(row);
    }
    final entries = grouped.entries.toList();
    entries.sort((a, b) {
      DateTime latest(List<Map<String, dynamic>> list) {
        DateTime? max;
        for (final r in list) {
          final d = _dealCreatedAt(r);
          if (d == null) continue;
          if (max == null || d.isAfter(max)) max = d;
        }
        return max ?? DateTime.fromMillisecondsSinceEpoch(0);
      }

      return _compareDealDates(latest(a.value), latest(b.value));
    });
    for (final e in entries) {
      e.value.sort(
        (a, b) => _compareDealDates(_dealCreatedAt(a), _dealCreatedAt(b)),
      );
    }
    return entries;
  }

  String _incomingGroupTitle(
    String id, {
    required bool listing,
    required List<Map<String, dynamic>> rows,
  }) {
    if (listing) {
      final p =
          _cartPropertyById[id] ?? _myPropertyById[id] ?? _propertyCache[id];
      var raw = (p?.title ?? '').trim();
      if (raw.isEmpty) {
        for (final owned in _propertiesOwnedOrPublishedByMe()) {
          if (owned.id == id && owned.title.trim().isNotEmpty) {
            raw = owned.title.trim();
            break;
          }
        }
      }
      return raw.isNotEmpty
          ? LocaleContent.forUi(raw, isAr: _isArabic)
          : (_isArabic ? 'إعلان عقاري' : 'Listing');
    }
    final hint = rows.isEmpty
        ? ''
        : (rows.first['_request_title'] ?? '').toString().trim();
    if (hint.isNotEmpty) return LocaleContent.forUi(hint, isAr: _isArabic);
    for (final e in _myMarketSubmissions) {
      if (e.id == id && e.title.trim().isNotEmpty) {
        return LocaleContent.forUi(e.title, isAr: _isArabic);
      }
    }
    return _isArabic ? 'طلب عقاري' : 'Request';
  }

  Future<void> _openIncomingApplicantSheet(
    Map<String, dynamic> row, {
    required bool listing,
  }) async {
    final parent = _dealParentKey(row, listing: listing);
    final locked = _lockedDealParentKeys.contains(parent);
    final accepted = _incomingDealAccepted(row);
    final frozen = (locked && !accepted) ||
        (_dealActionBusyId != null && _dealActionBusyId != (row['id'] ?? ''));
    final name = listing
        ? (row['reserved_by_name'] ?? '').toString().trim()
        : (row['_offerer_display_name'] ?? '').toString().trim();
    final amount = listing
        ? _toDouble0(row['base_price'] ?? row['total_amount'])
        : _toDouble0(row['price_offer']);
    final msg = listing
        ? (row['applicant_note'] ?? '').toString().trim()
        : (row['message'] ?? '').toString().trim();
    final st = (row['status'] ?? '').toString();
    final title = listing
        ? _incomingGroupTitle(
            (row['property_id'] ?? '').toString(),
            listing: true,
            rows: [row],
          )
        : _incomingGroupTitle(
            (row['market_request_id'] ?? '').toString(),
            listing: false,
            rows: [row],
          );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final watchOnly = listing &&
        _ownerWatchesMarketerListing((row['property_id'] ?? '').toString());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.paddingOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 10),
              if (name.isNotEmpty)
                Text(
                  '${l10n.cartDealApplicant}: $name',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              if (((listing
                          ? (row['reserved_by_city'] ?? '')
                          : (row['_offerer_city'] ?? ''))
                      .toString()
                      .trim())
                  .isNotEmpty)
                Text(
                  (listing
                          ? (row['reserved_by_city'] ?? '')
                          : (row['_offerer_city'] ?? ''))
                      .toString()
                      .trim(),
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Text(
                '${l10n.cartDealStatus}: ${_marketOfferStatusLabel(st)}',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (amount > 0) ...[
                const SizedBox(height: 8),
                _priceRow(
                  ctx,
                  label: l10n.cartDealOfferAmount,
                  value: amount,
                  bold: true,
                ),
              ],
              if (msg.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.cartDealMessage,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(msg, style: const TextStyle(height: 1.35)),
              ],
              const SizedBox(height: 16),
              if (watchOnly)
                Text(
                  l10n.cartWatchOnlyMarketer,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                )
              else ...[
                if (frozen)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.cartDealActionsFrozen,
                      style: TextStyle(
                        color: cs.tertiary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (!frozen && !accepted)
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      final id = (row['id'] ?? '').toString();
                      unawaited(_runDealOwnerAction(
                        id,
                        listing
                            ? () => _acceptListingReservationFromOwner(row)
                            : () => _acceptIncomingMarketOffer(id),
                      ));
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(l10n.cartDealAccept),
                  ),
                if (!frozen && !accepted) const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    final id = (row['id'] ?? '').toString();
                    unawaited(listing
                        ? _rejectListingReservationFromOwner(row)
                        : _rejectIncomingMarketOffer(id));
                  },
                  icon: const Icon(Icons.close),
                  label: Text(l10n.cartDealReject),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    final id = (row['id'] ?? '').toString();
                    unawaited(listing
                        ? _rejectListingReservationFromOwner(row)
                        : _rejectIncomingMarketOffer(id));
                  },
                  icon: const Icon(Icons.person_off_outlined),
                  label: Text(l10n.cartDealExclude),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _runDealOwnerAction(
    String id,
    Future<void> Function() action,
  ) async {
    if (_dealActionBusyId != null) return;
    setState(() => _dealActionBusyId = id);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _dealActionBusyId = null);
    }
  }

  Widget _buildOwnedDealParentCard({
    required String parentId,
    required bool listing,
    required List<Map<String, dynamic>> rows,
  }) {
    final cs = Theme.of(context).colorScheme;
    final title = _incomingGroupTitle(parentId, listing: listing, rows: rows);
    final l10n = AppLocalizations.of(context)!;
    return Card(
      key: ValueKey('owned-deal-$parentId'),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DealClaspIcon(size: 28, color: _brandPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              listing
                  ? (_isArabic ? 'إعلان عقاري' : 'Property listing')
                  : (_isArabic ? 'طلب عقاري' : 'Property request'),
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => unawaited(
                        _openReceivedOffersSheet(
                          parentId: parentId,
                          listing: listing,
                          rows: rows,
                          title: title,
                        ),
                      ),
              icon: const Icon(Icons.list_alt_outlined),
              label: Text('${l10n.cartOffersReceived} (${rows.length})'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReceivedOffersSheet({
    required String parentId,
    required bool listing,
    required List<Map<String, dynamic>> rows,
    required String title,
  }) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 8),
              for (final row in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    listing
                        ? ((row['reserved_by_name'] ?? '')
                                .toString()
                                .trim()
                                .isEmpty
                            ? (_isArabic ? 'متقدم' : 'Applicant')
                            : (row['reserved_by_name'] ?? '').toString())
                        : ((row['_offerer_display_name'] ?? '')
                                .toString()
                                .trim()
                                .isEmpty
                            ? (_isArabic ? 'متقدم' : 'Applicant')
                            : (row['_offerer_display_name'] ?? '').toString()),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    _marketOfferStatusLabel((row['status'] ?? '').toString()),
                  ),
                  trailing: Icon(
                    Directionality.of(ctx) == TextDirection.rtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(
                      _openIncomingApplicantSheet(row, listing: listing),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildIncomingDealGroupCard({
    required String parentId,
    required bool listing,
    required List<Map<String, dynamic>> rows,
  }) {
    final cs = Theme.of(context).colorScheme;
    final title = _incomingGroupTitle(parentId, listing: listing, rows: rows);
    final parentKey = listing ? 'prop:$parentId' : 'req:$parentId';
    final locked = _lockedDealParentKeys.contains(parentKey);
    final watchOnly = listing && _ownerWatchesMarketerListing(parentId);
    final l10n = AppLocalizations.of(context)!;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              watchOnly
                  ? l10n.cartWatchOnlyMarketer
                  : l10n.cartIncomingTapHint(rows.length),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
            if (locked && !watchOnly)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  AppLocalizations.of(context)!.cartDealActionsFrozen,
                  style: TextStyle(
                    color: cs.tertiary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            for (final row in rows)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  listing
                      ? ((row['reserved_by_name'] ?? '')
                              .toString()
                              .trim()
                              .isEmpty
                          ? (_isArabic ? 'متقدم' : 'Applicant')
                          : (row['reserved_by_name'] ?? '').toString())
                      : ((row['_offerer_display_name'] ?? '')
                              .toString()
                              .trim()
                              .isEmpty
                          ? (_isArabic ? 'متقدم' : 'Applicant')
                          : (row['_offerer_display_name'] ?? '').toString()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  _marketOfferStatusLabel((row['status'] ?? '').toString()),
                  maxLines: 1,
                ),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => unawaited(
                  _openIncomingApplicantSheet(row, listing: listing),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _incomingDealFilterBar(AppLocalizations l10n) {
    Widget chip(String label, bool selected, VoidCallback onTap) {
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, maxLines: 1),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            chip(
              _isArabic ? 'الترتيب: الأحدث' : 'Sort: Newest',
              _dealsSortFilter == 'newest',
              () => setState(() {
                _dealsSortFilter = 'newest';
                _incomingDealSortNewest = true;
              }),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الترتيب: الأقدم' : 'Sort: Oldest',
              _dealsSortFilter == 'oldest',
              () => setState(() {
                _dealsSortFilter = 'oldest';
                _incomingDealSortNewest = false;
              }),
            ),
            const SizedBox(width: 8),
            Container(
                width: 1,
                height: 20,
                color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الكل' : 'All types',
              _dealsTypeFilter == 'all',
              () => setState(() => _dealsTypeFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'إعلانات' : 'Listings',
              _dealsTypeFilter == 'listings',
              () => setState(() => _dealsTypeFilter = 'listings'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'طلبات' : 'Requests',
              _dealsTypeFilter == 'requests',
              () => setState(() => _dealsTypeFilter = 'requests'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activeDealFilterBar(AppLocalizations l10n) {
    Widget chip(String label, bool selected, VoidCallback onTap) {
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, maxLines: 1),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            chip(
              _isArabic ? 'الأحدث' : 'Newest',
              _dealsSortFilter == 'newest',
              () => setState(() => _dealsSortFilter = 'newest'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الأقدم' : 'Oldest',
              _dealsSortFilter == 'oldest',
              () => setState(() => _dealsSortFilter = 'oldest'),
            ),
            const SizedBox(width: 8),
            Container(
              width: 1,
              height: 20,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الكل' : 'All status',
              _dealsOngoingStatusFilter == 'all',
              () => setState(() => _dealsOngoingStatusFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'بانتظار الرد' : 'Pending',
              _dealsOngoingStatusFilter == 'pending',
              () => setState(() => _dealsOngoingStatusFilter = 'pending'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'مقبولة' : 'Accepted',
              _dealsOngoingStatusFilter == 'accepted',
              () => setState(() => _dealsOngoingStatusFilter = 'accepted'),
            ),
            const SizedBox(width: 8),
            Container(
                width: 1,
                height: 20,
                color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'كل الأنواع' : 'All types',
              _dealsTypeFilter == 'all',
              () => setState(() => _dealsTypeFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'إعلانات' : 'Listings',
              _dealsTypeFilter == 'listings',
              () => setState(() => _dealsTypeFilter = 'listings'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'طلبات' : 'Requests',
              _dealsTypeFilter == 'requests',
              () => setState(() => _dealsTypeFilter = 'requests'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _completedDealFilterBar(AppLocalizations l10n) {
    Widget chip(String label, bool selected, VoidCallback onTap) {
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, maxLines: 1),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            chip(
              _isArabic ? 'الكل' : 'All types',
              _dealsTypeFilter == 'all',
              () => setState(() => _dealsTypeFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'إعلانات' : 'Listings',
              _dealsTypeFilter == 'listings',
              () => setState(() => _dealsTypeFilter = 'listings'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'طلبات' : 'Requests',
              _dealsTypeFilter == 'requests',
              () => setState(() => _dealsTypeFilter = 'requests'),
            ),
            const SizedBox(width: 8),
            Container(
                width: 1,
                height: 20,
                color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الأحدث' : 'Newest',
              _dealsSortFilter == 'newest',
              () => setState(() {
                _dealsSortFilter = 'newest';
                _incomingDealSortNewest = true;
              }),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'الأقدم' : 'Oldest',
              _dealsSortFilter == 'oldest',
              () => setState(() {
                _dealsSortFilter = 'oldest';
                _incomingDealSortNewest = false;
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _exclusionsDealFilterBar(AppLocalizations l10n) {
    Widget chip(String label, bool selected, VoidCallback onTap) {
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, maxLines: 1),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            chip(
              _isArabic ? 'الكل' : 'All exclusions',
              _dealsExclusionRoleFilter == 'all',
              () => setState(() => _dealsExclusionRoleFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'استبعدتهم كمالك' : 'Excluded by me',
              _dealsExclusionRoleFilter == 'excluded_by_me',
              () =>
                  setState(() => _dealsExclusionRoleFilter = 'excluded_by_me'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'تم استبعادي' : 'Excluded as applicant',
              _dealsExclusionRoleFilter == 'excluded_me',
              () => setState(() => _dealsExclusionRoleFilter = 'excluded_me'),
            ),
            const SizedBox(width: 8),
            Container(
                width: 1,
                height: 20,
                color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'كل الأنواع' : 'All types',
              _dealsTypeFilter == 'all',
              () => setState(() => _dealsTypeFilter = 'all'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'إعلانات' : 'Listings',
              _dealsTypeFilter == 'listings',
              () => setState(() => _dealsTypeFilter = 'listings'),
            ),
            const SizedBox(width: 8),
            chip(
              _isArabic ? 'طلبات' : 'Requests',
              _dealsTypeFilter == 'requests',
              () => setState(() => _dealsTypeFilter = 'requests'),
            ),
          ],
        ),
      ),
    );
  }

  List<MarketPropertyRequestRow> get _completedOwnedMarketRequests {
    return _myMarketSubmissions.where((r) {
      final st = r.status.trim().toLowerCase();
      return st == 'completed' || st == 'closed' || r.completedAt != null;
    }).toList(growable: false);
  }

  bool get _hasIncomingDealCards =>
      _incomingListingReservationsForCart.isNotEmpty ||
      _incomingMarketOffersOnMine.isNotEmpty;

  bool get _hasOutgoingDealCards =>
      _cart.isNotEmpty || _myPendingMarketOffersForCart.isNotEmpty;

  bool get _hasExcludedDealCards =>
      _myArchivedMarketOffersForCart.isNotEmpty ||
      _excludedUserReservationsForCart.isNotEmpty ||
      _offers.any((r) =>
          (r['owner_rejection_reason'] ?? '').toString().trim().isNotEmpty);

  bool get _hasCompletedDealCards =>
      _completedCart.isNotEmpty ||
      _completedMarketOffersForCart.isNotEmpty ||
      _completedOwnedMarketRequests.isNotEmpty;

  int get _activeInventoryCardCount {
    final listingProps = _propertiesOwnedOrPublishedByMe().where((p) {
      if (p.isDeletedLike) return false;
      return p.effectiveWorkflowStage != ListingWorkflowStage.archived;
    }).toList();
    final countedIds = listingProps.map((p) => p.id).toSet();
    final listings = listingProps.length;
    final src = _myMarketSubmissions.isNotEmpty
        ? _myMarketSubmissions
        : _marketHomeRequests
            .where((r) => r.requesterId == _uid && _uid.isNotEmpty)
            .toList();
    final reqs = src.where((r) {
      final st = r.status.trim().toLowerCase();
      return st != 'completed' &&
          st != 'cancelled' &&
          st != 'canceled' &&
          st != 'closed';
    }).length;
    var unpublishedMarketing = 0;
    for (final r in _ownerListingRequests) {
      final stage = (r['workflow_stage'] ?? '').toString().trim().toLowerCase();
      if (stage == 'published' ||
          stage == 'archived' ||
          stage == 'cancelled' ||
          stage == 'terminated' ||
          stage == 'contract_cancelled') {
        continue;
      }
      final pid = (r['preview_property_id'] ?? r['property_id'] ?? '')
          .toString()
          .trim();
      if (pid.isNotEmpty && countedIds.contains(pid)) continue;
      unpublishedMarketing++;
    }
    return listings + reqs + unpublishedMarketing;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _lastAppHiddenAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      _onAppSurfaceEntered();
    }
  }

  void _onAppSurfaceEntered() {
    if (_overlayNavDepth > 0) return;
    final suppressUntil = _suppressFeedReloadUntil;
    if (suppressUntil != null && DateTime.now().isBefore(suppressUntil)) {
      return;
    }
    final hiddenAt = _lastAppHiddenAt;
    if (hiddenAt != null &&
        DateTime.now().difference(hiddenAt) < const Duration(seconds: 2)) {
      return;
    }
    _dealCompletionPromptConsumedThisVisit = false;
    if (!_isGuest && _uid.isNotEmpty) {
      unawaited(_loadNotifications());
      unawaited(_loadCart(force: true, silent: true));
      unawaited(_loadMyMarketRequestOfferTracking());
      unawaited(_loadMineAndOffers(force: true, silent: true));
      unawaited(_loadMyMarketSubmissions(force: true, silent: true));
      _scheduleDealCompletionPrompt();
    }
  }

  void _scheduleDealCompletionPrompt() {
    if (_isGuest || _uid.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_promptOpenAcceptedDeals());
    });
  }

  Future<void> _promptOpenAcceptedDeals() async {
    if (!mounted || _isGuest || _uid.isEmpty) return;
    if (_dealCompletionPromptOpen || _dealCompletionPromptConsumedThisVisit) {
      return;
    }
    _dealCompletionPromptOpen = true;
    try {
      final deals = await DealCompletionInbox.load(_sb);
      if (!mounted || deals.isEmpty) return;
      for (final deal in deals) {
        if (!mounted) return;
        final choice = await showDealEnterCompletionPrompt(
          context: context,
          deal: deal,
        );
        if (choice != DealEnterPromptChoice.yesDone) continue;
        final note = await showDealCompletionNoteSheet(context: context);
        if (note == null || note.trim().isEmpty || !mounted) continue;
        await _submitDealCompletion(deal: deal, note: note.trim());
      }
    } catch (_) {
    } finally {
      _dealCompletionPromptConsumedThisVisit = true;
      _dealCompletionPromptOpen = false;
    }
  }

  Future<void> _submitDealCompletion({
    required OpenAcceptedDeal deal,
    required String note,
  }) async {
    try {
      if (deal.isListing) {
        final pid = (deal.propertyId ?? '').trim();
        if (pid.isEmpty) return;
        await MarketingFlowService(_sb).completePropertySale(pid, note: note);
      } else {
        final rid = (deal.requestId ?? '').trim();
        if (rid.isEmpty) return;
        await MarketRequestOffersService(_sb).completeRequest(
          requestId: rid,
          offerId: deal.offerId,
          note: note,
        );
      }
      if (!mounted) return;
      await Future.wait([
        _loadCart(force: true, silent: true),
        _loadHome(force: true, silent: true),
        _loadMineAndOffers(force: true, silent: true),
        _loadMyMarketRequestOfferTracking(),
        _loadMyMarketSubmissions(force: true, silent: true),
      ]);
      if (!mounted) return;
      _bumpDealFeedSurfaces(openCart: true);
      _ss(() {
        _cartPaneIndex = dealPaneCompleted;
        _dealSide = dealSideSubmitted;
        _dealAsset = deal.isListing ? dealAssetListings : dealAssetRequests;
      });
      _showNotification(
        widget.isAr ? 'تم إتمام الصفقة' : 'Deal completed',
        widget.isAr
            ? 'انتقلت الصفقة إلى المنتهية، واختفت من صفقات المتقدمين الآخرين.'
            : 'The deal moved to Completed and left other applicants’ My deals.',
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذر الإتمام' : 'Could not complete',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    }
  }

  Future<void> _completeMarketDealFromCart(Map<String, dynamic> o) async {
    final deal = OpenAcceptedDeal(
      kind: 'market_request',
      id: (o['id'] ?? '').toString(),
      title: (o['_request_title'] ?? '').toString(),
      role: 'partner',
      requestId: (o['market_request_id'] ?? '').toString(),
      offerId: (o['id'] ?? '').toString(),
    );
    final note = await showDealCompletionPledgeDialog(context: context);
    if (note == null || note.trim().isEmpty || !mounted) return;
    await _submitDealCompletion(deal: deal, note: note.trim());
  }

  Future<bool> _ensureDealSlotAvailable() async {
    final used = _activeDealCardCount;
    if (!DealInventoryPolicy.dealsAtCap(used)) return true;
    await showDealSlotCapDialog(
      context: context,
      used: used,
      max: DealInventoryPolicy.maxActiveDeals,
    );
    return false;
  }

  Future<bool> _ensureInventorySlotAvailable() async {
    final used = _activeInventoryCardCount;
    if (!DealInventoryPolicy.inventoryAtCap(used)) return true;
    await showInventorySlotCapDialog(
      context: context,
      used: used,
      max: DealInventoryPolicy.maxActiveListingsAndRequests,
    );
    return false;
  }

  Widget _buildCartBody() {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final onboardingScroll = _scrollControllerForOnboardingTab(3);

    if (_loadingCart &&
        _cart.isEmpty &&
        _myPendingMarketOffersForCart.isEmpty &&
        _completedCart.isEmpty &&
        _incomingMarketOffersOnMine.isEmpty &&
        _incomingListingReservationsForCart.isEmpty) {
      return const CartRowSkeletonList(count: 5, topPadding: 16);
    }

    if (_errorCart != null) {
      final offline = _isOfflineErrorStr(_errorCart);

      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Text(
              offline ? l10n.noInternetConnectionTitle : l10n.failedToLoadCart,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              offline
                  ? l10n.ensureInternetThenRetry
                  : (_isArabic
                      ? 'تحقق من الاتصال ثم أعد المحاولة.'
                      : 'Check connection then retry.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          if (kDebugMode) Text(_errorCart!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: () => _retryWithOfflineHint(
                () => _loadCart(force: true),
              ),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retryLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_uid.isEmpty) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'سجّل الدخول لعرض صفقاتك'
                      : 'Log in to view your deals',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Center(
                  child: ElevatedButton(
                    onPressed: _navigateToLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                    child: Text(
                      l10n.loginNowLabel,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (!_hasOutgoingDealCards &&
        !_hasCompletedDealCards &&
        !_hasExcludedDealCards &&
        !_hasIncomingDealCards) {
      return ListView(
        controller: onboardingScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                DealClaspIcon(
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'لا توجد صفقات في قائمتك بعد'
                      : 'No deals in your list yet',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                if (_isMarketingAccountType) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      _isArabic
                          ? 'تقديم عرض على الإعلانات من الرئيسية مخصّص للمستخدمين غير المسوّقين. تابع أعمالك من «صفحتي» أو لوحة فريقك حسب صلاحياتك.'
                          : 'Submitting offers on listings from Home is for non-marketer accounts. Continue from My page or your team workspace based on permissions.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: _goDashboardHome,
                  icon: const Icon(Icons.home_outlined),
                  label: Text(_isArabic ? 'اذهب للرئيسية' : 'Go to Home'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, _) {
        final l10nCart = AppLocalizations.of(context)!;
        final used = _activeDealCardCount;
        const maxDeals = DealInventoryPolicy.maxActiveDeals;

        final incomingRawOffers = _incomingMarketOffersOnMine.where((o) {
          if ((o['owner_rejection_reason'] ?? '')
              .toString()
              .trim()
              .isNotEmpty) {
            return false;
          }
          if (_dealRowIsInactive(o)) return false;
          final offerer = (o['offerer_id'] ?? '').toString().trim();
          if (offerer.isNotEmpty && offerer == _uid) return false;
          return true;
        }).toList(growable: false);
        final incomingRawListings =
            _incomingListingReservationsForCart.where((r) {
          if ((r['owner_rejection_reason'] ?? '')
              .toString()
              .trim()
              .isNotEmpty) {
            return false;
          }
          if (_dealRowIsInactive(r)) return false;
          final owner = (r['owner_id'] ?? '').toString().trim();
          final buyer = (r['user_id'] ?? '').toString().trim();
          if (owner.isNotEmpty && buyer.isNotEmpty && owner == buyer) {
            return false;
          }
          return true;
        }).toList(growable: false);

        var filteredOffers = _filteredIncomingDeals(incomingRawOffers);
        var filteredListings = _filteredIncomingDeals(incomingRawListings);
        final closedReqIds = {
          ..._completedOwnedMarketRequests.map((r) => r.id),
          ..._completedMarketOffersForCart
              .map((o) => (o['market_request_id'] ?? '').toString().trim())
              .where((id) => id.isNotEmpty),
        };
        final soldPropIds = {
          ..._completedCart
              .map((r) => (r['property_id'] ?? '').toString().trim())
              .where((id) => id.isNotEmpty),
        };
        filteredOffers = filteredOffers
            .where((o) => !closedReqIds
                .contains((o['market_request_id'] ?? '').toString().trim()))
            .toList();
        filteredListings = filteredListings.where((r) {
          final pid = (r['property_id'] ?? '').toString().trim();
          return !soldPropIds.contains(pid) && !_hideSharedListingFromMe(pid);
        }).toList();

        final incomingRequestCount = filteredOffers.length;
        final incomingListingCount = filteredListings.length;
        final requestGroups = _groupIncomingDeals(
          filteredOffers,
          listing: false,
        );
        final listingGroups = _groupIncomingDeals(
          filteredListings,
          listing: true,
        );

        var myActiveRequests = _myPendingMarketOffersForCart
            .where((m) => !_dealRowIsInactive(m))
            .where((m) {
          final offerer = (m['offerer_id'] ?? '').toString().trim();
          final requester =
              (m['requester_id'] ?? m['_requester_id'] ?? '').toString().trim();
          if (offerer.isNotEmpty && offerer != _uid) return false;
          if (requester.isNotEmpty && requester == _uid) return false;
          if (requester.isNotEmpty && requester == offerer) return false;
          return true;
        }).toList();
        var myActiveListings =
            _cart.where((r) => !_dealRowIsInactive(r)).where((r) {
          final owner =
              (r['owner_id'] ?? r['property_owner_id'] ?? '').toString().trim();
          final buyer = (r['user_id'] ?? '').toString().trim();
          if (owner.isNotEmpty && owner == _uid) return false;
          if (owner.isNotEmpty && buyer.isNotEmpty && owner == buyer) {
            return false;
          }
          return true;
        }).toList();
        if (_dealsOngoingStatusFilter == 'pending') {
          myActiveRequests = myActiveRequests.where((m) {
            final st = (m['status'] ?? '').toString().toLowerCase().trim();
            return st == 'submitted' || st == 'pending' || st.isEmpty;
          }).toList();
          myActiveListings = myActiveListings.where((r) {
            final st = (r['status'] ?? '').toString().toLowerCase().trim();
            return st == 'pending';
          }).toList();
        } else if (_dealsOngoingStatusFilter == 'accepted') {
          myActiveRequests = myActiveRequests.where((m) {
            final st = (m['status'] ?? '').toString().toLowerCase().trim();
            return st == 'accepted' || st == 'approved' || st == 'selected';
          }).toList();
          myActiveListings = myActiveListings.where((r) {
            final st = (r['status'] ?? '').toString().toLowerCase().trim();
            return st == 'accepted' || st == 'paid';
          }).toList();
        }
        myActiveRequests = [...myActiveRequests];
        myActiveListings = [...myActiveListings];
        myActiveRequests.sort(
            (a, b) => _compareDealDates(_dealCreatedAt(a), _dealCreatedAt(b)));
        myActiveListings.sort(
            (a, b) => _compareDealDates(_dealCreatedAt(a), _dealCreatedAt(b)));

        var completedReqs = _completedOwnedMarketRequests;
        var completedOffers = _completedMarketOffersForCart;
        var completedProps = _completedCart;
        if (_dealsTypeFilter == 'listings') {
          completedReqs = const [];
          completedOffers = const [];
        } else if (_dealsTypeFilter == 'requests') {
          completedProps = const [];
        }

        DateTime completedAtOf(Map<String, dynamic> m) =>
            _tryParseDt(m['completed_at']) ??
            _tryParseDt(m['updated_at']) ??
            _tryParseDt(m['created_at']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        int byDate(DateTime a, DateTime b) =>
            _dealsSortFilter == 'oldest' ? a.compareTo(b) : b.compareTo(a);
        DateTime reqAtOf(MarketPropertyRequestRow r) =>
            r.completedAt ??
            r.updatedAt ??
            r.createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        completedProps = [...completedProps]
          ..sort((a, b) => byDate(completedAtOf(a), completedAtOf(b)));
        completedOffers = [...completedOffers]
          ..sort((a, b) => byDate(completedAtOf(a), completedAtOf(b)));
        completedReqs = [...completedReqs]
          ..sort((a, b) => byDate(reqAtOf(a), reqAtOf(b)));
        final completedOfferReqIds = completedOffers
            .map((o) => (o['market_request_id'] ?? '').toString().trim())
            .where((id) => id.isNotEmpty)
            .toSet();
        completedReqs = completedReqs
            .where((r) => !completedOfferReqIds.contains(r.id))
            .toList();

        // --- Exclusions tab items ---
        final excludedOffersOnMine = _incomingMarketOffersOnMine.where((o) {
          final st = (o['status'] ?? '').toString().toLowerCase().trim();
          final reason = (o['owner_rejection_reason'] ?? '').toString().trim();
          return st == 'rejected' || st == 'excluded' || reason.isNotEmpty;
        }).toList(growable: false);

        final excludedReservationsOnMine = _offers.where((r) {
          final st = (r['status'] ?? '').toString().toLowerCase().trim();
          final reason = (r['owner_rejection_reason'] ?? '').toString().trim();
          final buyer = (r['user_id'] ?? '').toString().trim();
          return buyer != _uid &&
              (st == 'cancelled' || st == 'rejected') &&
              reason.isNotEmpty;
        }).toList(growable: false);

        final excludedMyOffers = _myArchivedMarketOffersForCart.where((o) {
          final st = (o['status'] ?? '').toString().toLowerCase().trim();
          final reason = (o['owner_rejection_reason'] ?? '').toString().trim();
          return st == 'rejected' || st == 'excluded' || reason.isNotEmpty;
        }).toList(growable: false);

        final excludedMyReservations =
            _excludedUserReservationsForCart.where((r) {
          final reason = (r['owner_rejection_reason'] ?? '').toString().trim();
          return reason.isNotEmpty;
        }).toList(growable: false);

        final totalExclusionsCount = excludedOffersOnMine.length +
            excludedReservationsOnMine.length +
            excludedMyOffers.length +
            excludedMyReservations.length;

        final pane = _cartPaneIndex.clamp(0, 3);
        final side =
            _dealSide == dealSideSubmitted ? dealSideSubmitted : dealSideMine;
        final asset = _dealAsset == dealAssetListings
            ? dealAssetListings
            : dealAssetRequests;
        final ownedProps = _propertiesOwnedOrPublishedByMe();
        final soldMine = _dealsTypeFilter == 'requests'
            ? <Property>[]
            : ownedProps.where((p) {
                final st = p.normalizedStatus;
                if (st != 'sold' && st != 'completed') return false;
                return !_hiddenCompletedDealPropertyIds.contains(p.id);
              }).toList();
        final groupedReqIds = requestGroups.map((g) => g.key).toSet();
        final ownedOpenReqs = _myMarketSubmissions.where((r) {
          final st = r.status.trim().toLowerCase();
          if (const {
            'completed',
            'closed',
            'cancelled',
            'canceled',
            'deleted',
            'archived',
          }.contains(st)) {
            return false;
          }
          if (r.completedAt != null) return false;
          return !groupedReqIds.contains(r.id);
        }).toList();
        final groupedListingIds = listingGroups.map((g) => g.key).toSet();
        final ownedOpenListings = ownedProps.where((p) {
          if (p.isDeletedLike) return false;
          final st = p.normalizedStatus;
          if (st == 'sold' || st == 'completed') return false;
          final stage = p.effectiveWorkflowStage;
          if (stage != ListingWorkflowStage.published &&
              stage != ListingWorkflowStage.reserved) {
            return false;
          }
          return !groupedListingIds.contains(p.id);
        }).toList();
        Widget laneEmpty(String text) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 8),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            );
        final incomingRequestChildren = <Widget>[
          _dealsSharedFilterBar(),
          if (requestGroups.isEmpty && ownedOpenReqs.isEmpty)
            laneEmpty(l10nCart.cartLaneOnMyRequestsEmpty)
          else ...[
            for (final g in requestGroups)
              _buildOwnedDealParentCard(
                parentId: g.key,
                listing: false,
                rows: g.value,
              ),
            for (final r in ownedOpenReqs)
              _buildOwnedDealParentCard(
                parentId: r.id,
                listing: false,
                rows: const [],
              ),
          ],
        ];
        final incomingListingChildren = <Widget>[
          _dealsSharedFilterBar(),
          if (listingGroups.isEmpty && ownedOpenListings.isEmpty)
            laneEmpty(l10nCart.cartLaneOnMyListingsEmpty)
          else ...[
            for (final g in listingGroups)
              _buildOwnedDealParentCard(
                parentId: g.key,
                listing: true,
                rows: g.value,
              ),
            for (final p in ownedOpenListings)
              _buildOwnedDealParentCard(
                parentId: p.id,
                listing: true,
                rows: const [],
              ),
          ],
        ];
        final visibleCompletedReqs = completedReqs
            .where((r) => !_hiddenCompletedDealPropertyIds.contains(r.id))
            .toList();
        final visibleCompletedOffers = completedOffers.where((o) {
          return !_hiddenCompletedDealPropertyIds
              .contains((o['id'] ?? '').toString());
        }).toList();
        final visibleCompletedProps = completedProps.where((r) {
          return !_hiddenCompletedDealPropertyIds
              .contains((r['property_id'] ?? r['id'] ?? '').toString());
        }).toList();
        List<Widget> typedLane({
          required List<Widget> cards,
          required String empty,
        }) {
          return [
            _dealsSharedFilterBar(),
            if (cards.isEmpty) laneEmpty(empty) else ...cards,
          ];
        }

        final completedMineRequests = typedLane(
          empty: l10nCart.cartCompletedEmpty,
          cards: [
            for (final r in visibleCompletedReqs)
              _buildCompletedOwnedMarketRequestCard(r),
          ],
        );
        final completedMineListings = typedLane(
          empty: l10nCart.cartCompletedEmpty,
          cards: [for (final p in soldMine) _buildSoldListingMineCard(p)],
        );
        final completedSubmittedRequests = typedLane(
          empty: l10nCart.cartCompletedEmpty,
          cards: [
            for (final o in visibleCompletedOffers)
              _buildCompletedMarketOfferCard(o),
          ],
        );
        final completedSubmittedListings = typedLane(
          empty: l10nCart.cartCompletedEmpty,
          cards: [
            for (final r in visibleCompletedProps)
              _buildCompletedPurchaseCard(r),
          ],
        );
        final excludedMineRequests = typedLane(
          empty: l10nCart.cartExcludedEmpty,
          cards: [
            for (final o in excludedOffersOnMine)
              _buildExcludedDealCard(o,
                  isListing: false, isOwnerExcluding: true),
          ],
        );
        final excludedMineListings = typedLane(
          empty: l10nCart.cartExcludedEmpty,
          cards: [
            for (final r in excludedReservationsOnMine)
              _buildExcludedDealCard(r,
                  isListing: true, isOwnerExcluding: true),
          ],
        );
        final excludedSubmittedRequests = typedLane(
          empty: l10nCart.cartExcludedEmpty,
          cards: [
            for (final o in excludedMyOffers)
              _buildExcludedDealCard(
                o,
                isListing: false,
                isOwnerExcluding: false,
              ),
          ],
        );
        final excludedSubmittedListings = typedLane(
          empty: l10nCart.cartExcludedEmpty,
          cards: [
            for (final r in excludedMyReservations)
              _buildExcludedDealCard(
                r,
                isListing: true,
                isOwnerExcluding: false,
              ),
          ],
        );
        final generalRequestChildren = <Widget>[
          _dealsSharedFilterBar(),
          if (myActiveRequests.isEmpty)
            laneEmpty(l10nCart.cartLaneMyRequestOffersEmpty)
          else
            for (final o in myActiveRequests)
              _buildCartPendingMarketOfferCard(o),
        ];
        final generalListingChildren = <Widget>[
          _dealsSharedFilterBar(),
          if (myActiveListings.isEmpty)
            laneEmpty(l10nCart.cartLaneMyListingOffersEmpty)
          else
            for (final r in myActiveListings)
              _buildCartActiveReservationCard(r),
        ];
        final crossListingLeaf = <Widget>[
          _dealsSharedFilterBar(),
          laneEmpty(l10nCart.cartCrossListingLeaf),
        ];
        final crossRequestLeaf = <Widget>[
          _dealsSharedFilterBar(),
          laneEmpty(l10nCart.cartCrossRequestLeaf),
        ];
        final paneChildren = switch (pane) {
          0 => switch ((side, asset)) {
              (dealSideMine, dealAssetRequests) => incomingRequestChildren,
              (dealSideMine, _) => crossListingLeaf,
              (dealSideSubmitted, dealAssetRequests) => generalRequestChildren,
              _ => crossListingLeaf,
            },
          1 => switch ((side, asset)) {
              (dealSideMine, dealAssetListings) => incomingListingChildren,
              (dealSideMine, _) => crossRequestLeaf,
              (dealSideSubmitted, dealAssetListings) => generalListingChildren,
              _ => crossRequestLeaf,
            },
          2 => switch ((side, asset)) {
              (dealSideMine, dealAssetRequests) => completedMineRequests,
              (dealSideMine, _) => completedMineListings,
              (dealSideSubmitted, dealAssetRequests) =>
                completedSubmittedRequests,
              _ => completedSubmittedListings,
            },
          _ => switch ((side, asset)) {
              (dealSideMine, dealAssetRequests) => excludedMineRequests,
              (dealSideMine, _) => excludedMineListings,
              (dealSideSubmitted, dealAssetRequests) =>
                excludedSubmittedRequests,
              _ => excludedSubmittedListings,
            },
        };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: LayoutBuilder(
                builder: (context, paneBox) {
                  Widget tabChip(int value, String label) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        selected: pane == value,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        label: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onSelected: (_) => setState(() {
                          _cartPaneIndex = value;
                          _dealSide = dealSideMine;
                          _dealAsset = dealAssetListings;
                        }),
                      ),
                    );
                  }

                  final tabs = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      tabChip(
                        1,
                        '${l10nCart.cartTabListings} (${incomingListingCount + ownedOpenListings.length + myActiveListings.length})',
                      ),
                      tabChip(
                        0,
                        '${l10nCart.cartTabRequests} (${incomingRequestCount + ownedOpenReqs.length + myActiveRequests.length})',
                      ),
                      tabChip(
                        2,
                        '${l10nCart.cartTabDone} (${completedReqs.length + soldMine.length + completedOffers.length + completedProps.length})',
                      ),
                      tabChip(
                        3,
                        '${l10nCart.cartTabExcluded} ($totalExclusionsCount)',
                      ),
                    ],
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: ConstrainedBox(
                          constraints:
                              BoxConstraints(minWidth: paneBox.maxWidth),
                          child: tabs,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(
                        height: 2,
                        width: double.infinity,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Color(0x000F766E),
                                Color(0xFF0F766E),
                                Color(0xFFC4A35A),
                                Color(0xFF0F766E),
                                Color(0x000F766E),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      selected: side == dealSideMine,
                      showCheckmark: false,
                      label: Text(
                        l10nCart.cartSideMine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) => setState(() {
                        _dealSide = dealSideMine;
                        _dealAsset = dealAssetListings;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      selected: side == dealSideSubmitted,
                      showCheckmark: false,
                      label: Text(
                        l10nCart.cartSideSubmitted,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) =>
                          setState(() => _dealSide = dealSideSubmitted),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      selected: asset == dealAssetListings,
                      showCheckmark: false,
                      label: Text(
                        l10nCart.cartLeafListing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) =>
                          setState(() => _dealAsset = dealAssetListings),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      selected: asset == dealAssetRequests,
                      showCheckmark: false,
                      label: Text(
                        l10nCart.cartLeafRequest,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) =>
                          setState(() => _dealAsset = dealAssetRequests),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Text(
                switch ((pane, side)) {
                  (0, 0) => l10nCart.cartLaneOnMyRequestsHint,
                  (0, _) => l10nCart.cartLaneMyRequestOffersHint,
                  (1, 0) => l10nCart.cartLaneOnMyListingsHint,
                  (1, _) => l10nCart.cartLaneMyListingOffersHint,
                  (2, 0) => l10nCart.cartLaneDoneMineHint,
                  (2, _) => l10nCart.cartLaneDoneSubmittedHint,
                  (_, 0) => l10nCart.cartLaneExcludedMineHint,
                  _ => l10nCart.cartLaneExcludedSubmittedHint,
                },
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
              ),
            ),
            if ((pane == 0 || pane == 1) && side == dealSideSubmitted)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Text(
                  l10nCart.cartActiveCount(used, maxDeals),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            Expanded(
              child: ListView(
                controller: onboardingScroll,
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.manual,
                padding: const EdgeInsets.all(12),
                children: paneChildren,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExcludedDealCard(
    Map<String, dynamic> item, {
    required bool isListing,
    required bool isOwnerExcluding,
  }) {
    final cs = Theme.of(context).colorScheme;
    final pid = (item['property_id'] ?? '').toString().trim();
    final rid = (item['market_request_id'] ?? '').toString().trim();
    final title = isListing
        ? ((_cartPropertyById[pid]?.title) ??
            (_myPropertyById[pid]?.title) ??
            (_propertyCache[pid]?.title) ??
            (_isArabic ? 'إعلان عقاري' : 'Property listing'))
        : ((item['_request_title'] ?? item['title'] ?? '')
                .toString()
                .trim()
                .isNotEmpty
            ? (item['_request_title'] ?? item['title']).toString().trim()
            : (_isArabic ? 'طلب عقاري' : 'Property request'));

    final reason = (item['owner_rejection_reason'] ?? '').toString().trim();
    final reasonText = reason.isNotEmpty
        ? reason
        : (_isArabic
            ? 'تم الاستبعاد بدون ذكر تفاصيل'
            : 'Excluded without reason details');

    final applicantName = (item['_offerer_display_name'] ??
            item['_applicant_display_name'] ??
            item['applicant_name'] ??
            item['user_id'] ??
            '')
        .toString()
        .trim();
    final accountType = (item['_offerer_account_type'] ??
            item['account_type'] ??
            item['user_account_type'] ??
            '')
        .toString();
    final roleLabel = _dealPartyRoleLabel(accountType);

    final rejectedAt = _tryParseDt(item['owner_rejected_at']) ??
        _tryParseDt(item['updated_at']) ??
        _tryParseDt(item['created_at']);
    final dateStr = rejectedAt != null
        ? DateHelper.fmtCivilDateTime(rejectedAt.toLocal(), isAr: _isArabic)
        : '';

    final price = _toDouble0(
        item['price_offer'] ?? item['base_price'] ?? item['budget_max']);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: cs.error.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      color: cs.errorContainer.withValues(alpha: 0.08),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          AppHaptics.light();
          if (isListing && pid.isNotEmpty) {
            final prop = _cartPropertyById[pid] ??
                _myPropertyById[pid] ??
                _propertyCache[pid];
            if (prop != null) {
              unawaited(_openDetails(prop));
            }
          } else if (!isListing && rid.isNotEmpty) {
            unawaited(_openMarketRequestDetailById(rid));
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.block_rounded, size: 14, color: cs.error),
                        const SizedBox(width: 4),
                        Text(
                          isOwnerExcluding
                              ? (_isArabic
                                  ? 'استبعدت هذا المتقدم'
                                  : 'Excluded by you')
                              : (_isArabic
                                  ? 'تم استبعادك من المالك'
                                  : 'Excluded by owner'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: cs.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _brandPrimary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isListing
                          ? (_isArabic ? 'إعلان عقاري' : 'Listing')
                          : (_isArabic ? 'طلب عقاري' : 'Request'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _brandPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isArabic ? 'سبب الاستبعاد:' : 'Exclusion reason:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: cs.error,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            reasonText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (applicantName.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.person_outline,
                              size: 14, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            applicantName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          if (roleLabel.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '· $roleLabel',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded,
                              size: 13, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            dateStr,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          if (price > 0) ...[
                            const Spacer(),
                            Text(
                              AppMoney.formatWithCurrencyCode(price,
                                  isAr: _isArabic),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: _brandPrimary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIncomingMarketOfferCard(Map<String, dynamic> o) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final rid = (o['market_request_id'] ?? '').toString();
    final oid = (o['id'] ?? '').toString().trim();
    final st = (o['status'] ?? '').toString();
    final stLabel = _marketOfferStatusLabel(st);
    final priceValue = _toDouble0(o['price_offer']);
    final msg = (o['message'] ?? '').toString().trim();
    final titleHint = (o['_request_title'] ?? '').toString().trim();
    final partner = (o['_offerer_display_name'] ?? '').toString().trim();
    final partnerRole = _dealPartyRoleLabel(o['_offerer_account_type']);
    final canMessage = _dealOfferAllowsMessaging(st);
    final rank = _incomingQueueRank(o, listing: false);
    final requestedAt = _incomingDealCreatedAt(o);
    final approvedAt = _incomingApprovedAt(o);
    final addr = (o['_offerer_city'] ?? '').toString().trim();
    final offererId = (o['offerer_id'] ?? '').toString().trim();
    MarketPropertyRequestRow? owned;
    for (final e in _myMarketSubmissions) {
      if (e.id == rid) {
        owned = e;
        break;
      }
    }
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.handshake_outlined,
      title: titleHint.isNotEmpty
          ? titleHint
          : (owned?.title ?? (_isArabic ? 'طلب عقاري' : 'Request')),
      subtitle: Text(
        canMessage
            ? l10n.dealOwnerAcceptedPartner
            : (_isArabic
                ? 'عرض إتمام صفقة بانتظار قبولك'
                : 'Complete-deal offer waiting for your acceptance'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.verified_outlined,
          text: '${_isArabic ? 'الحالة' : 'Status'}: $stLabel',
          color: _brandPrimary,
        ),
        if (partner.isNotEmpty)
          _MiniChip(
            icon: Icons.person_outline,
            text: partner,
            color: _brandPrimary,
          ),
        _MiniChip(
          icon: Icons.badge_outlined,
          text: partnerRole,
          color: _brandPrimary,
        ),
      ],
      priceTable: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _priceRow(
            context,
            label: _isArabic ? 'قيمة العرض' : 'Offer amount',
            value: priceValue,
            bold: true,
          ),
          if (msg.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              msg,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
            ),
          ],
        ],
      ),
      primaryAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.verified_outlined,
              label: l10n.dealCompleteWithPartner,
              onPressed: () => unawaited(_completeIncomingMarketOffer(o)),
            )
          : _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.check_circle_outline,
              label: l10n.dealOwnerAcceptPartner,
              onPressed: oid.isEmpty
                  ? null
                  : () => unawaited(_acceptIncomingMarketOffer(oid)),
            ),
      secondaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: rid.isEmpty
            ? null
            : () => unawaited(_openMarketRequestDetailById(rid)),
      ),
      fourthAction: canMessage
          ? null
          : _ReservationAction(
              kind: _ReservationActionKind.filledDanger,
              icon: Icons.person_off_outlined,
              label: _isArabic ? 'استبعاد' : 'Exclude',
              onPressed: oid.isEmpty
                  ? null
                  : () => unawaited(_rejectIncomingMarketOffer(oid)),
            ),
      thirdAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.chat_bubble_outline,
              label: _isArabic ? 'مراسلة' : 'Message',
              onPressed: rid.isEmpty
                  ? null
                  : () => _openChat(
                        mode: 'market_request',
                        marketRequestId: rid,
                        kind: ConversationKind.marketRequest,
                        counterpartyId: offererId.isEmpty ? null : offererId,
                        title: titleHint.isNotEmpty
                            ? titleHint
                            : (_isArabic
                                ? 'مراسلة الطلب'
                                : 'Request messaging'),
                        initialDraft: _savedDealChatDraft(
                          note: msg,
                          request: true,
                          title: titleHint,
                        ),
                        seedComposerOnly: true,
                      ),
            )
          : null,
      bodyExtra: DealApplicantTransparencyBoard(
        isAr: _isArabic,
        applicantName: partner,
        requestedAt: requestedAt,
        expiresAt: requestedAt?.add(const Duration(hours: 72)),
        applicantAddress: addr.isEmpty ? null : addr,
        applicantNote: msg.isEmpty ? null : msg,
        applicantUserId: offererId,
        ownerName: _ownerDisplayNameForDeals(),
        ownerUserId: _uid,
        approvedAt: approvedAt,
        ownerApproved: canMessage,
        queueIndex: rank.index,
        queueTotal: rank.total,
      ),
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCartPendingMarketOfferCard(Map<String, dynamic> o) {
    final cs = Theme.of(context).colorScheme;
    final rid = (o['market_request_id'] ?? '').toString();
    final st = (o['status'] ?? '').toString();
    final stLabel = _marketOfferStatusLabel(st);
    final price = o['price_offer'];
    final priceValue = _toDouble0(price);
    final msg = (o['message'] ?? '').toString().trim();
    final titleHint = (o['_request_title'] ?? '').toString().trim();
    MarketPropertyRequestRow? foundRow;
    for (final e in _marketHomeRequests) {
      if (e.id == rid) {
        foundRow = e;
        break;
      }
    }
    final oid = (o['id'] ?? '').toString().trim();
    final dealNo = _myDealOrdinal(oid);
    final canMessage = _dealOfferAllowsMessaging(st);
    final requestedAt = _tryParseDt(o['created_at']);
    final ownerName = (o['_requester_display_name'] ?? '').toString().trim();
    final ownerId = (o['_requester_id'] ?? '').toString().trim();
    final selectedOther = () {
      final selected = (o['_selected_offer_id'] ?? '').toString().trim();
      return !canMessage &&
          selected.isNotEmpty &&
          oid.isNotEmpty &&
          selected != oid;
    }();
    final l10n = AppLocalizations.of(context)!;
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.local_offer_outlined,
      title: titleHint.isNotEmpty
          ? titleHint
          : (foundRow?.title ?? (_isArabic ? 'طلب عقاري' : 'Request')),
      subtitle: Text(
        canMessage
            ? (_isArabic
                ? 'وافق المالك — يمكنك المراسلة ومتابعة إتمام الصفقة.\n${l10n.cartWithdrawBlockedAfterAccept}'
                : 'Owner accepted — you can message and follow the deal.\n${l10n.cartWithdrawBlockedAfterAccept}')
            : (selectedOther
                ? l10n.dealStayPendingUntilCancel
                : l10n.dealWaitingOwnerAccept),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.verified_outlined,
          text: '${_isArabic ? 'الحالة' : 'Status'}: $stLabel',
          color: _brandPrimary,
        ),
        if (oid.isNotEmpty)
          _MiniChip(
            icon: Icons.handshake_outlined,
            text: _isArabic ? 'صفقة رقم: $dealNo' : 'Deal no. $dealNo',
            color: _brandPrimary,
            onTap: () => _copyPlainToClipboard(
              '$dealNo',
              _isArabic ? 'تم نسخ رقم الصفقة' : 'Deal number copied',
            ),
          ),
      ],
      priceTable: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _priceRow(
            context,
            label: _isArabic ? 'قيمة عرضك' : 'Your offer amount',
            value: priceValue,
            bold: true,
          ),
          if (msg.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _isArabic ? 'رسالتك' : 'Your message',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 3),
            Text(
              msg,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
            ),
          ],
        ],
      ),
      primaryAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.verified_outlined,
              label: AppLocalizations.of(context)!.cartMyOfferComplete,
              onPressed: () => unawaited(_completeMarketDealFromCart(o)),
            )
          : _ReservationAction(
              kind: _ReservationActionKind.filledDanger,
              icon: Icons.close,
              label: AppLocalizations.of(context)!.cartMyOfferCancel,
              onPressed: () {
                final oid2 = (o['id'] ?? '').toString().trim();
                unawaited(_withdrawCartMarketOffer(rid, oid2));
              },
            ),
      secondaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: rid.isEmpty
            ? null
            : () => unawaited(_openMarketRequestDetailById(rid)),
      ),
      thirdAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.chat_bubble_outline,
              label: _isArabic ? 'مراسلة' : 'Message',
              onPressed: rid.isEmpty
                  ? null
                  : () => _openChat(
                        mode: 'market_request',
                        marketRequestId: rid,
                        kind: ConversationKind.marketRequest,
                        counterpartyId: ownerId.isEmpty ? null : ownerId,
                        title: titleHint.isNotEmpty
                            ? titleHint
                            : (_isArabic
                                ? 'مراسلة الطلب'
                                : 'Request messaging'),
                        initialDraft: _savedDealChatDraft(
                          note: msg,
                          request: true,
                          title: titleHint,
                        ),
                        seedComposerOnly: true,
                      ),
            )
          : null,
      bodyExtra: DealApplicantTransparencyBoard(
        isAr: _isArabic,
        applicantName: ownerName,
        requestedAt: requestedAt,
        expiresAt: requestedAt?.add(const Duration(hours: 72)),
        ownerName: ownerName,
        ownerUserId: ownerId,
        approvedAt: _incomingApprovedAt(o),
        ownerApproved: canMessage,
        showSecretQueueHint: false,
        counterpartIsOwner: true,
      ),
      frozenWatermark: selectedOther,
      frozenWatermarkText: _isArabic
          ? 'معلّق: تم اختيار شريك آخر لإتمام الصفقة'
          : 'Pending: another partner was selected',
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildOwnerOpenMarketDealCard(MarketPropertyRequestRow r) {
    final cs = Theme.of(context).colorScheme;
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.handshake_outlined,
      title: r.title,
      subtitle: Text(
        _isArabic
            ? 'تم اختيار شريك. أكّد إتمام الصفقة خارج التطبيق.'
            : 'A partner was selected. Confirm completion outside the app.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: const [],
      priceTable: const SizedBox.shrink(),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.verified_outlined,
        label: _isArabic ? 'إتمام الصفقة' : 'Complete deal',
        onPressed: () {
          unawaited(() async {
            final deal = OpenAcceptedDeal(
              kind: 'market_request',
              id: (r.selectedOfferId ?? r.id),
              title: r.title,
              role: 'owner',
              requestId: r.id,
              offerId: r.selectedOfferId,
            );
            final note = await showDealCompletionNoteSheet(context: context);
            if (note == null || note.trim().isEmpty || !mounted) return;
            await _submitDealCompletion(deal: deal, note: note.trim());
          }());
        },
      ),
      secondaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: () => unawaited(_openMarketRequestDetail(r)),
      ),
      thirdAction: null,
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _completedDealKeepBar(String id) {
    final l10n = AppLocalizations.of(context)!;
    if (id.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => unawaited(_hideCompletedDealFromOwnerHub(id)),
              icon: const Icon(Icons.archive_outlined, size: 18),
              label: Text(
                l10n.cartArchive,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => unawaited(_deleteCompletedDeal(id)),
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                l10n.cartDeleteCompleted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCompletedDeal(String id) async {
    final ok = await showCompletedDealDeletePledgeDialog(context: context);
    if (!ok || !mounted) return;
    await _hideCompletedDealFromOwnerHub(id);
  }

  Widget _buildSoldListingMineCard(Property p) {
    final title = LocaleContent.forUi(p.title, isAr: _isArabic);
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.verified_outlined,
      title: title.trim().isEmpty
          ? (_isArabic ? 'إعلان مكتمل' : 'Completed listing')
          : title,
      subtitle: Text(
        _isArabic ? 'صفقة منتهية على إعلانك' : 'Completed deal on your listing',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.check_circle_outline,
          text: _isArabic ? 'مكتمل' : 'Completed',
          color: Colors.green.shade700,
        ),
      ],
      priceTable: const SizedBox.shrink(),
      bodyExtra: _completedDealKeepBar(p.id),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'التفاصيل' : 'Details',
        onPressed: () => _openDetails(p),
      ),
      secondaryAction: null,
      thirdAction: null,
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCompletedOwnedMarketRequestCard(MarketPropertyRequestRow r) {
    final cs = Theme.of(context).colorScheme;
    final completedText =
        r.completedAt == null ? '' : _fmtDateTime(r.completedAt!);
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.verified_outlined,
      title: r.title,
      subtitle: Text(
        completedText.isEmpty
            ? (_isArabic ? 'طلب منتهٍ' : 'Completed request')
            : (_isArabic
                ? 'انتهت الصفقة · $completedText'
                : 'Deal ended · $completedText'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.check_circle_outline,
          text: _isArabic ? 'مكتمل' : 'Completed',
          color: Colors.green.shade700,
        ),
      ],
      priceTable: const SizedBox.shrink(),
      bodyExtra: _completedDealKeepBar(r.id),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: () => unawaited(_openMarketRequestDetail(r)),
      ),
      secondaryAction: null,
      thirdAction: null,
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCompletedMarketOfferCard(Map<String, dynamic> o) {
    final cs = Theme.of(context).colorScheme;
    final rid = (o['market_request_id'] ?? '').toString();
    final oid = (o['id'] ?? '').toString();
    final titleHint = (o['_request_title'] ?? '').toString().trim();
    final note = (o['_deal_completion_note'] ?? '').toString().trim();
    final completedAt = _tryParseDt(o['_request_completed_at']);
    final completedText = completedAt == null ? '' : _fmtDateTime(completedAt);
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.verified_outlined,
      title: titleHint.isNotEmpty
          ? titleHint
          : (_isArabic ? 'طلب مكتمل' : 'Completed request'),
      subtitle: Text(
        [
          _isArabic ? 'صفقة منتهية' : 'Completed deal',
          if (completedText.isNotEmpty) completedText,
          if (note.isNotEmpty) note,
        ].join(' · '),
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
      ),
      chips: const [],
      priceTable: const SizedBox.shrink(),
      bodyExtra: _completedDealKeepBar(oid),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: rid.isEmpty
            ? null
            : () => unawaited(_openMarketRequestDetailById(rid)),
      ),
      secondaryAction: null,
      thirdAction: null,
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCartArchivedOfferCard(Map<String, dynamic> o) {
    final cs = Theme.of(context).colorScheme;
    final rid = (o['market_request_id'] ?? '').toString();
    final oid = (o['id'] ?? '').toString().trim();
    final titleHint = (o['_request_title'] ?? '').toString().trim();
    final lost = _marketOfferLostToOtherPartner(o);
    final st = (o['status'] ?? '').toString();
    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.sentiment_dissatisfied_outlined,
      title: titleHint.isNotEmpty
          ? titleHint
          : (_isArabic ? 'طلب عقاري' : 'Request'),
      subtitle: Text(
        lost
            ? (_isArabic
                ? 'تمت الصفقة مع شريك آخر — لم يحالفك الحظ هذه المرة.'
                : 'Deal completed with another partner — not selected this time.')
            : (_isArabic
                ? 'انتهى هذا العرض ولم يُعتمد.'
                : 'This offer ended and was not accepted.'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: lost ? cs.error : cs.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              height: 1.35,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.info_outline,
          text:
              '${_isArabic ? 'الحالة' : 'Status'}: ${_marketOfferStatusLabel(st)}',
          color: cs.error,
        ),
      ],
      priceTable: const SizedBox.shrink(),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'تفاصيل الطلب' : 'Request details',
        onPressed: rid.isEmpty
            ? null
            : () => unawaited(_openMarketRequestDetailById(rid)),
      ),
      secondaryAction: _ReservationAction(
        kind: _ReservationActionKind.filledDanger,
        icon: Icons.delete_outline,
        label: _isArabic ? 'حذف من صفقاتي' : 'Remove from My deals',
        onPressed:
            oid.isEmpty ? null : () => unawaited(_hideCartMarketOffer(oid)),
      ),
      thirdAction: null,
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCartActiveReservationCard(
    Map<String, dynamic> r, {
    bool ownerSide = false,
  }) {
    final reservationId = (r['id'] ?? '').toString();
    final propertyId = (r['property_id'] ?? '').toString();
    final p = _cartPropertyById[propertyId] ??
        _myPropertyById[propertyId] ??
        _propertyCache[propertyId];
    final dealNo = _myDealOrdinal(reservationId);
    final basePrice = _toDouble0(r['base_price']);
    final total = _toDouble0(r['total_amount']);
    final invoiceFallback =
        basePrice > 0 ? basePrice : (total > 0 ? total : 0.0);
    final createdAt = _tryParseDt(r['created_at']);
    final expiresAt = _tryParseDt(r['expires_at']);
    final createdText = createdAt == null
        ? (_isArabic ? 'غير معروف' : 'Unknown')
        : _fmtDateTime(createdAt);
    final expiresText = expiresAt == null
        ? (_isArabic ? 'غير معروف' : 'Unknown')
        : _fmtDealEnd(expiresAt);
    final canMessage = _dealReservationAllowsMessaging(
      (r['status'] ?? '').toString(),
    );
    final applicantName = (r['reserved_by_name'] ?? '').toString().trim();
    final addr = (r['reserved_by_city'] ?? '').toString().trim();
    final note = (r['applicant_note'] ?? '').toString().trim();
    final applicantId = (r['user_id'] ?? '').toString().trim();
    final rank =
        ownerSide ? _incomingQueueRank(r, listing: true) : (index: 0, total: 0);
    final ownerName = ownerSide
        ? _ownerDisplayNameForDeals()
        : (p?.ownerDisplayName ?? '').toString().trim();
    final ownerId = ownerSide ? _uid : (p?.ownerId ?? '');

    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.handshake_outlined,
      title: p?.title ?? (_isArabic ? 'عقار' : 'Property'),
      subtitle: canMessage
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dealJourneyStrip(chattingHint: true),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context)!.cartWithdrawBlockedAfterAccept,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                ),
              ],
            )
          : Text(
              AppLocalizations.of(context)!.dealWaitingOwnerAccept,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
            ),
      chips: [
        if (expiresAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: SizedBox(
              width: double.infinity,
              child: _ReservationExpiryCountdown(
                expiresAt: expiresAt,
                heldSince: createdAt,
                isAr: _isArabic,
              ),
            ),
          ),
        _MiniChip(
          icon: Icons.schedule,
          text: createdText,
          color: _brandPrimary,
        ),
        _MiniChip(
          icon: Icons.event_outlined,
          text: _isArabic ? 'ينتهي: $expiresText' : 'Ends: $expiresText',
          color: _brandPrimary,
        ),
        if (reservationId.trim().isNotEmpty)
          _MiniChip(
            icon: Icons.tag,
            text: _isArabic ? 'صفقة رقم: $dealNo' : 'Deal no. $dealNo',
            color: _brandPrimary,
            onTap: () => _copyPlainToClipboard(
              '$dealNo',
              _isArabic ? 'تم نسخ رقم الصفقة' : 'Deal number copied',
            ),
          ),
      ],
      priceTable: _smartDealInvoice(p, fallbackBase: invoiceFallback),
      primaryAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.verified_outlined,
              label: ownerSide
                  ? (_isArabic ? 'إتمام الصفقة' : 'Complete deal')
                  : AppLocalizations.of(context)!.cartMyOfferComplete,
              onPressed: p == null
                  ? null
                  : () => ownerSide
                      ? _completeListingSaleFromOwner(propertyId)
                      : _completeSaleFromCart(propertyId),
            )
          : ownerSide
              ? _ReservationAction(
                  kind: _ReservationActionKind.outlined,
                  icon: Icons.check_circle_outline,
                  label: AppLocalizations.of(context)!.dealOwnerAcceptPartner,
                  onPressed: () =>
                      unawaited(_acceptListingReservationFromOwner(r)),
                )
              : _ReservationAction(
                  kind: _ReservationActionKind.outlined,
                  icon: Icons.open_in_new,
                  label: _isArabic ? 'تفاصيل العرض' : 'Offer details',
                  onPressed: p == null ? null : () => _openDetails(p),
                ),
      secondaryAction: canMessage || ownerSide
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.open_in_new,
              label: _isArabic ? 'تفاصيل العرض' : 'Offer details',
              onPressed: p == null ? null : () => _openDetails(p),
            )
          : null,
      thirdAction: canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.outlined,
              icon: Icons.chat_bubble_outline,
              label: _isArabic ? 'مراسلة' : 'Message',
              onPressed: () {
                final t = p?.title ??
                    (_isArabic ? 'مراسلة الصفقة' : 'Deal messaging');
                final publisher = (p?.publishedByMarketerId ?? '').trim();
                final peer = ownerSide
                    ? applicantId
                    : (publisher.isNotEmpty ? publisher : ownerId);
                _openChat(
                  mode: 'reservation',
                  propertyId: propertyId,
                  reservationId: reservationId,
                  counterpartyId: peer.trim().isEmpty ? null : peer.trim(),
                  title: t,
                  initialDraft: _savedDealChatDraft(
                    note: note,
                    request: false,
                    title: t,
                  ),
                  seedComposerOnly: true,
                );
              },
            )
          : null,
      fourthAction: ownerSide && !canMessage
          ? _ReservationAction(
              kind: _ReservationActionKind.filledDanger,
              icon: Icons.person_off_outlined,
              label: _isArabic ? 'استبعاد' : 'Exclude',
              onPressed: () => unawaited(
                _rejectListingReservationFromOwner(r),
              ),
            )
          : canMessage || ownerSide
              ? null
              : _ReservationAction(
                  kind: _ReservationActionKind.filledDanger,
                  icon: Icons.close,
                  label: AppLocalizations.of(context)!.cartMyOfferCancel,
                  onPressed: () => _cancelReservationFromCart(r),
                ),
      bodyExtra: DealApplicantTransparencyBoard(
        isAr: _isArabic,
        applicantName: ownerSide ? applicantName : ownerName,
        requestedAt: createdAt,
        expiresAt: expiresAt,
        applicantAddress: ownerSide && addr.isNotEmpty ? addr : null,
        applicantNote: ownerSide && note.isNotEmpty ? note : null,
        applicantUserId: ownerSide ? applicantId : null,
        ownerName: ownerName,
        ownerUserId: ownerId,
        approvedAt: _incomingApprovedAt(r),
        ownerApproved: canMessage,
        queueIndex: ownerSide ? rank.index : null,
        queueTotal: ownerSide ? rank.total : null,
        showSecretQueueHint: ownerSide && !canMessage,
        counterpartIsOwner: !ownerSide,
      ),
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  Widget _buildCompletedPurchaseCard(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final reservationId = (r['id'] ?? '').toString();
    final propertyId = (r['property_id'] ?? '').toString();
    final p =
        _completedCartPropertyById[propertyId] ?? _cartPropertyById[propertyId];
    final basePrice = _toDouble0(r['base_price']);
    final total = _toDouble0(r['total_amount']);
    final completedAt = _tryParseDt(r['deal_completed_at']) ??
        _tryParseDt(r['updated_at']) ??
        _tryParseDt(r['created_at']);
    final completedText = completedAt == null
        ? (_isArabic ? 'غير معروف' : 'Unknown')
        : _fmtDateTime(completedAt);
    final note = (r['deal_completion_note'] ?? '').toString().trim();

    final dealNo = _myDealOrdinal(reservationId);
    final invoiceFallback =
        basePrice > 0 ? basePrice : (total > 0 ? total : 0.0);

    return _ReservationCard(
      bankColor: _brandPrimary,
      icon: Icons.verified_outlined,
      title: p?.title ?? (_isArabic ? 'إعلان مكتمل' : 'Completed listing'),
      subtitle: Text(
        [
          _isArabic
              ? 'صفقة منتهية · $completedText'
              : 'Completed deal · $completedText',
          if (note.isNotEmpty) note,
        ].join('\n'),
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
      chips: [
        _MiniChip(
          icon: Icons.check_circle_outline,
          text: _isArabic ? 'مكتملة' : 'Completed',
          color: Colors.green.shade700,
        ),
        if (reservationId.trim().isNotEmpty)
          _MiniChip(
            icon: Icons.tag,
            text: _isArabic ? 'صفقة رقم: $dealNo' : 'Deal no. $dealNo',
            color: _brandPrimary,
            onTap: () => _copyPlainToClipboard(
              '$dealNo',
              _isArabic ? 'تم نسخ رقم الصفقة' : 'Deal number copied',
            ),
          ),
      ],
      priceTable: _smartDealInvoice(p, fallbackBase: invoiceFallback),
      bodyExtra: _completedDealKeepBar(
        propertyId.trim().isNotEmpty ? propertyId : reservationId,
      ),
      primaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.open_in_new,
        label: _isArabic ? 'التفاصيل' : 'Details',
        onPressed: p == null ? null : () => _openDetails(p),
      ),
      secondaryAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.campaign_outlined,
        label: _isArabic ? 'إعادة تسويقه' : 'Relist',
        onPressed: p == null
            ? null
            : () => unawaited(_relistCompletedPropertyFromCart(p)),
      ),
      thirdAction: _ReservationAction(
        kind: _ReservationActionKind.outlined,
        icon: Icons.chat_bubble_outline,
        label: _isArabic ? 'مراسلة' : 'Message',
        onPressed: () {
          final t =
              p?.title ?? (_isArabic ? 'مراسلة الصفقة' : 'Deal messaging');
          final publisher = (p?.publishedByMarketerId ?? '').trim();
          final peer = publisher.isNotEmpty ? publisher : (p?.ownerId ?? '');
          _openChat(
            mode: 'reservation',
            propertyId: propertyId,
            reservationId: reservationId,
            counterpartyId: peer.trim().isEmpty ? null : peer.trim(),
            title: t,
            initialDraft: _savedDealChatDraft(
              note: (r['applicant_note'] ?? '').toString(),
              request: false,
              title: t,
            ),
            seedComposerOnly: true,
          );
        },
      ),
      tryParseDt: _tryParseDt,
      timeAgo: _timeAgo,
      fmtDateTime: _fmtDateTime,
    );
  }

  // =========================
  // Build offers body
  // =========================
  Widget _buildOffersBody() {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    if (_loadingOffers) {
      return const CartRowSkeletonList(count: 5, topPadding: 24);
    }

    if (_errorOffers != null) {
      final offline = _isOfflineErrorStr(_errorOffers);

      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Text(
              offline
                  ? l10n.noInternetConnectionTitle
                  : l10n.failedToLoadReservations,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              offline
                  ? l10n.ensureInternetThenRetry
                  : (_isArabic
                      ? 'تحقق من الاتصال ثم أعد المحاولة.'
                      : 'Check connection then retry.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          if (kDebugMode) Text(_errorOffers!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: () => _retryWithOfflineHint(
                () => _loadMineAndOffers(force: true),
              ),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retryLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_uid.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'سجّل الدخول لعرض الحجوزات'
                      : 'Login to view reservations',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Center(
                  child: ElevatedButton(
                    onPressed: _navigateToLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                    child: Text(
                      l10n.loginNowLabel,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_offers.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        children: [
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 84,
                  color: _brandPrimary.withValues(alpha: _op(180)),
                ),
                const SizedBox(height: 18),
                Text(
                  _isArabic
                      ? 'لا توجد حجوزات على إعلاناتك'
                      : 'No reservations on your listings',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: () => _retryWithOfflineHint(
                    () => _loadMineAndOffers(force: true),
                  ),
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.refreshLabel),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: const EdgeInsets.all(12),
      itemCount: _offers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final r = _offers[i];
        final reservationId = (r['id'] ?? '').toString();
        final propertyId = (r['property_id'] ?? '').toString();
        final p = _myPropertyById[propertyId];
        final basePrice = _toDouble0(r['base_price']);
        final total = _toDouble0(r['total_amount']);

        final dealNo = _myDealOrdinal(reservationId);
        final invoiceFallback =
            basePrice > 0 ? basePrice : (total > 0 ? total : 0.0);

        final createdAt = _tryParseDt(r['created_at']);
        final expiresAt = _tryParseDt(r['expires_at']);
        final createdText = createdAt == null
            ? (_isArabic ? 'غير معروف' : 'Unknown')
            : _fmtDateTime(createdAt);
        final expiresText = expiresAt == null
            ? (_isArabic ? 'غير معروف' : 'Unknown')
            : _fmtDealEnd(expiresAt);

        final status = (r['status'] ?? '').toString().trim();
        final statusLc = status.toLowerCase();
        final canMessage = _dealReservationAllowsMessaging(status);
        final otherAccepted =
            _propertyHasAcceptedBuyer(propertyId) && !canMessage;
        final canAcceptThis = !otherAccepted &&
            (statusLc.isEmpty || statusLc == 'pending' || statusLc == 'paid');
        final buyerName = (r['reserved_by_name'] ?? '').toString().trim();
        final buyerLabel = buyerName.isNotEmpty
            ? buyerName
            : ((r['user_id'] ?? 'N/A').toString());
        final buyerPhone = (r['reserved_by_phone'] ?? '').toString().trim();
        final buyerCity = (r['reserved_by_city'] ?? '').toString().trim();
        final buyerAccount =
            (r['reserved_by_account_type'] ?? '').toString().trim();
        final buyerLicense =
            (r['reserved_by_license_no'] ?? '').toString().trim();

        return _ReservationCard(
          bankColor: _brandPrimary,
          icon: Icons.receipt_long_outlined,
          title: p?.title ?? (_isArabic ? 'إعلان' : 'Listing'),
          subtitle: Text(
            canMessage
                ? AppLocalizations.of(context)!.dealOwnerAcceptedPartner
                : otherAccepted
                    ? AppLocalizations.of(context)!.dealStayPendingUntilCancel
                    : createdText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
          ),
          chips: [
            _MiniChip(
              icon: Icons.tag,
              text: _isArabic
                  ? 'الحالة: ${status.isEmpty ? 'غير محدد' : status}'
                  : 'Status: ${status.isEmpty ? 'N/A' : status}',
              color: _brandPrimary,
            ),
            _MiniChip(
              icon: Icons.person_outline,
              text: _isArabic
                  ? 'الحاجز: $buyerLabel'
                  : 'Reserved by: $buyerLabel',
              color: _brandPrimary,
            ),
            if (buyerCity.isNotEmpty)
              _MiniChip(
                icon: Icons.location_city_outlined,
                text: _isArabic ? 'المدينة: $buyerCity' : 'City: $buyerCity',
                color: _brandPrimary,
              ),
            if (buyerPhone.isNotEmpty)
              _MiniChip(
                icon: Icons.phone_outlined,
                text: buyerPhone,
                color: _brandPrimary,
                onTap: () => _copyPlainToClipboard(
                  buyerPhone,
                  _isArabic ? 'تم نسخ رقم الجوال' : 'Phone copied',
                ),
              ),
            if (buyerAccount.isNotEmpty)
              _MiniChip(
                icon: Icons.badge_outlined,
                text: _isArabic
                    ? 'نوع الحساب: $buyerAccount'
                    : 'Account: $buyerAccount',
                color: _brandPrimary,
              ),
            if (buyerLicense.isNotEmpty)
              _MiniChip(
                icon: Icons.verified_user_outlined,
                text: _isArabic
                    ? 'الرخصة: $buyerLicense'
                    : 'License: $buyerLicense',
                color: _brandPrimary,
              ),
            _MiniChip(
              icon: Icons.event_outlined,
              text: _isArabic ? 'ينتهي: $expiresText' : 'Ends: $expiresText',
              color: _brandPrimary,
            ),
            if (reservationId.trim().isNotEmpty)
              _MiniChip(
                icon: Icons.tag,
                text: _isArabic ? 'صفقة رقم: $dealNo' : 'Deal no. $dealNo',
                color: _brandPrimary,
                onTap: () => _copyPlainToClipboard(
                  '$dealNo',
                  _isArabic ? 'تم نسخ رقم الصفقة' : 'Deal number copied',
                ),
              ),
          ],
          priceTable: _smartDealInvoice(p, fallbackBase: invoiceFallback),
          primaryAction: _ReservationAction(
            kind: _ReservationActionKind.outlined,
            icon: Icons.open_in_new,
            label: _isArabic ? 'فتح الإعلان' : 'Open listing',
            onPressed: p == null ? null : () => _openDetails(p),
          ),
          secondaryAction: canMessage
              ? _ReservationAction(
                  kind: _ReservationActionKind.outlined,
                  icon: Icons.chat_bubble_outline,
                  label: _isArabic ? 'مراسلة' : 'Message',
                  onPressed: () {
                    final t = p?.title ??
                        (_isArabic ? 'مراسلة الحجز' : 'Reservation messaging');
                    final buyerId = (r['user_id'] ?? '').toString().trim();
                    _openChat(
                      mode: 'reservation',
                      propertyId: propertyId,
                      reservationId: reservationId,
                      counterpartyId: buyerId.isEmpty ? null : buyerId,
                      title: t,
                      initialDraft: _savedDealChatDraft(
                        note: (r['applicant_note'] ?? '').toString(),
                        request: false,
                        title: t,
                      ),
                      seedComposerOnly: true,
                    );
                  },
                )
              : (canAcceptThis
                  ? _ReservationAction(
                      kind: _ReservationActionKind.outlined,
                      icon: Icons.check_circle_outline,
                      label:
                          AppLocalizations.of(context)!.dealOwnerAcceptPartner,
                      onPressed: () => unawaited(
                        _acceptListingReservationFromOwner(r),
                      ),
                    )
                  : null),
          thirdAction: canMessage
              ? _ReservationAction(
                  kind: _ReservationActionKind.outlined,
                  icon: Icons.done_all_outlined,
                  label: AppLocalizations.of(context)!.dealCompleteWithPartner,
                  onPressed: propertyId.trim().isEmpty
                      ? null
                      : () => unawaited(
                            _completeListingSaleFromOwner(propertyId),
                          ),
                )
              : null,
          tryParseDt: _tryParseDt,
          timeAgo: _timeAgo,
          fmtDateTime: _fmtDateTime,
        );
      },
    );
  }
}

/// إطارات خفيفة أولاً بعد تبديل التبويب حتى لا يتجمّد شريط التنقل.
class _DeferredTabBody extends StatefulWidget {
  const _DeferredTabBody({
    required this.tabIndex,
    required this.builder,
  });

  final int tabIndex;
  final WidgetBuilder builder;

  @override
  State<_DeferredTabBody> createState() => _DeferredTabBodyState();
}

class _DeferredTabBodyState extends State<_DeferredTabBody> {
  late bool _ready;
  int _gen = 0;

  void _armReady() {
    final gen = ++_gen;
    const frames = 1;
    void step(int left) {
      if (!mounted || gen != _gen) return;
      if (left <= 0) {
        setState(() => _ready = true);
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => step(left - 1));
    }

    _ready = false;
    step(frames);
  }

  @override
  void initState() {
    super.initState();
    _ready = false;
    _armReady();
  }

  @override
  void didUpdateWidget(covariant _DeferredTabBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndex == widget.tabIndex) return;
    _armReady();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
    }
    return widget.builder(context);
  }
}

/// يُعيد بناء جسم اللوحة عند تغيّر التبويب حتى لا تبقى بطاقات الرئيسية
/// ظاهرة بعد إغلاق صفحة فُتحت من تبويب آخر.
class _DashboardTabScope extends InheritedWidget {
  const _DashboardTabScope({
    required this.tabIndex,
    required this.bodyEpoch,
    required this.quietPaint,
    required super.child,
  });

  final int tabIndex;
  final int bodyEpoch;
  final int quietPaint;

  static _DashboardTabScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_DashboardTabScope>();
  }

  static int of(BuildContext context) {
    return maybeOf(context)?.tabIndex ?? 0;
  }

  @override
  bool updateShouldNotify(_DashboardTabScope oldWidget) =>
      tabIndex != oldWidget.tabIndex ||
      bodyEpoch != oldWidget.bodyEpoch ||
      quietPaint != oldWidget.quietPaint;
}

class _LiveDashboardBody extends StatelessWidget {
  const _LiveDashboardBody();

  @override
  Widget build(BuildContext context) {
    _DashboardTabScope.of(context);
    final host = context.findAncestorStateOfType<_UserDashboardState>();
    if (host == null) return const SizedBox.shrink();
    return host._buildNestedDashboardBody(context);
  }
}

/// إعادة بناء اللوحة عند تغيّر كدسة [Navigator] الداخلي لإخفاء شريط الترحيب
/// عند وجود صفحة فوق الجذر — الصفحة الداخلية تعرض زر الإغلاق.
/// خيط الرجوع: خط رفيع يؤكد أن الصفحة التي تحتها بقيت مكانها.
class _ReturnBreathLine extends StatefulWidget {
  const _ReturnBreathLine({super.key});

  @override
  State<_ReturnBreathLine> createState() => _ReturnBreathLineState();
}

class _ReturnBreathLineState extends State<_ReturnBreathLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final fade = t < 0.35 ? (t / 0.35) : (1 - ((t - 0.35) / 0.65));
        return Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: const SizedBox(
            height: 2,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x000F766E),
                    Color(0xFF0F766E),
                    Color(0xFFC4A35A),
                    Color(0xFF0F766E),
                    Color(0x000F766E),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DashboardBodyNavObserver extends NavigatorObserver {
  _DashboardBodyNavObserver({required this.onChange});
  final VoidCallback onChange;

  void _schedule() {
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange());
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    WebInAppNav.notePop(route, nested: true);
    if (DashboardReturnMemory.tracks(route)) {
      DashboardReturnMemory.restoreRoute(route);
    }
    _schedule();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    if (previousRoute != null) {
      WebInAppNav.notePush(route, nested: true);
      if (DashboardReturnMemory.tracks(route)) {
        DashboardReturnMemory.attach(route);
      }
    }
    _schedule();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    if (DashboardReturnMemory.tracks(route)) {
      DashboardReturnMemory.restoreRoute(route);
    }
    _schedule();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _schedule();
}
