/// Mirrors the exclusive valid_to cutoff for display. The server still quotes
/// each selected code and owns eligibility and the final amount.
Duration? promoTimeRemaining(String? validTo, DateTime now) {
  if (validTo == null) return null;
  final expiry = DateTime.tryParse(validTo.trim());
  if (expiry == null || !expiry.isAfter(now)) return Duration.zero;
  return expiry.difference(now);
}
