import 'package:flutter/material.dart';

import '../services/account_management_service.dart';

class VatAdminTab extends StatefulWidget {
  const VatAdminTab({
    super.key,
    required this.service,
    required this.isAr,
  });

  final AccountManagementService service;
  final bool isAr;

  @override
  State<VatAdminTab> createState() => _VatAdminTabState();
}

class _VatAdminTabState extends State<VatAdminTab> {
  bool _loading = true;
  bool _saving = false;
  bool _registered = false;
  bool _enabled = false;
  bool _inclusive = false;
  bool _electronic = false;
  final _legalAr = TextEditingController();
  final _legalEn = TextEditingController();
  final _vatNumber = TextEditingController();
  final _commercialRegistration = TextEditingController();
  final _branchName = TextEditingController();
  final _branchId = TextEditingController();
  final _region = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _street = TextEditingController();
  final _building = TextEditingController();
  final _additionalNumber = TextEditingController();
  final _postalCode = TextEditingController();
  List<Map<String, dynamic>> _classifications = const [];
  String _phase = 'disabled';
  String _environment = 'test';
  String _linkage = 'not_configured';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _legalAr,
      _legalEn,
      _vatNumber,
      _commercialRegistration,
      _branchName,
      _branchId,
      _region,
      _city,
      _district,
      _street,
      _building,
      _additionalNumber,
      _postalCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await widget.service.getVatSettings();
    final classifications = await widget.service.getVatServiceClassifications();
    if (!mounted) return;
    setState(() {
      _registered = settings['registered'] == true;
      _enabled = settings['feature_enabled'] == true;
      _inclusive = settings['tax_inclusive'] == true;
      _electronic = settings['electronic_invoicing_enabled'] == true;
      _legalAr.text = '${settings['legal_name_ar'] ?? ''}';
      _legalEn.text = '${settings['legal_name_en'] ?? ''}';
      _vatNumber.text = '${settings['vat_number'] ?? ''}';
      _commercialRegistration.text =
          '${settings['commercial_registration'] ?? ''}';
      _branchName.text = '${settings['branch_name'] ?? ''}';
      _branchId.text = '${settings['branch_id'] ?? ''}';
      final address = settings['national_address'];
      if (address is Map) {
        _region.text = '${address['region'] ?? ''}';
        _city.text = '${address['city'] ?? ''}';
        _district.text = '${address['district'] ?? ''}';
        _street.text = '${address['street'] ?? ''}';
        _building.text = '${address['building'] ?? ''}';
        _additionalNumber.text = '${address['additional_number'] ?? ''}';
        _postalCode.text = '${address['postal_code'] ?? ''}';
      }
      _phase = '${settings['electronic_phase'] ?? 'disabled'}';
      _environment = '${settings['zatca_environment'] ?? 'test'}';
      _linkage = '${settings['linkage_status'] ?? 'not_configured'}';
      _classifications = classifications;
      _loading = false;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final result = await widget.service.upsertVatSettings({
      'registered': _registered,
      'feature_enabled': _enabled,
      'tax_inclusive': _inclusive,
      'electronic_invoicing_enabled': _electronic,
      'legal_name_ar': _legalAr.text.trim(),
      'legal_name_en': _legalEn.text.trim(),
      'vat_number': _vatNumber.text.trim(),
      'commercial_registration': _commercialRegistration.text.trim(),
      'branch_name': _branchName.text.trim(),
      'branch_id': _branchId.text.trim(),
      'vat_rate_basis_points': 1500,
      'electronic_phase': _phase,
      'zatca_environment': _environment,
      'linkage_status': _linkage,
      'national_address': {
        'country': 'SA',
        'region': _region.text.trim(),
        'city': _city.text.trim(),
        'district': _district.text.trim(),
        'street': _street.text.trim(),
        'building': _building.text.trim(),
        'additional_number': _additionalNumber.text.trim(),
        'postal_code': _postalCode.text.trim(),
      },
    });
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result['ok'] == true
              ? (widget.isAr
                  ? 'حُفظت إعدادات ضريبة القيمة المضافة'
                  : 'VAT settings saved')
              : (widget.isAr
                  ? 'تعذر الحفظ: ${result['error'] ?? 'خطأ'}'
                  : 'Save failed: ${result['error'] ?? 'error'}'),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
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
    final isAr = widget.isAr;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          isAr
              ? 'ضريبة القيمة المضافة والفوترة الإلكترونية'
              : 'VAT and e-invoicing',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          value: _registered,
          title:
              Text(isAr ? 'حالة التسجيل الضريبي' : 'VAT registration status'),
          onChanged: (v) => setState(() => _registered = v),
        ),
        SwitchListTile(
          value: _enabled,
          title: Text(isAr ? 'تفعيل النظام البرمجي' : 'Enable VAT engine'),
          onChanged: (v) => setState(() => _enabled = v),
        ),
        SwitchListTile(
          value: _inclusive,
          title: Text(isAr ? 'الأسعار شاملة الضريبة' : 'VAT-inclusive prices'),
          onChanged: (v) => setState(() => _inclusive = v),
        ),
        _field(_legalAr, isAr ? 'الاسم القانوني بالعربية' : 'Legal name (AR)'),
        _field(
            _legalEn, isAr ? 'الاسم القانوني بالإنجليزية' : 'Legal name (EN)'),
        _field(_vatNumber,
            isAr ? 'الرقم الضريبي — 15 رقماً' : 'VAT number — 15 digits'),
        _field(_commercialRegistration,
            isAr ? 'السجل التجاري / معرف المورد' : 'CR / supplier ID'),
        _field(_branchName, isAr ? 'اسم الفرع' : 'Branch name'),
        _field(_branchId, isAr ? 'معرف الفرع' : 'Branch ID'),
        const Divider(),
        Text(isAr ? 'العنوان الوطني' : 'National address',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _field(_region, isAr ? 'المنطقة' : 'Region'),
        _field(_city, isAr ? 'المدينة' : 'City'),
        _field(_district, isAr ? 'الحي' : 'District'),
        _field(_street, isAr ? 'الشارع' : 'Street'),
        _field(_building, isAr ? 'رقم المبنى' : 'Building number'),
        _field(_additionalNumber, isAr ? 'الرقم الإضافي' : 'Additional number'),
        _field(_postalCode, isAr ? 'الرمز البريدي' : 'Postal code'),
        const Divider(),
        Text(isAr ? 'تصنيف الخدمات' : 'Service classifications',
            style: Theme.of(context).textTheme.titleMedium),
        for (final c in _classifications)
          DropdownButtonFormField<String>(
            value: '${c['tax_category']}',
            decoration: InputDecoration(
              labelText: isAr ? '${c['label_ar']}' : '${c['label_en']}',
            ),
            items: const [
              DropdownMenuItem(
                  value: 'not_classified', child: Text('Not classified')),
              DropdownMenuItem(value: 'standard', child: Text('Standard 15%')),
              DropdownMenuItem(value: 'exempt', child: Text('Exempt')),
              DropdownMenuItem(value: 'zero', child: Text('Zero rated')),
              DropdownMenuItem(
                  value: 'outside_scope', child: Text('Outside scope')),
              DropdownMenuItem(
                  value: 'not_subject', child: Text('Not subject')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              await widget.service.upsertVatServiceClassification(
                serviceKey: '${c['service_key']}',
                taxCategory: value,
              );
              await _load();
            },
          ),
        const Divider(),
        SwitchListTile(
          value: _electronic,
          title: Text(isAr ? 'الفوترة الإلكترونية' : 'Electronic invoicing'),
          onChanged: (v) => setState(() => _electronic = v),
        ),
        DropdownButtonFormField<String>(
          value: _phase,
          decoration: InputDecoration(labelText: isAr ? 'المرحلة' : 'Phase'),
          items: const [
            DropdownMenuItem(value: 'disabled', child: Text('Disabled')),
            DropdownMenuItem(value: 'phase_1', child: Text('Phase 1')),
            DropdownMenuItem(value: 'phase_2', child: Text('Phase 2')),
          ],
          onChanged: (v) => setState(() => _phase = v ?? 'disabled'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _environment,
          decoration:
              InputDecoration(labelText: isAr ? 'البيئة' : 'Environment'),
          items: const [
            DropdownMenuItem(value: 'test', child: Text('Test')),
            DropdownMenuItem(value: 'production', child: Text('Production')),
          ],
          onChanged: (v) => setState(() => _environment = v ?? 'test'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _linkage,
          decoration: InputDecoration(
              labelText: isAr ? 'حالة الربط' : 'Linkage status'),
          items: const [
            DropdownMenuItem(
                value: 'not_configured', child: Text('Not configured')),
            DropdownMenuItem(value: 'test_ready', child: Text('Test ready')),
            DropdownMenuItem(value: 'linked', child: Text('Linked')),
          ],
          onChanged: (v) => setState(() => _linkage = v ?? 'not_configured'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving
              ? (isAr ? 'جارٍ الحفظ...' : 'Saving...')
              : (isAr ? 'حفظ الإعدادات' : 'Save settings')),
        ),
      ],
    );
  }
}
