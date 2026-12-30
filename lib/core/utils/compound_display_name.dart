/// تقسيم وعرض الأسماء العربية والإنجليزية المركّبة كوحدات منطقية.
///
/// الكتابة في قاعدة البيانات تختلف (مسافة، لصق، همزة). العرض يوحّد الوحدة
/// ويبقي المسافة داخلها: «ام امير» و«امامير» → «أم امير»، و«ابوحيه» و«ابو حيه»
/// و«ال ابوحيه» و«ال ابو حيه» → «ال أبو حيه» أو «أبو حيه» كجزء واحد.
abstract final class CompoundDisplayName {
  CompoundDisplayName._();

  static final RegExp _arabicLetters = RegExp(r'^[\u0600-\u06FF]+$');

  /// أسماء قائمة بذاتها تبدأ بـ«ام» ولا تُفَك إلى «أم + …».
  static const Set<String> _standaloneUmm = {
    'امل',
    'امال',
    'امان',
    'اماني',
    'امجد',
    'امجاد',
    'امام',
    'امير',
    'اميره',
    'امين',
    'امنه',
    'امنيه',
    'امسا',
    'امكلثوم',
    'اميمه',
    'امونه',
  };

  static const Set<String> _enGluePrefixes = {
    'mc',
    'mac',
    "o'",
  };

  static const Set<String> _enSpacePrefixes = {
    'van',
    'von',
    'de',
    'da',
    'di',
    'del',
    'della',
    'der',
    'den',
    'la',
    'le',
    'st',
    'st.',
    'saint',
    'al',
  };

