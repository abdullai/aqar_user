import 'package:aqar_user/core/payment/card_selection.dart';

void main() {
  final cards = <Map<String, dynamic>>[
    {'id': 'expired', 'is_default': true, 'expired': true},
    {'id': null},
    {'id': 'first', 'scheme': 'mada'},
    {'id': 'default', 'is_default': true},
    {'id': 'chosen'},
  ];
  bool ready(Map<String, dynamic> row) => row['expired'] != true;
  void check(String? actual, String? expected) {
    if (actual != expected) throw StateError('Incorrect card selection');
  }

  check(selectChargeableCard(cards, ready), 'default');
  check(selectChargeableCard(cards, ready, preferred: 'chosen'), 'chosen');
  check(selectChargeableCard(cards, ready, preferred: 'expired'), 'default');
  check(selectChargeableCard(cards.take(2), ready), null);
  check(selectChargeableCard(cards.take(3), ready), 'first');
  check(
      selectChargeableCard(cards.where((c) => c['scheme'] == 'mada'), ready,
          preferred: 'default'),
      'first');
  check(selectChargeableCard([], ready), null);
  print('Passed 7 card selection checks.');
}
