import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:aqar_user/services/commercial_reg_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('commercial registry lookup rejects extra digits before requesting',
      () async {
    final client = SupabaseClient('https://example.supabase.co', 'test-key');
    addTearDown(client.dispose);

    final result =
        await CommercialRegService(client).lookupUnified('12345678901');

    expect(result.ok, isFalse);
    expect(result.error, 'invalid_length');
  });
}
