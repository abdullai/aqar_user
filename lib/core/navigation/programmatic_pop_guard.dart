import 'package:flutter/foundation.dart';

abstract final class ProgrammaticPopGuard {
  static int _depth = 0;
  static bool historySynced = false;
  static DateTime? lastPopAt;

  static bool get isActive => _depth > 0;

  /// رجوع المتصفح الذي يولّده زر X نفسه لا يُغلق صفحة ثانية.
  static bool get swallowsBrowserBack {
    final at = lastPopAt;
    if (at == null) return false;
    return DateTime.now().difference(at) < const Duration(milliseconds: 900);
  }

  static void markPagePop() {
    lastPopAt = DateTime.now();
  }

  static void run(VoidCallback action) {
    final outer = _depth == 0;
    if (outer) historySynced = false;
    _depth++;
    try {
      action();
    } finally {
      _depth--;
      if (_depth == 0) historySynced = false;
    }
  }
}
