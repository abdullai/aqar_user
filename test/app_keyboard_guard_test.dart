import 'package:aqar_user/core/gestures/app_keyboard_inset.dart';
import 'package:aqar_user/core/gestures/soft_keyboard_ensure_visible.dart';
import 'package:aqar_user/core/input/saudi_input_formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'digit replacement keeps selection and leaves unrelated composition alone',
      () {
    const reversed = TextSelection(baseOffset: 3, extentOffset: 1);
    const input = TextEditingValue(text: '١٢٣٤', selection: reversed);
    for (final formatter in const <TextInputFormatter>[
      ArabicDigitsToLatinFormatter(),
      LatinDecimalNumberFormatter(),
    ]) {
      final next = formatter.formatEditUpdate(TextEditingValue.empty, input);
      expect(next.text, '1234');
      expect(next.selection, reversed);
    }
    const word = TextEditingValue(
      text: 'سلام',
      composing: TextRange(start: 0, end: 4),
    );
    expect(
        const ArabicDigitsToLatinFormatter()
            .formatEditUpdate(TextEditingValue.empty, word),
        same(word));
  });

  test('ArabicDigitsToLatinFormatter keeps promo letters and latinizes digits',
      () {
    const f = ArabicDigitsToLatinFormatter();
    final next = f.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(
        text: 'SAVE١٥۳',
        selection: TextSelection.collapsed(offset: 7),
      ),
    );
    expect(next.text, 'SAVE153');
  });

  test('numeric formatters latinize digits even while IME is composing', () {
    const value = TextEditingValue(
      text: '١٢٫٥',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );

    final arabic = const ArabicDigitsToLatinFormatter().formatEditUpdate(
      TextEditingValue.empty,
      value,
    );
    expect(arabic.text, '12٫5');
    expect(arabic.composing, TextRange.empty);

    final decimal = const LatinDecimalNumberFormatter().formatEditUpdate(
      TextEditingValue.empty,
      value,
    );
    expect(decimal.text, '12.5');
    expect(decimal.composing, TextRange.empty);
  });

  testWidgets(
      'layoutPadBottomOf is zero when layout height is the visible lane',
      (tester) async {
    late double pad;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 500),
          viewInsets: EdgeInsets.only(bottom: 300),
        ),
        child: Builder(
          builder: (context) {
            pad = AppKeyboardInset.layoutPadBottomOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(pad, 0);
  });

  testWidgets('keyboard scope reports open when MediaQuery insets are zero',
      (tester) async {
    late bool keyboardOpen;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 800),
          viewInsets: EdgeInsets.zero,
        ),
        child: AppKeyboardScope(
          inset: 320,
          child: Builder(
            builder: (context) {
              keyboardOpen = AppKeyboardInset.isOpen(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(keyboardOpen, isTrue);
  });

  testWidgets('scrollContentBottomOf adds slack while keyboard is open',
      (tester) async {
    late double slack;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 800),
          viewInsets: EdgeInsets.only(bottom: 320),
        ),
        child: Builder(
          builder: (context) {
            slack = AppKeyboardInset.scrollContentBottomOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(slack, closeTo(320, 1));
  });

  testWidgets('dialog lane still keeps scroll slack for covered fields',
      (tester) async {
    late double slack;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 800)),
        child: AppKeyboardScope(
          inset: 320,
          child: AppKeyboardLaneScope(
            child: Builder(
              builder: (context) {
                slack = AppKeyboardInset.scrollContentBottomOf(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    expect(slack, closeTo(320, 1));
  });

  test('visible field is left in place before the keyboard opens', () {
    expect(
      AppKeyboardFieldLane.scrollDelta(
        fieldTop: 80,
        fieldHeight: 48,
        visibleTop: 24,
        visibleBottom: 400,
      ),
      isNull,
    );
  });

  test('visible field is centered in the lane when the keyboard opens', () {
    const fieldTop = 30.0;
    const fieldHeight = 48.0;
    const visibleTop = 24.0;
    const visibleBottom = 400.0;
    final delta = AppKeyboardFieldLane.scrollDelta(
      fieldTop: fieldTop,
      fieldHeight: fieldHeight,
      visibleTop: visibleTop,
      visibleBottom: visibleBottom,
      centerWhenVisible: true,
    );

    expect(delta, isNotNull);
    expect(
      fieldTop - delta! + fieldHeight / 2,
      closeTo((visibleTop + visibleBottom) / 2, 0.5),
    );
  });

  test('covered field docks just above the keyboard', () {
    const fieldTop = 520.0;
    const fieldHeight = 48.0;
    const visibleBottom = 400.0;
    final delta = AppKeyboardFieldLane.scrollDelta(
      fieldTop: fieldTop,
      fieldHeight: fieldHeight,
      visibleTop: 24,
      visibleBottom: visibleBottom,
    );
    expect(delta, isNotNull);
    expect(fieldTop + fieldHeight - delta!, closeTo(visibleBottom, 0.5));
  });

  test('top field stays put when the keyboard opens', () {
    expect(
      AppKeyboardFieldLane.scrollDelta(
        fieldTop: 80,
        fieldHeight: 48,
        visibleTop: 24,
        visibleBottom: 400,
      ),
      isNull,
    );
  });

  testWidgets('page footer stays at the bottom while the keyboard is open',
      (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(390, 800)),
        child: AppKeyboardScope(
          inset: 320,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AppKeyboardPad(
              child: Column(
                children: [
                  Expanded(child: SizedBox()),
                  Text('next-bar'),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final bar = tester.getRect(find.text('next-bar'));
    final surface =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(bar.bottom, closeTo(surface, 2));
  });

  test('covered tall field stays at the top of the lane', () {
    const fieldTop = 100.0;
    const visibleTop = 24.0;
    final delta = AppKeyboardFieldLane.scrollDelta(
      fieldTop: fieldTop,
      fieldHeight: 500,
      visibleTop: visibleTop,
      visibleBottom: 400,
    );

    expect(delta, isNotNull);
    expect(fieldTop - delta!, visibleTop);
  });

  test('tall field aligns to the top when it cannot fit in the lane', () {
    const fieldTop = 60.0;
    const visibleTop = 24.0;
    final delta = AppKeyboardFieldLane.scrollDelta(
      fieldTop: fieldTop,
      fieldHeight: 420,
      visibleTop: visibleTop,
      visibleBottom: 400,
      centerWhenVisible: true,
    );

    expect(delta, isNotNull);
    expect(fieldTop - delta!, visibleTop);
  });
}
