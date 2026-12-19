import 'package:shared_preferences/shared_preferences.dart';

/// تعهد إلغاء التصريح بعد انتقال البطاقة إلى «مفسوخ / ملغى».
/// تحديث المتصفح أو قفل الخمول يُثبت الموافقة على التعهد المفتوح.
abstract final class PermitForfeitPledge {
  static const _pending = 'permit_forfeit_pledge_pending_v1';
  static const _accepted = 'permit_forfeit_pledge_accepted_v1';
  static const _lane = 'permit_forfeit_lane_v1';

  static String _token(String uid, String requestId) =>
      '${uid.trim()}|${requestId.trim()}';

  static Future<Set<String>> _read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(key) ?? const <String>[]).toSet();
  }

  static Future<void> _write(String key, Set<String> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, values.toList());
  }

  static Future<void> markPending({
    required String uid,
    required String requestId,
  }) async {
    final token = _token(uid, requestId);
    if (token == '|') return;
    final pending = await _read(_pending);
    pending.add(token);
    await _write(_pending, pending);
  }

  static Future<void> markAccepted({
    required String uid,
    required String requestId,
  }) async {
    final token = _token(uid, requestId);
    if (token == '|') return;
    final pending = await _read(_pending)..remove(token);
    final accepted = await _read(_accepted)..add(token);
    await _write(_pending, pending);
    await _write(_accepted, accepted);
  }

  static Future<bool> isAccepted({
    required String uid,
    required String requestId,
  }) async {
    final token = _token(uid, requestId);
    final accepted = await _read(_accepted);
    return accepted.contains(token);
  }

  static Future<void> rememberLane({
    required String uid,
    required String requestId,
  }) async {
    final token = _token(uid, requestId);
    if (token == '|') return;
    final lane = await _read(_lane);
    lane.add(token);
    await _write(_lane, lane);
  }

  static Future<void> forgetLane({
    required String uid,
    required String requestId,
  }) async {
    final token = _token(uid, requestId);
    if (token == '|') return;
    final lane = await _read(_lane)..remove(token);
    await _write(_lane, lane);
  }

  static Future<Set<String>> laneRequestIds(String uid) async {
    final prefix = '${uid.trim()}|';
    if (prefix == '|') return {};
    final lane = await _read(_lane);
    return lane
        .where((token) => token.startsWith(prefix))
        .map((token) => token.substring(prefix.length))
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  /// يُستدعى عند قفل الخمول أو مغادرة الصفحة والتعهد ما زال مفتوحاً.
  static Future<void> acceptAllPending() async {
    final pending = await _read(_pending);
    if (pending.isEmpty) return;
    final accepted = await _read(_accepted)..addAll(pending);
    await _write(_accepted, accepted);
    await _write(_pending, <String>{});
  }
}
