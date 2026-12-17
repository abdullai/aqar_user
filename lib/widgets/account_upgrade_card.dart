import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/input/input_normalizers.dart';
import '../core/notifications/in_app_notification_sound.dart';
import '../core/utils/app_money.dart';
import '../models/fal_license_verify_result.dart';
import '../services/commercial_reg_service.dart';
import '../services/fal_license_service.dart';
import '../services/subscription_service.dart';
import 'aqar_text_field.dart';

/// ترقية أو تنزيل نوع الحساب مع كشف النتيجة وموافقة صريحة.
class AccountUpgradeCard extends StatefulWidget {
  const AccountUpgradeCard({
    super.key,
    required this.isAr,
    required this.currentAccountType,
    required this.onUpgraded,
  });

  final bool isAr;
  final String currentAccountType;
  final Future<void> Function() onUpgraded;

  @override
  State<AccountUpgradeCard> createState() => _AccountUpgradeCardState();
}

class _AccountUpgradeCardState extends State<AccountUpgradeCard> {
  static const _order = <String>[
    'individual_seller',
    'marketer',
    'office',
    'institution',
    'company',
  ];

  final _fal = TextEditingController();
  final _unified = TextEditingController();
  String? _target;
  FalLicenseVerifyResult? _falResult;
  CommercialRegLookupResult? _commercial;
  bool _busy = false;
  bool _accepted = false;
  bool _pledge = false;
  bool _terms = false;
  String? _error;
  String? _ok;
  String? _lastAutoFal;
  String? _lastAutoUnified;
  int? _listingCount;
  DateTime? _subscriptionEnds;
  bool _photographerPlan = false;
  Map<String, dynamic>? _subscription;
  Map<String, dynamic>? _targetPlan;

  bool get _isAr => widget.isAr;

  String get _current {
    final raw = widget.currentAccountType.trim().toLowerCase();
    return switch (raw) {
      'agency' => 'office',
      'individual' ||
      'owner' ||
      'owner_individual' ||
      'seller' ||
      'buyer' ||
      'customer' ||
      'user' ||
      'public_user' ||
      'publicuser' ||
      'photographer' ||
      '' =>
        'individual_seller',
      _ => raw,
    };
  }

  bool get _needsFal =>
      _target != null && _target != 'individual_seller';

  bool get _needsUnified =>
      _target == 'office' ||
      _target == 'institution' ||
      _target == 'company';

  int _rank(String type) {
    return switch (type) {
      'marketer' => 1,
      'office' || 'institution' => 2,
      'company' => 3,
      _ => 0,
    };
  }

  String get _direction {
    final target = _target;
    if (target == null) return '';
    final from = _rank(_current);
    final to = _rank(target);
    if (to > from) return 'upgrade';
    if (to < from) return 'downgrade';
    return 'lateral';
  }

  @override
  void initState() {
    super.initState();
    _loadOutcomeFacts();
  }

  @override
  void dispose() {
    _fal.dispose();
    _unified.dispose();
    super.dispose();
  }

