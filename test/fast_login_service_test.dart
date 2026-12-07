import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aqar_user/services/fast_login_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resume identity is available synchronously after saveUserContext',
      () async {
    SharedPreferences.setMockInitialValues({});
    await FastLoginService.saveUserContext(
      uid: 'user-1',
      displayName: 'محمد علي صالح العمري',
      usernameNationalId: '1234567890',
    );
    final peek = FastLoginService.peekResumeAccount();
    expect(peek, isNotNull);
    expect(peek!.displayName, 'محمد علي صالح العمري');
    expect(peek.username, '1234567890');
  });

  test('enabling quick login selects it for the next inactivity lock', () async {
    SharedPreferences.setMockInitialValues({
      'login_prefer_password_surface': true,
      'last_auth_entry_route': '/login',
      'last_login_method': 'password',
    });

    await FastLoginService.setPinEnabled(true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_auth_entry_route'), '/fastLogin');
    expect(prefs.getString('last_login_method'), 'pin');
    expect(prefs.getBool('login_prefer_password_surface'), isNull);
  });
}
