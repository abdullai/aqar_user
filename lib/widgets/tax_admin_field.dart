import 'package:flutter/material.dart';

import '../core/input/saudi_input_formatters.dart';
import 'aqar_text_field.dart';

class TaxSettingsRetry extends StatelessWidget {
  const TaxSettingsRetry({super.key, required this.isAr, required this.retry});

  final bool isAr;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              isAr
                  ? 'تعذّر تحميل الإعدادات. تحقق من الاتصال وصلاحيات الحساب.'
                  : 'Could not load settings. Check your connection and account permissions.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: retry,
              child: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
            ),
          ]),
        ),
      );
}

class TaxAdminField extends StatelessWidget {
  const TaxAdminField(
    this.controller,
    this.label, {
    super.key,
    this.keyboardType = TextInputType.text,
    this.numeric = false,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType keyboardType;
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    final ltr = numeric ||
        keyboardType.decimal == true ||
        keyboardType == TextInputType.emailAddress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AqarTextField(
        controller: controller,
        keyboardType: keyboardType,
        textInputAction: TextInputAction.next,
        textDirection: ltr ? TextDirection.ltr : null,
        autocorrect: !ltr,
        enableSuggestions: !ltr,
        inputFormatters: const [ArabicDigitsToLatinFormatter()],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}
