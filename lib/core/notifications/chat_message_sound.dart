import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'alert_audio.dart';

/// صوت خفيف عند وصول رسالة من الطرف الآخر. لا يُشغَّل لرسالة المرسل نفسه.
abstract final class ChatMessageSoundPrefs {
  static const String _key = 'chat_message_sound_enabled';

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

void playChatIncomingMessageSound() {
  unawaited(AlertAudio.play(AlertSoundKind.chat));
}
