import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_sound_coordinator.dart';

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
  if (!InAppNotificationSoundPrefs.isEnabled) return;
  final asset = switch (kind) {
    'support' => 'sounds/support_tone.wav',
    'alert' => 'sounds/alert_tone.wav',
    'success' => 'sounds/success_tone.wav',
    'chat' => 'sounds/chat_tone.wav',
    _ => 'sounds/notice_tone.wav',
  };
  unawaited(
    AppSoundCoordinator.playUiEffect(
      assetPath: asset,
      volume: 0.72,
    ),
  );
  if (!kIsWeb) unawaited(_nativeInAppBannerFeedback());
}

Future<void> _nativeInAppBannerFeedback() async {
  try {
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      await HapticFeedback.mediumImpact();
    }
  } catch (_) {}
  try {
    SystemSound.play(SystemSoundType.click);
  } catch (_) {}
}
