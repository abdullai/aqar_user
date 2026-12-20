// Top-level background handler — must stay in its own library (vm entry-point).
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/branding/app_branding.dart';
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return;
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // FCM/OS displays notification payloads automatically in the background;
  // this handler cannot enforce local preferences before that display.
  if (message.notification != null) return;

  final data = message.data;
  if (data.isEmpty) return;

  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  if (prefs.getBool('alerts_master_enabled') == false ||
      prefs.getBool('alerts_quiet_mode') == true) {
    return;
  }
  final conversationId = (data['conversation_id'] ?? '').toString().trim();
  final type = (data['type'] ?? '').toString().toLowerCase();
  final isChat = conversationId.isNotEmpty ||
      type.contains('chat') ||
      type.contains('message');
  if (isChat && prefs.getBool('chat_notifications_enabled') == false) {
    return;
  }
  final soundEnabled = prefs.getBool(isChat
          ? 'chat_message_sound_enabled'
          : 'in_app_notification_sound_enabled') ??
      true;
  final vibrationEnabled = prefs.getBool('haptics_enabled') ?? true;

  final body = (data['body'] ?? data['body_ar'] ?? '').toString().trim();
  final title = (data['title'] ?? data['title_ar'] ?? AppBranding.brandNameAr)
      .toString()
      .trim();
  if (title.isEmpty && body.isEmpty) return;
  // شاشة القفل: عنوان العلامة ونص عام فقط. التوجيه يبقى في الحمولة.
  const lockTitle = 'موثوق لاين';
  const lockBody = 'لديك تنبيه جديد · You have a new alert';
  final kind = (data['kind'] ?? 'property').toString();
  final threadTag =
      (data['conversation_id'] ?? data['entity_id'] ?? kind).toString();
  final channelBase = kind == 'support'
      ? 'chat_support'
      : kind == 'reservation'
          ? 'chat_reservation'
          : 'chat_property';
  // Android channel sound/vibration cannot be changed after creation.
  final channelId =
      '${channelBase}_s${soundEnabled ? 1 : 0}_v${vibrationEnabled ? 1 : 0}';

  const androidInit = AndroidInitializationSettings('@drawable/ic_stat_aqar');
  const iosInit = DarwinInitializationSettings();
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    const InitializationSettings(android: androidInit, iOS: iosInit),
  );

  if (defaultTargetPlatform == TargetPlatform.android) {
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        channelId,
        AppBranding.brandNameAr,
        description: 'محادثات، حجوزات، وتنبيهات',
        importance: Importance.high,
        playSound: soundEnabled,
        enableVibration: vibrationEnabled,
      ),
    );
  }

  final id = message.messageId?.hashCode.abs() ??
      DateTime.now().millisecondsSinceEpoch % 100000;

  await plugin.show(
    id,
    lockTitle,
    lockBody,
    NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        AppBranding.brandNameAr,
        channelDescription: 'محادثات، حجوزات، وتنبيهات',
        importance: Importance.high,
        priority: Priority.high,
        playSound: soundEnabled,
        enableVibration: vibrationEnabled,
        icon: 'ic_stat_aqar',
        visibility: NotificationVisibility.private,
        groupKey: threadTag,
        tag: threadTag,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: soundEnabled,
        presentBadge: true,
        threadIdentifier: threadTag,
      ),
    ),
    payload: data.entries.map((e) => '${e.key}=${e.value}').join('&'),
  );
}
