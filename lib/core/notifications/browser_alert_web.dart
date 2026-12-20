// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

String? _baseTitle;

bool browserAlertsSupported() => html.Notification.supported;

String browserAlertsPermission() => html.Notification.permission ?? 'default';

Future<bool> requestBrowserAlertPermission() async {
  try {
    if (!html.Notification.supported) return false;
    final result = await html.Notification.requestPermission();
    return result == 'granted';
  } catch (_) {
    return false;
  }
}

bool browserAlertsGranted() {
  try {
    return html.Notification.supported &&
        html.Notification.permission == 'granted';
  } catch (_) {
    return false;
  }
}

bool browserTabHidden() {
  try {
    return html.document.visibilityState == 'hidden';
  } catch (_) {
    return false;
  }
}

void showBrowserAlert({
  required String title,
  required String body,
  required String tag,
}) {
  try {
    if (!browserAlertsGranted()) return;
    html.Notification(title, body: body, tag: tag);
  } catch (_) {}
}

void setBrowserUnreadBadge(int count) {
  try {
    _baseTitle ??= html.document.title;
    final base = (_baseTitle ?? '').trim().isEmpty ? 'موثوق لاين' : _baseTitle!;
    html.document.title = count > 0 ? '($count) $base' : base;
  } catch (_) {}
}