  static String _normWs(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// يفكّ «بنعبدالله» إلى «بن عبدالله» قبل تقسيم الوحدات.
  static String _splitGluedNasab(String s) {
    return s.replaceAllMapped(
      RegExp(r'(^|\s)(ابنة|إبن|ابن|بنت|بن)(?=[\u0600-\u06FF])'),
      (m) => '${m[1]}${m[2]} ',
    );
  }

  static String _fold(String t) {
    return t
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
  }

  static bool _isArabicWord(String t) => _arabicLetters.hasMatch(t);

  static bool _isUmm(String folded) => folded == 'ام';

  static bool _isAbu(String folded) =>
      folded == 'ابو' || folded == 'ابا' || folded == 'ابي';

  static bool _isArticle(String token, String folded) =>
      token == 'آل' || folded == 'ال';

  static String _articleLabel(String token) => token == 'آل' ? 'آل' : 'ال';

  static bool _isNasab(String folded) =>
      folded == 'بن' || folded == 'ابن' || folded == 'بنت' || folded == 'ابنه';

  static String _prefixLabel(String folded) {
    switch (folded) {
      case 'ابو':
        return 'أبو';
      case 'ابا':
        return 'أبا';
      case 'ابي':
        return 'أبي';
      case 'ام':
        return 'أم';
      case 'آل':
        return 'آل';
      case 'ال':
        return 'ال';
      case 'عبد':
        return 'عبد';
      case 'بن':
        return 'بن';
      case 'ابن':
        return 'ابن';
      case 'بنت':
        return 'بنت';
      case 'ابنه':
        return 'ابنة';
      default:
        return folded;
    }
  }

  /// يفك اللصق داخل كلمة واحدة. «امامير» → «أم امير»، و«ابوحيه» → «أبو حيه».
  static String? _unglueWord(String token) {
    final folded = _fold(token);
    if (!_isArabicWord(folded) || _standaloneUmm.contains(folded)) return null;

    const kunya = ['ابو', 'ابا', 'ابي'];
    for (final prefix in kunya) {
      if (folded.startsWith(prefix) && folded.length >= prefix.length + 2) {
        final rest = token.substring(prefix.length);
        if (_isArabicWord(_fold(rest))) {
          return '${_prefixLabel(prefix)} $rest';
        }
      }
    }

    if (folded.startsWith('عبد') && folded.length >= 6) {
      final rest = token.substring(3);
      if (_isArabicWord(_fold(rest))) return 'عبد $rest';
    }

    if (folded.startsWith('ام') && folded.length >= 5) {
      final restFolded = folded.substring(2);
      final rest = token.substring(2);
      if (restFolded.length >= 3 && _isArabicWord(restFolded)) {
        return 'أم $rest';
      }
    }
    return null;
  }

  static bool _isEnGlue(String t) => _enGluePrefixes.contains(t.toLowerCase());

  static bool _isEnSpace(String t) {
    final lower = t.toLowerCase();
    return _enSpacePrefixes.contains(lower) ||
        _enSpacePrefixes.contains(lower.replaceAll('.', ''));
  }

  /// وحدة واحدة من رأس القائمة، وعدد الكلمات التي استُهلكت.
  static ({String unit, int consumed}) _readUnit(List<String> tokens) {
    if (tokens.isEmpty) return (unit: '', consumed: 0);
    final token = tokens.first;
    final folded = _fold(token);

    if (!_isArabicWord(folded) && !_hasArabic(token)) {
      if (tokens.length > 1 && _isEnGlue(token)) {
        return (unit: '$token${tokens[1]}', consumed: 2);
      }
      if (tokens.length > 1 && _isEnSpace(token)) {
        final buf = StringBuffer(token);
        var i = 1;
        while (i < tokens.length && _isEnSpace(tokens[i])) {
          buf.write(' ');
          buf.write(tokens[i]);
          i++;
        }
        if (i < tokens.length) {
          buf.write(' ');
          buf.write(tokens[i]);
          i++;
        }
        return (unit: buf.toString(), consumed: i);
      }
      return (unit: token, consumed: 1);
    }

    if (_isArticle(token, folded) && tokens.length > 1) {
      final article = _articleLabel(token);
      final nextFolded = _fold(tokens[1]);
      if ((_isAbu(nextFolded) || _isUmm(nextFolded)) && tokens.length > 2) {
        final name = _unglueWord(tokens[2]) ?? tokens[2];
        return (
          unit: '$article ${_prefixLabel(nextFolded)} $name',
          consumed: 3,
        );
      }
      final unglued = _unglueWord(tokens[1]);
      if (unglued != null) {
        return (unit: '$article $unglued', consumed: 2);
      }
      if (_isAbu(nextFolded) || _isUmm(nextFolded)) {
        return (
          unit: '$article ${_prefixLabel(nextFolded)}',
          consumed: 2,
        );
      }
      return (unit: '$article ${tokens[1]}', consumed: 2);
    }

    if ((_isAbu(folded) || _isUmm(folded)) && tokens.length > 1) {
      final next = _unglueWord(tokens[1]) ?? tokens[1];
      return (unit: '${_prefixLabel(folded)} $next', consumed: 2);
    }

    if (folded == 'عبد' && tokens.length > 1) {
      return (unit: 'عبد ${tokens[1]}', consumed: 2);
    }

    if (_isNasab(folded) && tokens.length > 1) {
      final rest = _readUnit(tokens.sublist(1));
      if (rest.consumed > 0 && rest.unit.isNotEmpty) {
        return (
          unit: '${_prefixLabel(folded)} ${rest.unit}',
          consumed: 1 + rest.consumed,
        );
      }
    }

    final unglued = _unglueWord(token);
    if (unglued != null) return (unit: unglued, consumed: 1);
    return (unit: token, consumed: 1);
  }

  static bool _hasArabic(String t) => RegExp(r'[\u0600-\u06FF]').hasMatch(t);

  /// وحدات الاسم بعد دمج المركّبات (كل عنصر = جزء منطقي واحد، والمسافة تبقى داخله).
  static List<String> units(String fullName) {
    final raw = _normWs(_splitGluedNasab(fullName));
    if (raw.isEmpty) return const [];
    final tokens = raw.split(' ').where((e) => e.isNotEmpty).toList();
    if (tokens.isEmpty) return const [];

    final out = <String>[];
    var i = 0;
    while (i < tokens.length) {
      final read = _readUnit(tokens.sublist(i));
      if (read.consumed <= 0 || read.unit.trim().isEmpty) {
        out.add(tokens[i]);
        i++;
        continue;
      }
      out.add(read.unit.trim());
      i += read.consumed;
    }
    return out;
  }

  /// الاسم كاملاً بعد تطبيع المركّبات مع الإبقاء على المسافة داخل الوحدة.
  static String normalize(String fullName) => units(fullName).join(' ');

  /// بطاقة الهوية: حتى أربع وحدات منطقية. المسمى التجاري يُعرض كاملاً بلا قص.
  static String forIdentity(String fullName, {bool tradeName = false}) {
    final raw = normalize(fullName);
    if (raw.isEmpty) return '';
    if (tradeName) return raw;
    final parts = units(raw);
    if (parts.length <= 4) return parts.join(' ');
    return parts.take(4).join(' ');
  }

  /// صيغ العرض من الأطول للأقصر؛ الوحدة المركّبة لا تُقسم.
  static List<String> fitCandidates(String fullName) {
    final u = units(fullName);
    if (u.isEmpty) return const [];
    return <String>{
      forIdentity(fullName),
      if (u.length > 3) '${u[0]} ${u[1]} ${u[2]}',
      if (u.length > 3) '${u[0]} ${u[1]} ${u.last}',
      if (u.length > 1) '${u.first} ${u.last}',
      u.first,
    }.toList();
  }

  /// للشريط العلوي: ضيق = أول+آخر وحدة | متوسط = أول+ثاني+آخر | واسع = الكل.
  static String forToolbar(
    String fullName, {
    required bool compact,
    bool medium = false,
  }) {
    final u = units(fullName);
    if (u.isEmpty) return '';
    if (u.length == 1) return u.first;
    if (compact && u.length >= 2) return '${u.first} ${u.last}';
    if (medium && u.length >= 3) return '${u.first} ${u[1]} ${u.last}';
    return u.join(' ');
  }

  /// هل يبدو «اسم المستخدم» أرقاماً فقط (هوية) وليس اسم عرض؟
  static bool looksLikeNumericUsername(String? raw) {
    final s = (raw ?? '').replaceAll(RegExp(r'\s+'), '').trim();
    if (s.length < 8) return false;
    return RegExp(r'^[0-9٠-٩۰-۹]+$').hasMatch(s);
  }
}
