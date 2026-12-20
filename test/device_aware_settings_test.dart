import 'package:aqar_user/core/haptics/app_haptics.dart';
import 'package:aqar_user/core/settings/device_aware_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads and updates alert and haptic preferences', () async {
    SharedPreferences.setMockInitialValues({
      'alerts_master_enabled': false,
      'alerts_quiet_mode': true,
      'haptics_enabled': false,
    });
    final settings = DeviceAwareSettings.instance;
    await settings.load();
    expect(settings.alertsMaster, isFalse);
    expect(settings.quietMode, isTrue);
    expect(settings.haptics, isFalse);
    expect(AppHaptics.enabled, isFalse);

    var notifications = 0;
    void listener() => notifications++;
    settings.addListener(listener);
    addTearDown(() => settings.removeListener(listener));
    await settings.setHaptics(true);
    await settings.setAlertsMaster(true);
    expect(settings.haptics, isTrue);
    expect(AppHaptics.enabled, isTrue);
    expect(settings.alertsMaster, isTrue);
    expect(notifications, 2);
  });
}
