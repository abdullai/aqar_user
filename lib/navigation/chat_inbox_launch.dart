import 'package:flutter/foundation.dart';

import '../services/in_app_notification_hub.dart';

/// وجهة صندوق المحادثات داخل الجرس بعد ضغط «مراسلة».
enum ChatInboxLane { listing, request }

/// يثبّت تبويب الإعلانات أو الطلبات، ويُظهر تنبيهاً على الشاشة مع صوت.
abstract final class ChatInboxLaunch {
  static final ValueNotifier<ChatInboxLane?> pending =
      ValueNotifier<ChatInboxLane?>(null);

  static void arm(ChatInboxLane lane) {
    if (pending.value == lane) {
      pending.value = null;
    }
    pending.value = lane;
    final request = lane == ChatInboxLane.request;
    InAppNotificationHub.presentLocal(
      type: request ? 'market_request_chat' : 'listing_chat',
      titleAr: request ? 'مراسلة الطلب' : 'مراسلة الإعلان',
      titleEn: request ? 'Request message' : 'Listing message',
      bodyAr: request
          ? 'فُتحت المراسلة في تبويب الطلبات.'
          : 'فُتحت المراسلة في تبويب الإعلانات.',
      bodyEn: request
          ? 'The conversation opened in Requests.'
          : 'The conversation opened in Listings.',
    );
  }

}
