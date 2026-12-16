/// يقصّ نص البحث قبل أن يلمس الفلاتر أو المسودات المحفوظة.
abstract final class FindInputGuard {
  static const int maxLen = 80;

  /// يُبقي الحروف والأرقام والمسافات، ويسقط محارف التحكم ورموز فلاتر PostgREST.
  static String clamp(String raw) {
    final cleaned = raw.replaceAll(
      RegExp(r'[\u0000-\u001F\u007F,()*\\%]'),
      ' ',
    );
    final collapsed = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= maxLen) return collapsed;
    return collapsed.substring(0, maxLen).trim();
  }
}
