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

  // عند وجود حقل notification يرسم النظام الإشعار تلقائياً في الخلفية (Android/iOS).
  if (message.notification != null) return;

  final data = message.data;
  if (data.isEmpty) return;

  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('alerts_master_enabled') == false) return;
  final conversationId = (data['conversation_id'] ?? '').toString().trim();
  if (conversationId.isNotEmpty &&
      prefs.getBool('chat_notifications_enabled') == false) {
    return;
  }

  final body = (data['body'] ?? data['body_ar'] ?? '').toString().trim();
  final title = (data['title'] ?? data['title_ar'] ?? AppBranding.brandNameAr)
      .toString()
      .trim();
  if (title.isEmpty && body.isEmpty) return;
  // شاشة القفل: عنوان العلامة ونص عام فقط. التوجيه يبقى في الحمولة.
  const lockTitle = 'موثوق لاين';
  const lockBody = 'لديك تنبيه جديد · You have a new alert';
  final kind = (data['kind'] ?? 'property').toString();
  final threadTag = (data['conversation_id'] ?? data['entity_id'] ?? kind)
      .toString();
  final channelId = kind == 'support'
      ? 'chat_support'
      : kind == 'reservation'
          ? 'chat_reservation'
          : 'chat_property';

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
      ),
    );
  }

  final id = message.messageId?.hashCode.abs() ?? DateTime.now().millisecondsSinceEpoch % 100000;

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
        icon: 'ic_stat_aqar',
        visibility: NotificationVisibility.private,
        groupKey: threadTag,
        tag: threadTag,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
        threadIdentifier: threadTag,
      ),
    ),
    payload: data.entries.map((e) => '${e.key}=${e.value}').join('&'),
  );
}
