/// Show only recognized validation messages. Transport exceptions may
/// include private server details, and a lost response can follow a write.
String taxSaveMessage(Object? error, {required bool isAr}) {
  return switch (error) {
    'forbidden' => isAr
        ? 'لا تملك صلاحية تعديل هذه الإعدادات.'
        : 'You do not have permission to change these settings.',
    'invalid_vat_number_format' || 'vat_number_required' => isAr
        ? 'راجع الرقم الضريبي ثم أعد المحاولة.'
        : 'Check the VAT number and try again.',
    'invalid_tax_rate' =>
      isAr ? 'راجع النسبة المدخلة.' : 'Check the entered rate.',
    'invalid_date' => isAr
        ? 'راجع التواريخ. استخدم YYYY-MM-DD أو توقيت ISO صالحًا.'
        : 'Check dates. Use YYYY-MM-DD or a valid ISO timestamp.',
    'mixed_timezones' => isAr
        ? 'حدّد المنطقة الزمنية في التاريخين معًا أو اتركهما دون منطقة زمنية.'
        : 'Include a time zone in both dates or neither.',
    'invalid_date_range' => isAr
        ? 'نهاية السريان تسبق البداية. راجع التاريخين.'
        : 'The effective end precedes the start. Check both dates.',
    _ => isAr
        ? 'تعذّر تأكيد الحفظ. تحقّق من الإعدادات قبل إعادة المحاولة.'
        : 'Save could not be confirmed. Check the settings before retrying.',
  };
}

bool validVatNumberInput(String value, {required bool enabled}) =>
    value.isEmpty ? !enabled : RegExp(r'^3\d{13}3$').hasMatch(value);

final _dateInput = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?:[Tt ](?:[01]\d|2[0-3]):[0-5]\d'
  r'(?::[0-5]\d(?:\.\d{1,6})?)?(?:[zZ]|[+-](?:0\d|1[0-4])(?::?[0-5]\d)?)?)?$',
);

String? taxDateError(Map<String, dynamic> patch) {
  const dates = {
    'registration_date',
    'registration_start_date',
    'obligation_start'
  };
  final parsed = <String, DateTime>{};
  for (final key in _taxDates) {
    final raw = patch[key];
    if (raw == null) continue;
    if (raw is! String) return 'invalid_date';
    final match = _dateInput.firstMatch(raw);
    if (match == null || (dates.contains(key) && raw.length != 10)) {
      return 'invalid_date';
    }
    // DateTime.tryParse alone rolls February 30 into March.
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final calendar = DateTime.utc(year, month, day);
    if (year == 0 ||
        calendar.year != year ||
        calendar.month != month ||
        calendar.day != day) {
      return 'invalid_date';
    }
    final timestamp = DateTime.tryParse(raw);
    if (timestamp == null) return 'invalid_date';
    parsed[key] = timestamp;
  }
  for (final prefix in ['', 'rate_']) {
    final start = parsed['${prefix}effective_from'];
    final end = parsed['${prefix}effective_to'];
    if (start == null || end == null) continue;
    if (start.isUtc != end.isUtc) return 'mixed_timezones';
    if (end.isBefore(start)) return 'invalid_date_range';
  }
  return null;
}

const _taxDates = [
  'registration_date',
  'registration_start_date',
  'certificate_expires_at',
  'rate_effective_from',
  'rate_effective_to',
  'obligation_start',
  'effective_from',
  'effective_to',
];

Map<String, dynamic> taxSettingsPatch(Map<String, dynamic> patch) {
  final data = Map<String, dynamic>.of(patch);
  // Omitted values preserve the current dates in the patch RPCs.
  for (final key in _taxDates) {
    final value = data[key];
    if (value == null || (value is String && value.trim().isEmpty)) {
      data.remove(key);
    } else if (value is String) {
      data[key] = value.trim();
    }
  }
  return data;
}

Map<String, dynamic> taxSettingsResult(dynamic raw, String rateKey) {
  if (raw is Map && raw.keys.every((key) => key is String)) {
    if (raw['ok'] == false) {
      return {'ok': false, 'error': raw['error'] ?? 'save_failed'};
    }
    final rate = raw[rateKey];
    if ((!raw.containsKey('ok') || raw['ok'] == true) &&
        raw['error'] == null &&
        raw['feature_enabled'] is bool &&
        rate is int &&
        rate >= 0 &&
        rate <= 10000) {
      return {...Map<String, dynamic>.from(raw), 'ok': true};
    }
  }
  return {'ok': false, 'error': 'bad_response'};
}
