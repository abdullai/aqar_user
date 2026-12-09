import 'package:flutter/material.dart';

/// ألوان فقاعة الدردشة حسب ثيم الجهاز: نهاري، ليلي، أو اتباع النظام.
class ChatBubblePalette {
  const ChatBubblePalette({
    required this.background,
    required this.sent,
    required this.received,
    required this.sentText,
    required this.receivedText,
    required this.meta,
    required this.dayChip,
    required this.dayChipText,
    required this.link,
  });

  final Color background;
  final Color sent;
  final Color received;
  final Color sentText;
  final Color receivedText;
  final Color meta;
  final Color dayChip;
  final Color dayChipText;
  final Color link;

  factory ChatBubblePalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    if (theme.brightness == Brightness.dark) {
      return ChatBubblePalette(
        background: cs.surface,
        sent: cs.primaryContainer,
        received: cs.surfaceContainerHigh,
        sentText: cs.onPrimaryContainer,
        receivedText: cs.onSurface,
        meta: cs.onSurfaceVariant,
        dayChip: cs.surfaceContainerHighest,
        dayChipText: cs.onSurfaceVariant,
        link: cs.primary,
      );
    }
    return ChatBubblePalette(
      background: const Color(0xFFECE5DD),
      sent: const Color(0xFFDCF8C6),
      received: cs.surface,
      sentText: const Color(0xFF111B21),
      receivedText: const Color(0xFF111B21),
      meta: const Color(0xFF667781),
      dayChip: const Color(0xFFE1F2FB),
      dayChipText: const Color(0xFF54656F),
      link: const Color(0xFF0277BD),
    );
  }
}
