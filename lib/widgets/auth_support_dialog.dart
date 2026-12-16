import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/compliance/platform_compliance_config.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/gestures/app_keyboard_popups.dart';
import '../core/platform/viewport_scroll_policy.dart';
import '../core/support/support_whatsapp_config.dart';
import '../core/utils/phone_display.dart';
import 'app_page_close_button.dart';
import 'support/support_contact_actions.dart';
import 'support/support_intake_form.dart';

class AuthSupportDialog {
  AuthSupportDialog._();

  static const Color _bank = Color(0xFF0F766E);

  static Future<void> show(BuildContext context, {required bool isAr}) {
    return showAppDialog<void>(
      context: context,
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final narrow = size.width < 520;
        return Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: narrow ? 8 : 16,
          vertical: narrow ? 8 : 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: narrow ? size.width : 560,
            maxHeight: size.height * (narrow ? 0.94 : 0.9),
          ),
          child: SingleChildScrollView(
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
                        appGlyph(Icons.support_agent_rounded),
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
                  builder: (_, constraints) {
                    final narrow = constraints.maxWidth < 430;
                    final actions = [
                      _ActionCard(
                        icon: Icons.auto_awesome_rounded,
                        title: _inAppTitle(context, isAr),
                        subtitle: _inAppSubtitle(context, isAr),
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
                          unawaited(
                            _showWhatsAppChooser(context, isAr: isAr),
                          );
                        },
                      ),
                      _ActionCard(
                        icon: Icons.confirmation_number_outlined,
                        title: isAr ? 'فتح تذكرة' : 'Open ticket',
                        subtitle: isAr
                            ? 'لحسابك أو بدون حساب، ثم تابع الرقم'
                            : 'With or without an account, then track the number',
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(_showTicket(context, isAr: isAr));
                        },
                      ),
                      _ActionCard(
                        icon: Icons.manage_search_rounded,
                        title: isAr ? 'متابعة تذكرة' : 'Follow ticket',
                        subtitle: isAr
                            ? 'برقم التذكرة أو الهوية أو الرخصة'
                            : 'By ticket, ID, or license number',
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(
                            _showTicket(context, isAr: isAr, follow: true),
                          );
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
      },
    );
  }

  /// متصفح سطح المكتب: المساعدة داخل المتصفح.
  /// تطبيق الجوال ومتصفح الجوال: المساعدة داخل التطبيق.
  static bool _helpInBrowser(BuildContext context) {
    if (!kIsWeb) return false;
    if (ViewportScrollPolicy.isMobileWebUserAgent()) return false;
    return MediaQuery.sizeOf(context).shortestSide >= 700;
  }

