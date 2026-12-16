import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aqar_user/main.dart'; // themeModeNotifier + langNotifier + recoveryFlowNotifier
import 'package:aqar_user/services/auth_service.dart';
import 'package:aqar_user/widgets/app_logo_loading.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/gestures/app_keyboard_stable.dart';
import '../core/branding/branding_logo_image.dart';
import 'package:aqar_user/widgets/field_group_frame.dart';
import 'package:aqar_user/l10n/app_localizations.dart';
import 'package:aqar_user/services/fast_login_service.dart';

import '../core/input/password_arabic_script_guard.dart';
import '../core/input/saudi_input_formatters.dart';
import '../core/auth/web_auth_exit_history.dart';
import '../widgets/caps_aware_password_field.dart';
import '../widgets/auth_top_chrome.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  static const Color _bankColor = Color(0xFF0F766E);

  // Step A: request reset (by username/national id)
  final TextEditingController _usernameCtrl = TextEditingController();
  final FocusNode _usernameFocus = FocusNode();

  // Step B: set new password (recovery session)
  final TextEditingController _p1 = TextEditingController();
  final TextEditingController _p2 = TextEditingController();
  final FocusNode _p1Focus = FocusNode();
  final FocusNode _p2Focus = FocusNode();

  bool _busy = false;
  String? _err;
  String? _ok;

  bool _hasRecoverySession = false;
  DateTime? _lastPasswordArabicDialogAt;

  bool _obscure1 = true;
  bool _obscure2 = true;

  // to log security events after password change
  String? _recoveryUsername;

  StreamSubscription<AuthState>? _authSub;

  // ✅ Internet guard
  bool get _isAr => langNotifier.value != 'en';
  ThemeMode get _currentTheme => themeModeNotifier.value;
  bool get _isLight => _currentTheme == ThemeMode.light;

  Color get _pageBg =>
      _isLight ? const Color(0xFFF5F7FA) : const Color(0xFF071210);
  Color get _textPrimary => _isLight ? const Color(0xFF0B1220) : Colors.white;
  Color get _textSecondary =>
      _isLight ? const Color(0xFF5B6475) : const Color(0xFFB8C0D4);
  Color get _fieldFill => _isLight ? Colors.white : const Color(0xFF0F1425);
  Color get _fieldBorder =>
      _isLight ? const Color(0xFFE5E7EB) : const Color(0xFF2A355A);
  Color get _hintColor =>
      _isLight ? const Color(0xFF64748B) : const Color(0xFFCBD5E1);
  Color get _iconColor =>
      _isLight ? const Color(0xFF64748B) : const Color(0xFFCBD5E1);

  void _schedulePasswordArabicDialog() {
    final n = DateTime.now();
    if (_lastPasswordArabicDialogAt != null &&
        n.difference(_lastPasswordArabicDialogAt!) <
            const Duration(milliseconds: 900)) {
      return;
    }
    _lastPasswordArabicDialogAt = n;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showPasswordArabicNotAllowedDialog(context, isAr: _isAr);
    });
  }

  static const String _kRecoveryUsernameKey = 'recovery_username';

  @override
  void initState() {
    super.initState();

    // ✅ نحن داخل Recovery flow طالما فتحنا هذه الصفحة
    recoveryFlowNotifier.value = true;

    // ✅ Subscribe so when web session gets activated from URL
    final sb = Supabase.instance.client;
    _authSub = sb.auth.onAuthStateChange.listen((data) async {
      final event = data.event;

      if (event == AuthChangeEvent.passwordRecovery ||
          event == AuthChangeEvent.signedIn ||
          event == AuthChangeEvent.tokenRefreshed) {
        await _syncRecoverySessionState();
        if (!mounted) return;
        setState(() {});
        if (_hasRecoverySession) {
          _p1Focus.requestFocus();
        }
      }

      if (event == AuthChangeEvent.signedOut) {
        _hasRecoverySession = false;
        if (!mounted) return;
        setState(() {});
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // ✅ 1) Web: activate session from URL (recovery link)
      await _bootstrapRecoveryFromUrlIfWeb();

      // ✅ 2) update session state
      await _syncRecoverySessionState();

      // ✅ 3) read stored username
      await _loadRecoveryUsername();

      if (!mounted) return;

      if (_hasRecoverySession) {
        _p1Focus.requestFocus();
      } else {
        _usernameFocus.requestFocus();
      }

      setState(() {});
    });

    _usernameCtrl.addListener(() {
      final normalized = AuthService.normalizeNumbers(_usernameCtrl.text);
      if (_usernameCtrl.text != normalized) {
        _usernameCtrl.text = normalized;
        _usernameCtrl.selection =
            TextSelection.collapsed(offset: normalized.length);
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();

    _usernameCtrl.dispose();
    _usernameFocus.dispose();

    _p1.dispose();
    _p2.dispose();
    _p1Focus.dispose();
    _p2Focus.dispose();

    super.dispose();
  }

  // =========================
  // Internet guard
  // =========================

  // =========================
  // Storage + security log
  // =========================

  Future<void> _loadRecoveryUsername() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString(_kRecoveryUsernameKey);
      _recoveryUsername = (v == null || v.trim().isEmpty) ? null : v.trim();
    } catch (_) {
      _recoveryUsername = null;
    }
  }

  Future<void> _saveRecoveryUsername(String username) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kRecoveryUsernameKey, username);
      _recoveryUsername = username;
    } catch (_) {}
  }

  Future<void> _clearRecoveryUsername() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_kRecoveryUsernameKey);
    } catch (_) {}
    _recoveryUsername = null;
  }

  Future<void> _clearRememberedLoginAfterPasswordReset() async {
    await FastLoginService.clearAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('username');
    await prefs.remove('rememberDisplayName');
    await prefs.setBool('rememberMe', false);
  }

  void _returnToLogin() {
    WebAuthExitHistory.replaceLoginUrl(clearRecoveryQuery: true);
    Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
  }

  String _passwordUpdateError(AuthException error) {
    final message = error.message.toLowerCase();
    if (message.contains('different') && message.contains('password')) {
      return _isAr
          ? 'يجب أن تختلف كلمة المرور الجديدة عن كلمة المرور الحالية.'
          : 'The new password must be different from your current password.';
    }
    if (message.contains('weak') || message.contains('password should')) {
      return _isAr
          ? 'كلمة المرور غير قوية بما يكفي. اختر كلمة مرور أقوى.'
          : 'The password is not strong enough. Choose a stronger password.';
    }
    return _isAr
        ? 'تعذر تحديث كلمة المرور. حاول مرة أخرى.'
        : 'Could not update the password. Please try again.';
  }

  Future<void> _logSecurity({
    required String action,
    required bool success,
    String? details,
  }) async {
    final u = _recoveryUsername?.trim();
    if (u == null || u.isEmpty) return;

    try {
      final sb = Supabase.instance.client;
      if (sb.auth.currentSession == null) return;
      await sb.rpc(
        'log_security_event',
        params: {
          'p_username': u,
          'p_action': action,
          'p_success': success, // ✅ bool
          'p_details': (details ?? '').toString(), // ✅ لا null
        },
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      // تجاهل حتى لا تتعطل الشاشة
    }
  }

  // =========================
  // Recovery session state
  // =========================

  Future<void> _syncRecoverySessionState() async {
    final sb = Supabase.instance.client;
    _hasRecoverySession = sb.auth.currentSession != null;
  }

  Future<void> _bootstrapRecoveryFromUrlIfWeb() async {
    if (!kIsWeb) return;

    final sb = Supabase.instance.client;
    if (sb.auth.currentSession != null) return;

    try {
      final uri = Uri.base;
      await sb.auth.getSessionFromUrl(uri);
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('Error activating recovery session: $e');
      }
    }
  }

  bool _looksLikeUsername10(String s) => RegExp(r'^\d{10}$').hasMatch(s);

  // =========================
  // Actions
  // =========================

  Future<void> _requestResetByUsername() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = null;
      _ok = null;
    });

    final raw = _usernameCtrl.text.trim();
    final normalized = AuthService.normalizeNumbers(raw).trim();

    if (!_looksLikeUsername10(normalized)) {
      setState(() {
        _busy = false;
        _err = _isAr
            ? 'أدخل رقم الهوية/الإقامة الصحيح (10 أرقام).'
            : 'Enter a valid ID/Iqama (10 digits).';
      });
      return;
    }

    try {
      final lang = langNotifier.value == 'en' ? 'en' : 'ar';

      await _saveRecoveryUsername(normalized);

      final res = await AuthService.sendResetPasswordEmail(
        username: normalized,
        lang: lang,
        redirectTo: AuthService.passwordRecoveryRedirectUrl(),
      );

      if (!mounted) return;

      setState(() {
        _busy = false;
        if (!res.ok) {
          _err = res.message.isEmpty
              ? (_isAr
                  ? 'فشل إرسال رابط الاستعادة.'
                  : 'Failed to send recovery link.')
              : res.message;
        } else {
          _ok = _isAr
              ? 'تم إرسال رابط الاستعادة إلى بريدك الإلكتروني. الرجاء فتح أحدث رسالة بريدية واتباع التعليمات.'
              : 'Recovery link has been sent to your email. Please open the latest email message and follow the instructions.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = _isAr
            ? 'حدث خطأ أثناء طلب استعادة كلمة المرور: $e'
            : 'Error while requesting password reset: $e';
      });
    }
  }

  Future<void> _saveNewPassword() async {
    setState(() {
      _busy = true;
      _err = null;
      _ok = null;
    });

    final a = _p1.text.trim();
    final b = _p2.text.trim();

    if (a.isEmpty || b.isEmpty) {
      setState(() {
        _busy = false;
        _err = _isAr
            ? 'الرجاء إدخال كلمة المرور مرتين.'
            : 'Please enter the password twice.';
      });
      return;
    }
    if (a != b) {
      setState(() {
        _busy = false;
        _err =
            _isAr ? 'كلمتا المرور غير متطابقتين.' : 'Passwords do not match.';
      });
      return;
    }
    if (a.length < 8) {
      setState(() {
        _busy = false;
        _err = _isAr
            ? 'كلمة المرور يجب أن تتكون من 8 أحرف على الأقل.'
            : 'Password must be at least 8 characters long.';
      });
      return;
    }

    try {
      final sb = Supabase.instance.client;

      if (sb.auth.currentSession == null) {
        setState(() {
          _busy = false;
          _err = _isAr
              ? 'لا توجد جلسة استعادة نشطة. الرجاء فتح رابط الاستعادة من البريد الإلكتروني أولاً.'
              : 'No active recovery session. Please open the recovery link from email first.';
        });
        return;
      }

      await sb.auth.updateUser(UserAttributes(password: a));

      await _logSecurity(
        action: 'password_changed_via_recovery',
        success: true,
      );

      if (!mounted) return;

      setState(() {
        _busy = false;
        _ok = _isAr
            ? 'تم تغيير كلمة المرور بنجاح. يمكنك تسجيل الدخول الآن.'
            : 'Password changed successfully. You can sign in now.';
      });

      await Future.delayed(const Duration(milliseconds: 500));
      await _clearRememberedLoginAfterPasswordReset();
      await sb.auth.signOut();

      recoveryFlowNotifier.value = false;
      await _clearRecoveryUsername();

      if (!mounted) return;
      _returnToLogin();
    } on AuthException catch (e) {
      await _logSecurity(
        action: 'password_change_failed_via_recovery',
        success: false,
        details: e.message,
      );
      setState(() {
        _busy = false;
        _err = _passwordUpdateError(e);
      });
    } catch (e) {
      await _logSecurity(
        action: 'password_change_failed_via_recovery',
        success: false,
        details: e.toString(),
      );
      setState(() {
        _busy = false;
        _err = _isAr
            ? 'حدث خطأ غير متوقع أثناء تحديث كلمة المرور.'
            : 'An unexpected error occurred while updating the password.';
      });
    }
  }

  // =========================
  // UI helpers
  // =========================

  double _hintFontSize(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    const base = 14.0;
    final f = w / 390.0;
    return (base * f).clamp(11.0, 14.0);
  }

  InputDecoration _dec(
    BuildContext context, {
    required String hint,
    required IconData icon,
    Widget? suffix,
    bool hideCounter = true,
  }) {
    final hintSize = _hintFontSize(context);
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 1,
      hintStyle: TextStyle(
        color: _hintColor,
        fontWeight: FontWeight.w800,
        fontSize: hintSize,
        overflow: TextOverflow.ellipsis,
      ),
      counterText: hideCounter ? '' : null,
      prefixIcon: Icon(icon, color: _iconColor, size: 22),
      suffixIcon: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: _fieldBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _bankColor, width: 2.0),
      ),
      fillColor: _fieldFill,
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  // =========================
  // Build
  // =========================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeModeNotifier,
        builder: (context, _, __) {
          return AppKeyboardStableScope(
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              backgroundColor: _pageBg,
              body: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: const AuthTopChrome(appearanceOnly: true),
                        ),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                      builder: (context, c) {
                        final w = c.maxWidth;
                        final h = c.maxHeight;
                        final allowScroll =
                            h < 760 || AppKeyboardInset.isOpen(context);
                        final maxWidth = (w >= 700) ? 560.0 : 600.0;

                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: _card(
                              context,
                              maxWidth: maxWidth,
                              allowScroll: allowScroll,
                            ),
                          ),
                        );
                      },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _card(
    BuildContext context, {
    required double maxWidth,
    required bool allowScroll,
  }) {
    final t = AppLocalizations.of(context)!;
    final cardColor = _isLight
        ? Colors.white.withValues(alpha: 0.98)
        : const Color(0xFF171A22).withValues(alpha: 0.98);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHeader(),
        const SizedBox(height: 20),
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: _bankColor.withValues(alpha: 0.1),
            border: Border.all(
              color: _bankColor.withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: const BrandingLogoImage(
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              errorIcon: appGlyph(Icons.lock_reset_rounded),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          _hasRecoverySession
              ? (_isAr ? 'تعيين كلمة مرور جديدة' : 'Set a new password')
              : (_isAr ? 'استعادة كلمة المرور' : 'Reset password'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _hasRecoverySession
              ? (_isAr
                  ? 'الرجاء إدخال كلمة مرور جديدة لحسابك'
                  : 'Please enter a new password for your account')
              : (_isAr
                  ? 'سيتم إرسال رابط استعادة إلى البريد الإلكتروني المرتبط برقم الهوية/الإقامة'
                  : 'A recovery link will be sent to the email linked to your ID/Iqama'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        FieldGroupFrame(
          title: _hasRecoverySession
              ? (_isAr ? 'كلمة المرور الجديدة' : 'New password')
              : t.fieldGroupCredentialsTitle,
          subtitle: _hasRecoverySession
              ? (_isAr
                  ? 'اختر كلمة مرور قوية (8 أحرف على الأقل)'
                  : 'Choose a strong password (8+ characters)')
              : t.fieldGroupCredentialsSubtitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_hasRecoverySession) ...[
                _buildNewPasswordField(
                  controller: _p1,
                  focusNode: _p1Focus,
                  label: _isAr
                      ? 'كلمة المرور الجديدة (8 أحرف+)'
                      : 'New password (8+ chars)',
                  obscure: _obscure1,
                  onToggle: () => setState(() => _obscure1 = !_obscure1),
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _p2Focus.requestFocus(),
                ),
                const SizedBox(height: 12),
                _buildNewPasswordField(
                  controller: _p2,
                  focusNode: _p2Focus,
                  label: _isAr ? 'تأكيد كلمة المرور' : 'Confirm password',
                  obscure: _obscure2,
                  onToggle: () => setState(() => _obscure2 = !_obscure2),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveNewPassword(),
                ),
              ] else ...[
                _buildUsernameField(),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_err != null) _messageBox(text: _err!, isError: true),
        if (_ok != null) _messageBox(text: _ok!, isError: false),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _bankColor,
              foregroundColor: Colors.white,
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _busy
                ? null
                : (_hasRecoverySession
                    ? _saveNewPassword
                    : _requestResetByUsername),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _busy
                  ? Row(
                      key: const ValueKey('busy'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: AppLogoLoading(compact: true, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _isAr ? 'جاري المعالجة...' : 'Processing...',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      _hasRecoverySession
                          ? (_isAr ? 'حفظ كلمة المرور' : 'Save password')
                          : (_isAr
                              ? 'إرسال رابط الاستعادة'
                              : 'Send recovery link'),
                      key: const ValueKey('text'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final sb = Supabase.instance.client;
                      await sb.auth.signOut();
                      recoveryFlowNotifier.value = false;
                      await _clearRecoveryUsername();
                      if (!mounted) return;
                      _returnToLogin();
                    },
              child: Text(
                _isAr ? 'العودة لتسجيل الدخول' : 'Back to sign in',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: _bankColor,
                  fontSize: 14,
                ),
              ),
            ),
            if (!_hasRecoverySession)
              TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() {
                          _err = null;
                          _ok = null;
                        });
                        await _bootstrapRecoveryFromUrlIfWeb();
                        await _syncRecoverySessionState();
                        await _loadRecoveryUsername();
                        if (!mounted) return;
                        setState(() {});
                        if (_hasRecoverySession) _p1Focus.requestFocus();
                      },
                child: Text(
                  _isAr ? 'تحديث' : 'Refresh',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _textSecondary,
                    fontSize: 14,
                  ),
                ),
              ),
          ],
        ),
      ],
    );

    final child = Padding(
      padding: const EdgeInsets.all(20),
      child: allowScroll
          ? SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.only(
                bottom: AppKeyboardInset.scrollContentBottomOf(context),
              ),
              child: content,
            )
          : content,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Card(
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        color: cardColor,
        child: child,
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isLight ? const Color(0xFFF8FAFC) : const Color(0xFF0F1425),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isLight ? const Color(0xFFE2E8F0) : const Color(0xFF2A355A),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _bankColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.lock_rounded,
              color: _bankColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isAr ? 'أمان الحساب' : 'Account Security',
                  style: TextStyle(
                    color: _textPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _isAr ? 'إدارة كلمة المرور' : 'Password Management',
                  style: TextStyle(
                    color: _textSecondary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageBox({required String text, required bool isError}) {
    final bgColor = isError ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4);
    final borderColor =
        isError ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0);
    final textColor =
        isError ? const Color(0xFF991B1B) : const Color(0xFF166534);
    final iconColor =
        isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            isError ? appGlyph(Icons.warning_amber_rounded) : Icons.check_circle_rounded,
            color: iconColor,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsernameField() {
    return AqarTextField(
      controller: _usernameCtrl,
      focusNode: _usernameFocus,
      keyboardType: TextInputType.number,
      inputFormatters: [
        const ArabicDigitsToLatinFormatter(),
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ],
      maxLength: 10,
      textInputAction: TextInputAction.done,
      onChanged: (value) {
        final digits = AuthService.normalizeNumbers(value)
            .replaceAll(RegExp(r'\D'), '');
        if (digits.length == 10 && !_busy) {
          unawaited(_requestResetByUsername());
        }
      },
      onSubmitted: (_) => _requestResetByUsername(),
      style: TextStyle(
        color: _textPrimary,
        fontWeight: FontWeight.w900,
        fontSize: 15,
      ),
      decoration: _dec(
        context,
        hint: _isAr
            ? 'رقم الهوية/الإقامة (10 أرقام)'
            : 'Saudi ID/Iqama (10 digits)',
        icon: Icons.badge_outlined,
        hideCounter: true,
      ),
    );
  }

  Widget _buildNewPasswordField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
  }) {
    return CapsAwarePasswordField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      onToggleObscure: onToggle,
      isAr: _isAr,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      inputFormatters: passwordArabicGuardFormatters(
        onArabicScriptBlocked: _schedulePasswordArabicDialog,
      ),
      style: TextStyle(
        color: _textPrimary,
        fontWeight: FontWeight.w900,
        fontSize: 15,
      ),
      decoration: _dec(
        context,
        hint: label,
        icon: Icons.lock_outline,
      ),
    );
  }
}
