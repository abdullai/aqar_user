// lib/services/ads_service.dart

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:aqar_user/models.dart';

class AdsService {
  static SupabaseClient get _sb => Supabase.instance.client;
  static final _signedMediaUrls = <String, _SignedMediaUrl>{};

  /// تعرض لوحة الدخول الجانبية على الشاشات المكتبية الواسعة.
  static bool shouldShowSideAds(double width) {
    return width >= 980;
  }

  // =========================================================
  // 1) LOAD ADS (Login / Home) - from DB with safe fallback
  // =========================================================

  /// تحميل الإعلانات القديمة وإعلانات المنصة المخصصة للتطبيق.
  /// إعلانات المنصة المخصصة للدخول لا تظهر في هذا الملخص.
  /// ملاحظة: القراءة لا تحتاج Session لأن عندك policy:
  /// (is_active=true and deleted_at is null)
  static Future<List<AdItem>> loadAds({
    String? lang,
    bool fallbackDemo = true,
    bool ignorePlatform = false,
  }) async {
    try {
      final list = await _fetchAds(
        lang: lang,
        ignorePlatform: ignorePlatform,
      );
      // إذا لا يوجد إعلانات في DB، ارجع Demo بدل شاشة فاضية (شاشة الدخول فقط)
      return list.isEmpty && fallbackDemo ? demoAds() : list;
    } catch (_) {
      // أي مشكلة (شبكة/صلاحيات/...) => fallback demo (شاشة الدخول فقط)
      return fallbackDemo ? demoAds() : const [];
    }
  }

  /// إعلان تسجيل الدخول الذي تديره لوحة المنصة؛ لا يُستبدل بإعلان تجريبي.
  static Future<List<AdItem>> loadLoginAds({String? lang}) {
    return _fetchAds(lang: lang, placement: 'login', platformOnly: true);
  }

  /// قائمة إدارة المنصة: كل المواضع، بغض النظر عن أعلام الويب والتطبيق.
  static Future<List<AdItem>> loadPlatformAds({String? lang}) {
    return _fetchAds(lang: lang, ignorePlatform: true, platformOnly: true);
  }

