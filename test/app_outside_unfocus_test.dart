import 'package:aqar_user/core/gestures/app_outside_unfocus.dart';
import 'package:aqar_user/core/gestures/keyboard_dismiss_preferences.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('touch scrolling keeps focus when drag dismissal is disabled', (
    tester,
  ) async {
    KeyboardDismissPreferences.dismissOnDrag = false;
    addTearDown(() => KeyboardDismissPreferences.dismissOnDrag = true);
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppOutsideUnfocus(
          child: Scaffold(
            body: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              child: Column(
                children: [
                  AqarTextFormField(focusNode: focusNode),
                  const SizedBox(height: 900),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    final fieldRect = tester.getRect(find.byType(TextField));
    await tester.tapAt(fieldRect.topLeft + const Offset(4, 4));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    await tester.dragFrom(const Offset(180, 500), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(focusNode.hasFocus, isTrue);
  });

  testWidgets('touch scrolling dismisses focus when enabled', (tester) async {
    KeyboardDismissPreferences.dismissOnDrag = true;
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppOutsideUnfocus(
          child: Scaffold(
            body: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              child: Column(
                children: [
                  AqarTextFormField(focusNode: focusNode),
                  const SizedBox(height: 1000),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(focusNode.hasFocus, isFalse);
  });

  testWidgets('tapping outside a focused field dismisses focus',
      (tester) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppOutsideUnfocus(
          child: Scaffold(
            body: Column(
              children: [
                AqarTextFormField(focusNode: focusNode),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    await tester.tapAt(const Offset(180, 120));
    await tester.pump();
    expect(focusNode.hasFocus, isFalse);
  });
}
