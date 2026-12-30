// ignore_for_file: unused_element, unused_element_parameter, unused_field

// lib/screens/chat_page.dart
import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:aqar_user/core/platform/viewport_scroll_policy.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:flutter/services.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../core/gestures/app_keyboard_inset.dart';
import '../core/navigation/safe_overlay_pop.dart';
import '../core/marketing/marketer_owner_chat_intro_ar.dart';
import '../core/notifications/chat_message_sound.dart';
import '../core/notifications/open_conversation_gate.dart';
import '../core/notifications/in_app_notifications.dart';
import '../core/session/app_session.dart';
import '../core/utils/date_helper.dart';
import '../core/utils/display_ids.dart';
import '../core/workflow/listing_workflow.dart';
import '../l10n/app_localizations.dart';
import '../navigation/chat_inbox_launch.dart';
import '../navigation/chat_navigation.dart';
import '../services/chat_inbox_service.dart';
import '../services/communication_hub_service.dart';
import '../services/in_app_notification_hub.dart';
import '../services/chat_peer_service.dart';
import '../services/chat_presence_service.dart';
import '../services/chat_typing_service.dart';
import '../services/org_team_service.dart';
import '../services/reservations_service.dart';
import '../widgets/app_logo_loading.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/chat_peer_profile_sheet.dart';
import '../core/chat/chat_bubble_palette.dart';
import '../widgets/inbox_bulk_toolbar.dart';
import '../widgets/inbox_surface_chrome.dart';
import '../widgets/swipe_actions_tile.dart';
import '../widgets/user_presence_strip.dart';
import '../core/presence/presence_display_prefs.dart';
import 'package:aqar_user/widgets/app_notice.dart';

enum ConversationKind { support, property, direct, agencyTeam, marketRequest }

enum _ChatInboxFilter { all, inquiries, personal, agency, support }

// ألوان قريبة من واتساب (خلفية المحادثة + فقاعات)
const Color _kWaChatBg = Color(0xFFECE5DD);
const Color _kWaBubbleSent = Color(0xFFDCF8C6);
const Color _kWaBubbleReceived = Color(0xFFFFFFFF);
const Color _kWaTimeColor = Color(0xFF667781);

DateTime? _parseMsgTs(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toLocal();
}

String _fmtMsgTimeFromRow(Map<String, dynamic> m, {required bool isAr}) {
  final dt = _parseMsgTs(m['created_at']);
  if (dt == null) return '';
  return DateHelper.fmtClock(dt);
}

String _fmtChatDayChip(DateTime dt, bool isAr) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return isAr ? 'اليوم' : 'Today';
  if (diff == 1) return isAr ? 'أمس' : 'Yesterday';
  return DateHelper.fmtCivilDate(dt, isAr: isAr);
}

String _fmtMsgInfoTs(DateTime? dt, bool isAr) {
  if (dt == null) return isAr ? '—' : '—';
  return DateHelper.fmtCivilDateTime(dt.toLocal(), isAr: isAr);
}

bool _sameChatCalendarDay(Map<String, dynamic> a, Map<String, dynamic> b) {
  final da = _parseMsgTs(a['created_at']);
  final db = _parseMsgTs(b['created_at']);
  if (da == null || db == null) return false;
  return da.year == db.year && da.month == db.month && da.day == db.day;
}

String _friendlyChatOpenError(Object e, {required bool isAr}) {
  final s = e.toString();
  if (s.contains('42703') ||
      s.contains('listing_request_id') ||
      s.contains('does not exist')) {
    return isAr
        ? 'تعذر فتح المحادثة بسبب اختلاف في قاعدة البيانات. أعد المحاولة بعد التحديث.'
        : 'Could not open chat because of a database mismatch. Retry after updating.';
  }
  if (s.contains('PostgrestException') || s.contains('column')) {
    return isAr
        ? 'تعذر فتح الدردشة حالياً. تحقق من الاتصال ثم أعد المحاولة.'
        : 'Could not open chat right now. Check your connection and retry.';
  }
  if (s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('network')) {
    return isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection';
  }
  return isAr ? 'تعذر فتح الدردشة. أعد المحاولة.' : 'Could not open chat. Please retry.';
}

/// مطابقة رسالة تفاؤلية مع صف من الخادم لتجنّب التكرار عند وصول البث.
bool chatOptimisticRowMatchesServer(
  Map<String, dynamic> optimistic,
  Map<String, dynamic> server,
) {
  final oid = (optimistic['id'] ?? '').toString().trim();
  final sid = (server['id'] ?? '').toString().trim();
  // بعد تأكيد الإدراج نستبدل id التفاؤلي بالـ id الحقيقي ونُبقي الصف حتى يصل البث.
  if (oid.isNotEmpty && sid.isNotEmpty && oid == sid) return true;
  if (!oid.startsWith('__opt__')) return false;
  final optPost = (optimistic['org_channel_post_id'] ?? '').toString().trim();
  final srvPost = (server['org_channel_post_id'] ?? '').toString().trim();
  if (optPost.isNotEmpty &&
      srvPost.isNotEmpty &&
      optPost == srvPost) {
    return true;
  }
  if ((optimistic['sender_id'] ?? '').toString() !=
      (server['sender_id'] ?? '').toString()) {
    return false;
  }
  if ((optimistic['receiver_id'] ?? '').toString() !=
      (server['receiver_id'] ?? '').toString()) {
    return false;
  }
  final oc = (optimistic['content'] ?? '').toString().trim();
  final sc = (server['content'] ?? '').toString().trim();
  if (oc != sc) return false;
  final ou = (optimistic['attachment_url'] ?? '').toString().trim();
  final su = (server['attachment_url'] ?? '').toString().trim();
  if (ou != su) return false;
  final optMs = optimistic['_opt_ms'];
  if (optMs is! int) return false;
  final sdt = _parseMsgTs(server['created_at']);
  if (sdt == null) return false;
  final diff = sdt.millisecondsSinceEpoch - optMs;
  return diff >= -5000 && diff < 120000;
}

/// دمج الرسائل التفاؤلية (الأحدث أولاً مثل بث Supabase).
List<Map<String, dynamic>> chatMergeOptimisticIntoStream(
  List<Map<String, dynamic>> streamRows,
  List<Map<String, dynamic>> optimisticForConv,
) {
  if (optimisticForConv.isEmpty) return streamRows;
  final matched = <String>{};
  for (final r in streamRows) {
    for (final o in optimisticForConv) {
      if (chatOptimisticRowMatchesServer(o, r)) {
        matched.add((o['id'] ?? '').toString());
      }
    }
  }
  final pending = optimisticForConv
      .where((o) => !matched.contains((o['id'] ?? '').toString()))
      .map(Map<String, dynamic>.from)
      .toList();
  if (pending.isEmpty) return streamRows;
  return <Map<String, dynamic>>[...pending, ...streamRows];
}

String? _blankToNull(dynamic raw) {
  final s = (raw ?? '').toString().trim();
  return s.isEmpty ? null : s;
}

String _chatInitialLetter(String name) {
  final t = name.trim();
  if (t.isEmpty) return '?';
  return t.substring(0, 1).toUpperCase();
}

// =========================
// Model
// =========================

class _ConversationInfo {
  final String id;
  final String counterpartyId;
  final String? title;

  const _ConversationInfo({
    required this.id,
    required this.counterpartyId,
    required this.title,
  });
}

class _ChatListRow {
  final String conversationId;
  final String kind;
  final String? title;
  final String? otherUserId;
  final String? otherFullName;
  final String? otherPhone;
  final String? otherAvatarUrl;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int unreadCount;
  /// عند kind = org_team_channel (من get_chat_list2).
  final String? orgId;
  final String? propertyId;
  final String? marketRequestId;
  final List<String> threadIds;

  const _ChatListRow({
    required this.conversationId,
    required this.kind,
    required this.title,
    required this.otherUserId,
    required this.otherFullName,
    required this.otherPhone,
    this.otherAvatarUrl,
    required this.lastMessage,
    required this.lastMessageAt,
    required this.unreadCount,
    this.orgId,
    this.propertyId,
    this.marketRequestId,
    this.threadIds = const [],
  });

  List<String> get allIds =>
      threadIds.isEmpty ? <String>[conversationId] : threadIds;

  _ChatListRow copyUnread(int unread, {List<String>? threadIds}) {
    return _ChatListRow(
      conversationId: conversationId,
      kind: kind,
      title: title,
      otherUserId: otherUserId,
      otherFullName: otherFullName,
      otherPhone: otherPhone,
      otherAvatarUrl: otherAvatarUrl,
      lastMessage: lastMessage,
      lastMessageAt: lastMessageAt,
      unreadCount: unread,
      orgId: orgId,
      propertyId: propertyId,
      marketRequestId: marketRequestId,
      threadIds: threadIds ?? this.threadIds,
    );
  }

  static _ChatListRow fromMap(Map<String, dynamic> m) {
    DateTime? dt;
    final raw = m['last_message_at'];
    if (raw is String && raw.isNotEmpty) {
      dt = DateTime.tryParse(raw)?.toLocal();
    } else if (raw is DateTime) {
      dt = raw.toLocal();
    }

    int unread = 0;
    final ur = m['unread_count'];
    if (ur is int) unread = ur;
    if (ur is num) unread = ur.toInt();

    final orgRaw = m['org_id'];
    final orgStr =
        orgRaw == null ? '' : orgRaw.toString().trim();

    return _ChatListRow(
      conversationId: (m['conversation_id'] ?? '').toString(),
      kind: (m['kind'] ?? '').toString(),
      title: (m['title'] as String?)?.trim(),
      otherUserId: (m['other_user_id'] ?? '').toString().trim().isEmpty
          ? null
          : (m['other_user_id'] ?? '').toString().trim(),
      otherFullName: (m['other_full_name'] as String?)?.trim(),
      otherPhone: (m['other_phone'] as String?)?.trim(),
      otherAvatarUrl: (m['other_avatar_url'] as String?)?.trim(),
      lastMessage: (m['last_message'] as String?)?.trim(),
      lastMessageAt: dt,
      unreadCount: unread,
      orgId: orgStr.isEmpty ? null : orgStr,
      propertyId: _blankToNull(m['property_id']),
      marketRequestId: _blankToNull(m['market_request_id']),
    );
  }
}

class ChatPage extends StatefulWidget {
  final bool isAr;

  /// إذا مررته سيفتح المحادثة مباشرة
  final String? conversationId;

  /// فتح محادثة عقار
  final String? propertyId;
  final String? reservationId;

  /// الطرف الآخر (المسوّق/الدعم). في محادثة العقار إذا لم يمرر يُستنتج من properties (مسوّق لا المالك).
  final String? counterpartyId;

  /// عنوان اختياري للمحادثة
  final String? title;

  /// نوع المحادثة عند الفتح المباشر بدون conversationId
  final ConversationKind? kind;

  /// UUID لحساب الدعم (messages.receiver_id NOT NULL)
  final String? supportUserId;

  /// طلب سوق (محادثة مع صاحب الطلب أو مع مقدّم عرض)
  final String? marketRequestId;

  /// نص يُملأ في حقل الإرسال بعد اكتمال التهيئة (مثلاً تمهيد عربي من مسار التسويق).
  final String? initialDraftMessage;

  /// يضع المسودة في حقل الكتابة دون إرسال، ليعدّلها المرسل أو يحذفها.
  final bool seedComposerOnly;

  /// داخل [UserDashboard] / مركز تواصل بلا [AppBar] مزدوج: الشريط الخارجي للوحة يحمل العنوان والرجوع.
  final bool embedInParentDashboardShell;

  /// يُستدعى بعد قراءة محادثة أو تحديث الصندوق (شارة الجرس وتبويب المحادثات).
  final VoidCallback? onInboxSurfaceChanged;

  /// صورة الطرف الآخر إن عُرفت قبل فتح المحادثة (من قائمة المحادثات).
  final String? initialPeerAvatarUrl;

  /// يرفع قائمة النقاط الثلاث إلى صف العنوان بدل صف التصفية.
  final void Function(
    List<InboxOverflowAction> actions,
    ValueChanged<String> onSelected,
  )? onBindOverflow;

  /// يرفع زر البحث إلى صف العنوان بجانب النقاط الثلاث.
  final void Function(VoidCallback toggleSearch)? onBindSearch;

  const ChatPage({
    super.key,
    this.isAr = true,
    this.embedInParentDashboardShell = false,
    this.onInboxSurfaceChanged,
    this.initialPeerAvatarUrl,
    this.onBindOverflow,
    this.onBindSearch,
    this.conversationId,
    this.propertyId,
    this.reservationId,
    this.counterpartyId,
    this.title,
    this.kind,
    this.supportUserId,
    this.marketRequestId,
    this.initialDraftMessage,
    this.seedComposerOnly = false,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final _sb = Supabase.instance.client;

  String get _uid => _sb.auth.currentUser?.id ?? '';
  bool get _isGuest => _uid.isEmpty;

  /// فُتحت المحادثة مباشرة من شاشة خارجية (تصاريح، عقار، …) بدون قائمة داخلية.
  bool get _openedDirectlyFromExternal =>
      (widget.propertyId ?? '').trim().isNotEmpty ||
      (widget.counterpartyId ?? '').trim().isNotEmpty ||
      (widget.conversationId ?? '').trim().isNotEmpty ||
      (widget.reservationId ?? '').trim().isNotEmpty ||
      (widget.marketRequestId ?? '').trim().isNotEmpty;

  bool _booting = true;
  String? _bootError;

  String? _activeConversationId;
  bool _threadArrivalHint = false;
  ConversationKind? _activeKind;
  String? _activeTitle;

  /// الطرف الآخر الحقيقي (receiver_id)
  String? _activeCounterpartyId;

  /// عرض في شريط الدردشة (صورة + اسم مثل واتساب)
  String? _peerDisplayName;
  String? _peerAvatarUrl;

  final TextEditingController _tc = TextEditingController();
  final bool _sending = false;
  ChatTypingSession? _typing;

  bool _bootStarted = false;

  /// نبض «آخر ظهور» للمستخدم الحالي أثناء فتح شاشة الدردشة
  Timer? _presenceTimer;
  bool _presenceStarted = false;

  // list refresh key
  int _listReloadTick = 0;

  /// تظهر فور الإرسال ثم تُزال عند تأكيد الصف من الخادم أو عند الفشل.
  final List<Map<String, dynamic>> _optimisticMessages =
      <Map<String, dynamic>>[];

  /// kind الخام من `conversations.kind` (مثل `org_team_channel`).
  String? _activeConversationKindRaw;

  /// `conversations.org_id` عند قناة الفريق.
  String? _activeOrgId;

  /// مالك المنشأة — صلاحيات حذف منشورات قناة الفريق.
  bool _isOrgOwner = false;

  /// رقم الإعلان/الطلب المستخرج من سياق المحادثة (للنص الافتتاحي والعرض).
  String? _resolvedListingCode;

  /// property_id من صف المحادثة إن وُجد.
  String? _conversationPropertyId;

  bool _legacyIntroRepairStarted = false;

  List<InboxOverflowAction> _inboxOverflow = const [];
  ValueChanged<String>? _onInboxOverflow;
  VoidCallback? _toggleInboxSearch;

  void _bindInboxSearch(VoidCallback toggle) {
    _toggleInboxSearch = toggle;
    widget.onBindSearch?.call(toggle);
  }

  void _bindInboxOverflow(
    List<InboxOverflowAction> actions,
    ValueChanged<String> onSelected,
  ) {
    if (!mounted) return;
    _onInboxOverflow = onSelected;
    final same = _inboxOverflow.length == actions.length &&
        [
          for (var i = 0; i < actions.length; i++)
            _inboxOverflow[i].value == actions[i].value &&
                _inboxOverflow[i].label == actions[i].label,
        ].every((ok) => ok);
    if (same) return;
    setState(() => _inboxOverflow = actions);
  }

  @override
  void initState() {
    super.initState();
    final seeded = (widget.initialPeerAvatarUrl ?? '').trim();
    if (seeded.isNotEmpty) _peerAvatarUrl = seeded;
    WidgetsBinding.instance.addObserver(this);
    _tc.addListener(_onComposerTyping);
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _tc.removeListener(_onComposerTyping);
    _tc.dispose();
    unawaited(_typing?.dispose());
    OpenConversationGate.clearIf(_activeConversationId);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ChatPresenceService.ping(_sb));
    }
  }

  void _onComposerTyping() {
    _typing?.onComposerChanged(_tc.text);
  }

