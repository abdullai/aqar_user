import 'package:flutter/material.dart';

import 'app_logo_loading.dart';

/// حاجز تحديث عام: يظلّل الشاشة ويجمّد اللمس حتى ينتهي التحديث.
abstract final class AppRefreshBlockingOverlay {
  static Future<T> run<T>(
    BuildContext context, {
    required bool isAr,
    required Future<T> Function() task,
  }) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return task();

    final entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AbsorbPointer(
          child: ColoredBox(
            color: Colors.black.withValues(alpha: 0.48),
            child: Center(
              child: Material(
                color: cs.surface,
                elevation: 10,
                shadowColor: Colors.black38,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppLogoLoading(compact: true, size: 44),
                      const SizedBox(height: 14),
                      Text(
                        isAr ? 'جاري التحديث' : 'Updating…',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isAr
                            ? 'لا يمكن استخدام الشاشة حتى تكتمل النتائج.'
                            : 'The screen stays locked until results finish.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          height: 1.35,
                          color: cs.onSurfaceVariant,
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
    );

    overlay.insert(entry);
    try {
      return await task();
    } finally {
      entry.remove();
    }
  }
}
