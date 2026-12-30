import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aqar_user/widgets/smart_add_button.dart';

void main() {
  test('quick-add stays reachable while the bottom bar is visible', () {
    final src = File('lib/screens/user_dashboard.ui.dart').readAsStringSync();
    final start = src.indexOf('floatingActionButton:');
    final end = src.indexOf('? ValueListenableBuilder<bool>(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final visibility =
        src.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');

    expect(visibility, isNot(contains('_dashboardChromeVisible')));
    for (final guard in [
      '_showBottomNavAddSlot &&',
      'MediaQuery.viewInsetsOf(context).bottom < 80 &&',
      '!_showDashboardOnboarding &&',
      '!_savedSearchesOpen &&',
      '!_shortsRouteOpen &&',
      '!_dashboardMapRouteOpen &&',
      '!bodyNavCanPop',
    ]) {
      expect(visibility, contains(guard));
    }
  });

  testWidgets('label shows, collapses, and returns on the next home visit',
      (tester) async {
    var taps = 0;
    Widget host(Object token, {bool wide = false}) => MaterialApp(
          home: Scaffold(
            floatingActionButton: SmartAddButton(
              isAr: false,
              wide: wide,
              peekToken: token,
              onPressed: () => taps++,
            ),
          ),
        );

    await tester.pumpWidget(host(0));
    expect(find.text('Add'), findsOneWidget);

    await tester.pump(SmartAddButton.peek);
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsNothing);

    await tester.tap(find.byIcon(Icons.add_rounded));
    expect(taps, 1);

    await tester.pumpWidget(host(1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Add'), findsOneWidget);

    await tester.pumpWidget(host(1, wide: true));
    await tester.pump(SmartAddButton.peek);
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
  });
}
