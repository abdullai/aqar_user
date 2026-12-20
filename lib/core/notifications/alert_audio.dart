import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;

import '../haptics/app_haptics.dart';
import 'alert_preferences.dart';
import 'app_sound_coordinator.dart';

enum AlertSoundKind { chat, deal, system }

/// تشغيل واحد لكل نوع خلال نافذة التهدئة. فشل المتصفح أو صمت الجهاز لا يرمي خطأ.
abstract final class AlertAudio {
  static const cooldown = Duration(milliseconds: 2500);
  static final Map<AlertSoundKind, DateTime> _last = {};

  static bool _allow(AlertSoundKind kind) {
    final now = DateTime.now();
    final previous = _last[kind];
    if (previous != null && now.difference(previous) < cooldown) return false;
    _last[kind] = now;
    return true;
  }

  static Future<void> play(AlertSoundKind kind) async {
    final allowed = switch (kind) {
      AlertSoundKind.chat => AlertPreferences.chatSoundAllowed,
      AlertSoundKind.deal ||
      AlertSoundKind.system =>
        AlertPreferences.alertSoundAllowed,
    };
    if (!allowed) return;
    if (!_allow(kind)) return;

    final asset = switch (kind) {
      AlertSoundKind.chat => 'sounds/chat_tone.wav',
      AlertSoundKind.deal => 'sounds/alert_tone.wav',
      AlertSoundKind.system => 'sounds/notice_tone.wav',
    };
    final volume = switch (kind) {
      AlertSoundKind.chat => kIsWeb ? 0.42 : 0.36,
      AlertSoundKind.deal => 0.58,
      AlertSoundKind.system => 0.52,
    };

    try {
      await AppSoundCoordinator.playUiEffect(assetPath: asset, volume: volume);
    } catch (error) {
      if (kDebugMode) debugPrint('AlertAudio.play: $error');
    }

    if (!kIsWeb && kind == AlertSoundKind.chat) {
      AppHaptics.light();
    } else if (!kIsWeb && kind != AlertSoundKind.chat) {
      AppHaptics.medium();
    }
  }
}
