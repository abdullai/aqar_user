import 'package:flutter_test/flutter_test.dart';

import 'package:aqar_user/core/support/support_ticket_policy.dart';
import 'package:aqar_user/services/support_ticket_service.dart';

SupportTicketRow _ticket({
  required DateTime created,
  String status = 'open',
  Map<String, dynamic> details = const {},
}) {
  return SupportTicketRow(
    id: '1',
    kind: 'technical',
    subject: 'دخول',
    body: 'تفاصيل المشكلة هنا بشكل كافٍ',
    status: status,
    contactChannel: 'account_ticket',
    createdAt: created,
    details: details,
  );
}

void main() {
  test('escalation waits 72 hours and only if the ticket was not received', () {
    final created = DateTime(2026, 1, 1, 8);
    final fresh = _ticket(created: created);
    expect(SupportTicketPolicy.escalateAfter, const Duration(hours: 72));
    expect(
      SupportTicketPolicy.canEscalate(
        fresh,
        now: created.add(const Duration(hours: 71)),
      ),
      isFalse,
    );
    expect(
      SupportTicketPolicy.canEscalate(
        fresh,
        now: created.add(const Duration(hours: 72)),
      ),
      isTrue,
    );
    final received = _ticket(
      created: created,
      details: {'admin_reply': 'تم الاستلام ونعمل عليها'},
    );
    expect(
      SupportTicketPolicy.canEscalate(
        received,
        now: created.add(const Duration(hours: 80)),
      ),
      isFalse,
    );
    expect(SupportTicketPolicy.canMarkUnresolved(received), isTrue);
  });

  test('solution-not-done hides for 72 hours after it is sent', () {
    final created = DateTime(2026, 1, 1);
    final cooling = _ticket(
      created: created,
      status: 'open',
      details: {
        'admin_reply': 'تم الإصلاح',
        'unresolved_next_at':
            DateTime(2026, 1, 3, 12).toUtc().toIso8601String(),
      },
    );
    expect(
      SupportTicketPolicy.canMarkUnresolved(
        cooling,
        now: DateTime(2026, 1, 2),
      ),
      isFalse,
    );
    expect(
      SupportTicketPolicy.canMarkUnresolved(
        cooling,
        now: DateTime(2026, 1, 4),
      ),
      isTrue,
    );
  });
}
