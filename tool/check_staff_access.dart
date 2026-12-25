import 'package:aqar_user/core/platform/staff_desk_access.dart';
import 'package:aqar_user/core/platform/staff_subscription_actions.dart';

void main() {
  var total = 0;
  void check(bool ok, String name) {
    if (!ok) throw StateError(name);
    total++;
  }

  const staff = {'is_staff': true};
  const owner = StaffDeskAccess({...staff, 'is_owner': true});
  const support = StaffDeskAccess({...staff, 'can_support': true});
  const finance = StaffDeskAccess({...staff, 'can_finance': true});
  const multi =
      StaffDeskAccess({...staff, 'can_support': true, 'can_finance': true});
  const inactive =
      StaffDeskAccess({...staff, 'is_active': false, 'is_owner': true});
  check(owner.team && owner.finance && owner.promo, 'owner');
  check(!inactive.team && !inactive.finance, 'inactive');
  check(support.directory && !support.finance, 'support');
  check(!finance.team && finance.finance, 'finance');
  check(multi.support && multi.finance && !multi.team, 'multiple grants');
  check(!support.sameScope(multi), 'revocation');
  check(!const StaffDeskAccess({'is_owner': true}).owner, 'not platform staff');
  check(validStaffUserFilter(''), 'recent list');
  check(validStaffUserFilter('٠۱۲34567-89ab-cdef-abcd-0123456789ab'),
      'identifier');
  check(!validStaffUserFilter('other'), 'bad filter');
  check(!validStaffReason('  abc  '), 'short reason');
  check(validStaffReason('abcd'), 'minimum');
  check(!validStaffReason('a' * 301), 'maximum');

  const row = {
    'id': 'sub',
    'user_id': 'target',
    'status': 'active',
    'can_request': true
  };
  const pending = {
    ...row,
    'request_id': 'req',
    'requested_by': 'a',
    'can_review': true
  };
  const actions = staffSubscriptionActions;
  check(actions(row, null).isEmpty, 'sign out');
  check(actions(row, 'target').isEmpty, 'self');
  check(actions(row, 'a').single == StaffSubscriptionAction.stop, 'stop');
  check(
      actions({...row, 'status': 'cancelled'}, 'a').single ==
          StaffSubscriptionAction.restore,
      'restore');
  check(actions({...row, 'status': 'expired'}, 'a').isEmpty, 'expired');
  check(actions({...row, 'can_request': false}, 'a').isEmpty, 'blocked');
  check(actions(pending, 'a').isEmpty, 'requester');
  check(actions(pending, 'target').isEmpty, 'target');
  check(actions({...pending, 'can_review': false}, 'b').isEmpty, 'no grant');
  check(actions(pending, 'b').length == 2, 'independent reviewer');
  print('Passed $total staff scope and subscription checks.');
}
