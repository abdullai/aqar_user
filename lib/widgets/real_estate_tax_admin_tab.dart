import 'package:flutter/material.dart';

import '../core/tax/real_estate_tax_engine.dart';
import '../core/tax/tax_rate_input.dart';
import '../core/tax/tax_settings_rpc.dart';
import '../services/account_management_service.dart';
import 'tax_admin_field.dart';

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
  bool _readFailed = false;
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
    if (!_loading) setState(() => _loading = true);
    final settings = await widget.service.getRealEstateTaxSettings();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _readFailed = settings['ok'] != true;
      if (_readFailed) return;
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
    });
  }

  Future<void> _save() async {
    final basisPoints = taxRateBasisPoints(_rate.text);
    if (basisPoints == null) {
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
      'rate_basis_points': basisPoints,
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
      RealEstateTaxEngine.applySnapshot(result);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['ok'] == true
            ? (widget.isAr
                ? 'حُفظت إعدادات ضريبة التصرفات العقارية'
                : 'Real estate tax settings saved')
            : taxSaveMessage(result['error'], isAr: widget.isAr)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final ar = widget.isAr;
    if (_readFailed) return TaxSettingsRetry(isAr: ar, retry: _load);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
        TaxAdminField(
          _rate,
          ar ? 'النسبة الحالية %' : 'Current tax rate %',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          numeric: true,
        ),
        TaxAdminField(
          _effectiveFrom,
          ar ? 'بداية سريان النسبة (ISO)' : 'Effective from (ISO)',
          numeric: true,
        ),
        TaxAdminField(
          _effectiveTo,
          ar ? 'نهاية سريان النسبة (ISO)' : 'Effective to (ISO)',
          numeric: true,
        ),
        TaxAdminField(
            _legalAr, ar ? 'الاسم النظامي بالعربية' : 'Legal name (AR)'),
        TaxAdminField(
            _legalEn, ar ? 'الاسم النظامي بالإنجليزية' : 'Legal name (EN)'),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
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
          isExpanded: true,
          itemHeight: null,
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
          isExpanded: true,
          itemHeight: null,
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
