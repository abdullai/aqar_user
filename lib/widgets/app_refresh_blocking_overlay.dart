import 'package:flutter/material.dart';

import 'app_logo_loading.dart';

/// علامة تحديث تغطي المحتوى وتمنع التمرير خلفها حتى ينتهي الطلب.
abstract final class AppRefreshBlockingOverlay {
  static OverlayEntry? _entry;

  /// يزيل العلامة فوراً عند الانتقال لتبويب أو اختيار من القائمة.
  static void dismiss() {
    final entry = _entry;
    _entry = null;
    entry?.remove();
  }

  static Future<T> run<T>(
    BuildContext context, {
    required bool isAr,
    required Future<T> Function() task,
  }) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return task();

    dismiss();
    final entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Stack(
          children: [
            const ModalBarrier(
              dismissible: false,
              color: Color(0x7A000000),
            ),
            Center(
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
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(entry);
    _entry = entry;
    try {
      return await task();
    } finally {
      if (identical(_entry, entry)) dismiss();
    }
  }
}
