import 'package:aqar_user/core/payment/development_payment_policy.dart';

void main() {
  const valid = {'enabled': true, 'cards_visible': true, 'revision': 7};
  final parse = DevelopmentPaymentPolicy.parse;
  void check(bool condition, String label) {
    if (!condition) throw StateError(label);
  }

  check(parse(valid)?.cardsVisible == true, 'visible');
  check(parse({...valid, 'enabled': false})?.cardsVisible == false, 'disabled');
  check(parse({...valid, 'cards_visible': false})?.enabled == true, 'wallet');
  check(parse({...valid, 'revision': -1}) == null, 'negative');
  check(parse({...valid, 'revision': '7'}) == null, 'invalid revision');
  check(parse({...valid, 'ok': false}) == null, 'failed save');
  check(parse({...valid, 'enabled': 'true'}) == null, 'invalid boolean');
  check(parse(null) == null, 'missing backend');
  check(parse({'enabled': true}) == null, 'partial');
  check(parse({...valid, 'ok': true})?.revision == 7, 'accepted save');
  print('Passed 10 development payment checks.');
}
