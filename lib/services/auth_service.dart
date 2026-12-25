// lib/services/auth_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:device_info_plus/device_info_plus.dart';

import '../shared/core/app_flags.dart' show allowDevelopmentOtp;
import 'package:aqar_user/models.dart';
import 'package:aqar_user/core/auth/auth_challenge_service.dart';
import 'package:aqar_user/core/auth/login_security_db.dart';
import 'package:aqar_user/core/input/input_normalizers.dart';
import 'package:aqar_user/core/security/install_device_identity.dart';
import 'package:aqar_user/core/share/app_listing_links.dart';

class LoginResult {
  final bool ok;
  final String message;
  final bool locked;
  final AppUser? user;

  const LoginResult({
    required this.ok,
    required this.message,
    required this.locked,
    this.user,
  });
}

/// نتيجة طلب رمز التحقق داخل التطبيق.
class InAppOtpRequestResult {
  final String? error;
  final DateTime? expiresAt;
  final String? username;
  final String? challengeId;
  final String? devCode;

  const InAppOtpRequestResult({
    this.error,
    this.expiresAt,
    this.username,
    this.challengeId,
    this.devCode,
  });

  bool get ok => error == null;
}

class AuthService {
  static SupabaseClient get _sb => Supabase.instance.client;

  /* ============================================================
   * Helpers
   * ============================================================ */

  /// تحويل الأرقام العربية/الفارسية إلى 0-9
  static String normalizeNumbers(String input) => normalizeAsciiDigits(input);

  static bool _isValidLoginKey(String v) {
    final s = digitsOnly(normalizeAsciiDigits(v.trim()));
    return isTenDigitLoginKey(s);
  }

  /// مفتاح موحّد لاستدعاءات الأمان/OTP (يطابق users_profiles.username عند الحاجة).
  static Future<String> securityUsernameForDeviceFlow(String rawInput) async {
    final u = digitsOnly(normalizeAsciiDigits(rawInput.trim()));
    if (!isTenDigitLoginKey(u)) return u;
    try {
      final res = await _sb.rpc(
        'get_security_username_for_login',
        params: {'p_digits': u},
      );
      final s = res?.toString().trim() ?? '';
      if (isTenDigitLoginKey(s)) return s;
    } catch (_) {}
    return u;
  }

  /// ✅ يعمل على Web بدون dart:io
  /// بصمة الجهاز لاستدعاءات الأمان / تسجيل الجهاز (نفس المنطق الداخلي).
  static Future<String> deviceFingerprint() async {
    return _deviceFingerprint();
  }

  static Future<String> _deviceFingerprint() async {
    // مصدر واحد مستقر لكل الحسابات على نفس التثبيت/المتصفح.
    // سابقاً كان User-Agent يتغيّر فيُحسب الجهاز الواحد أجهزة متعددة بالخطأ.
    return InstallDeviceIdentity.key();
  }

  /// تسمية منصة/طراز للعرض وتخزينها مع الجهاز الموثوق.
  static Future<String> devicePlatformModelLabel() async {
    final info = DeviceInfoPlugin();
    try {
      if (kIsWeb) {
        final w = await info.webBrowserInfo;
        final ua = (w.userAgent ?? '').toLowerCase();
        var os = 'Web';
        if (ua.contains('windows')) {
          os = 'Windows';
        } else if (ua.contains('android')) {
          os = 'Android';
        } else if (ua.contains('iphone') || ua.contains('ipad')) {
          os = 'iOS';
        } else if (ua.contains('mac os') || ua.contains('macintosh')) {
          os = 'macOS';
        } else if (ua.contains('linux')) {
          os = 'Linux';
        }
        final browser = w.browserName.name;
        return '$browser · $os';
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final a = await info.androidInfo;
          return 'android:${a.brand} ${a.model}';
        case TargetPlatform.iOS:
          final i = await info.iosInfo;
          return 'ios:${i.model}';
        case TargetPlatform.windows:
          final w = await info.windowsInfo;
          return 'windows:${w.computerName}';
        case TargetPlatform.macOS:
          final m = await info.macOsInfo;
          return 'macos:${m.model}';
        case TargetPlatform.linux:
          final l = await info.linuxInfo;
          return 'linux:${l.name}';
        default:
          break;
      }
    } catch (_) {}
    return defaultTargetPlatform.name;
  }

  static Future<void> _logSecurity({
    required String username,
    required String action,
    required bool success,
    String? details,
  }) async {
    final u = username.trim().isEmpty ? 'guest' : username.trim();
    final d = (details ?? '').toString();

    // قبل تسجيل الدخول لا توجد جلسة — RPC المحمي يُرجع 401 ويُشوّش Network.
    if (_sb.auth.currentSession == null) {
      if (action == 'login_password_failed' && isTenDigitLoginKey(u)) {
        unawaited(
          LoginSecurityDb.recordFailedPasswordLogin(
            _sb,
            tenDigitUsername: u,
          ),
        );
      }
      return;
    }

    try {
      await _sb.rpc(
        'log_security_event',
        params: {
          'p_username': u,
          'p_action': action,
          'p_success': success,
          'p_details': d,
        },
      );
    } catch (_) {}
  }

