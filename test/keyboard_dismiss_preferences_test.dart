import 'package:aqar_user/core/gestures/keyboard_dismiss_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a pending load cannot overwrite a newer choice', () async {
    SharedPreferences.setMockInitialValues({
      KeyboardDismissPreferences.key: true,
    });

    final load = KeyboardDismissPreferences.loadFromPrefs();
    final save = KeyboardDismissPreferences.setDismissOnDrag(false);
    await Future.wait([load, save]);

    expect(KeyboardDismissPreferences.dismissOnDrag, isFalse);
    await KeyboardDismissPreferences.loadFromPrefs();
    expect(KeyboardDismissPreferences.dismissOnDrag, isFalse);
  });
}
