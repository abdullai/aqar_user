import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/account_switch_service.dart';
import '../services/org_team_service.dart';
import '../widgets/account_upgrade_card.dart';

enum AccountChangeMode { independence, changeType }

/// طلب الانفصال أو تغيير النوع، ونموذج الترقية لمن ليس عضواً في فريق.
class BecomeIndependentScreen extends StatefulWidget {
  const BecomeIndependentScreen({
    super.key,
    required this.lang,
    this.mode = AccountChangeMode.independence,
    this.embedded = false,
    this.currentAccountType = '',
    this.onUpgraded,
  });

  final String lang;
  final AccountChangeMode mode;
  final bool embedded;
  final String currentAccountType;
  final Future<void> Function()? onUpgraded;

  @override
  State<BecomeIndependentScreen> createState() =>
      _BecomeIndependentScreenState();
}

class _BecomeIndependentScreenState extends State<BecomeIndependentScreen> {
  static const _types = <String>[
    'individual_seller',
    'marketer',
    'office',
    'institution',
    'company',
    'delete_account',
  ];

  final _reason = TextEditingController();
  final _orgCode = TextEditingController();
  bool _busy = false;
  bool _loadingOrg = true;
  bool _inOrg = false;
  String? _orgId;
  String? _target;
  String? _publicRef;

  final _switchSvc = AccountSwitchService(Supabase.instance.client);
  final _orgSvc = OrgTeamService(Supabase.instance.client);

  bool get _isAr => widget.lang.toLowerCase() != 'en';

  @override
  void initState() {
    super.initState();
    _target = widget.mode == AccountChangeMode.independence
        ? 'individual_seller'
        : null;
    _loadOrg();
  }

  @override
  void dispose() {
    _reason.dispose();
    _orgCode.dispose();
    super.dispose();
  }

  Future<void> _loadOrg() async {
    final ctx = await _orgSvc.myOrgContext();
    if (!mounted) return;
    final orgId = '${ctx?['org_id'] ?? ''}'.trim();
    setState(() {
      _orgId = orgId.isEmpty ? null : orgId;
      _inOrg = orgId.isNotEmpty && orgId != 'null';
      _loadingOrg = false;
    });
  }

  String _label(String type) {
    return switch (type) {
      'individual_seller' => _isAr ? 'مالك فرد' : 'Individual owner',
      'marketer' => _isAr ? 'مسوّق عقاري' : 'Real estate marketer',
      'office' => _isAr ? 'مكتب عقاري' : 'Real estate office',
      'institution' => _isAr ? 'مؤسسة عقارية' : 'Real estate institution',
      'company' => _isAr ? 'شركة عقارية' : 'Real estate company',
      'delete_account' => _isAr ? 'حذف الحساب نهائياً' : 'Delete the account',
      _ => type,
    };
  }

  bool get _needsOrgNumber =>
      _target == 'office' || _target == 'institution' || _target == 'company';

