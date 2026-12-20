import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/fast_login_service.dart';
import 'app_accent.dart';

/// مظهر تنشره الإدارة، أو تخصيص خاص برقم المستخدم على هذا الجهاز.
class OccasionTheme {
  const OccasionTheme({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.detailAr,
    required this.detailEn,
    required this.seed,
    required this.icon,
    this.imageUrl = '',
    this.mode = ThemeMode.system,
    this.personal = false,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String detailAr;
  final String detailEn;
  final Color seed;
  final IconData icon;
  final String imageUrl;
  final ThemeMode mode;
  final bool personal;

  String name({required bool isAr}) => isAr ? nameAr : nameEn;
  String detail({required bool isAr}) => isAr ? detailAr : detailEn;
}

/// قوالب تملأها الإدارة. لا تظهر للمستخدم حتى تُنشر.
class OccasionTemplate {
  const OccasionTemplate({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.detailAr,
    required this.detailEn,
    required this.seed,
    required this.icon,
    required this.mode,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String detailAr;
  final String detailEn;
  final Color seed;
  final IconData icon;
  final ThemeMode mode;
}

abstract final class OccasionThemeCatalog {
  static const String personalId = 'personal';

  static final List<OccasionTemplate> templates = <OccasionTemplate>[
    const OccasionTemplate(
      id: 'national_day',
      nameAr: 'اليوم الوطني',
      nameEn: 'National Day',
      detailAr: 'أخضر العلم مع نص واضح',
      detailEn: 'Flag green with clear type',
      seed: Color(0xFF006C35),
      icon: Icons.flag_rounded,
      mode: ThemeMode.light,
    ),
    const OccasionTemplate(
      id: 'founding_day',
      nameAr: 'يوم التأسيس',
      nameEn: 'Founding Day',
      detailAr: 'بني هادئ للقراءة الطويلة',
      detailEn: 'Calm brown for long reading',
      seed: Color(0xFF6B3E26),
      icon: Icons.account_balance_rounded,
      mode: ThemeMode.light,
    ),
    OccasionTemplate(
      id: 'flag_day',
      nameAr: 'يوم العلم',
      nameEn: 'Flag Day',
      detailAr: 'أخضر عميق وتباين مرتفع',
      detailEn: 'Deep green with high contrast',
      seed: const Color(0xFF0B3D2E),
      icon: appGlyph(Icons.verified_rounded),
      mode: ThemeMode.system,
    ),
    const OccasionTemplate(
      id: 'blank',
      nameAr: 'مظهر جديد',
      nameEn: 'New appearance',
      detailAr: 'قالب فارغ تملأه الإدارة',
      detailEn: 'A blank template for administration',
      seed: Color(0xFF0F766E),
      icon: Icons.auto_awesome_rounded,
      mode: ThemeMode.system,
    ),
  ];

  static const List<Color> personalPalette = <Color>[
    Color(0xFF1D4ED8),
    Color(0xFF006C35),
    Color(0xFF6B3E26),
    Color(0xFF0369A1),
    Color(0xFF5B21B6),
    Color(0xFF9F1239),
    Color(0xFFB45309),
    Color(0xFF0F172A),
  ];

  static final ValueNotifier<String> selectedId = ValueNotifier<String>('');
  static final ValueNotifier<List<OccasionTheme>> remote =
      ValueNotifier<List<OccasionTheme>>(const []);
  static final ValueNotifier<Set<String>> publishedIds =
      ValueNotifier<Set<String>>(const {});

  /// يضبطه main لتطبيق الفاتح/الداكن/النظام على كل الشاشات.
  static Future<void> Function(ThemeMode mode)? onApplyMode;
  static ThemeMode Function()? currentMode;

  static List<OccasionTheme> get published => remote.value;

  static bool get isCustom => selectedId.value.isNotEmpty;

  static OccasionTheme? byId(String id) {
    if (id == personalId) return _personalTheme;
    for (final theme in remote.value) {
      if (theme.id == id) return theme;
    }
    return null;
  }

  static OccasionTheme? _personalTheme;

  static Future<void> load() async {
    await _pullRemote();
    await _applyStoredForCurrentAccount();
  }

  static Future<void> _pullRemote() async {
    try {
      final rows = await Supabase.instance.client
          .from('platform_occasion_themes')
          .select(
            'id,enabled,published,name_ar,name_en,detail_ar,detail_en,seed_hex,image_url,brightness',
          );
      final next = <OccasionTheme>[];
      for (final row in rows) {
        final theme = _fromRow(row);
        if (theme != null) next.add(theme);
      }
      remote.value = next;
      publishedIds.value = next.map((e) => e.id).toSet();
    } catch (_) {
      remote.value = const [];
      publishedIds.value = const {};
    }
  }

  static OccasionTheme? _fromRow(Map<String, dynamic> row) {
    final enabled = row['enabled'] == true && row['published'] == true;
    final nameAr = (row['name_ar'] ?? '').toString().trim();
    final nameEn = (row['name_en'] ?? '').toString().trim();
    if (!enabled || nameAr.isEmpty || nameEn.isEmpty) return null;
    final id = (row['id'] ?? '').toString().trim();
    if (id.isEmpty) return null;
    return OccasionTheme(
      id: id,
      nameAr: nameAr,
      nameEn: nameEn,
      detailAr: (row['detail_ar'] ?? '').toString().trim(),
      detailEn: (row['detail_en'] ?? '').toString().trim(),
      seed: _color(row['seed_hex']?.toString(), const Color(0xFF0F766E)),
      icon: _iconFor(id),
      imageUrl: (row['image_url'] ?? '').toString().trim(),
      mode: _mode(row['brightness']?.toString()),
    );
  }

  static Future<void> _applyStoredForCurrentAccount() async {
    final key = await _accountKey();
    if (key.isEmpty) {
      await clearSelection(restore: true);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final selected = (prefs.getString(_selKey(key)) ?? '').trim();
    if (selected == personalId) {
      final saved = prefs.getInt(_personalSeedKey(key));
      if (saved == null) {
        await clearSelection(restore: true);
        return;
      }
      _personalTheme = OccasionTheme(
        id: personalId,
        nameAr: 'مظهر هذا الحساب',
        nameEn: 'This account',
        detailAr: 'يظهر لهذا الرقم فقط على هذا الجهاز',
        detailEn: 'Visible only for this number on this device',
        seed: Color(saved),
        icon: appGlyph(Icons.phone_android_rounded),
        mode: _mode(prefs.getString(_personalModeKey(key))),
        personal: true,
      );
      selectedId.value = personalId;
      accentSeedNotifier.value = _personalTheme!.seed;
      await onApplyMode?.call(_personalTheme!.mode);
      return;
    }
    final live = byId(selected);
    if (live != null && !live.personal) {
      selectedId.value = live.id;
      accentSeedNotifier.value = live.seed;
      await onApplyMode?.call(live.mode);
      return;
    }
    if (selected.isNotEmpty) {
      await prefs.remove(_selKey(key));
    }
    selectedId.value = '';
    _personalTheme = null;
    await _restoreBase(key);
  }

  static Future<void> select(String id) async {
    final theme = byId(id);
    final key = await _accountKey();
    if (theme == null || key.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await _rememberBase(key, prefs);
    selectedId.value = id;
    accentSeedNotifier.value = theme.seed;
    await prefs.setString(_selKey(key), id);
    await onApplyMode?.call(theme.mode);
    final uid = _uid();
    if (uid.isNotEmpty && !theme.personal) {
      await prefs.setString(_promptKey(uid, id), 'applied');
    }
  }

  static Future<void> savePersonal({
    required Color seed,
    ThemeMode mode = ThemeMode.system,
  }) async {
    final key = await _accountKey();
    if (key.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await _rememberBase(key, prefs);
    await prefs.setInt(_personalSeedKey(key), seed.toARGB32());
    await prefs.setString(_personalModeKey(key), _modeToken(mode));
    await prefs.setString(_selKey(key), personalId);
    _personalTheme = OccasionTheme(
      id: personalId,
      nameAr: 'مظهر هذا الحساب',
      nameEn: 'This account',
      detailAr: 'يظهر لهذا الرقم فقط على هذا الجهاز',
      detailEn: 'Visible only for this number on this device',
      seed: seed,
      icon: appGlyph(Icons.phone_android_rounded),
      mode: mode,
      personal: true,
    );
    selectedId.value = personalId;
    accentSeedNotifier.value = seed;
    await onApplyMode?.call(mode);
  }

  /// تغيير طريقة الدخول يلغي التخصيص الشخصي لهذا الرقم.
  static Future<void> noteLoginMethod(String kind) async {
    final key = await _accountKey();
    if (key.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final prev = prefs.getString(_methodKey(key));
    await prefs.setString(_methodKey(key), kind);
    if (prev == null || prev == kind) return;
    if ((prefs.getString(_selKey(key)) ?? '') != personalId) return;
    await prefs.remove(_personalSeedKey(key));
    await prefs.remove(_personalModeKey(key));
    await prefs.remove(_selKey(key));
    _personalTheme = null;
    selectedId.value = '';
    await _restoreBase(key);
  }

  static Future<void> clearSelection({bool restore = true}) async {
    final had = selectedId.value.isNotEmpty;
    final key = await _accountKey();
    selectedId.value = '';
    _personalTheme = null;
    if (!had) return;
    if (key.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_selKey(key));
      if (restore) await _restoreBase(key);
    } else if (restore) {
      await loadAppAccentFromPrefs();
    }
  }

  static Future<OccasionTheme?> peekAnnouncement() async {
    await _pullRemote();
    final uid = _uid();
    if (uid.isEmpty || remote.value.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    for (final theme in remote.value) {
      final mark = prefs.getString(_promptKey(uid, theme.id));
      if (mark == 'never' || mark == 'applied') continue;
      return theme;
    }
    return null;
  }

  static Future<void> markAnnouncement(String id, String mark) async {
    final uid = _uid();
    if (uid.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_promptKey(uid, id), mark);
  }

  static Future<void> publish({
    required String id,
    required String nameAr,
    required String nameEn,
    required String detailAr,
    required String detailEn,
    required Color seed,
    required ThemeMode mode,
    required String imageUrl,
    required bool published,
  }) async {
    await Supabase.instance.client.from('platform_occasion_themes').upsert({
      'id': id,
      'enabled': published,
      'published': published,
      'name_ar': nameAr.trim(),
      'name_en': nameEn.trim(),
      'detail_ar': detailAr.trim(),
      'detail_en': detailEn.trim(),
      'seed_hex':
          '#${seed.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
      'image_url': imageUrl.trim(),
      'brightness': _modeToken(mode),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    await _pullRemote();
    await _applyStoredForCurrentAccount();
  }

  static Future<void> remove(String id) async {
    await Supabase.instance.client
        .from('platform_occasion_themes')
        .delete()
        .eq('id', id);
    await _pullRemote();
    if (selectedId.value == id) {
      await clearSelection(restore: true);
    }
  }

  static Future<void> _rememberBase(String key, SharedPreferences prefs) async {
    if (prefs.containsKey(_baseKey(key))) return;
    await prefs.setString(
      _baseKey(key),
      _modeToken(currentMode?.call() ?? ThemeMode.system),
    );
    await prefs.setInt(_baseSeedKey(key), accentSeedNotifier.value.toARGB32());
  }

  static Future<void> _restoreBase(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final seed = prefs.getInt(_baseSeedKey(key));
    final mode = _mode(prefs.getString(_baseKey(key)));
    await prefs.remove(_baseKey(key));
    await prefs.remove(_baseSeedKey(key));
    if (seed != null) {
      accentSeedNotifier.value = Color(seed);
    } else {
      await loadAppAccentFromPrefs();
    }
    await onApplyMode?.call(mode);
  }

  static Future<String> _accountKey() async {
    try {
      final raw = await FastLoginService.getUsernameNationalId();
      final digits = FastLoginService.normalizeDigits(raw ?? '');
      if (digits.length >= 10) return digits;
    } catch (_) {}
    return _uid();
  }

  static String _uid() {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  static String _selKey(String key) => 'occasion_sel_$key';
  static String _personalSeedKey(String key) => 'occasion_personal_seed_$key';
  static String _personalModeKey(String key) => 'occasion_personal_mode_$key';
  static String _baseKey(String key) => 'occasion_base_$key';
  static String _baseSeedKey(String key) => 'occasion_base_seed_$key';
  static String _methodKey(String key) => 'occasion_method_$key';
  static String _promptKey(String uid, String id) =>
      'occasion_prompt_${uid}_$id';

  static ThemeMode _mode(String? raw) {
    switch ((raw ?? '').trim()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String _modeToken(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  static Color _color(String? hex, Color fallback) {
    final raw = (hex ?? '').replaceAll('#', '').trim();
    if (raw.length != 6 && raw.length != 8) return fallback;
    final value = int.tryParse(raw.length == 6 ? 'FF$raw' : raw, radix: 16);
    if (value == null) return fallback;
    return Color(value);
  }

  static IconData _iconFor(String id) {
    for (final template in templates) {
      if (template.id == id) return template.icon;
    }
    return Icons.auto_awesome_rounded;
  }
}
