import 'package:flutter/foundation.dart';

/// صورة الحساب الحالي. أي شاشة تستمع هنا تتحدث فور نجاح الرفع
/// دون انتظار إعادة تحميل أو تسجيل خروج.
abstract final class ProfileAvatarHub {
  static final ValueNotifier<String> url = ValueNotifier<String>('');

  static String? uid;

  static void publish(String userId, String avatarUrl) {
    final id = userId.trim();
    final next = avatarUrl.trim();
    final changed = uid != (id.isEmpty ? null : id) || url.value != next;
    uid = id.isEmpty ? null : id;
    if (!changed) return;
    url.value = id.isEmpty ? '' : next;
  }

  static void clear() {
    uid = null;
    if (url.value.isEmpty) return;
    url.value = '';
  }
}
