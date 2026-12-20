import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إغلاق لوحة المفاتيح عند سحب القائمة. النقر خارج الحقل يبقى مفعّلاً دائماً.
abstract final class KeyboardDismissPreferences {
  static const key = 'keyboard_dismiss_on_drag_v1';

  static bool dismissOnDrag = true;
  static int _revision = 0;
  static Future<void> _writes = Future<void>.value();

  static Future<void> loadFromPrefs() async {
    final revision = _revision;
    try {
      await _writes;
      final prefs = await SharedPreferences.getInstance();
      if (revision == _revision) {
        dismissOnDrag = prefs.getBool(key) ?? true;
      }
    } catch (error) {
      debugPrint('KeyboardDismissPreferences.loadFromPrefs: $error');
    }
  }

  static Future<void> setDismissOnDrag(bool value) async {
    dismissOnDrag = value;
    _revision++;
    final write = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(key, value)) {
        throw StateError('Failed to save keyboard dismissal preference');
      }
    });
    _writes = write.catchError((Object error) {
      debugPrint('KeyboardDismissPreferences.setDismissOnDrag: $error');
    });
    await _writes;
  }
}
