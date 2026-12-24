import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../main.dart' show langNotifier, themeModeNotifier;
import '../core/session/user_appearance_session.dart';
import '../core/session/return_after_auth.dart';
import '../core/session/app_session.dart';
import '../services/auth_service.dart';
import '../services/ads_service.dart';
import '../services/fast_login_service.dart';
import '../services/account_completion_service.dart';
import '../core/auth/auth_local_sign_out.dart';
import '../core/auth/inactivity_auth_landing.dart';
import '../core/auth/auth_challenge_service.dart';
import '../core/auth/login_success_banner.dart';
import '../core/auth/post_login_security_guard.dart';
import '../services/session_tracking_service.dart';
import '../core/gestures/app_keyboard_stable.dart';
import '../core/theme/app_text_scale.dart';
import '../widgets/auth_top_chrome.dart';
import '../widgets/auth_ads_panel.dart';
import '../widgets/signing_in_overlay.dart';
import '../widgets/foreign_lock_keep_dialog.dart';
import '../widgets/login_known_user_hero.dart';
import '../widgets/nafath_login_sheet.dart';
import '../widgets/caps_aware_password_field.dart';
import '../widgets/six_digit_pin_fields.dart';
import '../core/auth/login_method_policy.dart';
import '../core/workflow/app_role_helper.dart';
import '../core/haptics/app_haptics.dart';
import '../core/theme/occasion_themes.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/session/account_role_cache.dart';
import '../services/chat_peer_service.dart';
import '../theme.dart' show AqarAuthScrollBehavior;

/// شاشة قفل الجلسة بعد الخمول: PIN / بصمة / كلمة المرور — ببطاقة هوية مرتبة.
class FastLoginScreen extends StatefulWidget {
  const FastLoginScreen({super.key});

  @override
  State<FastLoginScreen> createState() => _FastLoginScreenState();
}

