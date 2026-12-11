import 'package:flutter/material.dart';

import '../core/theme/occasion_themes.dart';

/// إعلان مظهر جديد بعد الجولة التعريفية. غير المهتم لا يراه مرة أخرى.
class OccasionThemeAnnounceDialog extends StatefulWidget {
  const OccasionThemeAnnounceDialog({super.key, required this.theme, required this.isAr});

  final OccasionTheme theme;
  final bool isAr;

  @override
  State<OccasionThemeAnnounceDialog> createState() =>
      _OccasionThemeAnnounceDialogState();
}

class _OccasionThemeAnnounceDialogState extends State<OccasionThemeAnnounceDialog> {
  bool _declined = false;

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    final theme = widget.theme;
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(
        _declined
            ? (isAr ? 'يمكنك تفعيله لاحقاً' : 'You can turn it on later')
            : theme.name(isAr: isAr),
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_declined && theme.imageUrl.startsWith('http')) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  theme.imageUrl,
                  height: 140,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              _declined
                  ? (isAr
                      ? 'لن يظهر هذا الإعلان مرة أخرى. فعّل المظهر من أيقونة المظهر في شاشة الدخول، ثم مخصص، أو من الإعدادات في قسم المظهر.'
                      : 'This notice will not appear again. Turn the appearance on from the appearance icon on the sign-in screen, then Custom, or from Settings → Appearance.')
                  : (theme.detail(isAr: isAr).isEmpty
                      ? (isAr
                          ? 'نشرت الإدارة مظهراً جديداً. يمكنك استخدامه الآن أو لاحقاً.'
                          : 'Administration published a new appearance. You can use it now or later.')
                      : theme.detail(isAr: isAr)),
              style: const TextStyle(height: 1.4, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      actions: [
        if (_declined)
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isAr ? 'إغلاق' : 'Close'),
          )
        else ...[
          TextButton(
            onPressed: () async {
              await OccasionThemeCatalog.markAnnouncement(theme.id, 'never');
              if (!mounted) return;
              setState(() => _declined = true);
            },
            child: Text(isAr ? 'غير مهتم' : 'Not interested'),
          ),
          TextButton(
            onPressed: () async {
              await OccasionThemeCatalog.markAnnouncement(theme.id, 'later');
              if (!mounted) return;
              Navigator.pop(context);
            },
            child: Text(isAr ? 'ذكّرني لاحقاً' : 'Remind me later'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: theme.seed),
            onPressed: () async {
              await OccasionThemeCatalog.select(theme.id);
              await OccasionThemeCatalog.markAnnouncement(theme.id, 'applied');
              if (!mounted) return;
              Navigator.pop(context);
            },
            child: Text(
              isAr ? 'استخدامه' : 'Use it',
              style: TextStyle(color: cs.onPrimary),
            ),
          ),
        ],
      ],
    );
  }
}