  static Future<List<AdItem>> _fetchAds({
    String? lang,
    String? placement,
    bool ignorePlatform = false,
    bool platformOnly = false,
  }) async {
    final isAr = (lang ?? 'ar').toLowerCase().startsWith('ar');
    const isWeb = kIsWeb;

    var query = _sb
        .from('ads')
        .select(
          'id,title,image_url,link_url,show_on_web,show_on_app,is_active,deleted_at,'
          'title_ar,title_en,subtitle_ar,subtitle_en,created_at,'
          'edit_count,max_edits,created_by,video_url,placement'
          '${platformOnly ? ',platform_ad_publications!inner(ad_id)' : ',platform_ad_publications(ad_id)'}',
        )
        .eq('is_active', true)
        .filter('deleted_at', 'is', 'null');
    if (!ignorePlatform) {
      query = query.eq(isWeb ? 'show_on_web' : 'show_on_app', true);
    }
    if (placement != null) {
      query = query.eq('placement', placement);
    }
    if (!platformOnly) {
      // Older user ads default to "login", so only restrict registered
      // platform publications; do this before ordering and limiting the feed.
      query = query.or('platform_ad_publications.is.null,placement.eq.in_app');
    }
    final rows = await query.order('created_at', ascending: false).limit(50);

    final ids = (rows as List).map((r) => r['id']).whereType<String>().toList();
    final mediaByAd = <String, Map<String, dynamic>>{};
    final signedMediaUrls = <String, String>{};
    if (ids.isNotEmpty) {
      final mediaRows =
          await _sb.from('platform_ad_media').select().inFilter('ad_id', ids);
      for (final row in mediaRows) {
        mediaByAd[row['ad_id'].toString()] = Map<String, dynamic>.from(row);
      }
      final paths = mediaByAd.values
          .map((media) => media['object_path']?.toString())
          .whereType<String>()
          .where((path) => path.isNotEmpty)
          .toSet();
      await Future.wait(paths.map((path) async {
        signedMediaUrls[path] = await _signedMediaUrl(path);
      }));
    }
    final list = <AdItem>[];
    for (final r in rows) {
      final m = Map<String, dynamic>.from(r as Map);
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty) continue;

      final titleAr = (m['title_ar'] ?? m['title'] ?? '').toString();
      final titleEn = (m['title_en'] ?? m['title'] ?? '').toString();
      final subAr = (m['subtitle_ar'] ?? '').toString();
      final subEn = (m['subtitle_en'] ?? '').toString();
      final imageUrl = (m['image_url'] ?? '').toString();
      final linkUrl = (m['link_url'] ?? '').toString();
      final videoUrl = (m['video_url'] ?? '').toString().trim();
      final media = mediaByAd[id];
      final path = media?['object_path'] as String?;
      final mediaUrl = path == null ? null : signedMediaUrls[path];

      list.add(
        AdItem(
          id: id,
          titleAr: titleAr.isEmpty ? (isAr ? 'إعلان' : 'Ad') : titleAr,
          titleEn: titleEn.isEmpty ? (isAr ? 'إعلان' : 'Ad') : titleEn,
          subtitleAr: subAr,
          subtitleEn: subEn,
          imageUrl: media?['kind'] == 'image'
              ? mediaUrl
              : (imageUrl.isEmpty ? null : imageUrl),
          linkUrl: linkUrl.isEmpty ? null : linkUrl,
          videoUrl: videoUrl.isEmpty ? null : videoUrl,
          mediaKind: media?['kind'] as String?,
          mediaPath: path,
          mediaUrl: mediaUrl,
          mediaAltAr: media?['alt_ar'] as String?,
          mediaAltEn: media?['alt_en'] as String?,
          socialUrl: media?['social_url'] as String?,
          placement: m['placement'] as String?,
          assetImage: '',
          enabled: true,
        ),
      );
    }
    return list;
  }

  static Future<String> _signedMediaUrl(String path) async {
    final now = DateTime.now();
    _signedMediaUrls.removeWhere((_, entry) => !entry.expiresAt.isAfter(now));
    final cached = _signedMediaUrls[path];
    if (cached != null &&
        cached.expiresAt.isAfter(now.add(const Duration(minutes: 5)))) {
      return cached.url;
    }
    final url =
        await _sb.storage.from('platform-ads').createSignedUrl(path, 15 * 60);
    _signedMediaUrls[path] =
        _SignedMediaUrl(url, now.add(const Duration(minutes: 15)));
    return url;
  }

  // =========================================================
  // 2) CREATOR ACTIONS (requires Session)
  //    insert + update with 3 edits max
  // =========================================================

  static bool get hasSession => _sb.auth.currentSession != null;

  static String? get currentUid => _sb.auth.currentUser?.id;

  /// إضافة إعلان من المستخدم (يتطلب تسجيل دخول).
  /// created_by سيتم ضبطه في Trigger تلقائيًا.
  static Future<Map<String, dynamic>> createAd({
    required String title,
    String? titleAr,
    String? titleEn,
    String? subtitleAr,
    String? subtitleEn,
    String? imageUrl,
    String? linkUrl,
    bool showOnWeb = false,
    bool showOnApp = true,
    bool isActive = true,
  }) async {
    if (!hasSession) {
      throw const AuthException('Not logged in');
    }

    final payload = <String, dynamic>{
      'title': title,
      'title_ar': titleAr,
      'title_en': titleEn,
      'subtitle_ar': subtitleAr,
      'subtitle_en': subtitleEn,
      'image_url': imageUrl,
      'link_url': linkUrl,
      'show_on_web': showOnWeb,
      'show_on_app': showOnApp,
      'is_active': isActive,
      // لا ترسل created_by/edit_count/max_edits/deleted_* (محمي)
    };

    final row = await _sb.from('ads').insert(payload).select().single();
    return Map<String, dynamic>.from(row);
  }

  /// تحديث إعلان (يتطلب تسجيل دخول) وسيحسب edit_count تلقائيًا في Trigger.
  /// إذا وصلت حد التعديل، Supabase سيعيد خطأ "Edit limit reached (3)."
  static Future<Map<String, dynamic>> updateAd({
    required String adId,
    String? title,
    String? titleAr,
    String? titleEn,
    String? subtitleAr,
    String? subtitleEn,
    String? imageUrl,
    String? linkUrl,
    bool? showOnWeb,
    bool? showOnApp,
    bool? isActive,
  }) async {
    if (!hasSession) {
      throw const AuthException('Not logged in');
    }

    final patch = <String, dynamic>{};
    if (title != null) patch['title'] = title;
    if (titleAr != null) patch['title_ar'] = titleAr;
    if (titleEn != null) patch['title_en'] = titleEn;
    if (subtitleAr != null) patch['subtitle_ar'] = subtitleAr;
    if (subtitleEn != null) patch['subtitle_en'] = subtitleEn;
    if (imageUrl != null) patch['image_url'] = imageUrl;
    if (linkUrl != null) patch['link_url'] = linkUrl;
    if (showOnWeb != null) patch['show_on_web'] = showOnWeb;
    if (showOnApp != null) patch['show_on_app'] = showOnApp;
    if (isActive != null) patch['is_active'] = isActive;

    if (patch.isEmpty) {
      final row = await _sb.from('ads').select().eq('id', adId).single();
      return Map<String, dynamic>.from(row);
    }

    final row =
        await _sb.from('ads').update(patch).eq('id', adId).select().single();
    return Map<String, dynamic>.from(row);
  }

  /// قائمة إعلانات المستخدم الحالي (لصفحة "إعلاناتي") + المتبقي
  static Future<List<Map<String, dynamic>>> loadMyAds() async {
    if (!hasSession) {
      throw const AuthException('Not logged in');
    }
    final uid = currentUid;
    if (uid == null) throw const AuthException('No user');

    final rows = await _sb
        .from('ads')
        .select(
          'id,title,title_ar,title_en,subtitle_ar,subtitle_en,'
          'image_url,link_url,show_on_web,show_on_app,is_active,created_at,'
          'edit_count,max_edits,created_by,deleted_at',
        )
        .eq('created_by', uid)
        .order('created_at', ascending: false);

    final out = <Map<String, dynamic>>[];
    for (final r in (rows as List)) {
      final m = Map<String, dynamic>.from(r as Map);
      final editCount = (m['edit_count'] ?? 0) as int;
      final maxEdits = (m['max_edits'] ?? 3) as int;
      out.add({
        ...m,
        'edits_remaining': (maxEdits - editCount),
      });
    }
    return out;
  }

  // =========================================================
  // 3) DELETE REQUESTS (user) - cannot delete ads directly
  // =========================================================

  static Future<Map<String, dynamic>> requestDelete({
    required String adId,
    required String reason,
  }) async {
    if (!hasSession) {
      throw const AuthException('Not logged in');
    }
    final uid = currentUid;
    if (uid == null) throw const AuthException('No user');

    final row = await _sb
        .from('ads_delete_requests')
        .insert({
          'ad_id': adId,
          'requester_id': uid,
          'reason': reason,
          // status default = pending
        })
        .select()
        .single();

    return Map<String, dynamic>.from(row);
  }

  static Future<List<Map<String, dynamic>>> loadMyDeleteRequests() async {
    if (!hasSession) {
      throw const AuthException('Not logged in');
    }
    final uid = currentUid;
    if (uid == null) throw const AuthException('No user');

    final rows = await _sb
        .from('ads_delete_requests')
        .select('id,ad_id,reason,status,admin_note,decided_at,created_at')
        .eq('requester_id', uid)
        .order('created_at', ascending: false);

    return (rows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  // =========================================================
  // 4) Demo fallback
  // =========================================================

  static List<AdItem> demoAds() {
    return [
      AdItem(
        id: 'mawthuq-demo-license',
        titleAr: 'رخصة فال ورصد رسمي',
        titleEn: 'FAL licence & registry alignment',
        subtitleAr:
            'عروض مرتبطة ببيانات مرخّصة تساعدك على اتخاذ قرار أوضح بثقة أكبر.',
        subtitleEn:
            'Listings tied to licensed data so you can decide with clearer confidence.',
        assetImage: '',
        imageUrl: null,
        linkUrl: null,
        enabled: true,
        isVerified: true,
      ),
      AdItem(
        id: 'mawthuq-demo-inbox',
        titleAr: 'تواصل داخل المنصة',
        titleEn: 'In-app conversations',
        subtitleAr:
            'دردش مع الوسيط أو الفريق دون تشتيت—كل السياق بقرب عقارك المختار.',
        subtitleEn:
            'Chat with brokers or your team in one place—context stays next to each listing.',
        assetImage: '',
        imageUrl: null,
        linkUrl: null,
        enabled: true,
      ),
      AdItem(
        id: 'mawthuq-demo-explore',
        titleAr: 'تصفّح العروض الموثقة',
        titleEn: 'Browse verified listings',
        subtitleAr:
            'تجربة عرض نظيفة تشبه التطبيق: بطاقات واضحة وشارات توضح حالة العرض.',
        subtitleEn:
            'A clean, app-like grid with cards and clear status cues at a glance.',
        assetImage: '',
        imageUrl: null,
        linkUrl: null,
        enabled: true,
        isVerified: true,
      ),
    ];
  }
}

class _SignedMediaUrl {
  const _SignedMediaUrl(this.url, this.expiresAt);

  final String url;
  final DateTime expiresAt;
}
