import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('password screen keeps the bank button order and copy', () {
    final login = File('lib/screens/login_screen.dart').readAsStringSync();
    final forgotCall = login.indexOf('_buildForgotRememberRow(t: t)');
    final actionsCall = login.indexOf('_loginActionRows(t)');
    expect(forgotCall, isNonNegative);
    expect(actionsCall, greaterThan(forgotCall));

    final rows = login.indexOf('Widget _loginActionRows');
    final rowsBody =
        login.substring(rows, login.indexOf('Widget _buildForgotRememberRow'));
    expect(rowsBody, contains("label: _isAr ? 'حساب جديد' : 'New account'"));
    expect(rowsBody, contains("label: _isAr ? 'الدخول بنفاذ' : 'Nafath'"));
    expect(rowsBody, contains("label: _isAr ? 'الدخول كضيف' : 'Guest'"));

    final ops = rowsBody.indexOf('if (kIsOpsDesktopSurface)');
    final opsReturn =
        rowsBody.indexOf('return _loginActionRow(signIn, nafath);');
    final column = rowsBody.indexOf('return Column');
    expect(ops, isNonNegative);
    expect(opsReturn, greaterThan(ops));
    expect(column, greaterThan(opsReturn));
    final columnBody = rowsBody.substring(column);
    expect(columnBody.indexOf('_loginActionRow(signIn, nafath)'),
        lessThan(columnBody.indexOf("'حساب جديد'")));
    expect(columnBody.indexOf("'حساب جديد'"),
        lessThan(columnBody.indexOf("'الدخول كضيف'")));

    final passwordCase = login.indexOf('case LoginMethodKind.password:');
    final passwordBreak = login.indexOf('break;', passwordCase);
    final passwordBody = login.substring(passwordCase, passwordBreak);
    expect(passwordBody, contains('setPreferPasswordSurface(true)'));
    expect(passwordBody.contains('clearAll'), isFalse);
    expect(passwordBody.contains('_switchToAnotherUser'), isFalse);

    expect(login, contains('settleForeignDeviceLock'));
    expect(login, contains('FastLoginService.foreignLockOffer'));
    final keepDialog =
        File('lib/widgets/foreign_lock_keep_dialog.dart').readAsStringSync();
    expect(keepDialog, contains('FastLoginService.discardForeignDeviceLock'));
    expect(keepDialog, contains('FastLoginService.retainForeignDeviceLock'));
    final nafath =
        File('lib/widgets/nafath_login_sheet.dart').readAsStringSync();
    expect(nafath, contains('settleForeignDeviceLock'));
    expect(nafath, contains('stageCurrentLockSession'));
  });

  test('forgot sign-in copy is bilingual', () {
    final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
    final en = File('lib/l10n/app_en.arb').readAsStringSync();
    expect(ar, contains('"forgotUsernameOrPassword": "نسيت بيانات الدخول"'));
    expect(
        en, contains('"forgotUsernameOrPassword": "Forgot sign-in details"'));
  });

  test('fast login keypad sits under the boxes with face left of zero', () {
    final src = File('lib/screens/fast_login_screen.dart').readAsStringSync();
    final pinBranch = src.indexOf('] else if (_pinEnabled) ...[');
    final keypadCall = src.indexOf('_quickPinKeypad()', pinBranch);
    expect(src, contains('hideSystemKeyboard: true'));
    expect(keypadCall, greaterThan(pinBranch));

    final keypad = src.indexOf('Widget _quickPinKeypad()');
    final keypadBody = src.substring(keypad, src.indexOf('String _bioHint()'));
    expect(keypadBody, contains('TextDirection.ltr'));
    final zero = keypadBody.indexOf("key('0'");
    final backspace = keypadBody.lastIndexOf('Icons.backspace_outlined');
    final bio = keypadBody.indexOf('bioIcon == null');
    expect(bio, lessThan(zero));
    expect(zero, lessThan(backspace));

    final passwordCase = src.indexOf('case LoginMethodKind.password:');
    final passwordBreak = src.indexOf('break;', passwordCase);
    final passwordBody = src.substring(passwordCase, passwordBreak);
    expect(passwordBody, contains('_switchToPasswordSurface()'));
    expect(passwordBody.contains('clearAll'), isFalse);
    expect(src, contains('settleForeignDeviceLock'));
    expect(src, contains('sessionMatchesDeviceLock'));
    expect(src, contains('restoreRetainedOwnerSession'));
    expect(src, contains("loginMethod != 'password_unlock'"));
    expect(src, contains('bothBio'));
    expect(src, contains("وجه/إصبع"));
    expect(src, contains('Face/Finger'));
  });

  test('wide chrome shows labels and settings PIN keeps the system keyboard',
      () {
    final chrome = File('lib/widgets/auth_top_chrome.dart').readAsStringSync();
    expect(
      chrome,
      contains('labelsForWidth'),
    );

    final settings = File('lib/screens/settings_page.dart').readAsStringSync();
    expect(settings.contains('hideSystemKeyboard'), isFalse);

    final fields =
        File('lib/widgets/six_digit_pin_fields.dart').readAsStringSync();
    expect(fields, contains('this.hideSystemKeyboard = false'));
    expect(fields, contains('readOnly: widget.hideSystemKeyboard'));
  });

  test('wide login surfaces share platform-managed ads on the left', () {
    final login = File('lib/screens/login_screen.dart').readAsStringSync();
    final fastLogin =
        File('lib/screens/fast_login_screen.dart').readAsStringSync();
    final adsService = File('lib/services/ads_service.dart').readAsStringSync();
    final staffDesk =
        File('lib/screens/platform_staff_desk_screen.dart').readAsStringSync();

    expect(login, contains('AuthAdsPanel(isAr: _isAr)'));
    expect(fastLogin, contains('AuthAdsPanel(isAr: _isAr)'));
    final loginWide = login.substring(
      login.indexOf('if (showAdsSide) {'),
      login.indexOf('final surface = AppSurfaceScope.maybeOf(context)'),
    );
    expect(
      loginWide,
      contains('_isAr ? TextDirection.rtl : TextDirection.ltr'),
    );
    expect(
      loginWide.indexOf('child: _loginCard'),
      lessThan(loginWide.indexOf('AuthAdsPanel(isAr: _isAr)')),
    );
    final fastWideStart = fastLogin.indexOf('final isWideLayout');
    final fastWideEnd = fastLogin.indexOf('child: AuthAdsPanel', fastWideStart);
    final fastWide = fastLogin.substring(fastWideStart, fastWideEnd);
    expect(
      fastWide,
      contains('_isAr ? TextDirection.rtl : TextDirection.ltr'),
    );
    expect(
        adsService,
        contains(
            "return _fetchAds(lang: lang, placement: 'login', platformOnly: true)"));
    expect(adsService, contains('platform_ad_publications!inner(ad_id)'));
    expect(adsService, contains("query = query.eq('placement', placement)"));
    expect(adsService, contains('return width >= 980;'));
    expect(staffDesk, contains("String _adPlacement = 'login'"));
    expect(staffDesk, contains('placement: _adPlacement'));
    expect(
      File('lib/widgets/auth_ads_panel.dart').readAsStringSync(),
      contains('هدية معرفية لك'),
    );
    expect(
      File('lib/widgets/auth_ads_panel.dart').readAsStringSync(),
      contains("table: 'ads'"),
    );
    expect(
      File('lib/widgets/auth_ads_panel.dart').readAsStringSync(),
      contains('PostgresChangeEvent.all'),
    );
  });

  test('platform ads tab exposes a localized add-new action', () {
    final staffDesk =
        File('lib/screens/platform_staff_desk_screen.dart').readAsStringSync();
    final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
    final en = File('lib/l10n/app_en.arb').readAsStringSync();

    expect(staffDesk, contains('onPressed: _startNewAdDraft'));
    expect(staffDesk, contains('label: Text(l10n.opsDeskAdNew)'));
    expect(
      ar,
      contains('"opsDeskAdNew": "إضافة إعلان جديد"'),
    );
    expect(en, contains('"opsDeskAdNew": "Add new ad"'));
  });
}
