import 'package:flutter/material.dart';

import '../core/branding/app_branding.dart';
import '../core/branding/branding_logo_image.dart';
import '../core/l10n/locale_content.dart';
import '../core/utils/compound_display_name.dart';

/// شعار العلامة في شاشات الدخول — حجم متجاوب حسب الشاشة.
class LoginBrandHero extends StatelessWidget {
  const LoginBrandHero({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desiredWidth = AppBranding.loginHeroLogoSize(context);
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = desiredWidth.clamp(1.0, availableWidth).toDouble();
        final height = width / 3;
        return Semantics(
          label: AppBranding.displayNameForContext(
            context,
            isAr: Directionality.of(context) == TextDirection.rtl,
          ),
          image: true,
          child: SizedBox(
            width: width,
            height: height,
            child: BrandingLogoImage(
              width: width,
              height: height,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              errorIcon: Icons.home_work_outlined,
            ),
          ),
        );
      },
    );
  }
}

/// الاسم يبقى واضحاً. سطر واحد إن اتسع، وسطران إن طال، بلا تصغير يضيع القراءة.
class ReadableIdentityName extends StatelessWidget {
  const ReadableIdentityName({
    super.key,
    required this.name,
    this.fontSize = 17,
    this.align = TextAlign.center,
    this.color,
  });

  final String name;
  final double fontSize;
  final TextAlign align;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: fontSize,
      height: 1.25,
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final painter = TextPainter(
          text: TextSpan(text: name, style: style),
          textDirection: direction,
          maxLines: 1,
        )..layout(maxWidth: maxWidth);
        final oneLine = !painter.didExceedMaxLines;
        painter.dispose();
        return Text(
          name,
          textAlign: align,
          maxLines: oneLine ? 1 : 2,
          softWrap: !oneLine,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

/// بطاقة هوية بأسلوب مصرفي: ترحيب + الاسم الرباعي.
class LoginKnownUserHero extends StatelessWidget {
  const LoginKnownUserHero({
    super.key,
    required this.isAr,
    required this.displayName,
    this.accent = const Color(0xFF0F766E),
    this.compact = false,
    this.showPasswordPrompt = true,
    this.welcomeText,
    this.roleLabel,
    this.belowWelcome,
    this.tradeName = false,
  });

  final bool isAr;
  final String displayName;
  final Color accent;
  final bool compact;
  final bool showPasswordPrompt;
  final String? welcomeText;
  final String? roleLabel;

  /// يوضع مباشرة تحت الترحيب وقبل الاسم (مثل شارة الدخول الآمن).
  final Widget? belowWelcome;

  /// مكتب أو مؤسسة أو شركة: المسمى التجاري كاملاً بلا قص رباعي.
  final bool tradeName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shaped = CompoundDisplayName.forIdentity(
      displayName,
      tradeName: tradeName,
    );
    final name = LocaleContent.forUi(shaped, isAr: isAr);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              welcomeText ?? (isAr ? 'مرحباً بك' : 'Welcome'),
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: compact ? 13 : 14,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
                height: 1.1,
              ),
            ),
          ),
        ),
        if (belowWelcome != null) ...[
          const SizedBox(height: 8),
          belowWelcome!,
        ],
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: ReadableIdentityName(
            name: name.isEmpty
                ? (isAr ? 'مستخدم موثوق' : 'Mawthuq user')
                : name,
            fontSize: compact ? 17 : 20,
            color: cs.onSurface,
          ),
        ),
        if ((roleLabel ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                roleLabel!.trim(),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
        if (showPasswordPrompt) ...[
          const SizedBox(height: 4),
          Text(
            isAr
                ? 'أدخل كلمة المرور للمتابعة'
                : 'Enter your password to continue',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant.withValues(alpha: 0.9),
              height: 1.15,
            ),
          ),
        ],
      ],
    );
  }
}