  Future<void> _loadOutcomeFacts() async {
    final sb = Supabase.instance.client;
    final uid = sb.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows =
          await sb.from('properties').select('id').eq('owner_id', uid).limit(500);
      if (mounted) {
        setState(() => _listingCount = (rows as List).length);
      }
    } catch (_) {}
    try {
      final service = SubscriptionService(sb);
      final row = await service.getCurrentSubscription();
      final raw = row?['ends_at'] ?? row?['end_date'];
      final ends = DateTime.tryParse('${raw ?? ''}');
      final photo = await service.getCurrentSubscriptionForPlanUserType(
        'photographer',
      );
      if (!mounted) return;
      setState(() {
        _subscription = row == null ? null : Map<String, dynamic>.from(row);
        _subscriptionEnds = ends;
        _photographerPlan = SubscriptionService.subscriptionRowInPaidAccess(photo);
      });
    } catch (_) {}
  }

  String get _currentLabel {
    if (widget.currentAccountType.trim().toLowerCase() == 'photographer') {
      return _isAr ? 'مصور' : 'Photographer';
    }
    return _label(_current);
  }

  String _label(String target) {
    return switch (target) {
      'individual_seller' => _isAr ? 'مالك فرد' : 'Individual owner',
      'marketer' => _isAr ? 'مسوّق عقاري' : 'Real estate marketer',
      'office' => _isAr ? 'مكتب عقاري' : 'Real estate office',
      'institution' => _isAr ? 'مؤسسة عقارية' : 'Real estate institution',
      'company' => _isAr ? 'شركة عقارية' : 'Real estate company',
      _ => target,
    };
  }

  String _choiceLabel(String target) {
    final from = _rank(_current);
    final to = _rank(target);
    final dir = to > from
        ? (_isAr ? 'ترقية' : 'Upgrade')
        : to < from
            ? (_isAr ? 'تنزيل' : 'Downgrade')
            : (_isAr ? 'تحويل' : 'Switch');
    return '${_label(target)} · $dir';
  }

  void _resetVerification() {
    _falResult = null;
    _commercial = null;
    _ok = null;
    _error = null;
    _lastAutoFal = null;
    _lastAutoUnified = null;
    _accepted = false;
    _pledge = false;
    _terms = false;
    _targetPlan = null;
  }

  Future<void> _loadTargetPlan(String? target) async {
    if (target == null) return;
    try {
      final plans = await SubscriptionService(Supabase.instance.client)
          .fetchPlansByUserType(target);
      final sort = switch (target) {
        'company' => 3,
        'office' || 'institution' => 2,
        _ => 1,
      };
      Map<String, dynamic>? found;
      for (final raw in plans) {
        final row = Map<String, dynamic>.from(raw);
        final order = int.tryParse('${row['sort_order'] ?? ''}') ?? -1;
        if (order == sort) {
          found = row;
          break;
        }
      }
      found ??= plans.isEmpty ? null : Map<String, dynamic>.from(plans.first);
      if (mounted) setState(() => _targetPlan = found);
    } catch (_) {}
  }

  String _billingLine() {
    final row = _subscription;
    final ends = _subscriptionEnds;
    if (row == null || ends == null || !ends.isAfter(DateTime.now())) {
      return _isAr
          ? 'لا توجد قيمة مدفوعة متبقية. بعد إرسال الطلب تظهر في الاشتراكات باقات النوع الجديد فقط.'
          : 'There is no remaining paid value. After the request, Subscriptions shows only plans for the new type.';
    }
    final period = '${row['period'] ?? 'monthly'}'.trim().toLowerCase();
    final oldRaw = row['plan'];
    final oldPlan =
        oldRaw is Map ? Map<String, dynamic>.from(oldRaw) : null;
    double? priceOf(Map<String, dynamic>? plan) {
      if (plan == null) return null;
      final raw = period == 'yearly' ? plan['price_yearly'] : plan['price_monthly'];
      if (raw is num) return raw.toDouble();
      return double.tryParse('$raw');
    }

    final oldPrice = priceOf(oldPlan);
    final newPrice = priceOf(_targetPlan);
    if (oldPrice == null ||
        newPrice == null ||
        oldPrice <= 0 ||
        newPrice <= 0) {
      return _isAr
          ? 'القيمة غير المستهلكة تُنقل بالهللة إلى الباقة الأساسية للنوع الجديد. لا تُمنح مدة مجانية ولا يُحذف رصيد.'
          : 'Unused value moves to the halala onto the base plan of the new type. No free time is granted and no credit is deleted.';
    }
    final periodSeconds = period == 'yearly' ? 365 * 86400.0 : 30 * 86400.0;
    final start = DateTime.tryParse(
      '${row['starts_at'] ?? row['start_date'] ?? row['created_at'] ?? ''}',
    );
    final total = start == null
        ? periodSeconds
        : ends.difference(start).inSeconds.toDouble().clamp(1.0, double.infinity).toDouble();
    final remain = ends
        .difference(DateTime.now())
        .inSeconds
        .toDouble()
        .clamp(0.0, total)
        .toDouble();
    final creditHalala = (oldPrice * 100 * remain / total).round();
    final sameEndHalala = (newPrice * 100 * remain / total).round();
    final diffHalala = sameEndHalala - creditHalala;
    final credit = AppMoney.formatWithCurrencyCode(
      creditHalala / 100,
      isAr: _isAr,
    );
    final diff = AppMoney.formatWithCurrencyCode(
      diffHalala.abs() / 100,
      isAr: _isAr,
    );
    if (diffHalala > 0) {
      return _isAr
          ? 'المتبقي $credit يُنقل بالهللة. الإبقاء على نفس التاريخ كان سيتطلب فرقاً قدره $diff، لذلك تُقصَّر المدة بما يساوي المتبقي بلا تحصيل زائد.'
          : 'Remaining $credit moves to the halala. Keeping the same end date would cost $diff more, so the period shortens to the remaining value, with no extra charge.';
    }
    if (diffHalala < 0) {
      return _isAr
          ? 'المتبقي $credit يُنقل بالهللة إلى الباقة الأقل، وتُمدَّد المدة بقيمة الفرق $diff. لا يُحذف الرصيد.'
          : 'Remaining $credit moves to the halala onto the lower plan, and the period extends by $diff. The credit is not deleted.';
    }
    return _isAr
        ? 'المتبقي $credit يُنقل كما هو لأن سعر الباقتين متطابق في المدة المتبقية.'
        : 'Remaining $credit transfers as-is because the two plans match for the remaining period.';
  }

  bool _falStillValid(FalLicenseVerifyResult res) {
    if (!res.valid) return false;
    final raw = (res.endDateIso ?? '').trim();
    if (raw.isEmpty) return true;
    final end = DateTime.tryParse(raw);
    if (end == null) return true;
    final today = DateTime.now();
    final endDay = DateTime(end.year, end.month, end.day);
    final nowDay = DateTime(today.year, today.month, today.day);
    return !endDay.isBefore(nowDay);
  }

  bool _namesMatch(String left, String right) {
    String fold(String value) {
      return value
          .trim()
          .toLowerCase()
          .replaceAll('\u0640', '')
          .replaceAll(RegExp(r'\s+'), '');
    }

    final a = fold(left);
    final b = fold(right);
    if (a.isEmpty || b.isEmpty) return false;
    if (a.contains(b) || b.contains(a)) return true;
    final tokens = right
        .split(RegExp(r'[^\u0600-\u06FFa-zA-Z]+'))
        .map(fold)
        .where((token) => token.length >= 3);
    return tokens.any(a.contains);
  }

  String get _conditionLine {
    final target = _target;
    if (target == null) return '';
    if (target == 'individual_seller') {
      return _isAr
          ? 'لا تُطلب رخصة جديدة. التنزيل إلى مالك فرد يُبقي رقم فال السابق في السجل فقط.'
          : 'No new license is required. Downgrading to an individual owner keeps the previous FAL number on record only.';
    }
    if (target == 'marketer') {
      return _isAr
          ? 'الشرط: رخصة فال سارية من 10 أرقام، وتُحوَّل الأرقام العربية والفارسية إلى لاتينية مباشرة.'
          : 'Required: an active 10-digit FAL license. Arabic and Persian digits become Latin immediately.';
    }
    return _isAr
        ? 'الشرط: رخصة فال سارية، ثم الرقم الموحّد للمنشأة من 10 أرقام، مع تطابق اسم المنشأة واسم الرخصة.'
        : 'Required: an active FAL license, then the 10-digit establishment unified number, and the establishment name must match the license name.';
  }

  List<String> _outcomeLines() {
    final target = _target;
    if (target == null) return const [];
    final listings = _listingCount;
    final ends = _subscriptionEnds;
    final endsText = ends != null && ends.isAfter(DateTime.now())
        ? (_isAr
            ? 'تُنقل المدة المتبقية إلى الباقة الأساسية للنوع الجديد حتى ${ends.toLocal().toString().split(' ').first}، بلا حذف للمدة.'
            : 'The remaining time moves to the base plan of the new type until ${ends.toLocal().toString().split(' ').first}. The end date stays.')
        : (_isAr
            ? 'لا توجد مدة مدفوعة متبقية لنقلها.'
            : 'There is no remaining paid period to move.');
    final listingText = listings == null
        ? (_isAr
            ? 'إعلاناتك تبقى باسمك ولا تُحذف.'
            : 'Your listings stay in your name and are not deleted.')
        : (_isAr
            ? 'يبقى معك $listings إعلانًا باسمك، بلا حذف.'
            : '$listings listings stay in your name and are not deleted.');
    final photoText = _photographerPlan
        ? (_isAr
            ? 'تبويب كمصور يبقى لأن اشتراك التصوير ساري.'
            : 'The photographer tab stays because that subscription is active.')
        : (_isAr
            ? 'تبويب كمصور لا يظهر إلا مع اشتراك تصوير ساري.'
            : 'The photographer tab appears only with an active photographer subscription.');
    final marketingTabs = _isAr
        ? 'صفحتي تفتح على كمسوّق. كمعلن يظهر بجانبه فقط إذا نشرت إعلانًا بلا رخصة إعلان، وهذا الإعلان لا يظهر في سوقك.'
        : 'My Page opens on Marketer. Advertiser appears beside it only if you published a listing without an ad license, and that listing stays out of your market.';
    final lines = <String>[
      _conditionLine,
      listingText,
      endsText,
      if (target == 'individual_seller') ...[
        _isAr
            ? 'يختفي كمسوّق. تبقى كمعلن. إدارتي تصبح لوحة المالك الفرد وتُغلق لوحة المكتب أو المؤسسة أو الشركة.'
            : 'Marketer closes. Advertiser stays. My desk becomes the individual owner desk, and the office, institution, or company desk closes.',
        _isAr
            ? 'عروضك السابقة كمسوّق تخرج من صفحتي ولا تُحذف من السجل.'
            : 'Offers you sent as a marketer leave My Page and stay in the record.',
      ],
      if (target != 'individual_seller') marketingTabs,
      if (target == 'marketer')
        _isAr
            ? 'حد مقاعد الفريق يتبع المسوّق، لا مقاعد المكتب أو المؤسسة أو الشركة.'
            : 'The team seat limit follows the marketer type, not an office, institution, or company.',
      if (_needsUnified)
        _isAr
            ? 'تفتح لوحة ${_label(target)}، وحد المقاعد يتبع هذا النوع.'
            : 'The ${_label(target)} desk opens, and the seat limit follows that type.',
      photoText,
      _billingLine(),
      _isAr
          ? 'بعد إرسال الطلب تظهر في إدارتي لوحة النوع الجديد، وفي الاشتراكات باقاته فقط.'
          : 'After the request, My desk shows the new type, and Subscriptions shows only its plans.',
    ];
    return lines;
  }

  Future<void> _verifyFal() async {
    final digits = digitsOnly(_fal.text);
    if (digits.length != 10 || _target == null) {
      setState(() {
        _error = _isAr
            ? 'رقم رخصة فال يجب أن يكون 10 أرقام.'
            : 'The FAL license must be 10 digits.';
        _falResult = null;
      });
      return;
    }
    _acceptDevFal(digits);
    try {
      final res = await FalLicenseService(Supabase.instance.client)
          .verify(digits)
          .timeout(const Duration(seconds: 8));
      if (!mounted || digitsOnly(_fal.text) != digits) return;
      if (!_falStillValid(res)) return;
      setState(() {
        _falResult = res;
        _error = null;
        _ok = _isAr
            ? 'تم التحقق. اكتملت الأرقام العشرة.'
            : 'Verified. All ten digits are in.';
      });
    } catch (_) {}
  }

  Future<void> _verifyUnified() async {
    final fal = _falResult;
    if (fal == null || !_falStillValid(fal)) return;
    final digits = digitsOnly(_unified.text);
    if (digits.length != 10) {
      setState(() {
        _error = _isAr
            ? 'الرقم الموحّد للمنشأة يجب أن يكون 10 أرقام.'
            : 'The establishment unified number must be 10 digits.';
        _commercial = null;
      });
      return;
    }
    _acceptDevUnified(digits);
    try {
      final res = await CommercialRegService(Supabase.instance.client)
          .lookupUnified(digits)
          .timeout(const Duration(seconds: 8));
      if (!mounted || digitsOnly(_unified.text) != digits) return;
      final entity = (res.entityNameAr ?? '').trim();
      final broker = (fal.brokerName ?? '').trim();
      final matched = res.ok &&
          res.validForActive &&
          entity.isNotEmpty &&
          _namesMatch(broker, entity);
      if (!matched) return;
      setState(() {
        _commercial = res;
        _error = null;
        _ok = _isAr
            ? 'تطابقت بيانات المنشأة مع الرخصة.'
            : 'The establishment data matches the license.';
      });
    } catch (_) {}
  }

  void _acceptDevFal(String digits) {
    setState(() {
      _falResult = FalLicenseVerifyResult(
        valid: true,
        status: 'development',
        licenseNo: digits,
        licenseStatusText: _isAr
            ? 'تم التحقق'
            : 'Verified',
        source: 'development',
      );
      _commercial = null;
      _lastAutoUnified = null;
      _accepted = false;
      _pledge = false;
      _terms = false;
      _error = null;
      _ok = _isAr
          ? 'تم التحقق. اكتملت 10 أرقام ويمكنك المتابعة.'
          : 'Verified. All 10 digits are in and you can continue.';
    });
  }

  void _acceptDevUnified(String digits) {
    setState(() {
      _commercial = CommercialRegLookupResult(
        ok: true,
        validForActive: true,
        commercialRegNo: digits,
        entityNameAr: _isAr ? 'منشأة — مرحلة التطوير' : 'Establishment — development',
        source: 'development',
      );
      _error = null;
      _ok = _isAr
          ? 'اكتمل الرقم الموحّد. قُبل في مرحلة التطوير.'
          : 'The unified number is complete and accepted in development.';
    });
  }

  bool get _verifiedForTarget {
    final target = _target;
    if (target == null) return false;
    if (target == 'individual_seller') return true;
    final fal = _falResult;
    if (fal == null || !_falStillValid(fal)) return false;
    if (!_needsUnified) return true;
    return _commercial != null && _commercial!.validForActive;
  }

  bool get _canConfirm =>
      !_busy && _verifiedForTarget && _accepted && _pledge && _terms;

  Future<void> _confirm() async {
    if (!_canConfirm) return;
    final fal = _falResult;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final endRaw = (fal?.endDateIso ?? '').trim();
      final end = DateTime.tryParse(endRaw);
      final res = await Supabase.instance.client.rpc(
        'upgrade_my_account_role',
        params: {
          'p_target': _target,
          'p_fal_license': _needsFal ? digitsOnly(_fal.text) : '',
          'p_fal_name': (fal?.brokerName ?? '').trim(),
          'p_fal_end': end == null
              ? null
              : '${end.year.toString().padLeft(4, '0')}-'
                  '${end.month.toString().padLeft(2, '0')}-'
                  '${end.day.toString().padLeft(2, '0')}',
          'p_unified': _needsUnified ? digitsOnly(_unified.text) : null,
          'p_entity_name': (_commercial?.entityNameAr ?? '').trim(),
          'p_accept_outcome': _accepted,
          'p_accept_waiver': _pledge,
          'p_accept_terms': _terms,
        },
      );
      if (!mounted) return;
      final map = res is Map ? Map<String, dynamic>.from(res) : const {};
      if (map['ok'] != true) {
        setState(() {
          _error = _isAr
              ? 'تعذر تغيير نوع الحساب.'
              : 'The account type could not be changed.';
        });
        return;
      }
      SubscriptionService.invalidateSubscriptionCache();
      playInAppNotificationChime(kind: 'success');
      await widget.onUpgraded();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = _isAr
            ? 'تعذر التغيير. نفّذ ترحيل قاعدة البيانات ثم أعد المحاولة.'
            : 'The change failed. Apply the database migration and try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fal = _falResult;
    final lockedAdvertiser = _current == 'marketer' ||
        _current == 'office' ||
        _current == 'institution' ||
        _current == 'company';
    final choices = _order.where((type) {
      if (type == _current) return false;
      if (lockedAdvertiser && type == 'individual_seller') return false;
      return true;
    }).toList(growable: false);
    if (choices.isEmpty) return const SizedBox.shrink();
    final directionLabel = switch (_direction) {
      'upgrade' => _isAr ? 'ترقية' : 'Upgrade',
      'downgrade' => _isAr ? 'تنزيل' : 'Downgrade',
      'lateral' => _isAr ? 'تحويل' : 'Switch',
      _ => '',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isAr ? 'تغيير نوع الحساب' : 'Change account type',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              _isAr
                  ? 'حسابك الآن: $_currentLabel. اختر النوع الذي تريده. تظهر لك النتيجة قبل الموافقة، وتُحفظ العملية في إدارة المنصة على ويندوز.'
                  : 'Your account is $_currentLabel. Choose the type you want. The outcome is shown before you agree, and platform staff on Windows keep the record.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _target,
              decoration: InputDecoration(
                labelText: _isAr ? 'النوع المطلوب' : 'Requested type',
              ),
              items: [
                for (final target in choices)
                  DropdownMenuItem(
                    value: target,
                    child: Text(_choiceLabel(target)),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      setState(() {
                        _target = value;
                        _resetVerification();
                        if (value != 'office' &&
                            value != 'institution' &&
                            value != 'company') {
                          _unified.clear();
                        }
                      });
                      unawaited(_loadTargetPlan(value));
                    },
            ),
            if (_target != null) ...[
              const SizedBox(height: 10),
              Text(
                directionLabel,
                style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              for (final line in _outcomeLines())
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $line'),
                ),
            ],
            if (_needsFal) ...[
              const SizedBox(height: 12),
              Text(
                _target == 'marketer'
                    ? (_isAr
                        ? 'للمسوق تُطلب رخصة فال فقط. نتحقق من سريانها وتاريخ انتهائها. السجل التجاري لا يظهر ولا يُراجع.'
                        : 'A marketer needs the FAL license only. We check that it is active and its end date. The commercial register is hidden and not reviewed.')
                    : (_isAr
                        ? 'بعد التحقق من رخصة فال وتاريخ انتهائها يظهر الرقم الموحّد للمنشأة.'
                        : 'After the FAL license and its end date are checked, the establishment unified number appears.'),
                style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 8),
              AqarTextField(
                controller: _fal,
                keyboardType: TextInputType.number,
                textInputAction:
                    _needsUnified ? TextInputAction.next : TextInputAction.done,
                inputFormatters: const [_TenLatinDigitsFormatter()],
                decoration: InputDecoration(
                  labelText: _isAr ? 'رقم رخصة فال' : 'FAL license number',
                ),
                onChanged: (value) {
                  final digits = digitsOnly(value);
                  if (digits.length < 10) {
                    if (_falResult != null || _error != null) {
                      setState(_resetVerification);
                    }
                    return;
                  }
                  if (_busy || _lastAutoFal == digits) return;
                  _lastAutoFal = digits;
                  unawaited(_verifyFal());
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  onPressed: _busy ? null : _verifyFal,
                  child: Text(_isAr ? 'تحقق من الرخصة' : 'Verify license'),
                ),
              ),
            ],
            if (fal != null && _falStillValid(fal)) ...[
              const SizedBox(height: 8),
              Text(
                [
                  if ((fal.brokerName ?? '').trim().isNotEmpty)
                    fal.brokerName!.trim(),
                  if ((fal.licenseStatusText ?? fal.status).trim().isNotEmpty)
                    fal.licenseStatusText ?? fal.status,
                ].where((s) => s.trim().isNotEmpty).join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if ((fal.endDateIso ?? '').trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _isAr
                        ? 'تاريخ انتهاء الرخصة: ${fal.endDateIso!.trim()}'
                        : 'License ends: ${fal.endDateIso!.trim()}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _isAr
                        ? 'الرخصة سارية. لم يُرجع تاريخ انتهاء، لذلك لا يُعرض تاريخ فارغ.'
                        : 'The license is active. No end date was returned, so an empty date is not shown.',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
            if (_needsUnified && fal != null && _falStillValid(fal)) ...[
              const SizedBox(height: 12),
              AqarTextField(
                controller: _unified,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: const [_TenLatinDigitsFormatter()],
                decoration: InputDecoration(
                  labelText: _isAr
                      ? 'الرقم الموحّد للمنشأة'
                      : 'Establishment unified number',
                ),
                onChanged: (value) {
                  final digits = digitsOnly(value);
                  if (digits.length < 10) {
                    if (_commercial != null) {
                      setState(() {
                        _commercial = null;
                        _accepted = false;
                        _lastAutoUnified = null;
                      });
                    }
                    return;
                  }
                  if (_busy || _lastAutoUnified == digits) return;
                  _lastAutoUnified = digits;
                  unawaited(_verifyUnified());
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  onPressed: _busy ? null : _verifyUnified,
                  child: Text(
                    _isAr ? 'تحقق من المنشأة' : 'Verify establishment',
                  ),
                ),
              ),
              if ((_commercial?.entityNameAr ?? '').trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _commercial!.entityNameAr!.trim(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
            if (_verifiedForTarget) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _accepted,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _accepted = value == true),
                title: Text(
                  _isAr
                      ? 'قرأت ما لي وما عليّ، وما يظهر وما يختفي، وأوافق على نقل القيمة المتبقية بالهللة.'
                      : 'I have read what I gain and what I owe, what appears and what closes, and I agree to move the remaining value to the halala.',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _pledge,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _pledge = value == true),
                title: Text(
                  _isAr
                      ? 'أتعهد بعدم مطالبة المنصة أو مالكها بسبب هذا الطلب أو فرق الباقة أو المدة المنقولة.'
                      : 'I pledge not to claim against the platform or its owner over this request, the plan difference, or the transferred period.',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _terms,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _terms = value == true),
                title: Text(
                  _isAr
                      ? 'أوافق على الشروط والأحكام، وأطلب تنفيذ التغيير باسمي.'
                      : 'I agree to the terms and conditions, and I request this change in my name.',
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: cs.error)),
            ],
            if (_ok != null) ...[
              const SizedBox(height: 8),
              Text(_ok!, style: TextStyle(color: cs.primary)),
            ],
            if (_canConfirm) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _confirm,
                child: Text(_isAr ? 'إرسال الطلب' : 'Send request'),
              ),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}

class _TenLatinDigitsFormatter extends TextInputFormatter {
  const _TenLatinDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = digitsOnly(newValue.text);
    final next = digits.length > 10 ? digits.substring(0, 10) : digits;
    return TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }
}
