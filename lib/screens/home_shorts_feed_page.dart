import 'dart:async';

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/branding/branding_logo_image.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/gestures/app_keyboard_popups.dart';
import '../core/gestures/soft_keyboard_ensure_visible.dart';
import '../core/listing/in_app_tour.dart';
import '../core/listing/listing_media_urls.dart';
import '../core/listing/property_listing_display.dart';
import '../core/navigation/safe_overlay_pop.dart';
import '../core/shorts/shorts_canned_comments.dart';
import '../core/shorts/shorts_branded_export.dart';
import '../core/shorts/shorts_feed_layout.dart';
import '../core/shorts/shorts_feed_prefs.dart';
import '../core/shorts/shorts_feed_logic.dart';
import '../core/utils/app_money.dart';
import '../l10n/app_localizations.dart';
import '../models/market_property_request_row.dart';
import '../models/property.dart';
import '../services/shorts_feed_comments_service.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/aqar_text_field.dart';
import '../widgets/deal_clasp_icon.dart';
import '../widgets/in_app_tour_viewer.dart';
import '../widgets/listing_watermark_overlay.dart';
import '../widgets/listing_report_sheet.dart';
import '../widgets/shorts_feed_video_player.dart';
import '../widgets/shorts_tour_pane.dart';

/// عنصر واحد في فيد الشورتز (إعلان أو طلب سوق).
class HomeShortsItem {
  const HomeShortsItem.property(Property this.property) : request = null;

  const HomeShortsItem.request(MarketPropertyRequestRow this.request)
      : property = null;

  final Property? property;
  final MarketPropertyRequestRow? request;

  bool get isProperty => property != null;
  String get id => property?.id ?? request!.id;
}

enum _ShortKind { photo, video, tour }

class _ShortSlide {
  const _ShortSlide.photo(this.url) : kind = _ShortKind.photo;
  const _ShortSlide.video(this.url) : kind = _ShortKind.video;
  const _ShortSlide.tour(this.url) : kind = _ShortKind.tour;

  final _ShortKind kind;
  final String? url;
}

/// شورتز بملء الشاشة: الوسائط خلف الطبقة، والأزرار والفلاتر فوقها.
class HomeShortsFeedPage extends StatefulWidget {
  /// يزداد بعد وصول إعلان أو طلب جديد حتى يحدّث الشورتز المفتوح فوراً.
  static final ValueNotifier<int> externalFeedTick = ValueNotifier<int>(0);

  const HomeShortsFeedPage({
    super.key,
    required this.items,
    required this.isAr,
    this.isGuest = false,
    this.viewerUserId = '',
    this.favoriteIds = const <String>{},
    this.mineIds = const <String>{},
    this.onReloadCatalog,
    this.onPeekCatalog,
    this.onShare,
    this.onToggleFavorite,
    this.onRequireLogin,
    this.onOpenProperty,
    this.onOpenRequest,
    this.onCompleteDeal,
    this.initialIndex = 0,
  });

  final List<HomeShortsItem> items;
  final bool isAr;
  final bool isGuest;
  final String viewerUserId;
  final Set<String> favoriteIds;
  final Set<String> mineIds;
  final Future<List<HomeShortsItem>> Function()? onReloadCatalog;

  /// قراءة القائمة الحالية بلا طلب شبكة، بعد ما تحدّثها قناة اللحظة.
  final List<HomeShortsItem> Function()? onPeekCatalog;
  final ValueChanged<HomeShortsItem>? onShare;
  final ValueChanged<String>? onToggleFavorite;
  final VoidCallback? onRequireLogin;
  final Future<void> Function(Property)? onOpenProperty;
  final Future<void> Function(MarketPropertyRequestRow)? onOpenRequest;
  final Future<void> Function(HomeShortsItem)? onCompleteDeal;
  final int initialIndex;

  @override
  State<HomeShortsFeedPage> createState() => _HomeShortsFeedPageState();
}

class _HomeShortsFeedPageState extends State<HomeShortsFeedPage> {
  late final PageController _page;
  late int _index;
  bool _paused = false;
  late Set<String> _favs;
  Map<String, int> _commentCounts = {};
  String _scope = 'all';
  String _purpose = 'all';
  late List<HomeShortsItem> _live;
  final Map<String, int> _slideOf = {};
  final Map<String, Map<String, String?>> _publisherCache = {};
  bool _hasNewer = false;
  Timer? _freshTimer;
  Timer? _advanceTimer;
  double _playbackSpeed = 1;
  double _heldSpeed = 1;
  double _heldBaseSpeed = 1;
  bool _autoAdvance = false;
  bool _downloading = false;
  Offset? _ptrDown;

