import 'package:flutter/foundation.dart';

import 'compound_display_name.dart';

/// Localized time-of-day greeting for the dashboard app bar.
@immutable
abstract final class DashboardGreeting {
  /// [displayName] — first name or short display string; empty falls back to generic home title.
  static String appBarLine({
    required bool isAr,
    required String displayName,
  }) {
    final name = displayName.trim();
    if (name.isEmpty) {
      return isAr ? 'الرئيسية' : 'Home';
    }

    // سطر واحد احتياطي: تحية + شريكنا + الاسم.
    return '${partnerSalutationLine(isAr: isAr)} — $name';
  }

  /// توقيت السعودية (UTC+3 بلا DST) — التحية لا تعتمد على ساعة الجهاز.
  static DateTime nowSaudiArabia() {
    return DateTime.now().toUtc().add(const Duration(hours: 3));
  }

  static DateTime _nowSaudiArabia() => nowSaudiArabia();

  /// صباح من 12 منتصف الليل حتى 12 ظهراً، ومساء بعدها.
  static String salutationOnly({required bool isAr, DateTime? riyadhNow}) {
    final h = (riyadhNow ?? _nowSaudiArabia()).hour;
    if (h < 12) {
      return isAr ? 'صباح الخير' : 'Good morning';
    }
    return isAr ? 'مساء الخير' : 'Good evening';
  }

  /// المدة حتى منتصف الليل أو الظهر التالي بتوقيت الرياض.
  static Duration untilNextSalutation(DateTime riyadhNow) {
    final boundary = DateTime.utc(
      riyadhNow.year,
      riyadhNow.month,
      riyadhNow.day,
      riyadhNow.hour < 12 ? 12 : 24,
    );
    return boundary.difference(riyadhNow);
  }

  static String partnerBrand({required bool isAr}) =>
      isAr ? 'شريكنا العقاري' : 'Real estate partner';

  /// سطر التحية العلوي: «صباح الخير شريكنا العقاري».
  static String partnerSalutationLine({required bool isAr}) {
    return '${salutationOnly(isAr: isAr)} ${partnerBrand(isAr: isAr)}';
  }

  static String firstChunk(String fullName) {
    final u = CompoundDisplayName.units(fullName);
    return u.isNotEmpty ? u.first : fullName.trim();
  }

  /// For narrow toolbars: first + last **compound unit**; otherwise full normalized name.
  static String displayNameForAppBar(String fullName, {required bool compact}) {
    return CompoundDisplayName.forToolbar(fullName, compact: compact);
  }
}
