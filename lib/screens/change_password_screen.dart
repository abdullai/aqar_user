// lib/screens/change_password_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/auth/password_change_hold.dart';
import '../core/auth/safe_sign_out_service.dart';
import '../services/fast_login_service.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/gestures/app_keyboard_stable.dart';
import '../core/input/password_arabic_script_guard.dart';
import '../l10n/app_localizations.dart';
import '../main.dart' show langNotifier, themeModeNotifier, suspendAutoLock;
import '../widgets/app_logo_loading.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/caps_aware_password_field.dart';
import '../widgets/field_group_frame.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// تغيير كلمة المرور للمستخدم المسجّل دخوله (بدون رابط استعادة).
class ChangePasswordScreen extends StatefulWidget {
  /// عضو فريق: إجبار التغيير بعد أول دخول (لا رجوع حتى النجاح).
  final bool mandatoryTeamReset;
  final VoidCallback? onMandatorySuccess;

  const ChangePasswordScreen({
    super.key,
    this.mandatoryTeamReset = false,
    this.onMandatorySuccess,
  });

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  static const Color _bankColor = Color(0xFF0F766E);

  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _obscure3 = true;
  bool _busy = false;
  DateTime? _lastPasswordArabicDialogAt;

  bool get _isAr => langNotifier.value != 'en';
  bool get _isLight => themeModeNotifier.value == ThemeMode.light;

  Color get _pageBg =>
      _isLight ? const Color(0xFFF5F7FA) : const Color(0xFF071210);
  Color get _fieldFill => _isLight ? Colors.white : const Color(0xFF0F1425);
  Color get _fieldBorder =>
      _isLight ? const Color(0xFFE5E7EB) : const Color(0xFF2A355A);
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

