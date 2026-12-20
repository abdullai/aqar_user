Future<bool> requestBrowserAlertPermission() async => false;

bool browserAlertsSupported() => false;

String browserAlertsPermission() => 'default';

bool browserAlertsGranted() => false;

bool browserTabHidden() => false;

void showBrowserAlert({
  required String title,
  required String body,
  required String tag,
}) {}

void setBrowserUnreadBadge(int count) {}
