/// Keep the historical SQL credit code at the data boundary.
abstract final class BillingPeriod {
  static const legacyCredit = 'lifetime_one_time';

  static bool isSingle(Object? value) {
    final key = value?.toString().trim().toLowerCase();
    return key == 'one_time' || key == legacyCredit;
  }
}
