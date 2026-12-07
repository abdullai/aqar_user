import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/fal_license_verify_result.dart';

class _CachedFalLicenseResult {
  const _CachedFalLicenseResult({
    required this.result,
    required this.expiresAt,
  });

  final FalLicenseVerifyResult result;
  final DateTime expiresAt;
}

/// استدعاء Edge Function [verify_fal_license] للتحقق من رخصة فال/الإعلان.
/// التكامل الكامل مع واجهات الهيئة العامة للعقار يتطلب مفاتيح وعقوداً على الخادم
/// (الدالة تبقى نقطة التوسعة؛ لا تُرسل أسرار من التطبيق).
class FalLicenseService {
  static const _cacheDuration = Duration(seconds: 45);
  static final Map<String, _CachedFalLicenseResult> _cache = {};
  static final Map<String, Future<FalLicenseVerifyResult>> _inFlight = {};

  FalLicenseService(this._sb);

  final SupabaseClient _sb;

  Future<FalLicenseVerifyResult> verify(String rawLicenseNo) async {
    final licenseNo = rawLicenseNo.replaceAll(RegExp(r'\D'), '');
    if (licenseNo.length != 10) {
      return FalLicenseVerifyResult(
        valid: false,
        status: 'invalid_license_no',
        errorMessage: 'رقم الرخصة يجب أن يكون 10 أرقام.',
      );
    }

    final cached = _cache[licenseNo];
    if (cached != null && cached.expiresAt.isAfter(DateTime.now())) {
      return cached.result;
    }

    final pending = _inFlight[licenseNo];
    if (pending != null) return pending;

    final request = _request(licenseNo);
    _inFlight[licenseNo] = request;
    try {
      final result = await request;
      if (result.valid) {
        final now = DateTime.now();
        _cache.removeWhere((_, entry) => !entry.expiresAt.isAfter(now));
        if (_cache.length >= 64) _cache.remove(_cache.keys.first);
        _cache[licenseNo] = _CachedFalLicenseResult(
          result: result,
          expiresAt: now.add(_cacheDuration),
        );
      }
      return result;
    } finally {
      if (identical(_inFlight[licenseNo], request)) {
        _inFlight.remove(licenseNo);
      }
    }
  }

  Future<FalLicenseVerifyResult> _request(String licenseNo) async {
    try {
      final res = await _sb.functions.invoke(
        'verify_fal_license',
        body: {'license_no': licenseNo},
      );
      if (res.data is Map) {
        return FalLicenseVerifyResult.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
      }
      return FalLicenseVerifyResult(
        valid: false,
        status: 'bad_response',
        errorMessage: 'استجابة غير متوقعة من الخادم.',
      );
    } catch (_) {
      return FalLicenseVerifyResult(
        valid: false,
        status: 'network_error',
        errorMessage: 'تعذر الاتصال بخدمة التحقق.',
      );
    }
  }
}
