import 'package:aqar_user/widgets/tax_admin_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 768.0, 1440.0]) {
    for (final direction in TextDirection.values) {
      testWidgets('rate entry at $width in $direction', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final rate = TextEditingController();
        addTearDown(rate.dispose);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: direction,
              child: ListView(children: [
                TaxAdminField(
                  rate,
                  direction == TextDirection.rtl
                      ? 'النسبة الحالية'
                      : 'Current rate',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const TextField(),
              ]),
            ),
          ),
        ));
        final first = find.byType(TextField).first;
        final field = tester.widget<TextField>(first);
        expect(field.textDirection, TextDirection.ltr);
        expect(field.keyboardType.decimal, isTrue);
        await tester.enterText(first, '١٥٫٢٥');
        expect(rate.text, '15٫25');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(
            tester
                .widget<EditableText>(find.byType(EditableText).last)
                .focusNode
                .hasFocus,
            isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
