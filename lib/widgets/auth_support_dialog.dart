import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/compliance/platform_compliance_config.dart';
import '../core/gestures/app_keyboard_popups.dart';
import '../core/support/support_whatsapp_config.dart';
import '../core/utils/phone_display.dart';
import 'aqar_text_field.dart';
import 'app_page_close_button.dart';
import 'support/support_contact_actions.dart';

class AuthSupportDialog {
  AuthSupportDialog._();

  static const Color _bank = Color(0xFF0F766E);

  static Future<void> show(BuildContext context, {required bool isAr}) {
    return showAppDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: _bank.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.support_agent_rounded,
                        color: _bank,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isAr ? 'كيف نساعدك؟' : 'How can we help?',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            isAr
                                ? 'اختر القناة الأنسب وسنوصلك بالدعم مباشرة'
                                : 'Choose the best way to reach support',
                            style: TextStyle(
                              color:
                                  Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppPageCloseButton(
                      isArabic: isAr,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 430;
                    final actions = [
                      _ActionCard(
                        icon: Icons.auto_awesome_rounded,
                        title: _inAppTitle(isAr),
                        subtitle: _inAppSubtitle(isAr),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(_showInAppHelp(context, isAr: isAr));
                        },
                      ),
                      _ActionCard(
                        icon: Icons.chat_bubble_rounded,
                        title: isAr ? 'واتساب' : 'WhatsApp',
                        subtitle: isAr
                            ? 'محادثة مباشرة مع فريق الدعم'
                            : 'Chat directly with support',
                        accent: const Color(0xFF25D366),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(_showWhatsAppChooser(context, isAr: isAr));
                        },
                      ),
                      _ActionCard(
                        icon: Icons.confirmation_number_outlined,
                        title: isAr ? 'فتح تذكرة' : 'Open ticket',
                        subtitle: isAr
                            ? 'أرسل طلباً وتابع المرجع'
                            : 'Submit and track your request',
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(_showTicket(context, isAr: isAr));
                        },
                      ),
                      _ActionCard(
                        icon: Icons.alternate_email_rounded,
                        title: isAr ? 'البريد الإلكتروني' : 'Email',
                        subtitle: PlatformComplianceConfig.supportEmail(),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(
                            SupportEmailTile.openMailto(
                              context: context,
                              email: PlatformComplianceConfig.supportEmail(),
                              subject: isAr
                                  ? 'طلب دعم فني'
                                  : 'Technical support request',
                            ),
                          );
                        },
                      ),
                    ];
                    return GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: narrow ? 1 : 2,
                      childAspectRatio: narrow ? 3.5 : 1.75,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      children: actions,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _inAppTitle(bool isAr) {
    if (kIsWeb) return isAr ? 'المساعدة داخل المتصفح' : 'Help in browser';
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux) {
      return isAr ? 'المساعدة داخل البرنامج' : 'Help in app';
    }
    return isAr ? 'المساعدة داخل التطبيق' : 'In-app help';
  }

  static String _inAppSubtitle(bool isAr) => isAr
      ? 'إرشادات ذكية لمشكلات تسجيل الدخول والحساب'
      : 'Smart guidance for sign-in and account issues';

  static Future<void> _showInAppHelp(
    BuildContext context, {
    required bool isAr,
  }) {
    return showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.auto_awesome_rounded, color: _bank, size: 34),
        title: Text(
          isAr ? 'مساعد الحساب الذكي' : 'Smart account assistant',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HelpItem(
                  icon: Icons.badge_outlined,
                  title: isAr ? 'تعذر تسجيل الدخول' : 'Cannot sign in',
                  body: isAr
                      ? 'تحقق من رقم الهوية من 10 أرقام، ثم جرّب نفاذ إذا كان حسابك مرتبطاً ومتحققاً.'
                      : 'Check your 10-digit ID, then try Nafath if your account is verified and linked.',
                ),
                _HelpItem(
                  icon: Icons.lock_reset_rounded,
                  title: isAr ? 'نسيت كلمة المرور' : 'Forgot password',
                  body: isAr
                      ? 'استخدم استعادة كلمة المرور من شاشة الدخول وافتح أحدث رابط يصل إلى بريدك.'
                      : 'Use password recovery and open the latest link sent to your email.',
                ),
                _HelpItem(
                  icon: Icons.wifi_off_rounded,
                  title: isAr ? 'مشكلة في الاتصال' : 'Connection issue',
                  body: isAr
                      ? 'جرّب شبكة أخرى، وتحقق من الوقت والتاريخ في الجهاز، ثم أعد المحاولة.'
                      : 'Try another network, check device date and time, then retry.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isAr ? 'إغلاق' : 'Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              unawaited(_showTicket(context, isAr: isAr));
            },
            icon: const Icon(Icons.confirmation_number_outlined),
            label: Text(isAr ? 'الطلب ما زال يحتاج دعم' : 'I still need support'),
          ),
        ],
      ),
    );
  }

  static Future<void> _showWhatsAppChooser(
    BuildContext context, {
    required bool isAr,
  }) {
    return showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.chat_bubble_rounded,
          color: Color(0xFF25D366),
          size: 34,
        ),
        title: Text(
          isAr ? 'اختر رقم واتساب' : 'Choose WhatsApp line',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final line in SupportWhatsappConfig.lines)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.chat_rounded,
                  color: Color(0xFF25D366),
                ),
                title: Text(
                  PhoneDisplay.forUi(line.display, isAr: isAr),
                  textDirection: TextDirection.ltr,
                ),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _openWhatsApp(line.e164, isAr: isAr);
                },
              ),
          ],
        ),
      ),
    );
  }

  static Future<void> _openWhatsApp(String e164, {required bool isAr}) async {
    final message = isAr
        ? 'مرحباً، أحتاج مساعدة بخصوص حسابي في التطبيق.'
        : 'Hello, I need help with my application account.';
    final uri = Uri.parse(
      'https://wa.me/$e164?text=${Uri.encodeComponent(message)}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  static Future<void> _showTicket(
    BuildContext context, {
    required bool isAr,
  }) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final subject = TextEditingController();
    final details = TextEditingController();
    final submitting = ValueNotifier<bool>(false);
    try {
      String? error;
      await showAppDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => ValueListenableBuilder<bool>(
          valueListenable: submitting,
          builder: (ctx, isSubmitting, _) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              return AlertDialog(
              title: Text(
                isAr ? 'فتح تذكرة دعم' : 'Open support ticket',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AqarTextField(
                        controller: name,
                        decoration: InputDecoration(
                          labelText: isAr ? 'الاسم' : 'Name',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AqarTextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: isAr ? 'رقم الجوال' : 'Mobile number',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AqarTextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: isAr ? 'البريد للتواصل' : 'Contact email',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AqarTextField(
                        controller: subject,
                        decoration: InputDecoration(
                          labelText: isAr ? 'عنوان المشكلة' : 'Issue title',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AqarTextField(
                        controller: details,
                        minLines: 4,
                        maxLines: 7,
                        decoration: InputDecoration(
                          labelText: isAr ? 'تفاصيل المشكلة' : 'Issue details',
                          alignLabelWithHint: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      isSubmitting ? null : () => Navigator.pop(ctx),
                  child: Text(isAr ? 'إلغاء' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final requestName = name.text.trim();
                          final requestPhone = phone.text.trim();
                          final requestEmail = email.text.trim();
                          final requestSubject = subject.text.trim();
                          final requestDetails = details.text.trim();
                          if (requestName.length < 2 ||
                              requestPhone.length < 9 ||
                              !requestEmail.contains('@') ||
                              requestSubject.length < 3 ||
                              requestDetails.length < 10) {
                            setDialogState(() {
                              error = isAr
                                  ? 'أكمل الاسم والجوال والبريد والعنوان والتفاصيل.'
                                  : 'Complete name, phone, email, title, and details.';
                            });
                            return;
                          }
                          setDialogState(() {
                            error = null;
                          });
                          submitting.value = true;
                          try {
                            final res = await Supabase.instance.client.rpc(
                              'support_submit_guest_ticket_v1',
                              params: {
                                'p_name': requestName,
                                'p_phone': requestPhone,
                                'p_email': requestEmail,
                                'p_subject': requestSubject,
                                'p_body': requestDetails,
                              },
                            );
                            final ticketId = res?.toString().trim() ?? '';
                            if (ticketId.isEmpty) {
                              throw StateError('empty_ticket_id');
                            }
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isAr
                                        ? 'تم فتح التذكرة. المرجع: ${ticketId.substring(0, ticketId.length > 8 ? 8 : ticketId.length).toUpperCase()}'
                                        : 'Ticket opened. Reference: ${ticketId.substring(0, ticketId.length > 8 ? 8 : ticketId.length).toUpperCase()}',
                                  ),
                                  duration: const Duration(seconds: 7),
                                ),
                              );
                            }
                          } catch (_) {
                            setDialogState(() {
                              error = isAr
                                  ? 'تعذر فتح التذكرة حالياً. تواصل عبر واتساب أو البريد.'
                                  : 'Could not open the ticket. Please use WhatsApp or email.';
                            });
                            submitting.value = false;
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isAr ? 'فتح التذكرة' : 'Open ticket'),
                ),
              ],
              );
            },
          ),
        ),
      );
    } finally {
      name.dispose();
      phone.dispose();
      email.dispose();
      subject.dispose();
      details.dispose();
      submitting.dispose();
    }
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent = AuthSupportDialog._bank,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 23),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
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

class _HelpItem extends StatelessWidget {
  const _HelpItem({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AuthSupportDialog._bank),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 3),
                Text(body, style: const TextStyle(height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
