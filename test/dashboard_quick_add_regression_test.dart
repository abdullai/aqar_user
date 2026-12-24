import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('home quick-add covers side navigation and hidden bottom navigation',
      () {
    final src = File('lib/screens/user_dashboard.ui.dart').readAsStringSync();
    final start = src.indexOf('floatingActionButton:');
    final end = src.indexOf('? Builder(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final visibility =
        src.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');

    expect(
      visibility,
      contains('(useSideNav || !_bottomNavSlideVisible)'),
    );
    for (final guard in [
      '_showBottomNavAddSlot &&',
      'MediaQuery.viewInsetsOf(context).bottom < 80 &&',
      '!_showDashboardOnboarding &&',
      '!_savedSearchesOpen &&',
      '!_shortsRouteOpen &&',
      '!_dashboardMapRouteOpen &&',
      '!bodyNavCanPop &&',
      '_tabIndex == 0',
    ]) {
      expect(visibility, contains(guard));
    }
  });
}
