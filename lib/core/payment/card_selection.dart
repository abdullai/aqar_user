/// Prefer a valid explicit selection, then the default, then the first usable card.
String? selectChargeableCard(
  Iterable<Map<String, dynamic>> cards,
  bool Function(Map<String, dynamic>) canCharge, {
  String? preferred,
}) {
  String? first;
  String? standard;
  for (final card in cards) {
    final id = card['id']?.toString().trim();
    if (id == null || id.isEmpty || !canCharge(card)) continue;
    if (id == preferred) return id;
    first ??= id;
    if (card['is_default'] == true) standard ??= id;
  }
  return standard ?? first;
}
