import 'package:flutter/material.dart';

import 'app_notice.dart';

/// متاجر التطبيق وحسابات النشر على شاشة الاختيار، قبل ربط الروابط الحقيقية.
class EntryStoreSocialStrip extends StatelessWidget {
  const EntryStoreSocialStrip({super.key, required this.isAr});

  final bool isAr;

  static const _stores = <_ComingSoonLink>[
    _ComingSoonLink(
      label: 'App Store',
      icon: Icons.apple,
      color: Color(0xFF111111),
      store: true,
    ),
    _ComingSoonLink(
      label: 'Google Play',
      icon: Icons.play_circle_fill_rounded,
      color: Color(0xFF1A73E8),
      store: true,
    ),
    _ComingSoonLink(
      label: 'AppGallery',
      icon: Icons.apps_rounded,
      color: Color(0xFFCF0A2C),
      store: true,
    ),
  ];

  static const _socials = <_ComingSoonLink>[
    _ComingSoonLink(
      label: 'X',
      icon: Icons.close_rounded,
      color: Color(0xFF111111),
    ),
    _ComingSoonLink(
      label: 'TikTok',
      icon: Icons.music_note_rounded,
      color: Color(0xFF111111),
    ),
    _ComingSoonLink(
      label: 'Snapchat',
      icon: Icons.flutter_dash_rounded,
      color: Color(0xFFFFFC00),
      foreground: Color(0xFF111111),
    ),
    _ComingSoonLink(
      label: 'WhatsApp',
      icon: Icons.chat_rounded,
      color: Color(0xFF25D366),
    ),
    _ComingSoonLink(
      label: 'Instagram',
      icon: Icons.photo_camera_rounded,
      color: Color(0xFFE1306C),
    ),
    _ComingSoonLink(
      label: 'YouTube',
      icon: Icons.smart_display_rounded,
      color: Color(0xFFFF0033),
    ),
  ];

  void _soon(BuildContext context, {required bool store}) {
    final title = store
        ? (isAr ? 'قريباً في المتجر' : 'In the store soon')
        : (isAr ? 'قريباً على المنصة' : 'On the platform soon');
    final body = store
        ? (isAr
            ? 'شكراً لاهتمامكم. رابط التحميل سيُفتح من هنا حالما يُتاح التطبيق في هذا المتجر، ويسعدنا أن تكونوا من أوائل من يحمّلونه.'
            : 'Thank you for your interest. The download link will open here as soon as the app is available in this store, and we would be glad to have you among the first to install it.')
        : (isAr
            ? 'شكراً لاهتمامكم. حسابنا على هذه المنصة سيُفتح من هنا قريباً، ويسعدنا متابعتكم والاطلاع على جديد العقار.'
            : 'Thank you for your interest. Our account on this platform will open from here soon, and we would be glad to have you follow the latest from Aqar.');
    AppNotice.offer(
      context,
      SnackBar(
        content: Text(
          '$title\n$body',
          style: const TextStyle(height: 1.35, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          isAr ? 'حمّل التطبيق' : 'Get the app',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        _LinkRow(
          links: _stores,
          onTap: (link) => _soon(context, store: link.store),
        ),
        const SizedBox(height: 16),
        Text(
          isAr ? 'تابعنا على برامج التواصل' : 'Follow us',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        _LinkRow(
          links: _socials,
          onTap: (link) => _soon(context, store: false),
        ),
      ],
    );
  }
}

class _ComingSoonLink {
  const _ComingSoonLink({
    required this.label,
    required this.icon,
    required this.color,
    this.foreground = Colors.white,
    this.store = false,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color foreground;
  final bool store;
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.links, required this.onTap});

  final List<_ComingSoonLink> links;
  final ValueChanged<_ComingSoonLink> onTap;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < links.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            _LinkMark(link: links[i], onTap: () => onTap(links[i])),
          ],
        ],
      ),
    );
  }
}

class _LinkMark extends StatelessWidget {
  const _LinkMark({required this.link, required this.onTap});

  final _ComingSoonLink link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: link.color,
              shape: const CircleBorder(),
              child: SizedBox(
                width: 46,
                height: 46,
                child: Icon(link.icon, color: link.foreground, size: 24),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              link.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
