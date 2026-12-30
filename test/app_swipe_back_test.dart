import 'package:aqar_user/core/gestures/app_gesture_preferences.dart';
import 'package:aqar_user/core/gestures/app_swipe_back.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _nav = GlobalKey<NavigatorState>();

Future<void> _pumpWithPage(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: _nav,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: AppSwipeBackHost(navigatorKey: _nav, child: child!),
    ),
    home: const Scaffold(body: Text('home')),
  ));
  _nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
  await tester.pumpAndSettle();
}

Future<void> _swipe(WidgetTester tester, double dx) async {
  await tester.dragFrom(const Offset(400, 300), Offset(dx, 0));
  await tester.pumpAndSettle();
}

const _page = Scaffold(body: Center(child: Text('details')));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppGesturePreferences.swipeBack.value = true;
    AppGesturePreferences.edgeOnly.value = false;
  });

  final phone = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('right-to-left swipe closes one layer and stops at home',
      (tester) async {
    await _pumpWithPage(tester, _page);
    await _swipe(tester, 200);
    expect(find.text('details'), findsOneWidget);
    await _swipe(tester, -200);
    expect(find.text('details'), findsNothing);
    await _swipe(tester, -200);
    expect(find.text('home'), findsOneWidget);
  }, variant: phone);

  testWidgets('swipe closes a popup and keeps the page under it',
      (tester) async {
    await _pumpWithPage(tester, _page);
    showModalBottomSheet<void>(
      context: _nav.currentContext!,
      builder: (_) => const SizedBox(height: 500, child: Text('sheet')),
    );
    await tester.pumpAndSettle();
    await _swipe(tester, -200);
    expect(find.text('sheet'), findsNothing);
    expect(find.text('details'), findsOneWidget);
  }, variant: phone);

  testWidgets('first tab of a TabBarView goes back, later tabs change tab',
      (tester) async {
    await _pumpWithPage(
      tester,
      const DefaultTabController(
        length: 2,
        initialIndex: 1,
        child: Scaffold(
          body: TabBarView(children: [Text('first'), Text('second')]),
        ),
      ),
    );
    await _swipe(tester, -500);
    expect(find.text('first'), findsOneWidget);
    await _swipe(tester, -500);
    expect(find.text('home'), findsOneWidget);
  }, variant: phone);

  testWidgets('touch screens of any platform swipe back, mouse drags do not',
      (tester) async {
    await _pumpWithPage(tester, _page);
    await tester.dragFrom(
      const Offset(400, 300),
      const Offset(-300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('details'), findsOneWidget);
    await _swipe(tester, -200);
    expect(find.text('details'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('disabled gesture does nothing', (tester) async {
    await AppGesturePreferences.setSwipeBackEnabled(false);
    await _pumpWithPage(tester, _page);
    await _swipe(tester, -200);
    await tester.dragFrom(const Offset(795, 300), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('details'), findsOneWidget);
  }, variant: phone);
}
