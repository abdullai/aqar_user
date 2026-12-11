import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aqar_user/core/navigation/safe_overlay_pop.dart';
import 'package:aqar_user/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('closing details opened above shorts returns to shorts then the tab',
      (tester) async {
    final openShorts = UniqueKey();
    final openDetails = UniqueKey();
    final closeDetails = UniqueKey();
    final closeShorts = UniqueKey();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightThemeFor(const Color(0xFF0F766E)),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: openShorts,
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: '/dashboard/shorts'),
                    builder: (shortsContext) => Scaffold(
                      appBar: AppBar(
                        title: const Text('Shorts'),
                        actions: [
                          TextButton(
                            key: openDetails,
                            onPressed: () {
                              Navigator.of(shortsContext).push<void>(
                                MaterialPageRoute<void>(
                                  settings: const RouteSettings(
                                    name: '/listing/details',
                                  ),
                                  builder: (detailsContext) => Scaffold(
                                    appBar: AppBar(
                                      title: const Text('Details'),
                                    ),
                                    body: TextButton(
                                      key: closeDetails,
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
                        ],
                      ),
                      body: TextButton(
                        key: closeShorts,
                        onPressed: () => SafeOverlayPop.pop(shortsContext),
                        child: const Text('Close shorts'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('My requests tab'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(openShorts));
    await tester.pumpAndSettle();
    expect(find.text('Shorts'), findsOneWidget);

    await tester.tap(find.byKey(openDetails));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsWidgets);

    await tester.tap(find.byKey(closeDetails));
    await tester.pumpAndSettle();
    expect(find.text('Shorts'), findsOneWidget);
    expect(find.text('My requests tab'), findsNothing);

    await tester.tap(find.byKey(closeShorts));
    await tester.pumpAndSettle();
    expect(find.text('My requests tab'), findsOneWidget);
    expect(find.text('Shorts'), findsNothing);
  });
}
