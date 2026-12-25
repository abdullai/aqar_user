import 'billing_period.dart';

/// Eligibility of a stored entitlement is separate from availability for sale.
abstract final class SubscriptionAccess {
  static DateTime? _parseDateField(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  static DateTime? subscriptionExclusiveEndUtc(Map<String, dynamic>? row) {
    if (row == null) return null;
    final raw = row['ends_at'];
    if (raw != null) {
      final p = _parseDateField(raw);
      return p?.toUtc();
    }
    final ed = _parseDateField(row['end_date']);
    if (ed == null) return null;
    final u = ed.isUtc ? ed : ed.toUtc();
    return DateTime.utc(u.year, u.month, u.day).add(const Duration(days: 1));
  }

  static bool isTrialSubscription(Map<String, dynamic>? row) {
    if (row == null) return false;
    final v = row['is_trial'];
    if (v is bool) return v;
    return '${v ?? ''}'.trim().toLowerCase() == 'true';
  }

  // Legacy catalog rows share a program code with single-operation credits.
  static bool isOperationCredit(Map plan) {
    final rank = int.tryParse('${plan['sort_order']}');
    if (rank != 16 && rank != 23 && rank != 24) return false;
    return BillingPeriod.isSingle(plan['plan_program']);
  }

  static bool isRetiredPlan(Map plan) {
    if (isOperationCredit(plan)) return false;
    final program = '${plan['plan_program'] ?? ''}'.trim().toLowerCase();
    return '${plan['sort_order']}'.trim() == '15' ||
        plan['is_lifetime'] == true ||
        program.startsWith('lifetime');
  }

  /// Existing personal entitlement only. Never infer it from a missing expiry.
  static bool hasRetainedAccess(Map<String, dynamic>? row) {
    if (row == null ||
        row['status'] != 'active' ||
        row['is_lifetime'] != true ||
        row['is_topup'] == true ||
        isTrialSubscription(row) ||
        '${row['id'] ?? ''}'.trim().isEmpty ||
        '${row['user_id'] ?? ''}'.trim().isEmpty) {
      return false;
    }
    final plan = row['plan'];
    if (plan is! Map ||
        plan['user_type'] != 'individual' ||
        '${plan['sort_order']}' != '15' ||
        '${plan['id'] ?? ''}'.trim().isEmpty ||
        row['plan_id'] != plan['id']) {
      return false;
    }
    final now = DateTime.now().toUtc();
    final start = row['starts_at'] ?? row['start_date'];
    if (start != null && _parseDateField(start)?.isAfter(now) != false) {
      return false;
    }
    final cancellation = row['cancellation_effective_at'];
    if (cancellation != null &&
        _parseDateField(cancellation)?.isAfter(now) != true) {
      return false;
    }
    if (row['ends_at'] == null && row['end_date'] == null) return true;
    return subscriptionExclusiveEndUtc(row)?.isAfter(now) == true;
  }
}
