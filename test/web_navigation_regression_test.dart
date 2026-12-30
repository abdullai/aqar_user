import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('browser forward replay does not hold navigation in replay mode', () {
    final src =
        File('lib/core/navigation/web_in_app_nav.dart').readAsStringSync();

    expect(src.contains('await root.push(route)'), isFalse);
    expect(src.contains('await n.push(route)'), isFalse);
    expect(src.contains('unawaited(root.push(route))'), isTrue);
    expect(src.contains('unawaited(n.push(route))'), isTrue);
  });

  test('programmatic history back is matched by its target entry', () {
    final src = File('lib/core/navigation/web_in_app_history_web.dart')
        .readAsStringSync();

    expect(src.contains('_programmaticBackTarget == i'), isTrue);
    expect(src.contains('_ignoreCount'), isFalse);
    expect(
        src.contains('_idx = 1;\n      webInAppHistoryTrapLeaving();'), isTrue);
  });

  test('browser history pops are not resynced as programmatic closes', () {
    final src =
        File('lib/core/navigation/web_in_app_nav.dart').readAsStringSync();
    final notePopStart = src.indexOf('static void notePop(');
    final historyCheck = src.indexOf('if (_fromHistory)', notePopStart);
    final programmaticCheck =
        src.indexOf('if (ProgrammaticPopGuard.isActive)', notePopStart);

    expect(notePopStart, isNonNegative);
    expect(historyCheck, greaterThan(notePopStart));
    expect(programmaticCheck, greaterThan(historyCheck));
  });

  test('history back on web does not push a second dashboard', () {
    final src = File('lib/main.dart').readAsStringSync();
    final start = src.indexOf('didPushRouteInformation(');

    expect(start, isNonNegative);
    expect(src.substring(start, start + 120), contains('kIsWeb;'));
  });

  test('map picker routes are excluded from browser history syncing', () {
    final src =
        File('lib/core/navigation/web_in_app_nav.dart').readAsStringSync();

    expect(src.contains("route.settings.name == '/map-picker'"), isTrue);
    expect(
      src.contains("route.settings.name == '/national-address-picker'"),
      isTrue,
    );
    expect(src.split('_bypassesHistory(route)').length - 1, 2);
  });

  test('national address confirmation does not pop its parent form', () {
    final src = File('lib/screens/national_address_picker_screen.dart')
        .readAsStringSync();

    expect(src.contains("static const routeName = '/national-address-picker'"),
        isTrue);
    expect(src.contains('WebInAppNav.runProgrammaticPop('), isTrue);
    expect(src.contains('Navigator.of(context).pop('), isTrue);
    expect(src.contains('onSubmitted: (_) => _submitSearch()'), isTrue);
  });

  test('map close confirms and copies coordinates and address', () {
    final picker = File('lib/screens/national_address_picker_screen.dart')
        .readAsStringSync();
    final confirmStart = picker.indexOf('void _confirmSelection()');
    final confirmEnd = picker.indexOf('@override', confirmStart);
    final confirm = picker.substring(confirmStart, confirmEnd);
    final listing =
        File('lib/screens/add_property_page.dart').readAsStringSync();
    final applyStart = listing.indexOf('Future<void> _openMapPicker(');
    final applyEnd =
        listing.indexOf('Future<void> _fillLocationFromNearest()', applyStart);
    final apply = listing.substring(applyStart, applyEnd);

    expect(picker.contains('onPressed: _confirmSelection'), isTrue);
    expect(picker.contains('_scheduleReverseGeocode(_center);'), isTrue);
    expect(picker.contains('!_loadingAddress'), isTrue);
    expect(picker.contains('!_searching'), isTrue);
    expect(confirm.contains('Navigator.of(context).pop('), isTrue);
    expect(confirm.contains('address.copyWith('), isTrue);
    expect(confirm.contains('latitude: _center.latitude'), isTrue);
    expect(confirm.contains('longitude: _center.longitude'), isTrue);
    expect(apply.contains('if (!mounted || res == null) return;'), isTrue);
    expect(apply.contains('_latCtrl.text = lat.toStringAsFixed(6)'), isTrue);
    expect(apply.contains('_lngCtrl.text = lng.toStringAsFixed(6)'), isTrue);
    expect(apply.contains('_nationalAddressCode.text = res.shortAddress!'),
        isTrue);
    expect(apply.contains('_addressLine.text = res.street!'), isTrue);
    expect(apply.contains('_applyResolvedLocation('), isTrue);
  });

  test('location map requires an explicit user action', () {
    final listing =
        File('lib/screens/add_property_page.dart').readAsStringSync();
    final advanceStart = listing.indexOf('void _wizardNext()');
    final advanceEnd =
        listing.indexOf('Widget _buildPropertyFormSlice', advanceStart);
    final advance = listing.substring(advanceStart, advanceEnd);
    final oldPicker =
        File('lib/screens/map_picker_page.dart').readAsStringSync();
    final closeStart = oldPicker.indexOf('leading: AppPageCloseButton(');
    final closeEnd = oldPicker.indexOf('title: Text(isAr', closeStart);
    final close = oldPicker.substring(closeStart, closeEnd);

    expect(advanceStart, isNonNegative);
    expect(advance, isNot(contains('_openMapPicker')));
    expect(close, isNot(contains('onPressed: _confirm')));
  });

  test('settings and embedded payments close to their parent section', () {
    final settings = File('lib/screens/settings_page.dart').readAsStringSync();
    final settingsCloseStart = settings.indexOf('void _closeSettingsPage()');
    final settingsCloseEnd =
        settings.indexOf('Widget _webSettingsTabs', settingsCloseStart);
    final settingsClose =
        settings.substring(settingsCloseStart, settingsCloseEnd);
    final desk =
        File('lib/screens/owner_individual_desk_page.dart').readAsStringSync();

    expect(
        settingsClose
            .contains('_useCompactSettingsHub && _mobileDetail != null'),
        isTrue);
    expect(settingsClose.contains('_mobileDetail = null'), isTrue);
    expect(settings.contains('onPressed: _closeSettingsPage'), isTrue);
    expect(desk.contains('_tab.animateTo(_previousTabIndex)'), isTrue);
    expect(desk.contains('onClose: _closePaymentsTab'), isTrue);
    // التبويب السابق يبقى حيّاً عند الإغلاق.
    expect(desk.contains('IndexedStack('), isTrue);
    expect(desk.contains('_KeepAliveTab(child: child)'), isTrue);
  });

  test('dashboard close only pops an open route, not a different tab', () {
    final src = File('lib/screens/user_dashboard.ui.dart').readAsStringSync();
    final popRouteStart = src.indexOf('bool _popDashboardBodyRoute()');
    final backHandlerStart =
        src.indexOf('bool _handleDashboardBack()', popRouteStart);

    expect(popRouteStart, isNonNegative);
    expect(backHandlerStart, greaterThan(popRouteStart));
    final closeHandler = src.substring(popRouteStart, backHandlerStart);
    expect(closeHandler.contains('bodyNav.pop()'), isTrue);
    expect(closeHandler.contains('_tabIndex = 0'), isFalse);
    final backHandlerEnd =
        src.indexOf('void _returnToPreviousDashboardTab()', backHandlerStart);
    final backHandler = src.substring(backHandlerStart, backHandlerEnd);
    expect(backHandler.contains('_returnToPreviousDashboardTab()'), isFalse);
    expect(backHandler.contains('_tabIndex = 0'), isFalse);
  });

  test('returning from external map keeps the current dashboard tab', () {
    final src = File('lib/screens/user_dashboard.ui.dart').readAsStringSync();
    final start = src.indexOf('void _returnFromExactMapLocation()');
    final end = src.indexOf('Future<void> _openSupportHubOverlay()', start);
    final handler = src.substring(start, end);

    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    expect(handler.contains('_popDashboardBodyRoute()'), isTrue);
    expect(handler.contains('_tabIndex = 0'), isFalse);
    expect(handler.contains('_webVisitedTabs.add(0)'), isFalse);
  });

  test('cancelled dashboard tab change restores the prior selection', () {
    final src = File('lib/screens/user_dashboard.ui.dart').readAsStringSync();
    final start = src.indexOf('void _onDashboardBottomNavSelected(');
    final end = src.indexOf('void _applyDashboardBottomNavSelection(', start);
    final handler = src.substring(start, end);

    expect(start, isNonNegative);
    expect(handler.contains('final tabBeforeSelection = _tabIndex;'), isTrue);
    expect(handler.contains('_tabIndex = tabBeforeSelection;'), isTrue);
    expect(handler.contains('_userChoseDashboardTab = false;'), isTrue);
  });

  test('map discovery keeps its route beneath opened property details', () {
    final src =
        File('lib/screens/user_dashboard.actions.dart').readAsStringSync();

    expect(src.contains('_dashboardBodyNavKey.currentState?.pop();'), isFalse);
    expect(
        src.contains(
            'onOpenProperty: (p) {\n            unawaited(_openDetails(p));'),
        isTrue);
    expect(
        src.contains(
            'onOpenRequest: (r) {\n            _openMarketRequestDetail(r);'),
        isTrue);
  });

  test('mobile viewport restoration does not freeze stale pixel heights', () {
    final src = File('web/index.html').readAsStringSync();

    expect(src.contains('document.documentElement.style.height = h'), isFalse);
    expect(
        src.contains('window.addEventListener("scroll", pinViewport'), isFalse);
    expect(
        src.contains('visualViewport.addEventListener("scroll", pinViewport)'),
        isFalse);
    expect(src.contains('min-height: 100dvh;'), isTrue);
  });

  test('login and blocking overlay are replaced in one navigation action', () {
    final src = File('lib/screens/login_screen.dart').readAsStringSync();
    final verifyRoute = src.indexOf("name: '/verify'");
    final replaceStack =
        src.lastIndexOf('navigator.pushAndRemoveUntil(', verifyRoute);

    expect(verifyRoute, isNonNegative);
    expect(replaceStack, isNonNegative);
    expect(src.indexOf('dismissLoginOverlay();', verifyRoute), isNegative);
  });
}