  /* ============================================================
   * Account status
   * ============================================================ */

  /// RPC: get_status_by_username
  static Future<String?> getAccountStatus(String username) async {
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));
    if (!_isValidLoginKey(u)) return null;

    try {
      final res = await _sb.rpc(
        'get_login_account_status',
        params: {'p_digits': u},
      );
      final s = res?.toString().trim();
      if (s != null && s.isNotEmpty && s != 'null') return s;
    } catch (_) {}

    try {
      final res = await _sb.rpc(
        'get_status_by_username',
        params: {'p_username': u},
      );
      return res?.toString();
    } catch (_) {
      return null;
    }
  }

  static bool _isLockedStatus(String? status) {
    return status == 'locked' ||
        status == 'disabled' ||
        status == 'suspended' ||
        status == 'banned';
  }

  /* ============================================================
   * Email by username
   * ============================================================ */

  static Future<String?> getEmailByUsername(String username) async {
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));
    if (!_isValidLoginKey(u)) return null;

    try {
      final res = await _sb
          .rpc('get_login_email', params: {'p_digits': u})
          .timeout(const Duration(seconds: 8));
      final email = res?.toString().trim();
      if (email != null && email.isNotEmpty && email != 'null') return email;
    } catch (_) {}

    try {
      final res = await _sb
          .rpc('get_email_by_national_id', params: {'p_national_id': u})
          .timeout(const Duration(seconds: 8));
      final email = res?.toString().trim();
      if (email == null || email.isEmpty || email == 'null') return null;
      return email;
    } catch (_) {
      return null;
    }
  }

  /* ============================================================
   * OTP  (✅ UNIFIED: in-app)
   * ============================================================ */

  /// ✅ RPC: request_inapp_otp(p_username)
  /// تحقق من رمز OTP داخل التطبيق (نفس منطق [VerifyScreen]).
  static Future<bool> verifyInAppOtp({
    required String usernameDigits,
    required String code,
  }) async {
    final u = digitsOnly(normalizeAsciiDigits(usernameDigits.trim()));
    if (!_isValidLoginKey(u)) return false;
    final canonical = await securityUsernameForDeviceFlow(u);
    final digits = code.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return false;
    try {
      final v = await _sb.rpc(
        'verify_inapp_otp',
        params: {'p_username': canonical, 'p_code': digits},
      );
      return (v is bool) ? v : (v?.toString() == 'true');
    } catch (_) {
      return false;
    }
  }

  static DateTime? _parseOtpExpiry(dynamic res) {
    if (res is Map) {
      final raw = res['expiresAt'] ?? res['expires_at'];
      if (raw != null) return DateTime.tryParse(raw.toString());
    }
    return null;
  }

  static String? _parseOtpChallengeId(dynamic res) {
    if (res is Map) {
      final raw = (res['challenge_id'] ?? '').toString().trim();
      if (raw.isNotEmpty) return raw;
    }
    return null;
  }

  static String? _parseOtpDevCode(dynamic res) {
    if (!allowDevelopmentOtp) return null;
    if (res is Map) {
      final c = (res['dev_code'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      if (c.length >= 6) return c.substring(0, 6);
    }
    return null;
  }

  static String _mapOtpRequestError(Object e) {
    final raw = e.toString();
    final lower = raw.toLowerCase();
    if (lower.contains('not_authenticated')) return 'not_authenticated';
    if (lower.contains('username_not_current_user')) {
      return 'username_not_current_user';
    }
    if (lower.contains('rate') || lower.contains('too many')) {
      return 'rate_limited';
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return 'timeout';
    }
    return raw;
  }

  /// طلب رمز داخل التطبيق مع تاريخ الانتهاء ورمز الخطأ عند الفشل.
  static Future<InAppOtpRequestResult> requestOtpDetailed(
    String username,
  ) async {
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));
    if (!_isValidLoginKey(u)) {
      return const InAppOtpRequestResult(error: 'invalid_username');
    }

    final uid = _sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      return const InAppOtpRequestResult(error: 'not_authenticated');
    }

    final canonical = await securityUsernameForDeviceFlow(u);

    try {
      if (_sb.auth.currentUser?.id != uid) {
        return const InAppOtpRequestResult(error: 'not_authenticated');
      }
      final res = await _sb.rpc(
        'request_inapp_otp',
        params: {'p_username': canonical},
      );
      if (_sb.auth.currentUser?.id != uid) {
        return const InAppOtpRequestResult(error: 'not_authenticated');
      }
      if (res is Map && res['ok'] == false) {
        return InAppOtpRequestResult(error: res['error']?.toString() ?? 'otp_failed');
      }
      final challengeId = _parseOtpChallengeId(res);
      if (challengeId == null || challengeId.isEmpty) {
        return const InAppOtpRequestResult(error: 'missing_challenge');
      }
      await _logSecurity(
        username: canonical,
        action: 'otp_requested',
        success: true,
        details: '',
      );
      if (_sb.auth.currentUser?.id != uid) {
        return const InAppOtpRequestResult(error: 'not_authenticated');
      }
      final devCode = _parseOtpDevCode(res);
      await AuthChallengeService.persistPending(
        challengeId: challengeId,
        username: canonical,
      );
      return InAppOtpRequestResult(
        expiresAt: _parseOtpExpiry(res),
        username: canonical,
        challengeId: challengeId,
        devCode: devCode,
      );
    } catch (e) {
      final raw = e.toString();
      await _logSecurity(
        username: canonical,
        action: 'otp_requested',
        success: false,
        details: raw,
      );
      return InAppOtpRequestResult(
        error: _mapOtpRequestError(e),
        username: canonical,
      );
    }
  }

  /// Returns `null` if the OTP RPC succeeded; otherwise a machine-readable hint
  /// (`timeout`, `invalid_username`, or the raw exception message).
  static Future<String?> requestOtpWithMessage(String username) async {
    final res = await requestOtpDetailed(username);
    return res.error;
  }

  static Future<bool> requestOtp(String username) async {
    final err = await requestOtpWithMessage(username);
    return err == null;
  }

  /* ============================================================
   * Device trust
   * ============================================================ */

  static Future<bool> isDeviceKnown(String username) async {
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));
    if (!_isValidLoginKey(u)) return false;

    final canonical = await securityUsernameForDeviceFlow(u);
    final deviceId = await _deviceFingerprint();

    try {
      final res = await _sb.rpc(
        'is_device_known',
        params: {
          'p_username': canonical,
          'p_device_id': deviceId,
        },
      );
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> registerDevice(String username) async {
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));
    if (!_isValidLoginKey(u)) return;

    final canonical = await securityUsernameForDeviceFlow(u);
    final deviceId = await _deviceFingerprint();

    try {
      await _sb.rpc(
        'register_device',
        params: {
          'p_username': canonical,
          'p_device_id': deviceId,
        },
      );
      await _logSecurity(
        username: canonical,
        action: 'device_registered',
        success: true,
        details: '',
      );
    } catch (e) {
      await _logSecurity(
        username: canonical,
        action: 'device_registered',
        success: false,
        details: e.toString(),
      );
    }
  }

  /* ============================================================
   * Login (step 1 – before OTP)
   * ============================================================ */

  static Future<LoginResult> login({
    required String username,
    required String password,
    String lang = 'ar',
  }) async {
    final isAr = lang != 'en';
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));

    if (!_isValidLoginKey(u)) {
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr
            ? 'أدخل 10 أرقام: هوية/إقامة، رخصة فال، أو الرقم الوطني الموحّد (700…)'
            : 'Enter 10 digits: ID/Iqama, FAL license, or unified national no. (700…)',
      );
    }

    final status = await getAccountStatus(u);
    if (_isLockedStatus(status)) {
      await _logSecurity(
        username: u,
        action: 'login_blocked',
        success: false,
        details: 'status=$status',
      );
      return LoginResult(
        ok: false,
        locked: true,
        message: isAr
            ? 'الحساب مقفل، استخدم استعادة كلمة المرور'
            : 'Account is locked. Use password recovery.',
      );
    }

    final email = await getEmailByUsername(u);
    if (email == null) {
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr ? 'لا يوجد حساب مرتبط' : 'No account found',
      );
    }

    try {
      await _sb.auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (e) {
      await _logSecurity(
        username: u,
        action: 'login_password_failed',
        success: false,
        details: e.message,
      );
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr ? 'كلمة المرور غير صحيحة' : 'Wrong password',
      );
    }

    await _logSecurity(
      username: u,
      action: 'login_password_ok',
      success: true,
      details: '',
    );

    return const LoginResult(ok: true, locked: false, message: '');
  }

  /* ============================================================
   * Password recovery
   * ============================================================ */

  static String? passwordRecoveryRedirectUrl({bool isWeb = kIsWeb}) =>
      isWeb ? AppListingLinks.webOrigin : null;

  static Future<LoginResult> sendResetPasswordEmail({
    required String username,
    String lang = 'ar',
    String? redirectTo,
  }) async {
    final isAr = lang != 'en';
    final u = digitsOnly(normalizeAsciiDigits(username.trim()));

    if (!_isValidLoginKey(u)) {
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr
            ? 'المعرّف غير صالح (10 أرقام)'
            : 'Invalid identifier (10 digits)',
      );
    }

    final email = await getEmailByUsername(u);
    if (email == null) {
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr ? 'لا يوجد حساب' : 'No account found',
      );
    }

    try {
      await _sb.auth.resetPasswordForEmail(email, redirectTo: redirectTo);

      await _logSecurity(
        username: u,
        action: 'password_recovery_sent',
        success: true,
        details: '',
      );

      return LoginResult(
        ok: true,
        locked: false,
        message: isAr
            ? 'تم إرسال رابط استعادة كلمة المرور'
            : 'Recovery email sent',
      );
    } catch (e) {
      await _logSecurity(
        username: u,
        action: 'password_recovery_failed',
        success: false,
        details: e.toString(),
      );
      return LoginResult(
        ok: false,
        locked: false,
        message: isAr ? 'فشل الإرسال' : 'Failed to send email',
      );
    }
  }
}