  Future<void> _shareRef(String ref) async {
    final text = _isAr
        ? 'طلب تغيير الحساب رقم $ref. يرجى مراجعته من إدارة المنشأة.'
        : 'Account change request $ref. Please review it from the organization desk.';
    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: ref));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr ? 'نُسخ رقم الطلب: $ref' : 'Request number copied: $ref',
          ),
        ),
      );
      return;
    }
    await Share.share(text);
  }

  Future<void> _submit() async {
    final target = _target;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr ? 'اختر النوع المطلوب من القائمة.' : 'Choose the requested type.',
          ),
        ),
      );
      return;
    }
    if (target == 'delete_account') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'حذف الحساب نهائياً من تبويب «حذف الحساب» في الإعدادات، بعد موافقة الإدارة على الانفصال.'
                : 'Permanent deletion is in Settings → Delete account, after the desk approves the separation.',
          ),
        ),
      );
      return;
    }
    if (_reason.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr ? 'اكتب سبب الطلب باختصار.' : 'Write a short reason.',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await _switchSvc.submitChangeRequest(
        requestedType: target,
        currentOrgUnitId: _orgId,
        requestedOrganizationCode: _orgCode.text.trim().isEmpty
            ? null
            : _orgCode.text.trim(),
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      if (res['ok'] == true) {
        final ref = '${res['public_ref'] ?? ''}'.trim();
        setState(() => _publicRef = ref.isEmpty ? null : ref);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.isEmpty
                  ? (_isAr ? 'أُرسل الطلب إلى الإدارة.' : 'The request was sent.')
                  : (_isAr
                      ? 'أُرسل الطلب. رقمه $ref ويمكنك مشاركته مع الإدارة.'
                      : 'Request sent. Number $ref can be shared with the desk.'),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isAr
                  ? 'تعذر إرسال الطلب. حاول مرة أخرى.'
                  : 'The request could not be sent. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded && _loadingOrg) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (widget.embedded && !_inOrg && widget.onUpgraded != null) {
      return AccountUpgradeCard(
        isAr: _isAr,
        currentAccountType: widget.currentAccountType,
        onUpgraded: widget.onUpgraded!,
      );
    }

    final body = _form(context);
    if (widget.embedded) return body;
    final title = _inOrg
        ? (_isAr ? 'الانفصال وتغيير الحساب' : 'Leave and change account')
        : (widget.mode == AccountChangeMode.independence
            ? (_isAr ? 'طلب الاستقلال' : 'Independence request')
            : (_isAr ? 'تغيير نوع الحساب' : 'Account type change'));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: body,
    );
  }

  Widget _form(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fields = <Widget>[
        Text(
          _inOrg
              ? (_isAr
                  ? 'حسابك مرتبط بفريق. طلب الانفصال يصل لإدارة المنشأة، وبعده يتحول الحساب إلى النوع الذي تختاره.'
                  : 'This account belongs to a team. The separation request goes to that desk, then the account becomes the type you choose.')
              : (_isAr
                  ? 'اختر النوع الذي تريده. الطلب يصل للإدارة برقم يمكنك مشاركته.'
                  : 'Choose the type you want. The desk receives a request number you can share.'),
          style: TextStyle(color: cs.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _target,
          decoration: InputDecoration(
            labelText: _isAr ? 'النوع المطلوب' : 'Requested type',
          ),
          items: [
            for (final type in _types)
              DropdownMenuItem(value: type, child: Text(_label(type))),
          ],
          onChanged: _busy ? null : (value) => setState(() => _target = value),
        ),
        const SizedBox(height: 12),
        AqarTextField(
          controller: _orgCode,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: _needsOrgNumber
                ? (_isAr
                    ? 'رقم المنشأة المرتبطة'
                    : 'Linked establishment number')
                : (_isAr
                    ? 'رقم منشأة مرتبط (اختياري)'
                    : 'Linked establishment number (optional)'),
          ),
        ),
        const SizedBox(height: 12),
        AqarTextField(
          controller: _reason,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: _isAr ? 'السبب' : 'Reason',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _isAr ? 'المنصات الوطنية' : 'National platforms',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          _nationalHint(),
          style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_isAr ? 'إرسال الطلب' : 'Send request'),
        ),
        if (_publicRef != null) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: Text(_isAr ? 'رقم الطلب' : 'Request number'),
              subtitle: Text(
                _publicRef!,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              trailing: IconButton(
                tooltip: _isAr ? 'مشاركة' : 'Share',
                icon: const Icon(Icons.share_outlined),
                onPressed: () => _shareRef(_publicRef!),
              ),
            ),
          ),
        ],
    ];
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: fields,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: fields,
    );
  }

  String _nationalHint() {
    final target = _target;
    if (_isAr) {
      if (target == 'individual_seller' || target == null) {
        return 'مالك الفرد لا يحتاج رخصة فال الآن. عند اختيار مسوّق أو منشأة تُطلب رخصة فال، وللمكتب والمؤسسة والشركة يُطلب الرقم الموحّد. ربط النفاذ الوطني يُستكمل عند تفعيله.';
      }
      if (target == 'marketer') {
        return 'الناقص للمسوّق: رخصة فال سارية. الرقم الموحّد غير مطلوب. النفاذ الوطني يُستكمل لاحقاً عند الربط.';
      }
      if (target == 'delete_account') {
        return 'الحذف النهائي لا يمر عبر رخصة فال. يُنفَّذ من تبويب حذف الحساب بعد انفصال الفريق.';
      }
      return 'الناقص لهذه المنشأة: رخصة فال سارية والرقم الموحّد. النفاذ الوطني يُستكمل عند ربطه.';
    }
    if (target == 'marketer') {
      return 'A marketer needs a valid FAL license. The unified number is not required. Nafath is completed when that link is enabled.';
    }
    if (target == 'office' || target == 'institution' || target == 'company') {
      return 'This establishment needs a valid FAL license and the unified number. Nafath is completed when that link is enabled.';
    }
    return 'An individual owner does not need a FAL license yet. Nafath is completed when that link is enabled.';
  }
}