  @override
  void initState() {
    super.initState();
    _favs = {...widget.favoriteIds};
    final seen = <String>{};
    _live = widget.items.where((item) {
      if (item.isProperty && ShortsFeedLogic.propertyGone(item.property!)) {
        return false;
      }
      if (!item.isProperty && ShortsFeedLogic.requestGone(item.request!)) {
        return false;
      }
      return seen.add(item.id);
    }).toList();
    _index = widget.initialIndex.clamp(0, (_live.length - 1).clamp(0, 9999));
    _page = PageController(initialPage: _index);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_loadPlaybackPrefs());
    unawaited(_loadCommentCounts());
    unawaited(_warmPublisherProfiles());
    _warmAround(_live, _index);
    _scheduleAutoAdvance();
    HomeShortsFeedPage.externalFeedTick.addListener(_onExternalFeed);
    _freshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_pullNewer());
    });
  }

  void _onExternalFeed() {
    unawaited(_pullNewer(refetch: false));
  }

  @override
  void dispose() {
    HomeShortsFeedPage.externalFeedTick.removeListener(_onExternalFeed);
    _freshTimer?.cancel();
    _advanceTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _page.dispose();
    unawaited(ShortsVideoWarmPool.disposeAll());
    super.dispose();
  }

  Future<void> _loadPlaybackPrefs() async {
    final speed = await ShortsFeedPrefs.loadPlaybackSpeed();
    final auto = await ShortsFeedPrefs.loadAutoAdvance();
    if (!mounted) return;
    setState(() {
      _playbackSpeed = speed;
      _autoAdvance = auto;
    });
    _scheduleAutoAdvance();
  }

  void _scheduleAutoAdvance() {
    _advanceTimer?.cancel();
    if (!_autoAdvance || _paused || _coveredByDetails || !mounted) return;
    final items = _visible;
    if (_index < 0 || _index >= items.length) return;
    final item = items[_index];
    final slides = _slidesFor(item);
    if (slides.isEmpty) return;
    final slideAt = (_slideOf[item.id] ?? 0).clamp(0, slides.length - 1);
    final slide = slides[slideAt];
    if (slide.kind == _ShortKind.video) return;
    final isPhoto = slide.kind == _ShortKind.photo;
    final ms = isPhoto ? 6500 : 10000;
    _advanceTimer = Timer(Duration(milliseconds: ms), () {
      if (!mounted || !_autoAdvance || _paused) return;
      _advanceCurrentMedia();
    });
  }

  void _advanceCurrentMedia() {
    final items = _visible;
    if (items.isEmpty) return;
    final item = items[_index.clamp(0, items.length - 1)];
    final slides = _slidesFor(item);
    final slideAt = (_slideOf[item.id] ?? 0).clamp(0, slides.length - 1);
    if (slideAt < slides.length - 1) {
      setState(() => _slideOf[item.id] = slideAt + 1);
      _scheduleAutoAdvance();
      return;
    }
    if (_index < items.length - 1) {
      _page.animateToPage(
        _index + 1,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    _page.animateToPage(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _pullNewer({bool refetch = true}) async {
    if (!mounted) return;
    List<HomeShortsItem> next;
    try {
      if (!refetch && widget.onPeekCatalog != null) {
        next = widget.onPeekCatalog!();
      } else {
        final reload = widget.onReloadCatalog;
        if (reload == null) return;
        next = await reload();
      }
    } catch (_) {
      return;
    }
    if (!mounted || next.isEmpty) return;
    final known = _live.map((e) => e.id).toSet();
    final fresh = next.where((e) {
      if (e.id.isEmpty || known.contains(e.id)) return false;
      if (e.isProperty && ShortsFeedLogic.propertyGone(e.property!)) {
        return false;
      }
      if (!e.isProperty && ShortsFeedLogic.requestGone(e.request!)) {
        return false;
      }
      return true;
    });
    if (fresh.isEmpty) return;
    final before = _visible;
    final currentId =
        _index >= 0 && _index < before.length ? before[_index].id : null;
    setState(() {
      _live = [...fresh, ..._live];
      // الفهرس على القائمة المفلترة؛ نثبّته على البطاقة نفسها.
      final at = _visible.indexWhere((e) => e.id == currentId);
      if (at >= 0) _index = at;
      _hasNewer = _index > 0;
    });
    if (_page.hasClients) _page.jumpToPage(_index);
  }

  void _jumpToNewest() {
    if (!_page.hasClients) return;
    _page.animateToPage(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    setState(() {
      _index = 0;
      _hasNewer = false;
      _paused = false;
    });
    _scheduleAutoAdvance();
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _advanceTimer?.cancel();
    } else {
      _scheduleAutoAdvance();
    }
  }

  List<_ShortSlide> _slidesFor(HomeShortsItem item) {
    final out = <_ShortSlide>[];
    for (final raw in _imageUrls(item)) {
      final url = raw.trim();
      if (url.isNotEmpty) out.add(_ShortSlide.photo(url));
    }
    final video = _videoUrl(item);
    if (video != null && video.isNotEmpty) out.add(_ShortSlide.video(video));
    final tour = _tourUrl(item);
    if (_inAppTour(item) != null || (tour != null && tour.isNotEmpty)) {
      out.add(_ShortSlide.tour(tour));
    }
    return out;
  }

  void _jumpSlide(String id, List<_ShortSlide> slides, _ShortKind kind) {
    final index = slides.indexWhere((slide) => slide.kind == kind);
    if (index < 0) return;
    setState(() => _slideOf[id] = index);
    _scheduleAutoAdvance();
  }

  void _onMediaPointerUp(String id, int count, Offset up) {
    final start = _ptrDown;
    _ptrDown = null;
    if (start == null || count < 2) return;
    final delta = up - start;
    if (delta.dx.abs() < 48 || delta.dx.abs() < delta.dy.abs()) return;
    final current = (_slideOf[id] ?? 0).clamp(0, count - 1);
    final next = (current + (delta.dx < 0 ? 1 : -1)).clamp(0, count - 1);
    if (next == current) return;
    setState(() => _slideOf[id] = next);
    _scheduleAutoAdvance();
  }

  bool _requireLoginIfGuest() {
    if (!widget.isGuest) return false;
    widget.onRequireLogin?.call();
    return true;
  }

  Future<void> _stopShortsAndPop() async {
    ShortsFeedPrefs.markUserClosed();
    unawaited(ShortsFeedPrefs.setSessionActive(false));
    if (!mounted) return;
    SafeOverlayPop.pop(context);
  }

  Future<void> _loadCommentCounts() async {
    try {
      final pIds = _live
          .where((e) => e.isProperty)
          .map((e) => e.id)
          .where((e) => e.isNotEmpty);
      final rIds = _live
          .where((e) => !e.isProperty)
          .map((e) => e.id)
          .where((e) => e.isNotEmpty);
      final p = await ShortsFeedCommentsService.countsForPropertyIds(pIds);
      final r = await ShortsFeedCommentsService.countsForRequestIds(rIds);
      if (!mounted) return;
      setState(() => _commentCounts = {...p, ...r});
    } catch (_) {}
  }

  void _warmAround(List<HomeShortsItem> items, int i) {
    for (final j in [i, i + 1]) {
      if (j < 0 || j >= items.length) continue;
      final u = _videoUrl(items[j]);
      if (u != null && u.isNotEmpty) {
        unawaited(ShortsVideoWarmPool.warm(u));
      }
    }
  }

  List<HomeShortsItem> get _visible {
    final used = <String>{};
    return _live.where((e) {
      if (e.isProperty && ShortsFeedLogic.propertyGone(e.property!)) {
        return false;
      }
      if (!e.isProperty && ShortsFeedLogic.requestGone(e.request!)) {
        return false;
      }
      if (!used.add(e.id)) return false;
      if (_scope == 'listings' && !e.isProperty) return false;
      if (_scope == 'requests' && e.isProperty) return false;
      if (_scope == 'mine' && !widget.mineIds.contains(e.id)) return false;
      if (_purpose == 'sale' || _purpose == 'rent') {
        final rent = _itemIsRent(e);
        if (_purpose == 'rent' && !rent) return false;
        if (_purpose == 'sale' && rent) return false;
      }
      return true;
    }).toList();
  }

  void _setFilter(VoidCallback apply) {
    setState(apply);
    final vis = _visible;
    if (vis.isEmpty) {
      _index = 0;
      return;
    }
    if (_index >= vis.length) {
      _index = 0;
      if (_page.hasClients) {
        _page.jumpToPage(0);
      }
    }
  }

  bool _itemIsRent(HomeShortsItem e) {
    if (e.property != null) {
      return PropertyListingDisplay.purposeFilterKey(e.property!) == 'rent';
    }
    final p = (e.request?.purpose ?? '').toLowerCase();
    return p.contains('rent') || p.contains('إيجار');
  }

  String? _tourUrl(HomeShortsItem item) {
    final p = item.property;
    String raw = '';
    if (p != null) {
      raw = (p.virtualTourUrl ?? '').trim();
    } else {
      final d = item.request?.details ?? const <String, dynamic>{};
      for (final k in ['virtual_tour_url', 'tour_url', 'virtualTourUrl']) {
        final v = (d[k] ?? '').toString().trim();
        if (v.startsWith('http')) {
          raw = v;
          break;
        }
      }
    }
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return null;
  }

  InAppTour? _inAppTour(HomeShortsItem item) {
    final property = item.property;
    if (property == null) return null;
    final primary = InAppTour.fromGuidance(property.listingGuidance);
    if (primary != null && primary.isNotEmpty) return primary;
    for (final tour in property.photographerTours) {
      if (tour.isNotEmpty) return tour;
    }
    return null;
  }

  String _toPublic(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    return ListingMediaUrls.storagePublicUrl(
          Supabase.instance.client,
          s,
        ) ??
        '';
  }

  List<String> _imageUrls(HomeShortsItem item) {
    if (item.property != null) {
      return ListingMediaUrls.propertyCardImagePaths(item.property!)
          .map(_toPublic)
          .where((u) => u.isNotEmpty)
          .toList();
    }
    final cover = ListingMediaUrls.marketRequestCoverNetworkUrl(
      item.request!,
      Supabase.instance.client,
    );
    return (cover == null || cover.isEmpty) ? const [] : [cover];
  }

  String? _videoUrl(HomeShortsItem item) {
    final p = item.property;
    if (p == null) return null;
    final v = (p.displayVideoUrl ?? '').trim();
    if (v.isEmpty) return null;
    final resolved = ListingMediaUrls.videoPlayableUrl(
      Supabase.instance.client,
      v,
    );
    return (resolved ?? '').trim().isEmpty ? null : resolved;
  }

  String _title(HomeShortsItem item) {
    return PropertyListingDisplay.shortsHeadline(
      isAr: widget.isAr,
      property: item.property,
      request: item.request,
    );
  }

  Future<void> _warmPublisherProfiles() async {
    final ids = <String>{};
    for (final item in _live) {
      if (item.property != null) {
        if (!item.property!.canShowAdvertiserName) continue;
        final id = item.property!.publishedByMarketerId ??
            item.property!.selectedMarketerId ??
            item.property!.ownerId;
        if (id.trim().isNotEmpty) ids.add(id.trim());
      } else if (item.request != null &&
          item.request!.showRequesterName &&
          item.request!.requesterId.trim().isNotEmpty) {
        ids.add(item.request!.requesterId.trim());
      }
    }
    if (ids.isEmpty) return;
    for (final id in ids.take(30)) {
      try {
        final row = await Supabase.instance.client
            .from('users_profiles')
            .select(
              'user_id,full_name,full_name_ar,full_name_en,office_name,avatar_url',
            )
            .eq('user_id', id)
            .maybeSingle();
        if (!mounted || row == null) continue;
        final name = widget.isAr
            ? (row['office_name'] ??
                    row['full_name_ar'] ??
                    row['full_name'] ??
                    '')
                .toString()
                .trim()
            : (row['office_name'] ??
                    row['full_name_en'] ??
                    row['full_name'] ??
                    '')
                .toString()
                .trim();
        _publisherCache[id] = {
          'name': name,
          'avatar': (row['avatar_url'] ?? '').toString().trim(),
        };
        if (mounted) setState(() {});
      } catch (_) {}
    }
  }

  Map<String, String?> _publisherFor(HomeShortsItem item) {
    if (item.property != null) {
      final p = item.property!;
      if (!p.canShowAdvertiserName) return const {};
      final id = p.publishedByMarketerId ?? p.selectedMarketerId ?? p.ownerId;
      final cached = _publisherCache[id.trim()];
      final fallbackName = Property.marketerEntityLineFromLicenseSnapshot(
            p.marketingLicenseSnapshot,
            widget.isAr,
          ) ??
          p.visibleAdvertiserName;
      return {
        'id': id.trim(),
        'name': cached?['name']?.trim().isNotEmpty == true
            ? cached!['name']
            : fallbackName,
        'avatar': cached?['avatar'] ?? '',
      };
    }
    final r = item.request!;
    if (!r.showRequesterName) return const {};
    final cached = _publisherCache[r.requesterId.trim()];
    return {
      'id': r.requesterId.trim(),
      'name': cached?['name']?.trim().isNotEmpty == true
          ? cached!['name']
          : (r.requesterPublicName ?? ''),
      'avatar': cached?['avatar'] ?? r.requesterAvatarUrl ?? '',
    };
  }

  double? _priceAmount(HomeShortsItem item) {
    if (item.property != null) {
      final p = item.property!;
      return p.price > 0 ? p.price : null;
    }
    final r = item.request!;
    final max = r.budgetMax;
    final min = r.budgetMin;
    if (max != null && max > 0) return max;
    if (min != null && min > 0) return min;
    return null;
  }

  String _priceCurrency(HomeShortsItem item) =>
      (item.property?.currency ?? 'SAR').trim().isEmpty
          ? 'SAR'
          : (item.property?.currency ?? 'SAR');

  Future<void> _reportItem(HomeShortsItem item) async {
    if (_requireLoginIfGuest()) return;
    void onDone() {
      if (!mounted) return;
      setState(() {
        _live.removeWhere((entry) =>
            entry.id == item.id && entry.isProperty == item.isProperty);
        final count = _visible.length;
        _index = count == 0 ? 0 : _index.clamp(0, count - 1);
      });
      if (_page.hasClients && _visible.isNotEmpty) {
        _page.jumpToPage(_index);
      }
      _scheduleAutoAdvance();
    }

    final property = item.property;
    if (property != null) {
      await showPropertyListingReportSheet(
        context,
        sb: Supabase.instance.client,
        property: property,
        onDone: onDone,
      );
    } else {
      await showMarketRequestReportSheet(
        context,
        sb: Supabase.instance.client,
        request: item.request!,
        onDone: onDone,
      );
    }
  }

  Future<void> _downloadPhoto(HomeShortsItem item, String url) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final raw = await ShortsBrandedExport.fetchSafeImage(url);
      if (raw == null) throw StateError('image_fetch_failed');
      final jpeg = ShortsBrandedExport.stamp(
        raw: raw,
        brandLine: 'Mawthuq Line',
        idLine: item.property?.listingPublicCode ??
            item.request?.requestPublicCode ??
            '',
      );
      await ShortsBrandedExport.saveJpeg(jpeg, 'mawthuq');
    } catch (error) {
      debugPrint('Shorts image export failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(widget.isAr
              ? 'تعذر حفظ الصورة بعلامة مائية. حاول مجددًا.'
              : 'Could not save the watermarked image. Please try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _downloadVideo(HomeShortsItem item, String url) async {
    if (_downloading) return;
    if (widget.isGuest) {
      widget.onRequireLogin?.call();
      return;
    }
    setState(() => _downloading = true);
    try {
      await ShortsBrandedExport.saveWatermarkedVideo(
        sourceUrl: url,
        accessToken: Supabase.instance.client.auth.currentSession?.accessToken,
        listingCode: item.property?.listingPublicCode ??
            item.request?.requestPublicCode ??
            '',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(widget.isAr
              ? 'تم تنزيل الفيديو بعلامة مائية متحركة.'
              : 'Video downloaded with a moving watermark.'),
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(widget.isAr
              ? 'تعذر تنزيل الفيديو الموسوم. تحقق من الاتصال وحاول مجددًا.'
              : 'Could not download the watermarked video. Check your connection and try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _showOptionsSheet(HomeShortsItem item) async {
    final slides = _slidesFor(item);
    final hasVideo = slides.any((e) => e.kind == _ShortKind.video);
    final slideAt = slides.isEmpty
        ? 0
        : (_slideOf[item.id] ?? 0).clamp(0, slides.length - 1);
    final currentSlide = slides.isEmpty ? null : slides[slideAt];
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: false,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sheetSetState) {
          Widget option({
            required IconData icon,
            required String label,
            required VoidCallback onTap,
            bool selected = false,
          }) {
            return ListTile(
              leading: Icon(icon,
                  color: selected ? const Color(0xFF7EE0D6) : Colors.white),
              title: Text(
                label,
                style: TextStyle(
                  color: selected ? const Color(0xFF7EE0D6) : Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              onTap: onTap,
            );
          }

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasVideo) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'سرعة التشغيل',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          for (final speed in const <double>[
                            0.5,
                            1,
                            1.25,
                            1.5,
                            2
                          ])
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: Text('${speed}x'),
                                selected: _playbackSpeed == speed,
                                onSelected: (_) {
                                  setState(() => _playbackSpeed = speed);
                                  sheetSetState(() {});
                                  unawaited(
                                      ShortsFeedPrefs.savePlaybackSpeed(speed));
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    option(
                      icon: Icons.high_quality_rounded,
                      label:
                          widget.isAr ? 'الجودة الأصلية' : 'Original quality',
                      selected: true,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                  option(
                    icon: Icons.autorenew_rounded,
                    label: widget.isAr ? 'التشغيل التلقائي' : 'Auto advance',
                    selected: _autoAdvance,
                    onTap: () {
                      final next = !_autoAdvance;
                      setState(() => _autoAdvance = next);
                      sheetSetState(() {});
                      unawaited(ShortsFeedPrefs.saveAutoAdvance(next));
                      if (next) {
                        _scheduleAutoAdvance();
                      } else {
                        _advanceTimer?.cancel();
                      }
                    },
                  ),
                  option(
                    icon: Icons.ios_share_rounded,
                    label: widget.isAr ? 'مشاركة' : 'Share',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      if (widget.isGuest) {
                        widget.onRequireLogin?.call();
                      } else {
                        widget.onShare?.call(item);
                      }
                    },
                  ),
                  if (currentSlide?.kind == _ShortKind.photo &&
                      currentSlide?.url != null)
                    option(
                      icon: Icons.download_rounded,
                      label: widget.isAr ? 'تنزيل الصورة' : 'Download photo',
                      onTap: () {
                        Navigator.of(ctx).pop();
                        unawaited(_downloadPhoto(item, currentSlide!.url!));
                      },
                    ),
                  if (currentSlide?.kind == _ShortKind.video &&
                      currentSlide?.url != null &&
                      ShortsBrandedExport.canDownloadWatermarkedVideo)
                    option(
                      icon: Icons.download_rounded,
                      label: widget.isAr
                          ? 'تنزيل الفيديو بعلامة متحركة'
                          : 'Download watermarked video',
                      onTap: () {
                        Navigator.of(ctx).pop();
                        unawaited(_downloadVideo(item, currentSlide!.url!));
                      },
                    ),
                  option(
                    icon: Icons.flag_outlined,
                    label: widget.isAr ? 'إبلاغ عن المنشور' : 'Report',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      unawaited(_reportItem(item));
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showPublisherProfile(
    HomeShortsItem item,
    Map<String, String?> publisher,
  ) async {
    final wasPaused = _paused;
    if (!_paused) setState(() => _paused = true);
    _advanceTimer?.cancel();
    final name = (publisher['name'] ?? '').trim();
    final avatar = (publisher['avatar'] ?? '').trim();
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: false,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.82,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (avatar.isNotEmpty)
              CachedNetworkImage(
                imageUrl: avatar,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const ColoredBox(
                  color: Color(0xFF1A1A1A),
                  child: Center(
                    child: Icon(Icons.person, color: Colors.white38, size: 96),
                  ),
                ),
              )
            else
              const ColoredBox(
                color: Color(0xFF1A1A1A),
                child: Center(
                  child: Icon(Icons.person, color: Colors.white38, size: 96),
                ),
              ),
            Positioned(
              top: MediaQuery.paddingOf(ctx).top + 8,
              right: 12,
              child: AppPageCloseButton(
                isArabic: widget.isAr,
                color: Colors.white,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 18 + MediaQuery.paddingOf(ctx).bottom,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name.isEmpty
                            ? (widget.isAr ? 'الناشر' : 'Publisher')
                            : name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.isAr
                            ? 'هوية الناشر وتقييمه الشخصي متاحة ضمن موثوق'
                            : 'Publisher identity and personal rating are available in Mawthuq',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _paused = wasPaused);
    if (!wasPaused) _scheduleAutoAdvance();
  }

  bool _coveredByDetails = false;

  Future<void> _openItem(HomeShortsItem item) async {
    final p = item.property;
    final r = item.request;
    _coveredByDetails = true;
    _advanceTimer?.cancel();
    try {
      if (p != null) {
        await widget.onOpenProperty?.call(p);
      } else if (r != null) {
        await widget.onOpenRequest?.call(r);
      }
    } finally {
      _coveredByDetails = false;
      _scheduleAutoAdvance();
    }
  }

  Future<void> _openComments(HomeShortsItem item) async {
    if (widget.isGuest) {
      widget.onRequireLogin?.call();
      return;
    }
    final added = await showAppModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: false,
      enableDrag: true,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => _ShortsCommentsSheet(
        item: item,
        isAr: widget.isAr,
      ),
    );
    if (added != null && added > 0 && mounted) {
      setState(() {
        _commentCounts[item.id] = (_commentCounts[item.id] ?? 0) + added;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible;
    final pad = MediaQuery.paddingOf(context);
    final layout = ShortsFeedLayout.of(MediaQuery.sizeOf(context));

    return Directionality(
      textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: items.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.isAr
                          ? 'لا توجد عقارات للعرض الآن'
                          : 'No listings to show',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppPageCloseButton(
                      isArabic: widget.isAr,
                      color: Colors.white,
                      onPressed: _stopShortsAndPop,
                    ),
                  ],
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    controller: _page,
                    scrollDirection: Axis.vertical,
                    allowImplicitScrolling: true,
                    onPageChanged: (i) => setState(() {
                      _index = i;
                      _paused = false;
                      if (i == 0) _hasNewer = false;
                      _warmAround(items, i);
                      _scheduleAutoAdvance();
                    }),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      final imgs = _imageUrls(item);
                      final video = _videoUrl(item);
                      final tour = _tourUrl(item);
                      final inAppTour = _inAppTour(item);
                      final slides = _slidesFor(item);
                      final slideAt = slides.isEmpty
                          ? 0
                          : (_slideOf[item.id] ?? 0)
                              .clamp(0, slides.length - 1);
                      final slide = slides.isEmpty ? null : slides[slideAt];
                      final showTour = slide?.kind == _ShortKind.tour;
                      final showVideo = slide?.kind == _ShortKind.video;
                      final fav = item.property != null &&
                          _favs.contains(item.property!.id);
                      final comments = _commentCounts[item.id] ?? 0;
                      final amount = _priceAmount(item);
                      final property = item.property;
                      final rawPropertyImages = property == null
                          ? const <String>[]
                          : ListingMediaUrls.propertyCardImagePaths(property);
                      final visiblePhotographerMediaPath = showVideo
                          ? (property?.displayVideoUrl ?? '')
                          : showTour && inAppTour != null
                              ? (inAppTour.scenes.isEmpty
                                  ? ''
                                  : inAppTour.scenes.first.imageRef)
                              : (rawPropertyImages.isEmpty
                                  ? ''
                                  : rawPropertyImages.first);
                      final photographerCredit = property == null
                          ? ''
                          : property.photographerAttributionForMedia(
                              visiblePhotographerMediaPath,
                            );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(
                            child: Listener(
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: (e) {
                                _ptrDown = e.position;
                                final w = MediaQuery.sizeOf(context).width;
                                final double speed = e.position.dx < w * 0.28
                                    ? 0.5
                                    : (e.position.dx > w * 0.72 ? 2 : 1);
                                if (speed != 1) {
                                  _heldBaseSpeed = _playbackSpeed;
                                  _heldSpeed = speed;
                                  setState(() => _playbackSpeed = speed);
                                }
                              },
                              onPointerUp: (e) {
                                _onMediaPointerUp(
                                  item.id,
                                  slides.length,
                                  e.position,
                                );
                                if (_heldSpeed != 1) {
                                  setState(
                                      () => _playbackSpeed = _heldBaseSpeed);
                                  _heldSpeed = 1;
                                }
                              },
                              onPointerCancel: (_) {
                                if (_heldSpeed != 1) {
                                  setState(
                                      () => _playbackSpeed = _heldBaseSpeed);
                                  _heldSpeed = 1;
                                }
                              },
                              child: showTour
                                  ? inAppTour != null
                                      ? InAppTourViewer(
                                          tour: inAppTour,
                                          isAr: widget.isAr,
                                          photographerCreditForMedia: property
                                              ?.photographerAttributionForMedia,
                                        )
                                      : ShortsTourPane(
                                          url: (slide?.url ?? tour)!,
                                          isAr: widget.isAr,
                                          active: i == _index,
                                        )
                                  : showVideo
                                      ? ShortsFeedVideoPlayer(
                                          videoUrl: slide!.url!,
                                          playing: i == _index && !_paused,
                                          muted: false,
                                          playbackRate: _heldSpeed == 1
                                              ? _playbackSpeed
                                              : _heldSpeed,
                                          pooled: true,
                                          onCompleted: _autoAdvance
                                              ? _advanceCurrentMedia
                                              : null,
                                        )
                                      : (slide?.url ?? '').isNotEmpty
                                          ? _ShortsFittedPhoto(url: slide!.url!)
                                          : const ColoredBox(
                                              color: Color(0xFF0B1F1C),
                                              child: Center(
                                                child: BrandingLogoImage(
                                                  fit: BoxFit.contain,
                                                  size: 96,
                                                ),
                                              ),
                                            ),
                            ),
                          ),
                          const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black54,
                                    Colors.transparent,
                                    Colors.transparent,
                                    Colors.black87,
                                  ],
                                  stops: [0, 0.18, 0.58, 1],
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: ListingWatermarkOverlay(
                              headline: photographerCredit.isNotEmpty
                                  ? (widget.isAr
                                      ? 'حقوق الصورة: $photographerCredit'
                                      : 'Photo credit: $photographerCredit')
                                  : (widget.isAr ? 'عقار موثوق' : 'Mawthuq'),
                              isAr: widget.isAr,
                            ),
                          ),
                          if (!showTour)
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: showVideo ? _togglePause : null,
                              ),
                            ),
                          if (showVideo)
                            Positioned.fill(
                              child: Center(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: _togglePause,
                                  child: SizedBox(
                                    width: 120,
                                    height: 120,
                                    child: _paused
                                        ? Icon(
                                            appGlyph(Icons.play_arrow_rounded),
                                            color: Colors.white70,
                                            size: 72,
                                          )
                                        : const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            ),
                          if (slides.length > 1 && slideAt == 0)
                            Positioned(
                              top: pad.top + 108,
                              left: 24,
                              right: 24,
                              child: IgnorePointer(
                                child: Text(
                                  widget.isAr
                                      ? 'اسحب يميناً أو يساراً للصورة أو الفيديو أو الجولة'
                                      : 'Swipe left or right for photos, video, or the tour',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    shadows: [
                                      Shadow(
                                          blurRadius: 8, color: Colors.black54),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          PositionedDirectional(
                            start: 16,
                            end: 78,
                            bottom: 18 + pad.bottom,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (imgs.isNotEmpty ||
                                    video != null ||
                                    tour != null ||
                                    inAppTour != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (imgs.isNotEmpty)
                                          _mediaChip(
                                            widget.isAr ? 'صور' : 'Photos',
                                            slide?.kind == _ShortKind.photo,
                                            () => _jumpSlide(item.id, slides,
                                                _ShortKind.photo),
                                          ),
                                        if (video != null)
                                          _mediaChip(
                                            widget.isAr ? 'فيديو' : 'Video',
                                            showVideo,
                                            () => _jumpSlide(item.id, slides,
                                                _ShortKind.video),
                                          ),
                                        if (tour != null || inAppTour != null)
                                          _mediaChip(
                                            widget.isAr
                                                ? 'جولة 360'
                                                : '360 tour',
                                            showTour,
                                            () => _jumpSlide(item.id, slides,
                                                _ShortKind.tour),
                                          ),
                                      ],
                                    ),
                                  ),
                                Builder(builder: (context) {
                                  final publisher = _publisherFor(item);
                                  final name = (publisher['name'] ?? '').trim();
                                  final avatar =
                                      (publisher['avatar'] ?? '').trim();
                                  if (name.isEmpty && avatar.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: GestureDetector(
                                      onTap: () =>
                                          unawaited(_showPublisherProfile(
                                        item,
                                        publisher,
                                      )),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (avatar.isNotEmpty)
                                            ClipOval(
                                              child: CachedNetworkImage(
                                                imageUrl: avatar,
                                                width: 38,
                                                height: 38,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, __, ___) =>
                                                    const ColoredBox(
                                                  color: Colors.white24,
                                                  child: Icon(
                                                    Icons.person,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (avatar.isNotEmpty &&
                                              name.isNotEmpty)
                                            const SizedBox(width: 8),
                                          if (name.isNotEmpty)
                                            Flexible(
                                              child: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 14,
                                                  shadows: [
                                                    Shadow(
                                                      blurRadius: 8,
                                                      color: Colors.black54,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                                Text(
                                  _title(item),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: layout.titleSize,
                                    height: 1.25,
                                    shadows: const [
                                      Shadow(
                                        blurRadius: 8,
                                        color: Colors.black54,
                                      ),
                                    ],
                                  ),
                                ),
                                if (amount != null) ...[
                                  const SizedBox(height: 8),
                                  AppMoneyLine(
                                    amount: amount,
                                    currencyCode: _priceCurrency(item),
                                    isAr: widget.isAr,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 20,
                                      shadows: [
                                        Shadow(
                                          blurRadius: 8,
                                          color: Colors.black54,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          PositionedDirectional(
                            end: 4,
                            top: pad.top + 56,
                            bottom: 12 + pad.bottom,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _roundAction(
                                    icon: appGlyph(Icons.open_in_new_rounded),
                                    label: widget.isAr ? 'تفاصيل' : 'Open',
                                    pad: layout.actionPad,
                                    iconSize: layout.actionIcon,
                                    onTap: () => unawaited(_openItem(item)),
                                    allowGuest: true,
                                  ),
                                  SizedBox(height: layout.gap),
                                  if (item.property != null) ...[
                                    _roundAction(
                                      icon: fav
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      color: fav
                                          ? const Color(0xFFFF2D55)
                                          : Colors.white,
                                      label: widget.isAr ? 'إعجاب' : 'Like',
                                      pad: layout.actionPad,
                                      iconSize: layout.actionIcon,
                                      onTap: () {
                                        if (widget.isGuest) {
                                          widget.onRequireLogin?.call();
                                          return;
                                        }
                                        final id = item.property!.id;
                                        setState(() {
                                          if (_favs.contains(id)) {
                                            _favs.remove(id);
                                          } else {
                                            _favs.add(id);
                                          }
                                        });
                                        widget.onToggleFavorite?.call(id);
                                      },
                                    ),
                                    SizedBox(height: layout.gap),
                                  ],
                                  _roundAction(
                                    icon: Icons.mode_comment_outlined,
                                    label: widget.isAr ? 'تعليق' : 'Comment',
                                    count: comments > 0 ? comments : null,
                                    pad: layout.actionPad,
                                    iconSize: layout.actionIcon,
                                    onTap: () => unawaited(_openComments(item)),
                                  ),
                                  SizedBox(height: layout.gap),
                                  _roundAction(
                                    icon: Icons.ios_share_rounded,
                                    label: widget.isAr ? 'مشاركة' : 'Share',
                                    pad: layout.actionPad,
                                    iconSize: layout.actionIcon,
                                    onTap: () {
                                      if (widget.isGuest) {
                                        widget.onRequireLogin?.call();
                                        return;
                                      }
                                      widget.onShare?.call(item);
                                    },
                                  ),
                                  if (!widget.mineIds.contains(item.id)) ...[
                                    SizedBox(height: layout.gap),
                                    _roundAction(
                                      icon: Icons.handshake_outlined,
                                      label: widget.isAr ? 'صفقة' : 'Deal',
                                      pad: layout.actionPad,
                                      iconSize: layout.actionIcon,
                                      onTap: () {
                                        if (widget.isGuest) {
                                          widget.onRequireLogin?.call();
                                          return;
                                        }
                                        unawaited(
                                          widget.onCompleteDeal?.call(item) ??
                                              Future<void>.value(),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(4, pad.top + 2, 4, 8),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (_hasNewer)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: TextButton.icon(
                                    onPressed: _jumpToNewest,
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.black,
                                      backgroundColor: Colors.white,
                                    ),
                                    icon:
                                        const Icon(Icons.arrow_upward_rounded),
                                    label: Text(
                                      widget.isAr ? 'جديد' : 'New',
                                    ),
                                  ),
                                ),
                              AppPageCloseButton(
                                isArabic: widget.isAr,
                                color: Colors.white,
                                tooltip: widget.isAr
                                    ? 'إيقاف الشورتز'
                                    : 'Close Shorts',
                                onPressed: _stopShortsAndPop,
                              ),
                              const Spacer(),
                              Material(
                                color: Colors.black45,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  tooltip: widget.isAr ? 'خيارات' : 'Options',
                                  onPressed: () => unawaited(_showOptionsSheet(
                                      items[
                                          _index.clamp(0, items.length - 1)])),
                                  icon: Icon(
                                    appGlyph(Icons.more_horiz_rounded),
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              children: [
                                _filterChip(
                                  widget.isAr ? 'الكل' : 'All',
                                  _scope == 'all',
                                  () => _setFilter(() => _scope = 'all'),
                                ),
                                if (widget.mineIds.isNotEmpty)
                                  _filterChip(
                                    widget.isAr ? 'خاصتي' : 'Mine',
                                    _scope == 'mine',
                                    () => _setFilter(() => _scope =
                                        _scope == 'mine' ? 'all' : 'mine'),
                                  ),
                                _filterChip(
                                  widget.isAr ? 'إعلانات' : 'Listings',
                                  _scope == 'listings',
                                  () => _setFilter(() => _scope =
                                      _scope == 'listings' ? 'all' : 'listings'),
                                ),
                                _filterChip(
                                  widget.isAr ? 'طلبات' : 'Requests',
                                  _scope == 'requests',
                                  () => _setFilter(() => _scope =
                                      _scope == 'requests' ? 'all' : 'requests'),
                                ),
                                _filterChip(
                                  widget.isAr ? 'بيع' : 'Sale',
                                  _purpose == 'sale',
                                  () => _setFilter(() {
                                    _purpose =
                                        _purpose == 'sale' ? 'all' : 'sale';
                                  }),
                                ),
                                _filterChip(
                                  widget.isAr ? 'إيجار' : 'Rent',
                                  _purpose == 'rent',
                                  () => _setFilter(() {
                                    _purpose =
                                        _purpose == 'rent' ? 'all' : 'rent';
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: Material(
        color: selected ? Colors.white : Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: selected ? Colors.black : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mediaChip(String label, bool on, VoidCallback tap) {
    return Material(
      color: on ? Colors.white : Colors.black54,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 11,
              color: on ? Colors.black : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = Colors.white,
    int? count,
    double pad = 10,
    double iconSize = 24,
    bool allowGuest = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: Colors.black45,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  if (!allowGuest && _requireLoginIfGuest()) return;
                  onTap();
                },
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: icon == Icons.handshake ||
                          icon == Icons.handshake_outlined
                      ? DealClaspIcon(size: iconSize, color: color)
                      : Icon(icon, color: color, size: iconSize),
                ),
              ),
            ),
            if (count != null && count > 0)
              Positioned(
                top: -4,
                right: -6,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7EE0D6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 11,
            shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
          ),
        ),
      ],
    );
  }
}

class _ShortsCommentsSheet extends StatefulWidget {
  const _ShortsCommentsSheet({
    required this.item,
    required this.isAr,
  });

  final HomeShortsItem item;
  final bool isAr;

  @override
  State<_ShortsCommentsSheet> createState() => _ShortsCommentsSheetState();
}

class _ShortsCommentsSheetState extends State<_ShortsCommentsSheet> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  List<ShortsFeedComment> _rows = const [];
  bool _loading = true;
  int _added = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        AppSoftKeyboardEnsureVisible.scheduleEnsureVisible();
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await ShortsFeedCommentsService.load(
      isProperty: widget.item.isProperty,
      id: widget.item.id,
    );
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  Future<void> _send([String? canned]) async {
    final body = (canned ?? _ctrl.text).trim();
    if (body.isEmpty) return;
    final added = await ShortsFeedCommentsService.add(
      isProperty: widget.item.isProperty,
      id: widget.item.id,
      body: body,
    );
    if (!mounted) return;
    if (added == null) return;
    _ctrl.clear();
    setState(() {
      _rows = [added, ..._rows];
      _added += 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kbOpen = AppKeyboardInset.isOpen(context);
    final pad = MediaQuery.paddingOf(context);
    final rent = widget.item.property != null
        ? PropertyListingDisplay.purposeFilterKey(widget.item.property!) ==
            'rent'
        : ((widget.item.request?.purpose ?? '')
                .toLowerCase()
                .contains('rent') ||
            (widget.item.request?.purpose ?? '').contains('إيجار'));
    final canned = ShortsCannedComments.forItem(
      isAr: widget.isAr,
      isProperty: widget.item.isProperty,
      isRent: rent,
    );
    return SizedBox.expand(
      child: Padding(
        padding: EdgeInsets.only(
          top: pad.top,
          bottom: kbOpen ? 0 : pad.bottom,
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.shortsCommentsTitle ??
                          (widget.isAr ? 'التعليقات' : 'Comments'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  AppPageCloseButton(
                    color: Colors.white70,
                    onPressed: () => Navigator.pop(context, _added),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white70),
                    )
                  : _rows.isEmpty
                      ? Center(
                          child: Text(
                            l10n?.shortsCommentEmpty ??
                                (widget.isAr
                                    ? 'لا تعليقات بعد'
                                    : 'No comments yet'),
                            style: const TextStyle(color: Colors.white70),
                          ),
                        )
                      : ListView.builder(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.manual,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          itemCount: _rows.length,
                          itemBuilder: (_, i) {
                            final c = _rows[i];
                            final name = c.authorLabel.trim().isNotEmpty
                                ? c.authorLabel.trim()
                                : (l10n?.shortsCommenterFallback ??
                                    (widget.isAr
                                        ? 'شريك مهتم'
                                        : 'Interested partner'));
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF7EE0D6),
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      if (c.mine) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white12,
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            l10n?.shortsCommenterMyDeal ??
                                                (widget.isAr
                                                    ? 'صفقتي'
                                                    : 'My deal'),
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    c.body,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: canned.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  return ActionChip(
                    label: Text(
                      canned[i],
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => unawaited(_send(canned[i])),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: AqarTextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      style: const TextStyle(color: Colors.white),
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: l10n?.shortsCommentHint ??
                            (widget.isAr ? 'اكتب تعليقاً' : 'Write a comment'),
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: Colors.white10,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                      onSubmitted: (_) => unawaited(_send()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => unawaited(_send()),
                    icon: Icon(appGlyph(Icons.send_rounded)),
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

/// يعرض الصورة كاملة داخل إطار الشاشة، بأعلى دقة تناسب كثافة البكسل.
class _ShortsFittedPhoto extends StatelessWidget {
  const _ShortsFittedPhoto({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = (size.width * dpr).round().clamp(1080, 2560);
    return ColoredBox(
      color: Colors.black,
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.contain,
        width: size.width,
        height: size.height,
        alignment: Alignment.center,
        filterQuality: FilterQuality.high,
        memCacheWidth: cacheW,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (_, __) => const ColoredBox(
          color: Colors.black87,
          child: Center(
            child: BrandingLogoImage(
              fit: BoxFit.contain,
              size: 72,
            ),
          ),
        ),
        errorWidget: (_, __, ___) => const ColoredBox(
          color: Colors.black87,
          child: Center(
            child: BrandingLogoImage(
              fit: BoxFit.contain,
              size: 72,
            ),
          ),
        ),
      ),
    );
  }
}
