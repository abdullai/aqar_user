/// أثناء التحقق من كلمة المرور الحالية وتحديثها لا يُعاد بناء بوابة الدخول
/// ولا تُفتح شاشة رمز التحقق. الجلسة الحالية تبقى حتى يختار المستخدم.
abstract final class PasswordChangeHold {
  static int _depth = 0;

  static bool get active => _depth > 0;

  static void begin() => _depth++;

  static void end() {
    if (_depth > 0) _depth--;
  }
}
