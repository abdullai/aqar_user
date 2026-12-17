// lib/services/fast_login_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ✅ Biometrics (يتطلب إضافة local_auth في pubspec.yaml إذا لم يكن موجوداً)
import 'package:local_auth/local_auth.dart';

import '../core/security/install_device_identity.dart';
import '../core/session/runtime_unlock_store_stub.dart'
    if (dart.library.html) '../core/session/runtime_unlock_store_web.dart';

class FastLoginService {
  FastLoginService._();

  /// ✅ لتوافق GateScreen الذي يستخدم FastLoginService.instance
  static final FastLoginService instance = FastLoginService._();

  /// بعد نجاح PIN/بصمة: يمنع إعادة فتح القفل فوراً عند `Navigator` إلى `/`.
  /// يُصفَّر عند فتح [FastLoginScreen] أو قفل من الخمول/الخلفية.
  static bool _unlockedThisRuntimeSession = false;

  static bool get hasUnlockedThisRuntimeSession => _unlockedThisRuntimeSession;

  static void markRuntimeUnlocked() {
    _unlockedThisRuntimeSession = true;
    unawaited(writeRuntimeUnlockFlag(true));
  }

  static void clearRuntimeUnlock() {
    _unlockedThisRuntimeSession = false;
    unawaited(writeRuntimeUnlockFlag(false));
  }

  /// بعد إعادة تحميل التبويب نفسه تبقى الجلسة مفتوحة.
  /// تبويب جديد أو خروج أو انتهاء مهلة لا يملك هذا العلم.
  static Future<void> hydrateRuntimeUnlock() async {
    if (_unlockedThisRuntimeSession) return;
    if (await readRuntimeUnlockFlag()) {
      _unlockedThisRuntimeSession = true;
    }
  }

  static void _keepLiveSessionUnlocked() {
    try {
      if (Supabase.instance.client.auth.currentSession != null) {
        markRuntimeUnlocked();
      }
    } catch (_) {}
  }

  // -----------------------------
  // Keys
  // -----------------------------
  static const _kPinEnabled = 'fast_pin_enabled';
  static const _kPinHash = 'fast_pin_hash';
  static const _kBioEnabled = 'fast_bio_enabled';
  static const _kBioFaceEnabled = 'fast_bio_face_enabled';
  static const _kBioFingerprintEnabled = 'fast_bio_fingerprint_enabled';
  static const _kBioPrefsMigrated = 'fast_bio_prefs_migrated_v2';

  /// ✅ حالة رسالة الاقتراح:
  /// - 'never' : المستخدم ضغط "لا" => لا تعرض مرة أخرى
  /// - 'later' : المستخدم ضغط "ذكرني لاحقاً" (لا تمنع العرض مستقبلاً)
  /// - 'done'  : تم تفعيل الدخول السريع (PIN أو بصمة) => لا داعي لعرض الرسالة
  /// - null    : لم تُعرض/لم يقرر بعد
  static const _kPromptState = 'fast_prompt_state';

  /// ✅ عداد تسجيل الدخول الناجح (نزيده عند دخول الداشبور بعد login)
  static const _kPromptLoginCount = 'fast_prompt_login_count';

  /// ✅ وقت آخر عرض للرسالة (اختياري)
  static const _kPromptLastShownAt = 'fast_prompt_last_shown_at';
  static const _kPromptLaterSignIn = 'fast_prompt_later_sign_in';

  static const _kCtxUid = 'fast_ctx_uid';
  static const _kCtxDisplayName = 'fast_ctx_display_name';
  static const _kCtxLang = 'fast_ctx_lang';

  // ✅ جديد لتوافق verify_screen.dart (usernameNationalId)
  static const _kCtxUsernameNationalId = 'fast_ctx_username_national_id';

  static const _kPinLength = 'fast_pin_length';
  static const _kPinHashSecure = 'fast_pin_hash_v1';
  static const _secure = FlutterSecureStorage();

  /// محاولات PIN الفاشلة + قفل مؤقت.
  static const _kPinFailCount = 'fast_pin_fail_count';
  static const _kPinLockUntilMs = 'fast_pin_lock_until_ms';
  static const int kPinMaxAttempts = 5;
  static const Duration kPinLockout = Duration(minutes: 2);
  static const int kQuickPinLength = 6;
  static const int _pinHashIterations = 120000;
  static const String _pinHashPrefix = 'pbkdf2_sha256';

  static bool isValidPin(String pinRaw) {
    final pin = normalizeDigits(pinRaw);
    return pin.length == kQuickPinLength && RegExp(r'^\d+$').hasMatch(pin);
  }

  /// لقطة استئناف الحساب بعد الخروج الكامل (كلمة المرور فقط — بدون أسرار القفل).
  static const _kResumeUid = 'fast_resume_uid';
  static const _kResumeDisplayName = 'fast_resume_display_name';
  static const _kResumeUsername = 'fast_resume_username';
  static const _kResumeAccountType = 'fast_resume_account_type';

  static String? _memResumeUid;
  static String? _memResumeDisplayName;
  static String? _memResumeUsername;
  static String? _memResumeAccountType;

  /// المستخدم اختار الدخول بكلمة المرور بدل البصمة/الرمز في هذه الجلسة.
  static const _kPreferPasswordSurface = 'login_prefer_password_surface';

  /// آخر مسار دخول ناجح: `/login` أو `/fastLogin`.
  static const _kLastAuthEntryRoute = 'last_auth_entry_route';
  static const _kLastLoginMethod = 'last_login_method';

  /// بعد قفل الخمول: لا تُحوِّل شاشة الدخول تلقائياً إلى الدخول السريع.
  static const _kForcePasswordLoginOnce =
      'inactivity_force_password_login_once';

  /// ربط طريقة الدخول بهذا التثبيت بعد أول دخول ناجح بكلمة المرور/OTP.
  static const _kTrustUid = 'login_trust_uid';
  static const _kTrustInstallId = 'login_trust_install_id';
  static const _kFirstPasswordDone = 'login_first_password_done';

  /// ختم دخول ببيانات اعتماد حقيقية (كلمة مرور / PIN / بصمة / OTP) — ليس استعادة جلسة.
  static const _kFreshCredentialAtMs = 'fresh_credential_login_at_ms';

