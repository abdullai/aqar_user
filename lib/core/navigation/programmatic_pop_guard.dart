import 'package:flutter/foundation.dart';

abstract final class ProgrammaticPopGuard {
  static int _depth = 0;
  static bool historySynced = false;
  static bool get isActive => _depth > 0;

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