  static String _inAppTitle(BuildContext context, bool isAr) {
    if (_helpInBrowser(context)) {
      return isAr ? 'المساعدة داخل المتصفح' : 'Help in the browser';
    }
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux)) {
      return isAr ? 'المساعدة داخل البرنامج' : 'Help in the program';
    }
    return isAr ? 'المساعدة داخل التطبيق' : 'Help in the app';
  }

  static String _inAppSubtitle(BuildContext context, bool isAr) {
    if (_helpInBrowser(context)) {
      return isAr
          ? 'دليل كامل داخل هذه النافذة: الدخول، الضيف، التذاكر، والإعلان'
          : 'Full guide in this window: sign-in, guest, tickets, and listings';
    }
    return isAr
        ? 'دليل كامل داخل التطبيق: الدخول، الضيف، التذاكر، والإعلان'
        : 'Full guide in the app: sign-in, guest, tickets, and listings';
  }

  static Future<void> _showInAppHelp(
    BuildContext context, {
    required bool isAr,
  }) {
    return showAppDialog<void>(
      context: context,
      builder: (ctx) => _SmartHelpSheet(
        isAr: isAr,
        inBrowser: _helpInBrowser(context),
        onOpenTicket: () {
          Navigator.pop(ctx);
          unawaited(_showTicket(context, isAr: isAr));
        },
        onFollowTicket: () {
          Navigator.pop(ctx);
          unawaited(_showTicket(context, isAr: isAr, follow: true));
        },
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
                trailing: Icon(appGlyph(Icons.open_in_new_rounded)),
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
    bool follow = false,
  }) {
    return showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final size = MediaQuery.sizeOf(ctx);
        final narrow = size.width < 600;
        return Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: narrow ? 8 : 20,
            vertical: narrow ? 8 : 16,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: size.width >= 900 ? 860 : 640,
              maxHeight: narrow ? size.height * 0.94 : size.height * 0.86,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isAr ? 'الدعم الفني' : 'Technical support',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      AppPageCloseButton(
                        isArabic: isAr,
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.manual,
                      padding: EdgeInsets.only(
                        bottom: AppKeyboardInset.scrollContentBottomOf(ctx),
                      ),
                      child: SupportIntakeForm(
                        isAr: isAr,
                        startOnFollow: follow,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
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

class _SmartHelpSheet extends StatelessWidget {
  const _SmartHelpSheet({
    required this.isAr,
    required this.inBrowser,
    required this.onOpenTicket,
    required this.onFollowTicket,
  });

  final bool isAr;
  final bool inBrowser;
  final VoidCallback onOpenTicket;
  final VoidCallback onFollowTicket;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 600;
    final topics = _topics();
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: narrow ? 8 : 20,
        vertical: narrow ? 8 : 16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: narrow ? size.height * 0.94 : size.height * 0.86,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: AuthSupportDialog._bank,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      inBrowser
                          ? (isAr
                              ? 'المساعدة داخل المتصفح'
                              : 'Help in the browser')
                          : (isAr
                              ? 'المساعدة داخل التطبيق'
                              : 'Help in the app'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  AppPageCloseButton(
                    isArabic: isAr,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'افتح الموضوع، نفّذ الخطوات، ثم ارجع لنفس الشاشة. لا حاجة لإغلاق المتصفح.'
                    : 'Open a topic, follow the steps, then return to the same screen. You do not need to close the browser.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  itemCount: topics.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _HelpTopicTile(topic: topics[i]),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: onOpenTicket,
                icon: const Icon(Icons.confirmation_number_outlined),
                label: Text(isAr ? 'فتح تذكرة' : 'Open a ticket'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onFollowTicket,
                icon: const Icon(Icons.manage_search_rounded),
                label: Text(isAr ? 'متابعة تذكرة' : 'Follow a ticket'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_HelpTopic> _topics() {
    return [
      _HelpTopic(
        icon: Icons.badge_outlined,
        title: isAr ? 'تعذر تسجيل الدخول' : 'Cannot sign in',
        steps: isAr
            ? const [
                'اكتب رقم الهوية أو الإقامة أو رخصة فال: 10 أرقام لاتينية.',
                'الرقم العربي أو الفارسي يتحول فوراً إلى إنجليزي ويتوقف عند الرقم العاشر.',
                'إذا كان الحساب مرتبطاً بنفاذ، استخدم «الدخول بنفاذ».',
              ]
            : const [
                'Enter the ID, Iqama, or FAL license as 10 Latin digits.',
                'Arabic or Persian digits turn into Latin immediately and stop at the tenth digit.',
                'If the account is linked to Nafath, use Nafath sign-in.',
              ],
      ),
      _HelpTopic(
        icon: appGlyph(Icons.person_outline_rounded),
        title: isAr ? 'الدخول كضيف بعد الخروج' : 'Guest after sign-out',
        steps: isAr
            ? const [
                'بعد الخروج أو انتهاء المهلة اختر «الدخول كضيف» من شاشة الدخول.',
                'لا تغلق المتصفح. الجلسة السابقة تُمسح قبل فتح الرئيسية.',
                'إذا بقيت الشاشة على التحميل، أعد الضغط على الدخول كضيف مرة واحدة.',
              ]
            : const [
                'After sign-out or the idle timeout, choose Guest from the sign-in screen.',
                'Do not close the browser. The previous session is cleared before the home screen opens.',
                'If the screen stays on loading, tap Guest once more.',
              ],
      ),
      _HelpTopic(
        icon: appGlyph(Icons.lock_reset_rounded),
        title: isAr ? 'نسيت كلمة المرور' : 'Forgot password',
        steps: isAr
            ? const [
                'من شاشة الدخول اختر استعادة كلمة المرور.',
                'افتح أحدث رسالة وصلت إلى بريدك، والرابط الأقدم لا يعمل.',
                'بعد التعيين ارجع وسجّل الدخول بالرقم وكلمة المرور الجديدة.',
              ]
            : const [
                'On the sign-in screen choose password recovery.',
                'Open the newest email. An older link does not work.',
                'Then sign in with your number and the new password.',
              ],
      ),
      _HelpTopic(
        icon: Icons.timer_outlined,
        title: isAr ? 'الخروج بعد المهلة' : 'Sign-out after idle time',
        steps: isAr
            ? const [
                'المهلة تُحسب حتى والتطبيق في الخلفية.',
                'عند الرجوع بعد انتهاء المهلة تُفتح شاشة الدخول مباشرة.',
                'الدخول كضيف بعدها لا يحتاج إعادة تشغيل المتصفح.',
              ]
            : const [
                'The idle timer keeps running while the app is in the background.',
                'When you return after the deadline, the sign-in screen opens immediately.',
                'Guest entry after that does not need a browser restart.',
              ],
      ),
      _HelpTopic(
        icon: Icons.pin_outlined,
        title: isAr ? 'رمز متابعة التذكرة' : 'Ticket verification code',
        steps: isAr
            ? const [
                'رقم البحث أو التذكرة أو الهوية أو الرخصة: 10 أرقام ثم يتوقف.',
                'الرمز 6 أرقام. اضغط صندوق «رمز التحقق داخل المنصة» لوضعه في الحقل.',
                'إذا دار زر التحقق بلا نتيجة، انتظر ثوانٍ. الزر يتحرر وحده ولا يجمّد الصفحة.',
              ]
            : const [
                'The search, ticket, ID, or license number is 10 digits, then it stops.',
                'The code is 6 digits. Tap the in-app code box to fill the field.',
                'If verify keeps spinning, wait a few seconds. The button releases on its own and does not freeze the page.',
              ],
      ),
      _HelpTopic(
        icon: Icons.home_work_outlined,
        title: isAr ? 'إضافة إعلان' : 'Add a listing',
        steps: isAr
            ? const [
                'للبيع: رقم الصك، تاريخه، الجهة المصدرة، المساحة، والسعر.',
                'الحقل الممتلئ لا يُعلَّم مطلوباً. «مطلوب» يظهر فقط إذا كان الحقل فارغاً.',
                'على الشاشة الضيقة كل حقل في سطر: المساحة، ثم الوحدة، ثم السعر.',
              ]
            : const [
                'For a sale: deed number, date, issuer, area, and price.',
                'A filled field is not marked required. Required appears only when the field is empty.',
                'On a narrow screen each field is on its own row: area, unit, then price.',
              ],
      ),
      _HelpTopic(
        icon: Icons.keyboard_alt_outlined,
        title: isAr ? 'لوحة المفاتيح تغطي النموذج' : 'The keyboard covers the form',
        steps: isAr
            ? const [
                'النافذة تبقى مفتوحة تحت اللوحة ولا تُرفع خارج الشاشة.',
                'مرّر داخل النافذة للوصول إلى الحقل أو زر الإرسال.',
                'النسخ واللصق يتم بالنقر الطويل، وتحديد الكل بالنقر المزدوج.',
              ]
            : const [
                'The window stays open under the keyboard and is not pushed off the screen.',
                'Scroll inside the window to reach the field or the send button.',
                'Copy and paste use a long press. Double-tap selects all.',
              ],
      ),
    ];
  }
}

class _HelpTopic {
  const _HelpTopic({
    required this.icon,
    required this.title,
    required this.steps,
  });

  final IconData icon;
  final String title;
  final List<String> steps;
}

class _HelpTopicTile extends StatelessWidget {
  const _HelpTopicTile({required this.topic});

  final _HelpTopic topic;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AuthSupportDialog._bank.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: ExpansionTile(
        leading: Icon(topic.icon, color: AuthSupportDialog._bank),
        title: Text(
          topic.title,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          for (var i = 0; i < topic.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}.',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      topic.steps[i],
                      style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
