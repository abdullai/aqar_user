import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/branding/app_branding.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../core/notifications/alert_preferences.dart';
import '../core/notifications/browser_alert.dart';
import '../core/notifications/chat_message_sound.dart';
import '../core/notifications/hub_workflow_sound.dart';
import '../core/notifications/in_app_notification_catalog.dart';
import '../core/notifications/in_app_notification_sound.dart';
import '../core/notifications/lock_screen_copy.dart';
import '../core/notifications/open_conversation_gate.dart';
import '../core/notifications/workflow_toast_sound.dart';

/// صف واحد من `in_app_notifications` جاهز للعرض والتوجيه.
class InAppNotificationPayload {
  final String id;
  final String type;
  final String titleAr;
  final String titleEn;
  final String bodyAr;
  final String bodyEn;
  final Map<String, dynamic> rawRow;
  final int groupCount;

  const InAppNotificationPayload({
    required this.id,
    required this.type,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    required this.rawRow,
    this.groupCount = 1,
  });

  InAppNotificationPayload groupedWith(InAppNotificationPayload newer) {
    return InAppNotificationPayload(
      id: newer.id,
      type: newer.type,
      titleAr: newer.titleAr,
      titleEn: newer.titleEn,
      bodyAr: newer.bodyAr,
      bodyEn: newer.bodyEn,
      rawRow: newer.rawRow,
      groupCount: groupCount + newer.groupCount,
    );
  }

  String titleForLang(String lang) {
    final isAr = lang.toLowerCase() != 'en';
    final en = titleEn.trim().isNotEmpty;
    final ar = titleAr.trim().isNotEmpty;
    if (lang == 'en') {
      if (en) return AppBranding.normalizeUserFacing(titleEn, isAr: false);
      if (ar) return AppBranding.normalizeUserFacing(titleAr, isAr: true);
    } else {
      if (ar) return AppBranding.normalizeUserFacing(titleAr, isAr: true);
      if (en) return AppBranding.normalizeUserFacing(titleEn, isAr: false);
    }
    return AppBranding.normalizeUserFacing(
      (rawRow['title'] ?? rawRow['type'] ?? 'Notification').toString(),
      isAr: isAr,
    );
  }

  String bodyForLang(String lang) {
    final isAr = lang.toLowerCase() != 'en';
    final en = bodyEn.trim().isNotEmpty;
    final ar = bodyAr.trim().isNotEmpty;
    if (lang == 'en') {
      if (en) return AppBranding.normalizeUserFacing(bodyEn, isAr: false);
      if (ar) return AppBranding.normalizeUserFacing(bodyAr, isAr: true);
    } else {
      if (ar) return AppBranding.normalizeUserFacing(bodyAr, isAr: true);
      if (en) return AppBranding.normalizeUserFacing(bodyEn, isAr: false);
    }
    return AppBranding.normalizeUserFacing(
      (rawRow['message'] ?? rawRow['body'] ?? '').toString(),
      isAr: isAr,
    );
  }

  factory InAppNotificationPayload.fromRecord(Map<String, dynamic> row) {
    Map<String, dynamic> dataMap = {};
    final rawData = row['data'];
    if (rawData is Map) {
      dataMap = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) {
          dataMap = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    final titleAr =
        (dataMap['title_ar'] ?? dataMap['title'] ?? row['title'] ?? '')
            .toString();
    final titleEn =
        (dataMap['title_en'] ?? dataMap['title'] ?? row['title'] ?? '')
            .toString();
    final bodyAr = (dataMap['body_ar'] ??
            dataMap['body'] ??
            row['message'] ??
            row['body'] ??
            '')
        .toString();
    final bodyEn = (dataMap['body_en'] ??
            dataMap['body'] ??
            row['message'] ??
            row['body'] ??
            '')
        .toString();

    return InAppNotificationPayload(
      id: (row['id'] ?? '').toString(),
      type: (row['type'] ?? '').toString(),
      titleAr: AppBranding.normalizeUserFacing(titleAr, isAr: true),
      titleEn: AppBranding.normalizeUserFacing(titleEn, isAr: false),
      bodyAr: AppBranding.normalizeUserFacing(bodyAr, isAr: true),
      bodyEn: AppBranding.normalizeUserFacing(bodyEn, isAr: false),
      rawRow: Map<String, dynamic>.from(row),
    );
  }
}

/// شريط إشعار عائم + تنسيق أيقونة حسب النوع.
///
/// **العرض:** إشعار واحد مرئي؛ الواردات الأخرى تُصفّ في طابور (حد أقصى [kMaxQueuedToasts]).
/// **متى يظهر:** عند إدراج صف في `in_app_notifications` يطابق المستخدم (Realtime) — مستثنى أنماط OTP/تحقق.
/// **تكرار:** نفس `id` خلال ثانيتين يُهمل (debounce). عند الإغلاق أو انتهاء المؤقت يُعرض التالي مع نغمة.
class InAppNotificationHub {
  InAppNotificationHub._();

