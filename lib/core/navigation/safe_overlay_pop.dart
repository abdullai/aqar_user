import 'package:flutter/material.dart';

import 'programmatic_pop_guard.dart';

/// إغلاق الصفحة/الطبقة الحالية دون إسقاط هيكل اللوحة إلى تبويب الرئيسية
/// ودون الخروج إلى شاشة تسجيل الدخول.
///
/// ترتيب الإغلاق (طبقة واحدة في كل مرة):
/// 1) الملاح المحلي إن كان فوق الجذر وليس هيكل التطبيق
/// 2) ملاح جسم اللوحة (إعدادات / إدارتي / مفضلة…)
/// 3) الملاح الجذر إن كان فوق هيكل اللوحة (تفاصيل / خريطة / دردشة / دعم)
///
/// لا يُغلق المسار الأول ولا مسارات `/` و`/userDashboard` ولا مسارات الدخول.
abstract final class SafeOverlayPop {
  /// يُحقَن من [UserDashboard] — يغلق مساراً واحداً من جسم اللوحة فقط.
  static bool Function()? popNested;

  /// يُحقَن من [UserDashboard] — يفحص جسم اللوحة دون تنفيذ عملية إغلاق.
  static bool Function()? canPopNested;

  /// ملاح جسم اللوحة. إغلاق صفحة فوقه يمر من [popNested] ليعيد التبويب السابق.
  static GlobalKey<NavigatorState>? nestedNavigatorKey;

  /// يُحقَن من [UserDashboard] — رجوع إيماءة السحب حين لا توجد صفحة فوق اللوحة.
  static VoidCallback? shellBack;

  /// يحدد إن كان هناك مسار ظاهر يمكن إغلاقه دون إسقاط هيكل التطبيق.
  /// يستخدمه شريط الصفحة حتى لا يعرض زر X لا يملك عملية إغلاق حقيقية.
  static bool canPop({
    NavigatorState? root,
    NavigatorState? nested,
    bool Function()? popNestedOverride,
  }) {
    if (root != null && _hasOverlay(root)) return true;
    final nestedCanPop = canPopNested;
    if (nestedCanPop?.call() == true) return true;
    if (nested != null && _hasOverlay(nested)) return true;
    return false;
  }

  static bool _hasOverlay(NavigatorState nav) {
    if (!nav.canPop()) return false;
    final top = peekTop(nav);
    return top is PopupRoute || !isShellRoute(top);
  }

  static bool isAppShellName(String? name) {
    final n = (name ?? '').trim().toLowerCase();
    if (n.isEmpty) return false;
    if (n == '/' ||
        n == '/userdashboard' ||
        n == '/dashboard' ||
        n == '/dashboard/root' ||
        n == '/start' ||
        n == '/postloginhome' ||
        n == '/postlogin') {
      return true;
    }
    if (n == '/login' ||
        n.startsWith('/login') ||
        n.contains('fastlogin') ||
        n.contains('verify') ||
        n.contains('password') && n.contains('setup')) {
      return true;
    }
    return false;
  }

  static bool isShellRoute(Route<dynamic>? route) {
    if (route == null) return true;
    if (route.isFirst) return true;
    return isAppShellName(route.settings.name);
  }

  static void _pop(NavigatorState nav, [Object? result]) {
    ProgrammaticPopGuard.run(() => nav.pop(result));
  }

  static Route<dynamic>? peekTop(NavigatorState nav) {
    Route<dynamic>? top;
    try {
      nav.popUntil((route) {
        top = route;
        return true;
      });
    } catch (_) {}
    return top;
  }

  static String peekTopName(NavigatorState? nav) {
    if (nav == null) return '';
    return (peekTop(nav)?.settings.name ?? '').trim();
  }

  /// يغلق طبقة واحدة فوق الهيكل — لا يُسقط المسار الأول ولا شاشة الدخول.
  static bool popIfOverlay(NavigatorState nav, [Object? result]) {
    if (!nav.canPop()) return false;
    final top = peekTop(nav);
    // حوارات/شيتات تُغلق دائماً حتى لو حُملت اسماً مشابهاً للهيكل.
    if (top is PopupRoute) {
      _pop(nav, result);
      return true;
    }
    if (isShellRoute(top)) return false;
    _pop(nav, result);
    return true;
  }