  Future<void> _attachTyping(String conversationId) async {
    final cid = conversationId.trim();
    if (cid.isEmpty || _uid.isEmpty) return;
    if (_typing?.conversationId == cid) return;
    final prev = _typing;
    _typing = null;
    await prev?.dispose();
    if (!mounted) return;
    final next = ChatTypingSession(
      sb: _sb,
      conversationId: cid,
      myUserId: _uid,
    );
    _typing = next;
    await next.start();
    if (mounted) setState(() {});
  }

  static const String _kConversationSelect =
      'id, kind, title, user_id, counterparty_id, org_id, '
      'property_id, reservation_id, market_request_id';

  Future<Map<String, dynamic>?> _fetchConversationRow(String id) async {
    final cid = id.trim();
    if (cid.isEmpty) return null;
    Future<Map<String, dynamic>?> trySelect(String cols) async {
      try {
        final row = await _sb.from('conversations').select(cols).eq('id', cid).maybeSingle();
        if (row == null) return null;
        return Map<String, dynamic>.from(row);
      } catch (_) {
        return null;
      }
    }

    return await trySelect(_kConversationSelect) ??
        await trySelect('*') ??
        await trySelect('id, kind, title, user_id, counterparty_id, org_id');
  }

  String _widgetKindRaw() {
    switch (widget.kind) {
      case ConversationKind.support:
        return 'support';
      case ConversationKind.direct:
        return 'direct';
      case ConversationKind.marketRequest:
        return 'market_request';
      case ConversationKind.agencyTeam:
        return 'org_team_channel';
      case ConversationKind.property:
        return 'property';
      case null:
        return 'property';
    }
  }

  Map<String, dynamic> _syntheticConversationFromWidget(String id) {
    return <String, dynamic>{
      'id': id,
      'kind': _widgetKindRaw(),
      'title': widget.title,
      'user_id': _uid,
      'counterparty_id': (widget.counterpartyId ?? '').trim(),
      'org_id': null,
      'property_id': widget.propertyId,
      'reservation_id': widget.reservationId,
      'market_request_id': widget.marketRequestId,
    };
  }

