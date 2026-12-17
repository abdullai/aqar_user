import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqar_user/widgets/app_page_close_button.dart';

void main() {
  testWidgets('close X sits at the start edge in RTL and LTR', (tester) async {
    Future<void> pumpDir(TextDirection dir) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: dir,
            child: Scaffold(
              body: SizedBox(
                width: 320,
                height: 80,
                child: AppPageCloseButton.startCorner(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpDir(TextDirection.ltr);
    final ltrX = tester.getTopLeft(find.byType(AppPageCloseButton)).dx;

    await pumpDir(TextDirection.rtl);
    final rtlX = tester.getTopLeft(find.byType(AppPageCloseButton)).dx;

    expect(ltrX, lessThan(rtlX));
  });

  testWidgets('default close pops only the overlay, not the shell',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: AppPageCloseButton(),
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(AppPageCloseButton), findsOneWidget);

    await tester.tap(find.byType(AppPageCloseButton));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.byType(AppPageCloseButton), findsNothing);
  });

  testWidgets('default close pops the current nested route, not its parent',
      (tester) async {
    final nestedKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Text('Dashboard shell'),
              Expanded(
                child: Navigator(
                  key: nestedKey,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: Text('Nested base'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    nestedKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          body: AppPageCloseButton(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppPageCloseButton));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard shell'), findsOneWidget);
    expect(find.text('Nested base'), findsOneWidget);
    expect(find.byType(AppPageCloseButton), findsNothing);
  });

  testWidgets('close on a payment summary leaves the plans page under it',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Navigator(
            key: navKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/dashboard/root'),
              builder: (_) => const Scaffold(body: Text('Home tab')),
            ),
          ),
        ),
      ),
    );

    navKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/dashboard/subscriptions'),
        builder: (_) => const Scaffold(body: Text('Plans')),
      ),
    );
    await tester.pumpAndSettle();

    navKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/subscriptions/checkout'),
        builder: (context) => Scaffold(
          appBar: AppBar(
            leading: const AppPageCloseButton(),
          ),
          body: const Text('Payment summary'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payment summary'), findsOneWidget);

    await tester.tap(find.byType(AppPageCloseButton));
    await tester.pumpAndSettle();

    expect(find.text('Plans'), findsOneWidget);
    expect(find.text('Payment summary'), findsNothing);
    expect(find.text('Home tab'), findsNothing);
  });

  testWidgets('leadingOf is hidden on the shell and shown on an overlay',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(
              leading: AppPageCloseButton.leadingOf(context),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AppPageCloseButton), findsNothing);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(
              leading: AppPageCloseButton.leadingOf(context),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppPageCloseButton), findsOneWidget);
  });
}
