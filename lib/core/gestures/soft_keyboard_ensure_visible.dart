import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_keyboard_inset.dart';
import 'app_keyboard_popups.dart';

/// يطلب توسيط حقول الإدخال في المساحة الظاهرة أثناء فتح لوحة المفاتيح.
class AppKeyboardCenterFieldScope extends InheritedWidget {
  const AppKeyboardCenterFieldScope({super.key, required super.child});

  static bool activeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppKeyboardCenterFieldScope>() !=
      null;

  @override
  bool updateShouldNotify(AppKeyboardCenterFieldScope oldWidget) => false;
}

/// حساب إزاحة التمرير لحقل فوق الكيبورد دون قفزة خارج الحارة الظاهرة.
abstract final class AppKeyboardFieldLane {
  /// موجبة = الحقل منخفض (مرّر للأسفل في المحتوى). `null` = لا تحرّك.
  static double? scrollDelta({
    required double fieldTop,
    required double fieldHeight,
    required double visibleTop,
    required double visibleBottom,
    bool centerWhenVisible = false,
  }) {
    final fieldBottom = fieldTop + fieldHeight;
    if (visibleBottom <= visibleTop + 36) return null;

    final fullyVisible =
        fieldTop >= visibleTop - 0.5 && fieldBottom <= visibleBottom + 0.5;
    if (fullyVisible && !centerWhenVisible) return null;

    final visibleHeight = visibleBottom - visibleTop;
    if (centerWhenVisible) {
      var delta = fieldHeight >= visibleHeight
          ? fieldTop - visibleTop
          : fieldTop + fieldHeight / 2 - (visibleTop + visibleBottom) / 2;
      if (fieldHeight < visibleHeight) {
        var nextTop = fieldTop - delta;
        var nextBottom = nextTop + fieldHeight;
        if (nextTop < visibleTop) {
          delta -= visibleTop - nextTop;
          nextTop = fieldTop - delta;
          nextBottom = nextTop + fieldHeight;
        }
        if (nextBottom > visibleBottom) {
          delta += nextBottom - visibleBottom;
        }
      }
      if (delta.abs() < 8) return null;
      return delta;
    }

    // الافتراضي: الحقل فوق الكيبورد مباشرة، دون دفع أعلاه خارج الحارة.
    var delta = 0.0;
    if (fieldBottom > visibleBottom + 0.5) {
      delta = fieldBottom - visibleBottom;
      if (fieldTop - delta < visibleTop) {
        delta = fieldTop - visibleTop;
      }
    } else if (fieldTop < visibleTop - 0.5) {
      delta = fieldTop - visibleTop;
    }
    if (delta.abs() < 8) return null;
    return delta;
  }
}

/// سياسة عالمية: الكيبورد طبقة فوق الصفحة. الحقل الظاهر يبقى مكانه.
/// إذا غطّته اللوحة يُمرَّر المحتوى بقفزة واحدة حتى يظهر فوقها، دون اهتزاز
/// ودون رفعه خارج أعلى الشاشة. يشمل التبويبات والحوارات والأوراق.
abstract final class AppSoftKeyboardEnsureVisible {
  static WidgetsBindingObserver? _observer;
  static VoidCallback? _focusListener;
  static bool _installed = false;
  static bool _frameQueued = false;
  static final Map<ScrollPosition, double> _restPixels = {};

  static void install() {
    if (_installed) return;
    _installed = true;

    final observer = _SoftKeyboardMetricsObserver(
      onMetrics: () => scheduleEnsureVisible(),
    );
    WidgetsBinding.instance.addObserver(observer);
    _observer = observer;

    void onFocusChange() => scheduleEnsureVisible();
    FocusManager.instance.addListener(onFocusChange);
    _focusListener = onFocusChange;
  }

  static void uninstall() {
    if (!_installed) return;
    _installed = false;
    _frameQueued = false;
    _restPixels.clear();

    final obs = _observer;
    if (obs != null) {
      WidgetsBinding.instance.removeObserver(obs);
      _observer = null;
    }
    final fl = _focusListener;
    if (fl != null) {
      FocusManager.instance.removeListener(fl);
      _focusListener = null;
    }
  }

