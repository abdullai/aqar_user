import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_keyboard_web_metrics.dart';

/// مصدر واحد لارتفاع لوحة المفاتيح — شاشات، حوارات، وشيتات.
abstract final class AppKeyboardInset {
  static double bottomOf(BuildContext context) {
    if (AppKeyboardLaneScope.activeOf(context)) return 0;
    final scoped = AppKeyboardScope.maybeOf(context);
    if (scoped != null) return scoped;
    return rawInsetOf(context);
  }

  /// نفس [bottomOf] — للتوافق مع الشيتات التي تقرأ المنصة مباشرة.
  static double platformBottomOf(BuildContext context) => bottomOf(context);

  static EdgeInsets paddingOf(BuildContext context) {
    return EdgeInsets.only(bottom: bottomOf(context));
  }

  static bool isOpen(BuildContext context, {double threshold = 48}) {
    return bottomOf(context) > threshold;
  }

  static double rawInsetOf(BuildContext context) {
    final reported = MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0;
    final view = View.maybeOf(context);
    var fromView = 0.0;
    var inferred = 0.0;
    if (view != null && view.devicePixelRatio > 0) {
      final dpr = view.devicePixelRatio;
      fromView = view.viewInsets.bottom / dpr;
      final physH = view.physicalSize.height / dpr;
      final mqH = MediaQuery.maybeSizeOf(context)?.height ?? physH;
      if (physH > mqH + 24) inferred = physH - mqH;
    }
    final web = readWebVisualKeyboardInset();
    return math.max(
      math.max(reported, fromView),
      math.max(inferred, web),
    );
  }

  /// الارتفاع الظاهر فوق لوحة المفاتيح (من دون احتساب الكيبورد مرتين).
  static double visibleHeightOf(BuildContext context) {
    final mqH = MediaQuery.sizeOf(context).height;
    final kb = bottomOf(context);
    final view = View.maybeOf(context);
    if (view == null || view.devicePixelRatio <= 0) {
      if (kb > 48) return (mqH - kb).clamp(0.0, mqH).toDouble();
      return math.max(160.0, mqH);
    }
    final dpr = view.devicePixelRatio;
    final physH = view.physicalSize.height / dpr;
    final viewKb = view.viewInsets.bottom / dpr;
    final kbUse = math.max(kb, viewKb);

    // MediaQuery سبق أن طابق الـ visual viewport.
    if (mqH + 32 < physH) {
      return mqH;
    }

    var aboveKb = physH - kbUse;
    if (kIsWeb && kbUse > 48) {
      aboveKb -= 2;
    }
    if (kbUse > 48) return aboveKb.clamp(0.0, physH).toDouble();
    if (aboveKb > 120) return aboveKb;
    if (mqH > 120) return mqH;
    return math.max(160.0, mqH);
  }

  /// حدّ أعلى المحتوى قبل تغطية لوحة المفاتيح، بإحداثيات نافذة Flutter.
  static double keyboardTopOf(BuildContext context) {
    final layoutH = MediaQuery.sizeOf(context).height;
    final vis = visibleHeightOf(context);
    if (vis < layoutH - 8) return vis;
    return layoutH;
  }

  /// لا نضيف حارة فارغة فوق اللوحة. شريط اقتراحات الجهاز داخل ارتفاع الكيبورد نفسه.
  static double accessoryLaneOf(BuildContext context) => 0;

  /// لا يُرفع إطار الصفحة مع الكيبورد. أزرار السابق/التالي تبقى أسفل الشاشة
  /// وتختفي تحت اللوحة. إظهار الحقل يتم بتمرير المحتوى فقط.
  static double layoutPadBottomOf(BuildContext context) => 0;

