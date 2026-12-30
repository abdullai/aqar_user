import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/viewport_scroll_policy.dart';

enum ScrollChromeSignal { hide, show, stopped }

/// حكم موحّد لإخفاء الأشرطة: سحب اللمس فقط (الماوس لا يحرّكها)، وتتراكم
/// المسافة فلا يهم بطء السحب أو حساسية الشاشة.
class TouchScrollChrome {
  static const double slop = 10;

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
      if (drag == null || n.metrics.outOfRange) return null;
      final kind = drag.kind;
      if (kind != null) {
        _touch = ViewportScrollPolicy.isTouchPointerKind(kind);
      }
      final delta = n.scrollDelta ?? 0;
      if (!_touch || delta == 0) return null;
      if (delta.sign != _travel.sign) _travel = 0;
      _travel += delta;
      if (_travel >= slop) return ScrollChromeSignal.hide;
      if (_travel <= -slop) return ScrollChromeSignal.show;
    } else if (n is ScrollEndNotification && _touch) {
      reset();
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
    this.showDelayOnStop = const Duration(milliseconds: 120),
    this.slideDuration = const Duration(milliseconds: 150),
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
