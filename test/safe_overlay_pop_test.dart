import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aqar_user/core/navigation/safe_overlay_pop.dart';
import 'package:aqar_user/core/navigation/programmatic_pop_guard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    SafeOverlayPop.popNested = null;
    SafeOverlayPop.canPopNested = null;
  });

  testWidgets('close does not switch tabs when there is no previous route',
      (tester) async {
    BuildContext? pageContext;
    var nestedPopCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            pageContext = context;
            return const Scaffold(body: Text('Current tab'));
          },
        ),
      ),
    );

    SafeOverlayPop.canPopNested = () => false;
    SafeOverlayPop.popNested = () {
      nestedPopCalls++;
      return true;
    };

    expect(SafeOverlayPop.pop(pageContext!), isFalse);
    expect(
      SafeOverlayPop.popLayer(nested: Navigator.of(pageContext!)),
      isFalse,
    );
    expect(nestedPopCalls, 0);
    expect(find.text('Current tab'), findsOneWidget);
  });

  testWidgets('close returns to the actual previous route under the pop guard',
      (tester) async {
    final observer = _ProgrammaticPopObserver();
    final openKey = UniqueKey();
    final closeKey = UniqueKey();

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [observer],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: openKey,
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => Builder(
                      builder: (routeContext) => Scaffold(
                        body: TextButton(
                          key: closeKey,
                          onPressed: () => SafeOverlayPop.pop(routeContext),
                          child: const Text('Close'),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(openKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(closeKey));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
    expect(observer.programmaticPopWasActive, isTrue);
  });

  test('close ignores a stale home tab while the opened tab stays pinned', () {
    final writes = <int>[];
    DashboardReturnMemory.writeTab = writes.add;
    DashboardReturnMemory.readTab = () => 2;
    final openedFromSubmissions = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/dashboard/property-map'),
      builder: (_) => const SizedBox.shrink(),
    );
    final staleHome = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/listing/details'),
      builder: (_) => const SizedBox.shrink(),
    );
    DashboardReturnMemory.pin(2);
    DashboardReturnMemory.attach(openedFromSubmissions);
    DashboardReturnMemory.readTab = () => 0;
    DashboardReturnMemory.attach(staleHome);

    DashboardReturnMemory.restoreRoute(staleHome);
    expect(writes, isEmpty);

    DashboardReturnMemory.restoreRoute(openedFromSubmissions);
    expect(writes, [2]);

    DashboardReturnMemory.clearPin();
    DashboardReturnMemory.writeTab = null;
    DashboardReturnMemory.readTab = null;
  });

  testWidgets('close removes only the page on top', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (mapContext) => Scaffold(
                      body: TextButton(
                        onPressed: () {
                          Navigator.of(mapContext).push<void>(
                            MaterialPageRoute<void>(
                              builder: (detailsContext) => Scaffold(
                                body: TextButton(
                                  onPressed: () =>
                                      SafeOverlayPop.pop(detailsContext),
                                  child: const Text('Close details'),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('Open details'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open map'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open map'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close details'));
    await tester.pumpAndSettle();

    expect(find.text('Open details'), findsOneWidget);
    expect(find.text('Close details'), findsNothing);
    expect(find.text('Open map'), findsNothing);

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.text('Close details'), findsOneWidget);
  });

  test('place restore returns the opened tab and ignores a home place', () {
    final places = <DashboardReturnPlace>[];
    DashboardReturnMemory.writePlace = places.add;
    DashboardReturnMemory.readPlace = () => const DashboardReturnPlace(
          tab: 1,
          role: 2,
          owner: 3,
          marketer: 1,
        );
    final fromMyPage = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/listing/details'),
      builder: (_) => const SizedBox.shrink(),
    );
    DashboardReturnMemory.pin(1);
    DashboardReturnMemory.attach(fromMyPage);
    DashboardReturnMemory.restoreRoute(fromMyPage);
    expect(places, hasLength(1));
    expect(places.single.tab, 1);
    expect(places.single.role, 2);
    expect(places.single.owner, 3);
    expect(places.single.marketer, 1);

    final staleHome = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/listing/details-home'),
      builder: (_) => const SizedBox.shrink(),
    );
    DashboardReturnMemory.readPlace = () => const DashboardReturnPlace(tab: 0);
    DashboardReturnMemory.attach(staleHome);
    DashboardReturnMemory.restoreRoute(staleHome);
    expect(places, hasLength(1));

    DashboardReturnMemory.clearPin();
    DashboardReturnMemory.writePlace = null;
    DashboardReturnMemory.readPlace = null;
  });
}

class _ProgrammaticPopObserver extends NavigatorObserver {
  bool programmaticPopWasActive = false;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    programmaticPopWasActive = ProgrammaticPopGuard.isActive;
  }
}
