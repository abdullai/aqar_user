import 'package:aqar_user/core/subscription/subscription_access.dart';

// Runs with the Dart VM alone, without Flutter or a database.
void main() {
  const plan = {
    'id': 'original-plan',
    'user_type': 'individual',
    'sort_order': 15,
    'is_active': false,
  };
  const owned = <String, dynamic>{
    'id': 'original-subscription',
    'user_id': 'owner',
    'plan': plan,
    'plan_id': 'original-plan',
    'is_lifetime': true,
    'status': 'active',
  };
  var checks = 0;
  void check(bool condition, String label) {
    if (!condition) throw StateError(label);
    checks++;
  }

  check(SubscriptionAccess.hasRetainedAccess(owned), 'existing owner');
  check(SubscriptionAccess.isRetiredPlan(plan), 'hidden catalog entry');
  check(SubscriptionAccess.isRetiredPlan({...plan, 'is_active': true}),
      'stale catalog entry');
  for (final patch in <Map<String, dynamic>>[
    {'status': 'cancelled'},
    {'status': 'expired'},
    {'user_id': ''},
    {'id': null},
    {'plan': null},
    {'plan_id': 'different'},
    {'plan': {...plan, 'sort_order': 16}},
    {'is_trial': true},
    {'is_topup': true},
    {'is_lifetime': false},
    {'starts_at': '2999-01-01T00:00:00Z'},
    {'ends_at': '2000-01-01T00:00:00Z'},
    {'ends_at': 'invalid'},
    {'cancellation_effective_at': '2000-01-01T00:00:00Z'},
  ]) {
    check(!SubscriptionAccess.hasRetainedAccess({...owned, ...patch}),
        'invalid record: ${patch.keys.first}');
  }
  for (final rank in [16, 23, 24]) {
    final credit = {'sort_order': rank, 'plan_program': 'lifetime_one_time'};
    check(!SubscriptionAccess.isRetiredPlan(credit), 'credit $rank');
  }
  print('Passed $checks subscription access checks.');
}