  /// المستخدم أبقى قفل حساب سابق بعد دخوله بحساب مختلف على نفس الجهاز.
  static const _kRetainedForeignLock = 'fast_retained_foreign_lock';
  static const _kRetainedOwnerUid = 'fast_retained_owner_uid';
  static const _kRetainedRefreshSecure = 'fast_retained_refresh_v1';

  static String? _stagedRefresh;
  static String? _stagedOwnerUid;

  /// يطابق مفاتيح `main.dart` لمسار شاشة القفل عند فتح التطبيق.
  static const kPrefBootstrapFastEnabled = 'fast_login_enabled';
  static const kPrefBootstrapPinSet = 'fast_login_pin_set';

  static Future<void> _migratePinHashToSecure(SharedPreferences p) async {
    final legacy = p.getString(_kPinHash);
    if (legacy == null || legacy.isEmpty) return;
    try {
      await _secure.write(key: _kPinHashSecure, value: legacy);
      await p.remove(_kPinHash);
    } catch (_) {}
  }

  static Future<String?> _readPinHash(SharedPreferences p) async {
    await _migratePinHashToSecure(p);
    try {
      final secured = await _secure.read(key: _kPinHashSecure);
      if (secured != null && secured.isNotEmpty) return secured;
    } catch (_) {}
    return p.getString(_kPinHash);
  }

  static Future<void> _writePinHash(String hash) async {
    await _secure.write(key: _kPinHashSecure, value: hash);
    final p = await _prefs();
    await p.remove(_kPinHash);
  }

  static Future<void> _deletePinHash() async {
    try {
      await _secure.delete(key: _kPinHashSecure);
    } catch (_) {}
    final p = await _prefs();
    await p.remove(_kPinHash);
  }

  static Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  /// إخفاء رقم الهوية/الإقامة للعرض الآمن (يظهر آخر 4 أرقام فقط).
  static String maskNationalId(String? raw) {
    final d = normalizeDigits((raw ?? '').trim());
    if (d.isEmpty) return '';
    if (d.length <= 4) return '••••$d';
    final tail = d.substring(d.length - 4);
    return '${'•' * (d.length - 4)}$tail';
  }

  /// طول رمز PIN المحفوظ (للواجهة). الافتراضي 6 لتوافق الحسابات القديمة.
  static Future<int> storedPinLength() async {
    final p = await _prefs();
    return p.getInt(_kPinLength) ?? 6;
  }

  /// مزامنة أعلام البداية مع حالة القفل الفعلية (PIN/بصمة).
  static Future<void> syncBootstrapRoutePrefs() async {
    final p = await _prefs();
    final pin = await isPinEnabled();
    final bio = await hasAnyBiometricUnlockConfigured();
    final gate = pin || bio;
    await p.setBool(kPrefBootstrapFastEnabled, gate);
    await p.setBool(kPrefBootstrapPinSet, pin);
  }

  static Future<void> _ensureBioPrefsMigrated() async {
    final p = await _prefs();
    if (p.getBool(_kBioPrefsMigrated) == true) return;
    final oldBio = p.getBool(_kBioEnabled) ?? false;
    if (oldBio) {
      await p.setBool(_kBioFaceEnabled, true);
      await p.setBool(_kBioFingerprintEnabled, true);
    }
    await p.setBool(_kBioPrefsMigrated, true);
  }

  static Future<bool> deviceReportsFaceSensor() async {
    final t = await getAvailableBiometricTypes();
    return _typesHaveFace(t);
  }

  static Future<bool> deviceReportsFingerprintSensor() async {
    final t = await getAvailableBiometricTypes();
    return _typesHaveFingerprint(t);
  }

  static Future<List<BiometricType>> getAvailableBiometricTypes() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  static bool _typesHaveFace(Iterable<BiometricType> types) {
    for (final t in types) {
      if (t == BiometricType.face ||
          t == BiometricType.iris ||
          t == BiometricType.strong) {
        return true;
      }
    }
    return false;
  }

  static bool _typesHaveFingerprint(Iterable<BiometricType> types) {
    for (final t in types) {
      if (t == BiometricType.fingerprint ||
          t == BiometricType.weak ||
          t == BiometricType.strong) {
        return true;
      }
    }
    return false;
  }

  /// المستخدم فعّل خياراً بومترياً (واجهة الإعدادات).
  static Future<bool> isFaceLoginPreferred() async {
    await _ensureBioPrefsMigrated();
    final p = await _prefs();
    return p.getBool(_kBioFaceEnabled) ?? false;
  }

  static Future<bool> isFingerprintLoginPreferred() async {
    await _ensureBioPrefsMigrated();
    final p = await _prefs();
    return p.getBool(_kBioFingerprintEnabled) ?? false;
  }

  /// هل يمكن استخدام البصمة فعلياً على شاشة القفل (جهاز + خيارات المستخدم).
  static Future<bool> hasAnyBiometricUnlockConfigured() async {
    await _ensureBioPrefsMigrated();
    if (!await canCheckBiometrics()) return false;
    final types = await getAvailableBiometricTypes();
    if (types.isEmpty) return false;
    final p = await _prefs();
    final faceOn = p.getBool(_kBioFaceEnabled) ?? false;
    final fpOn = p.getBool(_kBioFingerprintEnabled) ?? false;
    final legacy = p.getBool(_kBioEnabled) ?? false;
    if (legacy && !faceOn && !fpOn) {
      return true;
    }
    if (faceOn && _typesHaveFace(types)) return true;
    if (fpOn && _typesHaveFingerprint(types)) return true;
    return false;
  }

  // -----------------------------
  // Helpers
  // -----------------------------
  static String normalizeDigits(String input) {
    final s = input.trim();
    if (s.isEmpty) return s;

    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';

    final buf = StringBuffer();
    for (final ch in s.runes) {
      final c = String.fromCharCode(ch);
      final ai = ar.indexOf(c);
      if (ai >= 0) {
        buf.write(ai);
        continue;
      }
      final fi = fa.indexOf(c);
      if (fi >= 0) {
        buf.write(fi);
        continue;
      }
      buf.write(c);
    }
    return buf.toString();
  }

  static String _legacyHashPin(String pin) {
    return sha256.convert(utf8.encode(pin)).toString();
  }

