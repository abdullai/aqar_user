/// Central VAT calculation for the independent VAT system.
/// Money is represented as integer halalas (0.01 SAR) to avoid floating-point drift.
class VatEngine {
  const VatEngine._();

  static int roundHalalas(num sar) {
    if (sar.isNaN || sar.isInfinite) return 0;
    return (sar * 100).round();
  }

  static VatCalculation calculate({
    required int taxableHalalas,
    required int discountHalalas,
    required int vatRateBasisPoints,
    required bool taxInclusive,
  }) {
    var net = taxableHalalas - discountHalalas;
    if (net < 0) net = 0;
    if (vatRateBasisPoints <= 0) {
      return VatCalculation(
        netHalalas: net,
        vatHalalas: 0,
        grossHalalas: net,
        baseHalalas: net,
        vatRateBasisPoints: vatRateBasisPoints,
      );
    }

    if (taxInclusive) {
      final base = (net * 10000 / (10000 + vatRateBasisPoints)).round();
      final vat = net - base;
      return VatCalculation(
        netHalalas: net,
        vatHalalas: vat,
        grossHalalas: net,
        baseHalalas: base,
        vatRateBasisPoints: vatRateBasisPoints,
      );
    }

    final vat = (net * vatRateBasisPoints / 10000).round();
    return VatCalculation(
      netHalalas: net,
      vatHalalas: vat,
      grossHalalas: net + vat,
      baseHalalas: net,
      vatRateBasisPoints: vatRateBasisPoints,
    );
  }

  static bool hasValidSaudiVatNumber(String value) {
    final s = value.trim();
    // 15-digit ZATCA registration numbers are structurally constrained to
    // begin with 3 and end with 3 for Saudi VAT registration identifiers.
    // Final official confirmation still belongs to ZATCA.
    return RegExp(r'^3\d{13}3$').hasMatch(s);
  }
}

class VatCalculation {
  const VatCalculation({
    required this.netHalalas,
    required this.vatHalalas,
    required this.grossHalalas,
    required this.baseHalalas,
    required this.vatRateBasisPoints,
  });

  final int netHalalas;
  final int vatHalalas;
  final int grossHalalas;
  final int baseHalalas;
  final int vatRateBasisPoints;

  double get netSar => netHalalas / 100.0;
  double get vatSar => vatHalalas / 100.0;
  double get grossSar => grossHalalas / 100.0;
  double get baseSar => baseHalalas / 100.0;
}
