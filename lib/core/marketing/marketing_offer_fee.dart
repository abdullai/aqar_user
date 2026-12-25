import '../tax/real_estate_tax_engine.dart';

/// أتعاب التسويق الثابتة تعتمد ضريبة التصرفات العقارية المركزية.
abstract final class MarketingOfferFee {
  static const double commissionRate = 0.025;
  static double get propertyVatRate => RealEstateTaxEngine.rate;

  /// للنصوص في الواجهة (مثلاً «2.5٪» / «2.5%»).
  static String commissionPercentLabel({required bool isAr}) {
    const v = commissionRate * 100;
    final s =
        (v == v.roundToDouble()) ? v.toInt().toString() : v.toStringAsFixed(1);
    return isAr ? '$s٪' : '$s%';
  }

  /// ضريبة التصرفات العقارية المركزية على أصل قيمة العقار.
  static double propertyVatAmount(double propertyBaseSar) =>
      propertyBaseSar * propertyVatRate;

  /// أصل القيمة + ضريبة التصرفات العقارية.
  static double propertySubtotalWithVat(double propertyBaseSar) =>
      propertyBaseSar + propertyVatAmount(propertyBaseSar);

  /// عمولة التسويق = [commissionRate] من [propertySubtotalWithVat].
  static double marketingFeeAmount(double propertyBaseSar) =>
      propertySubtotalWithVat(propertyBaseSar) * commissionRate;

  /// المبلغ المستحق من المسوق (يساوي [marketingFeeAmount] — لا ضريبة إضافية على العمولة).
  static double totalDue(double propertyBaseSar) =>
      marketingFeeAmount(propertyBaseSar);

  /// ما يُعرض في بطاقات المسوق: أساس العقار + ضريبة التصرفات + أتعاب التسويق.
  static double listingDisplayTotalIncVatAndFee(double propertyBaseSar) {
    if (propertyBaseSar <= 0) return 0;
    final sub = propertySubtotalWithVat(propertyBaseSar);
    final fee = marketingFeeAmount(propertyBaseSar);
    return sub + fee;
  }
}