  @override
  void initState() {
    super.initState();
    // تنبيه Chrome لكلمة المرور لا يجب أن يفعّل قفل/خروج الخلفية.
    suspendAutoLock.value = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Supabase.instance.client.auth.currentUser == null) {
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  void dispose() {
    suspendAutoLock.value = false;
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = AppLocalizations.of(context)!;
    final email = Supabase.instance.client.auth.currentUser?.email?.trim();
    if (email == null || email.isEmpty) {
      AppNotice.offer(context, 
        SnackBar(content: Text(t.changePasswordFailed)),
      );
      return;
    }

    final cur = _current.text.trim();
    final n1 = _next.text.trim();
    final n2 = _confirm.text.trim();

    if (cur.isEmpty || n1.isEmpty || n2.isEmpty) {
      AppNotice.offer(context, 
        SnackBar(content: Text(t.allFieldsRequired)),
      );
      return;
    }
    if (n1.length < 8) {
      AppNotice.offer(context, 
        SnackBar(content: Text(t.passwordTooShort)),
      );
      return;
    }
    if (n1 != n2) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(_isAr
              ? 'كلمتا المرور الجديدتان غير متطابقتين'
              : 'New passwords do not match'),
        ),
      );
      return;
    }
    if (n1 == cur) {
      AppNotice.offer(context, 
        SnackBar(content: Text(_samePasswordMessage)),
      );
      return;
    }

    setState(() => _busy = true);
    PasswordChangeHold.begin();
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: cur,
      );
    } on AuthException catch (_) {
      PasswordChangeHold.end();
      if (!mounted) return;
      setState(() => _busy = false);
      AppNotice.offer(context, 
        SnackBar(content: Text(t.wrongCurrentPassword)),
      );
      return;
    } catch (_) {
      PasswordChangeHold.end();
      if (!mounted) return;
      setState(() => _busy = false);
      AppNotice.offer(context, 
        SnackBar(content: Text(t.wrongCurrentPassword)),
      );
      return;
    }

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: n1),
      );
      if (widget.mandatoryTeamReset) {
        try {
          await Supabase.instance.client
              .rpc('clear_must_change_password_after_auth');
        } catch (_) {}
      }
      if (!mounted) {
        PasswordChangeHold.end();
        return;
      }
      if (mounted) setState(() => _busy = false);
      if (widget.mandatoryTeamReset) {
        PasswordChangeHold.end();
        widget.onMandatorySuccess?.call();
        return;
      }
      final leave = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return AlertDialog(
            title: Text(
              _isAr ? 'تم تغيير كلمة المرور' : 'Password changed',
            ),
            content: Text(
              _isAr
                  ? 'يمكنك الاستمرار في هذه الجلسة، أو تسجيل الخروج لتجربة كلمة المرور الجديدة.'
                  : 'You can stay in this session, or sign out to try the new password.',
            ),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(_isAr ? 'الاستمرار' : 'Continue'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(_isAr ? 'خروج' : 'Sign out'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
      PasswordChangeHold.end();
      if (!mounted) return;
      if (leave == true) {
        if (await FastLoginService.hasAnyLockEnabled()) {
          if (!mounted) return;
          SafeSignOutService.lockAndNavigateToFastLogin(context);
        } else {
          await SafeSignOutService.signOutAndNavigateToLogin(context);
        }
        return;
      }
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      PasswordChangeHold.end();
      if (!mounted) return;
      setState(() => _busy = false);
      AppNotice.offer(context, 
        SnackBar(content: Text(_passwordFailureMessage(e.message))),
      );
    } catch (e) {
      PasswordChangeHold.end();
      if (!mounted) return;
      setState(() => _busy = false);
      AppNotice.offer(context, 
        SnackBar(content: Text(t.changePasswordFailed)),
      );
    }
  }

  String get _samePasswordMessage => _isAr
      ? 'يجب أن تختلف كلمة المرور الجديدة عن كلمة المرور الحالية.'
      : 'The new password must be different from the current password.';

  String _passwordFailureMessage(String raw) {
    final message = raw.toLowerCase();
    if (message.contains('different') && message.contains('password')) {
      return _samePasswordMessage;
    }
    if (message.contains('weak') ||
        message.contains('pwned') ||
        message.contains('password should be at least') ||
        message.contains('at least')) {
      return _isAr
          ? 'كلمة المرور الجديدة قصيرة أو غير قوية. استخدم 8 أحرف على الأقل.'
          : 'The new password is too short or too weak. Use at least 8 characters.';
    }
    return _isAr
        ? 'تعذر تغيير كلمة المرور. حاول مرة أخرى.'
        : 'Could not change the password. Try again.';
  }

  InputDecoration _dec(String hint) {
    return InputDecoration(
      hintText: hint,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: _fieldBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _bankColor, width: 2),
      ),
      fillColor: _fieldFill,
      filled: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeModeNotifier,
        builder: (context, _, __) {
          final scaffold = Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: _pageBg,
            appBar: AppBar(
              automaticallyImplyLeading: false,
              leading: widget.mandatoryTeamReset
                  ? null
                  : AppPageCloseButton(isArabic: _isAr),
              title: Text(t.changePasswordTitle),
            ),
            body: SafeArea(
              child: AppKeyboardPad(
                child: ListView(
                padding: AppKeyboardInset.scrollViewPadding(
                  context,
                  base: const EdgeInsets.all(20),
                ),
                children: [
                  FieldGroupFrame(
                    title: t.changePasswordTitle,
                    subtitle: widget.mandatoryTeamReset
                        ? t.orgMandatoryPasswordHint
                        : (_isAr
                            ? 'أدخل كلمة المرور الحالية ثم كلمة المرور الجديدة.'
                            : 'Enter your current password, then your new password.'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CapsAwarePasswordField(
                          controller: _current,
                          obscureText: _obscure1,
                          onToggleObscure: () =>
                              setState(() => _obscure1 = !_obscure1),
                          enabled: !_busy,
                          isAr: _isAr,
                          iconColor: _iconColor,
                          inputFormatters: passwordArabicGuardFormatters(
                            onArabicScriptBlocked:
                                _schedulePasswordArabicDialog,
                          ),
                          decoration: _dec(t.currentPasswordLabel),
                        ),
                        const SizedBox(height: 14),
                        CapsAwarePasswordField(
                          controller: _next,
                          obscureText: _obscure2,
                          onToggleObscure: () =>
                              setState(() => _obscure2 = !_obscure2),
                          enabled: !_busy,
                          isAr: _isAr,
                          iconColor: _iconColor,
                          inputFormatters: passwordArabicGuardFormatters(
                            onArabicScriptBlocked:
                                _schedulePasswordArabicDialog,
                          ),
                          decoration: _dec(t.newPasswordLabel),
                        ),
                        const SizedBox(height: 14),
                        CapsAwarePasswordField(
                          controller: _confirm,
                          obscureText: _obscure3,
                          onToggleObscure: () =>
                              setState(() => _obscure3 = !_obscure3),
                          enabled: !_busy,
                          isAr: _isAr,
                          iconColor: _iconColor,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_busy) _submit();
                          },
                          inputFormatters: passwordArabicGuardFormatters(
                            onArabicScriptBlocked:
                                _schedulePasswordArabicDialog,
                          ),
                          decoration: _dec(t.confirmNewPasswordLabel),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: _busy ? null : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: _bankColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child:
                                        AppLogoLoading(compact: true, size: 20),
                                  )
                                : Text(
                                    t.savePassword,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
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
          final stableScaffold = AppKeyboardStableScope(child: scaffold);
          if (widget.mandatoryTeamReset) {
            return PopScope(
              canPop: false,
              child: stableScaffold,
            );
          }
          return stableScaffold;
        },
      ),
    );
  }
}