class _FastLoginScreenState extends State<FastLoginScreen>
    with SingleTickerProviderStateMixin {
  static const Color _brand = Color(0xFF0F766E);
  static const Color _accentBio = Color(0xFF8B1538);

  bool _busy = false;
  bool _err = false;
  bool _showBio = false;
  bool _bioFaceOn = false;
  bool _bioFingerOn = false;
  bool _bioKeyIsFingerprint = false;
  bool _pinEnabled = true;
  bool _passwordMode = false;
  FastUnlockMode _unlockMode = FastUnlockMode.password;
  int _pinLen = 6;
  int _pinLockSec = 0;

  String _pin = '';
  String _displayName = '';
  String _accountType = '';
  String? _username;
  LoginMethodSnapshot _methodSnapshot = LoginMethodSnapshot(
    host: LoginMethodPolicy.detectHost(),
    trustedThisInstall: true,
    firstPasswordDone: true,
    hasSession: true,
    hasKnownUser: true,
    pinEnabled: true,
    faceEnabled: false,
    fingerprintEnabled: false,
    preferPassword: false,
    unlockMode: FastUnlockMode.password,
  );

  final _passwordCtrl = TextEditingController();
  final _pinController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;

  late final AnimationController _shakeCtrl;

  bool get _isAr => langNotifier.value != 'en';
  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();

    final peek = FastLoginService.peekResumeAccount();
    if (peek != null) {
      _displayName = (peek.displayName ?? '').trim();
      _username = peek.username;
      _accountType = peek.accountType ?? '';
    }

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final hasSession = Supabase.instance.client.auth.currentSession != null;
      if (!hasSession) {
        final retained = await FastLoginService.hasRetainedForeignLock();
        if (!retained) {
          if (kIsWeb) {
            Navigator.pushReplacementNamed(context, '/login');
            return;
          }
          final stay = InactivityAuthLanding.isActive ||
              await FastLoginService.canSoftLockSession();
          if (!stay) {
            if (!mounted) return;
            Navigator.pushReplacementNamed(context, '/login');
            return;
          }
        }
      }

      FastLoginService.clearRuntimeUnlock();
      await _loadIdentity();
      await _loadPinConfig();
      await _initBiometricsAndMaybeAutoAuth();
      await _refreshMethodSnapshot();
      if (_passwordMode && mounted) {
        _passwordFocus.requestFocus();
      }
    });
  }

  Future<void> _refreshMethodSnapshot() async {
    final snap = await LoginMethodPolicy.resolve(
      hasKnownUser:
          _displayName.trim().isNotEmpty || (_username ?? '').isNotEmpty,
    );
    if (!mounted) return;
    setState(() => _methodSnapshot = snap.copyWith(
          hasKnownUser:
              _displayName.trim().isNotEmpty || (_username ?? '').isNotEmpty,
        ));
  }

  Future<void> _loadIdentity() async {
    await AccountRoleCache.loadFromPrefs();
    var name = (await FastLoginService.getDisplayName() ?? '').trim();
    var uid = await FastLoginService.getUsernameNationalId();
    final currentUser = Supabase.instance.client.auth.currentUser;
    final cachedRole = AccountRoleCache.snapshot;
    final accountType = cachedRole?.userId == currentUser?.id
        ? cachedRole?.accountType ?? ''
        : (currentUser?.userMetadata?['account_type'] ?? '').toString().trim();
    if (name.isEmpty || (uid ?? '').trim().isEmpty) {
      try {
        final resume = await FastLoginService.getResumeAccount();
        if (name.isEmpty) name = (resume.displayName ?? '').trim();
        if ((uid ?? '').trim().isEmpty) uid = resume.username;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _displayName = name;
      _username = uid;
      _accountType = accountType;
    });
  }

  Future<void> _loadPinConfig() async {
    final pinOn = await FastLoginService.isPinEnabled();
    final len = pinOn ? await FastLoginService.storedPinLength() : 0;
    final locked = await FastLoginService.isPinTemporarilyLocked();
    final rem = locked ? await FastLoginService.pinLockRemainingSeconds() : 0;
    if (!mounted) return;
    setState(() {
      _pinEnabled = pinOn;
      _pinLen = len.clamp(4, 8);
      _pinLockSec = rem;
      // بدون PIN/بصمة: فتح بكلمة المرور لنفس الحساب (اسم المستخدم ثابت).
      _passwordMode = !pinOn;
    });
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    _passwordCtrl.dispose();
    _pinController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _initBiometricsAndMaybeAutoAuth() async {
    if (!_isMobile) {
      if (!mounted) return;
      setState(() {
        _showBio = false;
        _bioKeyIsFingerprint = false;
        _unlockMode =
            _pinEnabled ? FastUnlockMode.pinOnly : FastUnlockMode.password;
        if (!_pinEnabled) _passwordMode = true;
      });
      return;
    }

    try {
      final mode = await FastLoginService.resolveUnlockMode();
      final enabled = mode == FastUnlockMode.faceOnly ||
          mode == FastUnlockMode.fingerprintOnly ||
          mode == FastUnlockMode.biometricOnly ||
          mode == FastUnlockMode.pinWithBiometric;
      final preferPassword = await FastLoginService.preferPasswordSurface();
      final faceOn = await FastLoginService.isFaceLoginPreferred();
      final fingerprintOn =
          await FastLoginService.isFingerprintLoginPreferred();

      if (!mounted) return;
      setState(() {
        _unlockMode = mode;
        _showBio = enabled;
        _bioFaceOn = faceOn;
        _bioFingerOn = fingerprintOn;
        _bioKeyIsFingerprint = fingerprintOn && !faceOn;
        if (preferPassword) {
          _passwordMode = true;
        } else if (mode == FastUnlockMode.faceOnly ||
            mode == FastUnlockMode.fingerprintOnly ||
            mode == FastUnlockMode.biometricOnly) {
          _passwordMode = false;
          _pinEnabled = false;
        } else if (mode == FastUnlockMode.pinOnly ||
            mode == FastUnlockMode.pinWithBiometric) {
          _passwordMode = false;
        } else {
          _passwordMode = true;
        }
      });

      if (_showBio && !_passwordMode) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await Future<void>.delayed(const Duration(milliseconds: 280));
          if (!mounted) return;
          await _tryBiometric(fromAuto: true);
        });
      } else if (_passwordMode && mounted) {
        _passwordFocus.requestFocus();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _showBio = false);
    }
  }

  void _triggerErrorFeedback() {
    AppHaptics.medium();
    _shakeCtrl.forward(from: 0);
  }

  Future<void> _showBioRetryDialog() async {
    if (!mounted) return;
    final retry = await showAppDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'لم يتم التحقق' : 'Not verified'),
        content: Text(
          _isAr
              ? 'لم نتمكن من التحقق بالبصمة أو الوجه. يمكنك المحاولة مرة أخرى أو إدخال رمز الدخول السريع.'
              : 'Biometric verification failed. Try again or enter your PIN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'محاولة أخرى' : 'Try again'),
          ),
        ],
      ),
    );
    if (retry == true && mounted) {
      await _tryBiometric(fromAuto: false);
    }
  }

  Future<void> _tryBiometric({required bool fromAuto}) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _err = false;
    });

    final ok = await FastLoginService.authenticateBiometric(isAr: _isAr);

    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      await _goUnlockedHome(loginMethod: 'biometric');
    } else {
      setState(() => _err = true);
      _triggerErrorFeedback();
      if (!fromAuto) await _showBioRetryDialog();
    }
  }

  Future<void> _goUnlockedHome({required String loginMethod}) async {
    var restoredOwner = false;
    if (loginMethod != 'password_unlock' &&
        !await FastLoginService.sessionMatchesDeviceLock()) {
      restoredOwner = await FastLoginService.restoreRetainedOwnerSession();
      if (!restoredOwner ||
          !await FastLoginService.sessionMatchesDeviceLock()) {
        if (!mounted) return;
        SigningInOverlay.dismiss();
        await showAppDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              _isAr ? 'قفل حساب آخر' : 'Another account’s lock',
            ),
            content: Text(
              _isAr
                  ? 'الدخول السريع والبصمة على هذا الجهاز لحساب آخر، ولا يفتحان الجلسة الحالية.'
                  : 'Quick sign-in and biometrics on this device belong to another account and do not open the current session.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_isAr ? 'حسناً' : 'OK'),
              ),
            ],
          ),
        );
        return;
      }
    }
    if (restoredOwner && mounted) {
      final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
      if (uid.isNotEmpty) {
        try {
          await context.read<AppSession>().setUser(uid);
        } catch (_) {}
      }
    }
    final confirmed = await AuthChallengeService.confirmTrustedNativeUnlock();
    if (!confirmed.fullyAuthenticated) {
      InactivityAuthLanding.release();
      if (!mounted) return;
      SigningInOverlay.dismiss();
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    InactivityAuthLanding.release();
    FastLoginService.markRuntimeUnlocked();
    await AccountCompletionService.clearEnrollmentDeferred();
    if (!mounted) return;
    final isAr = langNotifier.value != 'en';
    SigningInOverlay.dismiss();
    await ReturnAfterAuth.navigatePostAuthOrDefault(
      Navigator.of(context),
      '/userDashboard',
    );
    await LoginSuccessBanner.showOrQueue(null, isAr: isAr);

    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    final username = (_username ?? '').trim();
    if (uid.isNotEmpty) {
      unawaited(
        PostLoginSecurityGuard.run(
          uid: uid,
          usernameNationalId: username,
          displayName: _displayName,
          loginMethod: loginMethod,
          isAr: isAr,
          authEntryRoute: '/fastLogin',
        ),
      );
    } else {
      unawaited(
        SessionTrackingService.recordLoginStart(
          Supabase.instance.client,
          loginMethod: loginMethod,
        ),
      );
    }
  }

  Future<void> _submitPin() async {
    if (_busy || !_pinEnabled) return;
    setState(() {
      _busy = true;
      _err = false;
    });
    SigningInOverlay.show(context, isAr: _isAr);

    if (await FastLoginService.isPinTemporarilyLocked()) {
      final rem = await FastLoginService.pinLockRemainingSeconds();
      SigningInOverlay.dismiss();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = true;
        _pin = '';
        _pinLockSec = rem;
      });
      _pinController.clear();
      _triggerErrorFeedback();
      return;
    }

    final pin = FastLoginService.normalizeDigits(_pin);
    if (pin.length != _pinLen) {
      SigningInOverlay.dismiss();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = true;
      });
      _triggerErrorFeedback();
      return;
    }

    final ok = await FastLoginService.verifyPin(pin);

    if (!mounted) {
      SigningInOverlay.dismiss();
      return;
    }

    if (ok) {
      await _goUnlockedHome(loginMethod: 'pin_fast');
      SigningInOverlay.dismiss();
    } else {
      SigningInOverlay.dismiss();
      setState(() => _busy = false);
      final rem = await FastLoginService.pinLockRemainingSeconds();
      if (!mounted) return;
      setState(() {
        _err = true;
        _pin = '';
        _pinLockSec = rem;
      });
      _pinController.clear();
      _triggerErrorFeedback();
    }
  }

  Future<void> _submitPassword() async {
    if (_busy) return;
    final username = (_username ?? '').trim();
    final password = _passwordCtrl.text;
    if (username.length < 10 || password.isEmpty) {
      setState(() => _err = true);
      _triggerErrorFeedback();
      return;
    }

    setState(() {
      _busy = true;
      _err = false;
    });

    try {
      await FastLoginService.stageCurrentLockSession();
    } catch (_) {}

    final result = await AuthService.login(
      username: username,
      password: password,
      lang: _isAr ? 'ar' : 'en',
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (result.ok) {
      final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
      if (uid.isNotEmpty) {
        final kept = await settleForeignDeviceLock(
          context,
          isAr: _isAr,
          uid: uid,
        );
        if (!kept) {
          try {
            await FastLoginService.saveUserContext(uid: uid);
            await FastLoginService.markTrustedInstall(uid: uid);
          } catch (_) {}
        }
      }
      if (!mounted) return;
      await _goUnlockedHome(loginMethod: 'password_unlock');
    } else {
      try {
        await FastLoginService.dropStagedLockSession();
      } catch (_) {}
      setState(() => _err = true);
      _triggerErrorFeedback();
    }
  }

  Future<void> _switchToPasswordSurface() async {
    if (_busy) return;
    try {
      await FastLoginService.setPreferPasswordSurface(true);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _passwordMode = true;
      _err = false;
      _pin = '';
    });
    _pinController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _passwordFocus.requestFocus();
    });
  }

  Future<void> _switchToBiometricSurface() async {
    if (_busy) return;
    try {
      await FastLoginService.setPreferPasswordSurface(false);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _passwordMode = false;
      _err = false;
    });
    if (_showBio) {
      await _tryBiometric(fromAuto: true);
    }
  }

  Future<void> _startNafathFromLock() async {
    if (_busy) return;
    await NafathLoginSheet.show(
      context,
      isAr: _isAr,
    );
  }

  Future<void> _forgotPasscode() async {
    if (_busy) return;

    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'تسجيل الدخول بالحساب' : 'Sign in with password'),
        content: Text(
          _isAr
              ? 'سيتم إيقاف الدخول السريع على هذا الجهاز وستنتقل لشاشة إدخال اسم المستخدم وكلمة المرور (أو استعادة كلمة المرور).'
              : 'Quick unlock will be turned off on this device. You will use your username and password (or password recovery).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'رجوع' : 'Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'متابعة' : 'Continue'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await FastLoginService.clearSecretsKeepResume();
      await FastLoginService.setPreferPasswordSurface(true);
      try {
        final auth = Supabase.instance.client.auth;
        if (auth.currentSession != null) {
          await AuthLocalSignOut.signOutLocal(Supabase.instance.client);
        }
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (r) => false);
  }

  Future<void> _leaveForAnotherUser() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await FastLoginService.clearAll();
      try {
        if (Supabase.instance.client.auth.currentSession != null) {
          await AuthLocalSignOut.signOutLocal(Supabase.instance.client);
        }
      } catch (_) {}
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('username');
        await prefs.remove('rememberDisplayName');
        await prefs.setBool('rememberMe', false);
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (r) => false);
  }

  Color _sub(bool isLight) =>
      isLight ? const Color(0xFF5B6475) : const Color(0xFFB8C0D4);
  Color _bg(bool isLight) =>
      isLight ? const Color(0xFFF5F7FA) : const Color(0xFF071210);

  IconData _bioIcon() {
    switch (_unlockMode) {
      case FastUnlockMode.faceOnly:
        return Icons.face_retouching_natural_rounded;
      case FastUnlockMode.fingerprintOnly:
        return Icons.fingerprint_rounded;
      case FastUnlockMode.biometricOnly:
      case FastUnlockMode.pinWithBiometric:
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          return Icons.face_rounded;
        }
        return Icons.fingerprint_rounded;
      default:
        return Icons.fingerprint_rounded;
    }
  }

  String _bioPrimaryLabel() {
    switch (_unlockMode) {
      case FastUnlockMode.faceOnly:
        return _isAr ? 'فتح ببصمة الوجه' : 'Unlock with Face ID';
      case FastUnlockMode.fingerprintOnly:
        return _isAr ? 'فتح ببصمة الإصبع' : 'Unlock with fingerprint';
      default:
        return _isAr ? 'التحقق بالبصمة أو الوجه' : 'Use biometrics';
    }
  }

  Widget _quickPinKeypad() {
    final enabled = !_busy && _pinLockSec == 0;
    void pushDigit(String digit) {
      if (!enabled || _busy) return;
      final next = FastLoginService.normalizeDigits(_pin + digit);
      if (next.length > _pinLen) return;
      _pin = next;
      _err = false;
      _pinController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      if (next.length == _pinLen) {
        SigningInOverlay.show(context, isAr: _isAr);
        unawaited(_submitPin());
        return;
      }
      setState(() {});
    }

    void backspace() {
      if (!enabled || _pin.isEmpty) return;
      _pin = _pin.substring(0, _pin.length - 1);
      _pinController.text = _pin;
      if (_err) setState(() => _err = false);
    }

    final bothBio = _showBio && _bioFaceOn && _bioFingerOn;
    final bioIcon = !_showBio || bothBio
        ? null
        : (_bioKeyIsFingerprint
            ? Icons.fingerprint_rounded
            : Icons.face_retouching_natural_rounded);

    Widget bothMark() {
      final w = MediaQuery.sizeOf(context).width;
      final compact = w < 380;
      final iconSize = compact ? 16.0 : (w >= 520 ? 20.0 : 18.0);
      final icons = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.face_retouching_natural_rounded,
            size: iconSize,
            color: _brand,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              '/',
              style: TextStyle(
                fontSize: compact ? 12 : 14,
                fontWeight: FontWeight.w800,
                color: _brand,
              ),
            ),
          ),
          Icon(Icons.fingerprint_rounded, size: iconSize, color: _brand),
        ],
      );
      final mark = compact
          ? icons
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                icons,
                Text(
                  _isAr ? 'وجه/إصبع' : 'Face/Finger',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: w >= 520 ? 11 : 9,
                    fontWeight: FontWeight.w800,
                    color: _brand,
                  ),
                ),
              ],
            );
      return Semantics(
        button: true,
        label: _isAr ? 'الوجه أو الإصبع' : 'Face or fingerprint',
        child: mark,
      );
    }

    Widget key(
      String label,
      VoidCallback? onTap, {
      IconData? icon,
      Widget? mark,
    }) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Material(
            color: _brand.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox(
                height: mark != null && MediaQuery.sizeOf(context).width >= 380
                    ? 58
                    : 52,
                child: Center(
                  child: mark ??
                      (icon != null
                          ? Icon(icon, color: _brand, size: 26)
                          : Text(
                              label,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            )),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget row(List<Widget> children) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: children),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        children: [
          row([
            key('1', enabled ? () => pushDigit('1') : null),
            key('2', enabled ? () => pushDigit('2') : null),
            key('3', enabled ? () => pushDigit('3') : null),
          ]),
          row([
            key('4', enabled ? () => pushDigit('4') : null),
            key('5', enabled ? () => pushDigit('5') : null),
            key('6', enabled ? () => pushDigit('6') : null),
          ]),
          row([
            key('7', enabled ? () => pushDigit('7') : null),
            key('8', enabled ? () => pushDigit('8') : null),
            key('9', enabled ? () => pushDigit('9') : null),
          ]),
          row([
            bioIcon == null
                ? (bothBio
                    ? key(
                        '',
                        enabled && _showBio
                            ? () => unawaited(_tryBiometric(fromAuto: false))
                            : null,
                        mark: bothMark(),
                      )
                    : const Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(4),
                          child: SizedBox(height: 52),
                        ),
                      ))
                : key(
                    '',
                    enabled && _showBio
                        ? () => unawaited(_tryBiometric(fromAuto: false))
                        : null,
                    icon: bioIcon,
                  ),
            key('0', enabled ? () => pushDigit('0') : null),
            key(
              '',
              enabled ? backspace : null,
              icon: Icons.backspace_outlined,
            ),
          ]),
        ],
      ),
    );
  }

  String _bioHint() {
    switch (_unlockMode) {
      case FastUnlockMode.faceOnly:
        return _isAr
            ? 'انظر إلى الجهاز — يتم الدخول تلقائياً بعد التعرف'
            : 'Look at the device — you will sign in automatically';
      case FastUnlockMode.fingerprintOnly:
        return _isAr
            ? 'مرّر إصبعك على المستشعر للدخول مباشرة'
            : 'Place your finger on the sensor to sign in';
      default:
        return _isAr
            ? 'استخدم البصمة أو الوجه للدخول مباشرة'
            : 'Use fingerprint or face to sign in';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([langNotifier, themeModeNotifier]),
      builder: (context, _) {
        final isLight =
            UserAppearanceSession.resolvesLight(themeModeNotifier.value);
        final size = MediaQuery.sizeOf(context);
        final width = size.width;
        final bottomInset = MediaQuery.paddingOf(context).bottom +
            AppKeyboardInset.scrollContentBottomOf(context);
        final isNarrow = width < 520;
        final isWideLayout = AdsService.shouldShowSideAds(width);

        final maxCard =
            isWideLayout ? 460.0 : (isNarrow ? double.infinity : 420.0);
        final hPad = isNarrow ? 14.0 : 22.0;
        final bg = _bg(isLight);
        final sub = _sub(isLight);
        final errColor = Theme.of(context).colorScheme.error;
        final pinFields = _pinEnabled
            ? AnimatedBuilder(
                animation: _shakeCtrl,
                builder: (context, child) {
                  final t = _shakeCtrl.value;
                  final dx = _err ? (8.0 * (1 - t) * math.sin(t * 18.0)) : 0.0;
                  return Transform.translate(
                      offset: Offset(dx, 0), child: child);
                },
                child: Column(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: SixDigitPinFields(
                        controller: _pinController,
                        length: _pinLen,
                        label: _isAr ? 'رمز الدخول السريع' : 'Quick PIN',
                        labelTextAlign: TextAlign.center,
                        enabled: !_busy && _pinLockSec == 0,
                        autofocus: false,
                        hideSystemKeyboard: true,
                        onChanged: (value) {
                          if (!mounted || _busy) return;
                          final next = FastLoginService.normalizeDigits(value);
                          _pin = next;
                          _err = false;
                          if (next.length == _pinLen && _pinLockSec == 0) {
                            SigningInOverlay.show(context, isAr: _isAr);
                            unawaited(_submitPin());
                          }
                        },
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _err
                          ? Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _pinLockSec > 0
                                      ? (_isAr
                                          ? 'محظور $_pinLockSec ثانية'
                                          : 'Locked for $_pinLockSec s')
                                      : (_isAr
                                          ? 'رمز غير صحيح'
                                          : 'Wrong passcode'),
                                  key: const ValueKey('err'),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: errColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox(height: 22, key: ValueKey('noerr')),
                    ),
                  ],
                ),
              )
            : const SizedBox.shrink();

        final passwordBlock = _passwordMode
            ? AnimatedBuilder(
                animation: _shakeCtrl,
                builder: (context, child) {
                  final t = _shakeCtrl.value;
                  final dx = _err ? (8.0 * (1 - t) * math.sin(t * 18.0)) : 0.0;
                  return Transform.translate(
                      offset: Offset(dx, 0), child: child);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _err
                              ? errColor
                              : (isLight
                                  ? const Color(0xFFD1D5DB)
                                  : const Color(0xFF2A355A)),
                        ),
                        color: isLight ? Colors.white : const Color(0xFF141722),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: CapsAwarePasswordField(
                        controller: _passwordCtrl,
                        focusNode: _passwordFocus,
                        obscureText: _obscure,
                        onToggleObscure: () =>
                            setState(() => _obscure = !_obscure),
                        enabled: !_busy,
                        isAr: _isAr,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submitPassword(),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: _isAr ? 'كلمة المرور' : 'Password',
                        ),
                      ),
                    ),
                    if (_err) ...[
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isAr ? 'كلمة المرور غير صحيحة' : 'Wrong password',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: errColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _busy ? null : _submitPassword,
                      style: FilledButton.styleFrom(
                        backgroundColor: _brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        _isAr ? 'فتح الجلسة' : 'Unlock session',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
              )
            : const SizedBox.shrink();

        final bioOnlyBlock = (!_pinEnabled && _showBio && !_passwordMode)
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(28),
                        onTap:
                            _busy ? null : () => _tryBiometric(fromAuto: false),
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _accentBio.withValues(alpha: 0.12),
                            border: Border.all(
                              color: _accentBio.withValues(alpha: 0.55),
                              width: 2.2,
                            ),
                          ),
                          child: Icon(
                            _bioIcon(),
                            size: 56,
                            color: _accentBio,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _bioHint(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: sub,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _accentBio,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                      ),
                      onPressed:
                          _busy ? null : () => _tryBiometric(fromAuto: false),
                      icon: Icon(_bioIcon()),
                      label: Text(
                        _bioPrimaryLabel(),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
              )
            : const SizedBox.shrink();

        return PopScope(
          canPop: false,
          child: UnscaledTextScope(
            child: Directionality(
              textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
              child: ScrollConfiguration(
                behavior: const AqarAuthScrollBehavior(),
                child: Scaffold(
                  backgroundColor: bg,
                  resizeToAvoidBottomInset: false,
                  body: AppKeyboardStableScope(
                    child: SafeArea(
                      child: Row(
                        textDirection:
                            _isAr ? TextDirection.rtl : TextDirection.ltr,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Padding(
                                  padding:
                                      EdgeInsets.fromLTRB(hPad, 8, hPad, 6),
                                  child: ConstrainedBox(
                                    constraints:
                                        BoxConstraints(maxWidth: maxCard),
                                    child: AuthTopChrome(
                                      snapshot: _methodSnapshot.copyWith(
                                        hasKnownUser:
                                            _displayName.trim().isNotEmpty ||
                                                (_username ?? '').isNotEmpty,
                                        preferPassword: _passwordMode,
                                      ),
                                      busy: _busy,
                                      onSelect: (kind) {
                                        unawaited(
                                          OccasionThemeCatalog.noteLoginMethod(
                                              kind.name),
                                        );
                                        switch (kind) {
                                          case LoginMethodKind.password:
                                            unawaited(
                                                _switchToPasswordSurface());
                                            break;
                                          case LoginMethodKind.nafath:
                                            unawaited(_startNafathFromLock());
                                            break;
                                          case LoginMethodKind.pin:
                                          case LoginMethodKind.face:
                                          case LoginMethodKind.fingerprint:
                                            unawaited(
                                                _switchToBiometricSurface());
                                            break;
                                          case LoginMethodKind.anotherUser:
                                            unawaited(_leaveForAnotherUser());
                                            break;
                                        }
                                      },
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: AppKeyboardPad(
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        return ScrollConfiguration(
                                          behavior:
                                              ScrollConfiguration.of(context)
                                                  .copyWith(
                                            scrollbars: false,
                                            overscroll: false,
                                          ),
                                          child: SingleChildScrollView(
                                            physics:
                                                const ClampingScrollPhysics(),
                                            keyboardDismissBehavior:
                                                ScrollViewKeyboardDismissBehavior
                                                    .manual,
                                            padding: EdgeInsets.fromLTRB(
                                              hPad,
                                              0,
                                              hPad,
                                              20 + bottomInset,
                                            ),
                                            child: ConstrainedBox(
                                              constraints: BoxConstraints(
                                                minHeight:
                                                    constraints.maxHeight,
                                                maxWidth: maxCard,
                                              ),
                                              child: Center(
                                                child: ConstrainedBox(
                                                  constraints: BoxConstraints(
                                                      maxWidth: maxCard),
                                                  child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      const LoginBrandHero(),
                                                      const SizedBox(
                                                          height: 12),
                                                      LoginKnownUserHero(
                                                        isAr: _isAr,
                                                        displayName:
                                                            _displayName,
                                                        accent: _brand,
                                                        compact: isNarrow,
                                                        showPasswordPrompt:
                                                            _passwordMode,
                                                        welcomeText: _isAr
                                                            ? 'مرحباً بك'
                                                            : 'Welcome',
                                                        tradeName: AppRoleHelper
                                                            .isOrgEntity(
                                                          _accountType,
                                                        ),
                                                        roleLabel: _accountType
                                                                .isEmpty
                                                            ? null
                                                            : ChatPeerService
                                                                .accountTypeLabel(
                                                                _accountType,
                                                                _isAr,
                                                              ),
                                                      ),
                                                      const SizedBox(
                                                          height: 16),
                                                      if (_passwordMode) ...[
                                                        passwordBlock,
                                                      ] else if (_pinEnabled) ...[
                                                        pinFields,
                                                        const SizedBox(
                                                            height: 14),
                                                        _quickPinKeypad(),
                                                      ] else ...[
                                                        bioOnlyBlock,
                                                      ],
                                                      const SizedBox(height: 4),
                                                      if (!_passwordMode &&
                                                          (_pinEnabled ||
                                                              _showBio))
                                                        TextButton(
                                                          onPressed: _busy
                                                              ? null
                                                              : _forgotPasscode,
                                                          child: FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            child: Text(
                                                              _isAr
                                                                  ? 'نسيت رمز الدخول؟'
                                                                  : 'Forgot passcode?',
                                                              maxLines: 1,
                                                              softWrap: false,
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: _brand,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isWideLayout)
                            SizedBox(
                              width: (width * 0.46).clamp(400.0, 720.0),
                              child: AuthAdsPanel(isAr: _isAr),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
