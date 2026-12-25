import '../input/input_normalizers.dart';

enum StaffSubscriptionAction { stop, restore, approve, reject }

String normalizeStaffUserId(String value) =>
    normalizeAsciiDigits(value.trim()).toLowerCase();

bool validStaffUserFilter(String value) {
  final id = normalizeStaffUserId(value);
  return id.isEmpty ||
      RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$').hasMatch(id);
}

bool validStaffReason(String reason) {
  final length = reason.trim().runes.length;
  return length >= 4 && length <= 300;
}

List<StaffSubscriptionAction> staffSubscriptionActions(
    Map<String, dynamic> row, String? actor) {
  if (actor == null ||
      actor.isEmpty ||
      row['user_id'] == actor ||
      row['user_id'] == null ||
      row['id'] == null) {
    return const [];
  }
  if (row['request_id'] != null) {
    final requester = row['requested_by'];
    if (row['can_review'] != true || requester == null || requester == actor) {
      return const [];
    }
    return const [
      StaffSubscriptionAction.approve,
      StaffSubscriptionAction.reject
    ];
  }
  if (row['can_request'] != true) return const [];
  return switch (row['status']) {
    'active' => const [StaffSubscriptionAction.stop],
    'cancelled' => const [StaffSubscriptionAction.restore],
    _ => const [],
  };
}
