import 'package:flutter/material.dart';

import 'safe_overlay_pop.dart';

/// شاشة دفع فوق الصفحة التي فتحتها. الإغلاق يعيد تلك الصفحة نفسها.
abstract final class PaymentOverlay {
  /// الدفع قيد التأكيد. تبويب اللوحة لا يُغلق شاشة الدفع ولا يترك النافذة فوق الرئيسية.
  static bool isBusy = false;

  static void markBusy() => isBusy = true;

  static void clearBusy() => isBusy = false;

  static Future<T?> push<T>(
    BuildContext context, {
    required Widget page,
    String? name,
  }) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        builder: (_) => page,
        settings: RouteSettings(name: name ?? '/payments/overlay'),
        fullscreenDialog: true,
      ),
    );
  }
}

/// يمنع رجوع المتصفح أثناء المعالجة ويوجّه الإغلاق إلى [SafeOverlayPop].
class PaymentPopGuard extends StatelessWidget {
  const PaymentPopGuard({
    super.key,
    required this.child,
    this.busy = false,
  });

  final Widget child;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || busy) return;
        SafeOverlayPop.pop(context);
      },
      child: child,
    );
  }
}