  void _schedulePresenceLoop() {
    if (_isGuest || _uid.isEmpty) return;
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(ChatPresenceService.ping(_sb));
    });
    unawaited(ChatPresenceService.ping(_sb));
  }

  // =========================
  // Helpers
  // =========================

  void _showSnack(String msg) {
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(msg)),
    );
  }

  /// ✅ يحدد الطرف الآخر الصحيح اعتمادًا على user_id / counterparty_id
  String? _resolveOtherPartyId(Map<String, dynamic> conv) {
    final userId = (conv['user_id'] ?? '').toString().trim();
    final cpId = (conv['counterparty_id'] ?? '').toString().trim();

    if (_uid.isEmpty) return null;

    if (_uid == userId) return cpId.isEmpty ? null : cpId;
    if (_uid == cpId) return userId.isEmpty ? null : userId;

    // fallback
    if (cpId.isNotEmpty && cpId != _uid) return cpId;
    if (userId.isNotEmpty && userId != _uid) return userId;
    return null;
  }

  ConversationKind _parseKind(dynamic raw) {
    final k = (raw ?? '').toString().toLowerCase().trim();
    if (k == 'support') return ConversationKind.support;
    if (k == 'direct') return ConversationKind.direct;
    if (k == 'market_request') return ConversationKind.marketRequest;
    if (k == 'org_team_channel' ||
        k == 'org' ||
        k == 'team' ||
        k == 'agency' ||
        k == 'agency_team' ||
        k == 'organization') {
      return ConversationKind.agencyTeam;
    }
    return ConversationKind.property;
  }

  String _defaultTitleFor(ConversationKind kind) {
    if (kind == ConversationKind.support) {
      return widget.isAr ? 'دعم النظام' : 'System support';
    }
    if (kind == ConversationKind.direct) {
      return widget.isAr ? 'شخصي' : 'Personal';
    }
    if (kind == ConversationKind.agencyTeam) {
      return widget.isAr ? 'فريق / وسائط' : 'Agency & media';
    }
    if (kind == ConversationKind.marketRequest) {
      return widget.isAr ? 'طلب عقاري' : 'Property request';
    }
    return widget.isAr ? 'استفسارات إعلان' : 'Ad inquiries';
  }

  Future<void> _loadPeerProfile(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) return;
    try {
      final row = await ChatPeerService.fetchProfile(_sb, id);
      if (!mounted) return;
      setState(() {
        _peerDisplayName = ChatPeerService.displayName(row, widget.isAr);
        final av = (row?['avatar_url'] ?? '').toString().trim();
        _peerAvatarUrl = av.isNotEmpty ? av : _peerAvatarUrl;
      });
    } catch (_) {}
  }

  // =========================
  // Boot
  // =========================

  Future<void> _boot() async {
    if (_bootStarted) return;
    _bootStarted = true;

    if (_isGuest) {
      setState(() {
        _booting = false;
        _bootError = widget.isAr
            ? 'يجب تسجيل الدخول لعرض الدردشة'
            : 'You must log in to use chat';
      });
      return;
    }

    if (!mounted) return;

    try {
      // 1) فتح مباشر عبر conversationId
      final directCid = (widget.conversationId ?? '').trim();
      if (directCid.isNotEmpty) {
        Map<String, dynamic>? conv;
        try {
          conv = await _fetchConversationRow(directCid);
        } catch (_) {
          conv = null;
        }

        if (!mounted) return;

        final opened = conv ?? _syntheticConversationFromWidget(directCid);

        final kindStr = (opened['kind'] ?? '').toString().toLowerCase().trim();
        final otherEarly = _resolveOtherPartyId(opened);
        final teamWithoutPeer = otherEarly == null ||
            otherEarly.isEmpty ||
            otherEarly == _uid;
        if (kindStr == 'org_team_channel' && teamWithoutPeer) {
          final ownerId = (opened['user_id'] ?? '').toString().trim();
          final orgId = opened['org_id'] == null
              ? ''
              : opened['org_id'].toString().trim();
          if (orgId.isNotEmpty) {
            final peer =
                ownerId.isNotEmpty ? ownerId : (_uid.isNotEmpty ? _uid : '');
            setState(() {
              _activeConversationId = (opened['id'] ?? '').toString();
              _activeConversationKindRaw = 'org_team_channel';
              _activeOrgId = orgId;
              _activeKind = _parseKind('org_team_channel');
              _activeTitle = (opened['title'] as String?)?.trim();
              _activeCounterpartyId = peer.isNotEmpty ? peer : null;
              _booting = false;
            });
            if (peer.isNotEmpty) {
              unawaited(_loadPeerProfile(peer));
            }
            unawaited(_resolveOrgOwnerFlag(orgId));
            unawaited(_markReadSafe());
            return;
          }
        }

        var otherPartyId = _resolveOtherPartyId(opened);
        final fromWidgetPeer = (widget.counterpartyId ?? '').trim();
        if ((otherPartyId == null || otherPartyId.trim().isEmpty) &&
            fromWidgetPeer.isNotEmpty) {
          otherPartyId = fromWidgetPeer;
        }
        if (otherPartyId == null || otherPartyId.trim().isEmpty) {
          throw Exception(widget.isAr
              ? 'تعذر تحديد الطرف الآخر'
              : 'Cannot resolve other party');
        }

        setState(() {
          _activeConversationId = (opened['id'] ?? '').toString();
          _activeConversationKindRaw = (opened['kind'] ?? '').toString();
          _activeOrgId = opened['org_id'] == null
              ? null
              : opened['org_id'].toString().trim().isEmpty
                  ? null
                  : opened['org_id'].toString().trim();
          _activeKind = _parseKind(opened['kind']);
          _activeTitle = (opened['title'] as String?)?.trim();
          _activeCounterpartyId = otherPartyId;
          _conversationPropertyId = (opened['property_id'] ??
                  widget.propertyId ??
                  '')
              .toString()
              .trim();
          if ((_conversationPropertyId ?? '').isEmpty) {
            _conversationPropertyId = null;
          }
          _booting = false;
        });

        unawaited(_loadPeerProfile(otherPartyId));
        // ✅ مثل واتساب: عند فتح المحادثة نعلّم الرسائل كمقروءة
        unawaited(_markReadSafe());
        unawaited(_resolveListingCodeForActiveConversation(opened));
        return;
      }

      // 2) فتح محادثة عقار (رقم العقار دون نوع صريح = محادثة إعلان)
      if ((widget.kind == ConversationKind.property ||
              (widget.kind == null &&
                  (widget.marketRequestId ?? '').trim().isEmpty)) &&
          (widget.propertyId ?? '').trim().isNotEmpty) {
        final info = await _getOrCreatePropertyConversation(
          propertyId: widget.propertyId!.trim(),
          reservationId: (widget.reservationId ?? '').trim().isEmpty
              ? null
              : widget.reservationId!.trim(),
          title: widget.title,
        );

        if (!mounted) return;

        setState(() {
          _activeConversationId = info.id;
          _activeKind = ConversationKind.property;
          _activeConversationKindRaw = 'property';
          _activeOrgId = null;
          _activeTitle = (info.title ?? '').trim().isEmpty
              ? _defaultTitleFor(ConversationKind.property)
              : info.title!.trim();
          _activeCounterpartyId = info.counterpartyId;
          _booting = false;
        });

        unawaited(_loadPeerProfile(info.counterpartyId));
        unawaited(_markReadSafe());
        return;
      }

      // 3) فتح دعم
      if (widget.kind == ConversationKind.support) {
        final supportId = (widget.supportUserId ?? '').trim();
        if (supportId.isEmpty) {
          throw Exception(widget.isAr
              ? 'يجب تحديد supportUserId (UUID) لأن receiver_id في messages لا يقبل null'
              : 'supportUserId is required because messages.receiver_id is NOT NULL');
        }

        final info = await _getOrCreateSupportConversation(
          supportUserId: supportId,
          title: widget.title,
        );

        if (!mounted) return;

        setState(() {
          _activeConversationId = info.id;
          _activeKind = ConversationKind.support;
          _activeConversationKindRaw = 'support';
          _activeOrgId = null;
          _activeTitle = (info.title ?? '').trim().isEmpty
              ? _defaultTitleFor(ConversationKind.support)
              : info.title!.trim();
          _activeCounterpartyId = info.counterpartyId; // = supportId
          _booting = false;
        });

        unawaited(_loadPeerProfile(info.counterpartyId));
        unawaited(_markReadSafe());
        return;
      }

      // 3b) محادثة مباشرة مع عضو فريق (نفس المؤسسة)
      if (widget.kind == ConversationKind.direct) {
        final peer = (widget.counterpartyId ?? '').trim();
        if (peer.isEmpty) {
          throw Exception(widget.isAr
              ? 'تعذر فتح المحادثة: الطرف الآخر غير محدد'
              : 'Cannot open chat: peer not set');
        }

        final info = await _ensureDirectConversationWithPeer(peer);

        if (!mounted) return;

        setState(() {
          _activeConversationId = info.id;
          _activeKind = ConversationKind.direct;
          _activeConversationKindRaw = 'direct';
          _activeOrgId = null;
          _activeTitle = (info.title ?? '').trim().isEmpty
              ? _defaultTitleFor(ConversationKind.direct)
              : info.title!.trim();
          _activeCounterpartyId = info.counterpartyId;
          _booting = false;
        });

        unawaited(_loadPeerProfile(info.counterpartyId));
        unawaited(_markReadSafe());
        return;
      }

      // 3c) محادثة طلب سوق
      if (widget.kind == ConversationKind.marketRequest &&
          (widget.marketRequestId ?? '').trim().isNotEmpty) {
        final peerOpt = (widget.counterpartyId ?? '').trim();
        String? cid;
        try {
          cid = await ReservationsService.getOrCreateMarketRequestConversation(
            marketRequestId: widget.marketRequestId!.trim(),
            counterpartyId: peerOpt.isEmpty ? null : peerOpt,
          );
        } catch (_) {
          cid = null;
        }

        if (!mounted) return;

        if (cid == null || cid.isEmpty) {
          throw Exception(widget.isAr
              ? 'لا يوجد اتصال أو تعذر فتح المحادثة'
              : 'Offline or could not open chat');
        }

        Map<String, dynamic>? conv;
        try {
          conv = await _fetchConversationRow(cid);
        } catch (_) {
          conv = null;
        }

        if (!mounted) return;

        final opened = conv ??
            <String, dynamic>{
              'id': cid,
              'user_id': _uid,
              'counterparty_id': peerOpt,
              'title': widget.title,
            };

        final otherPartyId = _resolveOtherPartyId(opened);
        if (otherPartyId == null || otherPartyId.trim().isEmpty) {
          throw Exception(widget.isAr
              ? 'تعذر تحديد الطرف الآخر'
              : 'Cannot resolve other party');
        }

        final t = (opened['title'] as String?)?.trim();

        setState(() {
          _activeConversationId = cid;
          _activeKind = ConversationKind.marketRequest;
          _activeConversationKindRaw = 'market_request';
          _activeOrgId = null;
          _activeTitle = (t ?? '').isEmpty
              ? _defaultTitleFor(ConversationKind.marketRequest)
              : t!;
          _activeCounterpartyId = otherPartyId;
          _booting = false;
        });

        unawaited(_loadPeerProfile(otherPartyId));
        unawaited(_markReadSafe());
        return;
      }

      // 4) قائمة المحادثات
      setState(() {
        _activeConversationId = null;
        _activeKind = null;
        _activeConversationKindRaw = null;
        _activeOrgId = null;
        _activeTitle = null;
        _activeCounterpartyId = null;
        _booting = false;
      });
    } catch (e) {
      final openingThread = _openedDirectlyFromExternal || widget.kind != null;
      setState(() {
        _booting = false;
        _bootError = openingThread
            ? _friendlyChatOpenError(e, isAr: widget.isAr)
            : null;
      });
    } finally {
      if (mounted && !_booting && _bootError == null && !_isGuest) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (!_presenceStarted) {
            _presenceStarted = true;
            _schedulePresenceLoop();
          }
          unawaited(_maybeSendOpeningIntroOnce());
          unawaited(_repairLegacyOpeningMessageIfNeeded());
          final cid = (_activeConversationId ?? '').trim();
          if (cid.isNotEmpty) unawaited(_attachTyping(cid));
        });
      }
    }
  }

  Future<void> _resolveListingCodeForActiveConversation(
    Map<String, dynamic> conv,
  ) async {
    final fromRow = MarketerOwnerChatIntroAr.tenDigitListingCodeFromRow(conv);
    if (fromRow.isNotEmpty) {
      if (mounted) setState(() => _resolvedListingCode = fromRow);
      return;
    }
    final pid = (conv['property_id'] ??
            _conversationPropertyId ??
            widget.propertyId ??
            '')
        .toString()
        .trim();
    if (pid.isNotEmpty) {
      final code = await _resolveListingPublicCodeForProperty(pid);
      if (code.isNotEmpty && mounted) {
        setState(() {
          _resolvedListingCode = code;
          _conversationPropertyId = pid;
        });
        return;
      }
    }
    final mrid = (conv['market_request_id'] ??
            conv['listing_request_id'] ??
            widget.marketRequestId ??
            '')
        .toString()
        .trim();
    if (mrid.isEmpty) return;
    try {
      final row = await _sb
          .from('market_property_requests')
          .select(
            'listing_request_public_code, public_code, request_public_code, '
            'listing_public_code',
          )
          .eq('id', mrid)
          .maybeSingle();
      if (row == null) return;
      final code = MarketerOwnerChatIntroAr.tenDigitListingCodeFromRow(
        Map<String, dynamic>.from(row),
      );
      if (code.isNotEmpty && mounted) {
        setState(() => _resolvedListingCode = code);
      }
    } catch (_) {}
  }

  Future<String> _resolveListingPublicCodeForProperty(String propertyId) async {
    final pid = propertyId.trim();
    if (pid.isEmpty) return '';
    try {
      final row = await _sb
          .from('properties')
          .select(
            'listing_public_code, public_code, listing_code, ad_number, '
            'listing_request_public_code',
          )
          .eq('id', pid)
          .maybeSingle();
      if (row == null) return '';
      final code = MarketerOwnerChatIntroAr.tenDigitListingCodeFromRow(
        Map<String, dynamic>.from(row),
      );
      if (code.isNotEmpty) return code;
      for (final k in const [
        'listing_public_code',
        'public_code',
        'listing_code',
        'ad_number',
        'listing_request_public_code',
      ]) {
        final raw = (row[k] ?? '').toString().trim();
        final digits = raw.replaceAll(RegExp(r'[^\d]'), '');
        if (digits.length >= 6) {
          return digits.length >= 10
              ? DisplayIds.tenDigit(digits)
              : digits;
        }
      }
    } catch (_) {}
    return '';
  }

  /// يصلح رسالة افتتاحية قديمة (تكرار العلامة / رقم —) في قاعدة البيانات مرة واحدة.
  Future<void> _repairLegacyOpeningMessageIfNeeded() async {
    if (_legacyIntroRepairStarted) return;
    _legacyIntroRepairStarted = true;
    final cid = (_activeConversationId ?? '').trim();
    if (cid.isEmpty || _uid.isEmpty || !mounted) return;

    try {
      final peerId = (_activeCounterpartyId ?? '').trim();
      if (peerId.isNotEmpty && (_peerDisplayName ?? '').trim().isEmpty) {
        await _loadPeerProfile(peerId);
      }
      if ((_resolvedListingCode ?? '').isEmpty) {
        final pid = (_conversationPropertyId ?? widget.propertyId ?? '').trim();
        if (pid.isNotEmpty) {
          final code = await _resolveListingPublicCodeForProperty(pid);
          if (code.isNotEmpty && mounted) {
            setState(() => _resolvedListingCode = code);
          }
        }
      }

      final existing = await _sb
          .from('messages')
          .select('id, sender_id, content')
          .eq('conversation_id', cid)
          .eq('sender_id', _uid)
          .order('created_at', ascending: true)
          .limit(8);
      final rows = existing;
      for (final e in rows) {
        final content = (e['content'] ?? '').toString();
        if (!MarketerOwnerChatIntroAr.needsLegacyRepair(content)) continue;
        final mid = (e['id'] ?? '').toString().trim();
        if (mid.isEmpty) continue;
        final fixed = MarketerOwnerChatIntroAr.repairLegacyIntro(
          content,
          partnerName: (_peerDisplayName ?? '').trim(),
          listingCode: (_resolvedListingCode ?? '').trim(),
          isAr: widget.isAr,
        );
        if (fixed.trim().isEmpty || fixed == content) continue;
        await _sb.from('messages').update({'content': fixed}).eq('id', mid);
        break;
      }
    } catch (_) {}
  }

  /// يُرسل النص الافتتاحي مرة واحدة فقط لنفس المحادثة، مع إثراء الاسم والرقم.
  Future<void> _maybeSendOpeningIntroOnce() async {
    final cid = (_activeConversationId ?? '').trim();
    if (cid.isEmpty || !mounted) return;

    var draft = (widget.initialDraftMessage ?? '').trim();
    if (draft.isEmpty) return;

    // النص الذكي لأول مراسلة فقط: أي رسالة سابقة تُبقي الحقل فارغاً.
    try {
      final existing = await _sb
          .from('messages')
          .select('id')
          .eq('conversation_id', cid)
          .limit(1);
      if (existing.isNotEmpty) return;
    } catch (_) {
      // عند فشل الفحص: لا تُكرّر النص.
      return;
    }

    final peerId = (_activeCounterpartyId ?? '').trim();
    if (peerId.isNotEmpty && (_peerDisplayName ?? '').trim().isEmpty) {
      await _loadPeerProfile(peerId);
    }

    draft = await _enrichOpeningDraft(draft);
    if (!mounted || draft.trim().isEmpty) return;
    if (_tc.text.trim().isEmpty) {
      _tc.text = draft;
      _tc.selection = TextSelection.collapsed(offset: _tc.text.length);
    }
    if (widget.seedComposerOnly) return;
    await _sendChatPayload(content: draft, clearInput: true);
  }

  Future<String> _enrichOpeningDraft(String draft) async {
    var out = draft.trim();
    if (out.isEmpty) return out;

    final peer = (_peerDisplayName ?? '').trim();
    if (peer.isNotEmpty) {
      out = out.replaceAll(
        'شريكنا العقاري شريكنا العقاري',
        peer,
      );
      // إن بقي الاسم العام فقط والنظير معروف: أدرج الاسم بعد التحية.
      if (!out.contains(peer) &&
          (out.contains('شريكنا العقاري،') ||
              out.contains('شريكنا العقاري '))) {
        out = out.replaceFirst('شريكنا العقاري', peer);
      }
    }

    if (out.contains('رقم —') ||
        out.contains('رقم قيد التعيين') ||
        out.contains('no. —') ||
        out.contains('no. pending')) {
      var code = (_resolvedListingCode ?? '').trim();
      if (code.isEmpty) {
        code = await _resolveListingPublicCode();
      }
      if (code.isNotEmpty) {
        out = out
            .replaceAll('رقم —', 'رقم $code')
            .replaceAll('رقم قيد التعيين', 'رقم $code')
            .replaceAll('no. —', 'no. $code')
            .replaceAll('no. pending', 'no. $code');
      }
    }
    return out;
  }

  Future<String> _resolveListingPublicCode() async {
    final cached = (_resolvedListingCode ?? '').trim();
    if (cached.isNotEmpty) return cached;
    final pid =
        (_conversationPropertyId ?? widget.propertyId ?? '').trim();
    if (pid.isEmpty) return '';
    final code = await _resolveListingPublicCodeForProperty(pid);
    if (code.isNotEmpty && mounted) {
      setState(() => _resolvedListingCode = code);
    }
    return code;
  }

  // =========================
  // WhatsApp-like: Mark Read
  // =========================

  Future<void> _markReadSafe() async {
    final cid = (_activeConversationId ?? '').trim();
    if (cid.isEmpty) return;

    final session = context.read<AppSession>();
    final marked = await session.runNetworkGuarded<int>(
      context: context,
      showDialogOnNoInternet: false,
      action: () async {
        final res =
            await _sb.rpc('mark_conversation_read', params: {'p_cid': cid});
        try {
          await _sb
              .rpc('mark_chat_messages_read_receipts', params: {'p_cid': cid});
        } catch (_) {}
        if (res is int) return res;
        if (res is num) return res.toInt();
        return 0;
      },
    );
    if ((marked ?? 0) > 0) {
      widget.onInboxSurfaceChanged?.call();
      InAppNotificationHub.onInboxInvalidate?.call();
    }
  }

  // =========================
  // Conversations CRUD
  // =========================

  Future<_ConversationInfo> _getOrCreateSupportConversation({
    required String supportUserId,
    String? title,
  }) async {
    final session = context.read<AppSession>();

    final existing = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .select('id, title, user_id, counterparty_id')
            .eq('kind', 'support')
            .or(
              'and(user_id.eq.$_uid,counterparty_id.eq.$supportUserId),and(user_id.eq.$supportUserId,counterparty_id.eq.$_uid)',
            )
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      },
    );

    if (existing != null && (existing['id'] ?? '').toString().isNotEmpty) {
      final other = _resolveOtherPartyId(existing) ?? supportUserId;
      return _ConversationInfo(
        id: (existing['id'] as String),
        counterpartyId: other,
        title: (existing['title'] as String?)?.trim(),
      );
    }

    if (!mounted) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    final inserted = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .insert({
              'kind': 'support',
              'user_id': _uid,
              'counterparty_id': supportUserId,
              'title': (title ?? _defaultTitleFor(ConversationKind.support))
                  .toString(),
            })
            .select('id, counterparty_id, title')
            .single();
      },
    );

    if (inserted == null) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    return _ConversationInfo(
      id: (inserted['id'] as String),
      counterpartyId: (inserted['counterparty_id'] as String).trim(),
      title: (inserted['title'] as String?)?.trim(),
    );
  }

  Future<_ConversationInfo> _getOrCreatePropertyConversation({
    required String propertyId,
    String? reservationId,
    String? title,
  }) async {
    final session = context.read<AppSession>();

    // counterparty دائماً المسوّق من الصف (لا نستخدم ownerId المُمرَّر قديماً كطرف).
    String? resolvedTitle = title;

    final row = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('properties')
            .select(
              'owner_id, title, published_by_marketer_id, selected_marketer_id',
            )
            .eq('id', propertyId)
            .maybeSingle();
      },
    );

    if (row == null) {
      final peer = (widget.counterpartyId ?? '').trim();
      if (peer.isNotEmpty && peer != _uid) {
        return _ensureDirectConversationWithPeer(peer);
      }
      throw Exception(
        widget.isAr
            ? 'تعذر فتح المحادثة مع الطرف الآخر'
            : 'Could not open the chat with the other party',
      );
    }

    final listingMarketer =
        ReservationsService.marketerCounterpartyIdForPropertyChat(
      Map<String, dynamic>.from(row),
    );
    final hintedPeer = (widget.counterpartyId ?? '').trim();
    // طرف الإعلان (المالك/المسوّق) يراسل الشخص المحدد؛ غيره يراسل المسوّق فقط.
    final listingSide = _uid == (row['owner_id'] ?? '').toString().trim() ||
        _uid == listingMarketer;
    var marketerId =
        listingSide && hintedPeer.isNotEmpty && hintedPeer != _uid
            ? hintedPeer
            : listingMarketer ?? (hintedPeer.isNotEmpty ? hintedPeer : null);
    if ((resolvedTitle ?? '').trim().isEmpty) {
      resolvedTitle = (row['title'] as String?)?.trim();
    }
    if (marketerId == _uid) {
      final hinted = (widget.counterpartyId ?? '').trim();
      final owner = (row['owner_id'] ?? '').toString().trim();
      marketerId = hinted.isNotEmpty && hinted != _uid
          ? hinted
          : (owner.isNotEmpty && owner != _uid ? owner : null);
    }

    if ((marketerId ?? '').trim().isEmpty) {
      throw Exception(widget.isAr
          ? 'لا يوجد مسوّق مسؤول عن هذا الإعلان. التواصل يكون مع المسوّق فقط.'
          : 'No marketer is assigned to this listing. Chat is with the marketer only.');
    }

    if (marketerId == _uid) {
      throw Exception(widget.isAr
          ? 'لا يمكن فتح دردشة مع نفسك'
          : 'Cannot open chat with yourself');
    }

    if (!mounted) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    try {
      final rpc = await _sb.rpc('ensure_property_conversation_v1', params: {
        'p_property_id': propertyId,
        'p_other': marketerId,
        'p_title': resolvedTitle,
        'p_reservation_id': (reservationId ?? '').trim().isEmpty
            ? null
            : reservationId!.trim(),
      });
      final rpcId = '${rpc ?? ''}'.trim();
      if (rpcId.isNotEmpty && rpcId != 'null') {
        return _ConversationInfo(
          id: rpcId,
          counterpartyId: marketerId!,
          title: resolvedTitle,
        );
      }
    } catch (_) {}

    final existing = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .select('id, title, user_id, counterparty_id')
            .eq('kind', 'property')
            .eq('property_id', propertyId)
            .or(
              'and(user_id.eq.$_uid,counterparty_id.eq.$marketerId),and(user_id.eq.$marketerId,counterparty_id.eq.$_uid)',
            )
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      },
    );

    if (existing != null && (existing['id'] ?? '').toString().isNotEmpty) {
      final other = _resolveOtherPartyId(existing) ?? marketerId!;
      final t = (existing['title'] as String?)?.trim();
      return _ConversationInfo(
        id: (existing['id'] as String),
        counterpartyId: other,
        title: t?.isNotEmpty == true ? t : resolvedTitle,
      );
    }

    if (!mounted) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    final inserted = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .insert({
              'kind': 'property',
              'property_id': propertyId,
              'reservation_id': reservationId,
              'user_id': _uid,
              'counterparty_id': marketerId,
              'title':
                  (resolvedTitle ?? _defaultTitleFor(ConversationKind.property))
                      .toString(),
            })
            .select('id, counterparty_id, title')
            .single();
      },
    );

    if (inserted == null) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    return _ConversationInfo(
      id: (inserted['id'] as String),
      counterpartyId: (inserted['counterparty_id'] as String).trim(),
      title: (inserted['title'] as String?)?.trim(),
    );
  }

  Future<_ConversationInfo> _ensureDirectConversationWithPeer(
      String peerId) async {
    final session = context.read<AppSession>();
    final trimmed = peerId.trim();
    final svc = OrgTeamService(_sb);
    final fromRpc = await svc.ensureDirectConversation(trimmed);
    if (fromRpc != null && fromRpc.isNotEmpty) {
      return _ConversationInfo(
        id: fromRpc,
        counterpartyId: trimmed,
        title:
            (widget.title ?? '').trim().isEmpty ? null : widget.title!.trim(),
      );
    }
    if (!mounted) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }
    return _getOrCreateDirectConversationClient(trimmed, session);
  }

  Future<_ConversationInfo> _getOrCreateDirectConversationClient(
    String peerId,
    AppSession session,
  ) async {
    final existing = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .select('id, title, user_id, counterparty_id')
            .eq('kind', 'direct')
            .or(
              'and(user_id.eq.$_uid,counterparty_id.eq.$peerId),and(user_id.eq.$peerId,counterparty_id.eq.$_uid)',
            )
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      },
    );

    if (existing != null && (existing['id'] ?? '').toString().isNotEmpty) {
      final other = _resolveOtherPartyId(existing) ?? peerId;
      return _ConversationInfo(
        id: (existing['id'] as String),
        counterpartyId: other,
        title: (existing['title'] as String?)?.trim(),
      );
    }

    if (!mounted) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    final titleStr = (widget.title ?? '').trim().isEmpty
        ? _defaultTitleFor(ConversationKind.direct)
        : widget.title!.trim();

    final inserted = await session.runNetworkGuarded<Map<String, dynamic>?>(
      context: context,
      action: () async {
        return await _sb
            .from('conversations')
            .insert({
              'kind': 'direct',
              'user_id': _uid,
              'counterparty_id': peerId,
              'title': titleStr,
            })
            .select('id, counterparty_id, title')
            .single();
      },
    );

    if (inserted == null) {
      throw Exception(
          widget.isAr ? 'لا يوجد اتصال بالإنترنت' : 'No internet connection');
    }

    return _ConversationInfo(
      id: (inserted['id'] as String),
      counterpartyId: (inserted['counterparty_id'] as String).trim(),
      title: (inserted['title'] as String?)?.trim(),
    );
  }

  Future<void> _openConversationFromList(_ChatListRow row) async {
    final kindLower = row.kind.toLowerCase().trim();
    final otherId = (row.otherUserId ?? '').trim();
    if (otherId.isEmpty && kindLower != 'org_team_channel') {
      _showSnack(widget.isAr
          ? 'تعذر فتح المحادثة: الطرف الآخر غير معروف'
          : 'Cannot open: unknown counterparty');
      return;
    }

    var kind = _parseKind(row.kind);
    if (otherId.isNotEmpty && kind == ConversationKind.agencyTeam) {
      kind = ConversationKind.direct;
    }
    final t = (row.title ?? '').trim().isNotEmpty
        ? row.title!.trim()
        : (row.otherFullName ?? '').trim().isNotEmpty
            ? row.otherFullName!.trim()
            : _defaultTitleFor(kind);

    // دائماً طبقة ملء الشاشة فوق الجذر (مثل واتساب) — لا تُفتح داخل الهب/القائمة.
    await ChatNavigation.push(
      context,
      isAr: widget.isAr,
      conversationId: row.conversationId,
      counterpartyId: otherId.isNotEmpty ? otherId : null,
      title: t,
      kind: kind,
      peerAvatarUrl: row.otherAvatarUrl,
    );
    if (!mounted) return;
    setState(() => _listReloadTick++);
    widget.onInboxSurfaceChanged?.call();
    InAppNotificationHub.onInboxInvalidate?.call();
  }

  Future<void> _resolveOrgOwnerFlag(String? orgId) async {
    final oid = (orgId ?? '').trim();
    if (oid.isEmpty) {
      if (mounted) setState(() => _isOrgOwner = false);
      return;
    }
    try {
      final ctx = await OrgTeamService(_sb).myOrgContext();
      final myOrg = (ctx?['org_id'] ?? '').toString().trim();
      final isOwner = ctx?['is_owner'] == true;
      if (mounted) {
        setState(() => _isOrgOwner = myOrg == oid && isOwner);
      }
    } catch (_) {
      if (mounted) setState(() => _isOrgOwner = false);
    }
  }

  Future<void> _backToList() async {
    if (_openedDirectlyFromExternal) {
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop();
        return;
      }
    }
    OpenConversationGate.clearIf(_activeConversationId);
    setState(() {
      _optimisticMessages.clear();
      _activeConversationId = null;
      _threadArrivalHint = false;
      _activeKind = null;
      _activeConversationKindRaw = null;
      _activeOrgId = null;
      _activeTitle = null;
      _activeCounterpartyId = null;
      _peerDisplayName = null;
      _peerAvatarUrl = null;
      _tc.clear();
      _listReloadTick++; // refresh list when returning
    });
  }

  // =========================
  // Messages: send
  // =========================

  Future<void> _sendMessage() async {
    final txt = _tc.text.trim();
    if (txt.isEmpty) return;
    await _sendChatPayload(
      content: txt,
      clearInput: true,
    );
  }

  /// إرسال نص و/أو مرفق (صورة، موقع، إلخ) — يُحدّث الإشعار الداخلي للمستلم.
  Future<void> _sendChatPayload({
    required String content,
    String? attachmentUrl,
    String? attachmentType,
    bool clearInput = false,
  }) async {
    final cid = (_activeConversationId ?? '').trim();
    if (cid.isEmpty) return;

    final trimmed = content.trim();
    if (trimmed.isEmpty &&
        (attachmentUrl == null || attachmentUrl.trim().isEmpty)) {
      return;
    }

    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      final orgId = (_activeOrgId ?? '').trim();
      if (orgId.isEmpty) {
        if (mounted) {
          _showSnack(widget.isAr
              ? 'تعذر تحديد المؤسسة'
              : 'Organization not set');
        }
        return;
      }
      if ((attachmentUrl ?? '').trim().isNotEmpty) {
        if (mounted) {
          _showSnack(widget.isAr
              ? 'قناة الفريق: النص فقط في هذه المرحلة'
              : 'Team channel: text only for now');
        }
        return;
      }
      if (trimmed.isEmpty) return;

      final session = context.read<AppSession>();
      final optId = '__opt__${const Uuid().v4()}';
      final optMs = DateTime.now().millisecondsSinceEpoch;
      final optimisticRow = <String, dynamic>{
        'id': optId,
        'sender_id': _uid,
        'receiver_id': _uid,
        'conversation_id': cid,
        'content': trimmed,
        'created_at': DateTime.fromMillisecondsSinceEpoch(optMs, isUtc: true)
            .toIso8601String(),
        '_opt_ms': optMs,
      };

      setState(() {
        _optimisticMessages.insert(0, optimisticRow);
        if (clearInput) _tc.clear();
      });

      try {
        final postId = await session.runNetworkGuarded<String?>(
          context: context,
          action: () async {
            return await OrgTeamService(_sb).insertOrgTeamChannelPost(
              orgId: orgId,
              body: trimmed,
            );
          },
        );

        if (postId == null || postId.isEmpty) {
          if (mounted) {
            setState(() {
              _optimisticMessages.removeWhere((m) => m['id'] == optId);
            });
            _showSnack(widget.isAr ? 'فشل الإرسال' : 'Send failed');
          }
          return;
        }

        if (mounted) {
          setState(() {
            final ix = _optimisticMessages.indexWhere((m) => m['id'] == optId);
            if (ix != -1) {
              final prev = Map<String, dynamic>.from(_optimisticMessages[ix]);
              prev['org_channel_post_id'] = postId;
              _optimisticMessages[ix] = prev;
            }
          });
        }

        if (mounted) {
          try {
            final myRow = await _sb
                .from('messages')
                .select(
                  'id, sender_id, receiver_id, conversation_id, content, '
                  'created_at, attachment_url, attachment_type, read_at, '
                  'delivered_at, edited_at, deleted_for_everyone_at, '
                  'org_channel_post_id',
                )
                .eq('conversation_id', cid)
                .eq('org_channel_post_id', postId)
                .eq('receiver_id', _uid)
                .maybeSingle();
            if (myRow != null && mounted) {
              final real = Map<String, dynamic>.from(myRow);
              real['_opt_ms'] = optMs;
              setState(() {
                final ix =
                    _optimisticMessages.indexWhere((m) => m['id'] == optId);
                if (ix != -1) {
                  _optimisticMessages[ix] = real;
                }
              });
            }
          } catch (_) {}
        }

        if (!mounted) return;

        unawaited(
          session.runNetworkGuarded<void>(
            context: context,
            action: () async {
              await _sb.from('conversations').update({
                'updated_at': DateTime.now().toUtc().toIso8601String()
              }).eq('id', cid);
            },
            showDialogOnNoInternet: false,
          ),
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _optimisticMessages.removeWhere((m) => m['id'] == optId);
          });
          _showSnack(widget.isAr ? 'فشل الإرسال: $e' : 'Send failed: $e');
        }
      }
      return;
    }

    final receiverId = (_activeCounterpartyId ?? '').trim();
    if (receiverId.isEmpty) {
      _showSnack(widget.isAr
          ? 'تعذر تحديد الطرف الآخر لإرسال الرسالة'
          : 'Cannot determine receiver');
      return;
    }

    final session = context.read<AppSession>();
    final displayBody =
        trimmed.isNotEmpty ? trimmed : (widget.isAr ? 'مرفق' : 'Attachment');

    final payload = <String, dynamic>{
      'sender_id': _uid,
      'receiver_id': receiverId,
      'conversation_id': cid,
      'content': trimmed.isEmpty ? ' ' : trimmed,
    };
    final au = attachmentUrl?.trim() ?? '';
    final at = attachmentType?.trim().toLowerCase() ?? '';
    if (au.isNotEmpty) {
      payload['attachment_url'] = au;
      if (at.isNotEmpty) payload['attachment_type'] = at;
    }

    final optId = '__opt__${const Uuid().v4()}';
    final optMs = DateTime.now().millisecondsSinceEpoch;
    final optimisticRow = <String, dynamic>{
      'id': optId,
      'sender_id': _uid,
      'receiver_id': receiverId,
      'conversation_id': cid,
      'content': payload['content'],
      if (payload.containsKey('attachment_url'))
        'attachment_url': payload['attachment_url'],
      if (payload.containsKey('attachment_type'))
        'attachment_type': payload['attachment_type'],
      'created_at': DateTime.fromMillisecondsSinceEpoch(optMs, isUtc: true)
          .toIso8601String(),
      '_opt_ms': optMs,
    };

    setState(() {
      _optimisticMessages.insert(0, optimisticRow);
      if (clearInput) _tc.clear();
    });

    try {
      Future<Map<String, dynamic>?> insertOnce(
          Map<String, dynamic> pl) async {
        return session.runNetworkGuarded<Map<String, dynamic>?>(
          context: context,
          action: () async {
            final row = await _sb
                .from('messages')
                .insert(pl)
                .select(
                  'id, sender_id, receiver_id, conversation_id, content, '
                  'created_at, attachment_url, attachment_type, read_at, '
                  'delivered_at, edited_at, deleted_for_everyone_at',
                )
                .maybeSingle();
            if (row == null) return null;
            return Map<String, dynamic>.from(row);
          },
        );
      }

      var inserted = await insertOnce(payload);
      if (!mounted) return;
      if (inserted == null && au.isNotEmpty) {
        payload.remove('attachment_url');
        payload.remove('attachment_type');
        if (trimmed.isEmpty) {
          payload['content'] = '${widget.isAr ? 'مرفق' : 'Attachment'}\n$au';
        }
        inserted = await insertOnce(payload);
      }

      if (inserted == null) {
        if (mounted) {
          setState(() {
            _optimisticMessages.removeWhere((m) => m['id'] == optId);
          });
          _showSnack(widget.isAr ? 'فشل الإرسال' : 'Send failed');
        }
        return;
      }

      if (mounted) {
        // أبقِ الرسالة ظاهرة فوراً: استبدل الصف التفاؤلي بالصف الحقيقي حتى يصل البث.
        final real = Map<String, dynamic>.from(inserted);
        real['_opt_ms'] = optMs;
        setState(() {
          final ix = _optimisticMessages.indexWhere((m) => m['id'] == optId);
          if (ix != -1) {
            _optimisticMessages[ix] = real;
          }
        });
      }

      try {
        await InAppNotificationWriter.insert(
          _sb,
          userId: receiverId,
          type: InAppNotifTypes.chatMessage,
          data: {
            WorkflowNotificationKeys.role: 'peer',
            WorkflowNotificationKeys.mainTab: WorkflowMainSections.chat,
            WorkflowNotificationKeys.deepRoute: InAppDeepRoutes.chat,
            InAppDataKeys.conversationId: cid,
            'kind': InAppNotifTypes.chatMessage,
            'counterparty_id': _uid,
            'sender_id': _uid,
            'inbox_lane': _activeKind == ConversationKind.marketRequest ||
                    (widget.marketRequestId ?? '').trim().isNotEmpty
                ? 'request'
                : 'listing',
            if ((widget.propertyId ?? _conversationPropertyId ?? '')
                .trim()
                .isNotEmpty)
              'property_id':
                  (widget.propertyId ?? _conversationPropertyId ?? '').trim(),
            if ((widget.marketRequestId ?? '').trim().isNotEmpty)
              'market_request_id': widget.marketRequestId!.trim(),
            'title_ar': 'رسالة جديدة',
            'title_en': 'New message',
            'body_ar': displayBody.length > 100
                ? '${displayBody.substring(0, 100)}…'
                : displayBody,
            'body_en': displayBody.length > 100
                ? '${displayBody.substring(0, 100)}…'
                : displayBody,
          },
        );
      } catch (_) {}

      if (!mounted) return;

      unawaited(
        session.runNetworkGuarded<void>(
          context: context,
          action: () async {
            await _sb.from('conversations').update({
              'updated_at': DateTime.now().toUtc().toIso8601String()
            }).eq('id', cid);
          },
          showDialogOnNoInternet: false,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _optimisticMessages.removeWhere((m) => m['id'] == optId);
        });
        _showSnack(widget.isAr ? 'فشل الإرسال: $e' : 'Send failed: $e');
      }
    }
  }

  Future<void> _onAttachmentMenu(String kind) async {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      _showSnack(widget.isAr
          ? 'قناة الفريق: النص فقط حالياً'
          : 'Team channel: text only for now');
      return;
    }
    switch (kind) {
      case 'media':
        await _attachSendImage();
        break;
      case 'loc':
        await _attachSendLocation();
        break;
      case 'contact':
        await _attachShareContact();
        break;
      default:
        break;
    }
  }

  Future<void> _attachSendImage() async {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      _showSnack(widget.isAr
          ? 'قناة الفريق: النص فقط حالياً'
          : 'Team channel: text only for now');
      return;
    }
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 88,
    );
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    if (bytes.isEmpty) return;
    final cid = (_activeConversationId ?? '').trim();
    if (cid.isEmpty) return;
    // نفس بادئة 20260472_storage_market_request_covers.sql حتى تعمل RLS دون سياسات chat_uploads إضافية.
    final path = 'market-requests/$_uid/chat/$cid/${const Uuid().v4()}.jpg';
    try {
      await _sb.storage.from('property-images').uploadBinary(
            path,
            bytes,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      final url = _sb.storage.from('property-images').getPublicUrl(path);
      final cap = _tc.text.trim();
      await _sendChatPayload(
        content: cap,
        attachmentUrl: url,
        attachmentType: 'image',
        clearInput: cap.isNotEmpty,
      );
    } catch (e) {
      if (mounted) {
        _showSnack(widget.isAr
            ? 'تعذّر رفع الصورة. تحقق من الصلاحيات أو حجم الملف.\n$e'
            : 'Could not upload image.\n$e');
      }
    }
  }

  Future<void> _attachSendLocation() async {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      _showSnack(widget.isAr
          ? 'قناة الفريق: النص فقط حالياً'
          : 'Team channel: text only for now');
      return;
    }
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          _showSnack(widget.isAr
              ? 'يلزم السماح بالموقع لإرساله.'
              : 'Location permission is required.');
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      final url =
          'https://www.google.com/maps/search/?api=1&query=${pos.latitude},${pos.longitude}';
      final line =
          widget.isAr ? '📍 موقعي الحالي: $url' : '📍 My location: $url';
      await _sendChatPayload(
        content: line,
        attachmentUrl: url,
        attachmentType: 'location',
      );
    } catch (e) {
      if (mounted) {
        _showSnack(
            widget.isAr ? 'تعذّر جلب الموقع: $e' : 'Location failed: $e');
      }
    }
  }

  Future<void> _attachShareContact() async {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      _showSnack(widget.isAr
          ? 'قناة الفريق: النص فقط حالياً'
          : 'Team channel: text only for now');
      return;
    }
    final phoneCtl = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(widget.isAr ? 'مشاركة رقم' : 'Share a number'),
          content: AqarTextField(
            controller: phoneCtl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: widget.isAr ? '+966…' : '+966…',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(widget.isAr ? 'إرسال' : 'Send'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    final raw = phoneCtl.text.trim();
    phoneCtl.dispose();
    if (raw.isEmpty) return;
    final line = widget.isAr ? '📇 جهة اتصال: $raw' : '📇 Contact: $raw';
    await _sendChatPayload(
      content: line,
      attachmentType: 'contact',
    );
  }

  // =========================
  // WhatsApp-like: List via RPC
  // =========================

  Future<List<_ChatListRow>> _loadChatList({bool archivedOnly = false}) async {
    Future<List<_ChatListRow>> parse(dynamic res) async {
      if (res == null) return <_ChatListRow>[];
      final List data = (res is List) ? res : <dynamic>[];
      final rows = data
          .whereType<Map<String, dynamic>>()
          .map(_ChatListRow.fromMap)
          .where((r) => r.conversationId.trim().isNotEmpty)
          .toList();

      final ids = rows
          .map((r) => r.otherUserId)
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList();
      if (ids.isEmpty) return rows;

      Map<String, Map<String, dynamic>> profiles = {};
      try {
        profiles = await ChatPeerService.fetchProfilesBatch(_sb, ids);
      } catch (_) {}
      return rows.map((r) {
        final oid = r.otherUserId ?? '';
        final p = profiles[oid];
        if (p == null) return r;
        final av = (p['avatar_url'] ?? '').toString().trim();
        final dn = ChatPeerService.displayName(p, widget.isAr);
        final nameOk = (r.otherFullName ?? '').trim().isNotEmpty;
        return _ChatListRow(
          conversationId: r.conversationId,
          kind: r.kind,
          title: r.title,
          otherUserId: r.otherUserId,
          otherFullName: nameOk ? r.otherFullName : dn,
          otherPhone: r.otherPhone,
          otherAvatarUrl: av.isNotEmpty ? av : r.otherAvatarUrl,
          lastMessage: r.lastMessage,
          lastMessageAt: r.lastMessageAt,
          unreadCount: r.unreadCount,
          orgId: r.orgId,
          propertyId: r.propertyId,
          marketRequestId: r.marketRequestId,
        );
      }).toList();
    }

    Future<dynamic> rpc() async {
      try {
        return await _sb.rpc('get_chat_list2', params: {
          'p_limit': 80,
          'p_archived_only': archivedOnly,
        });
      } catch (_) {
        return await _sb.rpc('get_chat_list2', params: {'p_limit': 80});
      }
    }

    try {
      return await parse(await rpc());
    } catch (_) {
      try {
        return await parse(await _fallbackConversationList());
      } catch (_) {
        return <_ChatListRow>[];
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fallbackConversationList() async {
    if (_uid.isEmpty) return const [];
    try {
      final res = await _sb
          .from('conversations')
          .select(
            'id, kind, title, user_id, counterparty_id, org_id, updated_at',
          )
          .or('user_id.eq.$_uid,counterparty_id.eq.$_uid')
          .order('updated_at', ascending: false)
          .limit(80);
      final list = res;
      final out = <Map<String, dynamic>>[];
      for (final e in list) {
        final m = Map<String, dynamic>.from(e);
        final uid = (m['user_id'] ?? '').toString();
        final cp = (m['counterparty_id'] ?? '').toString();
        final other = uid == _uid ? cp : uid;
        out.add(<String, dynamic>{
          'conversation_id': m['id'],
          'kind': m['kind'],
          'title': m['title'],
          'other_user_id': other,
          'org_id': m['org_id'],
          'last_message_at': m['updated_at'],
          'unread_count': 0,
        });
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  // =========================
  // UI
  // =========================

  PreferredSizeWidget? _buildOuterAppBar() {
    if (widget.embedInParentDashboardShell) return null;
    final inThread = (_activeConversationId ?? '').isNotEmpty;
    return AppBar(
      automaticallyImplyLeading: false,
      title: inThread
          ? (_typing == null
              ? _threadLead(typing: false)
              : ValueListenableBuilder<bool>(
                  valueListenable: _typing!.peerTyping,
                  builder: (context, typing, _) =>
                      _threadLead(typing: typing),
                ))
          : Text(_appTitle()),
      leading: AppPageCloseButton(
        isArabic: widget.isAr,
        tooltip: widget.isAr ? 'إغلاق' : 'Close',
        onPressed: () => SafeOverlayPop.pop(context),
      ),
      actions: inThread
          ? null
          : [
              IconButton(
                tooltip: widget.isAr ? 'بحث' : 'Search',
                onPressed: _toggleInboxSearch,
                icon: Icon(appGlyph(Icons.search_rounded)),
              ),
              if (_inboxOverflow.isNotEmpty)
                inboxOverflowMenuButton(
                  actions: _inboxOverflow,
                  onSelected: _onInboxOverflow,
                  tooltip: widget.isAr ? 'المزيد' : 'More',
                ),
            ],
    );
  }

  Widget _buildChatMainContent() {
    return _booting
        ? const CartRowSkeletonList(count: 7, topPadding: 12)
        : (_bootError != null)
            ? _ErrorState(
                isAr: widget.isAr,
                text: _bootError!,
                onRetry: () {
                  setState(() {
                    _booting = true;
                    _bootError = null;
                    _bootStarted = false;
                  });
                  _boot();
                },
              )
            : (_activeConversationId ?? '').isEmpty ||
                    widget.embedInParentDashboardShell
                ? _ConversationsListRpc(
                    refreshTick: _listReloadTick,
                    isAr: widget.isAr,
                    currentUserId: _uid,
                    sb: _sb,
                    load: _loadChatList,
                    onOpen: _openConversationFromList,
                    onBindOverflow: widget.onBindOverflow ?? _bindInboxOverflow,
                    onBindSearch: _bindInboxSearch,
                    onInboxChanged: () {
                      widget.onInboxSurfaceChanged?.call();
                      InAppNotificationHub.onInboxInvalidate?.call();
                    },
                  )
                : Column(
                    children: [
                      if (_threadArrivalHint)
                        Material(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          child: InkWell(
                            onTap: () => setState(() => _threadArrivalHint = false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              child: Text(
                                AppLocalizations.of(context)?.chatArrivalHint ??
                                    (widget.isAr
                                        ? 'رسالة جديدة في هذه المحادثة'
                                        : 'New message in this conversation'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: _ChatThread(
                    isAr: widget.isAr,
                    sb: _sb,
                    conversationId: _activeConversationId!,
                    currentUserId: _uid,
                    isOrgOwner: _isOrgOwner,
                    onSend: _sendMessage,
                    onOpenedOrNewData: _markReadSafe,
                    onAttachmentSelected: _onAttachmentMenu,
                    attachmentsEnabled:
                        (_activeConversationKindRaw ?? '')
                                .toLowerCase()
                                .trim() !=
                            'org_team_channel',
                    composerHint:
                        (_activeConversationKindRaw ?? '')
                                    .toLowerCase()
                                    .trim() ==
                                'org_team_channel'
                            ? (widget.isAr
                                ? 'اكتب منشوراً للفريق…'
                                : 'Post to the team…')
                            : null,
                    controller: _tc,
                    sending: _sending,
                    optimisticMessages: _optimisticMessages,
                    introPartnerName: _peerDisplayName,
                    introListingCode: _resolvedListingCode,
                    peerTyping: _typing?.peerTyping,
                    onQuietArrival: () {
                      if (mounted) setState(() => _threadArrivalHint = true);
                    },
                        ),
                      ),
                    ],
                  );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppSession>();

    // ✅ منع أي واجهة شبكية عند عدم وجود إنترنت
    if (!session.hasInternet) {
      return Directionality(
        textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: widget.embedInParentDashboardShell
              ? null
              : AppBar(
                  title: Text(widget.isAr ? 'الدردشة' : 'Chat'),
                ),
          body: _NoInternetState(
            isAr: widget.isAr,
            onRetry: () {
              setState(() {
                _booting = true;
                _bootError = null;
                _bootStarted = false;
              });
              _boot();
            },
          ),
        ),
      );
    }

    // داخل الهب: قائمة فقط دائماً (المحادثة تُفتح فوق الجذر).
    if (widget.embedInParentDashboardShell) {
      return Directionality(
        textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
        child: _buildChatMainContent(),
      );
    }

    OpenConversationGate.setOpen(_activeConversationId);
    return Directionality(
      textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: _buildOuterAppBar(),
        body: _buildChatMainContent(),
      ),
    );
  }

  String _appTitle() {
    if ((_activeConversationId ?? '').isNotEmpty) {
      final t = (_activeTitle ?? '').trim();
      if (t.isNotEmpty) return t;
      if (_activeKind == ConversationKind.support) {
        return _defaultTitleFor(ConversationKind.support);
      }
      if (_activeKind == ConversationKind.direct) {
        return _defaultTitleFor(ConversationKind.direct);
      }
      if (_activeKind == ConversationKind.agencyTeam) {
        return _defaultTitleFor(ConversationKind.agencyTeam);
      }
      if (_activeKind == ConversationKind.marketRequest) {
        return _defaultTitleFor(ConversationKind.marketRequest);
      }
      return _defaultTitleFor(ConversationKind.property);
    }
    return widget.isAr ? 'المحادثات' : 'Chats';
  }

  String _threadBarTitle() {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      final t = (_activeTitle ?? '').trim();
      if (t.isNotEmpty) return t;
      return widget.isAr ? 'قناة الفريق' : 'Team channel';
    }
    final n = (_peerDisplayName ?? '').trim();
    if (n.isNotEmpty) return n;
    final t = (_activeTitle ?? '').trim();
    if (_activeKind == ConversationKind.property) {
      final cp = (_activeCounterpartyId ?? '').trim();
      if (cp.isNotEmpty) {
        return widget.isAr ? 'مسوّق الإعلان' : 'Listing marketer';
      }
      return widget.isAr ? 'دردشة العقار' : 'Property chat';
    }
    if (t.isNotEmpty) return t;
    if (_activeKind == ConversationKind.support) {
      return _defaultTitleFor(ConversationKind.support);
    }
    if (_activeKind == ConversationKind.direct) {
      return _defaultTitleFor(ConversationKind.direct);
    }
    if (_activeKind == ConversationKind.agencyTeam) {
      return _defaultTitleFor(ConversationKind.agencyTeam);
    }
    if (_activeKind == ConversationKind.marketRequest) {
      return _defaultTitleFor(ConversationKind.marketRequest);
    }
    return _defaultTitleFor(ConversationKind.property);
  }

  /// السطر الثاني: للعقار عنوان الإعلان فقط — حالة الاتصال (متصل/آخر ظهور)
  /// يعرضها [UserPresenceStrip] بشكل أصغر ولحظي تحته (بدون تكرار).
  Widget _threadLead({required bool typing}) {
    return _ChatAppBarLead(
      name: _threadBarTitle(),
      subtitle: _threadBarSubtitle(),
      avatarUrl: _peerAvatarUrl,
      isAr: widget.isAr,
      currentUserId: _uid,
      typingLabel: typing
          ? (widget.isAr ? 'يكتب…' : 'typing…')
          : null,
      peerPresenceUserId: () {
        final raw = (_activeConversationKindRaw ?? '').toLowerCase().trim();
        if (raw == 'org_team_channel') return null;
        final p = (_activeCounterpartyId ?? '').trim();
        if (p.isEmpty || _uid.isEmpty || p == _uid) return null;
        return p;
      }(),
      onTap: () {
        final id = (_activeCounterpartyId ?? '').trim();
        if (id.isEmpty) return;
        showChatPeerProfileSheet(
          context: context,
          isAr: widget.isAr,
          userId: id,
          supabase: _sb,
        );
      },
    );
  }

  String? _threadBarSubtitle() {
    if ((_activeConversationKindRaw ?? '').toLowerCase().trim() ==
        'org_team_channel') {
      return widget.isAr
          ? 'منشورات الأعضاء النشطين'
          : 'Posts to all active members';
    }
    if (_activeKind == ConversationKind.property) {
      final prop = (_activeTitle ?? '').trim();
      if (prop.isNotEmpty) {
        final pfx = widget.isAr ? 'العقار' : 'Listing';
        return '$pfx: $prop';
      }
    }
    return null;
  }
}

/// شريط علوي داخل المحادثة: صورة + اسم (مثل واتساب) — الضغط يفتح بيانات المستخدم.
class _ChatAppBarLead extends StatelessWidget {
  final String name;
  final String? subtitle;
  final String? avatarUrl;
  final bool isAr;
  final String currentUserId;
  final String? peerPresenceUserId;
  final String? typingLabel;
  final VoidCallback onTap;

  const _ChatAppBarLead({
    required this.name,
    this.subtitle,
    required this.avatarUrl,
    required this.isAr,
    required this.currentUserId,
    this.peerPresenceUserId,
    this.typingLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sub = (subtitle ?? '').trim();
    final pid = (peerPresenceUserId ?? '').trim();
    final uid = currentUserId.trim();
    final typing = (typingLabel ?? '').trim();
    final showTyping = typing.isNotEmpty;
    final showPresence =
        !showTyping && pid.isNotEmpty && uid.isNotEmpty && pid != uid;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            _ChatListAvatar(
              isSupport: false,
              name: name,
              avatarUrl: avatarUrl,
              radius: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // اسم الشريك: سطر واحد يتكيّف مع العرض بلا لف أو كسر.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      name,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (showTyping)
                    Text(
                      typing,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00A884),
                        height: 1.2,
                      ),
                    )
                  else if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurfaceVariant,
                        height: 1.2,
                      ),
                    ),
                  if (showPresence)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: UserPresenceStrip(
                        userId: pid,
                        isAr: isAr,
                        compact: true,
                        surface: PresenceDisplaySurface.chat,
                        showInfoButton: false,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatListAvatar extends StatelessWidget {
  final bool isSupport;
  final bool isOrgTeamChannel;
  final String name;
  final String? avatarUrl;
  final double radius;

  const _ChatListAvatar({
    required this.isSupport,
    this.isOrgTeamChannel = false,
    required this.name,
    required this.avatarUrl,
    this.radius = 26,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = (avatarUrl ?? '').trim();
    Widget fallback() {
      if (isOrgTeamChannel && url.isEmpty) {
        return CircleAvatar(
          radius: radius,
          backgroundColor: cs.primary.withValues(alpha: 0.12),
          child: Icon(
            Icons.campaign_outlined,
            color: cs.primary,
            size: radius,
          ),
        );
      }
      if (isSupport && url.isEmpty) {
        return CircleAvatar(
          radius: radius,
          backgroundColor: Colors.blue.withValues(alpha: 0.15),
          child: Icon(
            Icons.support_agent,
            color: Colors.blue.shade700,
            size: radius,
          ),
        );
      }
      return CircleAvatar(
        radius: radius,
        backgroundColor: cs.primaryContainer,
        child: Text(
          _chatInitialLetter(name),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: radius * 0.72,
            color: cs.onPrimaryContainer,
          ),
        ),
      );
    }

    if (url.isEmpty) return fallback();
    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback();
        },
      ),
    );
  }
}

// =========================
// UI Widgets
// =========================

class _NoInternetState extends StatelessWidget {
  final bool isAr;
  final VoidCallback onRetry;

  const _NoInternetState({required this.isAr, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 80),
        Icon(appGlyph(Icons.wifi_off_rounded), size: 60, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(
          isAr ? 'لا يوجد اتصال بالإنترنت' : 'No Internet Connection',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Text(
          isAr
              ? 'تحقق من الاتصال ثم أعد المحاولة.'
              : 'Check your connection then try again.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 14),
        Center(
          child: ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final bool isAr;
  final String text;
  final VoidCallback onRetry;

  const _ErrorState({
    required this.isAr,
    required this.text,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 80),
        Icon(Icons.error_outline, size: 46, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(
          isAr ? 'تعذر فتح الدردشة' : 'Failed to open chat',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Center(
          child: ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
          ),
        ),
      ],
    );
  }
}

/// ✅ قائمة محادثات مثل واتساب (RPC get_chat_list2)
class _ConversationsListRpc extends StatefulWidget {
  final bool isAr;
  final String currentUserId;
  final SupabaseClient sb;
  final Future<List<_ChatListRow>> Function({bool archivedOnly}) load;
  final Future<void> Function(_ChatListRow row) onOpen;
  final VoidCallback? onInboxChanged;
  final void Function(
    List<InboxOverflowAction> actions,
    ValueChanged<String> onSelected,
  )? onBindOverflow;
  final void Function(VoidCallback toggleSearch)? onBindSearch;

  /// تغيّره يحدّث القائمة بصمت دون إعادة إنشائها.
  final int refreshTick;

  const _ConversationsListRpc({
    required this.refreshTick,
    required this.isAr,
    required this.currentUserId,
    required this.sb,
    required this.load,
    required this.onOpen,
    this.onInboxChanged,
    this.onBindOverflow,
    this.onBindSearch,
  });

  @override
  State<_ConversationsListRpc> createState() => _ConversationsListRpcState();
}

class _ConversationsListRpcState extends State<_ConversationsListRpc> {
  late Future<List<_ChatListRow>> _future;
  late final ChatInboxService _inboxSvc;
  _ChatInboxFilter _filter = _ChatInboxFilter.all;
  ChatInboxSort _sort = ChatInboxSort.recent;
  bool _showArchived = false;
  bool _selectMode = false;
  final Set<String> _selectedIds = {};
  RealtimeChannel? _inboxChannel;
  Timer? _reloadDebounce;
  List<_ChatListRow> _pinned = const [];
  String _overflowSig = '';
  final Set<String> _hiddenIds = {};
  final _searchCtrl = TextEditingController();
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _applyLane(ChatInboxLaunch.pending.value);
    ChatInboxLaunch.pending.addListener(_onLane);
    _inboxSvc = ChatInboxService(widget.sb);
    _future = widget.load(archivedOnly: _showArchived);
    _subscribeInboxRealtime();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onBindSearch?.call(_toggleSearch);
    });
  }

  @override
  void didUpdateWidget(covariant _ConversationsListRpc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) _scheduleReload();
  }

  @override
  void dispose() {
    ChatInboxLaunch.pending.removeListener(_onLane);
    _reloadDebounce?.cancel();
    _searchCtrl.dispose();
    _inboxChannel?.unsubscribe();
    super.dispose();
  }

  void _onLane() {
    if (!mounted) return;
    final lane = ChatInboxLaunch.pending.value;
    if (lane == null) return;
    setState(() => _applyLane(lane));
  }

  void _applyLane(ChatInboxLane? lane) {
    if (lane == ChatInboxLane.request) {
      _filter = _ChatInboxFilter.personal;
    } else if (lane == ChatInboxLane.listing) {
      _filter = _ChatInboxFilter.inquiries;
    }
  }

  void _toggleSearch() {
    if (!mounted) return;
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _searchCtrl.clear();
    });
  }

  void _subscribeInboxRealtime() {
    final uid = widget.currentUserId.trim();
    if (uid.isEmpty) return;
    _inboxChannel = widget.sb
        .channel('chat_inbox_rt_$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _scheduleReload(),
        )
        .subscribe();
  }

  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_reload(silent: true));
    });
  }

  Future<void> _reload({bool silent = false}) async {
    final next = widget.load(archivedOnly: _showArchived);
    if (!silent) {
      setState(() {
        _future = next;
      });
    } else if (mounted) {
      setState(() => _future = next);
    } else {
      _future = next;
    }
    await next;
    if (mounted) {
      setState(() {});
      widget.onInboxChanged?.call();
    }
  }

  String _sortLabel() {
    switch (_sort) {
      case ChatInboxSort.recent:
        return widget.isAr ? 'الأحدث' : 'Recent';
      case ChatInboxSort.unreadFirst:
        return widget.isAr ? 'غير المقروء' : 'Unread';
      case ChatInboxSort.nameAz:
        return widget.isAr ? 'الاسم' : 'Name';
    }
  }

  Future<void> _pickSort() async {
    final picked = await showAppModalBottomSheet<ChatInboxSort>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in ChatInboxSort.values)
              ListTile(
                leading: Icon(
                  _sort == s ? Icons.radio_button_checked : Icons.radio_button_off,
                ),
                title: Text(switch (s) {
                  ChatInboxSort.recent =>
                    widget.isAr ? 'الأحدث أولاً' : 'Most recent',
                  ChatInboxSort.unreadFirst =>
                    widget.isAr ? 'غير المقروء أولاً' : 'Unread first',
                  ChatInboxSort.nameAz =>
                    widget.isAr ? 'حسب الاسم' : 'By name',
                }),
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  Future<void> _markAllRead() async {
    await CommunicationHubService.markAllChatsRead(widget.sb);
    if (!mounted) return;
    await _reload();
    if (!mounted) return;
    widget.onInboxChanged?.call();
    AppNotice.offer(context, 
      SnackBar(
        content: Text(widget.isAr ? 'تمت قراءة الكل' : 'All marked as read'),
      ),
    );
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _dropLocal(Iterable<String> ids) {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    setState(() {
      _hiddenIds.addAll(drop);
      _pinned = _pinned
          .where((r) => !drop.contains(r.conversationId))
          .toList(growable: false);
      _future = Future.value(List<_ChatListRow>.from(_pinned));
      _selectedIds.removeAll(drop);
    });
  }

  Future<void> _persistArchive(List<String> ids) async {
    final failed = <String>[];
    await Future.wait(ids.map((id) async {
      try {
        if (_showArchived) {
          await _inboxSvc.unarchiveConversation(id);
        } else {
          await _inboxSvc.archiveConversation(id);
        }
      } catch (_) {
        failed.add(id);
      }
    }));
    if (!mounted || failed.isEmpty) return;
    setState(() => _hiddenIds.removeAll(failed));
  }

  Future<void> _persistDelete(List<String> ids) async {
    final failed = <String>[];
    await Future.wait(ids.map((id) async {
      try {
        await _inboxSvc.deleteConversation(id);
      } catch (_) {
        failed.add(id);
      }
    }));
    if (!mounted || failed.isEmpty) return;
    setState(() => _hiddenIds.removeAll(failed));
  }

  Future<void> _bulkArchive(List<_ChatListRow> swipable) async {
    final ids = _idsForSelection(swipable);
    _dropLocal(ids);
    if (mounted) {
      setState(() => _selectMode = false);
    }
    unawaited(_persistArchive(ids));
  }

  List<String> _idsForSelection(List<_ChatListRow> swipable) {
    if (_selectedIds.isEmpty) {
      return swipable.expand((r) => r.allIds).toList();
    }
    final out = <String>[];
    for (final r in swipable) {
      if (_selectedIds.contains(r.conversationId) ||
          r.allIds.any(_selectedIds.contains)) {
        out.addAll(r.allIds);
      }
    }
    return out;
  }

  Future<void> _bulkDelete(List<_ChatListRow> swipable) async {
    final ids = _idsForSelection(swipable);
    _dropLocal(ids);
    if (mounted) {
      setState(() => _selectMode = false);
    }
    unawaited(_persistDelete(ids));
  }

  Future<void> _markSelectedRead() async {
    final ids = _selectedIds.toList();
    for (final id in ids) {
      try {
        await _inboxSvc.markConversationRead(id);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _selectedIds.clear();
      _selectMode = false;
    });
    await _reload();
    widget.onInboxChanged?.call();
  }

  Future<void> _markSelectedUnread() async {
    final ids = _selectedIds.toList();
    for (final id in ids) {
      try {
        await _inboxSvc.markConversationUnread(id);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _selectedIds.clear();
      _selectMode = false;
    });
    await _reload();
    widget.onInboxChanged?.call();
  }

  Future<void> _swipeArchive(_ChatListRow r) async {
    final ids = r.allIds;
    _dropLocal(ids);
    unawaited(_persistArchive(ids));
  }

  Future<void> _swipeDelete(_ChatListRow r) async {
    final ids = r.allIds;
    _dropLocal(ids);
    unawaited(_persistDelete(ids));
  }

  String _threadGroupKey(_ChatListRow r) {
    if (_isTeamChannel(r) && (r.otherUserId ?? '').trim().isEmpty) {
      return 'team:${r.conversationId}';
    }
    final peer = (r.otherUserId ?? '').trim();
    final me = widget.currentUserId.trim();
    if (peer.isEmpty || me.isEmpty) return 'id:${r.conversationId}';
    final a = me.compareTo(peer) <= 0 ? me : peer;
    final b = me.compareTo(peer) <= 0 ? peer : me;
    return 'pair:$a|$b';
  }

  List<_ChatListRow> _groupSameAdRows(List<_ChatListRow> rows) {
    final best = <String, _ChatListRow>{};
    final unread = <String, int>{};
    final members = <String, List<String>>{};
    final order = <String>[];
    for (final r in rows) {
      final key = _threadGroupKey(r);
      unread[key] = (unread[key] ?? 0) + r.unreadCount;
      members.putIfAbsent(key, () => <String>[]).add(r.conversationId);
      final prev = best[key];
      if (prev == null) {
        best[key] = r;
        order.add(key);
        continue;
      }
      final a = prev.lastMessageAt;
      final b = r.lastMessageAt;
      if (a == null || (b != null && b.isAfter(a))) best[key] = r;
    }
    return [
      for (final key in order)
        best[key]!.copyUnread(
          unread[key] ?? best[key]!.unreadCount,
          threadIds: members[key] ?? const <String>[],
        ),
    ];
  }

  bool _isTeamChannel(_ChatListRow r) =>
      r.kind.toLowerCase().trim() == 'org_team_channel';

  bool _canSwipeActions(_ChatListRow r) => !_isTeamChannel(r);

  bool _isListingChat(_ChatListRow r) {
    if (_isRequestChat(r) || _isAgencyKind(r.kind) || r.kind == 'support') {
      return false;
    }
    final k = r.kind.toLowerCase().trim();
    if ((r.marketRequestId ?? '').isNotEmpty) return false;
    return k.isEmpty ||
        k == 'property' ||
        k == 'reservation' ||
        k == 'listing' ||
        (r.propertyId ?? '').isNotEmpty;
  }

  bool _isRequestChat(_ChatListRow r) {
    final k = r.kind.toLowerCase().trim();
    return k == 'market_request' ||
        k == 'request' ||
        (r.marketRequestId ?? '').trim().isNotEmpty;
  }

  bool _isAgencyKind(String raw) {
    final k = raw.toLowerCase().trim();
    return k == 'org_team_channel' ||
        k == 'org' ||
        k == 'team' ||
        k == 'agency' ||
        k == 'agency_team' ||
        k == 'organization';
  }

  bool _rowMatchesFilter(_ChatListRow r, _ChatInboxFilter filter) {
    switch (filter) {
      case _ChatInboxFilter.all:
        return true;
      case _ChatInboxFilter.inquiries:
        return _isListingChat(r);
      case _ChatInboxFilter.personal:
        return _isRequestChat(r);
      case _ChatInboxFilter.agency:
        return _isAgencyKind(r.kind);
      case _ChatInboxFilter.support:
        return r.kind == 'support';
    }
  }

  bool _rowMatches(_ChatListRow r) => _rowMatchesFilter(r, _filter);

  int _unreadForFilter(List<_ChatListRow> rows, _ChatInboxFilter filter) {
    var n = 0;
    for (final r in rows) {
      if (!_rowMatchesFilter(r, filter)) continue;
      n += r.unreadCount;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return FutureBuilder<List<_ChatListRow>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError && _pinned.isEmpty) {
          return Center(
              child: Text(widget.isAr
                  ? 'تعذر تحميل المحادثات'
                  : 'Failed to load chats'));
        }

        if (snap.hasData && snap.data != null) {
          _pinned = snap.data!;
        }
        final rawRows = snap.hasData ? (snap.data ?? _pinned) : _pinned;
        final rows = _hiddenIds.isEmpty
            ? rawRows
            : rawRows
                .where((r) => !_hiddenIds.contains(r.conversationId))
                .toList();
        final waiting = snap.connectionState == ConnectionState.waiting &&
            rows.isEmpty &&
            !snap.hasData;
        if (waiting) {
          return const CartRowSkeletonList(count: 7, topPadding: 12);
        }
        final grouped = _groupSameAdRows(rows);
        final q = _searchCtrl.text.trim().toLowerCase();
        final searched = q.isEmpty
            ? grouped
            : grouped.where((r) {
                final blob =
                    '${r.title ?? ''} ${r.otherFullName ?? ''} ${r.lastMessage ?? ''}'
                        .toLowerCase();
                return blob.contains(q);
              }).toList();
        final filtered = sortChatInboxRows<_ChatListRow>(
          rows: searched.where(_rowMatches).toList(),
          sort: _sort,
          conversationId: (r) => r.conversationId,
          unreadCount: (r) => r.unreadCount,
          displayName: (r) =>
              (r.otherFullName ?? r.title ?? r.kind).toString(),
          lastMessageAt: (r) => r.lastMessageAt,
        );
        final swipable = filtered.where(_canSwipeActions).toList();
        final touchSwipe = MediaQuery.sizeOf(context).width < 800;

        Widget chrome() {
          String lab(_ChatInboxFilter f) {
            switch (f) {
              case _ChatInboxFilter.all:
                return widget.isAr ? 'الكل' : 'All';
              case _ChatInboxFilter.inquiries:
                return widget.isAr ? 'الإعلانات' : 'Listings';
              case _ChatInboxFilter.personal:
                return widget.isAr ? 'الطلبات' : 'Requests';
              case _ChatInboxFilter.agency:
                return widget.isAr ? 'الفريق' : 'Team';
              case _ChatInboxFilter.support:
                return widget.isAr ? 'الدعم' : 'Support';
            }
          }

          final overflow = <InboxOverflowAction>[
            InboxOverflowAction(
              value: 'mark_all',
              icon: Icons.mark_email_read_outlined,
              label: widget.isAr ? 'قراءة الكل' : 'Mark all read',
            ),
            InboxOverflowAction(
              value: 'select',
              icon: _selectMode ? Icons.close_rounded : Icons.checklist_rounded,
              label: _selectMode
                  ? (widget.isAr ? 'إنهاء التحديد' : 'Done')
                  : (widget.isAr ? 'تحديد' : 'Select'),
            ),
            InboxOverflowAction(
              value: 'sort',
              icon: appGlyph(Icons.sort_rounded),
              label: _sortLabel(),
            ),
            InboxOverflowAction(
              value: 'archive',
              icon: _showArchived ? Icons.inbox : Icons.archive_outlined,
              label: _showArchived
                  ? (widget.isAr ? 'الوارد' : 'Inbox')
                  : (widget.isAr ? 'الأرشيف' : 'Archive'),
            ),
          ];
          void onOverflow(String value) {
            switch (value) {
              case 'mark_all':
                unawaited(_markAllRead());
                break;
              case 'select':
                setState(() {
                  _selectMode = !_selectMode;
                  if (!_selectMode) _selectedIds.clear();
                });
                break;
              case 'sort':
                unawaited(_pickSort());
                break;
              case 'archive':
                setState(() {
                  _showArchived = !_showArchived;
                  _selectedIds.clear();
                  _selectMode = false;
                  _pinned = const [];
                  _future = widget.load(archivedOnly: _showArchived);
                });
                break;
            }
          }

          final sig = overflow.map((a) => '${a.value}:${a.label}').join('|');
          if (widget.onBindOverflow != null && sig != _overflowSig) {
            _overflowSig = sig;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              widget.onBindOverflow!(overflow, onOverflow);
            });
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_searchOpen)
                InboxSearchBar(
                  controller: _searchCtrl,
                  hintText: widget.isAr
                      ? 'ابحث في المحادثات'
                      : 'Search conversations',
                  onChanged: (_) => setState(() {}),
                  onClose: _toggleSearch,
                  closeTooltip: widget.isAr ? 'إغلاق البحث' : 'Close search',
                ),
              InboxSurfaceChrome(
                filters: [
                  for (final f in _ChatInboxFilter.values)
                    InboxFilterTab(
                      label: lab(f),
                      selected: _filter == f,
                      badge: _unreadForFilter(grouped, f),
                      onTap: () => setState(() => _filter =
                          _filter == f ? _ChatInboxFilter.all : f),
                    ),
                ],
                overflowTooltip: widget.isAr ? 'المزيد' : 'More',
                overflowActions:
                    widget.onBindOverflow == null ? overflow : const [],
                onOverflowSelected: onOverflow,
              ),
              if (_selectedIds.length > 1)
                InboxBulkToolbar(
                  isAr: widget.isAr,
                  selectedCount: _selectedIds.length,
                  totalCount: swipable.length,
                  onSelectAll: () {
                    setState(() {
                      _selectedIds
                        ..clear()
                        ..addAll(swipable.map((e) => e.conversationId));
                    });
                  },
                  onClearSelection: () =>
                      setState(() => _selectedIds.clear()),
                  onMarkRead: _markSelectedRead,
                  onMarkUnread: _markSelectedUnread,
                  onArchive: () => _bulkArchive(swipable),
                  onDelete: () => _bulkDelete(swipable),
                ),
            ],
          );
        }

        if (rows.isEmpty) {
          return RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                const SizedBox(height: 70),
                Icon(Icons.forum_outlined,
                    size: 70, color: cs.onSurfaceVariant),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    widget.isAr ? 'لا توجد محادثات بعد' : 'No chats yet',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    widget.isAr
                        ? 'افتح إعلاناً ثم اختر مراسلة المسوّق.'
                        : 'Open a listing, then tap chat with the marketer.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          );
        }

        if (filtered.isEmpty) {
          final hasAny = rows.isNotEmpty;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              chrome(),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.isAr
                              ? (hasAny
                                  ? 'لا محادثات في هذا القسم — جرّب «الكل».'
                                  : 'لا محادثات في هذا القسم')
                              : (hasAny
                                  ? 'No chats in this section — try All.'
                                  : 'No conversations in this section'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        if (hasAny) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () =>
                                setState(() => _filter = _ChatInboxFilter.all),
                            icon: const Icon(Icons.forum_outlined),
                            label: Text(
                              widget.isAr
                                  ? 'عرض الكل (${rows.length})'
                                  : 'Show all (${rows.length})',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            chrome(),
            Expanded(
              child: RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
                onRefresh: _reload,
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    indent: _selectMode ? 96 : 76,
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                  ),
                  itemBuilder: (context, i) {
                    final r = filtered[i];
                    final loc = AppLocalizations.of(context);

                    final isSupport = r.kind == 'support';
                    final isDirect = r.kind == 'direct';
                    final isAgency = _isAgencyKind(r.kind);
                    final isOrgChannel =
                        r.kind.toLowerCase().trim() == 'org_team_channel';
                    final name = isOrgChannel
                        ? ((r.title ?? '').trim().isNotEmpty
                            ? r.title!.trim()
                            : (widget.isAr ? 'قناة الفريق' : 'Team channel'))
                        : (r.otherFullName ?? '').trim().isNotEmpty
                            ? r.otherFullName!.trim()
                            : (r.title ?? '').trim().isNotEmpty
                                ? r.title!.trim()
                                : (isSupport
                                    ? (widget.isAr ? 'الدعم' : 'Support')
                                    : isDirect
                                        ? (loc?.chatListKindDirect ??
                                            (widget.isAr
                                                ? 'شخصي'
                                                : 'Personal'))
                                        : isAgency
                                            ? (widget.isAr
                                                ? 'فريق'
                                                : 'Agency')
                                            : (widget.isAr
                                                ? 'محادثة'
                                                : 'Chat'));

                    final subtitle = (r.lastMessage ?? '').trim().isNotEmpty
                        ? r.lastMessage!.trim()
                        : (isOrgChannel
                            ? (widget.isAr
                                ? 'منشورات جماعية'
                                : 'Team broadcast')
                            : isSupport
                                ? (widget.isAr
                                    ? 'محادثة الدعم'
                                    : 'Support chat')
                                : isDirect
                                    ? (loc?.chatKindDirect ??
                                        (widget.isAr
                                            ? 'شخصي'
                                            : 'Personal chat'))
                                    : isAgency
                                        ? (widget.isAr
                                            ? 'فريق ووسائط'
                                            : 'Team & files')
                                        : (widget.isAr
                                            ? 'استفسار إعلان'
                                            : 'Ad inquiry'));

                    final time = (r.lastMessageAt != null)
                        ? _fmtListTime(r.lastMessageAt!)
                        : '';

                    final av = (r.otherAvatarUrl ?? '').trim();
                    final selected = _selectedIds.contains(r.conversationId);
                    final unread = r.unreadCount > 0;
                    final singleActions = _selectMode &&
                        _selectedIds.length == 1 &&
                        selected &&
                        _canSwipeActions(r);
                    final dark =
                        Theme.of(context).brightness == Brightness.dark;

                    Widget rowContent = Material(
                      color: selected
                          ? cs.primaryContainer.withValues(alpha: 0.28)
                          : unread
                              ? (dark
                                  ? Color.alphaBlend(
                                      cs.primary.withValues(alpha: 0.20),
                                      cs.surface,
                                    )
                                  : const Color(0xFFE4EDE7))
                              : cs.surface,
                      child: InkWell(
                        onTap: () {
                          if (_selectMode && _canSwipeActions(r)) {
                            _toggleSelect(r.conversationId);
                            return;
                          }
                          widget.onOpen(r);
                        },
                        onLongPress: _selectMode || !_canSwipeActions(r)
                            ? null
                            : () => _toggleSelect(r.conversationId),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_selectMode && _canSwipeActions(r))
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 8),
                                  child: Icon(
                                    selected
                                        ? Icons.check_circle
                                        : Icons.circle_outlined,
                                    color: selected ? cs.primary : cs.outline,
                                  ),
                                ),
                              _ChatListAvatar(
                                isSupport: isSupport,
                                isOrgTeamChannel: isOrgChannel,
                                name: name,
                                avatarUrl: av.isNotEmpty ? av : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: unread
                                                      ? FontWeight.w900
                                                      : FontWeight.w700,
                                                  fontSize: 16,
                                                ),
                                          ),
                                        ),
                                        if (time.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Text(
                                            time,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        if (unread) ...[
                                          const SizedBox(width: 8),
                                          Icon(
                                            Icons.mark_chat_unread_rounded,
                                            size: 16,
                                            color: cs.primary,
                                          ),
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF25D366),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              r.unreadCount > 99
                                                  ? '99+'
                                                  : r.unreadCount.toString(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 11,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (singleActions) ...[
                                      const SizedBox(height: 2),
                                      Align(
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: InboxRowActions(
                                          isAr: widget.isAr,
                                          archiveIsRestore: _showArchived,
                                          onRead: () =>
                                              unawaited(_markSelectedRead()),
                                          onUnread: () =>
                                              unawaited(_markSelectedUnread()),
                                          onArchive: () => unawaited(
                                              _bulkArchive(swipable)),
                                          onDelete: () =>
                                              unawaited(_bulkDelete(swipable)),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );

                    if (!_canSwipeActions(r) || _selectMode || !touchSwipe) {
                      return rowContent;
                    }

                    return SwipeActionsTile(
                      key: ValueKey('chat_swipe_${r.conversationId}'),
                      actions: [
                        SwipeAction(
                          icon: _showArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          label: _showArchived
                              ? (widget.isAr ? 'إرجاع' : 'Restore')
                              : (widget.isAr ? 'أرشفة' : 'Archive'),
                          color: cs.tertiary,
                          onPressed: () => unawaited(_swipeArchive(r)),
                        ),
                        SwipeAction(
                          icon: Icons.delete_outline,
                          label: widget.isAr ? 'حذف' : 'Delete',
                          color: cs.error,
                          onPressed: () => unawaited(_swipeDelete(r)),
                        ),
                      ],
                      child: rowContent,
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _fmtListTime(DateTime dt) {
    final local = dt.toLocal();
    var diff = DateTime.now().difference(local);
    if (diff.isNegative) diff = Duration.zero;
    if (diff >= const Duration(hours: 72)) {
      return DateHelper.fmtCivilDate(local, isAr: widget.isAr);
    }
    final mins = diff.inMinutes;
    final hours = diff.inHours;
    final days = diff.inDays;
    if (widget.isAr) {
      if (mins < 1) return 'قبل أقل من دقيقة';
      if (mins == 1) return 'قبل دقيقة';
      if (mins == 2) return 'قبل دقيقتين';
      if (mins <= 10) return 'قبل $mins دقائق';
      if (mins < 60) return 'قبل $mins دقيقة';
      if (hours == 1) return 'قبل ساعة';
      if (hours == 2) return 'قبل ساعتين';
      if (hours <= 10) return 'قبل $hours ساعات';
      if (hours < 24) return 'قبل $hours ساعة';
      if (days <= 1) return 'قبل يوم';
      if (days == 2) return 'قبل يومين';
      return 'قبل $days أيام';
    }
    if (mins < 1) return 'Just now';
    if (mins == 1) return '1 minute ago';
    if (mins < 60) return '$mins minutes ago';
    if (hours == 1) return '1 hour ago';
    if (hours < 24) return '$hours hours ago';
    if (days <= 1) return '1 day ago';
    if (days == 2) return '2 days ago';
    return '$days days ago';
  }

}

/// علامات واتساب: ساعة = قيد الإرسال، ✓ مرسل، ✓✓ وصل، ✓✓ مقروء.
class _WaReceiptTicks extends StatelessWidget {
  final DateTime? readAt;
  final DateTime? deliveredAt;
  final bool pending;

  const _WaReceiptTicks({
    required this.readAt,
    required this.deliveredAt,
    this.pending = false,
  });

  @override
  Widget build(BuildContext context) {
    const grey = Color(0xFF8696A0);
    const blue = Color(0xFF53BDEB);
    if (pending) {
      return const Icon(Icons.access_time_rounded, size: 14, color: grey);
    }
    if (readAt != null) {
      return const Icon(Icons.done_all, size: 15, color: blue);
    }
    if (deliveredAt != null) {
      return const Icon(Icons.done_all, size: 15, color: grey);
    }
    return const Icon(Icons.done, size: 15, color: grey);
  }
}

// =========================
// Chat Thread (Messages)
// =========================

class _ChatThread extends StatefulWidget {
  final bool isAr;
  final SupabaseClient sb;
  final String conversationId;
  final String currentUserId;

  final TextEditingController controller;
  final Future<void> Function() onSend;
  final Future<void> Function() onOpenedOrNewData;
  final Future<void> Function(String kind) onAttachmentSelected;
  /// عند false تُخفى واجهة الإرفاق (قناة الفريق = نص فقط).
  final bool attachmentsEnabled;
  /// تلميح الحقل (مثل قناة الفريق)؛ عند null يُستخدم النص الافتراضي.
  final String? composerHint;
  final bool sending;
  final List<Map<String, dynamic>> optimisticMessages;
  final bool isOrgOwner;
  final String? introPartnerName;
  final String? introListingCode;
  final ValueListenable<bool>? peerTyping;
  final VoidCallback? onQuietArrival;

  const _ChatThread({
    required this.isAr,
    required this.sb,
    required this.conversationId,
    required this.currentUserId,
    required this.controller,
    required this.onSend,
    required this.onOpenedOrNewData,
    required this.onAttachmentSelected,
    this.attachmentsEnabled = true,
    this.composerHint,
    required this.sending,
    required this.optimisticMessages,
    this.isOrgOwner = false,
    this.introPartnerName,
    this.introListingCode,
    this.peerTyping,
    this.onQuietArrival,
  });

  @override
  State<_ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<_ChatThread> {
  final _scroll = ScrollController();

  Timer? _markReadDebounce;

  /// أول لقطة من البث — لا نُشغّل صوتاً؛ بعدها أي رسالة جديدة في الأعلى من الطرف الآخر.
  bool _incomingSoundPrimed = false;
  String? _lastTopMessageId;

  final Set<String> _hiddenMessageIds = {};
  StreamSubscription<List<Map<String, dynamic>>>? _hidesSub;

  /// اشتراك ثابت في رسائل المحادثة — لا يُنشأ داخل [build] حتى لا يُعاد الاتصال ويختفي النص.
  late Stream<List<Map<String, dynamic>>> _messagesStream;
  RealtimeChannel? _threadChannel;
  Timer? _threadPollTimer;
  List<Map<String, dynamic>> _polledRows = const [];

  String? _lastProcessedVisibleSig;
  int _scrollBumpGuardLen = 0;

  Stream<List<Map<String, dynamic>>> _createMessagesStream() {
    final cid = widget.conversationId.trim();
    if (cid.isEmpty) {
      return Stream.value(const <Map<String, dynamic>>[]);
    }
    return widget.sb
        .from('messages')
        .stream(primaryKey: const ['id'])
        .eq('conversation_id', cid)
        .order('created_at', ascending: false);
  }

  List<Map<String, dynamic>> _mergePolledIntoStream(
    List<Map<String, dynamic>> streamRows,
  ) {
    if (_polledRows.isEmpty) return streamRows;
    final byId = <String, Map<String, dynamic>>{};
    void put(Map<String, dynamic> r) {
      final id = (r['id'] ?? '').toString().trim();
      if (id.isEmpty) return;
      byId[id] = Map<String, dynamic>.from(r);
    }

    for (final r in streamRows) {
      put(r);
    }
    for (final r in _polledRows) {
      put(r);
    }
    final merged = byId.values.toList();
    merged.sort((a, b) {
      final ta = DateTime.tryParse((a['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final tb = DateTime.tryParse((b['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return tb.compareTo(ta);
    });
    return merged;
  }

  void _ingestLiveRow(Map<String, dynamic> rec) {
    final id = (rec['id'] ?? '').toString().trim();
    if (id.isEmpty || !mounted) return;
    final cid = (rec['conversation_id'] ?? '').toString().trim();
    if (cid != widget.conversationId.trim()) return;
    setState(() {
      final next = [
        for (final r in _polledRows)
          if ((r['id'] ?? '').toString() != id) r,
      ];
      next.insert(0, Map<String, dynamic>.from(rec));
      _polledRows = next;
    });
  }

  void _subscribeThreadRealtime() {
    _threadChannel?.unsubscribe();
    _threadPollTimer?.cancel();
    final cid = widget.conversationId.trim();
    if (cid.isEmpty) return;
    _threadChannel = widget.sb
        .channel('chat_thread_rt_$cid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: cid,
          ),
          callback: (payload) {
            final rec = payload.newRecord;
            if (rec.isEmpty) return;
            _ingestLiveRow(Map<String, dynamic>.from(rec));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: cid,
          ),
          callback: (payload) {
            final rec = payload.newRecord;
            if (rec.isEmpty) return;
            _ingestLiveRow(Map<String, dynamic>.from(rec));
          },
        )
        .subscribe();
    unawaited(_pullLatestMessages());
    _threadPollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_pullLatestMessages());
    });
  }

  Future<void> _pullLatestMessages() async {
    final cid = widget.conversationId.trim();
    if (cid.isEmpty || !mounted) return;
    try {
      final rows = await widget.sb
          .from('messages')
          .select(
            'id, sender_id, receiver_id, conversation_id, content, '
            'created_at, attachment_url, attachment_type, read_at, '
            'delivered_at, edited_at, deleted_for_everyone_at, '
            'org_channel_post_id',
          )
          .eq('conversation_id', cid)
          .order('created_at', ascending: false)
          .limit(120);
      if (!mounted) return;
      final list = rows
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      setState(() => _polledRows = list);
    } catch (_) {}
  }

  void _scheduleVisibleMessagesSideEffects(List<Map<String, dynamic>> visible) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sig = visible.isEmpty
          ? 'empty'
          : '${visible.length}:${visible.first['id']}:${visible.last['id']}';
      if (sig == _lastProcessedVisibleSig) return;
      _lastProcessedVisibleSig = sig;
      _onIncomingRowsSnapshot(visible);
      _debouncedMarkRead();
      if (visible.length > _scrollBumpGuardLen) {
        _scrollBumpGuardLen = visible.length;
        _scrollToBottom();
      } else {
        _scrollBumpGuardLen = visible.length;
      }
    });
  }

  bool _msgWithinHours(Map<String, dynamic> m, int hours) {
    final dt = _parseMsgTs(m['created_at']);
    if (dt == null) return false;
    return DateTime.now().difference(dt) < Duration(hours: hours);
  }

  Future<void> _loadHiddenForConversation() async {
    final uid = widget.currentUserId.trim();
    final cid = widget.conversationId.trim();
    if (uid.isEmpty || cid.isEmpty) return;
    try {
      final rows = await widget.sb
          .from('message_user_hides')
          .select('message_id')
          .eq('conversation_id', cid)
          .eq('user_id', uid);
      if (!mounted) return;
      setState(() {
        _hiddenMessageIds
          ..clear()
          ..addAll(
            rows
                .map((r) => (r['message_id'] ?? '').toString().trim())
                .where((s) => s.isNotEmpty),
          );
      });
    } catch (_) {}
  }

  Future<void> _hideMessageForMe(String messageId) async {
    final mid = messageId.trim();
    if (mid.isEmpty || !mounted) return;
    try {
      await widget.sb.rpc(
        'hide_chat_message_for_me',
        params: {'p_message_id': mid},
      );
    } catch (_) {
      if (mounted) {
        AppNotice.offer(context, 
          SnackBar(
            content: Text(widget.isAr
                ? 'تعذّر إخفاء الرسالة'
                : 'Could not hide message'),
          ),
        );
      }
    }
  }

  Future<void> _showMessageInfo(
    Map<String, dynamic> m, {
    required bool mine,
  }) async {
    final sent = _parseMsgTs(m['created_at']);
    final delivered = _parseMsgTs(m['delivered_at']);
    final read = _parseMsgTs(m['read_at']);
    if (!mounted) return;
    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.isAr ? 'معلومات الرسالة' : 'Message info',
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),
              _infoRow(
                widget.isAr ? 'أُرسلت' : 'Sent',
                _fmtMsgInfoTs(sent, widget.isAr),
              ),
              if (mine) ...[
                const SizedBox(height: 8),
                _infoRow(
                  widget.isAr ? 'وُصلت' : 'Delivered',
                  _fmtMsgInfoTs(delivered, widget.isAr),
                ),
                const SizedBox(height: 8),
                _infoRow(
                  widget.isAr ? 'قُرئت' : 'Read',
                  _fmtMsgInfoTs(read, widget.isAr),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Row(
      children: [
        Expanded(
          child: Text(k, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Text(
          v,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: _kWaTimeColor,
          ),
        ),
      ],
    );
  }

  Future<void> _forwardMessage(
    Map<String, dynamic> m, {
    required String text,
  }) async {
    final uid = widget.currentUserId.trim();
    if (uid.isEmpty) return;
    List<dynamic> list = const [];
    try {
      final res = await widget.sb.rpc(
        'get_chat_list2',
        params: {'p_limit': 80, 'p_archived_only': false},
      );
      list = (res is List) ? res : const [];
    } catch (_) {}
    if (!mounted) return;
    final rows = list.whereType<Map>().map(Map<String, dynamic>.from).where((r) {
      final kind = (r['kind'] ?? '').toString().toLowerCase().trim();
      if (kind == 'org_team_channel') return false;
      final cid = (r['conversation_id'] ?? '').toString().trim();
      if (cid.isEmpty || cid == widget.conversationId.trim()) return false;
      return true;
    }).toList();
    if (rows.isEmpty) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            widget.isAr
                ? 'لا توجد محادثة أخرى للتحويل إليها'
                : 'No other chat to forward to',
          ),
        ),
      );
      return;
    }
    final picked = await showAppModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                widget.isAr ? 'تحويل إلى' : 'Forward to',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            for (final r in rows)
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(
                  ((r['other_full_name'] ?? r['title'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                      ? (r['other_full_name'] ?? r['title']).toString()
                      : (widget.isAr ? 'محادثة' : 'Chat'),
                ),
                onTap: () => Navigator.pop(ctx, r),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final targetCid = (picked['conversation_id'] ?? '').toString().trim();
    final other = (picked['other_user_id'] ?? '').toString().trim();
    if (targetCid.isEmpty || other.isEmpty) return;
    final au = (m['attachment_url'] ?? '').toString().trim();
    final at = (m['attachment_type'] ?? '').toString().trim();
    final payload = <String, dynamic>{
      'sender_id': uid,
      'receiver_id': other,
      'conversation_id': targetCid,
      'content': text.isEmpty ? (widget.isAr ? 'مرفق' : 'Attachment') : text,
    };
    if (au.isNotEmpty) {
      payload['attachment_url'] = au;
      if (at.isNotEmpty) payload['attachment_type'] = at;
    }
    try {
      await widget.sb.from('messages').insert(payload);
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(widget.isAr ? 'تم التحويل' : 'Forwarded'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(widget.isAr ? 'تعذّر التحويل' : 'Could not forward'),
        ),
      );
    }
  }

  Future<void> _onLongPressMessage({
    required BuildContext sheetContext,
    required Map<String, dynamic> m,
    required int visualIndex,
    required bool mine,
  }) async {
    final mid = (m['id'] ?? '').toString().trim();
    if (mid.isEmpty) return;
    final attachUrl = (m['attachment_url'] ?? '').toString().trim();
    final hasAttach = attachUrl.isNotEmpty;
    final deletedAt = _parseMsgTs(m['deleted_for_everyone_at']);
    final ocp = m['org_channel_post_id'];
    final isChannelMirror =
        ocp != null && ocp.toString().trim().isNotEmpty;
    final isLatest = visualIndex == 0;
    final canAdminDeleteChannel =
        isChannelMirror && widget.isOrgOwner && deletedAt == null;
    final canEdit =
        mine && deletedAt == null && isLatest && !isChannelMirror;
    final canRevoke =
        mine && deletedAt == null && _msgWithinHours(m, 48) && !isChannelMirror;

    final text = MarketerOwnerChatIntroAr.displaySanitize(
      (m['content'] ?? '').toString(),
      partnerName: widget.introPartnerName,
      listingCode: widget.introListingCode,
      isAr: widget.isAr,
    ).trim();
    final canCopy = text.isNotEmpty && deletedAt == null;

    final choice = await showAppModalBottomSheet<String>(
      context: sheetContext,
      showDragHandle: true,
      builder: (ctx) {
        final err = Theme.of(ctx).colorScheme.error;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canCopy)
                  ListTile(
                    leading: const Icon(Icons.copy_rounded),
                    title: Text(widget.isAr ? 'نسخ' : 'Copy'),
                    onTap: () => Navigator.pop(ctx, 'copy'),
                  ),
                if (deletedAt == null)
                  ListTile(
                    leading: const Icon(Icons.forward_rounded),
                    title: Text(widget.isAr ? 'تحويل' : 'Forward'),
                    onTap: () => Navigator.pop(ctx, 'forward'),
                  ),
                if (deletedAt == null && (canCopy || hasAttach))
                  ListTile(
                    leading: const Icon(Icons.share_outlined),
                    title: Text(widget.isAr ? 'مشاركة' : 'Share'),
                    onTap: () => Navigator.pop(ctx, 'share'),
                  ),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(widget.isAr ? 'معلومات' : 'Info'),
                  onTap: () => Navigator.pop(ctx, 'info'),
                ),
                if (canEdit)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(widget.isAr
                        ? (hasAttach ? 'تعديل التعليق' : 'تعديل')
                        : (hasAttach ? 'Edit caption' : 'Edit')),
                    onTap: () => Navigator.pop(ctx, 'edit'),
                  ),
                if (canRevoke)
                  ListTile(
                    leading: Icon(Icons.delete_forever_outlined, color: err),
                    title: Text(
                      widget.isAr ? 'حذف للجميع' : 'Delete for everyone',
                      style: TextStyle(
                        color: err,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'revoke'),
                  ),
                if (canAdminDeleteChannel)
                  ListTile(
                    leading: Icon(Icons.admin_panel_settings_outlined,
                        color: err),
                    title: Text(
                      widget.isAr
                          ? 'حذف المنشور (مدير)'
                          : 'Delete post (admin)',
                      style: TextStyle(
                        color: err,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'admin_delete'),
                  ),
                ListTile(
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: Text(widget.isAr ? 'حذف لي فقط' : 'Delete for me'),
                  onTap: () => Navigator.pop(ctx, 'hide_me'),
                ),
                ListTile(
                  leading: const Icon(Icons.close_rounded),
                  title: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    if (choice == 'copy') {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(widget.isAr ? 'تم النسخ' : 'Copied'),
        ),
      );
      return;
    }
    if (choice == 'share') {
      final shareText = [
        if (text.isNotEmpty) text,
        if (hasAttach) attachUrl,
      ].join('\n');
      if (shareText.trim().isNotEmpty) {
        await Share.share(shareText);
      }
      return;
    }
    if (choice == 'forward') {
      await _forwardMessage(m, text: text);
      return;
    }
    if (choice == 'info') {
      await _showMessageInfo(m, mine: mine);
      return;
    }
    if (choice == 'admin_delete') {
      try {
        await ChatInboxService(widget.sb)
            .adminDeleteOrgChannelPost(ocp.toString().trim());
      } catch (_) {
        if (mounted) {
          AppNotice.offer(context, 
            SnackBar(
              content: Text(widget.isAr
                  ? 'تعذّر حذف المنشور'
                  : 'Could not delete post'),
            ),
          );
        }
      }
      return;
    }
    if (choice == 'hide_me') {
      await _hideMessageForMe(mid);
      return;
    }
    if (choice == 'edit') {
      if (!sheetContext.mounted) return;
      final initial = (m['content'] ?? '').toString();
      final tc = TextEditingController(text: initial);
      final ok = await showAppDialog<bool>(
        context: sheetContext,
        builder: (ctx) => AlertDialog(
          title: Text(widget.isAr ? 'تعديل الرسالة' : 'Edit message'),
          content: AqarTextField(
            controller: tc,
            autofocus: true,
            minLines: 1,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: widget.isAr
                  ? (hasAttach ? 'التعليق على الوسيط' : 'النص الجديد')
                  : (hasAttach ? 'Caption' : 'New text'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(widget.isAr ? 'حفظ' : 'Save'),
            ),
          ],
        ),
      );
      if (ok == true && mounted) {
        final next = tc.text.trim();
        tc.dispose();
        if (next.isEmpty && !hasAttach) return;
        try {
          await widget.sb.rpc(
            'edit_chat_message',
            params: {
              'p_message_id': mid,
              'p_new_content': next,
            },
          );
        } catch (e) {
          if (mounted) {
            AppNotice.offer(context, 
              SnackBar(
                content: Text(widget.isAr
                    ? 'تعذّر التعديل (ربما وجود رد لاحق)'
                    : 'Could not edit (a newer reply may exist)'),
              ),
            );
          }
        }
      } else {
        tc.dispose();
      }
      return;
    }
    if (choice == 'revoke') {
      if (!sheetContext.mounted) return;
      final confirm = await showAppDialog<bool>(
        context: sheetContext,
        builder: (ctx) => AlertDialog(
          title: Text(widget.isAr ? 'حذف للجميع؟' : 'Delete for everyone?'),
          content: Text(
            widget.isAr
                ? 'تُحذف الرسالة من المحادثة لدى الطرفين (خلال 48 ساعة من إرسالها).'
                : 'Remove this message for both sides (within 48h of sending).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(widget.isAr ? 'حذف' : 'Delete'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      try {
        await widget.sb.rpc(
          'revoke_chat_message_for_everyone',
          params: {'p_message_id': mid},
        );
      } catch (e) {
        if (mounted) {
          AppNotice.offer(context, 
            SnackBar(
              content: Text(widget.isAr
                  ? 'تعذّر الحذف (انتهت المهلة أو لا صلاحية)'
                  : 'Could not delete (window or permission)'),
            ),
          );
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _messagesStream = _createMessagesStream();
    _subscribeThreadRealtime();
    final uid = widget.currentUserId.trim();
    final cid = widget.conversationId.trim();
    if (uid.isNotEmpty && cid.isNotEmpty) {
      unawaited(_loadHiddenForConversation());
      _hidesSub = widget.sb
          .from('message_user_hides')
          .stream(primaryKey: const ['id'])
          .eq('user_id', uid)
          .listen((rows) {
        if (!mounted) return;
        final forConv = rows
            .where((r) =>
                (r['conversation_id'] ?? '').toString().trim() == cid)
            .toList();
        setState(() {
          _hiddenMessageIds
            ..clear()
            ..addAll(
              forConv
                  .map((r) => (r['message_id'] ?? '').toString().trim())
                  .where((s) => s.isNotEmpty),
            );
        });
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_markIncomingDelivered());
      unawaited(widget.onOpenedOrNewData());
    });
  }

  @override
  void didUpdateWidget(covariant _ChatThread oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId ||
        !identical(oldWidget.sb, widget.sb)) {
      _messagesStream = _createMessagesStream();
      _polledRows = const [];
      _subscribeThreadRealtime();
      _lastProcessedVisibleSig = null;
      _scrollBumpGuardLen = 0;
      _incomingSoundPrimed = false;
      _lastTopMessageId = null;
      unawaited(_loadHiddenForConversation());
    }
  }

  Future<void> _markIncomingDelivered() async {
    try {
      await widget.sb.rpc(
        'mark_chat_messages_delivered',
        params: {'p_cid': widget.conversationId},
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _hidesSub?.cancel();
    _markReadDebounce?.cancel();
    _threadPollTimer?.cancel();
    _threadChannel?.unsubscribe();
    _scroll.dispose();
    OpenConversationGate.clearIf(widget.conversationId);
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(0);
  }

  void _debouncedMarkRead() {
    _markReadDebounce?.cancel();
    _markReadDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_markIncomingDelivered());
      unawaited(widget.onOpenedOrNewData());
    });
  }

  void _onIncomingRowsSnapshot(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return;
    final top = rows.first;
    final id = top['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final sender = top['sender_id']?.toString() ?? '';
    if (!_incomingSoundPrimed) {
      _incomingSoundPrimed = true;
      _lastTopMessageId = id;
      return;
    }
    if (id == _lastTopMessageId) return;
    _lastTopMessageId = id;
    if (sender != widget.currentUserId) {
      // المحادثة مفتوحة: الرسالة تظهر في الخيط، بلا صوت ولا بانر.
      if (!OpenConversationGate.isOpen(widget.conversationId)) {
        playChatIncomingMessageSound();
      } else {
        widget.onQuietArrival?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    OpenConversationGate.setOpen(widget.conversationId);
    final cs = Theme.of(context).colorScheme;
    final hasInternet =
        context.select<AppSession, bool>((s) => s.hasInternet);

    if (!hasInternet) {
      return Center(
          child: Text(widget.isAr ? 'لا يوجد إنترنت' : 'No internet'));
    }

    if (widget.currentUserId.trim().isEmpty) {
      return Center(
          child: Text(widget.isAr
              ? 'سجّل الدخول لاستخدام الدردشة'
              : 'Login to use chat'));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final kb = AppKeyboardInset.bottomOf(context);
        return Padding(
          padding: EdgeInsets.only(bottom: kb > 0 ? kb : 0),
          child: Column(
            children: [
              Expanded(
                child: ColoredBox(
                  color: ChatBubblePalette.of(context).background,
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    key: ValueKey<String>(
                        '${widget.conversationId.trim()}:${identityHashCode(widget.sb)}'),
                    stream: _messagesStream,
                    builder: (context, snap) {
                final waiting = snap.connectionState == ConnectionState.waiting;
                final hasEmitted = snap.hasData;
                final rows = snap.data ?? const <Map<String, dynamic>>[];
                final cidTrim = widget.conversationId.trim();
                final optFor = widget.optimisticMessages
                    .where((m) =>
                        (m['conversation_id'] ?? '').toString().trim() ==
                        cidTrim)
                    .toList();
                if (waiting && !hasEmitted && optFor.isEmpty) {
                  return const MessageThreadSkeleton();
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(widget.isAr
                        ? 'تعذر تحميل الرسائل'
                        : 'Failed to load messages'),
                  );
                }

                final merged = chatMergeOptimisticIntoStream(
                  _mergePolledIntoStream(rows),
                  optFor,
                );
                final visible = merged
                    .where((r) =>
                        !_hiddenMessageIds.contains((r['id'] ?? '').toString()))
                    .toList();

                _scheduleVisibleMessagesSideEffects(visible);

                if (visible.isEmpty) {
                  return Center(
                    child: Text(
                      widget.isAr
                          ? 'ابدأ المحادثة الآن'
                          : 'Start the conversation',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: _kWaTimeColor,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final cs = Theme.of(context).colorScheme;
                    final palette = ChatBubblePalette.of(context);
                    final m = visible[i];
                    final sender = (m['sender_id'] ?? '').toString();
                    final text = MarketerOwnerChatIntroAr.displaySanitize(
                      (m['content'] ?? '').toString(),
                      partnerName: widget.introPartnerName,
                      listingCode: widget.introListingCode,
                      isAr: widget.isAr,
                    );
                    final attachUrl =
                        (m['attachment_url'] ?? '').toString().trim();
                    final attachType = (m['attachment_type'] ?? '')
                        .toString()
                        .trim()
                        .toLowerCase();
                    final mine = sender == widget.currentUserId;
                    final mid = (m['id'] ?? '').toString();
                    final isPendingLocal = mid.startsWith('__opt__');
                    final timeStr = _fmtMsgTimeFromRow(m, isAr: widget.isAr);
                    final readAt = _parseMsgTs(m['read_at']);
                    final deliveredAt = _parseMsgTs(m['delivered_at']);
                    final deletedAt = _parseMsgTs(m['deleted_for_everyone_at']);
                    final editedAt = _parseMsgTs(m['edited_at']);
                    final msgDay = _parseMsgTs(m['created_at']);
                    final showDayChip = i == visible.length - 1 ||
                        !_sameChatCalendarDay(m, visible[i + 1]);

                    final bubbleColor =
                        mine ? palette.sent : palette.received;
                    final ink = mine ? palette.sentText : palette.receivedText;
                    final br = BorderRadius.only(
                      topLeft: const Radius.circular(10),
                      topRight: const Radius.circular(10),
                      bottomLeft: Radius.circular(mine ? 10 : 2),
                      bottomRight: Radius.circular(mine ? 2 : 10),
                    );

                    final bubble = Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78,
                      ),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius: br,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: mine
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (deletedAt != null)
                            Text(
                              widget.isAr
                                  ? 'حُذفت هذه الرسالة'
                                  : 'This message was deleted',
                              style: TextStyle(
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                fontWeight: FontWeight.w600,
                                color: palette.meta,
                              ),
                            )
                          else ...[
                            if (attachUrl.isNotEmpty && attachType == 'image')
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 220,
                                    ),
                                    child: CachedNetworkImage(
                                      imageUrl: attachUrl,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) => const SizedBox(
                                        height: 120,
                                        child: Center(
                                          child: AppLogoLoading(
                                            compact: true,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                                      errorWidget: (_, __, ___) => Icon(
                                        Icons.broken_image_outlined,
                                        color: cs.error,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (attachUrl.isNotEmpty &&
                                attachType == 'location')
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  onTap: () async {
                                    final u = Uri.tryParse(attachUrl);
                                    if (u != null && await canLaunchUrl(u)) {
                                      await launchUrl(
                                        u,
                                        mode: LaunchMode.externalApplication,
                                      );
                                    }
                                  },
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.location_on_rounded,
                                        color: cs.primary,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          widget.isAr
                                              ? 'فتح الموقع على الخريطة'
                                              : 'Open location in Maps',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: cs.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (text.trim().isNotEmpty &&
                                text.trim() != attachUrl)
                              Linkify(
                                text: text,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      height: 1.35,
                                      color: ink,
                                    ),
                                linkStyle: TextStyle(
                                  color: palette.link,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.underline,
                                ),
                                onOpen: (link) async {
                                  final u = Uri.tryParse(link.url);
                                  if (u != null && await canLaunchUrl(u)) {
                                    await launchUrl(
                                      u,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                },
                              ),
                            if (editedAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Align(
                                  alignment: mine
                                      ? AlignmentDirectional.centerEnd
                                      : AlignmentDirectional.centerStart,
                                  child: Text(
                                    widget.isAr ? 'تم التعديل' : 'Edited',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      fontStyle: FontStyle.italic,
                                      color: palette.meta,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (timeStr.isNotEmpty)
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: palette.meta,
                                  ),
                                ),
                              if (mine) ...[
                                if (timeStr.isNotEmpty)
                                  const SizedBox(width: 4),
                                _WaReceiptTicks(
                                  pending: isPendingLocal,
                                  readAt: readAt,
                                  deliveredAt: deliveredAt,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    );

                    return KeyedSubtree(
                      key: ValueKey<String>(
                          (m['id'] ?? 'idx_$i').toString()),
                      child: Column(
                        children: [
                          if (showDayChip && msgDay != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.dayChip,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _fmtChatDayChip(msgDay, widget.isAr),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: palette.dayChipText,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Directionality(
                                textDirection: widget.isAr
                                    ? TextDirection.rtl
                                    : TextDirection.ltr,
                                child: GestureDetector(
                                  onLongPress: isPendingLocal
                                      ? null
                                      : () => _onLongPressMessage(
                                            sheetContext: context,
                                            m: m,
                                            visualIndex: i,
                                            mine: mine,
                                          ),
                                  child: bubble,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
        SafeArea(
          top: false,
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.peerTyping != null)
                ValueListenableBuilder<bool>(
                  valueListenable: widget.peerTyping!,
                  builder: (context, typing, _) {
                    if (!typing) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          widget.isAr ? 'يكتب…' : 'typing…',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF00A884),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(
                top: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
            child: Row(
              children: [
                if (widget.attachmentsEnabled)
                  PopupMenuButton<String>(
                    tooltip: widget.isAr ? 'إرفاق' : 'Attach',
                    icon: Icon(
                      Icons.add_circle_outline_rounded,
                      color: cs.primary,
                      size: 28,
                    ),
                    onSelected: (v) {
                      unawaited(widget.onAttachmentSelected(v));
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'media',
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.perm_media_outlined),
                          title: Text(widget.isAr ? 'وسائط' : 'Media'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'loc',
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(widget.isAr ? 'موقع' : 'Location'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'contact',
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.contact_phone_outlined),
                          title: Text(widget.isAr ? 'جهة اتصال' : 'Contact'),
                        ),
                      ),
                    ],
                  )
                else
                  Tooltip(
                    message: widget.isAr
                        ? 'قناة الفريق — نص فقط'
                        : 'Team channel — text only',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.campaign_outlined,
                        color: cs.outline,
                        size: 26,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: AqarTextField(
                    controller: widget.controller,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: widget.composerHint ??
                          (widget.isAr ? 'اكتب رسالة…' : 'Type a message…'),
                      filled: true,
                      fillColor:
                          cs.surfaceContainerHighest.withValues(alpha: 0.6),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    textInputAction: TextInputAction.send,
                    keyboardType: TextInputType.multiline,
                    autofillHints: const <String>[],
                    onSubmitted: (_) => widget.onSend(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: !hasInternet ? null : widget.onSend,
                  icon: Icon(appGlyph(Icons.send_rounded)),
                ),
              ],
            ),
          ),
            ],
          ),
        ),
            ],
          ),
        );
      },
    );
  }
}