  static const int kMaxQueuedToasts = 12;

  static final ValueNotifier<InAppNotificationPayload?> toast =
      ValueNotifier<InAppNotificationPayload?>(null);
  static final ValueNotifier<int> inboxRevision = ValueNotifier<int>(0);

  static final List<InAppNotificationPayload> _queue = [];

  /// يُسجَّل من لوحة المستخدم لتحديث عدّاد الجرس فور وصول إشعار Realtime.
  static VoidCallback? onInboxInvalidate;

  /// يُنقص الجرس فوراً عند ضغطة الإشعار، قبل اكتمال الطلب.
  static void Function(String id)? onMarkedRead;

  static void _invalidateInbox() {
    inboxRevision.value++;
    onInboxInvalidate?.call();
  }

  /// مطابقة الصف للمستخدم الحالي عبر `user_id` فقط.
  /// إعلان المنصة (`audience=platform` بلا user_id) يصل لكل جلسة مسجّلة.
  static String? _sessionUserId;

  /// يُستدعى من اللوحة عند تغيّر الملف. الاسم لا يمنح رؤية إشعارات حساب آخر.
  static void setSessionUsername(String? username) {}

  static void setSessionUserId(String? v) {
    final s = (v ?? '').trim();
    final next = s.isEmpty ? null : s;
    if (next != _sessionUserId) {
      clearQueueAndToast();
    }
    _sessionUserId = next;
  }

  /// تنبيه محلي فوري (فتح مراسلة) دون صف مشترك بين الحسابات.
  static void presentLocal({
    required String type,
    required String titleAr,
    required String titleEn,
    required String bodyAr,
    required String bodyEn,
    Map<String, dynamic>? rawRow,
  }) {
    final payload = InAppNotificationPayload(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      titleAr: titleAr,
      titleEn: titleEn,
      bodyAr: bodyAr,
      bodyEn: bodyEn,
      rawRow: rawRow ?? const <String, dynamic>{},
    );
    if (!_acceptBanner(payload)) return;
    if (_showOrGroup(payload)) {
      playChatIncomingMessageSound();
    }
  }

  static String? _debounceId;
  static DateTime? _debounceAt;

  /// مطابقة صف `in_app_notifications` للمستخدم الحالي (نفس منطق [onInsertRecord]).
  static bool recordMatchesSession(Map<String, dynamic>? record) {
    if (record == null) return false;
    final row = Map<String, dynamic>.from(record);
    final wantUid = (_sessionUserId ?? '').trim();
    if (wantUid.isEmpty) return false;
    final rowUid = (row['user_id'] ?? '').toString().trim();
    if (rowUid.isNotEmpty) return rowUid == wantUid;
    return InAppNotificationCatalog.isPlatformBroadcast(row);
  }

  /// تحديث/حذف صف (قراءة، حذف من الويب/جهاز آخر) — يحدّث عدّاد الجرس دون Toast.
  static void onRecordUpdated(Map<String, dynamic>? record) {
    if (!recordMatchesSession(record)) return;
    _invalidateInbox();
  }

  static void onRecordDeleted(Map<String, dynamic>? record) {
    if (!recordMatchesSession(record)) return;
    _invalidateInbox();
  }

  static void dismiss() {
    toast.value = null;
    _presentNextQueued();
  }

  /// تفريغ كامل عند الخروج / تبديل الحساب — لا تُعرض إشعارات الجلسة السابقة.
  static void clearQueueAndToast() {
    _queue.clear();
    toast.value = null;
    _debounceId = null;
    _debounceAt = null;
  }

  static void _presentNextQueued() {
    if (_queue.isEmpty || toast.value != null) return;
    final next = _queue.removeAt(0);
    toast.value = next;
    playWorkflowToastSound(next.type);
  }

  /// استدعاء من Realtime عند إدراج صف جديد.
  static void onInsertRecord(Map<String, dynamic>? record) {
    if (record == null) return;

    final row = Map<String, dynamic>.from(record);
    if (!recordMatchesSession(row)) return;

    final id = (row['id'] ?? '').toString();
    if (id.isEmpty) return;

    final t = (row['type'] ?? '').toString().toLowerCase();
    if (t.contains('otp') ||
        t.contains('pin') ||
        t.contains('verify') ||
        t.contains('verification') ||
        t.contains('recovery') ||
        t.contains('mfa') ||
        t.contains('2fa')) {
      return;
    }

    final now = DateTime.now();
    if (_debounceId == id &&
        _debounceAt != null &&
        now.difference(_debounceAt!) < const Duration(seconds: 2)) {
      return;
    }
    _debounceId = id;
    _debounceAt = now;

    final payload = InAppNotificationPayload.fromRecord(row);
    _invalidateInbox();
    if (!_acceptBanner(payload)) return;
    if (_showOrGroup(payload)) _playSoundForPayload(payload);
    _maybeBrowserAlert(payload);
  }

