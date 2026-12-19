import 'package:shared_preferences/shared_preferences.dart';

import 'chat_message_sound.dart';
import 'in_app_notification_sound.dart';
import '../../services/chat_notification_prefs.dart';

/// طبقة إعدادات واحدة للتنبيه والصوت والكتم ووضع الهدوء.
/// المفاتيح القديمة تبقى مصدر صوت التنبيه وصوت الدردشة حتى لا تضيع اختيارات المستخدم.
abstract final class AlertPreferences {
  static const _masterKey = 'alerts_master_enabled';
  static const _quietKey = 'alerts_quiet_mode';
  static const _browserKey = 'alerts_browser_enabled';

  static bool masterEnabled = true;
  static bool quietMode = false;
  static bool browserAlertsEnabled = false;
  static bool chatAlertsEnabled = true;

  static Future<void> loadFromPrefs() async {
    await InAppNotificationSoundPrefs.loadFromPrefs();
    await ChatMessageSoundPrefs.loadFromPrefs();
    final prefs = await SharedPreferences.getInstance();
    masterEnabled = prefs.getBool(_masterKey) ?? true;
    quietMode = prefs.getBool(_quietKey) ?? false;
    browserAlertsEnabled = prefs.getBool(_browserKey) ?? false;
    chatAlertsEnabled = await ChatNotificationPrefs.isEnabled();
  }

  static Future<void> setMasterEnabled(bool value) async {
    masterEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_masterKey, value);
  }

  static Future<void> setQuietMode(bool value) async {
    quietMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_quietKey, value);
  }

  static Future<void> setBrowserAlertsEnabled(bool value) async {
    browserAlertsEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_browserKey, value);
  }

  static Future<void> setChatAlertsEnabled(bool value) async {
    chatAlertsEnabled = value;
    await ChatNotificationPrefs.setEnabled(value);
  }

  /// الشريط والصوت يتوقفان في وضع الهدوء. عدّاد الجرس يبقى.
  static bool get bannersAllowed => masterEnabled && !quietMode;

  static bool get alertSoundAllowed =>
      masterEnabled && !quietMode && InAppNotificationSoundPrefs.isEnabled;

  static bool get chatSoundAllowed =>
      masterEnabled &&
      !quietMode &&
      chatAlertsEnabled &&
      ChatMessageSoundPrefs.isEnabled;

  static bool get chatBannersAllowed => bannersAllowed && chatAlertsEnabled;
}
