import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppGesturePreferences {
  AppGesturePreferences._();

  static const swipeBackEnabledKey = 'gesture_swipe_back_enabled_v1';
  static const edgeOnlySwipeBackKey = 'gesture_edge_only_swipe_back_v1';
  static const keyboardBackEnabledKey = 'gesture_keyboard_back_enabled_v1';

  /// القيم الحالية تقرؤها إيماءة الرجوع مباشرة دون إعادة فتح الصفحات.
  static final ValueNotifier<bool> swipeBack = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> edgeOnly = ValueNotifier<bool>(false);

  static Future<void> load() async {
    swipeBack.value = await swipeBackEnabled();
    edgeOnly.value = await edgeOnlySwipeBack();
  }

  /// كل شاشة لمسية: الإيماءة لا تقبل إلا اللمس، فلا تتأثر الفأرة.
  static bool get supportsTouchBack => true;

  static bool get supportsKeyboardBack =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  static bool get shouldShowSettings => true;

  static Future<bool> swipeBackEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(swipeBackEnabledKey) ?? true;
  }

  static Future<void> setSwipeBackEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    swipeBack.value = value;
    await prefs.setBool(swipeBackEnabledKey, value);
  }

  static Future<bool> edgeOnlySwipeBack() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(edgeOnlySwipeBackKey) ?? false;
  }

  static Future<void> setEdgeOnlySwipeBack(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    edgeOnly.value = value;
    await prefs.setBool(edgeOnlySwipeBackKey, value);
  }

  static Future<bool> keyboardBackEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyboardBackEnabledKey) ?? true;
  }

  static Future<void> setKeyboardBackEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyboardBackEnabledKey, value);
  }
}