  static void scheduleEnsureVisible() {
    if (_frameQueued) return;
    _frameQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _frameQueued = false;
      if (!_installed) return;
      _revealIfCovered();
    });
  }

  static bool _isEditableFocus(FocusNode? node) {
    if (node?.context == null) return false;
    return node!.context!.findAncestorStateOfType<EditableTextState>() != null;
  }

  static bool _hasActiveTextSelection(FocusNode? node) {
    final state = node?.context?.findAncestorStateOfType<EditableTextState>();
    if (state == null) return false;
    try {
      final sel = state.widget.controller.selection;
      return sel.isValid && !sel.isCollapsed;
    } catch (_) {
      return false;
    }
  }

  static void _revealIfCovered() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null || !ctx.mounted || !_isEditableFocus(focus)) {
      if (ctx != null && ctx.mounted) _restoreIfKeyboardClosed(ctx);
      return;
    }
    if (_hasActiveTextSelection(focus)) return;
    _scrollFieldIntoLane(ctx);
  }

  static void _restoreIfKeyboardClosed(BuildContext ctx) {
    if (!ctx.mounted) return;
    if (AppKeyboardInset.rawInsetOf(ctx) >= 8) return;
    final entries = List<MapEntry<ScrollPosition, double>>.of(_restPixels.entries);
    _restPixels.clear();
    for (final entry in entries) {
      try {
        final pos = entry.key;
        if (!pos.hasPixels || !pos.hasContentDimensions) continue;
        final maxExtent = pos.maxScrollExtent < 0 ? 0.0 : pos.maxScrollExtent;
        final target = entry.value.clamp(0.0, maxExtent);
        if ((pos.pixels - target).abs() >= 1) pos.jumpTo(target);
      } catch (_) {}
    }
  }

  static bool _scrollFieldIntoLane(BuildContext ctx) {
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    if (!renderObject.attached) return false;

    Offset globalTopLeft;
    try {
      globalTopLeft = renderObject.localToGlobal(Offset.zero);
    } catch (_) {
      return false;
    }

    final fieldH = renderObject.size.height;
    final fieldTop = globalTopLeft.dy;
    final keyboardTop = _keyboardTop(ctx);
    if (keyboardTop >= _windowHeight(ctx) - 8) {
      _restoreIfKeyboardClosed(ctx);
      return false;
    }
    final padTop = MediaQuery.paddingOf(ctx).top;
    final extra = AppKeyboardReveal.extraBelowOf(ctx);
    const comfort = 12.0;
    final visibleTop = padTop + 8;
    final visibleBottom = keyboardTop - comfort - extra;
    if (visibleBottom <= visibleTop + 36) return false;

    final delta = AppKeyboardFieldLane.scrollDelta(
      fieldTop: fieldTop,
      fieldHeight: fieldH,
      visibleTop: visibleTop,
      visibleBottom: visibleBottom,
    );
    if (delta == null || delta.abs() < 1) return false;

    final scrollable = _pageScrollable(ctx, delta);
    if (scrollable == null) return false;
    try {
      final pos = scrollable.position;
      final maxExtent = pos.maxScrollExtent < 0 ? 0.0 : pos.maxScrollExtent;
      _restPixels.putIfAbsent(pos, () => pos.pixels);
      final next = (pos.pixels + delta).clamp(0.0, maxExtent);
      if ((next - pos.pixels).abs() < 1) return false;
      pos.jumpTo(next);
      return true;
    } catch (_) {
      return false;
    }
  }

  static double _windowHeight(BuildContext ctx) {
    final view = View.maybeOf(ctx);
    if (view != null && view.devicePixelRatio > 0) {
      return view.physicalSize.height / view.devicePixelRatio;
    }
    return MediaQuery.sizeOf(ctx).height;
  }

  /// حافة الكيبورد بإحداثيات النافذة، حتى داخل الحوارات التي تُصفّر insets.
  static double _keyboardTop(BuildContext ctx) {
    final kb = AppKeyboardInset.rawInsetOf(ctx);
    final windowH = _windowHeight(ctx);
    if (kb < 8) return windowH;
    // شريط المتصفح فوق اللوحة (إخفاء/بطاقات) لا يدخل في ارتفاع اللوحة المبلّغ.
    const accessory = kIsWeb ? 56.0 : 8.0;
    return windowH - kb - accessory;
  }

  /// أقرب تمرير عمودي يستطيع تنفيذ الإزاحة، مع تخطي تمرير النص الداخلي.
  static ScrollableState? _pageScrollable(BuildContext ctx, double delta) {
    ScrollableState? partial;
    ScrollableState? chosen;
    ctx.visitAncestorElements((element) {
      if (element is! StatefulElement || element.state is! ScrollableState) {
        return true;
      }
      final state = element.state as ScrollableState;
      late final ScrollPosition pos;
      try {
        pos = state.position;
        if (!pos.haveDimensions || !pos.hasPixels) return true;
        if (pos.axis != Axis.vertical) return true;
      } catch (_) {
        return true;
      }
      if (element.findAncestorStateOfType<EditableTextState>() != null) {
        return true;
      }
      final maxExtent = pos.maxScrollExtent < 0 ? 0.0 : pos.maxScrollExtent;
      final room = delta >= 0 ? maxExtent - pos.pixels : pos.pixels;
      partial ??= state;
      if (room >= delta.abs() - 1) {
        chosen = state;
        return false;
      }
      return true;
    });
    return chosen ?? partial;
  }
}

class _SoftKeyboardMetricsObserver with WidgetsBindingObserver {
  _SoftKeyboardMetricsObserver({required this.onMetrics});
  final VoidCallback onMetrics;

  @override
  void didChangeMetrics() => onMetrics();
}
