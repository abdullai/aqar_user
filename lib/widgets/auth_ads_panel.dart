import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/branding/app_branding.dart';
import '../models/ad_item.dart';
import '../services/ads_service.dart';

class AuthAdsPanel extends StatefulWidget {
  const AuthAdsPanel({super.key, required this.isAr});

  final bool isAr;

  @override
  State<AuthAdsPanel> createState() => _AuthAdsPanelState();
}

class _AuthAdsPanelState extends State<AuthAdsPanel> {
  static const _refreshInterval = Duration(minutes: 5);
  static const _rotationInterval = Duration(seconds: 12);

  List<AdItem> _ads = const [];
  Object? _loadError;
  bool _loading = true;
  bool _requestPending = false;
  bool _refreshQueued = false;
  Timer? _refreshTimer;
  Timer? _rotationTimer;
  int _adIndex = 0;
  RealtimeChannel? _adsChannel;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAds());
    _subscribeToAdChanges();
    _refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => unawaited(_loadAds(quiet: true)),
    );
    _rotationTimer = Timer.periodic(_rotationInterval, (_) {
      if (mounted && _ads.length > 1) {
        setState(() => _adIndex = (_adIndex + 1) % _ads.length);
      }
    });
  }

  @override
  void didUpdateWidget(covariant AuthAdsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isAr != widget.isAr) {
      unawaited(_loadAds());
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _rotationTimer?.cancel();
    _adsChannel?.unsubscribe();
    _adsChannel = null;
    super.dispose();
  }

  void _subscribeToAdChanges() {
    try {
      final channel = Supabase.instance.client.channel(
        'auth_login_ads_${identityHashCode(this)}',
      );
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'ads',
        callback: (_) => unawaited(_loadAds(quiet: true)),
      );
      channel.subscribe();
      _adsChannel = channel;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'auth ads panel',
          context: ErrorDescription('while subscribing to platform ad changes'),
        ),
      );
    }
  }

  void _moveAd(int offset) {
    if (_ads.length < 2) return;
    setState(() => _adIndex = (_adIndex + offset) % _ads.length);
  }

  Future<void> _loadAds({bool quiet = false}) async {
    if (_requestPending) {
      _refreshQueued = true;
      return;
    }
    _requestPending = true;

    if (!quiet && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }

    try {
      final ads = await AdsService.loadLoginAds(
        lang: widget.isAr ? 'ar' : 'en',
      );
      if (!mounted) return;
      setState(() {
        _ads = ads.where((ad) => ad.enabled).toList(growable: false);
        if (_adIndex >= _ads.length) _adIndex = 0;
        _loadError = null;
        _loading = false;
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'auth ads panel',
          context: ErrorDescription('while loading platform login ads'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } finally {
      _requestPending = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        unawaited(_loadAds(quiet: true));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ads.isEmpty ? null : _ads[_adIndex];
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF082F36),
            Color(0xFF0F766E),
            Color(0xFF073B38),
          ],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            top: -110,
            right: -90,
            child: _glow(250, const Color(0xFF8DE4D2)),
          ),
          Positioned(
            bottom: -130,
            left: -100,
            child: _glow(300, const Color(0xFFFFD98A)),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < 700;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 22 : 38,
                      vertical: compact ? 20 : 32,
                    ),
                    child: Directionality(
                      textDirection:
                          widget.isAr ? TextDirection.rtl : TextDirection.ltr,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _brandHeader(),
                          SizedBox(height: compact ? 24 : 38),
                          Text(
                            widget.isAr
                                ? 'بوابتك إلى تجربة عقارية أوضح'
                                : 'A clearer way to move in real estate',
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: compact ? 28 : 36,
                              height: 1.18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.isAr
                                ? 'مساحة واحدة تجمع العروض والخدمات العقارية الموثوقة.'
                                : 'One place for trusted property listings and services.',
                            textAlign: TextAlign.start,
                            style: const TextStyle(
                              color: Color(0xFFD4E7E4),
                              fontSize: 15,
                              height: 1.65,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: compact ? 20 : 28),
                          _adCard(ad, compact: compact),
                          const SizedBox(height: 16),
                          _welcomeGift(),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandHeader() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: const Icon(
            Icons.apartment_rounded,
            color: Color(0xFFFFD98A),
            size: 23,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            widget.isAr ? AppBranding.shortNameAr : AppBranding.shortNameEn,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_rounded,
                  size: 15, color: Color(0xFFFFD98A)),
              const SizedBox(width: 6),
              Text(
                widget.isAr ? 'تجربة موثوقة' : 'A trusted experience',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _adCard(AdItem? ad, {required bool compact}) {
    final title = ad == null
        ? (widget.isAr ? 'آخر مستجدات المنصة' : 'From the platform')
        : (widget.isAr ? ad.titleAr : ad.titleEn);
    final subtitle = ad == null
        ? (widget.isAr
            ? 'ستظهر هنا الحملات والمزايا التي تنشرها إدارة المنصة.'
            : 'Platform campaigns and updates will appear here.')
        : (widget.isAr ? ad.subtitleAr : ad.subtitleEn);
    final imageUrl = ad?.imageUrl?.trim() ?? '';
    final imageUri = Uri.tryParse(imageUrl);
    final hasImage = imageUri != null &&
        (imageUri.scheme == 'https' || imageUri.scheme == 'http') &&
        imageUri.host.isNotEmpty;
    final linkUri = Uri.tryParse(ad?.linkUrl?.trim() ?? '');
    final mediaUri = Uri.tryParse(ad?.mediaUrl?.trim() ?? '');
    final socialUri = Uri.tryParse(ad?.socialUrl?.trim() ?? '');

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: compact ? 165 : 205,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasImage)
                  CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    imageBuilder: (context, provider) => Semantics(
                      label: widget.isAr ? ad?.mediaAltAr : ad?.mediaAltEn,
                      image: true,
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                        image:
                            DecorationImage(image: provider, fit: BoxFit.cover),
                      )),
                    ),
                    errorWidget: (_, __, ___) => _adArtwork(),
                  )
                else
                  _adArtwork(),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x99051D1C)],
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: 14,
                  start: 14,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xE60B3C37),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.campaign_rounded,
                            size: 15, color: Color(0xFFFFD98A)),
                        const SizedBox(width: 6),
                        Text(
                          widget.isAr
                              ? 'من إدارة المنصة'
                              : 'Platform announcement',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_loading && ad == null)
                  const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title.trim().isEmpty ? ' ' : title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF102522),
                    fontSize: 19,
                    height: 1.25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (subtitle.trim().isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    subtitle,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF526460),
                      fontSize: 13,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (linkUri != null &&
                    (linkUri.scheme == 'https' || linkUri.scheme == 'http') &&
                    linkUri.host.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      onPressed: () => unawaited(_openAd(linkUri)),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: Text(widget.isAr ? 'اكتشف المزيد' : 'Learn more'),
                    ),
                  ),
                ],
                if (mediaUri != null &&
                    (ad?.mediaKind == 'video' || ad?.mediaKind == 'pdf')) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(_openAd(mediaUri)),
                      icon: Icon(ad?.mediaKind == 'video'
                          ? Icons.play_circle_outline
                          : Icons.picture_as_pdf_outlined),
                      label: Text(ad?.mediaKind == 'video'
                          ? (widget.isAr ? 'فتح الفيديو' : 'Open video')
                          : (widget.isAr ? 'فتح الكتيب' : 'Open brochure')),
                    ),
                  ),
                ],
                if (socialUri != null &&
                    socialUri.scheme == 'https' &&
                    socialUri.host.isNotEmpty &&
                    socialUri.userInfo.isEmpty) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => unawaited(_openAd(socialUri)),
                      icon: const Icon(Icons.open_in_new),
                      label: Text(widget.isAr
                          ? 'المصدر الاجتماعي'
                          : 'Original social post'),
                    ),
                  ),
                ],
                if (_loadError != null && ad == null) ...[
                  const SizedBox(height: 9),
                  Text(
                    widget.isAr
                        ? 'تعذّر تحميل إعلانات المنصة. حاول التحديث.'
                        : 'Platform ads could not be loaded. Please retry.',
                    style: const TextStyle(
                      color: Color(0xFFB42318),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: _loading ? null : () => unawaited(_loadAds()),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(widget.isAr ? 'إعادة المحاولة' : 'Try again'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_ads.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: widget.isAr ? 'الإعلان السابق' : 'Previous ad',
                    onPressed: () => _moveAd(-1),
                    icon: Icon(
                        widget.isAr ? Icons.chevron_right : Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: widget.isAr ? 'الإعلان التالي' : 'Next ad',
                    onPressed: () => _moveAd(1),
                    icon: Icon(
                        widget.isAr ? Icons.chevron_left : Icons.chevron_right),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openAd(Uri uri) async {
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Could not open platform ad link');
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'auth ads panel',
          context: ErrorDescription('while opening a platform ad link'),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            widget.isAr
                ? 'تعذّر فتح الإعلان. حاول مرة أخرى.'
                : 'Could not open this ad. Please try again.',
          ),
        ),
      );
    }
  }

  Widget _adArtwork() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF155E57), Color(0xFF0A3936)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: -40,
            right: -25,
            child: Icon(Icons.circle, size: 170, color: Color(0x18FFFFFF)),
          ),
          Icon(
            Icons.location_city_rounded,
            size: 76,
            color: Color(0xFFFFD98A),
          ),
        ],
      ),
    );
  }

  Widget _welcomeGift() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFFD98A).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.redeem_rounded,
              color: Color(0xFFFFD98A),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isAr ? 'هدية معرفية لك' : 'A useful tip for you',
                  style: const TextStyle(
                    color: Color(0xFFFFE6B0),
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.isAr
                      ? 'تحقّق من ترخيص الإعلان وتفاصيله قبل اتخاذ قرارك.'
                      : 'Check a listing’s licence and details before deciding.',
                  style: const TextStyle(
                    color: Color(0xFFE0EEEB),
                    fontSize: 12,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glow(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.08),
      ),
    );
  }
}
