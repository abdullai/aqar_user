import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../shared/core/app_flags.dart' show allowDevelopmentOtp;
import '../core/support/support_identity.dart';
import '../core/support/support_ticket_assist.dart';
import '../core/utils/phone_display.dart';

class SupportLocalAttachment {
  const SupportLocalAttachment({
    required this.name,
    required this.bytes,
    this.mime = 'application/octet-stream',
  });

  final String name;
  final Uint8List bytes;
  final String mime;
}

class SupportRemoteAttachment {
  const SupportRemoteAttachment({
    required this.name,
    required this.path,
    this.mime = 'application/octet-stream',
    this.url = '',
  });

  final String name;
  final String path;
  final String mime;
  final String url;

  Map<String, dynamic> toMap() => {
        'name': name,
        'path': path,
        'mime': mime,
        if (url.isNotEmpty) 'url': url,
      };

  factory SupportRemoteAttachment.fromMap(Map<String, dynamic> m) =>
      SupportRemoteAttachment(
        name: '${m['name'] ?? ''}',
        path: '${m['path'] ?? ''}',
        mime: '${m['mime'] ?? 'application/octet-stream'}',
        url: '${m['url'] ?? ''}',
      );
}

/// تذكرة دعم / شكوى / اقتراح.
@immutable
class SupportTicketRow {
  const SupportTicketRow({
    required this.id,
    required this.kind,
    required this.subject,
    required this.body,
    required this.status,
    required this.contactChannel,
    required this.createdAt,
    required this.details,
    this.userId = '',
  });

  final String id;
  final String kind;
  final String subject;
  final String body;
  final String status;
  final String contactChannel;
  final DateTime? createdAt;
  final Map<String, dynamic> details;
  final String userId;

  bool get isOpen =>
      status == 'open' || status == 'escalated' || status == 'awaiting_user';

  String? get adminReply => details['admin_reply']?.toString();
  String? get resolvedBy => details['resolved_by']?.toString();
  String? get solutionSummary => details['solution_summary']?.toString();
  String get userResolution =>
      (details['user_resolution'] ?? 'open').toString();

  String get submitterName =>
      '${details['submitter_name'] ?? details['requester_name'] ?? ''}'.trim();

  String get submitterPhone => PhoneDisplay.localTenDigits(
        '${details['submitter_phone'] ?? details['requester_phone'] ?? ''}',
      );

  String get receivedByName =>
      '${details['received_by_name'] ?? details['assigned_name'] ?? ''}'.trim();

  DateTime? get receivedAt => DateTime.tryParse(
      '${details['received_at'] ?? details['assigned_at'] ?? ''}');

  String get shortRef {
    final pub = '${details['public_ref'] ?? ''}'.trim();
    if (RegExp(r'^\d{10}$').hasMatch(pub)) return pub;
    final raw = id.replaceAll('-', '');
    if (raw.length >= 8) return raw.substring(0, 8).toUpperCase();
    return id;
  }

