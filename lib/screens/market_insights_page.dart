// lib/screens/market_insights_page.dart

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:aqar_user/core/platform/viewport_scroll_policy.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/l10n/locale_content.dart';
import '../core/listing/property_type_catalog.dart';
import '../core/market_insights_config.dart';
import '../core/utils/date_helper.dart';
import '../l10n/app_localizations.dart';
import '../models/market_insights_snapshot.dart';
import '../services/market_insights_service.dart';
import '../services/rega_open_indicators_service.dart';
import '../core/utils/app_money.dart';
import '../widgets/app_page_close_button.dart';
import 'market_insights_widgets.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// تحديث خلفي: إذا مرّت مدة [_staleAfter] منذ آخر نجاح، يُعاد الجلب تلقائياً.
class MarketInsightsPage extends StatefulWidget {
  final String lang;

  /// عند `true`: بدون [AppBar] (للدمج مع شريط لوحة التحكم الخارجية).
  final bool embedAppBar;

  const MarketInsightsPage({
    super.key,
    required this.lang,
    this.embedAppBar = false,
  });

  @override
  State<MarketInsightsPage> createState() => _MarketInsightsPageState();
}

class _MarketInsightsPageState extends State<MarketInsightsPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final MarketInsightsService _svc =
      MarketInsightsService(Supabase.instance.client);

  static const Duration _staleAfter = MarketInsightsConfig.staleAfter;
  static const Duration _pollInterval = MarketInsightsConfig.pollInterval;

  MarketInsightsSnapshot? _snap;
  String? _err;
  bool _loading = true;
  bool _backgroundRefreshing = false;
  Timer? _pollTimer;
  DateTime? _lastClientRefresh;
  Future<void>? _loadInFlight;

  /// تبويبات لم يُبنَ محتواها بعد (تقليل تكلفة fl_chart والقوائم الطويلة).
  final Set<int> _materializedTabs = {0};

  late TabController _tabController;

  bool get _isAr => widget.lang.toLowerCase() != 'en';

  String _num(int n) =>
      NumberFormat.decimalPattern(_isAr ? 'ar' : 'en').format(n);

  String _timeLabel(DateTime utc) {
    return DateHelper.fmtCivilDateTime(utc.toLocal(), isAr: _isAr);
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabControllerTick);
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startPollTimer();
  }

  void _onTabControllerTick() {
    if (_tabController.indexIsChanging) return;
    final i = _tabController.index;
    if (!_materializedTabs.contains(i)) {
      setState(() => _materializedTabs.add(i));
    }
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _silentRefreshIfStale());
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabControllerTick);
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPollTimer();
      _silentRefreshIfStale();
    } else if (state == AppLifecycleState.paused) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _silentRefreshIfStale() {
    final last = _lastClientRefresh;
    if (last == null) return;
    if (DateTime.now().difference(last) < _staleAfter) return;
    if (_loadInFlight != null) return;
    _load(silent: true);
  }

  Future<void> _load({bool silent = false}) {
    return _loadInFlight ??=
        _runLoad(silent: silent).whenComplete(() => _loadInFlight = null);
  }

  Future<void> _runLoad({bool silent = false}) async {
    if (!silent) {
      setState(() {
        if (_snap == null) _loading = true;
        _err = null;
      });
    } else {
      if (mounted) {
        setState(() => _backgroundRefreshing = true);
      }
    }
    try {
      final s = await _svc.fetchSnapshot();
      if (!mounted) return;
      setState(() {
        if (s != null) {
          _snap = s;
          _err = null;
          _lastClientRefresh = DateTime.now();
        } else if (_snap == null) {
          _err = 'parse';
        }
        _loading = false;
        _backgroundRefreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_snap == null) _err = e.toString();
        _loading = false;
        _backgroundRefreshing = false;
      });
    }
  }

  String _accountLabel(String key) {
    final k = key.toLowerCase().trim();
    switch (k) {
      case 'individual_seller':
      case 'owner_individual':
      case 'individual':
      case 'owner':
      case 'seller':
      case 'user':
      case 'buyer':
      case 'customer':
      case 'public_user':
      case 'publicuser':
        return _isAr ? 'أفراد' : 'Individuals';
      case 'marketer':
      case 'agent':
      case 'broker':
        return _isAr ? 'مسوّق' : 'Marketer';
      case 'office':
      case 'agency':
        return _isAr ? 'مكتب' : 'Office';
      case 'institution':
        return _isAr ? 'مؤسسة' : 'Institution';
      case 'company':
        return _isAr ? 'شركة' : 'Company';
      case 'photographer':
        return _isAr ? 'مصور' : 'Photographer';
      default:
        return _insightPhrase(key);
    }
  }

  String _insightPhrase(String key) {
    final k = key.toLowerCase().trim().replaceAll('-', '_');
    if (k.isEmpty) return '—';
    final typeLabel = PropertyTypeCatalog.label(k, _isAr);
    if (typeLabel != key && typeLabel != k) return typeLabel;
    const ar = <String, String>{
      'published': 'منشور',
      'live': 'معروض',
      'active': 'نشط',
      'pending': 'بانتظار',
      'draft': 'مسودة',
      'waiting_marketers': 'بانتظار المسوقين',
      'offer': 'عرض',
      'offers': 'عروض',
      'contract': 'عقد',
      'permit': 'تصريح',
      'sold': 'مباع',
      'rent': 'إيجار',
      'sale': 'بيع',
      'reserved': 'محجوز',
      'rejected': 'مرفوض',
      'cancelled': 'ملغى',
      'canceled': 'ملغى',
      'expired': 'منتهٍ',
      'archived': 'مؤرشف',
      'user': 'أفراد',
      'individual': 'أفراد',
      'unknown': 'غير محدد',
      'pending_owner': 'بانتظار المالك',
      'pending_marketer': 'بانتظار المسوق',
      'signed': 'موقّع',
      'open': 'مفتوح',
      'closed': 'مغلق',
      'matched': 'تمت المطابقة',
      'completed': 'مكتمل',
      'approved': 'موافق عليه',
      'new': 'جديد',
    };
    const en = <String, String>{
      'published': 'Published',
      'live': 'Live',
      'active': 'Active',
      'pending': 'Pending',
      'draft': 'Draft',
      'waiting_marketers': 'Waiting for marketers',
      'offer': 'Offer',
      'offers': 'Offers',
      'contract': 'Contract',
      'permit': 'Permit',
      'sold': 'Sold',
      'rent': 'Rent',
      'sale': 'Sale',
      'reserved': 'Reserved',
      'rejected': 'Rejected',
      'cancelled': 'Cancelled',
      'canceled': 'Cancelled',
      'expired': 'Expired',
      'archived': 'Archived',
      'user': 'Individuals',
      'individual': 'Individuals',
      'unknown': 'Unknown',
      'pending_owner': 'Awaiting owner',
      'pending_marketer': 'Awaiting marketer',
      'signed': 'Signed',
      'open': 'Open',
      'closed': 'Closed',
      'matched': 'Matched',
      'completed': 'Completed',
      'approved': 'Approved',
      'new': 'New',
    };
    final mapped = (_isAr ? ar : en)[k];
    if (mapped != null) return mapped;
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(key)) return key;
    return _isAr ? 'أخرى' : key;
  }

  String _shareBody(AppLocalizations l10n, MarketInsightsSnapshot s) {
    final b = StringBuffer();
    b.writeln(l10n.marketInsightsTitle);
    b.writeln(
      l10n.marketInsightsLastUpdated(
        _timeLabel(_lastClientRefresh ?? s.generatedAt),
      ),
    );
    b.writeln('');
    b.writeln(
        '${l10n.marketInsightsKpiTotal}: ${_num(s.listings.publishedTotal)}');
    b.writeln('${l10n.marketInsightsNew7d}: ${_num(s.listings.newLast7d)}');
    b.writeln('${l10n.marketInsightsNew30d}: ${_num(s.listings.newLast30d)}');
    b.writeln(
        '${l10n.marketInsightsFeatured}: ${_num(s.listings.featuredTotal)}');
    b.writeln(
        '${l10n.marketInsightsListingRequests}: ${_num(s.listingRequests.total)}');
    b.writeln(
        '${l10n.marketInsightsOrgsRegistered}: ${_num(s.orgs.registered)}');
    return b.toString();
  }

  Future<void> _shareSummary(AppLocalizations l10n) async {
    final s = _snap;
    if (s == null) return;
    await Share.share(
      _shareBody(l10n, s),
      subject: l10n.marketInsightsTitle,
    );
  }

  Future<void> _copySummary(AppLocalizations l10n) async {
    final s = _snap;
    if (s == null) return;
    await Clipboard.setData(ClipboardData(text: _shareBody(l10n, s)));
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(content: Text(l10n.marketInsightsCopied)),
    );
  }

  Widget _tabPlaceholder(BuildContext context, ColorScheme cs) {
    return RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
      color: cs.primary,
      onRefresh: () => _load(),
      child: LayoutBuilder(
        builder: (context, c) {
          final h = c.hasBoundedHeight && c.maxHeight.isFinite
              ? c.maxHeight * 0.35
              : 160.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              SizedBox(height: h),
              Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: cs.primary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final titleRow = Row(
      children: [
        Expanded(
          child: Text(
            l10n.marketInsightsTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (_backgroundRefreshing) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: cs.primary,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );
    final actions = [
      IconButton(
        tooltip: l10n.marketInsightsShareSummary,
        icon: const Icon(Icons.share_outlined),
        onPressed: _snap == null ? null : () => _shareSummary(l10n),
      ),
      IconButton(
        tooltip: l10n.marketInsightsCopySummary,
        icon: const Icon(Icons.copy_outlined),
        onPressed: _snap == null ? null : () => _copySummary(l10n),
      ),
    ];
    final tabBar = TabBar(
      controller: _tabController,
      isScrollable: true,
      tabs: [
        Tab(text: l10n.marketInsightsTabOverview),
        Tab(text: l10n.marketInsightsTabAnalytics),
      ],
    );
    final bodyContent = _loading && _snap == null
        ? Center(child: CircularProgressIndicator(color: cs.primary))
        : _err != null && _snap == null
            ? _buildErrorState(context, l10n, theme, cs)
            : _snap == null
                ? const SizedBox.shrink()
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildOverviewTab(context, l10n, theme, cs),
                      _materializedTabs.contains(1)
                          ? _buildAnalyticsTab(context, l10n, theme, cs)
                          : _tabPlaceholder(context, cs),
                    ],
                  );

    if (widget.embedAppBar) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: cs.surface,
              elevation: 0.5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: titleRow),
                    ...actions,
                  ],
                ),
              ),
            ),
            Material(
              color: cs.surface,
              child: tabBar,
            ),
            Expanded(child: bodyContent),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: AppPageCloseButton(isArabic: _isAr),
        title: titleRow,
        actions: actions,
        bottom: tabBar,
      ),
      body: bodyContent,
    );
  }

  Widget _buildErrorState(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme cs,
  ) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        SizedBox(height: MediaQuery.sizeOf(context).height * 0.2),
        Icon(Icons.cloud_off_outlined, size: 48, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(
          l10n.marketInsightsLoadError,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => _load(),
          child: Text(l10n.marketInsightsRetry),
        ),
      ],
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme cs,
  ) {
    final s = _snap!;
    return RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
      color: cs.primary,
      onRefresh: () => _load(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Text(
                l10n.marketInsightsRefreshHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (_lastClientRefresh != null) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.marketInsightsLastUpdated(
                    _timeLabel(_lastClientRefresh!),
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const _OfficialRegaInsightsCard(),
              const SizedBox(height: 16),
              Text(
                l10n.marketInsightsPublishedTotal,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              MarketInsightsKpiSection(
                maxWidth: constraints.maxWidth,
                tiles: [
                  MarketInsightsKpiTile(
                    label: l10n.marketInsightsKpiTotal,
                    value: _num(s.listings.publishedTotal),
                    icon: Icons.list_alt_rounded,
                    colorScheme: cs,
                  ),
                  MarketInsightsKpiTile(
                    label: l10n.marketInsightsNew7d,
                    value: _num(s.listings.newLast7d),
                    icon: Icons.calendar_view_week_rounded,
                    colorScheme: cs,
                  ),
                  MarketInsightsKpiTile(
                    label: l10n.marketInsightsNew30d,
                    value: _num(s.listings.newLast30d),
                    icon: appGlyph(Icons.calendar_month_rounded),
                    colorScheme: cs,
                  ),
                  MarketInsightsKpiTile(
                    label: l10n.marketInsightsFeatured,
                    value: _num(s.listings.featuredTotal),
                    icon: appGlyph(Icons.star_outline_rounded),
                    colorScheme: cs,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAnalyticsTab(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme cs,
  ) {
    final s = _snap!;
    final chartH =
        (MediaQuery.sizeOf(context).shortestSide * 0.42).clamp(170.0, 240.0);

    return RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
      color: cs.primary,
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            l10n.marketInsightsListingRequests,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              _num(s.listingRequests.total),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.primary,
              ),
            ),
          ),
          if (s.listingRequests.byStatus.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: chartH,
              child: MarketInsightsBarMapChart(
                data: s.listingRequests.byStatus,
                color: cs.primary,
                labelFormatter: _insightPhrase,
                valueFormatter: _num,
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (s.listings.byAccountType.isNotEmpty) ...[
            Text(
              l10n.marketInsightsByAccountType,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: chartH,
              child: MarketInsightsBarMapChart(
                data: s.listings.byAccountType,
                color: cs.tertiary,
                labelFormatter: _accountLabel,
                valueFormatter: _num,
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (s.listings.byPropertyType.isNotEmpty) ...[
            Text(
              l10n.marketInsightsByPropertyType,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: chartH,
              child: MarketInsightsBarMapChart(
                data: s.listings.byPropertyType,
                color: cs.secondary,
                labelFormatter: _insightPhrase,
                valueFormatter: _num,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfficialRegaInsightsCard extends StatefulWidget {
  const _OfficialRegaInsightsCard();

  @override
  State<_OfficialRegaInsightsCard> createState() =>
      _OfficialRegaInsightsCardState();
}

class _OfficialRegaInsightsCardState extends State<_OfficialRegaInsightsCard> {
  List<RegaOpenIndicatorHit> _rows = const [];
  Map<String, int>? _period;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await RegaOpenIndicatorsService.instance.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _rows = RegaOpenIndicatorsService.instance.topSalesCities();
      _period = RegaOpenIndicatorsService.instance.salesPeriod();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode != 'en';
    final y = _period?['year'];
    final q = _period?['quarter'];
    final period = (y != null && q != null)
        ? (isAr ? '$y · الربع $q' : '$y · Q$q')
        : '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.marketInsightsOfficialRegaTitle,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '${l10n.marketInsightsOfficialRegaHint}${period.isEmpty ? '' : ' · $period'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final e in _rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        LocaleContent.forUi(e.cityAr, isAr: isAr),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (e.avgM2 == null)
                      const Text(
                        '—',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      )
                    else
                      AppMoneyLine(
                        amount: e.avgM2!.round().toDouble(),
                        currencyCode: 'SAR',
                        isAr: isAr,
                        maxFractionDigits: 0,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
