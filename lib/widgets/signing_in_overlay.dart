import 'package:flutter/material.dart';

/// حاجز «جاري تسجيل الدخول» فوق الشاشة الحالية.
/// ليس مساراً، لذلك لا يختفي عند استبدال الصفحة ويُزال فقط بعد ظهور التالية.
abstract final class SigningInOverlay {
  static OverlayEntry? _entry;

  static bool get isShown => _entry != null;

  static void show(BuildContext context, {required bool isAr}) {
    if (_entry != null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Stack(
          children: [
            const ModalBarrier(
              dismissible: false,
              color: Color(0x8A000000),
            ),
            Center(
              child: Material(
                color: cs.surface,
                elevation: 12,
                shadowColor: Colors.black38,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 20,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Flexible(
                        child: Text(
                          isAr ? 'جاري تسجيل الدخول…' : 'Signing in…',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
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
    _entry = entry;
    overlay.insert(entry);
  }

  static void dismiss() {
    final entry = _entry;
    _entry = null;
    entry?.remove();
  }
}
