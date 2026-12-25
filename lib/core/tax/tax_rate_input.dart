import '../input/input_normalizers.dart';

/// A percentage is stored as integer hundredths. Reject ambiguous input
/// instead of rounding a pasted value or silently dropping a minus sign.
int? taxRateBasisPoints(String input) {
  final value = normalizeAsciiDigits(input.trim())
      .replaceAll('٫', '.')
      .replaceAll(',', '.');
  if (!RegExp(r'^(?:[0-9]{1,3}(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$')
      .hasMatch(value)) {
    return null;
  }
  final parts = value.split('.');
  final whole = int.parse(parts.first.isEmpty ? '0' : parts.first);
  final fraction =
      parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0'));
  final rate = whole * 100 + fraction;
  return rate <= 10000 ? rate : null;
}
