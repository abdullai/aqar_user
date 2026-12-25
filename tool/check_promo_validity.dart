import 'package:aqar_user/core/payment/promo_validity.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25);
  void check(String? timestamp, Duration? expected) {
    if (promoTimeRemaining(timestamp, now) != expected) {
      throw StateError('Unexpected promotion cutoff for $timestamp');
    }
  }

  check(null, null);
  check('invalid', Duration.zero);
  check('2026-12-24T23:59:59Z', Duration.zero);
  check('2026-12-25T03:00:00+03:00', Duration.zero);
  check('2026-12-25T03:00:01+03:00', const Duration(seconds: 1));
  check('2026-12-25T00:00:00.001Z', const Duration(milliseconds: 1));
  print('Passed 6 promotion validity checks.');
}