  static Future<List<int>> _derivePinKey(
    String pin,
    List<int> salt,
    int iterations,
  ) async {
    final hmac = Hmac(sha256, utf8.encode(pin));
    final initialBlock = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt)
      ..setRange(salt.length, salt.length + 4, const [0, 0, 0, 1]);
    var u = hmac.convert(initialBlock).bytes;
    final derived = Uint8List.fromList(u);

    for (var iteration = 1; iteration < iterations; iteration++) {
      u = hmac.convert(u).bytes;
      for (var i = 0; i < derived.length; i++) {
        derived[i] ^= u[i];
      }
      if (iteration % 2000 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    return derived;
  }

  static Future<String> _hashPin(String pin) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final digest = await _derivePinKey(pin, salt, _pinHashIterations);
    return '$_pinHashPrefix:$_pinHashIterations:'
        '${base64Url.encode(salt)}:${base64Url.encode(digest)}';
  }

  static Future<bool> _matchesPinHash(String pin, String stored) async {
    final parts = stored.split(':');
    if (parts.length == 4 && parts.first == _pinHashPrefix) {
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations < 50000 || iterations > 200000) {
        return false;
      }
      try {
        final salt = base64Url.decode(parts[2]);
        final expected = base64Url.decode(parts[3]);
        if (salt.length < 16 || expected.length != 32) return false;
        final actual = await _derivePinKey(pin, salt, iterations);
        return _constantTimeBytesEqual(actual, expected);
      } on FormatException {
        return false;
      }
    }
    return _constantTimeTextEqual(_legacyHashPin(pin), stored);
  }

  static bool _constantTimeBytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  static bool _constantTimeTextEqual(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  // -----------------------------
  // Prompt state
  // -----------------------------
  static Future<String?> promptState() async {
    final p = await _prefs();
    return p.getString(_kPromptState);
  }

  static Future<void> setPromptState(String state) async {
    final p = await _prefs();
    await p.setString(_kPromptState, state);
  }

  static Future<bool> isPromptNever() async {
    final st = await promptState();
    return st == 'never';
  }

  static Future<void> markPromptNever() async {
    await setPromptState('never');
  }

  static Future<void> markPromptLater() async {
    await setPromptState('later');
    final p = await _prefs();
    final at = Supabase.instance.client.auth.currentUser?.lastSignInAt ?? '';
    await p.setString(_kPromptLaterSignIn, at);
  }

  static Future<void> reopenOfferAfterDisable() async {
    final p = await _prefs();
    await p.remove(_kPromptState);
    await p.remove(_kPromptLastShownAt);
    await p.remove(_kPromptLaterSignIn);
  }

  static Future<void> markPromptDone() async {
    await setPromptState('done');
  }

  static Future<int> bumpPromptLoginCountAndGet() async {
    final p = await _prefs();
    final v = (p.getInt(_kPromptLoginCount) ?? 0) + 1;
    await p.setInt(_kPromptLoginCount, v);
    return v;
  }

  static Future<int> getPromptLoginCount() async {
    final p = await _prefs();
    return p.getInt(_kPromptLoginCount) ?? 0;
  }

  static Future<void> setPromptLastShownNow() async {
    final p = await _prefs();
    await p.setInt(_kPromptLastShownAt, DateTime.now().millisecondsSinceEpoch);
  }

  static Future<int?> getPromptLastShownAtMs() async {
    final p = await _prefs();
    return p.getInt(_kPromptLastShownAt);
  }

  /// عرض اقتراح الدخول السريع (بعد «ذكرني لاحقاً»): أول مرة أو بعد [hoursBetween] ساعة.
  static Future<bool> shouldShowScheduledReminder({
    int hoursBetween = 24,
  }) async {
    if (await isPromptNever()) return false;
    if (await hasAnyLockEnabled()) {
      await markPromptDone();
      return false;
    }
    final st = await promptState();
    if (st == 'done') return false;
    if (st == 'later') {
      final p = await _prefs();
      final stored = p.getString(_kPromptLaterSignIn) ?? '';
      final now =
          Supabase.instance.client.auth.currentUser?.lastSignInAt ?? '';
      return stored.isEmpty || (now.isNotEmpty && now != stored);
    }

    final last = await getPromptLastShownAtMs();
    if (last == null) return true;
    final elapsed = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(last),
    );
    return elapsed.inHours >= hoursBetween;
  }

  // -----------------------------
  // PIN
  // -----------------------------
  static Future<bool> isPinEnabled() async {
    final p = await _prefs();
    return p.getBool(_kPinEnabled) ?? false;
  }

  static Future<void> setPinEnabled(bool enabled) async {
    final p = await _prefs();
    if (!enabled) {
      await _deletePinHash();
      await p.remove(_kPinLength);
      await clearPinFailState();
      await reopenOfferAfterDisable();
    }
    await p.setBool(_kPinEnabled, enabled);
    if (enabled) {
      await _preferFastLoginForNextLock(p);
      _keepLiveSessionUnlocked();
    }
    await syncBootstrapRoutePrefs();
  }

  static Future<void> setPin(String pinRaw) async {
    final pin = normalizeDigits(pinRaw);
    if (!isValidPin(pin)) {
      throw Exception('PIN_MUST_BE_SIX_DIGITS');
    }
    await claimDeviceLockForSignedInUser();
    final p = await _prefs();
    await _writePinHash(await _hashPin(pin));
    await p.setInt(_kPinLength, pin.length);
    await p.setBool(_kPinEnabled, true);

    await markPromptDone();
    await _preferFastLoginForNextLock(p);
    _keepLiveSessionUnlocked();
    await syncBootstrapRoutePrefs();
  }

  static Future<void> _preferFastLoginForNextLock(
    SharedPreferences prefs,
  ) async {
    await prefs.setString(_kLastAuthEntryRoute, '/fastLogin');
    await prefs.setString(_kLastLoginMethod, 'pin');
    await prefs.remove(_kPreferPasswordSurface);
    await prefs.remove(_kForcePasswordLoginOnce);
  }

  static Future<bool> verifyPin(String pinRaw) async {
    if (await isPinTemporarilyLocked()) return false;
    final pin = normalizeDigits(pinRaw);
    final p = await _prefs();
    final hash = await _readPinHash(p);
    if (hash == null || hash.isEmpty) return false;
    final ok = await _matchesPinHash(pin, hash);
    if (ok) {
      await clearPinFailState();
      if (!hash.startsWith('$_pinHashPrefix:')) {
        await _writePinHash(await _hashPin(pin));
      }
      return true;
    }
    await registerPinFailure();
    return false;
  }

  static Future<bool> isPinTemporarilyLocked() async {
    final p = await _prefs();
    final until = p.getInt(_kPinLockUntilMs) ?? 0;
    if (until <= 0) return false;
    if (DateTime.now().millisecondsSinceEpoch >= until) {
      await p.remove(_kPinLockUntilMs);
      await p.setInt(_kPinFailCount, 0);
      return false;
    }
    return true;
  }

  static Future<int> pinLockRemainingSeconds() async {
    final p = await _prefs();
    final until = p.getInt(_kPinLockUntilMs) ?? 0;
    if (until <= 0) return 0;
    final sec = ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    return sec.clamp(0, kPinLockout.inSeconds);
  }

  static Future<void> registerPinFailure() async {
    final p = await _prefs();
    final n = (p.getInt(_kPinFailCount) ?? 0) + 1;
    await p.setInt(_kPinFailCount, n);
    if (n >= kPinMaxAttempts) {
      await p.setInt(
        _kPinLockUntilMs,
        DateTime.now().add(kPinLockout).millisecondsSinceEpoch,
      );
      await p.setInt(_kPinFailCount, 0);
    }
  }

  static Future<void> clearPinFailState() async {
    final p = await _prefs();
    await p.remove(_kPinFailCount);
    await p.remove(_kPinLockUntilMs);
  }

  static Future<int> pinFailCount() async {
    final p = await _prefs();
    return p.getInt(_kPinFailCount) ?? 0;
  }

  // -----------------------------
  // Biometrics
  // -----------------------------
  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<bool> canCheckBiometrics() async {
    if (kIsWeb) return false;
    try {
      final can = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      return can && supported;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isBiometricEnabled() async {
    if (kIsWeb) return false;
    await _ensureBioPrefsMigrated();
    final p = await _prefs();
    return (p.getBool(_kBioFaceEnabled) ?? false) ||
        (p.getBool(_kBioFingerprintEnabled) ?? false) ||
        (p.getBool(_kBioEnabled) ?? false);
  }

  static Future<void> setBiometricEnabled(bool enabled) async {
    if (kIsWeb) return;
    if (enabled) await claimDeviceLockForSignedInUser();
    final p = await _prefs();
    await p.setBool(_kBioEnabled, enabled);
    await p.setBool(_kBioFaceEnabled, enabled);
    await p.setBool(_kBioFingerprintEnabled, enabled);

    if (enabled) {
      await markPromptDone();
      await _preferFastLoginForNextLock(p);
      _keepLiveSessionUnlocked();
    }
    await syncBootstrapRoutePrefs();
  }

  static Future<void> setFaceLoginEnabled(bool enabled) async {
    if (kIsWeb) return;
    if (enabled) await claimDeviceLockForSignedInUser();
    await _ensureBioPrefsMigrated();
    final p = await _prefs();
    await p.setBool(_kBioFaceEnabled, enabled);
    if (enabled) {
      await markPromptDone();
      await p.setBool(_kBioEnabled, true);
      await _preferFastLoginForNextLock(p);
      _keepLiveSessionUnlocked();
    } else {
      final fp = p.getBool(_kBioFingerprintEnabled) ?? false;
      if (!fp) await p.setBool(_kBioEnabled, false);
    }
    await syncBootstrapRoutePrefs();
  }

  static Future<void> setFingerprintLoginEnabled(bool enabled) async {
    if (kIsWeb) return;
    if (enabled) await claimDeviceLockForSignedInUser();
    await _ensureBioPrefsMigrated();
    final p = await _prefs();
    await p.setBool(_kBioFingerprintEnabled, enabled);
    if (enabled) {
      await markPromptDone();
      await p.setBool(_kBioEnabled, true);
      await _preferFastLoginForNextLock(p);
      _keepLiveSessionUnlocked();
    } else {
      final face = p.getBool(_kBioFaceEnabled) ?? false;
      if (!face) await p.setBool(_kBioEnabled, false);
    }
    await syncBootstrapRoutePrefs();
  }

  static Future<bool> authenticateBiometric({required bool isAr}) async {
    if (kIsWeb) return false;
    try {
      if (!await hasAnyBiometricUnlockConfigured()) return false;
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;

      final pinFallback = await isPinEnabled();
      final faceOn = await isFaceLoginPreferred();
      final fpOn = await isFingerprintLoginPreferred();
      final reason = isAr
          ? (faceOn && !fpOn
              ? 'انظر إلى الجهاز لتأكيد الوجه وفتح التطبيق'
              : (!faceOn && fpOn
                  ? 'ضع إصبعك على مستشعر البصمة لفتح التطبيق'
                  : 'أكد هويتك بالبصمة أو الوجه لفتح التطبيق'))
          : (faceOn && !fpOn
              ? 'Look at the device to confirm Face ID and unlock'
              : (!faceOn && fpOn
                  ? 'Place your finger on the sensor to unlock'
                  : 'Confirm with fingerprint or face to unlock'));

      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: !pinFallback,
          useErrorDialogs: true,
          sensitiveTransaction: true,
        ),
      );
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// الوضع الأساسي لشاشة القفل حسب ما فعّله المستخدم + دعم الجهاز.
  static Future<FastUnlockMode> resolveUnlockMode() async {
    final pin = await isPinEnabled();
    final bio = await hasAnyBiometricUnlockConfigured();
    if (!pin && !bio) return FastUnlockMode.password;
    if (pin && bio) return FastUnlockMode.pinWithBiometric;
    if (pin) return FastUnlockMode.pinOnly;
    final faceOn = await isFaceLoginPreferred();
    final fpOn = await isFingerprintLoginPreferred();
    final types = await getAvailableBiometricTypes();
    final hasFace = _typesHaveFace(types);
    final hasFp = _typesHaveFingerprint(types);
    if (faceOn && hasFace && !(fpOn && hasFp)) {
      return FastUnlockMode.faceOnly;
    }
    if (fpOn && hasFp && !(faceOn && hasFace)) {
      return FastUnlockMode.fingerprintOnly;
    }
    return FastUnlockMode.biometricOnly;
  }

  // -----------------------------
  // Combined
  // -----------------------------
  static Future<bool> hasAnyLockEnabled() async {
    final pin = await isPinEnabled();
    final bio = await hasAnyBiometricUnlockConfigured();
    return pin || bio;
  }

  // -----------------------------
  // User context (اختياري لعرض الاسم في شاشة الدخول السريع)
  // -----------------------------
  /// ✅ تم توسيع التوقيع لدعم:
  /// verify_screen.dart: usernameNationalId: ...
  /// وأيضاً لدعم الاستدعاءات القديمة: uid / displayName / lang
  static Future<void> saveUserContext({
    required String uid,
    String? displayName,
    String? lang,

    // ✅ الجديد
    String? usernameNationalId,
  }) async {
    final p = await _prefs();
    final next = uid.trim();
    if (next.isEmpty) return;
    final owner = (p.getString(_kCtxUid) ?? '').trim();
    final retained = p.getBool(_kRetainedForeignLock) ?? false;
    // قفل مُبقى لحساب آخر لا يُعاد ربطه بجلسة الحساب الجديد.
    if (retained && owner.isNotEmpty && owner != next) return;
    await p.setString(_kCtxUid, next);

    String? resolvedName = displayName?.trim();
    if (resolvedName != null) {
      if (resolvedName.isNotEmpty) {
        await p.setString(_kCtxDisplayName, resolvedName);
      } else {
        await p.remove(_kCtxDisplayName);
        resolvedName = null;
      }
    } else {
      resolvedName = p.getString(_kCtxDisplayName);
    }

    if (lang != null) {
      final v = lang.trim();
      if (v.isNotEmpty) {
        await p.setString(_kCtxLang, v);
      } else {
        await p.remove(_kCtxLang);
      }
    }

    String? resolvedUser = usernameNationalId != null
        ? normalizeDigits(usernameNationalId).trim()
        : null;
    if (resolvedUser != null) {
      if (resolvedUser.isNotEmpty) {
        await p.setString(_kCtxUsernameNationalId, resolvedUser);
      } else {
        await p.remove(_kCtxUsernameNationalId);
        resolvedUser = null;
      }
    } else {
      resolvedUser = p.getString(_kCtxUsernameNationalId);
    }

    await p.setString(_kResumeUid, next);
    if ((resolvedName ?? '').isNotEmpty) {
      await p.setString(_kResumeDisplayName, resolvedName!);
    }
    if ((resolvedUser ?? '').isNotEmpty) {
      await p.setString(_kResumeUsername, resolvedUser!);
    }
    _rememberResumeMemory(
      uid: next,
      displayName: resolvedName,
      username: resolvedUser,
    );
  }

  static void _rememberResumeMemory({
    String? uid,
    String? displayName,
    String? username,
    String? accountType,
  }) {
    final u = (uid ?? '').trim();
    final n = (displayName ?? '').trim();
    final user = normalizeDigits((username ?? '').trim());
    final at = (accountType ?? '').trim();
    if (u.isNotEmpty) _memResumeUid = u;
    if (n.isNotEmpty) _memResumeDisplayName = n;
    if (user.isNotEmpty) _memResumeUsername = user;
    if (at.isNotEmpty) _memResumeAccountType = at;
  }

  /// قراءة فورية قبل انتظار SharedPreferences — يمنع وميض حقلي الدخول.
  static ({
    String? uid,
    String? displayName,
    String? username,
    String? accountType,
  })? peekResumeAccount() {
    final n = (_memResumeDisplayName ?? '').trim();
    final user = normalizeDigits((_memResumeUsername ?? '').trim());
    if (n.isEmpty && user.length < 10) return null;
    return (
      uid: _memResumeUid,
      displayName: n.isEmpty ? null : n,
      username: user.length >= 10 ? user : null,
      accountType: (_memResumeAccountType ?? '').trim().isEmpty
          ? null
          : _memResumeAccountType,
    );
  }

  static Future<void> primeResumeMemoryFromPrefs() async {
    final p = await _prefs();
    _rememberResumeMemory(
      uid: p.getString(_kResumeUid) ?? p.getString(_kCtxUid),
      displayName:
          p.getString(_kResumeDisplayName) ?? p.getString(_kCtxDisplayName),
      username: p.getString(_kResumeUsername) ??
          p.getString(_kCtxUsernameNationalId),
      accountType: p.getString(_kResumeAccountType),
    );
  }

  static Future<String?> getDisplayName() async {
    final p = await _prefs();
    return p.getString(_kCtxDisplayName);
  }

  static Future<String?> getCtxUid() async {
    final p = await _prefs();
    return p.getString(_kCtxUid);
  }

  static Future<String?> getCtxLang() async {
    final p = await _prefs();
    return p.getString(_kCtxLang);
  }

  static Future<String?> getUsernameNationalId() async {
    final p = await _prefs();
    return p.getString(_kCtxUsernameNationalId);
  }

  /// هل يمكن قفل الجلسة ناعماً بعد الخمول؟ (جلسة + سياق مستخدم أو قفل)
  static Future<bool> canSoftLockSession() async {
    if (await hasAnyLockEnabled()) return true;
    var u = await getUsernameNationalId();
    if (u != null && u.trim().length >= 10) return true;
    final resume = await getResumeAccount();
    final ru = normalizeDigits((resume.username ?? '').trim());
    if (ru.length >= 10) {
      // أعد ملء السياق من لقطة الاستئناف حتى تعمل شاشة القفل بكلمة المرور.
      final uid = resume.uid ?? '';
      if (uid.isNotEmpty) {
        await saveUserContext(
          uid: uid,
          displayName: resume.displayName,
          usernameNationalId: ru,
        );
      } else {
        final p = await _prefs();
        await p.setString(_kCtxUsernameNationalId, ru);
        if ((resume.displayName ?? '').trim().isNotEmpty) {
          await p.setString(_kCtxDisplayName, resume.displayName!.trim());
        }
      }
      return true;
    }
    return false;
  }

  static Future<({String? uid, String? displayName, String? username})>
      getResumeAccount() async {
    await primeResumeMemoryFromPrefs();
    final p = await _prefs();
    return (
      uid: p.getString(_kResumeUid) ?? _memResumeUid,
      displayName: p.getString(_kResumeDisplayName) ?? _memResumeDisplayName,
      username: p.getString(_kResumeUsername) ?? _memResumeUsername,
    );
  }

  static Future<void> clearResumeAccount() async {
    _memResumeUid = null;
    _memResumeDisplayName = null;
    _memResumeUsername = null;
    _memResumeAccountType = null;
    final p = await _prefs();
    await p.remove(_kResumeUid);
    await p.remove(_kResumeDisplayName);
    await p.remove(_kResumeUsername);
    await p.remove(_kResumeAccountType);
    await p.remove(_kTrustUid);
    await p.remove(_kTrustInstallId);
    await p.remove(_kFirstPasswordDone);
    await p.remove(_kPreferPasswordSurface);
  }

  static Future<void> setPreferPasswordSurface(bool value) async {
    final p = await _prefs();
    await p.setBool(_kPreferPasswordSurface, value);
  }

  static Future<bool> preferPasswordSurface() async {
    final p = await _prefs();
    return p.getBool(_kPreferPasswordSurface) ?? false;
  }

  /// مسار شاشة الدخول حسب طريقة الدخول (دخول سريع / اسم مستخدم).
  static String defaultEntryRouteForLoginMethod(String loginMethod) {
    final m = loginMethod.trim().toLowerCase();
    if (m.contains('pin') ||
        m.contains('bio') ||
        m.contains('face') ||
        m.contains('finger') ||
        m == 'password_unlock') {
      return '/fastLogin';
    }
    return '/login';
  }

  static Future<void> rememberSuccessfulAuth({
    required String loginMethod,
    String? entryRoute,
  }) async {
    final p = await _prefs();
    final route = (entryRoute ?? '').trim().isNotEmpty
        ? entryRoute!.trim()
        : defaultEntryRouteForLoginMethod(loginMethod);
    await p.setString(_kLastAuthEntryRoute, route);
    await p.setString(_kLastLoginMethod, loginMethod.trim());
    await markFreshCredentialLogin();
  }

  static Future<void> markFreshCredentialLogin() async {
    try {
      final p = await _prefs();
      await p.setInt(
        _kFreshCredentialAtMs,
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  static Future<bool> isFreshCredentialLogin({
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    try {
      final p = await _prefs();
      final t = p.getInt(_kFreshCredentialAtMs) ?? 0;
      if (t <= 0) return false;
      return DateTime.now().millisecondsSinceEpoch - t <= maxAge.inMilliseconds;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> consumeFreshCredentialLogin({
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    try {
      final ok = await isFreshCredentialLogin(maxAge: maxAge);
      if (!ok) return false;
      final p = await _prefs();
      await p.remove(_kFreshCredentialAtMs);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> lastAuthEntryRoute() async {
    final p = await _prefs();
    final stored = (p.getString(_kLastAuthEntryRoute) ?? '').trim();
    if (stored == '/fastLogin' || stored == '/login') return stored;
    final method = (p.getString(_kLastLoginMethod) ?? '').trim();
    if (method.isEmpty) return '';
    return defaultEntryRouteForLoginMethod(method);
  }

  static Future<String> lastLoginMethod() async {
    final p = await _prefs();
    return (p.getString(_kLastLoginMethod) ?? '').trim();
  }

  static Future<void> markForcePasswordLoginOnce() async {
    final p = await _prefs();
    await p.setBool(_kForcePasswordLoginOnce, true);
  }

  static Future<bool> consumeForcePasswordLoginOnce() async {
    final p = await _prefs();
    final v = p.getBool(_kForcePasswordLoginOnce) ?? false;
    if (v) await p.remove(_kForcePasswordLoginOnce);
    return v;
  }

  /// بعد مهلة الخمول: أعد المستخدم لنفس سطح الدخول الذي دخل منه.
  static Future<String> resolveInactivityLockRoute() async {
    if (await hasRetainedForeignLock() && !await sessionMatchesDeviceLock()) {
      await markForcePasswordLoginOnce();
      return '/login';
    }
    final entry = await lastAuthEntryRoute();
    if (entry == '/fastLogin') {
      if (await canSoftLockSession()) return '/fastLogin';
      await markForcePasswordLoginOnce();
      return '/login';
    }
    if (entry == '/login') {
      await markForcePasswordLoginOnce();
      return '/login';
    }
    if (await preferPasswordSurface()) {
      await markForcePasswordLoginOnce();
      return '/login';
    }
    if (await canSoftLockSession()) return '/fastLogin';
    await markForcePasswordLoginOnce();
    return '/login';
  }

  static Future<void> markTrustedInstall({required String uid}) async {
    final id = uid.trim();
    if (id.isEmpty) return;
    try {
      final p = await _prefs();
      final retained = p.getBool(_kRetainedForeignLock) ?? false;
      final owner = (p.getString(_kCtxUid) ?? '').trim();
      if (retained && owner.isNotEmpty && owner != id) return;
      final install = await InstallDeviceIdentity.key();
      if (install.length < 8) return;
      await p.setString(_kTrustUid, id);
      await p.setString(_kTrustInstallId, install);
      await p.setBool(_kFirstPasswordDone, true);
    } catch (_) {}
  }

  static Future<bool> isThisInstallTrusted({String? uid}) async {
    try {
      final p = await _prefs();
      final storedUid = (p.getString(_kTrustUid) ?? '').trim();
      final storedInstall = (p.getString(_kTrustInstallId) ?? '').trim();
      if (storedUid.isEmpty || storedInstall.length < 8) return false;
      if (uid != null && uid.trim().isNotEmpty && uid.trim() != storedUid) {
        return false;
      }
      final resumeUid = (p.getString(_kResumeUid) ?? storedUid).trim();
      if (resumeUid.isNotEmpty && resumeUid != storedUid) return false;
      final current = await InstallDeviceIdentity.key();
      return current == storedInstall;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> hasCompletedFirstPasswordLogin() async {
    try {
      final p = await _prefs();
      if (p.getBool(_kFirstPasswordDone) != true) return false;
      return isThisInstallTrusted();
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearTrustedInstall() async {
    final p = await _prefs();
    await p.remove(_kTrustUid);
    await p.remove(_kTrustInstallId);
    await p.remove(_kFirstPasswordDone);
  }

  /// عند الخروج الكامل: أزل أسرار القفل لكن أبقِ لقطة الاستئناف (كلمة المرور).
  /// خروج الحساب الذي لا يملك القفل المُبقى لا يمسح قفل الحساب السابق.
  static Future<void> clearSecretsKeepResume() async {
    final p = await _prefs();
    if (p.getBool(_kRetainedForeignLock) ?? false) {
      clearRuntimeUnlock();
      return;
    }
    await _forgetRetainedForeignLock(p);
    final resumeUid = p.getString(_kResumeUid) ?? p.getString(_kCtxUid);
    final resumeName =
        p.getString(_kResumeDisplayName) ?? p.getString(_kCtxDisplayName);
    final resumeUser =
        p.getString(_kResumeUsername) ?? p.getString(_kCtxUsernameNationalId);

    await p.remove(_kPinEnabled);
    await _deletePinHash();
    await p.remove(_kPinLength);
    await p.remove(_kBioEnabled);
    await p.remove(_kBioFaceEnabled);
    await p.remove(_kBioFingerprintEnabled);
    await p.remove(_kPinFailCount);
    await p.remove(_kPinLockUntilMs);

    await p.remove(_kCtxUid);
    await p.remove(_kCtxDisplayName);
    await p.remove(_kCtxLang);
    await p.remove(_kCtxUsernameNationalId);

    await p.setBool(kPrefBootstrapFastEnabled, false);
    await p.setBool(kPrefBootstrapPinSet, false);
    clearRuntimeUnlock();

    if ((resumeUid ?? '').isNotEmpty) {
      await p.setString(_kResumeUid, resumeUid!);
    }
    if ((resumeName ?? '').isNotEmpty) {
      await p.setString(_kResumeDisplayName, resumeName!);
    }
    if ((resumeUser ?? '').isNotEmpty) {
      await p.setString(_kResumeUsername, resumeUser!);
    }
    _rememberResumeMemory(
      uid: resumeUid,
      displayName: resumeName,
      username: resumeUser,
      accountType: p.getString(_kResumeAccountType),
    );
  }

  // -----------------------------
  // Instance helpers (لتوافق GateScreen)
  // -----------------------------
  /// ✅ يستخدمه GateScreen لتحديد هل يفتح شاشة الدخول السريع أو لا
  Future<bool> hasValidUser() async {
    final uid = await getCtxUid();
    if (uid == null || uid.trim().isEmpty) return false;

    // يجب وجود أي قفل (PIN أو بصمة) حتى يعتبر الدخول السريع مفعلاً
    final hasLock = await hasAnyLockEnabled();
    if (!hasLock) return false;

    return true;
  }

  static Future<bool> hasRetainedForeignLock() async {
    final p = await _prefs();
    return p.getBool(_kRetainedForeignLock) ?? false;
  }

  /// قبل استبدال الجلسة: احفظ رمز تحديث مالك القفل في الذاكرة فقط.
  static Future<void> stageCurrentLockSession() async {
    _stagedRefresh = null;
    _stagedOwnerUid = null;
    try {
      final session = Supabase.instance.client.auth.currentSession;
      final uid = (session?.user.id ?? '').trim();
      final refresh = (session?.refreshToken ?? '').trim();
      if (uid.isEmpty || refresh.isEmpty) return;
      if (!await hasAnyLockEnabled()) return;
      final owner = (await getCtxUid() ?? '').trim();
      if (owner.isNotEmpty && owner != uid) return;
      _stagedRefresh = refresh;
      _stagedOwnerUid = uid;
    } catch (_) {}
  }

  static Future<void> dropStagedLockSession() async {
    _stagedRefresh = null;
    _stagedOwnerUid = null;
  }

  /// نعم: يبقى القفل لمالكه، ولا تُفتح به جلسة الحساب الجديد.
  static Future<void> retainForeignDeviceLock() async {
    final p = await _prefs();
    await p.setBool(_kRetainedForeignLock, true);
    final owner = (p.getString(_kCtxUid) ?? '').trim();
    final stagedUid = (_stagedOwnerUid ?? '').trim();
    final stagedRefresh = (_stagedRefresh ?? '').trim();
    if (stagedRefresh.isNotEmpty &&
        stagedUid.isNotEmpty &&
        (owner.isEmpty || owner == stagedUid)) {
      try {
        await _secure.write(key: _kRetainedRefreshSecure, value: stagedRefresh);
        await p.setString(_kRetainedOwnerUid, stagedUid);
      } catch (_) {}
    }
    _stagedRefresh = null;
    _stagedOwnerUid = null;
    await p.setBool(_kPreferPasswordSurface, true);
    await p.setString(_kLastAuthEntryRoute, '/login');
    await p.setString(_kLastLoginMethod, 'password');
  }

  static Future<void> _forgetRetainedForeignLock(SharedPreferences p) async {
    await p.remove(_kRetainedForeignLock);
    await p.remove(_kRetainedOwnerUid);
    _stagedRefresh = null;
    _stagedOwnerUid = null;
    try {
      await _secure.delete(key: _kRetainedRefreshSecure);
    } catch (_) {}
  }

  /// بعد نجاح رمز أو بصمة الحساب السابق: أعد جلسته ولا تفتح الحساب الآخر.
  static Future<bool> restoreRetainedOwnerSession() async {
    if (!await hasRetainedForeignLock()) return false;
    final p = await _prefs();
    final owner = (p.getString(_kCtxUid) ?? '').trim();
    final storedOwner = (p.getString(_kRetainedOwnerUid) ?? '').trim();
    if (owner.isEmpty || storedOwner.isEmpty || storedOwner != owner) {
      return false;
    }
    String? refresh;
    try {
      refresh = await _secure.read(key: _kRetainedRefreshSecure);
    } catch (_) {
      return false;
    }
    final token = (refresh ?? '').trim();
    if (token.isEmpty) return false;
    try {
      await Supabase.instance.client.auth.setSession(token);
    } catch (_) {
      return false;
    }
    final uid = (Supabase.instance.client.auth.currentUser?.id ?? '').trim();
    if (uid != owner) return false;
    await _forgetRetainedForeignLock(p);
    await p.remove(_kPreferPasswordSurface);
    return true;
  }

  /// قفل جديد للحساب الحالي يمسح قفل المالك السابق كاملاً.
  static bool shouldReplaceDeviceLock({
    required String sessionUid,
    required String ownerUid,
    required bool retained,
  }) {
    final uid = sessionUid.trim();
    if (uid.isEmpty) return false;
    if (retained) return true;
    final owner = ownerUid.trim();
    return owner.isNotEmpty && owner != uid;
  }

  static Future<void> replaceDeviceLockIfForeign(String sessionUid) async {
    final uid = sessionUid.trim();
    if (uid.isEmpty) return;
    final owner = (await getCtxUid() ?? '').trim();
    final retained = await hasRetainedForeignLock();
    if (shouldReplaceDeviceLock(
      sessionUid: uid,
      ownerUid: owner,
      retained: retained,
    )) {
      await discardForeignDeviceLock();
    }
    await saveUserContext(uid: uid);
    await markTrustedInstall(uid: uid);
  }

  /// قفل جهاز لمستخدم آخر غير [newUid]، إن كان مفعّلاً.
  static Future<({bool pin, bool face, bool fingerprint})?> foreignLockOffer(
    String newUid,
  ) async {
    final owner = (await getCtxUid() ?? '').trim();
    final next = newUid.trim();
    if (owner.isEmpty || next.isEmpty || owner == next) return null;
    final pin = await isPinEnabled();
    final face = await isFaceLoginPreferred();
    final fingerprint = await isFingerprintLoginPreferred();
    if (!pin && !face && !fingerprint) return null;
    return (pin: pin, face: face, fingerprint: fingerprint);
  }

  /// يزيل قفل الجهاز السابق ويبقي جلسة الدخول الحالية.
  static Future<void> discardForeignDeviceLock() async {
    final p = await _prefs();
    await _forgetRetainedForeignLock(p);
    await p.remove(_kPinEnabled);
    await _deletePinHash();
    await p.remove(_kPinLength);
    await p.remove(_kBioEnabled);
    await p.remove(_kBioFaceEnabled);
    await p.remove(_kBioFingerprintEnabled);
    await p.remove(_kPinFailCount);
    await p.remove(_kPinLockUntilMs);
    await p.remove(_kCtxUid);
    await p.remove(_kCtxDisplayName);
    await p.remove(_kCtxLang);
    await p.remove(_kCtxUsernameNationalId);
    await clearTrustedInstall();
    await p.setBool(kPrefBootstrapFastEnabled, false);
    await p.setBool(kPrefBootstrapPinSet, false);
  }

  /// تفعيل قفل للحساب الحالي يلغي قفل المستخدم السابق على هذا الجهاز.
  static Future<void> claimDeviceLockForSignedInUser() async {
    var uid = '';
    try {
      uid = (Supabase.instance.client.auth.currentUser?.id ?? '').trim();
    } catch (_) {}
    await replaceDeviceLockIfForeign(uid);
  }

  /// رمز أو بصمة هذا الجهاز لا يفتحان جلسة حساب آخر.
  static Future<bool> sessionMatchesDeviceLock() async {
    var sessionUid = '';
    try {
      sessionUid = (Supabase.instance.client.auth.currentUser?.id ?? '').trim();
    } catch (_) {}
    final owner = (await getCtxUid() ?? '').trim();
    if (owner.isEmpty || sessionUid.isEmpty) return true;
    return owner == sessionUid;
  }

  // -----------------------------
  // Clear
  // -----------------------------
  static Future<void> clearAll({bool preserveResumeAccount = false}) async {
    final p = await _prefs();
    await _forgetRetainedForeignLock(p);
    final preservedName =
        preserveResumeAccount ? p.getString(_kResumeDisplayName) : null;
    final preservedUsername =
        preserveResumeAccount ? p.getString(_kResumeUsername) : null;
    await p.remove(_kPinEnabled);
    await _deletePinHash();
    await p.remove(_kPinLength);
    await p.remove(_kBioEnabled);
    await p.remove(_kBioFaceEnabled);
    await p.remove(_kBioFingerprintEnabled);
    await p.remove(_kBioPrefsMigrated);
    await p.remove(_kPinFailCount);
    await p.remove(_kPinLockUntilMs);

    await p.remove(_kPromptState);
    await p.remove(_kPromptLoginCount);
    await p.remove(_kPromptLastShownAt);

    await p.remove(_kCtxUid);
    await p.remove(_kCtxDisplayName);
    await p.remove(_kCtxLang);
    await p.remove(_kCtxUsernameNationalId);

    await p.remove(_kResumeUid);
    await p.remove(_kResumeDisplayName);
    await p.remove(_kResumeUsername);
    await p.remove(_kResumeAccountType);
    await p.remove(_kPreferPasswordSurface);
    await p.remove(_kTrustUid);
    await p.remove(_kTrustInstallId);
    await p.remove(_kFirstPasswordDone);

    await p.setBool(kPrefBootstrapFastEnabled, false);
    await p.setBool(kPrefBootstrapPinSet, false);
    if (preserveResumeAccount &&
        (preservedName ?? '').trim().isNotEmpty &&
        (preservedUsername ?? '').trim().isNotEmpty) {
      await p.setString(_kResumeDisplayName, preservedName!.trim());
      await p.setString(_kResumeUsername, preservedUsername!.trim());
      _rememberResumeMemory(
        displayName: preservedName.trim(),
        username: preservedUsername.trim(),
      );
    } else if (!preserveResumeAccount) {
      _memResumeUid = null;
      _memResumeDisplayName = null;
      _memResumeUsername = null;
      _memResumeAccountType = null;
    }
    clearRuntimeUnlock();
  }

  // -----------------------------
  // Debug hint (اختياري)
  // -----------------------------
  static void debugPrintState() async {
    if (!kDebugMode) return;
    final pin = await isPinEnabled();
    final bio = await hasAnyBiometricUnlockConfigured();
    final st = await promptState();
    final cnt = await getPromptLoginCount();
    final uid = await getCtxUid();
    final name = await getDisplayName();
    final nid = await getUsernameNationalId();
    // ignore: avoid_print
    print(
        'FastLogin: uid=$uid name=$name nid=$nid pin=$pin bio=$bio prompt=$st count=$cnt');
  }
}

/// وضع فتح القفل المعروض للمستخدم (جوال أصلي).
enum FastUnlockMode {
  password,
  pinOnly,
  pinWithBiometric,
  faceOnly,
  fingerprintOnly,
  biometricOnly,
}
