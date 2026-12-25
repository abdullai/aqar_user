import '../lib/core/tax/tax_settings_rpc.dart';

void main() {
  var checks = 0;
  void check(bool passed, String message) {
    if (!passed) throw StateError(message);
    checks++;
  }

  const patch = {
    'registration_date': '  ',
    'effective_to': null,
    'rate_effective_from': '',
    'effective_from': '2026-12-25',
    'feature_enabled': false,
  };
  final data = taxSettingsPatch(patch);
  check(data.length == 2, 'omit blank dates');
  check(data['effective_from'] == patch['effective_from'], 'preserve date');
  check(data['feature_enabled'] == false, 'preserve disabled setting');
  for (final key in ['vat_rate_basis_points', 'rate_basis_points']) {
    final settings = <String, dynamic>{'feature_enabled': false, key: 0};
    check(taxSettingsResult(settings, key)['ok'] == true, 'accept zero $key');
    for (final invalid in [null, -1, 10001, '500', 1.5]) {
      final result = taxSettingsResult({...settings, key: invalid}, key);
      check(result['ok'] == false, 'reject invalid $key');
    }
    final malformed = <Object, dynamic>{...settings, 1: 'invalid key'};
    check(taxSettingsResult(malformed, key)['ok'] == false, 'reject malformed keys');
    final denied = {...settings, 'ok': false, 'error': 'forbidden'};
    check(taxSettingsResult(denied, key)['error'] == 'forbidden', 'preserve denial');
  }
  print('Passed $checks tax settings checks.');
}
