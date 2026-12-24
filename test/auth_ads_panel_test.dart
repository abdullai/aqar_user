import 'dart:convert';

import 'package:aqar_user/widgets/auth_ads_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var rows = <Map<String, dynamic>>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      anonKey: 'test',
      accessToken: () async => null,
      debug: false,
      httpClient: MockClient((request) async {
        final data = request.url.path.endsWith('/ads') ? rows : [];
        return http.Response(jsonEncode(data), 200,
            headers: {'content-type': 'application/json'}, request: request);
      }),
    );
  });

  List<Map<String, dynamic>> ads(int count) => List.generate(
        count,
        (i) => {
          'id': '$i',
          'title_en': 'Ad $i',
          'title_ar': 'إعلان $i',
          'subtitle_en': 'Description $i',
          'subtitle_ar': 'وصف $i',
          'link_url': 'https://example.com',
        },
      );

  Future<void> showPanel(WidgetTester tester, {bool isAr = false}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthAdsPanel(isAr: isAr)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('empty and single ad have no carousel controls', (tester) async {
    rows = [];
    await showPanel(tester);
    expect(find.text('From the platform'), findsOneWidget);
    expect(find.byTooltip('Previous ad'), findsNothing);
    expect(find.byTooltip('Next ad'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    rows = ads(1);
    await showPanel(tester);
    expect(find.text('Ad 0'), findsOneWidget);
    expect(find.byTooltip('Previous ad'), findsNothing);
    expect(find.byTooltip('Next ad'), findsNothing);
  });

  testWidgets('controls wrap and automatic rotation continues', (tester) async {
    rows = ads(3);
    await showPanel(tester);
    final previous = find.byTooltip('Previous ad');
    final next = find.byTooltip('Next ad');
    final semantics = tester.ensureSemantics();
    await tester.ensureVisible(previous);
    expect(tester.getCenter(previous).dx, lessThan(tester.getCenter(next).dx));
    expect(
        find.descendant(
            of: previous, matching: find.byIcon(Icons.chevron_left)),
        findsOneWidget);
    expect(
        tester.getSemantics(previous),
        matchesSemantics(
          tooltip: 'Previous ad',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ));
        semantics.dispose();
    await tester.tap(previous);
    await tester.pump();
    expect(find.text('Ad 2'), findsOneWidget);
    await tester.tap(next);
    await tester.pump();
    expect(find.text('Ad 0'), findsOneWidget);
    await tester.tap(next);
    await tester.pump();
    expect(find.text('Ad 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Ad 2'), findsOneWidget);
  });

  testWidgets('poll refresh removes controls when only one ad remains',
      (tester) async {
    rows = ads(2);
    await showPanel(tester);
    await tester.ensureVisible(find.byTooltip('Next ad'));
    await tester.tap(find.byTooltip('Next ad'));
    await tester.pump();
    rows = ads(1);
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(find.text('Ad 0'), findsOneWidget);
    expect(find.byTooltip('Next ad'), findsNothing);
  });

  testWidgets('Arabic controls are localized and directionally mirrored',
      (tester) async {
    rows = ads(2);
    await showPanel(tester, isAr: true);
    final previous = find.byTooltip('الإعلان السابق');
    final next = find.byTooltip('الإعلان التالي');
    await tester.ensureVisible(previous);
    expect(
        tester.getCenter(previous).dx, greaterThan(tester.getCenter(next).dx));
    expect(
        find.descendant(
            of: previous, matching: find.byIcon(Icons.chevron_right)),
        findsOneWidget);
    expect(find.descendant(of: next, matching: find.byIcon(Icons.chevron_left)),
        findsOneWidget);
    await tester.tap(next);
    await tester.pump();
    expect(find.text('إعلان 1'), findsOneWidget);
  });

  testWidgets('short panel scrolls to controls without covering ad content',
      (tester) async {
    rows = ads(2);
    tester.view.physicalSize = const Size(500, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await showPanel(tester);
    final action = find.text('Learn more');
    final next = find.byTooltip('Next ad');
    expect(tester.getRect(next).top,
        greaterThanOrEqualTo(tester.getRect(action).bottom));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pump();
    expect(find.text('Ad 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