  /// هامش داخل محتوى التمرير بمقدار ارتفاع الكيبورد حتى يصعد آخر حقل
  /// ويقف فوق اللوحة مباشرة دون أن يخرج من أعلى الشاشة.
  ///
  /// [bottomOf] يرجع صفراً داخل الحوار حتى لا يُرفع الإطار. الهامش هنا
  /// يبقى بارتفاع اللوحة حتى يتمكن آخر حقل من تجاوزها.
  static double scrollContentBottomOf(BuildContext context) {
    if (AppKeyboardOcclusion.activeOf(context)) {
      return bottomOf(context) > 8 ? 8 : 0;
    }
    var kb = bottomOf(context);
    if (kb < 8 && AppKeyboardLaneScope.activeOf(context)) {
      final scoped = AppKeyboardScope.maybeOf(context);
      kb = (scoped != null && scoped >= 8) ? scoped : rawInsetOf(context);
    }
    if (kb < 8) return 0;
    final mqH = MediaQuery.sizeOf(context).height;
    return kb.clamp(0.0, mqH * 0.72);
  }

  static EdgeInsets scrollViewPadding(
    BuildContext context, {
    EdgeInsets base = const EdgeInsets.all(16),
  }) {
    return base.copyWith(bottom: base.bottom + scrollContentBottomOf(context));
  }

  /// صفر دائماً: هامش Flutter الافتراضي يرفع النافذة كلها مع الحقل.
  /// إظهار الحقل فوق اللوحة يتولاه التمرير الداخلي فقط.
  /// هامش قصير داخل التمرير حتى لا يلتصق الحرف بشريط الاختصارات.
  static EdgeInsets inputScrollPadding(BuildContext context) {
    final kb = rawInsetOf(context);
    if (kb < 48) return const EdgeInsets.only(bottom: 12);
    return const EdgeInsets.only(bottom: 8);
  }

  static double aqarKeyboardScrollBottom(BuildContext context) {
    if (bottomOf(context) < 8) return 24;
    return 28;
  }

  /// الحقل المركّز داخل حوار/ورقة — نعيد viewInsets حتى ترفع Flutter الحوارات الخام.
  static bool editingInOverlay() {
    final node = FocusManager.instance.primaryFocus;
    final ctx = node?.context;
    if (ctx == null || !ctx.mounted) return false;
    if (ctx.findAncestorStateOfType<EditableTextState>() == null) {
      return false;
    }
    try {
      if (ModalRoute.of(ctx) is PopupRoute) return true;
    } catch (_) {}
    return ctx.findAncestorWidgetOfExactType<Dialog>() != null ||
        ctx.findAncestorWidgetOfExactType<BottomSheet>() != null;
  }
}

/// يغلف التطبيق في [MaterialApp.builder] حتى تقرأ كل الحقول نفس القيمة.
class AppKeyboardScope extends InheritedWidget {
  const AppKeyboardScope({
    super.key,
    required this.inset,
    required super.child,
  });

  final double inset;

  static double? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppKeyboardScope>()
        ?.inset;
  }

  @override
  bool updateShouldNotify(AppKeyboardScope oldWidget) =>
      (oldWidget.inset - inset).abs() > 0.5;
}

/// الحوار/الشيت داخل الحارة الظاهرة فوق الكيبورد — لا تُضاف insets مرة ثانية.
class AppKeyboardLaneScope extends InheritedWidget {
  const AppKeyboardLaneScope({super.key, required super.child});

  static bool activeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppKeyboardLaneScope>() !=
      null;

  @override
  bool updateShouldNotify(AppKeyboardLaneScope oldWidget) => false;
}

/// يلتقط ارتفاع لوحة المفاتيح، يمنع رفع الصفحة، ويعيد الارتفاع على ويب الجوال.
class AppKeyboardHost extends StatefulWidget {
  const AppKeyboardHost({super.key, required this.child});

  final Widget child;

  @override
  State<AppKeyboardHost> createState() => _AppKeyboardHostState();
}

