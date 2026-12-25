import 'dart:convert';

import 'package:aqar_user/core/auth/otp_notice.dart';

void main() {
  final now = DateTime.utc(2026);
  final data = {
    'challengeId': 'current',
    'code': '\u0660\u06f1\u0662\u06f3\u0664\u06f5'
  };
  OtpNotice? read(Object payload, {String owner = 'me'}) => readOtpNotice({
        'user_id': owner,
        'type': 'otp',
        'data': payload,
        'body': '123456',
        'created_at': now.toIso8601String(),
      }, userId: 'me', challengeId: 'current', now: now);

  void check(bool pass, String name) {
    if (!pass) throw StateError(name);
  }

  check(read(jsonEncode(data))?.code == '012345', 'digits');
  check(read(data, owner: 'other') == null, 'owner');
  check(read({...data, 'challengeId': 'old'}) == null, 'resend');
  check(read({...data, 'challenge_id': 'old'}) == null, 'ambiguous');
  check(read({...data, 'expiresAt': now.toIso8601String()}) == null, 'expired');
  check(read({...data, 'expiresAt': 'bad'}) == null, 'invalid expiry');
  check(read({...data, 'hasCode': false})?.code == null, 'hidden');
  check(read({...data, 'code': '1234567'})?.code == null, 'length');
  check(read({'challengeId': 'current'})?.code == null, 'body ignored');
  check(read('{123456') == null, 'invalid JSON');
  print('OTP notices passed');
}
