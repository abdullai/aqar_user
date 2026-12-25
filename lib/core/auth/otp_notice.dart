import 'dart:convert';

import '../input/input_normalizers.dart';

/// A notice may suggest a code. Only the verification RPC can grant access.
typedef OtpNotice = ({String? code, DateTime? expiresAt});

OtpNotice? readOtpNotice(
  Map<String, dynamic> row, {
  required String userId,
  required String challengeId,
  required DateTime now,
  DateTime? requestedAt,
}) {
  if (userId.isEmpty || row['user_id'] != userId || row['type'] != 'otp') {
    return null;
  }
  final created = DateTime.tryParse('${row['created_at']}');
  if (created == null ||
      (requestedAt != null && created.isBefore(requestedAt))) {
    return null;
  }
  Object? payload = row['data'];
  if (payload is String) {
    try {
      payload = jsonDecode(payload);
    } on FormatException {
      return null;
    }
  }
  if (payload is! Map) return null;
  final id =
      '${payload['challengeId'] ?? payload['challenge_id'] ?? ''}'.trim();
  if (challengeId.isEmpty || id != challengeId) return null;
  if (payload['challengeId'] != null &&
      payload['challenge_id'] != null &&
      payload['challengeId'] != payload['challenge_id']) {
    return null;
  }
  final rawExpiry = payload['expiresAt'] ?? payload['expires_at'];
  final expiry = DateTime.tryParse('$rawExpiry')?.toUtc();
  if (rawExpiry != null && (expiry == null || !expiry.isAfter(now))) {
    return null;
  }
  final raw = normalizeAsciiDigits('${payload['code'] ?? ''}'.trim());
  final code =
      payload['hasCode'] != false && RegExp(r'^[0-9]{6}$').hasMatch(raw)
          ? raw
          : null;
  return (code: code, expiresAt: expiry);
}
