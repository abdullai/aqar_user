// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

const _key = 'aqar_runtime_unlocked';

/// يبقى داخل التبويب بعد إعادة التحميل، ويُمسح عند الخروج أو انتهاء المهلة.
Future<bool> readRuntimeUnlockFlag() async {
  try {
    return html.window.sessionStorage[_key] == '1';
  } catch (_) {
    return false;
  }
}

Future<void> writeRuntimeUnlockFlag(bool unlocked) async {
  try {
    if (unlocked) {
      html.window.sessionStorage[_key] = '1';
    } else {
      html.window.sessionStorage.remove(_key);
    }
  } catch (_) {}
}