  List<SupportRemoteAttachment> get attachments {
    final raw = details['attachments'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) =>
            SupportRemoteAttachment.fromMap(Map<String, dynamic>.from(e)))
        .where((e) => e.path.isNotEmpty || e.url.isNotEmpty)
        .toList();
  }

  List<Map<String, dynamic>> get chatThread {
    final raw = details['chat_thread'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  factory SupportTicketRow.fromMap(Map<String, dynamic> m) {
    final rawDetails = m['details'];
    Map<String, dynamic> details = {};
    if (rawDetails is Map) {
      details = Map<String, dynamic>.from(rawDetails);
    } else if (rawDetails is String && rawDetails.trim().isNotEmpty) {
      try {
        final d = jsonDecode(rawDetails);
        if (d is Map) details = Map<String, dynamic>.from(d);
      } catch (_) {}
    }
    DateTime? created;
    final ca = m['created_at'];
    if (ca != null) {
      created = DateTime.tryParse(ca.toString());
    }
    return SupportTicketRow(
      id: '${m['id'] ?? ''}',
      kind: '${m['kind'] ?? 'complaint'}',
      subject: '${m['subject'] ?? ''}',
      body: '${m['body'] ?? ''}',
      status: '${m['status'] ?? 'open'}',
      contactChannel: '${m['contact_channel'] ?? 'in_app'}',
      createdAt: created,
      details: details,
      userId: '${m['user_id'] ?? ''}',
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind,
        'subject': subject,
        'body': body,
        'status': status,
        'contact_channel': contactChannel,
        'created_at': createdAt?.toIso8601String(),
        'details': details,
        'user_id': userId,
      };
}

class SupportTicketService {
  SupportTicketService(this._sb);

  static const int maxPropertyEditRequests = 3;

  final SupabaseClient _sb;

  static String _localKey(String userId) => 'local_support_tickets_$userId';

  Future<List<SupportTicketRow>> listMine(String userId) async {
    try {
      final rows = await _sb
          .from('regc_user_complaints')
          .select(
            'id, kind, subject, body, status, contact_channel, details, created_at',
          )
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return (rows as List)
          .map((e) => SupportTicketRow.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] list: $e');
      return _loadLocal(userId);
    }
  }

  Future<SupportTicketRow?> submit({
    required String kind,
    required String subject,
    required String body,
    required String contactChannel,
    String submitterName = '',
    String submitterPhone = '',
    List<SupportLocalAttachment> attachments = const [],
    Map<String, dynamic> extraDetails = const {},
    bool allowFallback = true,
  }) async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return null;

    if (submitterName.trim().isEmpty || submitterPhone.trim().isEmpty) {
      final ident = await SupportIdentity.load(_sb, uid, isAr: true);
      if (submitterName.trim().isEmpty) submitterName = ident.name;
      if (submitterPhone.trim().isEmpty) submitterPhone = ident.phone;
    }

    final uploaded = await _uploadAttachments(uid: uid, files: attachments);

    final category = SupportTicketAssist.classify(
      subject: subject,
      body: body,
      kind: kind,
    );
    final details = <String, dynamic>{
      'user_resolution': 'open',
      'assist_category': category,
      'submitter_name': submitterName.trim(),
      'requester_name': submitterName.trim(),
      'submitter_phone': PhoneDisplay.localTenDigits(submitterPhone),
      'requester_phone': PhoneDisplay.localTenDigits(submitterPhone),
      'attachments': uploaded.map((e) => e.toMap()).toList(),
      ...extraDetails,
      'auto_ack': contactChannel == 'in_app'
          ? SupportTicketAssist.draftAck(
              isAr: true,
              category: category,
              kind: kind,
            )
          : null,
      'auto_ack_en': contactChannel == 'in_app'
          ? SupportTicketAssist.draftAck(
              isAr: false,
              category: category,
              kind: kind,
            )
          : null,
    };

    try {
      final res = await _sb.rpc('support_submit_complaint_v1', params: {
        'p_kind': kind,
        'p_subject': subject,
        'p_body': body,
        'p_contact_channel': contactChannel,
        'p_details': details,
      });
      final id = res?.toString();
      if (id == null || id.isEmpty) return null;
      final row = SupportTicketRow(
        id: id,
        kind: kind,
        subject: subject,
        body: body,
        status: 'open',
        contactChannel: contactChannel,
        createdAt: DateTime.now(),
        details: details,
      );
      await _appendLocal(uid, row);
      return row;
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] rpc submit: $e');
      if (!allowFallback) return null;
      try {
        final ins = await _sb
            .from('regc_user_complaints')
            .insert({
              'user_id': uid,
              'subject': subject,
              'body': body,
            })
            .select(
              'id, kind, subject, body, status, contact_channel, details, created_at',
            )
            .maybeSingle();
        if (ins == null) return null;
        final row = SupportTicketRow.fromMap(Map<String, dynamic>.from(ins));
        await _appendLocal(uid, row);
        return row;
      } catch (e2) {
        if (kDebugMode) {
          debugPrint('[SupportTicketService] insert fallback: $e2');
        }
        final local = SupportTicketRow(
          id: 'local-${DateTime.now().millisecondsSinceEpoch}',
          kind: kind,
          subject: subject,
          body: body,
          status: 'open',
          contactChannel: contactChannel,
          createdAt: DateTime.now(),
          details: details,
        );
        await _appendLocal(uid, local);
        return local;
      }
    }
  }

  Future<int> propertyEditRequestCount({
    required String userId,
    required String propertyId,
  }) async {
    final rows = await listMine(userId);
    return rows.where((row) {
      return row.details['ticket_category'] == 'property_edit_request' &&
          row.details['property_id']?.toString() == propertyId;
    }).length;
  }

  Future<void> userFeedback({
    required String ticketId,
    required String action,
    int? rating,
    String? feedback,
  }) async {
    if (ticketId.startsWith('local-')) {
      return;
    }
    try {
      await _sb.rpc('support_complaint_user_feedback_v1', params: {
        'p_complaint_id': ticketId,
        'p_action': action,
        'p_rating': rating,
        'p_feedback': feedback,
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] feedback: $e');
      rethrow;
    }
  }

  static const _attachmentBucket = 'property-images';

  Future<List<SupportRemoteAttachment>> _uploadAttachments({
    String? uid,
    required List<SupportLocalAttachment> files,
  }) async {
    if (files.isEmpty) return const [];
    final owner = (uid ?? '').trim();
    final folder = owner.isEmpty
        ? 'support-guest/${DateTime.now().millisecondsSinceEpoch}'
        : 'support-uploads/$owner';
    final out = <SupportRemoteAttachment>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final safe = f.name.replaceAll(RegExp(r'[^\w.\-]+'), '_');
      final path = '$folder/${DateTime.now().millisecondsSinceEpoch}_${i}_$safe';
      try {
        await _sb.storage.from(_attachmentBucket).uploadBinary(
              path,
              f.bytes,
              fileOptions: FileOptions(
                contentType: f.mime,
                upsert: false,
              ),
            );
        final url = _sb.storage.from(_attachmentBucket).getPublicUrl(path);
        out.add(
          SupportRemoteAttachment(
            name: f.name,
            path: path,
            mime: f.mime,
            url: url,
          ),
        );
      } catch (e) {
        if (kDebugMode) debugPrint('[SupportTicketService] attach: $e');
      }
    }
    return out;
  }

  Future<String?> signedAttachmentUrl(SupportRemoteAttachment a) async {
    if (a.url.trim().isNotEmpty) return a.url.trim();
    if (a.path.trim().isEmpty) return null;
    try {
      return await _sb.storage.from(_attachmentBucket).createSignedUrl(
            a.path,
            60 * 60,
          );
    } catch (_) {
      try {
        return _sb.storage.from(_attachmentBucket).getPublicUrl(a.path);
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _appendLocal(String userId, SupportTicketRow row) async {
    final list = await _loadLocal(userId);
    list.insert(0, row);
    await _saveLocal(userId, list);
  }

  Future<List<SupportTicketRow>> _loadLocal(String userId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_localKey(userId));
      if (raw == null) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .map((e) => SupportTicketRow.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<SupportTicketRow>> listForStaff({int limit = 80}) async {
    try {
      final rows = await _sb.rpc(
        'platform_staff_list_complaints',
        params: {'p_limit': limit},
      );
      if (rows is List) {
        return rows
            .whereType<Map>()
            .map((e) => SupportTicketRow.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] staff list: $e');
    }
    return const [];
  }

  Future<Map<String, dynamic>> staffReply({
    required String complaintId,
    required String reply,
    String status = 'awaiting_user',
  }) async {
    try {
      final raw = await _sb.rpc(
        'platform_staff_reply_complaint',
        params: {
          'p_complaint_id': complaintId,
          'p_reply': reply,
          'p_status': status,
        },
      );
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
    return {'ok': false, 'error': 'bad_response'};
  }

  Future<Map<String, dynamic>> staffOpenTicket(String complaintId) async {
    try {
      final raw = await _sb.rpc(
        'platform_staff_open_ticket',
        params: {'p_complaint_id': complaintId},
      );
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
    return {'ok': false, 'error': 'bad_response'};
  }

  Future<void> dismissTicketNotice(String publicRef) async {
    final ref = publicRef.replaceAll(RegExp(r'\D'), '');
    if (ref.length < 8 || _sb.auth.currentUser == null) return;
    try {
      await _sb.rpc('support_dismiss_ticket_notice_v1', params: {
        'p_public_ref': ref,
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] dismiss: $e');
    }
  }

  Future<void> claimMine() async {
    if (_sb.auth.currentUser == null) return;
    try {
      await _sb.rpc('support_claim_my_tickets_v1');
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] claim: $e');
    }
  }

  Future<({bool found, String maskedPhone, String maskedEmail, String name})>
      previewAccount({
    required String accountType,
    required String identifier,
  }) async {
    final raw = await _sb.rpc('support_preview_account_v1', params: {
      'p_account_type': accountType,
      'p_identifier': identifier,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return (
      found: map['found'] == true,
      maskedPhone: '${map['masked_phone'] ?? ''}',
      maskedEmail: '${map['masked_email'] ?? ''}',
      name: '${map['name'] ?? ''}',
    );
  }

  Future<({String ref, int savedFiles, int requestedFiles})> submitIntake({
    required bool hasAccount,
    required String accountType,
    required String identifier,
    required String name,
    required String phone,
    required String email,
    required String subject,
    required String body,
    required String topicKey,
    String kind = 'complaint',
    String channel = '',
    List<SupportLocalAttachment> attachments = const [],
  }) async {
    final uid = _sb.auth.currentUser?.id;
    final uploaded = await _uploadAttachments(uid: uid, files: attachments);
    final raw = await _sb.rpc('support_submit_intake_v1', params: {
      'p_has_account': hasAccount,
      'p_account_type': accountType,
      'p_identifier': identifier,
      'p_name': name,
      'p_phone': phone,
      'p_email': email,
      'p_subject': subject,
      'p_body': body,
      'p_topic_key': topicKey,
      'p_attachments': uploaded.map((e) => e.toMap()).toList(),
      'p_kind': kind,
      'p_channel': channel,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    final ref = '${map['public_ref'] ?? ''}'.trim();
    if (!RegExp(r'^\d{10}$').hasMatch(ref)) {
      throw StateError('empty_public_ref');
    }
    return (
      ref: ref,
      savedFiles: uploaded.length,
      requestedFiles: attachments.length,
    );
  }

  Future<({
    bool ok,
    String error,
    String challengeId,
    String maskedPhone,
    String devCode,
  })> followStart({
    required String mode,
    required String query,
  }) async {
    final raw = await _sb.rpc('support_follow_start_v1', params: {
      'p_mode': mode,
      'p_query': query,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    final code = '${map['dev_code'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
    return (
      ok: map['ok'] == true,
      error: '${map['error'] ?? ''}',
      challengeId: '${map['challenge_id'] ?? ''}',
      maskedPhone: '${map['masked_phone'] ?? ''}',
      devCode: allowDevelopmentOtp && code.length >= 6 ? code.substring(0, 6) : '',
    );
  }

  Future<({bool ok, String error, String token, List<Map<String, dynamic>> tickets})>
      followVerify({
    required String challengeId,
    required String code,
  }) async {
    final raw = await _sb.rpc('support_follow_verify_v1', params: {
      'p_challenge_id': challengeId,
      'p_code': code,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return (
      ok: map['ok'] == true,
      error: '${map['error'] ?? ''}',
      token: '${map['token'] ?? ''}',
      tickets: _asTicketList(map['tickets']),
    );
  }

  Future<({bool ok, String error, List<Map<String, dynamic>> tickets})> followList(
    String token,
  ) async {
    final raw = await _sb.rpc('support_follow_list_v1', params: {
      'p_token': token,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return (
      ok: map['ok'] == true,
      error: '${map['error'] ?? ''}',
      tickets: _asTicketList(map['tickets']),
    );
  }

  Future<({bool ok, String error})> followAction({
    required String token,
    required String publicRef,
    required String action,
    String? note,
    List<SupportLocalAttachment> attachments = const [],
  }) async {
    final uploaded = await _uploadAttachments(files: attachments);
    final raw = await _sb.rpc('support_follow_action_v1', params: {
      'p_token': token,
      'p_public_ref': publicRef,
      'p_action': action,
      'p_note': note,
      'p_attachments': uploaded.map((e) => e.toMap()).toList(),
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return (ok: map['ok'] == true, error: '${map['error'] ?? ''}');
  }

  Future<List<Map<String, dynamic>>> myTickets(String query) async {
    final raw = await _sb.rpc('support_my_tickets_v1', params: {
      'p_query': query,
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return _asTicketList(map['tickets']);
  }

  Future<({bool ok, String error, int savedFiles})> reopenMine({
    required String ticketId,
    required String note,
    List<SupportLocalAttachment> attachments = const [],
  }) async {
    final uid = _sb.auth.currentUser?.id;
    final uploaded = await _uploadAttachments(uid: uid, files: attachments);
    final raw = await _sb.rpc('support_my_ticket_reopen_v1', params: {
      'p_complaint_id': ticketId,
      'p_note': note,
      'p_attachments': uploaded.map((e) => e.toMap()).toList(),
    });
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return (
      ok: map['ok'] == true,
      error: '${map['error'] ?? ''}',
      savedFiles: uploaded.length,
    );
  }

  List<Map<String, dynamic>> _asTicketList(dynamic raw) {
    var value = raw;
    if (value is String && value.trim().startsWith('[')) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<({String status, String masked})> sendReceiptEmail(
    String publicRef,
  ) async {
    try {
      final res = await _sb.functions.invoke(
        'support-receipt-email',
        body: {'public_ref': publicRef},
      );
      final data = res.data;
      final map = data is Map ? Map<String, dynamic>.from(data) : const {};
      return (
        status: '${map['status'] ?? 'queued'}',
        masked: '${map['masked'] ?? ''}',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[SupportTicketService] receipt mail: $e');
      return (status: 'queued', masked: '');
    }
  }

  Future<List<Map<String, dynamic>>> trackTickets(String query) async {
    final raw = await _sb.rpc('support_track_tickets_v1', params: {
      'p_query': query,
    });
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (raw is Map && raw['tickets'] is List) {
      return (raw['tickets'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<void> publicAction({
    required String publicRef,
    required String action,
    String? note,
  }) async {
    await _sb.rpc('support_public_ticket_action_v1', params: {
      'p_public_ref': publicRef,
      'p_action': action,
      'p_note': note,
    });
  }

  Future<void> _saveLocal(String userId, List<SupportTicketRow> rows) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _localKey(userId),
        jsonEncode(rows.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }
}
