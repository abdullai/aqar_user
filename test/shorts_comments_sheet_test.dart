import 'dart:async';

import 'package:aqar_user/core/gestures/app_keyboard_inset.dart';
import 'package:aqar_user/services/shorts_feed_comments_service.dart';
import 'package:aqar_user/widgets/shorts_comments_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('input sits above keyboard; send is instant and not duplicated',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var reply = Completer<ShortsFeedComment?>();
    var calls = 0;
    var added = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: AppKeyboardScope(
          inset: 336,
          child: AppKeyboardLaneScope(
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              body: ShortsCommentsSheet(
                isProperty: true,
                id: 'property-1',
                isRent: false,
                isAr: false,
                onAdded: () => added++,
                load: ({required isProperty, required id}) async => const [],
                add: ({required isProperty, required id, required body}) {
                  calls++;
                  return reply.future;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getBottomLeft(find.byType(TextField)).dy,
      lessThanOrEqualTo(844 - 336),
    );

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byType(IconButton).last);
    await tester.pump();
    await tester.tap(find.byType(IconButton).last);
    await tester.pump();

    expect(find.text('hello'), findsOneWidget);
    expect(calls, 1);

    reply.complete(null);
    await tester.pumpAndSettle();
    // الفشل: يُزال التعليق المؤقت ويعود النص للحقل.
    expect(find.byType(ListView), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'hello',
    );
    expect(added, 0);

    reply = Completer<ShortsFeedComment?>();
    await tester.tap(find.byType(IconButton).last);
    await tester.pump();
    reply.complete(
      ShortsFeedComment(
        id: 'server-1',
        body: 'hello',
        createdAt: DateTime(2026),
        userId: 'u',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('hello'), findsOneWidget);
    expect(added, 1);
  });
}
