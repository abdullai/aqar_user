import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../navigation/safe_overlay_pop.dart';
import '../navigation/sensitive_nav_policy.dart';
import 'app_gesture_preferences.dart';

/// إيماءة الرجوع الموحّدة لكل التطبيق: سحب من اليمين إلى اليسار بالعربية
/// (والعكس بالإنجليزية) يغلق طبقة واحدة فقط، مثل زر الإغلاق.
///
/// تُركَّب مرة واحدة فوق الملاح الجذر. أي عنصر يستخدم السحب الأفقي لنفسه
/// (قوائم، تبويبات، منزلقات، حقول نص، خرائط، توقيع) له الأولوية.
class AppSwipeBackHost extends StatefulWidget {
  const AppSwipeBackHost({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  static const double _minTravel = 72;
  static const double _edgeWidth = 32;
  static const double _systemEdgeWidth = 24;

  /// يغلق الطبقة الظاهرة فقط. لا يغادر الرئيسية ولا شاشات الدخول.
  static void back(NavigatorState? nav) {
    if (nav == null) return;
    final top = SafeOverlayPop.peekTop(nav);
    if (top == null) return;
    if (top is PopupRoute) {
      // حوارات الانتظار والقفل غير القابلة للإغلاق تبقى كما هي.
      if (top.barrierDismissible) unawaited(nav.maybePop());
      return;
    }
    if (top.willHandlePopInternally) {
      unawaited(nav.maybePop());
      return;
    }
    final name = top.settings.name;
    if (SensitiveNavPolicy.isAuthGateRouteName(name) ||
        SensitiveNavPolicy.isVerifyRouteName(name)) {
      return;
    }
    if (SafeOverlayPop.isShellRoute(top)) {
      SafeOverlayPop.shellBack?.call();
      return;
    }
    unawaited(nav.maybePop());
  }

  @override
  State<AppSwipeBackHost> createState() => _AppSwipeBackHostState();
}

class _AppSwipeBackHostState extends State<AppSwipeBackHost> {
  Offset _travel = Offset.zero;
  double _overscroll = 0;
  Offset? _down;

  @override
  void initState() {
    super.initState();
    unawaited(AppGesturePreferences.load());
  }

  bool get _enabled =>
      AppGesturePreferences.supportsTouchBack &&
      AppGesturePreferences.swipeBack.value;

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  /// المسافة بإشارة موجبة في اتجاه الرجوع.
  double _toward(double dx) => _rtl ? -dx : dx;

  bool _allows(PointerEvent event) {
    if (!_enabled) return false;
    if (AppGesturePreferences.edgeOnly.value) {
      final width = MediaQuery.sizeOf(context).width;
      final x = event.position.dx;
      if (x > AppSwipeBackHost._edgeWidth &&
          x < width - AppSwipeBackHost._edgeWidth) {
        return false;
      }
    }
    return !_overPlatformView(event);
  }

  /// الخرائط والعارضات الأصلية تحتاج السحب الأفقي لنفسها.
  bool _overPlatformView(PointerEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance
        .hitTestInView(result, event.position, event.viewId);
    return result.path.any((entry) {
      final target = entry.target;
      return target is PlatformViewRenderBox ||
          target is RenderAndroidView ||
          target is RenderUiKitView;
    });
  }

  void _onPointerDown(PointerDownEvent event) {
    _down = event.kind == PointerDeviceKind.touch && _allows(event)
        ? event.position
        : null;
    _overscroll = 0;
  }

  // يصل قبل `onEnd` الخاص بالـ recognizer لنفس الحدث.
  void _onPointerUp(PointerUpEvent event) {
    final down = _down;
    _down = null;
    _travel = down == null ? Offset.zero : event.position - down;
    if (down == null || _overscroll < AppSwipeBackHost._minTravel) return;
    _overscroll = 0;
    AppSwipeBackHost.back(widget.navigatorKey.currentState);
  }

  /// أول تبويب في `TabBarView`/`PageView` يستهلك السحب دون أن يتحرك:
  /// نعدّ التجاوز عند البداية رجوعاً.
  bool _onScroll(ScrollNotification n) {
    final metrics = n.metrics;
    if (_down == null || metrics is! PageMetrics) return false;
    final forward = _rtl ? AxisDirection.left : AxisDirection.right;
    if (metrics.axisDirection != forward) return false;
    if (n is OverscrollNotification) {
      if (n.dragDetails != null && n.overscroll < 0) {
        _overscroll -= n.overscroll;
      }
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final past = metrics.minScrollExtent - metrics.pixels;
      if (past > _overscroll) _overscroll = past;
    }
    return false;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = _toward(details.primaryVelocity ?? 0);
    if (_toward(_travel.dx) < AppSwipeBackHost._minTravel) return;
    if (_travel.dx.abs() < _travel.dy.abs() * 1.5) return;
    // إعادة الإصبع قبل الرفع تلغي الرجوع.
    if (velocity < -200) return;
    AppSwipeBackHost.back(widget.navigatorKey.currentState);
  }

  @override
  Widget build(BuildContext context) {
    final detector = RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        _SwipeBackRecognizer:
            GestureRecognizerFactoryWithHandlers<_SwipeBackRecognizer>(
          _SwipeBackRecognizer.new,
          (recognizer) {
            recognizer
              ..allows = _allows
              ..onEnd = _onDragEnd;
          },
        ),
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      ),
    );
    final listener = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) => _down = null,
      child: detector,
    );
    return ValueListenableBuilder<bool>(
      valueListenable: AppGesturePreferences.swipeBack,
      child: listener,
      builder: (context, enabled, child) => Stack(
        fit: StackFit.expand,
        children: [
          child!,
          // عند الإيقاف: نمنع أيضاً سحب الحافة المدمج في انتقالات iOS.
          if (!enabled && AppGesturePreferences.supportsTouchBack)
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: AppSwipeBackHost._systemEdgeWidth +
                  MediaQuery.paddingOf(context).horizontal,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                supportedDevices: const {PointerDeviceKind.touch},
                onHorizontalDragStart: (_) {},
              ),
            ),
        ],
      ),
    );
  }
}

/// عتبة أعلى من كل عناصر السحب داخل الصفحات، فتفوز هي أولاً.
class _SwipeBackRecognizer extends HorizontalDragGestureRecognizer {
  _SwipeBackRecognizer()
      : super(supportedDevices: const {PointerDeviceKind.touch});

  static const double _acceptSlop = 48;

  bool Function(PointerEvent event)? allows;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (allows?.call(event) ?? false) && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved.abs() > _acceptSlop;
}
