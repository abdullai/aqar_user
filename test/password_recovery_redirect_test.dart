import 'package:flutter_test/flutter_test.dart';
import 'package:aqar_user/core/share/app_listing_links.dart';
import 'package:aqar_user/services/auth_service.dart';

void main() {
  test('web password recovery redirects to the deployed app origin', () {
    final redirect = AuthService.passwordRecoveryRedirectUrl(isWeb: true);

    expect(redirect, isNotNull);
    final uri = Uri.parse(redirect!);
    expect(uri, Uri.parse(AppListingLinks.webOrigin));
    expect(uri.scheme, 'https');
    expect(uri.host, isNot('127.0.0.1'));
    expect(uri.port, isNot(8000));
    expect(uri.hasQuery, isFalse);
    expect(uri.hasFragment, isFalse);
  });

  test('native password recovery keeps the configured auth redirect', () {
    expect(
      AuthService.passwordRecoveryRedirectUrl(isWeb: false),
      isNull,
    );
  });
}
