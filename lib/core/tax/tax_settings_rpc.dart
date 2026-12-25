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
    _ => isAr
        ? 'تعذّر تأكيد الحفظ. تحقّق من الإعدادات قبل إعادة المحاولة.'
        : 'Save could not be confirmed. Check the settings before retrying.',
  };
}

Map<String, dynamic> taxSettingsPatch(Map<String, dynamic> patch) {
  final data = Map<String, dynamic>.of(patch);
  // Omitted values preserve the current dates in the patch RPCs.
  for (final key in const [
    'registration_date',
    'registration_start_date',
    'certificate_expires_at',
    'rate_effective_from',
    'rate_effective_to',
    'obligation_start',
    'effective_from',
    'effective_to',
  ]) {
    final value = data[key];
    if (value == null || (value is String && value.trim().isEmpty)) {
      data.remove(key);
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
