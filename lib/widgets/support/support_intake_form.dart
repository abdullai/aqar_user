import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/input/saudi_input_formatters.dart';
import '../../core/support/support_ticket_policy.dart';
import '../../core/support/support_whatsapp_launcher.dart';
import '../../services/notification_service.dart';
import '../../services/support_ticket_service.dart';
import '../aqar_text_field.dart';
import 'support_attachment_picker.dart';
import 'support_ticket_slip.dart';

Widget? _hideCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  required int? maxLength,
}) =>
    null;

/// أنواع الحساب كما هي في المشروع، ومعها حقل التعريف المناسب.
enum SupportAccountKind {
  individual,
  browser,
  marketer,
  office,
  institution,
  company,
  teamMember,
  photographer,
}

enum SupportTopic {
  signIn,
  password,
  nafath,
  fastLogin,
  biometric,
  listing,
  payment,
  documents,
  organization,
  account,
  technical,
  other,
}

class SupportIntakeForm extends StatefulWidget {
  const SupportIntakeForm({
    super.key,
    required this.isAr,
    this.signedIn = false,
    this.startOnFollow = false,
  });

  final bool isAr;
  final bool signedIn;
  final bool startOnFollow;

  @override
  State<SupportIntakeForm> createState() => _SupportIntakeFormState();
}

class _SupportIntakeFormState extends State<SupportIntakeForm> {
  static const _maxFileBytes = 12 * 1024 * 1024;

  late final SupportTicketService _service =
      SupportTicketService(Supabase.instance.client);

  bool _follow = false;
  String? _ticketKind;
  String _channel = 'in_app';
  bool? _hasAccount;
  SupportAccountKind? _kind;
  SupportTopic? _topic;
  bool _busy = false;
  bool _lookingUp = false;
  String? _error;
  String _maskedPhone = '';
  String _maskedEmail = '';
  String _foundName = '';
  bool _accountFound = false;

  final _identifier = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _customTopic = TextEditingController();
  final _details = TextEditingController();
  final _trackQuery = TextEditingController();
  final _reopen = TextEditingController();
  final _identifierFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _topicFocus = FocusNode();
  final _detailsFocus = FocusNode();

  List<SupportLocalAttachment> _files = [];
  List<SupportLocalAttachment> _reopenFiles = [];
  List<Map<String, dynamic>> _tracked = [];
  String? _reopenFor;
  bool? _followAccount;
  String? _challengeId;
  String? _followToken;
  String _otpPhone = '';
  String _devCode = '';
  bool _codeSent = false;
  bool _ownFollow = false;
  final _otpCode = TextEditingController();
  final _otpFocus = FocusNode();
  final _trackFocus = FocusNode();
  Timer? _tick;

  bool get _isAr => widget.isAr;

