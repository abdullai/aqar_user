import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// تمرير بلوحة مفاتيح فعلية دون اعتراض تحرير النص أو الاختصارات.
abstract final class AppHardwareKeyboardScroll {
  static bool Function(KeyEvent)? _handler;

  static final _keys = {
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.pageDown,
    LogicalKeyboardKey.pageUp,
    LogicalKeyboardKey.home,
    LogicalKeyboardKey.end,
  };

  /// يُستدعى من جذر التطبيق؛ يُزال في [uninstall].
  static void install(GlobalKey<NavigatorState> navigatorKey) {
    uninstall();
    _handler = (KeyEvent event) => _handle(event, navigatorKey);
    HardwareKeyboard.instance.addHandler(_handler!);
  }

  static void uninstall() {
    final h = _handler;
    if (h != null) {
      HardwareKeyboard.instance.removeHandler(h);
      _handler = null;
    }
  }

  static bool _isTextFieldFocus(FocusNode? node) {
    final context = node?.context;
    return context != null &&
        context.mounted &&
        (context.widget is EditableText ||
            context.findAncestorStateOfType<EditableTextState>() != null);
  }

  static bool _canScroll(ScrollPosition p) =>
      p.hasPixels &&
      p.haveDimensions &&
      p.axis == Axis.vertical &&
      p.viewportDimension > 0 &&
      p.maxScrollExtent > p.minScrollExtent &&
      p.physics.allowUserScrolling;

  static ScrollPosition? _deepestScrollablePosition(Element root) {
    ScrollPosition? best;
    double bestArea = -1;

    void visit(Element element) {
      if (!element.mounted || element.widget is EditableText) return;
      if (element case StatefulElement(state: ScrollableState state)) {
        final pos = state.position;
        if (_canScroll(pos) && ModalRoute.of(element)?.isCurrent != false) {
          final box = element.renderObject;
          var area = 0.0;
          if (box is RenderBox && box.hasSize) {
            area = box.size.width * box.size.height;
          }
          if (area >= bestArea) {
            bestArea = area;
            best = pos;
          }
        }
      }
      final widget = element.widget;
      if (widget is Offstage && widget.offstage) return;
      element.visitChildElements(visit);
    }

    visit(root);
    return best;
  }

  static bool _handle(KeyEvent event, GlobalKey<NavigatorState> navKey) {
    final key = event.logicalKey;
    if (event is KeyUpEvent || !_keys.contains(key)) return false;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return false;
    }

    final focus = FocusManager.instance.primaryFocus;
    if (_isTextFieldFocus(focus)) return false;

    final focused = focus?.context;
    if (focused != null && focused.mounted) {
      final pos = Scrollable.maybeOf(focused, axis: Axis.vertical)?.position;
      if (pos != null && _canScroll(pos)) return _scroll(pos, key);
    }
    final rootContext =
        navKey.currentState?.overlay?.context ?? navKey.currentContext;
    if (rootContext is! Element) return false;
    final pos = _deepestScrollablePosition(rootContext);
    return pos != null && _scroll(pos, key);
  }

  static bool _scroll(ScrollPosition pos, LogicalKeyboardKey key) {
    final viewport = pos.viewportDimension;
    final step = (viewport * 0.12).clamp(48.0, 160.0).toDouble();

    double delta = 0;
    bool jumpMin = false;
    bool jumpMax = false;

    if (key == LogicalKeyboardKey.arrowDown) {
      delta = step;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      delta = -step;
    } else if (key == LogicalKeyboardKey.pageDown) {
      delta = viewport * 0.88;
    } else if (key == LogicalKeyboardKey.pageUp) {
      delta = -viewport * 0.88;
    } else if (key == LogicalKeyboardKey.home) {
      jumpMin = true;
    } else if (key == LogicalKeyboardKey.end) {
      jumpMax = true;
    } else {
      return false;
    }

    final direction = pos.axisDirection == AxisDirection.up ? -1 : 1;
    final next = jumpMin
        ? pos.minScrollExtent
        : jumpMax
            ? pos.maxScrollExtent
            : (pos.pixels + delta * direction)
                .clamp(pos.minScrollExtent, pos.maxScrollExtent)
                .toDouble();
    if (!next.isFinite || next == pos.pixels) return false;
    pos.jumpTo(next);
    return true;
  }
}
