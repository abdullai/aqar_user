import 'package:aqar_user/core/tax/tax_settings_rpc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('omit empty dates without changing unrelated settings or input', () {
    final patch = {
      'registration_date': '  ',
      'effective_to': null,
      'rate_effective_from': '',
      'effective_from': '2026-12-25',
      'feature_enabled': false,
    };
    expect(taxSettingsPatch(patch), {
      'effective_from': '2026-12-25',
      'feature_enabled': false,
    });
    expect(patch.length, 5);
  });

  for (final key in ['vat_rate_basis_points', 'rate_basis_points']) {
    test('recognize saved $key and reject malformed or denied responses', () {
      final saved = <String, dynamic>{'feature_enabled': false, key: 0};
      expect(taxSettingsResult(saved, key)['ok'], isTrue);
      for (final raw in [
        null,
        {},
        {'ok': true},
        {...saved, 'ok': false, 'error': 'forbidden'},
        {...saved, key: 10001},
      ]) {
        expect(taxSettingsResult(raw, key)['ok'], isFalse);
      }
    });
  }
}