  static bool _isChatPayload(InAppNotificationPayload payload) {
    final t = payload.type.toLowerCase();
    return t.contains('chat') || t.contains('message');
  }

  static String conversationIdOf(InAppNotificationPayload payload) {
    final data = InAppNotificationCatalog.parseDataColumn(payload.rawRow);
    return (data[InAppDataKeys.conversationId] ??
            payload.rawRow['conversation_id'] ??
            '')
        .toString()
        .trim();
  }

  static String threadKey(InAppNotificationPayload payload) {
    final cid = conversationIdOf(payload);
    if (cid.isNotEmpty) return 'chat:$cid';
    final data = InAppNotificationCatalog.parseDataColumn(payload.rawRow);
    final entity = (payload.rawRow['entity_id'] ?? data['entity_id'] ?? '')
        .toString()
        .trim();
    if (entity.isNotEmpty) return '${payload.type}:$entity';
    return payload.type;
  }

  static bool _acceptBanner(InAppNotificationPayload payload) {
    if (!AlertPreferences.bannersAllowed) return false;
    if (_isChatPayload(payload) && !AlertPreferences.chatBannersAllowed) {
      return false;
    }
    final cid = conversationIdOf(payload);
    if (_isChatPayload(payload) && OpenConversationGate.isOpen(cid)) {
      return false;
    }
    return true;
  }

  /// يعيد true إذا عُرض إشعار جديد يستحق صوتاً. التجميع لا يعيد الصوت.
  static bool _showOrGroup(InAppNotificationPayload payload) {
    final key = threadKey(payload);
    final current = toast.value;
    if (current != null && threadKey(current) == key) {
      toast.value = current.groupedWith(payload);
      return false;
    }
    final queued = _queue.indexWhere((item) => threadKey(item) == key);
    if (queued >= 0) {
      _queue[queued] = _queue[queued].groupedWith(payload);
      return false;
    }
    if (toast.value != null) {
      if (_queue.length < kMaxQueuedToasts) _queue.add(payload);
      return false;
    }
    toast.value = payload;
    return true;
  }

  static void _maybeBrowserAlert(InAppNotificationPayload payload) {
    if (!kIsWeb) return;
    if (!AlertPreferences.browserAlertsEnabled) return;
    if (!browserTabHidden()) return;
    showBrowserAlert(
      title: LockScreenCopy.title,
      body: LockScreenCopy.body,
      tag: threadKey(payload),
    );
  }

  static void _playSoundForPayload(InAppNotificationPayload payload) {
    try {
      final t = payload.type.toLowerCase();
      if (t == InAppNotifTypes.photoShootOfferReceived) {
        playHubWorkflowSound(HubWorkflowSoundKind.newOffer);
        return;
      }
      if (t == InAppNotifTypes.photoShootOfferAccepted) {
        playHubWorkflowSound(HubWorkflowSoundKind.contractSuccess);
        return;
      }
      final dataRaw = payload.rawRow['data'];
      Map<String, dynamic>? data;
      if (dataRaw is Map) {
        data = Map<String, dynamic>.from(dataRaw);
      } else if (dataRaw is String && dataRaw.isNotEmpty) {
        try {
          final parsed = jsonDecode(dataRaw);
          if (parsed is Map) data = Map<String, dynamic>.from(parsed);
        } catch (_) {}
      }
      final soundHint = (data?['sound'] ?? '').toString().toLowerCase();
      // last_call أو expired_72h → استخدم نغمة الـpermitWarning (الأبرز).
      if (soundHint == 'last_call' ||
          t.contains('last_call') ||
          t.contains('expired_72h') ||
          t.contains('permit.expired') ||
          t.contains('contract.expired')) {
        playHubWorkflowSound(HubWorkflowSoundKind.permitWarning);
        return;
      }
      if (t.contains('chat') || t.contains('message')) {
        playChatIncomingMessageSound();
        return;
      }
      if (t.contains('support')) {
        playInAppNotificationChime(kind: 'support');
        return;
      }
      if (t.contains('account_role_change')) {
        playInAppNotificationChime(kind: 'success');
        return;
      }
    } catch (_) {}
    playInAppNotificationChime();
  }

  static IconData iconForType(String type, {String entityType = ''}) {
    return InAppNotificationCatalog.iconFor(
      type: type,
      entityType: entityType,
    );
  }

  static Color accentForType(String type, {String entityType = ''}) {
    return InAppNotificationCatalog.accentFor(
      type: type,
      entityType: entityType,
    );
  }
}

/// يضبطه الـ router عند فتح إشعار يحتاج تبويبات لوحة المستخدم.
class InAppDashboardDeepLink {
  InAppDashboardDeepLink._();

  static final ValueNotifier<Map<String, dynamic>?> pending =
      ValueNotifier<Map<String, dynamic>?>(null);

  /// تسجّلها لوحة المستخدم: تفتح الإعلان فوق الشاشة الحالية دون إغلاقها.
  static Future<bool> Function(String propertyId)? openPropertyAbove;

  static void clear() {
    pending.value = null;
  }
}
