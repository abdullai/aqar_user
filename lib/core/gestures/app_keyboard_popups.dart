import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../platform/viewport_scroll_policy.dart';
import 'app_keyboard_inset.dart';
import 'app_keyboard_stable.dart';

/// مساحة إضافية تحت الحقل (قائمة اقتراح/نتائج) تُحسب عند إظهار الحقل فوق الكيبورد.
class AppKeyboardReveal extends InheritedWidget {
  const AppKeyboardReveal({
    super.key,
    required this.below,
    required super.child,
  });

  final double below;

  static double extraBelowOf(BuildContext context) {
    final el =
        context.getElementForInheritedWidgetOfExactType<AppKeyboardReveal>();
    final w = el?.widget;
    return w is AppKeyboardReveal ? w.below : 0;
  }

  @override
  bool updateShouldNotify(AppKeyboardReveal oldWidget) =>
      oldWidget.below != below;
}

/// الحوار يتكيّف مع الشاشة: يتقلص مع محتواه ويُقصّ بعرض الشاشة وارتفاعها.
/// الكيبورد طبقة فوقه، والتمرير الخفي يُظهر الحقل المغطى دون رفع النافذة.
class AppKeyboardDialogPad extends StatelessWidget {
  const AppKeyboardDialogPad({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final top = mq.padding.top > 8 ? mq.padding.top : 8.0;
    final maxW = math.min(720.0, math.max(280.0, mq.size.width - 16));
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : mq.size.height;
        final slack = AppKeyboardInset.scrollContentBottomOf(context);
        return MediaQuery(
          data: mq.copyWith(viewInsets: EdgeInsets.zero),
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              padding: EdgeInsets.fromLTRB(8, top, 8, 12 + slack),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: math.min(maxW, mq.size.width - 16),
                  maxWidth: maxW,
                  maxHeight: math.max(160.0, maxH - top - 16),
                ),
                child: AppKeyboardLaneScope(child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// بديل [showModalBottomSheet]: كل ورقة تُحصر في المساحة فوق الكيبورد.
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
}) {
  final allowSheetDrag =
      enableDrag && !ViewportScrollPolicy.isMobileWebUserAgent();
  return showModalBottomSheet<T>(
    context: context,
    builder: (ctx) {
      final kbOpen = AppKeyboardInset.isOpen(ctx);
      return PopScope(
        canPop: isDismissible && !kbOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (AppKeyboardInset.isOpen(ctx)) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
        },
        child: AppKeyboardSheetPad(child: builder(ctx)),
      );
    },
    backgroundColor: backgroundColor,
    barrierLabel: barrierLabel,
    elevation: elevation,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    barrierColor: barrierColor ?? Colors.black54,
    isScrollControlled: true,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: allowSheetDrag,
    showDragHandle: showDragHandle,
    useSafeArea: false,
    routeSettings: routeSettings,
  );
}

/// بديل [showDialog]: الحوار يبقى فوق الكيبورد.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = false,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
}) {
  return showGeneralDialog<T>(
    context: context,
    pageBuilder: (ctx, _, __) => AppKeyboardDialogPad(child: builder(ctx)),
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor ?? Colors.black54,
    barrierLabel: barrierLabel,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    transitionDuration: const Duration(milliseconds: 180),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}