  /// رجوع المتصفح/النظام: الطبقة الظاهرة أولاً (جذر) ثم جسم اللوحة.
  static bool popLayer({
    NavigatorState? root,
    NavigatorState? nested,
    bool Function()? popNestedOverride,
  }) {
    if (root != null && popIfOverlay(root)) return true;
    final nestedCanPop = nested?.canPop() ?? (canPopNested?.call() ?? false);
    final nestedPop = popNestedOverride ?? popNested;
    if (nestedCanPop && nestedPop != null) {
      var popped = false;
      ProgrammaticPopGuard.run(() => popped = nestedPop());
      if (popped) return true;
    }
    if (nested != null && popIfOverlay(nested)) return true;
    return false;
  }

  /// يغلق الصفحة التي فيها زر X فقط. لا يمس الجذر ولا يسقط اللوحة إلى الرئيسية.
  static bool pop(BuildContext context, [Object? result]) {
    try {
      final route = ModalRoute.of(context);
      final local = Navigator.of(context);
      if (route is PopupRoute && local.canPop()) {
        _pop(local, result);
        return true;
      }
      if (route != null && !isShellRoute(route) && local.canPop()) {
        _pop(local, result);
        return true;
      }
    } catch (_) {}
    final nestedPop = popNested;
    if (canPopNested?.call() == true && nestedPop != null) {
      var popped = false;
      ProgrammaticPopGuard.run(() => popped = nestedPop());
      return popped;
    }
    return false;
  }
}

/// مكان اللوحة لحظة فتح الصفحة: التبويب الرئيسي وتبويبات صفحتي.
class DashboardReturnPlace {
  const DashboardReturnPlace({
    required this.tab,
    this.role,
    this.owner,
    this.marketer,
  });

  final int tab;
  final int? role;
  final int? owner;
  final int? marketer;
}

/// يربط كل صفحة بالتبويب الذي فُتحت منه.
///
/// الإغلاق يعيد تبويب تلك الصفحة فقط. أي استرجاع لتبويب آخر (غالباً الرئيسية
/// من مسار قديم أو من رجوع المتصفح بعد زر X) يُتجاهل ما دام [pin] فعالاً.
abstract final class DashboardReturnMemory {
  static int? Function()? readTab;
  static void Function(int tab)? writeTab;
  static DashboardReturnPlace? Function()? readPlace;
  static void Function(DashboardReturnPlace place)? writePlace;
  static final Expando<int> _routeTab = Expando<int>('dashboardTab');
  static final Expando<DashboardReturnPlace> _routePlace =
      Expando<DashboardReturnPlace>('dashboardPlace');
  static int? pinnedTab;
  static DateTime? pinUntil;

  static bool tracks(Route<dynamic> route) {
    if (route is PopupRoute<dynamic>) return false;
    if (route is! PageRoute<dynamic>) return false;
    return !SafeOverlayPop.isShellRoute(route);
  }

  /// يثبت تبويب الفتح طوال بقاء الصفحة، لا لمدة قصيرة تنتهي والمستخدم ما زال داخلها.
  static void pin(int tab, {Duration tail = const Duration(hours: 12)}) {
    pinnedTab = tab;
    pinUntil = DateTime.now().add(tail);
  }

  /// يمدّد الحماية دون استبدال تبويب الفتح الأول.
  static void extendPin(
    int tab, {
    Duration tail = const Duration(hours: 12),
  }) {
    pinnedTab ??= tab;
    pinUntil = DateTime.now().add(tail);
  }

  static void clearPin() {
    pinnedTab = null;
    pinUntil = null;
  }

  static void releasePin() => clearPin();

  static bool blocks(int saved) {
    final pin = pinnedTab;
    final until = pinUntil;
    if (pin == null || until == null) return false;
    if (!DateTime.now().isBefore(until)) {
      pinnedTab = null;
      pinUntil = null;
      return false;
    }
    return saved != pin;
  }

  static void attach(Route<dynamic> route) {
    final place = readPlace?.call();
    if (place != null) {
      _routePlace[route] = place;
      _routeTab[route] = place.tab;
      return;
    }
    final tab = readTab?.call();
    if (tab == null) return;
    _routeTab[route] = tab;
  }

  static void restoreRoute(Route<dynamic> route) {
    final place = _routePlace[route];
    _routePlace[route] = null;
    final tab = place?.tab ?? _routeTab[route];
    _routeTab[route] = null;
    if (place != null) {
      if (blocks(place.tab)) return;
      final write = writePlace;
      if (write != null) {
        write(place);
        return;
      }
    }
    if (tab == null || blocks(tab)) return;
    writeTab?.call(tab);
  }
}
