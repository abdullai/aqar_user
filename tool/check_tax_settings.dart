import 'package:aqar_user/core/tax/tax_rate_input.dart';
import 'package:aqar_user/core/tax/tax_settings_rpc.dart';

void main() {
  var checks = 0;
  void check(bool passed, String message) {
    if (!passed) throw StateError(message);
    checks++;
  }

  for (final entry in const {
    '٠٫٥': 50,
    '۱۵,۲۵': 1525,
    '0': 0,
    '100.00': 10000,
    '.25': 25,
    ' 5.1 ': 510,
    '۹۹٫۹۹': 9999,
  }.entries) {
    check(taxRateBasisPoints(entry.key) == entry.value, 'rate ${entry.key}');
  }
  for (final invalid in [
    '',
    'NaN',
    'Infinity',
    '5.123',
    '1e1',
    '5..1',
    '-1',
    '100.01',
    '1,000',
    '٥٪',
    '٫'
  ]) {
    check(taxRateBasisPoints(invalid) == null, 'invalid rate $invalid');
  }

  for (final isAr in [true, false]) {
    final unknown = taxSaveMessage('private exception', isAr: isAr);
    check(!unknown.contains('private exception'), 'no raw errors');
    check(
        taxSaveMessage('forbidden', isAr: isAr) != unknown, 'permission error');
  }
  check(validVatNumberInput('', enabled: false), 'disabled without VAT ID');
  check(!validVatNumberInput('', enabled: true), 'missing VAT ID');
  check(!validVatNumberInput('123', enabled: false), 'invalid VAT ID');
  check(validVatNumberInput('300000000000003', enabled: true), 'VAT ID format');
  for (final invalid in [
    '2025-02-29',
    '2024-02-30',
    '2026-13-10',
    '2026-01-01T24:00:00Z'
  ]) {
    check(taxDateError({'effective_from': invalid}) == 'invalid_date', invalid);
  }
  check(taxDateError({'registration_date': '2024-02-29'}) == null, 'leap day');
  check(
      taxDateError({'registration_date': '2024-02-29T00:00:00Z'}) ==
          'invalid_date',
      'registration is date only');
  for (final prefix in ['', 'rate_']) {
    String? range(String start, String end) => taxDateError({
          '${prefix}effective_from': start,
          '${prefix}effective_to': end,
        });
    check(range('2026-02-01', '2026-01-31') == 'invalid_date_range',
        'reverse dates');
    check(range('2026-02-01T02:00:00+03:00', '2026-02-01T00:00:00Z') == null,
        'compare instants');
    check(range('2026-02-01', '2026-02-01T00:00:00Z') == 'mixed_timezones',
        'avoid device-specific timezone comparison');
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
    check(taxSettingsResult(malformed, key)['ok'] == false,
        'reject malformed keys');
    final denied = {...settings, 'ok': false, 'error': 'forbidden'};
    check(taxSettingsResult(denied, key)['error'] == 'forbidden',
        'preserve denial');
  }
  print('Passed $checks tax settings checks.');
}
