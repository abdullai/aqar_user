import '../../services/support_ticket_service.dart';

/// قواعد واضحة للمستخدم والإدارة: رد ≠ تصعيد، و«لم يتم الحل» بعد رد الإدارة فقط.
abstract final class SupportTicketPolicy {
  SupportTicketPolicy._();

  /// مهلة الاستلام. التصعيد يظهر بعدها فقط إذا لم تستلم الإدارة التذكرة.
  static const Duration escalateAfter = Duration(hours: 72);

  static bool isResolved(SupportTicketRow t) {
    final st = t.status.trim().toLowerCase();
    if (st == 'resolved' || st == 'closed') return true;
    return t.userResolution.trim().toLowerCase() == 'resolved';
  }

  static bool isEscalated(SupportTicketRow t) {
    if (t.status.trim().toLowerCase() == 'escalated') return true;
    return t.userResolution.trim().toLowerCase() == 'escalated';
  }

  static bool isInternalDraftText(String text) {
    final t = text.trim();
    if (t.isEmpty) return true;
    if (t.startsWith('مسودة للموظف') || t.startsWith('مسودة:')) return true;
    final l = t.toLowerCase();
    return l.startsWith('staff draft') || l.startsWith('draft:');
  }

  static bool isWelcomeText(String text) {
    final t = text.trim();
    if (t.contains('من دعم المنصة') && t.contains('كيف نقدر نخدمك')) {
      return true;
    }
    final l = t.toLowerCase();
    return l.contains('from platform support') &&
        l.contains('how can we help');
  }

  static bool isPublicStaffMessage(Map<String, dynamic> m) {
    final role = '${m['role'] ?? ''}'.trim().toLowerCase();
    if (role != 'staff') return false;
    final text = '${m['text'] ?? ''}'.trim();
    if (text.isEmpty || isInternalDraftText(text) || isWelcomeText(text)) {
      return false;
    }
    final kind = '${m['kind'] ?? ''}'.trim().toLowerCase();
    if (kind == 'welcome' || m['welcome'] == true) return false;
    return true;
  }

  /// رد موظف حقيقي — الترحيب الآلي ومسودة الموظف لا يُحسبان رداً.
  static bool hasStaffReply(SupportTicketRow t) {
    final reply = (t.adminReply ?? '').trim();
    if (reply.isNotEmpty &&
        !isInternalDraftText(reply) &&
        !isWelcomeText(reply)) {
      return true;
    }
    return t.chatThread.any(isPublicStaffMessage);
  }

  static DateTime? escalateAvailableAt(SupportTicketRow t) {
    final created = t.createdAt;
    if (created == null) return null;
    return created.toLocal().add(escalateAfter);
  }

  static bool slaElapsed(SupportTicketRow t, {DateTime? now}) {
    final at = escalateAvailableAt(t);
    if (at == null) return false;
    return (now ?? DateTime.now()).isAfter(at) ||
        (now ?? DateTime.now()).isAtSameMomentAs(at);
  }

  static Duration? slaRemaining(SupportTicketRow t, {DateTime? now}) {
    final at = escalateAvailableAt(t);
    if (at == null) return null;
    final left = at.difference(now ?? DateTime.now());
    if (left.isNegative) return Duration.zero;
    return left;
  }

  static bool canMarkResolved(SupportTicketRow t) =>
      hasStaffReply(t) && !isResolved(t);

  static DateTime? unresolvedLockedUntil(SupportTicketRow t) {
    final raw = '${t.details['unresolved_next_at'] ?? ''}'.trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  static bool unresolvedCoolingDown(SupportTicketRow t, {DateTime? now}) {
    final until = unresolvedLockedUntil(t);
    if (until == null) return false;
    return (now ?? DateTime.now()).isBefore(until);
  }

  /// الإدارة استلمت التذكرة إذا سُجّل الاستلام أو وصل رد حقيقي.
  static bool wasReceived(SupportTicketRow t) {
    if (t.receivedAt != null || t.receivedByName.isNotEmpty) return true;
    final st = t.status.trim().toLowerCase();
    if (st == 'in_progress' ||
        st == 'awaiting_user' ||
        st == 'resolved' ||
        st == 'closed') {
      return true;
    }
    return hasStaffReply(t);
  }

  /// «الحل لم يتم» بعد رد أو إغلاق، ويختفي 72 ساعة بعد كل إرسال.
  static bool canMarkUnresolved(SupportTicketRow t, {DateTime? now}) {
    if (unresolvedCoolingDown(t, now: now)) return false;
    if (!(hasStaffReply(t) || isResolved(t))) return false;
    final st = t.status.trim().toLowerCase();
    if (st == 'closed' && t.userResolution.trim().toLowerCase() == 'closed') {
      return false;
    }
    return true;
  }

  /// التصعيد مرة أخرى إذا مرّت 72 ساعة ولم تُستلم التذكرة.
  static bool canEscalate(SupportTicketRow t, {DateTime? now}) {
    if (isResolved(t) || isEscalated(t) || wasReceived(t)) return false;
    return slaElapsed(t, now: now);
  }
}
