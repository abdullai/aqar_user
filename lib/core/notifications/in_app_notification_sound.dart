import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'alert_audio.dart';

/// تفضيل صوت التنبيه عند وصول إشعار داخل الجلسة (Realtime → شريط علوي).
abstract final class InAppNotificationSoundPrefs {
  static const String _key = 'in_app_notification_sound_enabled';

  static bool _loaded = false;
  static bool _enabled = true;

  static bool get isEnabled => _loaded ? _enabled : true;

  static Future<void> loadFromPrefs() async {
    final p = await SharedPreferences.getInstance();
    _enabled = p.getBool(_key) ?? true;
    _loaded = true;
  }

  static Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    _enabled = value;
    await p.setBool(_key, value);
  }
}

/// نغمة مميزة لكل نوع، على الويب والجوال وسطح المكتب.
void playInAppNotificationChime({String kind = 'notice'}) {
  final sound = switch (kind) {
    'alert' || 'chat' => AlertSoundKind.deal,
    _ => AlertSoundKind.system,
  };
  unawaited(AlertAudio.play(sound));
}
