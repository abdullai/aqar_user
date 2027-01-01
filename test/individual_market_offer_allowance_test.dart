import 'package:aqar_user/services/individual_market_offer_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unlimited quota does not grant access without a subscription', () {
    final allowance = IndividualMarketOfferAllowance.fromRpc({
      'ok': true,
      'has_subscription': false,
      'max': null,
    });

    expect(allowance.canSubmitNow, isFalse);
  });

  test('an active subscription with unlimited quota grants access', () {
    final allowance = IndividualMarketOfferAllowance.fromRpc({
      'ok': true,
      'has_subscription': true,
      'max': null,
    });

    expect(allowance.canSubmitNow, isTrue);
  });

  test('a marketing trial cannot exceed its finite quota', () {
    final allowance = IndividualMarketOfferAllowance.fromRpc({
      'ok': true,
      'has_subscription': true,
      'is_trial': true,
      'audience': 'marketing',
      'max': 2,
      'remaining': 0,
    });

    expect(allowance.canSubmitNow, isFalse);
  });
}
