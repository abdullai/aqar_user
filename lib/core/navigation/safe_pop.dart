import 'package:flutter/widgets.dart';

/// إغلاق آمن يمنع الإغلاق المزدوج أو إغلاق شاشة الجذر بالخطأ.
class SafePop {
  SafePop._();

  static final ExpireMap _recentPops = ExpireMap();

  static Future<bool> pop<T extends Object?>(
    BuildContext context, {
    T? result,
    String? fallbackRoute,
    bool useRootNavigator = false,
    Duration guardWindow = const Duration(milliseconds: 350),
  }) async {
    if (!context.mounted) return false;
    final nav = Navigator.maybeOf(context, rootNavigator: useRootNavigator);
    if (nav == null) return false;

    final key = identityHashCode(nav);
    if (_recentPops.isCoolingDown(key, guardWindow)) {
      return false;
    }

    if (nav.canPop()) {
      _recentPops.mark(key);
      nav.pop<T>(result);
      return true;
    }

    if (fallbackRoute != null && fallbackRoute.isNotEmpty) {
      _recentPops.mark(key);
      await nav.pushReplacementNamed(fallbackRoute);
      return true;
    }

    return false;
  }
}

class ExpireMap {
  final Map<int, DateTime> _last = <int, DateTime>{};

  bool isCoolingDown(int key, Duration window) {
    final prev = _last[key];
    if (prev == null) return false;
    return DateTime.now().difference(prev) < window;
  }

  void mark(int key) {
    _last[key] = DateTime.now();
    if (_last.length > 256) {
      final now = DateTime.now();
      _last.removeWhere((_, ts) => now.difference(ts) > const Duration(seconds: 30));
    }
  }
}