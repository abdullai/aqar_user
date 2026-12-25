import 'package:flutter/foundation.dart';

class RealEstateTaxEngine {
  RealEstateTaxEngine._();

  static int _rateBasisPoints = 500;
  static bool _featureEnabled = true;
  static bool _taxInclusive = true;
  static String _legalNameAr = '';
  static String _legalNameEn = '';
  static final Map<String, dynamic> _snapshot = {};

  static int get rateBasisPoints => _rateBasisPoints;
  static double get rate => _rateBasisPoints / 10000.0;
  static bool get featureEnabled => _featureEnabled;
  static bool get taxInclusive => _taxInclusive;
  static Map<String, dynamic> get snapshot =>
      Map<String, dynamic>.unmodifiable(_snapshot);

  static void applySnapshot(Map<String, dynamic> raw) {
    final basis = raw['rate_basis_points'];
    final basisValue = basis is num
        ? basis.toInt()
        : int.tryParse(normalizeDigits('${basis ?? ''}'));
    if (basisValue != null && basisValue >= 0 && basisValue <= 10000) {
      _rateBasisPoints = basisValue;
    }
    _featureEnabled = raw['feature_enabled'] == true;
    _taxInclusive = raw['tax_inclusive'] != false;
    _legalNameAr = '${raw['legal_name_ar'] ?? ''}';
    _legalNameEn = '${raw['legal_name_en'] ?? ''}';
    _snapshot
      ..clear()
      ..addAll(raw);
  }

  static String normalizeDigits(String input) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return out;
  }

  static RealEstateTaxCalculation calculate({
    required int considerationHalalas,
  }) {
    final consideration = considerationHalalas < 0 ? 0 : considerationHalalas;
    if (!_featureEnabled || _rateBasisPoints <= 0) {
      return RealEstateTaxCalculation(
        baseHalalas: consideration,
        taxHalalas: 0,
        grossHalalas: consideration,
        rateBasisPoints: _rateBasisPoints,
      );
    }
    if (_taxInclusive) {
      final base = (consideration * 10000 / (10000 + _rateBasisPoints)).round();
      final tax = consideration - base;
      return RealEstateTaxCalculation(
        baseHalalas: base,
        taxHalalas: tax,
        grossHalalas: consideration,
        rateBasisPoints: _rateBasisPoints,
      );
    }
    final tax = (consideration * _rateBasisPoints / 10000).round();
    return RealEstateTaxCalculation(
      baseHalalas: consideration,
      taxHalalas: tax,
      grossHalalas: consideration + tax,
      rateBasisPoints: _rateBasisPoints,
    );
  }

  static String label(bool isAr) {
    final pct = (_rateBasisPoints / 100);
    final pctText = pct == pct.roundToDouble()
        ? pct.toInt().toString()
        : pct.toStringAsFixed(2);
    return isAr
        ? 'ضريبة التصرفات العقارية ($pctText%)'
        : 'Real estate transaction tax ($pctText%)';
  }

  static String legalName(bool isAr) => isAr ? _legalNameAr : _legalNameEn;

  @visibleForTesting
  static void resetForTest({
    int rateBasisPoints = 500,
    bool featureEnabled = true,
    bool taxInclusive = true,
  }) {
    _rateBasisPoints = rateBasisPoints;
    _featureEnabled = featureEnabled;
    _taxInclusive = taxInclusive;
  }
}

class RealEstateTaxCalculation {
  const RealEstateTaxCalculation({
    required this.baseHalalas,
    required this.taxHalalas,
    required this.grossHalalas,
    required this.rateBasisPoints,
  });

  final int baseHalalas;
  final int taxHalalas;
  final int grossHalalas;
  final int rateBasisPoints;

  double get baseSar => baseHalalas / 100.0;
  double get taxSar => taxHalalas / 100.0;
  double get grossSar => grossHalalas / 100.0;
}
