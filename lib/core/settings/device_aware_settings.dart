import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../gestures/keyboard_dismiss_preferences.dart';
import '../haptics/app_haptics.dart';
import '../notifications/alert_preferences.dart';
import '../notifications/browser_alert.dart';
import '../notifications/chat_message_sound.dart';
import '../notifications/in_app_notification_sound.dart';
import '../platform/viewport_scroll_policy.dart';

enum DeviceSurface { web, android, ios, desktop }

enum DevicePermissionState { granted, denied, unknown, unsupported }

/// مرجع واحد لتفضيلات التنبيه والصوت والكيبورد مع أذونات النظام وقدرات المنصة.
class DeviceAwareSettings extends ChangeNotifier {
  DeviceAwareSettings._();

  static final DeviceAwareSettings instance = DeviceAwareSettings._();

  DeviceSurface surface = DeviceSurface.desktop;
  bool mobileWeb = false;
  DevicePermissionState notificationPermission = DevicePermissionState.unknown;
  bool alertsMaster = true;
  bool quietMode = false;
  bool browserAlerts = false;
  bool chatAlerts = true;
  bool alertSound = true;
  bool chatSound = true;
  bool haptics = true;
  bool keyboardDismissOnDrag = true;
  bool supportsBrowserNotifications = false;
  bool supportsSystemNotifications = false;
  bool supportsHaptics = false;
  bool supportsSoftKeyboard = false;

  Future<void> load() async {
    await AlertPreferences.loadFromPrefs();
    await KeyboardDismissPreferences.loadFromPrefs();
    final prefs = await SharedPreferences.getInstance();
    AppHaptics.enabled = prefs.getBool(AppConfig.prefHapticsEnabledKey) ?? true;
    _readPrefs();
    _readPlatform();
    await refreshPermissions();
  }

  Future<void> refreshPermissions() async {
    _readPlatform();
    notificationPermission = await _readNotificationPermission();
    notifyListeners();
  }

  void syncFromMemory() {
    _readPrefs();
    _readPlatform();
    notifyListeners();
  }

  Future<void> setAlertsMaster(bool value) async {
    await AlertPreferences.setMasterEnabled(value);
    syncFromMemory();
  }

  Future<void> setQuietMode(bool value) async {
    await AlertPreferences.setQuietMode(value);
    syncFromMemory();
  }

  Future<void> setBrowserAlerts(bool value) async {
    await AlertPreferences.setBrowserAlertsEnabled(value);
    syncFromMemory();
  }

  Future<void> setChatAlerts(bool value) async {
    await AlertPreferences.setChatAlertsEnabled(value);
    syncFromMemory();
  }

  Future<void> setAlertSound(bool value) async {
    await InAppNotificationSoundPrefs.setEnabled(value);
    syncFromMemory();
  }

  Future<void> setChatSound(bool value) async {
    await ChatMessageSoundPrefs.setEnabled(value);
    syncFromMemory();
  }

  Future<void> setHaptics(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConfig.prefHapticsEnabledKey, value);
    AppHaptics.enabled = value;
    syncFromMemory();
  }

  Future<void> setKeyboardDismissOnDrag(bool value) async {
    await KeyboardDismissPreferences.setDismissOnDrag(value);
    syncFromMemory();
  }

  void _readPrefs() {
    alertsMaster = AlertPreferences.masterEnabled;
    quietMode = AlertPreferences.quietMode;
    browserAlerts = AlertPreferences.browserAlertsEnabled;
    chatAlerts = AlertPreferences.chatAlertsEnabled;
    alertSound = InAppNotificationSoundPrefs.isEnabled;
    chatSound = ChatMessageSoundPrefs.isEnabled;
    haptics = AppHaptics.enabled;
    keyboardDismissOnDrag = KeyboardDismissPreferences.dismissOnDrag;
  }

  void _readPlatform() {
    mobileWeb = ViewportScrollPolicy.isMobileWebUserAgent();
    if (kIsWeb) {
      surface = DeviceSurface.web;
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      surface = DeviceSurface.android;
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      surface = DeviceSurface.ios;
    } else {
      surface = DeviceSurface.desktop;
    }
    supportsBrowserNotifications = kIsWeb && browserAlertsSupported();
    supportsSystemNotifications = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    supportsHaptics = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    supportsSoftKeyboard = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<DevicePermissionState> _readNotificationPermission() async {
    if (kIsWeb) {
      try {
        if (!supportsBrowserNotifications) {
          return DevicePermissionState.unsupported;
        }
        return switch (browserAlertsPermission()) {
          'granted' => DevicePermissionState.granted,
          'denied' => DevicePermissionState.denied,
          _ => DevicePermissionState.unknown,
        };
      } catch (_) {
        return DevicePermissionState.unknown;
      }
    }
    if (!supportsSystemNotifications) {
      return DevicePermissionState.unsupported;
    }
    try {
      final status = await Permission.notification.status;
      if (status.isGranted || status.isLimited || status.isProvisional) {
        return DevicePermissionState.granted;
      }
      if (status.isDenied ||
          status.isPermanentlyDenied ||
          status.isRestricted) {
        return DevicePermissionState.denied;
      }
      return DevicePermissionState.unknown;
    } catch (_) {
      return DevicePermissionState.unknown;
    }
  }
}

/// يحدّث الإعدادات المترابطة عند عودة التطبيق حتى تعكس إذن النظام الحالي.
class DeviceAwareSettingsHost extends StatefulWidget {
  const DeviceAwareSettingsHost({super.key, required this.child});

  final Widget child;

  @override
  State<DeviceAwareSettingsHost> createState() =>
      _DeviceAwareSettingsHostState();
}

class _DeviceAwareSettingsHostState extends State<DeviceAwareSettingsHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      DeviceAwareSettings.instance.refreshPermissions();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
