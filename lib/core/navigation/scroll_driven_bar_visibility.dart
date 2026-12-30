import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/viewport_scroll_policy.dart';

enum ScrollChromeSignal { hide, show, stopped }

/// حكم موحّد لإخفاء الأشرطة: سحب اللمس فقط (الماوس لا يحرّكها)، وتتراكم
/// المسافة فلا يهم بطء السحب أو حساسية الشاشة.
class TouchScrollChrome {
  static const double slop = 10;

  /// أكبر من ارتفاع الشريطين معاً؛ القائمة الأقصر لا تُخفي حتى لا تعلق مخفية.
  static const double minScrollableToHide = 200;

  static const Duration revealDelay = Duration(milliseconds: 220);
  static const Duration slide = Duration(milliseconds: 200);

  /// يُزيح موضع التمرير مع تغيّر ارتفاع الشريط العلوي فيبقى المحتوى ثابتاً
  /// على الشاشة بلا قفزة.
  static void keepContentStill(ScrollPosition? position, double delta) {
    if (position == null ||
        delta == 0 ||
        position.context.notificationContext?.mounted != true ||
        !position.hasPixels ||
        !position.hasContentDimensions) {
      return;
    }
    final room = position.minScrollExtent - position.pixels;
    final applied = delta < 0 && delta < room ? room : delta;
    if (delta < 0 && applied > 0) return;
    position.correctBy(applied);
  }

  bool _touch = false;
  double _travel = 0;

  void reset() {
    _touch = false;
    _travel = 0;
  }

  ScrollChromeSignal? read(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return null;

    if (n is ScrollStartNotification) {
      final kind = n.dragDetails?.kind;
      _touch = kind != null && ViewportScrollPolicy.isTouchPointerKind(kind);
      _travel = 0;
    } else if (n is ScrollUpdateNotification) {
      final drag = n.dragDetails;
      // القصور الذاتي وتصحيحات التخطيط والارتداد لا تغيّر القرار.
      if (drag == null) return null;
      if (n.metrics.outOfRange) {
        return _touch && n.metrics.pixels < n.metrics.minScrollExtent
            ? ScrollChromeSignal.show
            : null;
      }
      final kind = drag.kind;
      if (kind != null) {
        _touch = ViewportScrollPolicy.isTouchPointerKind(kind);
      }
      final delta = n.scrollDelta ?? 0;
      if (!_touch || delta == 0) return null;
      if (delta.sign != _travel.sign) _travel = 0;
      _travel += delta;
      final scrollable =
          n.metrics.maxScrollExtent - n.metrics.minScrollExtent;
      if (_travel >= slop && scrollable > minScrollableToHide) {
        return ScrollChromeSignal.hide;
      }
      if (_travel <= -slop) return ScrollChromeSignal.show;
    } else if (n is OverscrollNotification) {
      // سحب للأسفل من أعلى القائمة يُظهر الأشرطة دائماً.
      if (n.dragDetails != null && n.overscroll < 0 && _touch) {
        return ScrollChromeSignal.show;
      }
    } else if (n is ScrollEndNotification && _touch) {
      reset();
      // في آخر القائمة تبقى مخفية حتى لا تغطي أزرار آخر بطاقة.
      if (n.metrics.extentAfter < 1 && n.metrics.extentBefore > 0) return null;
      return ScrollChromeSignal.stopped;
    }
    return null;
  }
}

/// إظهار/إخفاء شريط سفلي (أو علوي) عند التمرير — سريع وذكي مع إظهار عند التوقف.
class ScrollDrivenBarVisibility extends StatefulWidget {
  const ScrollDrivenBarVisibility({
    super.key,
    required this.child,
    required this.bar,
    this.enabled = true,
    this.showDelayOnStop = TouchScrollChrome.revealDelay,
    this.slideDuration = TouchScrollChrome.slide,
  });

  final Widget child;
  final Widget bar;
  final bool enabled;
  final Duration showDelayOnStop;
  final Duration slideDuration;

  @override
  State<ScrollDrivenBarVisibility> createState() =>
      _ScrollDrivenBarVisibilityState();
}

class _ScrollDrivenBarVisibilityState extends State<ScrollDrivenBarVisibility> {
  bool _visible = true;
  final TouchScrollChrome _chrome = TouchScrollChrome();
  Timer? _revealTimer;

  @override
  void dispose() {
    _revealTimer?.cancel();
    super.dispose();
  }

  void _setVisible(bool v) {
    if (_visible == v) return;
    setState(() => _visible = v);
  }

  void _scheduleReveal() {
    _revealTimer?.cancel();
    _revealTimer = Timer(widget.showDelayOnStop, () {
      if (mounted) _setVisible(true);
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (!widget.enabled || !mounted) return false;
    if (n is ScrollStartNotification) _revealTimer?.cancel();
    switch (_chrome.read(n)) {
      case ScrollChromeSignal.hide:
        _revealTimer?.cancel();
        _setVisible(false);
      case ScrollChromeSignal.show:
        _revealTimer?.cancel();
        _setVisible(true);
      case ScrollChromeSignal.stopped:
        _scheduleReveal();
      case null:
        break;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: widget.slideDuration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: _visible ? widget.bar : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
