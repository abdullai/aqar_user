import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aqar_user/core/navigation/scroll_driven_bar_visibility.dart';

void main() {
  testWidgets('touch scrolling hides the bar and reveals it on reverse or stop',
      (tester) async {
    final emitterKey = GlobalKey<_ScrollNotificationEmitterState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScrollDrivenBarVisibility(
            bar: const Text('Navigation'),
            child: _ScrollNotificationEmitter(key: emitterKey),
          ),
        ),
      ),
    );

    expect(find.text('Navigation'), findsOneWidget);

    emitterKey.currentState!.sendTouchScroll(20);
    await tester.pump();
    expect(find.text('Navigation'), findsNothing);

    emitterKey.currentState!.sendTouchScroll(-20);
    await tester.pump();
    expect(find.text('Navigation'), findsOneWidget);

    emitterKey.currentState!.sendTouchScroll(20, end: true);
    await tester.pump();
    expect(find.text('Navigation'), findsNothing);

    await tester.pump(const Duration(milliseconds: 230));
    expect(find.text('Navigation'), findsOneWidget);
  });
}

class _ScrollNotificationEmitter extends StatefulWidget {
  const _ScrollNotificationEmitter({super.key});

  @override
  State<_ScrollNotificationEmitter> createState() =>
      _ScrollNotificationEmitterState();
}

class _ScrollNotificationEmitterState
    extends State<_ScrollNotificationEmitter> {
  late BuildContext _notificationContext;

  void sendTouchScroll(double delta, {bool end = false}) {
    final context = _notificationContext;
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 100,
      pixels: 50 + delta,
      viewportDimension: 50,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );

    ScrollStartNotification(
      metrics: metrics,
      context: context,
      dragDetails: DragStartDetails(kind: PointerDeviceKind.touch),
    ).dispatch(context);
    ScrollUpdateNotification(
      metrics: metrics,
      context: context,
      dragDetails: DragUpdateDetails(
        globalPosition: Offset.zero,
        delta: Offset(0, -delta),
        primaryDelta: -delta,
        kind: PointerDeviceKind.touch,
      ),
      scrollDelta: delta,
    ).dispatch(context);
    if (end) {
      ScrollEndNotification(metrics: metrics, context: context)
          .dispatch(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        _notificationContext = context;
        return const SizedBox.expand();
      },
    );
  }
}