class _AppKeyboardHostState extends State<AppKeyboardHost>
    with WidgetsBindingObserver {
  double _lastInset = -1;
  bool _lastOverlay = false;
  bool _frameScheduled = false;
  double _lockedH = 0;
  Timer? _settleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onFocusOrMetrics);
    attachWebVisualKeyboardListener(_onFocusOrMetrics);
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    detachWebVisualKeyboardListener();
    FocusManager.instance.removeListener(_onFocusOrMetrics);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _onFocusOrMetrics();

  void _onFocusOrMetrics() {
    if (!mounted || _frameScheduled) return;
    _frameScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _frameScheduled = false;
      if (!mounted) return;
      final inset = AppKeyboardInset.rawInsetOf(context);
      final overlay = AppKeyboardInset.editingInOverlay();
      final changed = (inset - _lastInset).abs() >= 28 || overlay != _lastOverlay;
      if (changed) {
        _lastInset = inset;
        _lastOverlay = overlay;
        setState(() {});
      }
      _settleTimer?.cancel();
      _settleTimer = Timer(const Duration(milliseconds: 80), () {
        if (!mounted) return;
        final now = AppKeyboardInset.rawInsetOf(context);
        final nowOverlay = AppKeyboardInset.editingInOverlay();
        if ((now - _lastInset).abs() < 0.5 && nowOverlay == _lastOverlay) {
          return;
        }
        _lastInset = now;
        _lastOverlay = nowOverlay;
        setState(() {});
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final inset = AppKeyboardInset.rawInsetOf(context);
    var height = mq.size.height;
    final view = View.maybeOf(context);
    var windowH = height;
    if (view != null && view.devicePixelRatio > 0) {
      windowH = view.physicalSize.height / view.devicePixelRatio;
      if (windowH > height + 8) height = windowH;
    }
    // الكيبورد طبقة فوق الصفحة: لا نُقلّص ارتفاع التخطيط حتى لا تهتز الحقول
    // ولا تُغلق الحوارات عند فتح اللوحة (سناب شات / سفاري / كروم الجوال).
    if (kIsWeb) {
      if (_lockedH <= 0 || height > _lockedH + 1) {
        _lockedH = height;
      }
      if (windowH > _lockedH) _lockedH = windowH;
      height = _lockedH;
    }

    return AppKeyboardScope(
      inset: inset,
      child: MediaQuery(
        data: mq.copyWith(
          size: Size(mq.size.width, height),
          viewInsets: EdgeInsets.zero,
          padding: mq.viewPadding,
        ),
        child: widget.child,
      ),
    );
  }
}

/// يمنع تكرار هامش الكيبورد إذا غلّف الأب المحتوى مسبقاً.
class AppKeyboardPadScope extends InheritedWidget {
  const AppKeyboardPadScope({super.key, required super.child});

  static bool maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppKeyboardPadScope>() != null;

  @override
  bool updateShouldNotify(AppKeyboardPadScope oldWidget) => false;
}

/// يقصّر المساحة الظاهرة لتنتهي عند أعلى لوحة المفاتيح.
/// البحث والبطاقات يبقيان ظاهرين أثناء الكتابة، دون فراغ زائد فوق اللوحة.
class AppKeyboardOcclusion extends StatelessWidget {
  const AppKeyboardOcclusion({super.key, required this.child});

  final Widget child;

  static bool activeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppKeyboardOcclusionScope>() !=
      null;

  @override
  Widget build(BuildContext context) {
    final kb = AppKeyboardInset.bottomOf(context);
    final lift = kb > 8 ? kb : 0.0;
    return _AppKeyboardOcclusionScope(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: lift),
        child: child,
      ),
    );
  }
}

class _AppKeyboardOcclusionScope extends InheritedWidget {
  const _AppKeyboardOcclusionScope({required super.child});

  @override
  bool updateShouldNotify(_AppKeyboardOcclusionScope oldWidget) => false;
}

/// هامش سفلي بمقدار لوحة المفاتيح — للشيتات والحوارات والصفحات القابلة للتمرير.
class AppKeyboardPad extends StatelessWidget {
  const AppKeyboardPad({
    super.key,
    required this.child,
    this.extra = 0,
  });

  final Widget child;
  final double extra;

  @override
  Widget build(BuildContext context) {
    if (AppKeyboardPadScope.maybeOf(context)) return child;
    final bottom = AppKeyboardInset.layoutPadBottomOf(context) + extra;
    // بنية ثابتة دائماً: تبديل child ⇄ Padding كان يعيد بناء النموذج كله
    // (الحقل المركّز يُهدم) فيُغلق الكيبورد فور ظهوره.
    return AppKeyboardPadScope(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom > 0 ? bottom : 0),
        child: child,
      ),
    );
  }
}
