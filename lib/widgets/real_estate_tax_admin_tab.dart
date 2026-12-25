import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/tax/real_estate_tax_engine.dart';
import '../services/account_management_service.dart';

class RealEstateTaxAdminTab extends StatefulWidget {
  const RealEstateTaxAdminTab({
    super.key,
    required this.service,
    required this.isAr,
  });

  final AccountManagementService service;
  final bool isAr;

  @override
  State<RealEstateTaxAdminTab> createState() => _RealEstateTaxAdminTabState();
}

class _RealEstateTaxAdminTabState extends State<RealEstateTaxAdminTab> {
  bool _loading = true;
  bool _saving = false;
  bool _enabled = true;
  bool _registered = true;
  bool _inclusive = true;
  final _rate = TextEditingController(text: '5');
  final _effectiveFrom = TextEditingController();
  final _effectiveTo = TextEditingController();
  final _legalAr = TextEditingController();
  final _legalEn = TextEditingController();
  String _scope = 'real_estate_consideration';
  String _rounding = 'halalas';
  String _display = 'separate';

  static final TextInputFormatter _latinDigits =
      TextInputFormatter.withFunction(
    (oldValue, newValue) {
      final text = RealEstateTaxEngine.normalizeDigits(newValue.text);
      return newValue.copyWith(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    },
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _rate,
      _effectiveFrom,
      _effectiveTo,
      _legalAr,
      _legalEn,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await widget.service.getRealEstateTaxSettings();
    if (!mounted) return;
    setState(() {
      _enabled = settings['feature_enabled'] != false;
      _registered = settings['registered_tax'] != false;
      _inclusive = settings['tax_inclusive'] != false;
      final basis = settings['rate_basis_points'];
      final rate = basis is num ? basis / 100 : 5.0;
      _rate.text = rate == rate.roundToDouble()
          ? rate.toInt().toString()
          : rate.toStringAsFixed(2);
      _effectiveFrom.text = '${settings['effective_from'] ?? ''}';
      _effectiveTo.text = '${settings['effective_to'] ?? ''}';
      _legalAr.text = '${settings['legal_name_ar'] ?? ''}';
      _legalEn.text = '${settings['legal_name_en'] ?? ''}';
      _scope = '${settings['tax_scope'] ?? 'real_estate_consideration'}';
      _rounding = '${settings['rounding_mode'] ?? 'halalas'}';
      _display = '${settings['display_mode'] ?? 'separate'}';
      _loading = false;
    });
  }

  Future<void> _save() async {
    final rate = double.tryParse(
      RealEstateTaxEngine.normalizeDigits(_rate.text.trim()),
    );
    if (rate == null || rate < 0 || rate > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isAr
              ? 'نسبة ضريبة التصرفات العقارية غير صالحة'
              : 'Real estate tax rate is invalid'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final result = await widget.service.upsertRealEstateTaxSettings({
      'feature_enabled': _enabled,
      'registered_tax': _registered,
      'rate_basis_points': (rate * 100).round(),
      'tax_inclusive': _inclusive,
      'effective_from':
          RealEstateTaxEngine.normalizeDigits(_effectiveFrom.text.trim()),
      'effective_to':
          RealEstateTaxEngine.normalizeDigits(_effectiveTo.text.trim()),
      'legal_name_ar': _legalAr.text.trim(),
      'legal_name_en': _legalEn.text.trim(),
      'tax_scope': _scope,
      'rounding_mode': _rounding,
      'display_mode': _display,
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (result['ok'] == true) {
      RealEstateTaxEngine.applySnapshot({
        'feature_enabled': _enabled,
        'registered_tax': _registered,
        'rate_basis_points': (rate * 100).round(),
        'tax_inclusive': _inclusive,
        'effective_from': _effectiveFrom.text.trim(),
        'effective_to': _effectiveTo.text.trim(),
        'legal_name_ar': _legalAr.text.trim(),
        'legal_name_en': _legalEn.text.trim(),
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['ok'] == true
            ? (widget.isAr
                ? 'حُفظت إعدادات ضريبة التصرفات العقارية'
                : 'Real estate tax settings saved')
            : (widget.isAr
                ? 'تعذر الحفظ: ${result['error'] ?? 'خطأ'}'
                : 'Save failed: ${result['error'] ?? 'error'}')),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboardType = TextInputType.text,
    bool numeric = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textDirection: numeric ? TextDirection.ltr : null,
        inputFormatters: numeric ? [_latinDigits] : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final ar = widget.isAr;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          ar ? 'ضريبة التصرفات العقارية' : 'Real Estate Transaction Tax',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          value: _enabled,
          title: Text(ar ? 'تفعيل الضريبة العقارية' : 'Enable real estate tax'),
          onChanged: (v) => setState(() => _enabled = v),
        ),
        SwitchListTile(
          value: _registered,
          title: Text(ar ? 'حالة التسجيل النظامي' : 'Registered tax status'),
          onChanged: (v) => setState(() => _registered = v),
        ),
        SwitchListTile(
          value: _inclusive,
          title: Text(
              ar ? 'المبالغ شاملة الضريبة العقارية' : 'Prices include tax'),
          onChanged: (v) => setState(() => _inclusive = v),
        ),
        _field(
          _rate,
          ar ? 'النسبة الحالية %' : 'Current tax rate %',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          numeric: true,
        ),
        _field(
          _effectiveFrom,
          ar ? 'بداية سريان النسبة (ISO)' : 'Effective from (ISO)',
        ),
        _field(
          _effectiveTo,
          ar ? 'نهاية سريان النسبة (ISO)' : 'Effective to (ISO)',
        ),
        _field(_legalAr, ar ? 'الاسم النظامي بالعربية' : 'Legal name (AR)'),
        _field(_legalEn, ar ? 'الاسم النظامي بالإنجليزية' : 'Legal name (EN)'),
        DropdownButtonFormField<String>(
          value: _scope,
          decoration:
              InputDecoration(labelText: ar ? 'نطاق الضريبة' : 'Tax scope'),
          items: [
            DropdownMenuItem(
              value: 'real_estate_consideration',
              child:
                  Text(ar ? 'عوض التصرف العقاري' : 'Real estate consideration'),
            ),
            DropdownMenuItem(
              value: 'exempt',
              child: Text(ar ? 'معاملة معفاة' : 'Exempt transaction'),
            ),
            DropdownMenuItem(
              value: 'out_of_scope',
              child: Text(ar ? 'خارج نطاق الضريبة' : 'Out of scope'),
            ),
          ],
          onChanged: (v) =>
              setState(() => _scope = v ?? 'real_estate_consideration'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _rounding,
          decoration:
              InputDecoration(labelText: ar ? 'التقريب المالي' : 'Rounding'),
          items: [
            DropdownMenuItem(
              value: 'halalas',
              child: Text(ar ? 'دقة الهللات' : 'Halala precision'),
            ),
            DropdownMenuItem(
              value: 'two_decimals',
              child: Text(ar ? 'ريالان رقمان عشريان' : 'Two decimal places'),
            ),
          ],
          onChanged: (v) => setState(() => _rounding = v ?? 'halalas'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _display,
          decoration:
              InputDecoration(labelText: ar ? 'عرض الضريبة' : 'Tax display'),
          items: [
            DropdownMenuItem(
              value: 'separate',
              child: Text(ar ? 'سطر مستقل' : 'Separate line'),
            ),
            DropdownMenuItem(
              value: 'inclusive',
              child: Text(ar ? 'مبيّنة ضمن الإجمالي' : 'Included in total'),
            ),
          ],
          onChanged: (v) => setState(() => _display = v ?? 'separate'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving
              ? (ar ? 'جارٍ الحفظ...' : 'Saving...')
              : (ar ? 'حفظ إعدادات الضريبة العقارية' : 'Save tax settings')),
        ),
      ],
    );
  }
}
