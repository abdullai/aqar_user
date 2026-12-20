import 'package:aqar_user/core/gestures/app_keyboard_inset.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:aqar_user/core/gestures/soft_keyboard_ensure_visible.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('keyboard dialog keeps its layout height over the keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(390, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(390, 480)),
        child: AppKeyboardScope(
          inset: 400,
          child: MaterialApp(
            home: Scaffold(
              body: AppKeyboardDialogPad(
                child: SizedBox(
                  key: ValueKey('dialog-content'),
                  height: 250,
                  child: ColoredBox(color: Colors.blue),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byKey(const ValueKey('dialog-content'))).height,
        250);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard host keeps full layout height over the keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late double mediaHeight;
    late double availableHeight;
    late double viewInset;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 800),
          viewInsets: EdgeInsets.only(bottom: 300),
        ),
        child: AppKeyboardHost(
          child: LayoutBuilder(
            builder: (context, constraints) {
              mediaHeight = MediaQuery.sizeOf(context).height;
              availableHeight = constraints.maxHeight;
              viewInset = MediaQuery.viewInsetsOf(context).bottom;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    expect(mediaHeight, 800);
    expect(availableHeight, 800);
    expect(viewInset, 0);
    expect(
      AppKeyboardInset.bottomOf(tester.element(find.byType(LayoutBuilder))),
      greaterThanOrEqualTo(300),
    );
  });

  testWidgets('keyboard inset change keeps the focused field alive',
      (tester) async {
    final focus = FocusNode();
    final ctrl = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(ctrl.dispose);

    Widget app(double inset) => MaterialApp(
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: AppKeyboardScope(
              inset: inset,
              child: AppKeyboardPad(
                child: Center(
                  child: TextField(controller: ctrl, focusNode: focus),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(app(0));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    final before = tester.state(find.byType(EditableText));

    await tester.pumpWidget(app(300));
    await tester.pump();

    expect(focus.hasFocus, isTrue);
    expect(tester.state(find.byType(EditableText)), same(before));
  });

  testWidgets('focused field scrolls above the keyboard in a long form',
      (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final focus = FocusNode();
    addTearDown(focus.dispose);
    AppSoftKeyboardEnsureVisible.install();
    addTearDown(AppSoftKeyboardEnsureVisible.uninstall);

    await tester.pumpWidget(
      AppKeyboardScope(
        inset: 280,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(size: const Size(390, 520)),
            child: child!,
          ),
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 900),
                  TextField(focusNode: focus),
                  const SizedBox(height: 400),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    focus.requestFocus();
    await tester.pump();
    AppSoftKeyboardEnsureVisible.scheduleEnsureVisible();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 200));

    final field = tester.getRect(find.byType(TextField));
    final keyboardTop = AppKeyboardInset.keyboardTopOf(
      tester.element(find.byType(TextField)),
    );
    expect(field.bottom, lessThanOrEqualTo(keyboardTop));
  });
}