  @override
  void initState() {
    super.initState();
    _follow = widget.startOnFollow;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _tracked.isNotEmpty) setState(() {});
    });
    if (widget.signedIn) {
      _hasAccount = true;
      unawaited(_prefillSignedIn());
    }
  }

  Future<void> _prefillSignedIn() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      final row = await Supabase.instance.client
          .from('users_profiles')
          .select('account_type, username, phone, email, full_name, full_name_ar')
          .eq('user_id', uid)
          .maybeSingle();
      if (!mounted || row == null) return;
      final type = '${row['account_type'] ?? ''}'.trim().toLowerCase();
      final username = '${row['username'] ?? ''}'.trim();
      setState(() {
        _kind = _kindFromProfile(type);
        if (username.isNotEmpty) _identifier.text = username;
        _foundName = '${row['full_name_ar'] ?? row['full_name'] ?? ''}'.trim();
        _maskedPhone = _maskPhone('${row['phone'] ?? ''}');
        _maskedEmail = _maskEmail('${row['email'] ?? ''}');
        _accountFound = username.isNotEmpty;
      });
    } catch (_) {}
  }

  SupportAccountKind _kindFromProfile(String type) {
    switch (type) {
      case 'marketer':
      case 'marketer_pro':
        return SupportAccountKind.marketer;
      case 'office':
        return SupportAccountKind.office;
      case 'institution':
        return SupportAccountKind.institution;
      case 'company':
      case 'agency':
        return SupportAccountKind.company;
      case 'user':
        return SupportAccountKind.browser;
      case 'photographer':
        return SupportAccountKind.photographer;
      default:
        return SupportAccountKind.individual;
    }
  }

  @override
  void dispose() {
    _identifier.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _customTopic.dispose();
    _details.dispose();
    _tick?.cancel();
    _trackQuery.dispose();
    _reopen.dispose();
    _otpCode.dispose();
    _otpFocus.dispose();
    _trackFocus.dispose();
    _identifierFocus.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _emailFocus.dispose();
    _topicFocus.dispose();
    _detailsFocus.dispose();
    super.dispose();
  }

  String _kindLabel(SupportAccountKind kind) {
    switch (kind) {
      case SupportAccountKind.individual:
        return _isAr ? 'فرد / مالك' : 'Individual / owner';
      case SupportAccountKind.browser:
        return _isAr ? 'مستخدم (تصفح)' : 'Browser';
      case SupportAccountKind.marketer:
        return _isAr ? 'مسوّق عقاري' : 'Real estate marketer';
      case SupportAccountKind.office:
        return _isAr ? 'مكتب عقاري' : 'Real estate office';
      case SupportAccountKind.institution:
        return _isAr ? 'مؤسسة عقارية' : 'Real estate institution';
      case SupportAccountKind.company:
        return _isAr ? 'شركة عقارية' : 'Real estate company';
      case SupportAccountKind.teamMember:
        return _isAr ? 'عضو ضمن فريق' : 'Team member';
      case SupportAccountKind.photographer:
        return _isAr ? 'مصور عقاري' : 'Photographer';
    }
  }

  String _kindValue(SupportAccountKind kind) {
    switch (kind) {
      case SupportAccountKind.individual:
        return 'individual_seller';
      case SupportAccountKind.browser:
        return 'user';
      case SupportAccountKind.marketer:
        return 'marketer';
      case SupportAccountKind.office:
        return 'office';
      case SupportAccountKind.institution:
        return 'institution';
      case SupportAccountKind.company:
        return 'company';
      case SupportAccountKind.teamMember:
        return 'team_member';
      case SupportAccountKind.photographer:
        return 'photographer';
    }
  }

  String _idHint(SupportAccountKind? kind) {
    switch (kind) {
      case SupportAccountKind.marketer:
        return _isAr
            ? 'رقم رخصة فال أو اسم المستخدم / الهوية / الإقامة'
            : 'FAL license or username / ID / Iqama';
      case SupportAccountKind.office:
      case SupportAccountKind.institution:
      case SupportAccountKind.company:
        return _isAr
            ? 'رخصة فال أو السجل التجاري أو الرقم الموحّد أو الهوية'
            : 'FAL license, commercial register, unified number, or ID';
      default:
        return _isAr
            ? 'اسم المستخدم أو الهوية أو الإقامة'
            : 'Username, national ID, or Iqama';
    }
  }

  String _topicLabel(SupportTopic topic) {
    switch (topic) {
      case SupportTopic.signIn:
        return _isAr ? 'تعذر تسجيل الدخول' : 'Cannot sign in';
      case SupportTopic.password:
        return _isAr ? 'كلمة المرور' : 'Password';
      case SupportTopic.nafath:
        return _isAr ? 'نفاذ' : 'Nafath';
      case SupportTopic.fastLogin:
        return _isAr ? 'الدخول السريع' : 'Quick sign-in';
      case SupportTopic.biometric:
        return _isAr ? 'البصمة أو الوجه' : 'Biometrics';
      case SupportTopic.listing:
        return _isAr ? 'الإعلان أو الطلب' : 'Listing or request';
      case SupportTopic.payment:
        return _isAr ? 'الدفع أو الاشتراك' : 'Payment or subscription';
      case SupportTopic.documents:
        return _isAr ? 'الوثائق أو التوثيق' : 'Documents or verification';
      case SupportTopic.organization:
        return _isAr ? 'المنشأة أو الفريق' : 'Organization or team';
      case SupportTopic.account:
        return _isAr ? 'بيانات الحساب' : 'Account details';
      case SupportTopic.technical:
        return _isAr ? 'عطل تقني' : 'Technical fault';
      case SupportTopic.other:
        return _isAr ? 'أخرى' : 'Other';
    }
  }

  String _maskPhone(String raw) {
    final d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length < 4) return '';
    return '${'•' * (d.length - 4)}${d.substring(d.length - 4)}';
  }

  String _maskEmail(String raw) {
    final e = raw.trim();
    final at = e.indexOf('@');
    if (at < 1) return '';
    return '${e[0]}•••@${e.substring(at + 1)}';
  }

  Future<void> _lookup() async {
    final id = _identifier.text.trim();
    if (_kind == null || id.length < 8) {
      setState(() {
        _error = _isAr
            ? 'اختر نوع المستخدم ثم أدخل رقم التعريف.'
            : 'Choose the user type, then enter the identifier.';
      });
      return;
    }
    setState(() {
      _lookingUp = true;
      _error = null;
      _accountFound = false;
    });
    try {
      final preview = await _service.previewAccount(
        accountType: _kindValue(_kind!),
        identifier: id,
      );
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        _accountFound = preview.found;
        _maskedPhone = preview.maskedPhone;
        _maskedEmail = preview.maskedEmail;
        _foundName = preview.name;
        _error = preview.found
            ? null
            : (_isAr
                ? 'لم نجد حساباً بهذا الرقم. يمكنك المتابعة بدون حساب.'
                : 'No account matched this number. You can continue without an account.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        _error = _isAr
            ? 'تعذر جلب بيانات الحساب الآن.'
            : 'Could not load the account right now.';
      });
    }
  }

  Future<void> _submit() async {
    final hasAccount = _hasAccount == true;
    final topic = _topic;
    final custom = _customTopic.text.trim();
    final details = _details.text.trim();
    final subject = topic == null
        ? ''
        : (topic == SupportTopic.other ? custom : _topicLabel(topic));
    if (_ticketKind == null ||
        _hasAccount == null ||
        (hasAccount && (_kind == null || _identifier.text.trim().length < 8)) ||
        (!hasAccount &&
            (_name.text.trim().length < 2 ||
                _phone.text.trim().length < 9 ||
                !_email.text.contains('@'))) ||
        topic == null ||
        subject.length < 2 ||
        details.length < 10) {
      setState(() {
        _error = _isAr
            ? 'أكمل الحقول المطلوبة. التفاصيل عشرة أحرف على الأقل.'
            : 'Complete the required fields. Details need at least 10 characters.';
      });
      return;
    }
    if (hasAccount && !_accountFound) {
      setState(() {
        _error = _isAr
            ? 'ابحث عن الحساب أولاً، أو اختر «ليس لدي حساب».'
            : 'Look up the account first, or choose “I do not have an account”.';
      });
      return;
    }
    for (final f in _files) {
      if (f.bytes.length > _maxFileBytes) {
        setState(() {
          _error = _isAr
              ? 'كل مرفق يجب أن يكون أصغر من 12 ميجابايت.'
              : 'Each attachment must be smaller than 12 MB.';
        });
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _service.submitIntake(
        hasAccount: hasAccount,
        accountType: hasAccount ? _kindValue(_kind!) : '',
        identifier: hasAccount ? _identifier.text.trim() : '',
        name: hasAccount ? _foundName : _name.text.trim(),
        phone: hasAccount ? '' : _phone.text.trim(),
        email: hasAccount ? '' : _email.text.trim(),
        subject: subject,
        body: details,
        topicKey: topic.name,
        kind: _ticketKind!,
        channel: widget.signedIn ? _channel : '',
        attachments: _files,
      );
      if (widget.signedIn && _channel == 'whatsapp' && mounted) {
        final lines = <String>[
          _isAr ? 'تذكرة دعم' : 'Support ticket',
          '${_isAr ? 'النوع' : 'Type'}: ${_isAr ? (_ticketKind == 'suggestion' ? 'اقتراح' : 'شكوى') : (_ticketKind == 'suggestion' ? 'Suggestion' : 'Complaint')}',
          '${_isAr ? 'الموضوع' : 'Subject'}: $subject',
          '${_isAr ? 'التفاصيل' : 'Details'}: $details',
          '${_isAr ? 'رقم التذكرة' : 'Ticket'}: ${result.ref}',
        ];
        await SupportWhatsappLauncher.openAllSupportLines(
          context: context,
          isAr: _isAr,
          message: lines.join('\n'),
        );
      }
      if (!mounted) return;
      setState(() => _busy = false);
      await showTicketReceipt(
        context,
        isAr: _isAr,
        publicRef: result.ref,
        hasAccount: hasAccount,
        subject: subject,
        body: details,
        filesDropped: result.requestedFiles > result.savedFiles,
      );
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      final open = RegExp(r'open_ticket_exists:(\d{10})').firstMatch(raw);
      if (open != null) {
        final ref = open.group(1)!;
        setState(() {
          _busy = false;
          _follow = true;
          _trackQuery.text = ref;
          _error = _isAr
              ? 'لديك تذكرة مفتوحة بنفس الموضوع رقم $ref. تابعها ولا تفتح تذكرة ثانية حتى تُحل.'
              : 'You already have an open ticket for this subject, number $ref. Follow it instead of opening another until it is resolved.';
        });
        return;
      }
      setState(() {
        _busy = false;
        _error = _isAr
            ? 'تعذر إرسال التذكرة. حاول بعد قليل أو استخدم واتساب.'
            : 'Could not send the ticket. Try again shortly or use WhatsApp.';
      });
    }
  }

  String _followError(String code) {
    switch (code) {
      case 'invalid_code':
        return _isAr ? 'رمز التحقق غير صحيح.' : 'The verification code is incorrect.';
      case 'otp_expired':
      case 'follow_expired':
        return _isAr
            ? 'انتهت صلاحية الرمز. أعد الإرسال.'
            : 'The code expired. Send it again.';
      case 'otp_locked':
        return _isAr
            ? 'تجاوزت محاولات الرمز. أعد الإرسال.'
            : 'Too many code attempts. Send a new code.';
      case 'rate_limited':
        return _isAr
            ? 'محاولات كثيرة. انتظر عشر دقائق.'
            : 'Too many attempts. Wait ten minutes.';
      case 'phone_unavailable':
        return _isAr
            ? 'لا يوجد رقم جوال لإرسال الرمز.'
            : 'There is no mobile number to send the code to.';
      case 'not_found':
      case 'invalid_query':
        return _isAr
            ? 'لا توجد تذكرة لهذا الرقم.'
            : 'No ticket was found for this number.';
      case 'timeout':
        return _isAr
            ? 'انتهت مهلة الاتصال. أعد المحاولة، والصفحة لم تُقفل.'
            : 'The connection timed out. Try again. The page was not locked.';
      case 'sla_not_elapsed':
      case 'escalate_not_allowed':
        return _isAr
            ? 'التصعيد يظهر بعد 72 ساعة إذا لم تستلم الإدارة التذكرة.'
            : 'Escalation appears after 72 hours if administration has not received the ticket.';
      case 'staff_reply_required':
      case 'unresolved_cooling_down':
      case 'note_required':
        return _isAr
            ? '«الحل لم يتم» يظهر بعد رد الإدارة، ثم يختفي 72 ساعة.'
            : '“Solution not done” appears after an admin reply, then hides for 72 hours.';
      default:
        return _isAr ? 'تعذر إكمال المتابعة الآن.' : 'Follow-up is unavailable right now.';
    }
  }

  String _ticketStatusLabel(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'resolved':
      case 'closed':
      case 'done':
        return _isAr ? 'مغلقة' : 'Closed';
      case 'escalated':
        return _isAr ? 'مصعّدة' : 'Escalated';
      case 'unresolved':
        return _isAr ? 'مفتوحة ولم تُحل' : 'Open and unresolved';
      case 'open':
      case '':
        return _isAr ? 'مفتوحة' : 'Open';
      default:
        return _isAr ? 'مفتوحة' : 'Open';
    }
  }

  String _ticketWhen(DateTime d) {
    final local = d.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$y/$m/$day $h:$min';
  }

  String _hms(Duration left) {
    final h = left.inHours.toString().padLeft(2, '0');
    final m = (left.inMinutes % 60).toString().padLeft(2, '0');
    final s = (left.inSeconds % 60).toString().padLeft(2, '0');
    return _isAr ? '$h س  $m د  $s ث' : '$h:$m:$s';
  }

  Future<void> _reloadTracked() async {
    if (_ownFollow) {
      final rows = await _service.myTickets(_trackQuery.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _tracked = rows;
      });
      return;
    }
    final token = _followToken ?? '';
    if (token.isEmpty) return;
    final listed = await _service.followList(token);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!listed.ok) {
        _followToken = null;
        _tracked = [];
        _error = _followError(listed.error);
      } else {
        _tracked = listed.tickets;
      }
    });
  }

  Future<void> _search() async {
    if (widget.signedIn) {
      final q = _trackQuery.text.trim();
      if (q.replaceAll(RegExp(r'\D'), '').length < 8) {
        setState(() {
          _error = _isAr
              ? 'أدخل رقم تذكرتك أو رقم المستخدم أو الهوية أو الرخصة.'
              : 'Enter your ticket number, user number, ID, or license.';
        });
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
        _ownFollow = true;
        _tracked = [];
      });
      try {
        final rows = await _service
            .myTickets(q)
            .timeout(const Duration(seconds: 12));
        if (!mounted) return;
        setState(() {
          _busy = false;
          _tracked = rows;
          _error = rows.isEmpty
              ? (_isAr
                  ? 'لا توجد تذكرة لك بهذا الرقم.'
                  : 'None of your tickets match this number.')
              : null;
        });
      } on TimeoutException {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = _followError('timeout');
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = _followError('');
        });
      }
      return;
    }

    final account = _followAccount == true;
    final digits = _trackQuery.text.replaceAll(RegExp(r'\D'), '');
    if (account && digits.length < 8) {
      setState(() {
        _error = _isAr
            ? 'أدخل رقم المستخدم أو الهوية أو الإقامة أو رخصة فال أو الرقم الموحّد أو السجل.'
            : 'Enter the user number, ID, Iqama, FAL license, unified number, or commercial register.';
      });
      return;
    }
    if (!account && digits.length != 10) {
      setState(() {
        _error = _isAr
            ? 'أدخل رقم التذكرة المكوّن من 10 أرقام.'
            : 'Enter the 10-digit ticket number.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _devCode = '';
      _tracked = [];
      _followToken = null;
      _ownFollow = false;
    });
    try {
      final started = await _service
          .followStart(
            mode: account ? 'account' : 'ticket',
            query: digits,
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      if (!started.ok || started.challengeId.isEmpty) {
        setState(() {
          _busy = false;
          _codeSent = false;
          _error = _followError(started.error);
        });
        return;
      }
      setState(() {
        _busy = false;
        _codeSent = true;
        _challengeId = started.challengeId;
        _otpPhone = started.maskedPhone;
        _devCode = started.devCode;
        _otpCode.clear();
      });
      if (started.devCode.length == 6) {
        try {
          await NotificationService.showOtpNotification(
            title: _isAr ? 'رمز التحقق' : 'Verification code',
            body: started.devCode,
          ).timeout(const Duration(seconds: 4));
        } catch (_) {}
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _codeSent = false;
        _error = _followError('timeout');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _followError('');
      });
    }
  }

  Future<void> _verifyCode() async {
    final id = _challengeId ?? '';
    final code = _otpCode.text.replaceAll(RegExp(r'\D'), '');
    if (id.isEmpty || code.length != 6) {
      setState(() {
        _error = _isAr
            ? 'أدخل رمز التحقق المكوّن من 6 أرقام.'
            : 'Enter the 6-digit verification code.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final verified = await _service
          .followVerify(challengeId: id, code: code)
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (!verified.ok) {
          _error = _followError(verified.error);
        } else {
          _followToken = verified.token;
          _tracked = verified.tickets;
          _codeSent = false;
          _devCode = '';
          _error = verified.tickets.isEmpty
              ? (_isAr ? 'لا توجد تذاكر لهذا الرقم.' : 'No tickets for this number.')
              : null;
        }
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _followError('timeout');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _followError('');
      });
    }
  }

  SupportTicketRow _rowFromTrack(Map<String, dynamic> m) {
    return SupportTicketRow(
      id: '${m['public_ref'] ?? ''}',
      kind: 'technical',
      subject: '${m['subject'] ?? ''}',
      body: '${m['body'] ?? ''}',
      status: '${m['status'] ?? 'open'}',
      contactChannel: 'guest_ticket',
      createdAt: DateTime.tryParse('${m['created_at'] ?? ''}'),
      details: {
        'public_ref': m['public_ref'],
        'user_resolution': m['user_resolution'] ?? 'open',
        'admin_reply': m['admin_reply'],
        'unresolved_next_at': m['unresolved_next_at'],
        if (m['received'] == true) 'received_at': DateTime.now().toIso8601String(),
      },
    );
  }

  Future<void> _escalate(Map<String, dynamic> raw) async {
    setState(() => _busy = true);
    try {
      if (_ownFollow) {
        await _service.userFeedback(
          ticketId: '${raw['id'] ?? ''}',
          action: 'escalate',
        );
      } else {
        final result = await _service.followAction(
          token: _followToken ?? '',
          publicRef: '${raw['public_ref'] ?? ''}',
          action: 'escalate',
        );
        if (!result.ok) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = _followError(result.error);
          });
          return;
        }
      }
      if (!mounted) return;
      await _reloadTracked();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _followError('escalate_not_allowed');
      });
    }
  }

  Future<void> _reopenSend(Map<String, dynamic> raw) async {
    final note = _reopen.text.trim();
    if (note.length < 10) {
      setState(() {
        _error = _isAr
            ? 'اكتب المشكلة من جديد في عشرة أحرف على الأقل.'
            : 'Rewrite the problem in at least 10 characters.';
      });
      return;
    }
    setState(() => _busy = true);
    try {
      if (_ownFollow) {
        final result = await _service.reopenMine(
          ticketId: '${raw['id'] ?? ''}',
          note: note,
          attachments: _reopenFiles,
        );
        if (!result.ok) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = _followError(result.error);
          });
          return;
        }
      } else {
        final result = await _service.followAction(
          token: _followToken ?? '',
          publicRef: '${raw['public_ref'] ?? ''}',
          action: 'unresolved',
          note: note,
          attachments: _reopenFiles,
        );
        if (!result.ok) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = _followError(result.error);
          });
          return;
        }
      }
      if (!mounted) return;
      _reopen.clear();
      setState(() {
        _reopenFor = null;
        _reopenFiles = [];
      });
      await _reloadTracked();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _followError('staff_reply_required');
      });
    }
  }

  Future<void> _pasteSupportOtp() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits =
        (data?.text ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty || !mounted) return;
    final code = digits.length > 6 ? digits.substring(0, 6) : digits;
    _otpCode.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }

  Widget _pair(Widget a, Widget b) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 560) {
          return Column(
            children: [
              a,
              const SizedBox(height: 10),
              b,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 10),
            Expanded(child: b),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.only(bottom: bottom),
      child: FocusTraversalGroup(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(_isAr ? 'تذكرة جديدة' : 'New ticket'),
                icon: const Icon(Icons.confirmation_number_outlined),
              ),
              ButtonSegment(
                value: true,
                label: Text(_isAr ? 'متابعة تذكرة' : 'Follow ticket'),
                icon: const Icon(Icons.manage_search_rounded),
              ),
            ],
            selected: {_follow},
            onSelectionChanged: _busy
                ? null
                : (v) => setState(() {
                      _follow = v.first;
                      _error = null;
                    }),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (_follow) _followBody() else _createBody(),
        ],
        ),
      ),
    );
  }

  Widget _createBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _isAr ? 'النوع' : 'Type',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        _pair(
          _choice(
            selected: _ticketKind == 'complaint',
            label: _isAr ? 'شكوى' : 'Complaint',
            onTap: () => setState(() {
              _ticketKind = 'complaint';
              _error = null;
            }),
          ),
          _choice(
            selected: _ticketKind == 'suggestion',
            label: _isAr ? 'اقتراح' : 'Suggestion',
            onTap: () => setState(() {
              _ticketKind = 'suggestion';
              _error = null;
            }),
          ),
        ),
        const SizedBox(height: 12),
        if (!widget.signedIn) ...[
          Text(
            _isAr ? 'هل لديك حساب؟' : 'Do you have an account?',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          _pair(
            _choice(
              selected: _hasAccount == true,
              label: _isAr ? 'نعم' : 'Yes',
              onTap: () => setState(() {
                _hasAccount = true;
                _error = null;
              }),
            ),
            _choice(
              selected: _hasAccount == false,
              label: _isAr ? 'ليس لدي حساب' : 'I do not have an account',
              onTap: () => setState(() {
                _hasAccount = false;
                _accountFound = false;
                _error = null;
              }),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_hasAccount == true) ...[
          DropdownButtonFormField<SupportAccountKind>(
            key: ValueKey('kind-$_kind'),
            initialValue: _kind,
            decoration: InputDecoration(
              labelText: _isAr ? 'نوع المستخدم' : 'User type',
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final kind in SupportAccountKind.values)
                DropdownMenuItem(value: kind, child: Text(_kindLabel(kind))),
            ],
            onChanged: _busy
                ? null
                : (v) => setState(() {
                      _kind = v;
                      _accountFound = false;
                    }),
          ),
          const SizedBox(height: 10),
          AqarTextField(
            controller: _identifier,
            focusNode: _identifierFocus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _lookup(),
            decoration: InputDecoration(
              labelText: _idHint(_kind),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonal(
              onPressed: _lookingUp ? null : _lookup,
              child: Text(_isAr ? 'جلب البيانات' : 'Load details'),
            ),
          ),
          if (_accountFound) ...[
            const SizedBox(height: 8),
            _pair(
              _readonly(_isAr ? 'الجوال' : 'Mobile', _maskedPhone),
              _readonly(_isAr ? 'البريد' : 'Email', _maskedEmail),
            ),
          ],
        ],
        if (_hasAccount == false) ...[
          _pair(
            AqarTextField(
              controller: _name,
              focusNode: _nameFocus,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _phoneFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: _isAr
                    ? 'الاسم الكامل أو وصف المكتب أو الشركة'
                    : 'Full name, or office / company description',
                border: const OutlineInputBorder(),
              ),
            ),
            AqarTextField(
              controller: _phone,
              focusNode: _phoneFocus,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _emailFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: _isAr ? 'رقم التواصل' : 'Contact number',
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 10),
          AqarTextField(
            controller: _email,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: _isAr ? 'البريد الإلكتروني' : 'Email',
              border: const OutlineInputBorder(),
            ),
          ),
        ],
        if (_hasAccount != null) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<SupportTopic>(
            key: ValueKey('topic-$_topic'),
            initialValue: _topic,
            decoration: InputDecoration(
              labelText: _isAr ? 'الموضوع' : 'Subject',
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final topic in SupportTopic.values)
                DropdownMenuItem(
                  value: topic,
                  child: Text(_topicLabel(topic)),
                ),
            ],
            onChanged: _busy
                ? null
                : (v) => setState(() => _topic = v),
          ),
          if (_topic == SupportTopic.other) ...[
            const SizedBox(height: 10),
            AqarTextField(
              controller: _customTopic,
              focusNode: _topicFocus,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _detailsFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: _isAr ? 'اكتب الموضوع باختصار' : 'Write the subject briefly',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 10),
          AqarTextField(
            controller: _details,
            focusNode: _detailsFocus,
            minLines: 4,
            maxLines: 7,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            decoration: InputDecoration(
              labelText: _isAr ? 'تفاصيل المشكلة' : 'Problem details',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
            ),
          ),
          if (widget.signedIn) ...[
            const SizedBox(height: 12),
            Text(
              _isAr ? 'طريقة التواصل' : 'Contact method',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            _pair(
              _choice(
                selected: _channel == 'in_app',
                label: _isAr ? 'داخل التطبيق' : 'In the app',
                onTap: () => setState(() => _channel = 'in_app'),
              ),
              _choice(
                selected: _channel == 'whatsapp',
                label: _isAr ? 'واتساب' : 'WhatsApp',
                onTap: () => setState(() => _channel = 'whatsapp'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SupportAttachmentPicker(
            files: _files,
            allowVideo: true,
            enabled: !_busy,
            onChanged: (v) => setState(() => _files = v),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_isAr ? 'إرسال' : 'Send'),
          ),
        ],
      ],
    );
  }

  Widget _followBody() {
    final signedIn = widget.signedIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (signedIn)
          Text(
            _isAr
                ? 'من داخل حسابك تظهر تذاكرك فقط. ابحث برقم تذكرتك، أو رقم المستخدم، أو الهوية أو الإقامة، أو رخصة فال، أو الرقم الموحّد، أو السجل التجاري.'
                : 'Inside your account you only see your own tickets. Search by your ticket number, user number, ID, Iqama, FAL license, unified number, or commercial register.',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
          )
        else ...[
          Text(
            _isAr ? 'هل أنت مستخدم للمنصة؟' : 'Are you a platform user?',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          _pair(
            _choice(
              selected: _followAccount == true,
              label: _isAr ? 'نعم' : 'Yes',
              onTap: () => setState(() {
                _followAccount = true;
                _codeSent = false;
                _devCode = '';
                _tracked = [];
                _followToken = null;
                _error = null;
              }),
            ),
            _choice(
              selected: _followAccount == false,
              label: _isAr ? 'لا' : 'No',
              onTap: () => setState(() {
                _followAccount = false;
                _codeSent = false;
                _devCode = '';
                _tracked = [];
                _followToken = null;
                _error = null;
              }),
            ),
          ),
        ],
        if (!signedIn && _followAccount == true) ...[
          const SizedBox(height: 12),
          Text(
            _isAr
                ? 'أدخل رقمك فقط: رقم المستخدم، أو الهوية أو الإقامة، أو رخصة فال، أو الرقم الموحّد، أو السجل التجاري. يُرسل رمز إلى جوال هذا الحساب، ولا تظهر إلا تذاكره.'
                : 'Enter only your own number: user number, ID, Iqama, FAL license, unified number, or commercial register. A code is sent to that account’s mobile, and only its tickets are shown.',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
          ),
        ],
        if (!signedIn && _followAccount == false) ...[
          const SizedBox(height: 12),
          Text(
            _isAr
                ? 'بلا حساب لا تُتابَع التذكرة إلا برقمها المكوّن من 10 أرقام. يُرسل رمز التحقق إلى الجوال المكتوب في التذكرة، ولا تُفتح أي تذكرة أخرى.'
                : 'Without an account, a ticket can be followed only with its 10-digit number. The verification code goes to the mobile written on that ticket, and no other ticket opens.',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
          ),
        ],
        if (signedIn || _followAccount != null) ...[
          const SizedBox(height: 10),
          AqarTextField(
            controller: _trackQuery,
            focusNode: _trackFocus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.search,
            textDirection: TextDirection.ltr,
            maxLength: 10,
            buildCounter: _hideCounter,
            inputFormatters: latinDigitsOnlyFormatters(maxLength: 10),
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              labelText: !signedIn && _followAccount == false
                  ? (_isAr ? 'رقم التذكرة' : 'Ticket number')
                  : (_isAr ? 'رقم البحث' : 'Search number'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _busy ? null : _search,
            child: Text(
              signedIn
                  ? (_isAr ? 'عرض تذاكري' : 'Show my tickets')
                  : (_isAr ? 'إرسال رمز التحقق' : 'Send verification code'),
            ),
          ),
        ],
        if (_codeSent) ...[
          const SizedBox(height: 12),
          Text(
            _isAr
                ? 'أدخل رمز التحقق المرسل إلى ${_otpPhone.isEmpty ? 'جوالك' : _otpPhone}. لاحقاً يصل برسالة نصية، والآن يظهر داخل المنصة مثل الدخول.'
                : 'Enter the verification code sent to ${_otpPhone.isEmpty ? 'your mobile' : _otpPhone}. Later it will arrive by text message. For now it appears inside the platform, as it does at sign-in.',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
          ),
          if (_devCode.length == 6) ...[
            const SizedBox(height: 8),
            Material(
              color: const Color(0xFF0F766E).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  _otpCode.value = TextEditingValue(
                    text: _devCode,
                    selection:
                        TextSelection.collapsed(offset: _devCode.length),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(
                    _isAr
                        ? 'رمز التحقق داخل المنصة: $_devCode — اضغط للصق'
                        : 'In-app verification code: $_devCode — tap to fill',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          AqarTextField(
            controller: _otpCode,
            focusNode: _otpFocus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            textDirection: TextDirection.ltr,
            maxLength: 6,
            buildCounter: _hideCounter,
            inputFormatters: latinDigitsOnlyFormatters(maxLength: 6),
            onSubmitted: (_) => _verifyCode(),
            decoration: InputDecoration(
              labelText: _isAr ? 'رمز التحقق' : 'Verification code',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _isAr ? 'لصق' : 'Paste',
                onPressed: _pasteSupportOtp,
                icon: const Icon(Icons.content_paste_rounded),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _verifyCode,
            child: Text(_isAr ? 'تحقق وعرض التذكرة' : 'Verify and show the ticket'),
          ),
        ],
        for (final raw in _tracked) ...[
          const SizedBox(height: 10),
          _ticketCard(raw),
        ],
      ],
    );
  }

  Widget _ticketCard(Map<String, dynamic> raw) {
    final ref = '${raw['public_ref'] ?? ''}';
    final row = _rowFromTrack(raw);
    final canEscalate = SupportTicketPolicy.canEscalate(row);
    final canReopen = SupportTicketPolicy.canMarkUnresolved(row);
    final waitingEscalate = !SupportTicketPolicy.wasReceived(row) &&
        !SupportTicketPolicy.isEscalated(row) &&
        !SupportTicketPolicy.isResolved(row);
    final escalateLeft = SupportTicketPolicy.slaRemaining(row);
    final reopenUntil = SupportTicketPolicy.unresolvedLockedUntil(row);
    final reopenLeft = reopenUntil?.difference(DateTime.now());
    final cs = Theme.of(context).colorScheme;
    final created = row.createdAt;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ref,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            Text(row.subject, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              '${_isAr ? 'الحالة' : 'Status'}: ${_ticketStatusLabel(row.status)}',
            ),
            if (created != null)
              Text(
                '${_isAr ? 'أُنشئت' : 'Opened'}: ${_ticketWhen(created)}',
              ),
            Text(
              waitingEscalate
                  ? (_isAr
                      ? 'التصعيد مخفي حتى تكتمل 72 ساعة دون استلام الإدارة.'
                      : 'Escalation stays hidden until 72 hours pass without administration receiving the ticket.')
                  : (canEscalate
                      ? (_isAr
                          ? 'لم تُستلم التذكرة. التصعيد هو الخطوة التالية، لا تفتح تذكرة جديدة.'
                          : 'The ticket was not received. Escalation is the next step. Do not open a new ticket.')
                      : (canReopen
                          ? (_isAr
                              ? 'وصل رد الإدارة. زر «الحل لم يتم» حلّ محل التصعيد.'
                              : 'Administration replied. “Solution not done” replaces escalation.')
                          : (_isAr
                              ? 'تابع هذه التذكرة. لا تُفتح تذكرة ثانية لنفس الموضوع حتى تُحل.'
                              : 'Follow this ticket. A second ticket for the same subject stays closed until this one is resolved.'))),
            ),
            if ('${raw['admin_reply'] ?? ''}'.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${_isAr ? 'رد الإدارة' : 'Admin reply'}: ${raw['admin_reply']}',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 8),
            SupportTicketToolRow(
              slip: SupportTicketSlip(
                publicRef: ref,
                subject: row.subject,
                body: row.body,
                statusLabel: _ticketStatusLabel(row.status),
                openedAt: row.createdAt,
                isAr: _isAr,
                followNote: _isAr
                    ? 'هذه تذكرتك بعد التحقق. الرقم وحده لا يفتح تذكرة أخرى، والمتابعة تبقى برمز الجوال.'
                    : 'This is your ticket after verification. The number alone does not open another ticket, and follow-up still needs the mobile code.',
              ),
            ),
            const SizedBox(height: 8),
            Text(row.body),
            if (waitingEscalate && escalateLeft != null && escalateLeft > Duration.zero) ...[
              const SizedBox(height: 8),
              Text(
                _isAr
                    ? 'يظهر التصعيد بعد ${_hms(escalateLeft)} إذا لم تُستلم التذكرة.'
                    : 'Escalation appears in ${_hms(escalateLeft)} if the ticket is still not received.',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
            if (canEscalate) ...[
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _escalate(raw),
                child: Text(_isAr ? 'تصعيد للإدارة' : 'Escalate to administration'),
              ),
            ],
            if (reopenLeft != null && !reopenLeft.isNegative) ...[
              const SizedBox(height: 8),
              Text(
                _isAr
                    ? 'يعود «الحل لم يتم» بعد ${_hms(reopenLeft)}.'
                    : '“Solution not done” returns in ${_hms(reopenLeft)}.',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
            if (canReopen) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _reopenFor = _reopenFor == ref ? null : ref;
                          if (_reopenFor != ref) _reopenFiles = [];
                        }),
                child: Text(_isAr ? 'الحل لم يتم' : 'Solution not done'),
              ),
              if (_reopenFor == ref) ...[
                const SizedBox(height: 8),
                AqarTextField(
                  controller: _reopen,
                  minLines: 3,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    labelText: _isAr ? 'اكتب المشكلة من جديد' : 'Rewrite the problem',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SupportAttachmentPicker(
                  files: _reopenFiles,
                  allowVideo: true,
                  enabled: !_busy,
                  onChanged: (v) => setState(() => _reopenFiles = v),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : () => _reopenSend(raw),
                  child: Text(_isAr ? 'إرسال' : 'Send'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _choice({
    required bool selected,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: selected
            ? const Color(0xFF0F766E).withValues(alpha: 0.12)
            : null,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: _busy ? null : onTap,
      child: Text(label),
    );
  }

  Widget _readonly(String label, String value) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      child: Text(
        value.isEmpty ? (_isAr ? 'غير متوفر' : 'Unavailable') : value,
        textDirection: TextDirection.ltr,
      ),
    );
  }
}
