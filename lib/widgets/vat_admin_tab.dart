import 'package:flutter/material.dart';

import '../core/input/input_normalizers.dart';
import '../core/tax/tax_rate_input.dart';
import '../core/tax/tax_settings_rpc.dart';
import '../services/account_management_service.dart';
import 'tax_admin_field.dart';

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
  bool _readFailed = false;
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
  final _vatRate = TextEditingController(text: '15');
  final _rateEffectiveFrom = TextEditingController();
  final _rateEffectiveTo = TextEditingController();
  final _registrationDate = TextEditingController();
  final _registrationStartDate = TextEditingController();
  final _certificateExpiresAt = TextEditingController();
  final _contactPhone = TextEditingController();
  final _contactEmail = TextEditingController();
  final _country = TextEditingController(text: 'SA');
  List<Map<String, dynamic>> _classifications = const [];
  final _pendingCategories = <String>{};
  String _phase = 'disabled';
  String _environment = 'test';
  String _linkage = 'not_configured';
  String _establishmentIdType = 'commercial_registration';
  String _roundingMode = 'halalas';
  String _displayMode = 'separate';
  String _certificateStatus = 'not_configured';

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
      _vatRate,
      _rateEffectiveFrom,
      _rateEffectiveTo,
      _registrationDate,
      _registrationStartDate,
      _certificateExpiresAt,
      _contactPhone,
      _contactEmail,
      _country,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    final settings = await widget.service.getVatSettings();
    if (!mounted) return;
    if (settings['ok'] != true) {
      setState(() {
        _loading = false;
        _readFailed = true;
      });
      return;
    }
    final classifications = await widget.service.getVatServiceClassifications();
    if (!mounted) return;
    setState(() {
      _readFailed = false;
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
      _establishmentIdType =
          '${settings['establishment_id_type'] ?? 'commercial_registration'}';
      _registrationDate.text = '${settings['registration_date'] ?? ''}';
      _registrationStartDate.text =
          '${settings['registration_start_date'] ?? ''}';
      final rate = settings['vat_rate_basis_points'];
      _vatRate.text = rate is num
          ? (rate / 100).toStringAsFixed(
              ((rate / 100) % 1) == 0 ? 0 : 2,
            )
          : '15';
      _rateEffectiveFrom.text = '${settings['rate_effective_from'] ?? ''}';
      _rateEffectiveTo.text = '${settings['rate_effective_to'] ?? ''}';
      _certificateExpiresAt.text =
          '${settings['certificate_expires_at'] ?? ''}';
      _roundingMode = '${settings['vat_rounding_mode'] ?? 'halalas'}';
      _displayMode = '${settings['vat_display_mode'] ?? 'separate'}';
      _certificateStatus =
          '${settings['certificate_status'] ?? 'not_configured'}';
      final address = settings['national_address'];
      if (address is Map) {
        _country.text = '${address['country'] ?? 'SA'}';
        _region.text = '${address['region'] ?? ''}';
        _city.text = '${address['city'] ?? ''}';
        _district.text = '${address['district'] ?? ''}';
        _street.text = '${address['street'] ?? ''}';
        _building.text = '${address['building'] ?? ''}';
        _additionalNumber.text = '${address['additional_number'] ?? ''}';
        _postalCode.text = '${address['postal_code'] ?? ''}';
      }
      final contact = settings['contact_json'];
      if (contact is Map) {
        _contactPhone.text = '${contact['phone'] ?? ''}';
        _contactEmail.text = '${contact['email'] ?? ''}';
      }
      _phase = '${settings['electronic_phase'] ?? 'disabled'}';
      _environment = '${settings['zatca_environment'] ?? 'test'}';
      _linkage = '${settings['linkage_status'] ?? 'not_configured'}';
      _classifications = classifications;
      _loading = false;
    });
  }

  Future<void> _saveCategory(Map<String, dynamic> row, String? value) async {
    final service = '${row['service_key']}';
    if (value == null ||
        value == row['tax_category'] ||
        _pendingCategories.contains(service)) {
      return;
    }
    setState(() => _pendingCategories.add(service));
    final result = await widget.service.upsertVatServiceClassification(
      serviceKey: service,
      taxCategory: value,
    );
    if (!mounted) return;
    final saved = result['ok'] == true;
    setState(() {
      _pendingCategories.remove(service);
      if (saved) row['tax_category'] = value;
    });
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(widget.isAr
            ? 'تعذّر حفظ تصنيف الخدمة. بقي التصنيف السابق.'
            : 'Could not save the service category. The previous choice was kept.'),
      ));
    }
  }

  Future<void> _save() async {
    final vatNumber = normalizeAsciiDigits(_vatNumber.text.trim());
    if (!validVatNumberInput(vatNumber, enabled: _enabled)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isAr
                ? 'الرقم الضريبي يجب أن يتكون من 15 رقماً ويبدأ وينتهي بـ 3'
                : 'VAT number must contain 15 digits and start/end with 3',
          ),
        ),
      );
      return;
    }
    final basisPoints = taxRateBasisPoints(_vatRate.text);
    if (basisPoints == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              widget.isAr ? 'نسبة الضريبة غير صالحة' : 'VAT rate is invalid'),
        ),
      );
      return;
    }
    if (_enabled && (!_registered || _legalAr.text.trim().isEmpty)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isAr
              ? 'لا يمكن التفعيل دون تسجيل ضريبي واسم قانوني عربي'
              : 'Cannot enable VAT without registration and legal Arabic name'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final result = await widget.service.upsertVatSettings({
      'registered': _registered,
      'feature_enabled': _enabled,
      'tax_inclusive': _inclusive,
      'electronic_invoicing_enabled': _electronic,
      'legal_name_ar': _legalAr.text.trim(),
      'legal_name_en': _legalEn.text.trim(),
      'commercial_registration': _commercialRegistration.text.trim(),
      'branch_name': _branchName.text.trim(),
      'branch_id': _branchId.text.trim(),
      'establishment_id_type': _establishmentIdType,
      'registration_date': normalizeAsciiDigits(_registrationDate.text.trim()),
      'registration_start_date':
          normalizeAsciiDigits(_registrationStartDate.text.trim()),
      'vat_number': vatNumber,
      'vat_rate_basis_points': basisPoints,
      'rate_effective_from':
          normalizeAsciiDigits(_rateEffectiveFrom.text.trim()),
      'rate_effective_to': normalizeAsciiDigits(_rateEffectiveTo.text.trim()),
      'vat_rounding_mode': _roundingMode,
      'vat_display_mode': _displayMode,
      'certificate_status': _certificateStatus,
      'certificate_expires_at':
          normalizeAsciiDigits(_certificateExpiresAt.text.trim()),
      'electronic_phase': _phase,
      'zatca_environment': _environment,
      'linkage_status': _linkage,
      'national_address': {
        'country': normalizeAsciiDigits(_country.text.trim()).toUpperCase(),
        'region': _region.text.trim(),
        'city': _city.text.trim(),
        'district': _district.text.trim(),
        'street': _street.text.trim(),
        'building': _building.text.trim(),
        'additional_number': _additionalNumber.text.trim(),
        'postal_code': _postalCode.text.trim(),
      },
      'contact_json': {
        'phone': normalizeAsciiDigits(_contactPhone.text.trim()),
        'email': _contactEmail.text.trim().toLowerCase(),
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
              : taxSaveMessage(result['error'], isAr: widget.isAr),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final isAr = widget.isAr;
    if (_readFailed) return TaxSettingsRetry(isAr: isAr, retry: _load);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
        TaxAdminField(
            _legalAr, isAr ? 'الاسم القانوني بالعربية' : 'Legal name (AR)'),
        TaxAdminField(
            _legalEn, isAr ? 'الاسم القانوني بالإنجليزية' : 'Legal name (EN)'),
        TaxAdminField(_vatNumber,
            isAr ? 'الرقم الضريبي — 15 رقماً' : 'VAT number — 15 digits',
            keyboardType: TextInputType.number, numeric: true),
        TaxAdminField(_commercialRegistration,
            isAr ? 'السجل التجاري / معرف المورد' : 'CR / supplier ID'),
        TaxAdminField(
            _registrationDate,
            isAr
                ? 'تاريخ التسجيل الضريبي (YYYY-MM-DD)'
                : 'Registration date (YYYY-MM-DD)',
            numeric: true),
        TaxAdminField(
            _registrationStartDate,
            isAr
                ? 'تاريخ بدء السريان (YYYY-MM-DD)'
                : 'Registration start date (YYYY-MM-DD)',
            numeric: true),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _establishmentIdType,
          decoration: InputDecoration(
            labelText: isAr ? 'نوع معرف المنشأة' : 'Establishment ID type',
          ),
          items: [
            DropdownMenuItem(
              value: 'commercial_registration',
              child: Text(isAr ? 'السجل التجاري' : 'Commercial registration'),
            ),
            DropdownMenuItem(
              value: 'moi_license',
              child: Text(isAr ? 'ترخيص جهة حكومية' : 'Government license'),
            ),
            DropdownMenuItem(
              value: 'free_zone',
              child: Text(isAr ? 'منطقة حرة' : 'Free zone'),
            ),
            DropdownMenuItem(
              value: 'other',
              child: Text(isAr ? 'أخرى' : 'Other'),
            ),
          ],
          onChanged: (v) => setState(
              () => _establishmentIdType = v ?? 'commercial_registration'),
        ),
        TaxAdminField(_branchName, isAr ? 'اسم الفرع' : 'Branch name'),
        TaxAdminField(_branchId, isAr ? 'معرف الفرع' : 'Branch ID',
            numeric: true),
        const Divider(),
        Text(isAr ? 'العنوان الوطني' : 'National address',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TaxAdminField(_country, isAr ? 'الدولة' : 'Country'),
        TaxAdminField(_region, isAr ? 'المنطقة' : 'Region'),
        TaxAdminField(_city, isAr ? 'المدينة' : 'City'),
        TaxAdminField(_district, isAr ? 'الحي' : 'District'),
        TaxAdminField(_street, isAr ? 'الشارع' : 'Street'),
        TaxAdminField(_building, isAr ? 'رقم المبنى' : 'Building number',
            numeric: true),
        TaxAdminField(
            _additionalNumber, isAr ? 'الرقم الإضافي' : 'Additional number',
            numeric: true),
        TaxAdminField(_postalCode, isAr ? 'الرمز البريدي' : 'Postal code',
            numeric: true),
        const Divider(),
        Text(isAr ? 'بيانات التواصل والشهادة' : 'Contact and certificate',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TaxAdminField(_contactPhone, isAr ? 'رقم التواصل' : 'Contact phone',
            keyboardType: TextInputType.phone, numeric: true),
        TaxAdminField(
            _contactEmail, isAr ? 'البريد الإلكتروني' : 'Contact email',
            keyboardType: TextInputType.emailAddress),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _certificateStatus,
          decoration: InputDecoration(
            labelText: isAr ? 'حالة الشهادة' : 'Certificate status',
          ),
          items: [
            DropdownMenuItem(
                value: 'not_configured',
                child: Text(isAr ? 'غير مهيأة' : 'Not configured')),
            DropdownMenuItem(
                value: 'test_ready',
                child: Text(isAr ? 'جاهزة للاختبار' : 'Test ready')),
            DropdownMenuItem(
                value: 'production_ready',
                child: Text(isAr ? 'جاهزة للإنتاج' : 'Production ready')),
            DropdownMenuItem(
                value: 'expired', child: Text(isAr ? 'منتهية' : 'Expired')),
          ],
          onChanged: (v) =>
              setState(() => _certificateStatus = v ?? 'not_configured'),
        ),
        TaxAdminField(_certificateExpiresAt,
            isAr ? 'تاريخ انتهاء الشهادة (ISO)' : 'Certificate expiry (ISO)',
            numeric: true),
        const Divider(),
        Text(isAr ? 'إعدادات نسبة الضريبة وعرضها' : 'VAT rate and display',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TaxAdminField(
            _vatRate, isAr ? 'النسبة الحالية %' : 'Current VAT rate %',
            keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        TaxAdminField(_rateEffectiveFrom,
            isAr ? 'بداية سريان النسبة (ISO)' : 'Rate effective from (ISO)',
            numeric: true),
        TaxAdminField(
            _rateEffectiveTo,
            isAr
                ? 'نهاية سريان النسبة إن وجد (ISO)'
                : 'Rate effective to (ISO)',
            numeric: true),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _roundingMode,
          decoration: InputDecoration(
              labelText: isAr ? 'قواعد التقريب' : 'Rounding rules'),
          items: [
            DropdownMenuItem(
                value: 'halalas',
                child: Text(isAr ? 'دقة الهللات' : 'Halala precision')),
            DropdownMenuItem(
                value: 'two_decimals',
                child:
                    Text(isAr ? 'ريالان رقمان عشريان' : 'Two decimal places')),
          ],
          onChanged: (v) => setState(() => _roundingMode = v ?? 'halalas'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _displayMode,
          decoration:
              InputDecoration(labelText: isAr ? 'عرض الضريبة' : 'VAT display'),
          items: [
            DropdownMenuItem(
                value: 'separate',
                child: Text(isAr ? 'سطر مستقل' : 'Separate line')),
            DropdownMenuItem(
                value: 'inclusive',
                child: Text(isAr ? 'موضح ضمن الإجمالي' : 'Within total')),
          ],
          onChanged: (v) => setState(() => _displayMode = v ?? 'separate'),
        ),
        const Divider(),
        Text(isAr ? 'تصنيف الخدمات' : 'Service classifications',
            style: Theme.of(context).textTheme.titleMedium),
        for (final c in _classifications)
          DropdownButtonFormField<String>(
            key: ValueKey((
              c['service_key'],
              _pendingCategories.contains(c['service_key'])
            )),
            isExpanded: true,
            itemHeight: null,
            value: '${c['tax_category']}',
            decoration: InputDecoration(
              labelText: isAr ? '${c['label_ar']}' : '${c['label_en']}',
            ),
            items: [
              DropdownMenuItem(
                  value: 'not_classified',
                  child: Text(isAr ? 'غير مصنف' : 'Unclassified')),
              DropdownMenuItem(
                  value: 'standard',
                  child: Text(isAr ? 'خاضع للنسبة الأساسية' : 'Standard rate')),
              DropdownMenuItem(
                  value: 'exempt', child: Text(isAr ? 'معفى' : 'Exempt')),
              DropdownMenuItem(
                  value: 'zero',
                  child: Text(isAr ? 'نسبة صفرية' : 'Zero rate')),
              DropdownMenuItem(
                  value: 'outside_scope',
                  child: Text(isAr ? 'خارج نطاق الضريبة' : 'Outside scope')),
              DropdownMenuItem(
                  value: 'not_subject',
                  child: Text(isAr ? 'غير خاضع' : 'Not subject')),
            ],
            onChanged: _pendingCategories.contains(c['service_key'])
                ? null
                : (value) => _saveCategory(c, value),
          ),
        const Divider(),
        SwitchListTile(
          value: _electronic,
          title: Text(isAr ? 'الفوترة الإلكترونية' : 'Electronic invoicing'),
          onChanged: (v) => setState(() => _electronic = v),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _phase,
          decoration: InputDecoration(labelText: isAr ? 'المرحلة' : 'Phase'),
          items: [
            DropdownMenuItem(
                value: 'disabled', child: Text(isAr ? 'معطلة' : 'Disabled')),
            DropdownMenuItem(
                value: 'phase_1',
                child: Text(isAr ? 'المرحلة الأولى' : 'Phase one')),
            DropdownMenuItem(
                value: 'phase_2',
                child: Text(isAr ? 'المرحلة الثانية' : 'Phase two')),
          ],
          onChanged: (v) => setState(() => _phase = v ?? 'disabled'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _environment,
          decoration:
              InputDecoration(labelText: isAr ? 'البيئة' : 'Environment'),
          items: [
            DropdownMenuItem(
                value: 'test',
                child: Text(isAr ? 'بيئة الاختبار' : 'Test environment')),
            DropdownMenuItem(
                value: 'production',
                child: Text(isAr ? 'بيئة الإنتاج' : 'Production environment')),
          ],
          onChanged: (v) => setState(() => _environment = v ?? 'test'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          value: _linkage,
          decoration: InputDecoration(
              labelText: isAr ? 'حالة الربط' : 'Linkage status'),
          items: [
            DropdownMenuItem(
                value: 'not_configured',
                child: Text(isAr ? 'غير مهيأ' : 'Not configured')),
            DropdownMenuItem(
                value: 'test_ready',
                child: Text(isAr ? 'جاهز للاختبار' : 'Ready for testing')),
            DropdownMenuItem(
                value: 'linked', child: Text(isAr ? 'مربوط' : 'Linked')),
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
