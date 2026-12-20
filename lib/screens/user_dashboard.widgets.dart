part of 'user_dashboard.dart';

// ignore_for_file: unused_element, unused_element_parameter

// === ملف: user_dashboard.widgets.dart ===
// الهدف: Widgets مساعدة خاصة بالـ Dashboard مع تمرير جميع الدوال المطلوبة
//
// ✅ تعديلات هذا الإصدار:
// 1) زر "إضافة للسلة" صار يعتمد على canShowCartButton
//    ويظهر فقط عندما ترسل له الشاشة الرئيسية true
//    (مثل: المشترين + المعلنين / ويختفي عن صاحب الإعلان + جميع المسوقين).
// 2) تحسين ارتفاع بطاقات العقارات داخل الـ Grid حتى لا ينقص أسفل البطاقة.
// 3) تحسينات بسيطة على الأداء والثبات في العرض.

// =========================
// Widgets
// =========================

/// زوايا بطاقات الرئيسية — أقرب لهوية «موثوق» (بطاقات ناعمة 2024+).
const double _kHomeCardRadius = 24;

/// أخضر العلامة من هوية المشروع.
const Color _kAqarBrandPrimary = Color(0xFF0B4D3E);
const Color _kAqarBrandAccentBg = Color(0xFFEBF6F3);

BoxDecoration _homeFeedCardFaceDecoration({
  required ColorScheme cs,
  required Color typeAccent,
  required Color purposeAccent,
  required Color borderHint,
  Color? borderStrong,
  double borderWidth = 1.25,
  List<BoxShadow>? boxShadow,
  bool emphasizePaid = false,
}) {
  final isLight = cs.brightness == Brightness.light;
  // سطح صافٍ (أبيض/سطح الثيم) — بدون مزج ألوان باهتة على البطاقة العادية.
  final base = isLight
      ? (emphasizePaid ? const Color(0xFFF7FBF9) : Colors.white)
      : (emphasizePaid ? cs.surfaceContainerHighest : cs.surface);
  final face = emphasizePaid
      ? Color.alphaBlend(
          _kAqarBrandPrimary.withValues(alpha: isLight ? 0.04 : 0.08),
          base,
        )
      : base;
  final borderColor = borderStrong ??
      (emphasizePaid
          ? Color.alphaBlend(
              _kAqarBrandPrimary.withValues(alpha: 0.28),
              borderHint,
            )
          : Color.alphaBlend(
              cs.outlineVariant.withValues(alpha: isLight ? 0.55 : 0.45),
              borderHint,
            ));
  return BoxDecoration(
    color: face,
    gradient: null,
    borderRadius: BorderRadius.circular(_kHomeCardRadius),
    border: Border.all(color: borderColor, width: borderWidth),
    boxShadow: boxShadow ??
        (isLight
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : null),
  );
}

String _paidPriorityBadgeLabel(MarketPropertyRequestRow r, bool isAr) {
  final left = InstantMarketRequestFeed.boostRemaining(r);
  if (r.isInstantPaid) {
    if (left != null) {
      final h = left.inHours.clamp(1, 999);
      return isAr ? 'مدفوع · متبقي ~$h س' : 'Paid · ~$h h left';
    }
    return isAr ? 'طلب مدفوع أولوية' : 'Paid priority';
  }
  if (r.requestPriority == MarketPropertyRequestPriority.urgent) {
    if (left != null) {
      final h = left.inHours.clamp(1, 999);
      return isAr ? 'مستعجل · متبقي ~$h س' : 'Urgent · ~$h h left';
    }
    return isAr ? 'مستعجل' : 'Urgent';
  }
  if (left != null) {
    final h = left.inHours.clamp(1, 999);
    return isAr ? 'أولوية · متبقي ~$h س' : 'Priority · ~$h h left';
  }
  return isAr ? 'ذو أولوية' : 'Priority';
}

({String label, Color color, IconData icon, bool pulse, bool prominent})
    _requestPriorityImageBadgeSpec(MarketPropertyRequestRow r, bool isAr) {
  switch (r.requestPriority) {
    case MarketPropertyRequestPriority.immediate:
      return (
        label: _paidPriorityBadgeLabel(r, isAr),
        color: const Color(0xFF0B4D3E),
        icon: appGlyph(Icons.workspace_premium_rounded),
        pulse: true,
        prominent: true,
      );
    case MarketPropertyRequestPriority.urgent:
      return (
        label: _paidPriorityBadgeLabel(r, isAr),
        color: const Color(0xFFDA3E27),
        icon: Icons.bolt_rounded,
        pulse: true,
        prominent: true,
      );
    case MarketPropertyRequestPriority.priority:
      return (
        label: _paidPriorityBadgeLabel(r, isAr),
        color: const Color(0xFFF59E0B),
        icon: appGlyph(Icons.star_rounded),
        pulse: true,
        prominent: false,
      );
    case MarketPropertyRequestPriority.flexible:
      return (
        label: isAr ? 'مرن' : 'Flexible',
        color: const Color(0xFF64748B),
        icon: appGlyph(Icons.timelapse_rounded),
        pulse: false,
        prominent: false,
      );
    case MarketPropertyRequestPriority.standard:
      return (
        label: isAr ? 'عادي' : 'Standard',
        color: const Color(0xFF64748B),
        icon: Icons.check_rounded,
        pulse: false,
        prominent: false,
      );
  }
}

Color _marketRequestBorderAccent(
  MarketPropertyRequestRow r,
  ColorScheme cs,
  Color purposeAccent,
) {
  switch (r.requestPriority) {
    case MarketPropertyRequestPriority.immediate:
      return const Color(0xFFDC2626);
    case MarketPropertyRequestPriority.urgent:
      return const Color(0xFFEA580C);
    case MarketPropertyRequestPriority.priority:
      return const Color(0xFFF59E0B);
    case MarketPropertyRequestPriority.standard:
      return Color.lerp(purposeAccent, cs.primary, 0.35) ?? purposeAccent;
    case MarketPropertyRequestPriority.flexible:
      return Color.lerp(cs.outline, purposeAccent, 0.45) ?? cs.outline;
  }
}

class _IconBadgeButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final int badge;
  final Color color;
  final VoidCallback onPressed;

  const _IconBadgeButton({
    required this.tooltip,
    required this.icon,
    required this.badge,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(999),
              child: Ink(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(icon, color: color),
              ),
            ),
          ),
          if (badge > 0)
            PositionedDirectional(
              end: 2,
              top: 2,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: cs.error,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: cs.surface, width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        blurRadius: 10,
                        offset: const Offset(0, 6),
                        color: Colors.black.withValues(alpha: 0.12),
                      ),
                    ],
                  ),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onError,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BadgeIcon extends StatelessWidget {
  final IconData icon;
  final Widget? mark;
  final int badge;
  final Color color;

  const _BadgeIcon({
    required this.icon,
    this.mark,
    required this.badge,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          mark ?? Icon(icon, color: color, size: 24),
          if (badge > 0)
            PositionedDirectional(
              end: -6,
              top: -4,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: cs.error,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: cs.surface, width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        blurRadius: 10,
                        offset: const Offset(0, 6),
                        color: Colors.black.withValues(alpha: 0.12),
                      ),
                    ],
                  ),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onError,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// أيقونة «إدارتي» في الشريط السفلي: نقطة تنبيه بدون رقم مربك.
class _DeskNavBottomIcon extends StatelessWidget {
  const _DeskNavBottomIcon({
    required this.icon,
    required this.showDot,
    this.filled = false,
  });

  final IconData icon;
  final bool showDot;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = filled ? cs.primary : cs.onSurface;
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(icon, color: c, size: 24),
          if (showDot)
            PositionedDirectional(
              end: -2,
              top: -2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: cs.error,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surface, width: 1.2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onTap;

  const _MiniChip({
    required this.icon,
    required this.text,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final light = cs.brightness == Brightness.light;

    final box = Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: light ? 0.10 : 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: light ? const Color(0xFF050505) : cs.onSurface,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: box,
      ),
    );
  }
}

// =========================
// Add Button - مخصص للمالك والمسوق
// =========================

class _AddButton extends StatelessWidget {
  final bool isAr;
  final Color bankColor;
  final bool isMarketer;
  final VoidCallback onAddProperty;
  final VoidCallback onAddRequest;

  const _AddButton({
    required this.isAr,
    required this.bankColor,
    required this.isMarketer,
    required this.onAddProperty,
    required this.onAddRequest,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: bankColor,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            blurRadius: 14,
            spreadRadius: 0,
            offset: const Offset(0, 5),
            color: Colors.black.withValues(alpha: 0.18),
          ),
        ],
      ),
      child: IconButton(
        icon: const Icon(Icons.add, color: Colors.white),
        onPressed: isMarketer ? onAddRequest : onAddProperty,
        tooltip: isMarketer
            ? (isAr ? 'إرسال طلب تسويق' : 'Send marketing request')
            : (isAr ? 'إضافة إعلان' : 'Add property'),
      ),
    );
  }
}

// =========================
// Request Card - لعرض طلبات التسويق
// =========================

class _RequestCard extends StatelessWidget {
  final Map<String, dynamic> request;
  final bool isAr;
  final Color bankColor;
  final VoidCallback onTap;
  final DateTime? Function(dynamic) tryParseDt;
  final String Function(DateTime, bool) timeAgo;
  final VoidCallback? onInviteMarketer;
  final VoidCallback? onMakeOffer;
  final VoidCallback? onSignContract;
  final VoidCallback? onViewPermit;

  const _RequestCard({
    required this.request,
    required this.isAr,
    required this.bankColor,
    required this.onTap,
    required this.tryParseDt,
    required this.timeAgo,
    this.onInviteMarketer,
    this.onMakeOffer,
    this.onSignContract,
    this.onViewPermit,
  });

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
      case 'new':
        return isAr ? 'بانتظار موافقة وسيط' : 'Pending mediator';
      case 'invited':
        return isAr ? 'تم إرسال الدعوات' : 'Invites sent';
      case 'offers_received':
        return isAr ? 'تم استلام عروض' : 'Offers received';
      case 'assigned':
        return isAr ? 'تم اختيار مسوق' : 'Marketer assigned';
      case 'contract':
      case 'pending_owner':
      case 'signed':
        return isAr ? 'بانتظار التصريح والنشر' : 'Awaiting permit and publication';
      case 'published':
      case 'active':
      case 'approved':
        return isAr ? 'منشور' : 'Published';
      default:
        return status;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
      case 'new':
      case 'invited':
        return Colors.orange;
      case 'offers_received':
        return Colors.blue;
      case 'assigned':
      case 'contract':
      case 'pending_owner':
      case 'signed':
        return Colors.purple;
      case 'published':
      case 'active':
      case 'approved':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String _safe(dynamic v) => (v ?? '').toString().trim();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final id = _safe(request['id']);
    final title = _safe(request['title']).isNotEmpty
        ? _safe(request['title'])
        : _safe(request['request_title']);
    final city = _safe(request['city']).isNotEmpty
        ? _safe(request['city'])
        : _safe(request['request_city']);
    final status = _safe(request['status']).toLowerCase();
    final createdAt =
        tryParseDt(request['created_at'] ?? request['updated_at']);
    final when = createdAt == null
        ? ''
        : DateHelper.fmtCivilDateTime(createdAt.toLocal(), isAr: isAr);

    final hasActions = onInviteMarketer != null ||
        onMakeOffer != null ||
        onSignContract != null ||
        onViewPermit != null;

    return Card(
      elevation: 1.6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: bankColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.description_outlined, color: bankColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty
                              ? (isAr ? 'طلب إعلان' : 'Listing request')
                              : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [if (id.isNotEmpty) id, if (when.isNotEmpty) when]
                              .join('  •  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection:
                              DateHelper.calendarTextDirection(isAr: isAr),
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (city.isNotEmpty)
                    _MiniChip(
                      icon: Icons.location_on_outlined,
                      text: city,
                      color: bankColor,
                    ),
                  _MiniChip(
                    icon: Icons.info_outline,
                    text: _getStatusText(status),
                    color: _getStatusColor(status),
                  ),
                ],
              ),
              if (hasActions) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 620;
                    final buttons = <Widget>[
                      if (onInviteMarketer != null)
                        _buildActionButton(
                          icon: Icons.person_add_outlined,
                          label: isAr ? 'دعوة مسوق' : 'Invite marketer',
                          onPressed: onInviteMarketer!,
                          color: Colors.blue,
                        ),
                      if (onMakeOffer != null)
                        _buildActionButton(
                          icon: Icons.handshake_outlined,
                          label: isAr ? 'إتمام الصفقة' : 'Complete deal',
                          onPressed: onMakeOffer!,
                          color: Colors.green,
                        ),
                      if (onSignContract != null)
                        _buildActionButton(
                          icon: Icons.description_outlined,
                          label: isAr ? 'توقيع عقد' : 'Sign contract',
                          onPressed: onSignContract!,
                          color: Colors.purple,
                        ),
                      if (onViewPermit != null)
                        _buildActionButton(
                          icon: Icons.assignment_turned_in_outlined,
                          label: isAr ? 'عرض التصريح' : 'View permit',
                          onPressed: onViewPermit!,
                          color: Colors.orange,
                        ),
                    ];

                    if (narrow) {
                      return Column(
                        children: [
                          for (int i = 0; i < buttons.length; i++) ...[
                            SizedBox(width: double.infinity, child: buttons[i]),
                            if (i != buttons.length - 1)
                              const SizedBox(height: 8),
                          ],
                        ],
                      );
                    }

                    return Row(
                      children: [
                        for (int i = 0; i < buttons.length; i++) ...[
                          Expanded(child: buttons[i]),
                          if (i != buttons.length - 1) const SizedBox(width: 8),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: icon == Icons.handshake || icon == Icons.handshake_outlined
          ? const DealClaspIcon(size: 16, color: Colors.white)
          : Icon(icon, size: 16),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// =========================
// Reservation cards/actions
// =========================

enum _ReservationActionKind { outlined, filledDanger }

class _ReservationAction {
  final _ReservationActionKind kind;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  const _ReservationAction({
    required this.kind,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
}

class _ReservationCard extends StatelessWidget {
  final Color bankColor;
  final IconData icon;
  final String title;
  final Widget? subtitle;
  final List<Widget> chips;
  final Widget priceTable;
  final _ReservationAction? primaryAction;
  final _ReservationAction? secondaryAction;
  final _ReservationAction? thirdAction;
  final _ReservationAction? fourthAction;
  final DateTime? Function(dynamic) tryParseDt;
  final String Function(DateTime, bool) timeAgo;
  final String Function(DateTime) fmtDateTime;

  final Widget? bodyExtra;
  final bool frozenWatermark;
  final String? frozenWatermarkText;

  const _ReservationCard({
    required this.bankColor,
    required this.icon,
    required this.title,
    required this.chips,
    required this.priceTable,
    required this.primaryAction,
    required this.secondaryAction,
    required this.thirdAction,
    this.fourthAction,
    required this.tryParseDt,
    required this.timeAgo,
    required this.fmtDateTime,
    this.subtitle,
    this.bodyExtra,
    this.frozenWatermark = false,
    this.frozenWatermarkText,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget buildAction(_ReservationAction a) {
      final label = Text(
        a.label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          height: 1.15,
          fontSize: 12.5,
        ),
      );

      switch (a.kind) {
        case _ReservationActionKind.outlined:
          return OutlinedButton.icon(
            onPressed: a.onPressed,
            icon: Icon(a.icon, size: 18),
            label: label,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          );

        case _ReservationActionKind.filledDanger:
          return ElevatedButton.icon(
            onPressed: a.onPressed,
            icon: Icon(a.icon, size: 18),
            label: label,
            style: ElevatedButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          );
      }
    }

    final seenActionKeys = <String>{};
    final actions = <_ReservationAction>[];
    void addAction(_ReservationAction? action) {
      if (action == null) return;
      final key = '${action.icon.codePoint}:${action.label}';
      if (!seenActionKeys.add(key)) return;
      actions.add(action);
    }

    addAction(primaryAction);
    addAction(secondaryAction);
    addAction(thirdAction);
    addAction(fourthAction);

    final light = cs.brightness == Brightness.light;
    final strongText = light ? const Color(0xFF050505) : cs.onSurface;
    final cardBg = light ? const Color(0xFFFFFFFF) : cs.surface;
    final tintedBg = Color.alphaBlend(
      bankColor.withValues(alpha: light ? 0.055 : 0.12),
      cardBg,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: kIsWeb ? tintedBg : null,
        gradient: kIsWeb
            ? null
            : LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [tintedBg, cardBg],
              ),
        border: Border.all(
          color: Color.alphaBlend(
            bankColor.withValues(alpha: light ? 0.30 : 0.42),
            cs.outlineVariant.withValues(alpha: 0.55),
          ),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            blurRadius: 22,
            offset: const Offset(0, 12),
            color: cs.shadow.withValues(alpha: light ? 0.10 : 0.22),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: bankColor.withValues(alpha: light ? 0.14 : 0.20),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: bankColor.withValues(alpha: 0.26),
                    ),
                  ),
                  child: icon == Icons.handshake ||
                          icon == Icons.handshake_outlined
                      ? DealClaspIcon(size: 24, color: bankColor)
                      : Icon(icon, color: bankColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: strongText,
                            ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        subtitle!,
                      ],
                      if (bodyExtra != null) ...[
                        const SizedBox(height: 8),
                        bodyExtra!,
                      ],
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: chips),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: light
                              ? const Color(0xFFF7F7F7)
                              : cs.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: 0.55),
                          ),
                        ),
                        child: priceTable,
                      ),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _DealCardActions(
                          actions: actions,
                          buildAction: buildAction,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (frozenWatermark)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.surface.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: cs.tertiaryContainer.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        frozenWatermarkText ?? 'Pending with another partner',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: cs.onTertiaryContainer,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DealCardActions extends StatelessWidget {
  final List<_ReservationAction> actions;
  final Widget Function(_ReservationAction) buildAction;

  const _DealCardActions({
    required this.actions,
    required this.buildAction,
  });

  @override
  Widget build(BuildContext context) {
    final danger = actions
        .where((a) => a.kind == _ReservationActionKind.filledDanger)
        .toList();
    final rest = actions
        .where((a) => a.kind != _ReservationActionKind.filledDanger)
        .toList();

    Widget pairRow(List<_ReservationAction> pair) {
      if (pair.length == 1) {
        return SizedBox(
          width: double.infinity,
          child: buildAction(pair.first),
        );
      }
      return Row(
        children: [
          Expanded(child: buildAction(pair[0])),
          const SizedBox(width: 8),
          Expanded(child: buildAction(pair[1])),
        ],
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < rest.length; i += 2) {
      rows.add(
          pairRow(rest.sublist(i, i + 2 > rest.length ? rest.length : i + 2)));
      if (i + 2 < rest.length || danger.isNotEmpty) {
        rows.add(const SizedBox(height: 8));
      }
    }
    for (var i = 0; i < danger.length; i++) {
      rows.add(
        SizedBox(
          width: double.infinity,
          child: buildAction(danger[i]),
        ),
      );
      if (i != danger.length - 1) rows.add(const SizedBox(height: 8));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// عدّاد تنازلي لمهلة الحجز (مثلاً 72 ساعة) — يُحدَّث كل ثانية.
class _ReservationExpiryCountdown extends StatefulWidget {
  final DateTime expiresAt;
  final DateTime? heldSince;
  final bool isAr;

  const _ReservationExpiryCountdown({
    required this.expiresAt,
    required this.isAr,
    this.heldSince,
  });

  @override
  State<_ReservationExpiryCountdown> createState() =>
      _ReservationExpiryCountdownState();
}

class _ReservationExpiryCountdownState
    extends State<_ReservationExpiryCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final left = widget.expiresAt.difference(now);
    final style = TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: 13,
      color: left.isNegative ? cs.error : cs.primary,
    );
    if (left.isNegative) {
      return Text(
        widget.isAr ? 'انتهت مهلة الحجز' : 'Hold period ended',
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    final h = left.inHours;
    final m = left.inMinutes.remainder(60);
    final s = left.inSeconds.remainder(60);
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    final text = widget.isAr
        ? 'متبقٍ على إتمام الصفقة: $hh:$mm:$ss'
        : 'Time left to complete the deal: $hh:$mm:$ss';
    final since = widget.heldSince;
    Widget pulse = const SizedBox.shrink();
    if (since != null && !left.isNegative) {
      final total = widget.expiresAt.difference(since);
      final elapsed = now.difference(since);
      final p = total.inMilliseconds <= 0
          ? 1.0
          : (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
      final urgent = left.inHours < 6;
      pulse = Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: p,
            minHeight: 5,
            backgroundColor: cs.primary.withValues(alpha: 0.12),
            color: urgent ? cs.error : cs.primary,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        pulse,
      ],
    );
  }
}

/// عدد أعمدة شبكة بطاقات الإعلانات والخليط (صفحتي / الرئيسية / صفقاتي).
/// شاشات كبيرة: 3، متوسطة: 2، ضيقة: 1 — الصف الأخير يتمدد لملء الفراغ.
int _homeListingGridCrossAxisCount(double w, [BuildContext? context]) {
  if (context != null && ViewportScrollPolicy.isCompactTouchLike(context)) {
    return 1;
  }
  if (w < ViewportScrollPolicy.compactBreakpoint) return 1;
  if (w < 1100) return 2;
  return 3;
}

/// ارتفاع موحّد اختياري — لا يُستخدم؛ IntrinsicHeight مع LayoutBuilder يخفي البطاقات على ويب سطح المكتب.
double? _homeListingGridEqualCardHeight({
  required double maxWidth,
  required int crossAxisCount,
  double horizontalPadding = 24,
  double spacing = 12,
}) {
  return null;
}

/// جوال وويب وويندوز: صورة أعلى البيانات دائماً (شبكي وعمودي).
bool _homeListingCardsUseSideBySideLayout(BuildContext context) {
  return false;
}

/// صف شبكة بطاقات: الأعمدة الفعلية فقط (1/2/3) تتمدد لملء الصف دون خانات فارغة.
///
/// لا تستخدم [IntrinsicHeight]: [UnifiedRealEstateCard] مبنية على [LayoutBuilder]
/// و`computeDryLayout` يعيد ارتفاع 0 في إصدارات الويب (ويندوز كروم/إيدج خصوصاً)،
/// فتصبح صفوف الشبكة بارتفاع صفر وتختفي بطاقات الإعلان والطلب.
Widget _listingFeedCardsRow({
  required int cross,
  required int start,
  required int total,
  required double spacing,
  required double? equalH,
  required Widget Function(int index) cardAt,
}) {
  if (cross <= 1) {
    return total <= 0 ? const SizedBox.shrink() : cardAt(start);
  }
  final remaining = (total - start).clamp(0, cross);
  if (remaining <= 0) return const SizedBox.shrink();
  return _EqualHeightFeedRow(
    cross: cross,
    start: start,
    total: total,
    spacing: spacing,
    equalHeight: equalH,
    cardAt: cardAt,
  );
}

class _EqualHeightFeedRow extends StatefulWidget {
  const _EqualHeightFeedRow({
    required this.cross,
    required this.start,
    required this.total,
    required this.spacing,
    required this.equalHeight,
    required this.cardAt,
  });

  final int cross;
  final int start;
  final int total;
  final double spacing;
  final double? equalHeight;
  final Widget Function(int index) cardAt;

  @override
  State<_EqualHeightFeedRow> createState() => _EqualHeightFeedRowState();
}

class _EqualHeightFeedRowState extends State<_EqualHeightFeedRow> {
  late List<GlobalKey> _cardKeys;
  double? _rowHeight;

  int get _visibleCount => (widget.total - widget.start).clamp(0, widget.cross);

  @override
  void initState() {
    super.initState();
    _cardKeys = List<GlobalKey>.generate(_visibleCount, (_) => GlobalKey());
    _rowHeight = widget.equalHeight;
  }

  @override
  void didUpdateWidget(covariant _EqualHeightFeedRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cross != widget.cross ||
        oldWidget.start != widget.start ||
        oldWidget.total != widget.total) {
      _cardKeys = List<GlobalKey>.generate(_visibleCount, (_) => GlobalKey());
      _rowHeight = widget.equalHeight;
    }
  }

  void _measureRowAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      var tallest = 0.0;
      for (final key in _cardKeys) {
        final renderObject = key.currentContext?.findRenderObject();
        if (renderObject is RenderBox && renderObject.hasSize) {
          tallest = tallest < renderObject.size.height
              ? renderObject.size.height
              : tallest;
        }
      }
      if (tallest <= 0 || (_rowHeight != null && tallest <= _rowHeight! + 1)) {
        return;
      }
      setState(() => _rowHeight = tallest);
    });
  }

  @override
  Widget build(BuildContext context) {
    _measureRowAfterLayout();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _visibleCount; index++) ...[
          if (index > 0) SizedBox(width: widget.spacing),
          Expanded(
            child: SizedBox(
              height: _rowHeight,
              child: KeyedSubtree(
                key: _cardKeys[index],
                child: widget.cardAt(widget.start + index),
              ),
            ),
          ),
        ],
        for (var index = _visibleCount; index < widget.cross; index++) ...[
          SizedBox(width: widget.spacing),
          const Expanded(child: SizedBox.shrink()),
        ],
      ],
    );
  }
}

List<Widget> _smartDashboardCardRows({
  required List<Widget> cards,
  required double maxWidth,
  required BuildContext context,
  double spacing = 12,
}) {
  if (cards.isEmpty) return const <Widget>[];
  final cross = _homeListingGridCrossAxisCount(maxWidth, context);
  if (cross <= 1) {
    return [
      for (var i = 0; i < cards.length; i++) ...[
        if (i > 0) SizedBox(height: spacing),
        cards[i],
      ],
    ];
  }
  final rows = <Widget>[];
  for (var start = 0; start < cards.length; start += cross) {
    if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
    rows.add(
      _listingFeedCardsRow(
        cross: cross,
        start: start,
        total: cards.length,
        spacing: spacing,
        equalH: null,
        cardAt: (i) => cards[i],
      ),
    );
  }
  return rows;
}

/// ارتفاع صورة رأس البطاقة — ثابت عبر الصف حتى لا يختل عند تمدد بطاقتين.
double _homeListingHeroImageHeight(BuildContext context,
    {bool isRequest = false}) {
  return 228;
}

/// نسبة صورة البطاقة: أقصر على الشاشات الضيقة لتوفير مساحة للبيانات.
double _homeListingHeroAspectRatio(BuildContext context,
    {bool isRequest = false}) {
  if (ViewportScrollPolicy.isCompactTouchLike(context)) {
    return 1.72;
  }
  final w = MediaQuery.sizeOf(context).width;
  final cols = _homeListingGridCrossAxisCount(w, context);
  if (cols >= 3) return 1.72;
  return 1.62;
}

/// صفقة مكتملة/مباع — تُستبعد من المفضلة ويُخفى قلب التفضيل.
bool _listingCompletedDealForFavorites(Property p) {
  final s = (p.status ?? '').trim().toLowerCase();
  final rs = (p.reservationStatus ?? '').trim().toLowerCase();
  return s == 'sold' ||
      s == 'closed' ||
      s == 'completed' ||
      rs == 'sold' ||
      rs == 'closed' ||
      rs == 'completed';
}

Widget _wrapEqualGridCardHeight({
  required double? height,
  required Widget child,
}) {
  if (height == null) return child;
  return ConstrainedBox(
    constraints: BoxConstraints(minHeight: height),
    child: child,
  );
}

// =========================
// Mixed home timeline (إعلانات + طلبات — الأحدث أولاً)
// =========================

class _HomeMixedTimeline extends StatelessWidget {
  const _HomeMixedTimeline({
    required this.entries,
    this.scrollController,
    this.primaryScroll = false,
    required this.currentUserId,
    required this.isAr,
    required this.bankColor,
    required this.isFav,
    required this.onToggleFav,
    required this.onOpenDetails,
    required this.activeHoldCount,
    required this.isReserved,
    required this.reservedUntil,
    required this.reservedByName,
    required this.onAddToCart,
    required this.onEditProperty,
    required this.onDeleteProperty,
    required this.timeAgo,
    required this.canShowCartButton,
    this.onPropertyViewsInteraction,
    this.onCopyListingWebLink,
    required this.onOpenMarketRequest,
    this.onSubmitMarketRequestOffer,
    required this.marketRequestPriorityLabel,
    this.suppressPublicOwnerIdentityOnCards = false,
    this.showRegulatoryIdentityOnCards = false,
    this.onShareListingFromCard,
    this.onHomeHideFromFeed,
    this.onHomeReportListing,
    this.onHomeHideMarketRequest,
    this.onHomeReportMarketRequest,
    this.onEditMarketRequest,
    this.onCopyMarketRequestWebLink,
    this.onShareMarketRequestFromCard,
    this.homeFeedShowsHiddenOnly = false,
    this.onRestorePropertyToHome,
    this.onWithdrawPropertyReport,
    this.onRestoreMarketRequest,
    this.markPublishedItemsAsMine = false,
    this.dealSubscriptionBlocked = false,
    this.onSubscribeForDeal,
    this.marketRequestApplicantCount,
    this.previouslyOfferedRequest,
  });

  final List<HomeMixedFeedEntry> entries;
  final ScrollController? scrollController;
  final bool primaryScroll;
  final String currentUserId;
  final bool isAr;
  final Color bankColor;
  final bool Function(String id) isFav;
  final Future<void> Function(String id) onToggleFav;
  final void Function(Property p) onOpenDetails;
  final int Function(String propertyId) activeHoldCount;
  final bool Function(String propertyId) isReserved;
  final DateTime? Function(String propertyId) reservedUntil;
  final String? Function(String propertyId) reservedByName;
  final Future<void> Function(Property p) onAddToCart;
  final Future<void> Function(Property p) onEditProperty;
  final Future<void> Function(Property p) onDeleteProperty;
  final String Function(DateTime, bool) timeAgo;
  final bool canShowCartButton;
  final void Function(BuildContext context, Property p, bool isOwner)?
      onPropertyViewsInteraction;
  final Future<void> Function(Property p)? onCopyListingWebLink;
  final void Function(MarketPropertyRequestRow r) onOpenMarketRequest;
  final void Function(MarketPropertyRequestRow r)? onSubmitMarketRequestOffer;
  final String Function(MarketPropertyRequestRow r) marketRequestPriorityLabel;

  final bool suppressPublicOwnerIdentityOnCards;
  final bool showRegulatoryIdentityOnCards;
  final Future<void> Function(Property p)? onShareListingFromCard;

  final Future<void> Function(Property p)? onHomeHideFromFeed;
  final Future<void> Function(Property p)? onHomeReportListing;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onHomeHideMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onHomeReportMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)? onEditMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onCopyMarketRequestWebLink;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onShareMarketRequestFromCard;

  final bool homeFeedShowsHiddenOnly;
  final Future<void> Function(Property p)? onRestorePropertyToHome;
  final Future<void> Function(Property p)? onWithdrawPropertyReport;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onRestoreMarketRequest;

  final bool dealSubscriptionBlocked;
  final VoidCallback? onSubscribeForDeal;
  final int Function(String requestId)? marketRequestApplicantCount;
  final bool Function(String requestId)? previouslyOfferedRequest;

  /// عند `true` (تبويب «إعلاناتي/طلباتي»): تُغلَّف كل بطاقة إعلان وصلت لمرحلة
  /// النشر العام (`published` أو `reserved`) بشارة «منشور» صغيرة في الزاوية
  /// العلوية لتمييز أنّ هذا الإعلان منشور للجميع في الرئيسية، ويخصّ المستخدم
  /// (إمّا كمعلن فرد أو كمسوّق نشره نيابة عن المالك).
  final bool markPublishedItemsAsMine;

  Widget _gridCellAt(int index) {
    if (index >= entries.length) return const SizedBox.shrink();
    return _cardForEntry(entries[index]) ?? const SizedBox.shrink();
  }

  /// شارة «منشور» صغيرة في الزاوية العلوية للبطاقة — تُستخدم في تبويب
  /// «إعلاناتي/طلباتي» لتمييز أنّ الإعلان وصل للنشر العام في الرئيسية
  /// رغم أنه يخصّ المستخدم (كمعلن فرد أو كمسوّق نشر نيابة عن المالك).
  Widget _wrapWithPublishedChip(
    Widget card,
    Property property, {
    required bool showChip,
  }) {
    if (!showChip) return card;
    return _wrapMinePublishedListingCard(
      card: card,
      property: property,
      currentUserId: currentUserId,
      isAr: isAr,
    );
  }

  Widget? _cardForEntry(HomeMixedFeedEntry e) {
    final p = e.listing;
    if (p != null) {
      final isOwner = p.ownerId == currentUserId;
      final isGuest = currentUserId == 'guest';
      final showDeal = ListingPermissionsHelper.shouldShowHomeListingDealButton(
            property: p,
            currentUserId: isGuest ? null : currentUserId,
            isGuest: isGuest,
          ) ||
          ListingPermissionsHelper.shouldShowHomeListingBidButton(
            property: p,
            currentUserId: isGuest ? null : currentUserId,
            isGuest: isGuest,
          );
      final card = _RealEstateCard(
        property: p,
        isOwner: isOwner,
        isAr: isAr,
        bankColor: bankColor,
        favorite: !isGuest && isFav(p.id),
        onToggleFav: () => onToggleFav(p.id),
        onOpenDetails: () => onOpenDetails(p),
        activeCartHoldsCount: activeHoldCount(p.id),
        isReserved: isReserved(p.id),
        reservedUntil: reservedUntil(p.id),
        reservedByName: reservedByName(p.id),
        onAddToCart: showDeal ? () => onAddToCart(p) : null,
        currentUserId: currentUserId,
        showEditDelete: isOwner,
        onEditProperty: isOwner ? () => onEditProperty(p) : null,
        onDeleteProperty: isOwner ? () => onDeleteProperty(p) : null,
        timeAgo: timeAgo,
        canShowCartButton: canShowCartButton,
        onViewsPillTap: onPropertyViewsInteraction == null
            ? null
            : (ctx) => onPropertyViewsInteraction!(ctx, p, isOwner),
        showListingQuickActions: true,
        onCopyListingWebLink: onCopyListingWebLink,
        suppressPublicOwnerIdentity: suppressPublicOwnerIdentityOnCards,
        showRegulatoryIdentityOnCard:
            showRegulatoryIdentityOnCards && currentUserId != 'guest',
        omitMarketingLicenseEntriesOnCard: true,
        onShareListingFromCard: onShareListingFromCard == null
            ? null
            : () => onShareListingFromCard!(p),
        onHomeHideFromFeed: onHomeHideFromFeed,
        onHomeReportListing: onHomeReportListing,
        homeFeedShowsHiddenOnly: homeFeedShowsHiddenOnly,
        onRestorePropertyToHome: onRestorePropertyToHome,
        onWithdrawPropertyReport: onWithdrawPropertyReport,
        preferStaticPrimaryImage: true,
      );
      return _wrapWithPublishedChip(
        card,
        p,
        showChip: markPublishedItemsAsMine,
      );
    }
    final r = e.request;
    if (r == null) return null;
    return _MarketRequestListingStyleCard(
      request: r,
      isAr: isAr,
      bankColor: bankColor,
      currentUserId: currentUserId,
      timeAgo: timeAgo,
      priorityLabel: marketRequestPriorityLabel(r),
      onOpen: () => onOpenMarketRequest(r),
      onSubmitOffer: onSubmitMarketRequestOffer == null
          ? null
          : () => onSubmitMarketRequestOffer!(r),
      dealSubscriptionBlocked: dealSubscriptionBlocked,
      onSubscribeForDeal: onSubscribeForDeal,
      homeFeedShowsHiddenOnly: homeFeedShowsHiddenOnly,
      onRestoreMarketRequest: onRestoreMarketRequest,
      onHomeHideMarketRequest: onHomeHideMarketRequest,
      onHomeReportMarketRequest: onHomeReportMarketRequest,
      onEditMarketRequest: onEditMarketRequest,
      onCopyMarketRequestWebLink: onCopyMarketRequestWebLink,
      onShareMarketRequestFromCard: onShareMarketRequestFromCard,
      dealApplicantCount: marketRequestApplicantCount?.call(r.id) ?? 0,
      previouslyOffered: previouslyOfferedRequest?.call(r.id) ?? false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    Widget buildEntryList({
      required int cross,
      required double maxWidth,
      required ScrollController? controller,
      required bool primary,
    }) {
      const spacing = 8.0;
      const pad = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

      final cacheExtent = primary && kIsWeb ? 360.0 : (primary ? 250.0 : 0.0);

      if (cross <= 1) {
        return ListView.separated(
          // ويب/Expanded: primary:false دائماً — الاعتماد على PrimaryScrollController
          // كان يُظهر عدد النتائج دون رسم البطاقات (ارتفاع/ربط تمرير معطوب).
          cacheExtent: cacheExtent, controller: controller,
          primary: false,
          shrinkWrap: !primary,
          physics: primary
              ? const AlwaysScrollableScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: pad,
          itemCount: entries.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final card = _cardForEntry(entries[i]);
            return card ?? const SizedBox.shrink();
          },
        );
      }

      final rowCount = (entries.length + cross - 1) ~/ cross;
      final equalH = _homeListingGridEqualCardHeight(
        maxWidth: maxWidth,
        crossAxisCount: cross,
        horizontalPadding: 24,
        spacing: spacing,
      );
      return ListView.separated(
        cacheExtent: cacheExtent,
        controller: controller,
        primary: false,
        shrinkWrap: !primary,
        physics: primary
            ? const AlwaysScrollableScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
        padding: pad,
        itemCount: rowCount,
        separatorBuilder: (_, __) => const SizedBox(height: spacing),
        itemBuilder: (context, row) {
          final start = row * cross;
          // ارتفاع موحّد بين بطاقة الإعلان والطلب في نفس الصف.
          return _listingFeedCardsRow(
            cross: cross,
            start: start,
            total: entries.length,
            spacing: spacing,
            equalH: equalH,
            cardAt: (i) => _gridCellAt(i),
          );
        },
      );
    }

    // primaryScroll: قائمة جذر داخل Expanded → shrinkWrap=false + AlwaysScrollable.
    // ListView.primary يبقى false دائماً أعلاه (لا PrimaryScrollController على الويب).
    if (primaryScroll) {
      return LayoutBuilder(
        builder: (context, c) {
          final cross = _homeListingGridCrossAxisCount(c.maxWidth, context);
          return buildEntryList(
            cross: cross,
            maxWidth: c.maxWidth,
            controller: scrollController,
            primary: true,
          );
        },
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: LayoutBuilder(
        builder: (context, c) {
          final cross = _homeListingGridCrossAxisCount(c.maxWidth, context);
          return buildEntryList(
            cross: cross,
            maxWidth: c.maxWidth,
            controller: null,
            primary: false,
          );
        },
      ),
    );
  }
}

// =========================
// Market request card — نفس هيكل بطاقة الإعلان (قائمة: صورة + محتوى)
// =========================

class _MarketRequestListingStyleCard extends StatelessWidget {
  const _MarketRequestListingStyleCard({
    required this.request,
    required this.isAr,
    required this.bankColor,
    required this.currentUserId,
    required this.timeAgo,
    required this.priorityLabel,
    required this.onOpen,
    this.onSubmitOffer,
    this.homeFeedShowsHiddenOnly = false,
    this.onRestoreMarketRequest,
    this.onHomeHideMarketRequest,
    this.onHomeReportMarketRequest,
    this.onEditMarketRequest,
    this.onCopyMarketRequestWebLink,
    this.onShareMarketRequestFromCard,
    this.dealSubscriptionBlocked = false,
    this.onSubscribeForDeal,
    this.dealApplicantCount = 0,
    this.previouslyOffered = false,
  });

  final MarketPropertyRequestRow request;
  final bool isAr;
  final Color bankColor;
  final String currentUserId;
  final String Function(DateTime, bool) timeAgo;
  final String priorityLabel;
  final VoidCallback onOpen;
  final VoidCallback? onSubmitOffer;
  final bool homeFeedShowsHiddenOnly;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onRestoreMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onHomeHideMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onHomeReportMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)? onEditMarketRequest;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onCopyMarketRequestWebLink;
  final Future<void> Function(MarketPropertyRequestRow r)?
      onShareMarketRequestFromCard;
  final bool dealSubscriptionBlocked;
  final VoidCallback? onSubscribeForDeal;
  final int dealApplicantCount;
  final bool previouslyOffered;

  /// رقم الطلب العقاري من الخادم فقط ([MarketPropertyRequestRow.requestPublicCode])؛ لا يُشتق من UUID.
  static String? _requestPublicTenDigit(MarketPropertyRequestRow r) {
    final c = r.requestPublicCode?.trim() ?? '';
    if (c.isEmpty) return null;
    return DisplayIds.tenDigit(c);
  }

  static Future<void> _copyValue(
    BuildContext context,
    String value,
    bool isAr,
  ) async {
    final v = value.trim();
    if (v.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: v));
    if (!context.mounted) return;
    AppNotice.offer(context,
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(isAr ? 'تم النسخ' : 'Copied'),
      ),
    );
  }

  static Widget _copyIcon(BuildContext context, String value, bool isAr) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_copyValue(context, value, isAr)),
      child: IconButton(
        tooltip: isAr ? 'نسخ' : 'Copy',
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        iconSize: 16,
        icon: const Icon(Icons.copy_rounded),
        onPressed: () => unawaited(_copyValue(context, value, isAr)),
      ),
    );
  }

  static String _areaSpec(MarketPropertyRequestRow r, bool isAr) {
    final area = r.areaMinM2;
    if (area == null) return '';
    final v = AppMoney.formatNumber(
      area,
      isAr: isAr,
      maxFractionDigits: 0,
    );
    return isAr ? '≥ $v م²' : '≥ $v m²';
  }

  static String _roomsSpec(MarketPropertyRequestRow r, bool isAr) {
    final bd = r.details['bedrooms'];
    if (bd is! num) return '';
    final n = bd.toInt();
    return isAr ? '$n غرف' : '$n br';
  }

  static String _districtSpec(MarketPropertyRequestRow r) {
    final d =
        r.districts.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (d.isNotEmpty) return d.first;
    return r.city.trim();
  }

  /// إخفاء القائمة عند عدم توفر إجراءات (حسب حالة الطلب في الخادم).
  static bool _showOverflowMenuForStatus(
    MarketPropertyRequestRow r, {
    required bool allowMenu,
    required bool baseShowMenu,
  }) {
    if (!allowMenu || !baseShowMenu) return false;
    final st = r.status.trim().toLowerCase();
    if (st == 'closed' || st == 'cancelled' || st == 'canceled') {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    try {
      return _buildSafe(context);
    } catch (e, st) {
      assert(() {
        // ignore: avoid_print
        print('[DBG][HOME][REQUEST_CARD] build failed: $e\n$st');
        return true;
      }());
      final cs = Theme.of(context).colorScheme;
      return Material(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(_kHomeCardRadius),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(_kHomeCardRadius),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              isAr
                  ? (request.title.trim().isEmpty
                      ? 'طلب عقاري'
                      : request.title.trim())
                  : (request.title.trim().isEmpty
                      ? 'Market request'
                      : request.title.trim()),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
          ),
        ),
      );
    }
  }

  Widget _buildSafe(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final r = request;
    final typeKey =
        r.propertyType.trim().isEmpty ? 'apartment' : r.propertyType;
    final typeAccent = PropertyTypeCatalog.accentFor(typeKey);
    final purposeAccent = r.purpose == 'rent'
        ? cs.tertiary
        : (Color.lerp(bankColor, cs.primary, 0.5) ?? bankColor);
    final borderColor = theme.brightness == Brightness.light
        ? Colors.black.withValues(alpha: 0.15)
        : Colors.white.withValues(alpha: 0.15);
    final loggedIn = currentUserId != 'guest';
    final requestStatus = r.status.trim().toLowerCase();
    final requestCompleted = requestStatus == 'completed' ||
        requestStatus == 'closed' ||
        requestStatus == 'sold';
    final deletionRequested =
        requestStatus == 'delete_requested' || r.deletionRequestedAt != null;
    final baseShowMenu = (homeFeedShowsHiddenOnly &&
            loggedIn &&
            onRestoreMarketRequest != null) ||
        (!homeFeedShowsHiddenOnly &&
            (onHomeHideMarketRequest != null ||
                onHomeReportMarketRequest != null)) ||
        (onCopyMarketRequestWebLink != null) ||
        (onShareMarketRequestFromCard != null);
    // ضيف: نسخ/مشاركة فقط. مسجّل: إخفاء/بلاغ/استعادة حسب الوضع.
    final showMenu = _showOverflowMenuForStatus(
      r,
      allowMenu: loggedIn || !homeFeedShowsHiddenOnly,
      baseShowMenu: baseShowMenu,
    );
    final canSubmitOffer = !homeFeedShowsHiddenOnly &&
        !requestCompleted &&
        !deletionRequested &&
        (currentUserId == 'guest' || currentUserId != r.requesterId);
    final isRequester =
        currentUserId != 'guest' && currentUserId == r.requesterId;
    final requestImageUrls =
        ListingMediaUrls.marketRequestImageUrls(r, Supabase.instance.client);
    final requestVideoUrl = ListingMediaUrls.marketRequestVideoPlayableUrl(
      r,
      Supabase.instance.client,
    );
    final requestTourUrl = ListingMediaUrls.marketRequestTourUrl(r);
    final requestInAppTour = ListingMediaUrls.inAppTourFromPayload(r.details);

    final headline = PropertyListingDisplay.compactRequestTitle(r, isAr);
    final requestTen = _requestPublicTenDigit(r);
    final regionText = r.regionLabel.trim();
    final cityText = r.city.trim();
    final districtText = r.districts
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .join(isAr ? '، ' : ', ');
    final requestLocationLine = PropertyListingDisplay.addressLineFromParts(
      region: regionText,
      governorate: r.governorateLabel,
      city: cityText,
      district: districtText,
      isAr: isAr,
      separator: isAr ? '، ' : ', ',
    );

    final showPublisher = (r.showRequesterName ||
            (r.requesterPublicName?.trim().isNotEmpty == true)) &&
        (r.requesterPublicName?.trim().isNotEmpty == true ||
            (r.requesterAvatarUrl ?? '').trim().isNotEmpty);
    final publisherName = showPublisher
        ? ((r.requesterPublicName ?? '').trim().isEmpty
            ? (isAr ? 'طالب' : 'Requester')
            : (r.requesterPublicName ?? '').trim())
        : '';
    final presenceUnderImage = !isRequester &&
            r.requesterId.trim().isNotEmpty &&
            r.publishPresenceOnCards
        ? UserPresenceStrip(
            userId: r.requesterId.trim(),
            isAr: isAr,
            compact: true,
            photoOverlay: false,
            showInfoButton: false,
            surface: PresenceDisplaySurface.requestCards,
            fallbackTimestamp: r.updatedAt ?? r.createdAt,
          )
        : null;
    final roomsDeal = [
      _roomsSpec(r, isAr),
      if (dealApplicantCount > 0)
        '${isAr ? 'إتمام' : 'Deals'} ${DateHelper.ltrIsolate('$dealApplicantCount/${DealInventoryPolicy.maxApplicantsPerCard}')}',
    ].where((e) => e.isNotEmpty).join(' · ');
    final dataColumn = CatalogEstateCardBody(
      isAr: isAr,
      title: '',
      regionText: regionText,
      governorateText: r.governorateLabel.trim(),
      cityText: cityText,
      districtText: districtText,
      areaText: _areaSpec(r, isAr),
      onCopyLocation: requestLocationLine.isEmpty
          ? null
          : () => unawaited(_copyValue(context, requestLocationLine, isAr)),
      roomsText: roomsDeal,
      publisherCaption: showPublisher
          ? (isAr ? 'نشر الطلب بواسطة' : 'Request posted by')
          : '',
      publisherName: publisherName,
      publisherLeading:
          showPublisher && (r.requesterAvatarUrl ?? '').trim().isNotEmpty
              ? ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: (r.requesterAvatarUrl ?? '').trim(),
                    width: 24,
                    height: 24,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Icon(
                      Icons.person_outline,
                      size: 16,
                      color: bankColor,
                    ),
                  ),
                )
              : null,
      publicId: requestTen,
      publicIdLabel: isAr ? 'رقم الطلب' : 'Request no.',
      amount: SpecifiedBudgetLine(
        min: r.budgetMin,
        max: r.budgetMax,
        isAr: isAr,
        color: purposeAccent,
        inlineCaption: true,
        fontSize: 15,
        alignEnd: false,
      ),
      publishedAt: r.sortTime,
      timeAgo: timeAgo,
      dateCaption: isAr ? 'تاريخ الطلب' : 'Requested',
      presence: null,
      leadingExtras: [
        if (previouslyOffered)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: cs.tertiaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  AppLocalizations.of(context)?.cartPreviouslyOffered ??
                      (isAr ? 'سبق أن قدّمت عرضاً' : 'You previously offered'),
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onTertiaryContainer,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        if (InstantMarketRequestBadge.showsFor(r.requestPriority)) ...[
          InstantMarketRequestFeatureStrip(isAr: isAr),
        ],
        if (deletionRequested || requestCompleted)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: requestCompleted
                      ? Colors.green.withValues(alpha: 0.12)
                      : cs.errorContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    requestCompleted
                        ? (isAr ? 'تمت الصفقة' : 'Deal completed')
                        : (isAr ? 'مرفوع طلب حذف' : 'Deletion requested'),
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: requestCompleted
                          ? Colors.green.shade800
                          : cs.onErrorContainer,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    final requestFooter = LayoutBuilder(
      builder: (context, c) {
        if (canSubmitOffer &&
            dealSubscriptionBlocked &&
            !request.isInstantPaid &&
            onSubscribeForDeal != null) {
          return SubscriptionGateAlertChip(
            isAr: isAr,
            action: SubscriptionGateAction.completeMarketDeal,
            onSubscribe: onSubscribeForDeal!,
            compact: true,
          );
        }
        final mainAction = canSubmitOffer
            ? ElevatedButton.icon(
                onPressed: onSubmitOffer ?? onOpen,
                icon: const DealClaspIcon(size: 18, color: Colors.white),
                label: Text(
                  isAr ? 'إتمام الصفقة' : 'Complete deal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B4D3E),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  elevation: 2,
                  shadowColor: const Color(0xFF0B4D3E).withValues(alpha: 0.35),
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              )
            : OutlinedButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(
                  isAr ? 'تفاصيل الطلب' : 'Request details',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              );
        final editAction = isRequester &&
                request.editCount < request.maxEdits &&
                onEditMarketRequest != null
            ? OutlinedButton.icon(
                onPressed: () => unawaited(onEditMarketRequest!(r)),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(
                  isAr ? 'تعديل الطلب' : 'Edit request',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              )
            : null;
        if (editAction == null) {
          return SizedBox(width: double.infinity, child: mainAction);
        }
        return Row(
          children: [
            Expanded(child: mainAction),
            const SizedBox(width: 8),
            Expanded(child: editAction),
          ],
        );
      },
    );

    final imageStack = Stack(
      fit: StackFit.expand,
      children: [
        ListingMediaGallery(
          key: ValueKey<String>('market-request-media-${r.id}'),
          imageUrls: requestImageUrls,
          videoUrl: requestVideoUrl,
          tourUrl: requestTourUrl,
          fillAvailableHeight: true,
          preferVideoFirst: ListingMediaUrls.marketRequestPrefersVideoCover(r),
          mediaOwnerKey: r.id,
          isAr: isAr,
          aspectRatio: 2.2,
          maxHeight: 164,
          borderRadius: 0,
          onOpenVideo: requestVideoUrl == null
              ? null
              : () => unawaited(
                    PropertyVideoSheet.open(
                      context,
                      isAr: isAr,
                      title: headline,
                      videoUrl: requestVideoUrl,
                    ),
                  ),
          onOpenTour: requestInAppTour != null
              ? () => unawaited(
                    openInAppTourViewer(
                      context: context,
                      tour: requestInAppTour,
                      isAr: isAr,
                    ),
                  )
              : requestTourUrl == null
                  ? null
                  : () => unawaited(
                        launchUrl(
                          Uri.parse(requestTourUrl),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
          emptyChild: ColoredBox(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            child: const BrandingLogoImage(
              fillFrame: true,
              filterQuality: FilterQuality.high,
              errorIcon: Icons.request_quote_outlined,
            ),
          ),
          onOpenImage: onOpen,
        ),
        if (showMenu)
          PositionedDirectional(
            top: 8,
            end: 8,
            child: MarketRequestPublicActionsMenuButton(
              colorScheme: cs,
              homeFeedShowsHiddenOnly: homeFeedShowsHiddenOnly,
              onCopyLink: onCopyMarketRequestWebLink == null
                  ? null
                  : () => onCopyMarketRequestWebLink!(r),
              onShare: onShareMarketRequestFromCard == null
                  ? null
                  : () => onShareMarketRequestFromCard!(r),
              onHideFromHome:
                  homeFeedShowsHiddenOnly || onHomeHideMarketRequest == null
                      ? null
                      : () => onHomeHideMarketRequest!(r),
              onReport:
                  homeFeedShowsHiddenOnly || onHomeReportMarketRequest == null
                      ? null
                      : () => onHomeReportMarketRequest!(r),
              onRestoreToHome:
                  !homeFeedShowsHiddenOnly || onRestoreMarketRequest == null
                      ? null
                      : () => onRestoreMarketRequest!(r),
            ),
          ),
      ],
    );

    return UnifiedRealEstateCard(
      decoration: _homeFeedCardFaceDecoration(
        cs: cs,
        typeAccent: typeAccent,
        purposeAccent: purposeAccent,
        borderHint: borderColor,
        borderStrong: InstantMarketRequestFeed.showsPaidPriorityChrome(r)
            ? const Color(0xFFDFB230)
            : Color.alphaBlend(
                cs.outlineVariant.withValues(alpha: 0.7),
                borderColor,
              ),
        borderWidth:
            InstantMarketRequestFeed.showsPaidPriorityChrome(r) ? 2.2 : 1.15,
        emphasizePaid: InstantMarketRequestFeed.showsPaidPriorityChrome(r),
      ),
      isAr: isAr,
      kind: UnifiedCardKind.request,
      onCardTap: onOpen,
      cardRadius: _kHomeCardRadius,
      fullWidthHeroImage: true,
      heroAspectRatio: _homeListingHeroAspectRatio(context, isRequest: true),
      heroHeight: _homeListingHeroImageHeight(context, isRequest: true),
      topChrome: UnifiedCardTitleChrome(
        isAr: isAr,
        title: headline,
        leading: [
          Builder(
            builder: (_) {
              final spec = _requestPriorityImageBadgeSpec(r, isAr);
              return CardImagePulseBadge(
                label: spec.label,
                color: spec.color,
                icon: spec.icon,
                prominent: spec.prominent,
                pulse: spec.pulse,
              );
            },
          ),
          UnifiedCardKindPill.forKind(
            kind: UnifiedCardKind.request,
            isAr: isAr,
            cs: cs,
          ),
        ],
      ),
      dataColumn: dataColumn,
      imageColumn: imageStack,
      underImage: presenceUnderImage,
      belowMainRow: null,
      footer: requestFooter,
    );
  }
}

// =========================
// Property Grid / Cards
// =========================

class _PropertyGrid extends StatelessWidget {
  final List<Property> items;
  final ScrollController? scrollController;
  final bool primaryScroll;
  final String currentUserId;
  final bool isAr;
  final Color bankColor;
  final bool Function(String id) isFav;
  final Future<void> Function(String id) onToggleFav;
  final void Function(Property p) onOpenDetails;
  final int Function(String propertyId) activeHoldCount;
  final bool Function(String propertyId) isReserved;
  final DateTime? Function(String propertyId) reservedUntil;
  final String? Function(String propertyId) reservedByName;
  final Future<void> Function(Property p) onAddToCart;
  final bool showEditDelete;
  final Future<void> Function(Property p) onEditProperty;
  final Future<void> Function(Property p) onDeleteProperty;
  final String Function(DateTime, bool) timeAgo;

  // ✅ NEW:
  // مرر true فقط للمستخدمين الذين يسمح لهم زر السلة
  // مثل المشترين + المعلنين
  // ومرر false لصاحب الإعلان + جميع المسوقين
  final bool canShowCartButton;

  /// عند الضغط على عداد المشاهدات على الصورة.
  final void Function(BuildContext context, Property p, bool isOwner)?
      onPropertyViewsInteraction;

  /// أزرار صريحة (تفاصيل / رابط الإعلان) — تُستخدم في الرئيسية والمفضلة.
  final bool showListingQuickActions;
  final Future<void> Function(Property p)? onCopyListingWebLink;

  final bool suppressPublicOwnerIdentityOnCards;
  final bool showRegulatoryIdentityOnCards;
  final Future<void> Function(Property p)? onShareListingFromCard;

  final Future<void> Function(Property p)? onHomeHideFromFeed;
  final Future<void> Function(Property p)? onHomeReportListing;

  final bool homeFeedShowsHiddenOnly;
  final Future<void> Function(Property p)? onRestorePropertyToHome;
  final Future<void> Function(Property p)? onWithdrawPropertyReport;

  const _PropertyGrid({
    required this.items,
    this.scrollController,
    this.primaryScroll = false,
    required this.currentUserId,
    required this.isAr,
    required this.bankColor,
    required this.isFav,
    required this.onToggleFav,
    required this.onOpenDetails,
    required this.activeHoldCount,
    required this.isReserved,
    required this.reservedUntil,
    required this.reservedByName,
    required this.onAddToCart,
    required this.showEditDelete,
    required this.onEditProperty,
    required this.onDeleteProperty,
    required this.timeAgo,
    this.canShowCartButton = true,
    this.onPropertyViewsInteraction,
    this.showListingQuickActions = false,
    this.onCopyListingWebLink,
    this.suppressPublicOwnerIdentityOnCards = false,
    this.showRegulatoryIdentityOnCards = false,
    this.onShareListingFromCard,
    this.onHomeHideFromFeed,
    this.onHomeReportListing,
    this.homeFeedShowsHiddenOnly = false,
    this.onRestorePropertyToHome,
    this.onWithdrawPropertyReport,
  });

  int _crossAxisCount(BuildContext context, double w) =>
      _homeListingGridCrossAxisCount(w, context);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final paddingH = w >= 900 ? 18.0 : 12.0;
        // ضيق العرض (ويب أو تطبيق): عمود واحد؛ عرض أوسع: شبكة تتكيّف بعدد الأعمدة.
        final isPhone = w < 600;

        Widget listingCard(Property p) {
          final isOwner = p.ownerId == currentUserId;
          final isGuest = currentUserId == 'guest';
          final showDeal =
              ListingPermissionsHelper.shouldShowHomeListingDealButton(
                    property: p,
                    currentUserId: isGuest ? null : currentUserId,
                    isGuest: isGuest,
                  ) ||
                  ListingPermissionsHelper.shouldShowHomeListingBidButton(
                    property: p,
                    currentUserId: isGuest ? null : currentUserId,
                    isGuest: isGuest,
                  );
          return _RealEstateCard(
            property: p,
            isOwner: isOwner,
            isAr: isAr,
            bankColor: bankColor,
            favorite: !isGuest && isFav(p.id),
            onToggleFav: () => onToggleFav(p.id),
            onOpenDetails: () => onOpenDetails(p),
            activeCartHoldsCount: activeHoldCount(p.id),
            isReserved: isReserved(p.id),
            reservedUntil: reservedUntil(p.id),
            reservedByName: reservedByName(p.id),
            onAddToCart: showDeal ? () => onAddToCart(p) : null,
            currentUserId: currentUserId,
            showEditDelete: showEditDelete && isOwner,
            onEditProperty: () => onEditProperty(p),
            onDeleteProperty: () => onDeleteProperty(p),
            timeAgo: timeAgo,
            canShowCartButton: canShowCartButton,
            onViewsPillTap: onPropertyViewsInteraction == null
                ? null
                : (ctx) => onPropertyViewsInteraction!(ctx, p, isOwner),
            showListingQuickActions: showListingQuickActions,
            onCopyListingWebLink: onCopyListingWebLink,
            suppressPublicOwnerIdentity: suppressPublicOwnerIdentityOnCards,
            showRegulatoryIdentityOnCard:
                showRegulatoryIdentityOnCards && currentUserId != 'guest',
            omitMarketingLicenseEntriesOnCard: true,
            onShareListingFromCard: onShareListingFromCard == null
                ? null
                : () => onShareListingFromCard!(p),
            onHomeHideFromFeed: onHomeHideFromFeed,
            onHomeReportListing: onHomeReportListing,
            homeFeedShowsHiddenOnly: homeFeedShowsHiddenOnly,
            onRestorePropertyToHome: onRestorePropertyToHome,
            onWithdrawPropertyReport: onWithdrawPropertyReport,
            preferStaticPrimaryImage: true,
          );
        }

        if (isPhone) {
          if (primaryScroll) {
            return ListView.separated(
              cacheExtent: kIsWeb ? 360 : 250,
              controller: scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              padding: EdgeInsets.symmetric(horizontal: paddingH, vertical: 12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) => listingCard(items[i]),
            );
          }

          final tiles = <Widget>[];
          for (var i = 0; i < items.length; i++) {
            if (i > 0) tiles.add(const SizedBox(height: 12));
            tiles.add(listingCard(items[i]));
          }
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: paddingH, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: tiles,
            ),
          );
        }

        final cross = _crossAxisCount(context, w);
        const spacing = 12.0;
        final equalH = _homeListingGridEqualCardHeight(
          maxWidth: w,
          crossAxisCount: cross,
          horizontalPadding: paddingH * 2,
          spacing: spacing,
        );

        // بدون GridView بنسبة ارتفاع ثابتة (كانت تُفرغ أسفل البطاقة على الويب)
        final rowCount = (items.length + cross - 1) ~/ cross;
        if (primaryScroll) {
          return ListView.separated(
            cacheExtent: kIsWeb ? 360 : 250,
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            padding: EdgeInsets.symmetric(horizontal: paddingH, vertical: 12),
            itemCount: rowCount,
            separatorBuilder: (_, __) => const SizedBox(height: spacing),
            itemBuilder: (context, row) {
              final start = row * cross;
              return _listingFeedCardsRow(
                cross: cross,
                start: start,
                total: items.length,
                spacing: spacing,
                equalH: equalH,
                cardAt: (i) => listingCard(items[i]),
              );
            },
          );
        }

        final rowChildren = <Widget>[];
        for (var start = 0; start < items.length; start += cross) {
          if (rowChildren.isNotEmpty) {
            rowChildren.add(const SizedBox(height: spacing));
          }
          rowChildren.add(
            _listingFeedCardsRow(
              cross: cross,
              start: start,
              total: items.length,
              spacing: spacing,
              equalH: equalH,
              cardAt: (i) => listingCard(items[i]),
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.symmetric(horizontal: paddingH, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rowChildren,
          ),
        );
      },
    );
  }
}

// =========================
// Real Estate Card
// =========================

Widget _listingCardAmountWidget({
  required BuildContext context,
  required num amount,
  required bool isAr,
  required bool isAuction,
}) {
  final cs = Theme.of(context).colorScheme;
  final theme = Theme.of(context);
  if (amount > 0) {
    return AppMoneyLine(
      amount: amount.toDouble(),
      currencyCode: 'SAR',
      isAr: isAr,
      maxFractionDigits: 0,
      symbolColor: isAuction ? Colors.orange.shade800 : cs.primary,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w900,
        color: isAuction ? Colors.orange.shade800 : cs.onSurface,
        fontFamily: 'Cairo',
        fontSize: 18,
        height: 1.1,
      ),
    );
  }
  return Text(
    isAr ? 'السعر عند الطلب' : 'Price on request',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: cs.onSurfaceVariant,
      fontFamily: 'Cairo',
      fontSize: 13.5,
    ),
  );
}

class _RealEstateCard extends StatelessWidget {
  final Property property;
  final bool isOwner;
  final bool isAr;
  final Color bankColor;
  final bool favorite;
  final VoidCallback onToggleFav;
  final VoidCallback onOpenDetails;

  /// حجوزات سلة نشطة من مستخدمين مختلفين (يُجلب من الخادم).
  final int activeCartHoldsCount;
  final bool isReserved;
  final DateTime? reservedUntil;
  final String? reservedByName;
  final Future<void> Function()? onAddToCart;
  final String currentUserId;
  final bool showEditDelete;
  final VoidCallback? onEditProperty;
  final VoidCallback? onDeleteProperty;
  final String Function(DateTime, bool) timeAgo;

  // ✅ NEW
  final bool canShowCartButton;

  final void Function(BuildContext context)? onViewsPillTap;

  final bool showListingQuickActions;
  final Future<void> Function(Property p)? onCopyListingWebLink;

  /// الرئيسية/المفضلة: إخفاء اسم المعلن الرباعي عن غير المالك.
  final bool suppressPublicOwnerIdentity;

  /// سياق مسوّق (معاينة): إظهار الاسم كاملاً على البطاقة.
  final bool showFullOwnerLegalNameOnCard;

  /// مشاركة من أيقونة على الصورة (لا تُستخدم على الويب إن وُجدت قيود).
  final Future<void> Function()? onShareListingFromCard;

  /// للزوار: إخفاء محلي + بلاغ (لا يُعرض لصاحب الإعلان).
  final Future<void> Function(Property p)? onHomeHideFromFeed;
  final Future<void> Function(Property p)? onHomeReportListing;

  /// وضع شريط «المخفية» في الرئيسية: إظهار + سحب بلاغ معلّق.
  final bool homeFeedShowsHiddenOnly;
  final Future<void> Function(Property p)? onRestorePropertyToHome;
  final Future<void> Function(Property p)? onWithdrawPropertyReport;

  /// «صفحتي» — عرض النصوص كاملة دون ellipsis حيث يلزم.
  final bool relaxTextTruncation;

  /// الرئيسية/المنشور: سطر الوسيط + فال/REGA من لقطة الترخيص. قبل النشر في «صفحتي»: إخفاؤها وإبقاء المعلن (ومع [isOwner] يُعرض جوال المعلن تحت الاسم عند توفره).
  final bool showRegulatoryIdentityOnCard;

  /// الرئيسية: عرض الصورة الأولى فقط بدون تمرير/نقاط؛ يقلل العمل وتسرّع التحميل.
  final bool preferStaticPrimaryImage;

  /// تبويب «صفحتي» — إعلانات المالك: هوية المالك قبل النشر ثم الوسيط والترخيص بعد النشر.
  final bool ownerHubListingCard;

  /// إظهار صفوف الصك الثابتة في بطاقات «طلباتي/إعلاناتي».
  final bool showMyPageCardMetrics;

  /// «صفحتي»: إخفاء أسطر رقم فال / رقم إعلان الهيئة مع الإبقاء على سطر الوسيط.
  final bool omitMarketingLicenseEntriesOnCard;

  /// محتوى داخل البطاقة تحت صف البيانات+الصورة (مراحل التسويق، أزرار واضحة).
  final Widget? cardBelowMainRow;

  const _RealEstateCard({
    required this.property,
    required this.isOwner,
    required this.isAr,
    required this.bankColor,
    required this.favorite,
    required this.onToggleFav,
    required this.onOpenDetails,
    this.activeCartHoldsCount = 0,
    required this.isReserved,
    required this.reservedUntil,
    required this.reservedByName,
    required this.onAddToCart,
    required this.currentUserId,
    required this.timeAgo,
    this.showEditDelete = false,
    this.onEditProperty,
    this.onDeleteProperty,
    this.canShowCartButton = true,
    this.onViewsPillTap,
    this.showListingQuickActions = false,
    this.onCopyListingWebLink,
    this.suppressPublicOwnerIdentity = false,
    this.showFullOwnerLegalNameOnCard = false,
    this.onShareListingFromCard,
    this.onHomeHideFromFeed,
    this.onHomeReportListing,
    this.homeFeedShowsHiddenOnly = false,
    this.onRestorePropertyToHome,
    this.onWithdrawPropertyReport,
    this.relaxTextTruncation = false,
    this.showRegulatoryIdentityOnCard = true,
    this.preferStaticPrimaryImage = false,
    this.ownerHubListingCard = false,
    this.showMyPageCardMetrics = false,
    this.omitMarketingLicenseEntriesOnCard = false,
    this.cardBelowMainRow,
  });

  Future<void> _copyValue(BuildContext context, String value) async {
    final v = value.trim();
    if (v.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: v));
    if (!context.mounted) return;
    AppNotice.offer(context,
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(isAr ? 'تم النسخ' : 'Copied'),
      ),
    );
  }

  Widget _copyInlineIcon(BuildContext context, String value) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: isAr ? 'نسخ' : 'Copy',
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      padding: EdgeInsets.zero,
      iconSize: 18,
      onPressed: () => unawaited(_copyValue(context, value)),
      icon: Icon(Icons.copy_rounded, size: 18, color: cs.primary),
    );
  }

  /// فال + رقم الإعلان + إعلان الهيئة — رقم ونسخ واضحان على الجوال والويب.
  Widget _elegantLicenseCopyGrid(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme cs,
    required List<Map<String, String>> entries,
  }) {
    final shown = entries.take(3).toList(growable: false);
    if (shown.isEmpty) return const SizedBox.shrink();
    final isDark = cs.brightness == Brightness.dark;
    final labelColor = isDark ? cs.onSurfaceVariant : const Color(0xFF1A3A32);
    final valueColor = isDark ? cs.onSurface : const Color(0xFF041D18);

    Widget tile(Map<String, String> e) {
      final label = (e['label'] ?? '').trim();
      final value = (e['value'] ?? '').trim();
      return Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 4, 8),
        decoration: BoxDecoration(
          color: isDark
              ? cs.surfaceContainerHighest.withValues(alpha: 0.7)
              : const Color(0xFFE8F3F0),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                AqarBrandColors.primary.withValues(alpha: isDark ? 0.45 : 0.28),
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: labelColor,
                fontWeight: FontWeight.w900,
                fontFamily: 'Cairo',
                fontSize: 11,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    value,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: valueColor,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      height: 1.15,
                      letterSpacing: 0.15,
                    ),
                  ),
                ),
                _copyInlineIcon(context, value),
              ],
            ),
          ],
        ),
      );
    }

    // عمود واحد دائماً حتى يظهر الرقم كاملاً على الجوال والويب الضيق.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          tile(shown[i]),
        ],
      ],
    );
  }

  static String _fmtReserveHint(DateTime dt) {
    return DateHelper.fmtCivilDateTime(dt.toLocal(), isAr: true);
  }

  static String locationTextFor(Property p, {bool isAr = true}) =>
      PropertyListingDisplay.addressLine(p, isAr: isAr);

  static String ownerNameForCard(
    Property p,
    bool isAr,
    double cardWidth, {
    bool viewingAsPropertyOwner = false,
    bool suppressPublicOwnerIdentity = false,
    bool showFullOwnerLegalNameOnCard = false,
  }) =>
      PropertyListingDisplay.ownerNameForListingCard(
        p,
        isAr,
        cardWidth,
        viewingAsPropertyOwner: viewingAsPropertyOwner,
        suppressPublicOwnerIdentity: suppressPublicOwnerIdentity,
        showFullLegalNameOnCard: showFullOwnerLegalNameOnCard,
      );

  static String? marketerLineFor(Property p, bool isAr) {
    final line = p.marketerEntityPublicLine(isAr);
    final s = (line ?? '').trim();
    if (s.isNotEmpty) return s;
    return null;
  }

  /// تسمية دور الجهة الظاهرة على البطاقة (مسوّق / مكتب / مؤسسة / شركة).
  static String marketerRoleCaption(Property p, bool isAr) {
    return publishedByCaptionFor(p, isAr);
  }

  /// سطر إسناد موحّد يتبعه اسم الناشر الفعلي.
  static String publishedByCaptionFor(Property p, bool isAr) {
    return isAr ? 'أُنشئ الإعلان بواسطة:' : 'Listing created by:';
  }

  static List<Map<String, String>> listingLicenseEntries(
    Property p,
    bool isAr,
  ) {
    final snap = p.marketingLicenseSnapshot ?? const <String, dynamic>{};

    String pick(List<String> keys) {
      for (final key in keys) {
        final value = (snap[key] ?? '').toString().trim();
        if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
      }
      return '';
    }

    final falLicense = pick(const [
      'fal_broker_license_number',
      'fal_license_number',
      'broker_license_number',
      'brokerage_license_number',
    ]);
    final adLicense = pick(const [
      'rega_ad_license_number',
      'ad_license_number',
      'advertisement_license_number',
      'advertising_license_number',
      'license_number',
    ]);
    final listingCode = (p.listingPublicCode ?? '').trim();
    final listingDisplay =
        listingCode.isEmpty ? '' : DisplayIds.tenDigit(listingCode);
    final deedNo = (p.deedNumber ?? '').trim();
    String deedDateStr = '';
    if (p.deedDate != null) {
      deedDateStr = DateHelper.fmtCivilDate(p.deedDate!, isAr: isAr);
    }

    return [
      if (falLicense.isNotEmpty)
        {
          'label': isAr ? 'رخصة فال' : 'FAL',
          'value': falLicense,
        },
      if (listingDisplay.isNotEmpty)
        {
          'label': isAr ? 'رقم الإعلان' : 'Listing no.',
          'value': listingDisplay,
        },
      if (adLicense.isNotEmpty)
        {
          'label': isAr ? 'إعلان الهيئة' : 'REGA ad',
          'value': adLicense,
        },
      if (deedNo.isNotEmpty)
        {
          'label': isAr ? 'رقم الصك' : 'Deed no.',
          'value': deedNo,
        },
      if (deedDateStr.isNotEmpty)
        {
          'label': isAr ? 'تاريخ الصك' : 'Deed date',
          'value': deedDateStr,
        },
    ];
  }

  static List<String> listingLicenseLines(Property p, bool isAr) {
    return listingLicenseEntries(p, isAr)
        .map((e) => '${e['label']}: ${e['value']}')
        .toList(growable: false);
  }

  /// وقت إنشاء الإعلان من المالك، ووقت النشر عند توفره (من جهة التسويق).
  /// يُعرض داخل عمود البيانات بجانب الصورة — ليس تحتها.
  static Widget listingCardCreatedPublishedTimes({
    required BuildContext context,
    required Property property,
    required bool isAr,
    required TextStyle style,
    bool relaxClamp = false,
    String Function(DateTime, bool)? relativeTime,
    bool compactInline = true,
  }) {
    final cs = Theme.of(context).colorScheme;
    final createdAt = property.publishedAt ?? property.createdAt;
    final abs = ListingDateDisplay.formatCardDateTime(
      createdAt,
      isAr: isAr,
    );
    final clock = abs;
    if (compactInline) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            appGlyph(Icons.schedule_rounded),
            size: 14,
            color: cs.primary,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              clock.isNotEmpty
                  ? (isAr
                      ? 'تاريخ ووقت نشر الإعلان: $clock'
                      : 'Published date & time: $clock')
                  : (isAr ? 'تاريخ ووقت نشر الإعلان' : 'Published date & time'),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textDirection: DateHelper.calendarTextDirection(isAr: isAr),
              textAlign: isAr ? TextAlign.right : TextAlign.left,
              style: style.copyWith(
                fontWeight: FontWeight.w800,
                fontFamily: 'Cairo',
                color: clock.isNotEmpty ? cs.onSurface : cs.onSurfaceVariant,
                height: 1.2,
                fontSize: (style.fontSize ?? 12) * 0.95,
              ),
            ),
          ),
        ],
      );
    }
    final isDark = cs.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHighest : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? cs.outlineVariant : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                appGlyph(Icons.schedule_rounded),
                size: 13,
                color: isDark ? cs.primary : AqarBrandColors.primary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  isAr ? 'تاريخ ووقت الإعلان' : 'Listing date and time',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Cairo',
                    color: cs.onSurface,
                    fontSize: (style.fontSize ?? 11) * 0.95,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            clock.isNotEmpty ? clock : (isAr ? '—' : '—'),
            maxLines: 2,
            softWrap: true,
            overflow: TextOverflow.ellipsis,
            textDirection: DateHelper.calendarTextDirection(isAr: isAr),
            textAlign: isAr ? TextAlign.right : TextAlign.left,
            style: style.copyWith(
              fontWeight: FontWeight.w900,
              fontFamily: 'Cairo',
              color: clock.isNotEmpty ? cs.primary : cs.onSurfaceVariant,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }

  static String typeLabel(Property property, bool isAr) {
    final key = property.listingTypeKey.trim().isNotEmpty
        ? property.listingTypeKey
        : property.type.name;
    return PropertyTypeCatalog.label(key, isAr);
  }

  /// تخطيط صورة البطاقة الموحّد (V3): قلب أعلى اليمين، قائمة ⋮ أعلى اليسار، شارة كاميرا أسفل اليمين.
  Widget _imageBlockUnifiedList(
    BuildContext context, {
    required bool canAddToCart,
    required bool canBidFromCard,
  }) {
    final cs = Theme.of(context).colorScheme;
    final allowReport =
        ListingPermissionsHelper.shouldOfferPublicListingReport(property);
    final loggedIn = currentUserId != 'guest';
    final isGuest = currentUserId == 'guest';

    final hasCopy = onCopyListingWebLink != null;
    final hasShare = onShareListingFromCard != null;
    final hasHide =
        !isOwner && !homeFeedShowsHiddenOnly && onHomeHideFromFeed != null;
    final hasReport = !isOwner &&
        !homeFeedShowsHiddenOnly &&
        allowReport &&
        onHomeReportListing != null;
    final hasHiddenFeedActions = homeFeedShowsHiddenOnly &&
        loggedIn &&
        !isOwner &&
        (onRestorePropertyToHome != null || onWithdrawPropertyReport != null);

    final showListingOverflowMenu = hasCopy ||
        hasShare ||
        hasHide ||
        hasReport ||
        hasHiddenFeedActions ||
        onViewsPillTap != null ||
        (isOwner && loggedIn && (hasShare || hasCopy)) ||
        (isGuest && (hasCopy || hasShare));

    final showOwnerOverflow =
        showEditDelete && (onEditProperty != null || onDeleteProperty != null);
    final coverImagePaths = PropertyListingDisplay.propertyCardImagePaths(property);
    final coverHasVideo = (property.videoUrl ?? '').trim().isNotEmpty;
    final coverHasTour = property.showsVirtualTourBadge;
    final coverMediaCount = coverImagePaths.length +
        (coverHasVideo ? 1 : 0) +
        (coverHasTour ? 1 : 0);
    final showFavoriteOnCover = !_listingCompletedDealForFavorites(property);
    final coverSideInset = (property.isAuction ||
            property.needsPhotographerShoot ||
            property.isFeatured == true)
        ? 78.0
        : 10.0;
    Widget coverDivider() => Container(
          width: 1,
          height: 16,
          color: Colors.white.withValues(alpha: 0.24),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        _PropertyImage(
          key: ValueKey<String>('property-media-${property.id}'),
          urls: coverImagePaths,
          coverOverlays: [
            if (property.isAuction)
              Positioned(
                bottom: 8,
                left: isAr ? null : 8,
                right: isAr ? 8 : null,
                child: CardImagePulseBadge(
                  label: isAr ? 'مزايدة' : 'Auction',
                  color: const Color(0xFFEA580C),
                  icon: Icons.gavel_rounded,
                ),
              ),
            if (property.needsPhotographerShoot)
              Positioned(
                bottom: property.isAuction ? 44 : 8,
                left: isAr ? 8 : null,
                right: isAr ? null : 8,
                child: CardImagePulseBadge(
                  label: property.photographerShootBadge(isAr: isAr),
                  color: const Color(0xFF0F766E),
                  icon: Icons.photo_camera_outlined,
                ),
              ),
            if (property.isFeatured == true)
              PositionedDirectional(
                bottom: 8,
                end: 8,
                child: CatalogFeaturedBadge(isAr: isAr),
              ),
            Positioned(
              left: coverSideInset,
              right: coverSideInset,
              bottom: 6,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Material(
                    elevation: 2,
                    color: Colors.black.withValues(alpha: 0.64),
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showFavoriteOnCover)
                          IconButton(
                            tooltip: favorite
                                ? (isAr ? 'إزالة من المفضلة' : 'Remove favorite')
                                : (isAr ? 'إضافة للمفضلة' : 'Add to favorites'),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 32,
                            ),
                            onPressed: onToggleFav,
                            icon: Icon(
                              favorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: favorite
                                  ? const Color(0xFFFF4B5C)
                                  : Colors.white,
                              size: 18,
                            ),
                          ),
                        if (showFavoriteOnCover) coverDivider(),
                        if (coverMediaCount > 0)
                          Tooltip(
                            message: isAr
                                ? 'الوسائط: $coverMediaCount'
                                : 'Media: $coverMediaCount',
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 8,
                                end: 8,
                                top: 7,
                                bottom: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    coverHasVideo
                                        ? Icons.perm_media_outlined
                                        : Icons.photo_outlined,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$coverMediaCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 11,
                                      height: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (coverMediaCount > 0) coverDivider(),
                        Tooltip(
                          message: isAr
                              ? 'عدد المشاهدات: ${property.views}'
                              : 'Views: ${property.views}',
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 8,
                              end: 8,
                              top: 7,
                              bottom: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.visibility_outlined,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${property.views}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    height: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (coverImagePaths.isNotEmpty ||
                            coverHasVideo ||
                            coverHasTour) ...[
                          coverDivider(),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 8,
                              end: 8,
                            ),
                            child: ListingMediaStoryOrbit(
                              hasImage: coverImagePaths.isNotEmpty,
                              hasVideo: coverHasVideo,
                              hasTour: coverHasTour,
                              isAr: isAr,
                              embedInBar: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          fit: BoxFit.cover,
          videoPathOrUrl: property.videoUrl,
          preferVideoCover:
              ListingMediaUrls.propertyPrefersVideoCover(property),
          onImageTap: onOpenDetails,
          isAr: isAr,
          listingIdForWatermark: property.id,
          showListingWatermark: property.photographerMediaPaths.isNotEmpty,
          photographerMediaAttributions: property.photographerMediaAttributions,
          photographerMediaPaths: property.photographerMediaPaths,
          tourPathOrUrl: property.virtualTourUrl,
          onOpenTour: property.showsVirtualTourBadge
              ? () {
                  final tours = <InAppTour>[
                    if (InAppTour.fromGuidance(property.listingGuidance)
                        case final tour? when tour.isNotEmpty)
                      tour,
                    ...property.photographerTours,
                  ];
                  if (tours.isNotEmpty) {
                    unawaited(
                      openInAppTourViewer(
                        context: context,
                        tour: tours.first,
                        isAr: isAr,
                        photographerCreditForMedia:
                            property.photographerAttributionForMedia,
                      ),
                    );
                    return;
                  }
                  final tourUrl = (property.virtualTourUrl ?? '').trim();
                  if (ListingMediaUrls.looksLikePlayableTourUrl(tourUrl)) {
                    unawaited(
                      launchUrl(
                        Uri.parse(tourUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    );
                  }
                }
              : null,
        ),
        if (showOwnerOverflow)
          PositionedDirectional(
            top: 8,
            end: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.45),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                useRootNavigator: true,
                requestFocus: false,
                position: PopupMenuPosition.under,
                popUpAnimationStyle: const AnimationStyle(
                  duration: Duration(milliseconds: 180),
                  reverseDuration: Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
                constraints: const BoxConstraints(
                  minWidth: 240,
                  maxWidth: 320,
                ),
                iconSize: 20,
                icon:
                    const Icon(Icons.more_vert, color: Colors.white, size: 20),
                color: cs.surface,
                elevation: 8,
                onSelected: (v) {
                  if (v == 'edit') onEditProperty?.call();
                  if (v == 'delete') onDeleteProperty?.call();
                  if (v == 'copy') unawaited(onCopyListingWebLink!(property));
                  if (v == 'share') unawaited(onShareListingFromCard!());
                  if (v == 'views' && onViewsPillTap != null) {
                    onViewsPillTap!(context);
                  }
                },
                itemBuilder: (ctx) => [
                  if (onEditProperty != null)
                    PopupMenuItem(
                      height: 48,
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit, size: 20, color: cs.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr ? 'تعديل' : 'Edit',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (onDeleteProperty != null)
                    PopupMenuItem(
                      height: 48,
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete, size: 20, color: cs.error),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr ? 'حذف' : 'Delete',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: cs.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (hasCopy)
                    PopupMenuItem(
                      height: 48,
                      value: 'copy',
                      child: Row(
                        children: [
                          Icon(Icons.link, size: 20, color: cs.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr ? 'نسخ الرابط' : 'Copy link',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (hasShare)
                    PopupMenuItem(
                      height: 48,
                      value: 'share',
                      child: Row(
                        children: [
                          Icon(Icons.share_outlined,
                              size: 20, color: cs.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr ? 'مشاركة' : 'Share',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (onViewsPillTap != null)
                    PopupMenuItem(
                      height: 48,
                      value: 'views',
                      child: Row(
                        children: [
                          Icon(Icons.remove_red_eye_outlined,
                              size: 20, color: cs.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isAr ? 'المشاهدات' : 'Views',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          )
        else if (showListingOverflowMenu)
          PositionedDirectional(
            top: 8,
            end: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.45),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: ListingPublicActionsMenuButton(
                property: property,
                colorScheme: cs,
                homeFeedShowsHiddenOnly: homeFeedShowsHiddenOnly,
                onCopyLink:
                    hasCopy ? () => onCopyListingWebLink!(property) : null,
                onShare: hasShare ? () => onShareListingFromCard!() : null,
                onShowViews: onViewsPillTap == null
                    ? null
                    : () async => onViewsPillTap!(context),
                onToggleFavorite: () async {
                  onToggleFav();
                },
                onHideFromHome:
                    hasHide ? () => onHomeHideFromFeed!(property) : null,
                onReport:
                    hasReport ? () => onHomeReportListing!(property) : null,
                onRestoreToHome:
                    homeFeedShowsHiddenOnly && onRestorePropertyToHome != null
                        ? () => onRestorePropertyToHome!(property)
                        : null,
                onWithdrawReport:
                    homeFeedShowsHiddenOnly && onWithdrawPropertyReport != null
                        ? () => onWithdrawPropertyReport!(property)
                        : null,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _ownerHubPrePublishIdentitySlice(
    BuildContext context,
    ThemeData theme,
    ColorScheme cs,
    double layoutWidth,
  ) {
    final ownerDisp = ownerNameForCard(
      property,
      isAr,
      layoutWidth,
      viewingAsPropertyOwner: true,
      suppressPublicOwnerIdentity: false,
      showFullOwnerLegalNameOnCard: true,
    );
    final ph = (property.ownerPhone ?? '').trim();
    return [
      const SizedBox(height: 4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Icon(Icons.person_outline, size: 20, color: bankColor),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isAr ? 'منشئ الطلب' : 'Request creator',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ownerDisp,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      if (ph.isNotEmpty) ...[
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isAr ? 'جوال منشئ الطلب' : "Creator's mobile",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ph,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              _copyInlineIcon(context, ph),
            ],
          ),
        ),
      ],
    ];
  }

  /// شارة «منشور بواسطة المسوّق» + «متصل الآن» في الرئيسية فقط.
  bool _showHomePublishedByMarketerBadge(bool ownerHubListingCard) {
    if (ownerHubListingCard) return false;
    final pubBy = (property.publishedByMarketerId ?? '').trim();
    if (pubBy.isEmpty) return false;
    if (pubBy == currentUserId.trim()) return false;
    final st = property.effectiveWorkflowStage;
    return st == ListingWorkflowStage.published ||
        st == ListingWorkflowStage.reserved;
  }

  Widget _propertyCardMetricRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    String? copyValue,
  }) {
    final cs = Theme.of(context).colorScheme;
    final text = value.trim().isEmpty ? '—' : value.trim();
    final copy = (copyValue ?? '').trim();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: cs.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$label: $text',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cs.onSurface,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          if (copy.isNotEmpty)
            _copyInlineIcon(context, copy)
          else
            const SizedBox(width: 32, height: 32),
        ],
      ),
    );
  }

  Widget _unifiedListCard(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme cs,
    required String
        locationText, // ignored — hierarchy via PropertyListingDisplay

    required String? marketerLine,
    required String advertiserName,
    required double baseAmount,
    required Color purposeAccent,
    required Color typeAccent,
    required bool canAddToCart,
    required bool canBidFromCard,
    bool relaxText = false,
    String? ownerPhoneWhenBrokerHidden,
    String peerPresenceId = '',
    required double layoutWidth,
    bool ownerHubListingCard = false,
    bool showMyPageCardMetrics = false,
    Widget? belowMainRow,
    bool omitMarketingLicenseEntries = false,
  }) {
    final borderHint = theme.brightness == Brightness.light
        ? Colors.black.withValues(alpha: 0.15)
        : Colors.white.withValues(alpha: 0.15);
    final listingBorder = Color.lerp(
          PropertyListingDisplay.accentColor(property),
          typeAccent,
          0.28,
        ) ??
        typeAccent;

    final br = property.bedrooms;
    final roomsText = br != null && br > 0 ? (isAr ? '$br غرف' : '$br br') : '';
    final areaVal = property.area;
    final areaText = areaVal > 0
        ? (isAr
            ? '${AppMoney.formatNumber(areaVal, isAr: isAr, maxFractionDigits: 0)} م²'
            : '${AppMoney.formatNumber(areaVal, isAr: isAr, maxFractionDigits: 0)} m²')
        : '';
    final licenseEntries = listingLicenseEntries(property, isAr);
    final deedNo = (property.deedNumber ?? '').trim();
    final deedDate = property.deedDate == null
        ? ''
        : DateHelper.fmtCivilDate(property.deedDate!, isAr: isAr);
    final ownerPrePublish =
        ownerHubListingCard && isOwner && marketerLine == null;
    // عند وجود جهة تسويق لا نكرّر نفس الاسم تحت «منشئ الإعلان».
    final hideAdvertiserRow = ownerPrePublish ||
        (marketerLine != null && marketerLine.trim().isNotEmpty) ||
        (ownerHubListingCard &&
            isOwner &&
            marketerLine != null &&
            marketerLine.trim().isNotEmpty);

    final compactHome =
        !ownerHubListingCard && layoutWidth > 0 && layoutWidth < 420;
    final gapSm = compactHome ? 2.0 : 4.0;
    // لا نخفي الرخص/الصك على الشاشات الضيقة — نفس بيانات الويب.
    final hideLicenses = omitMarketingLicenseEntries;
    final regionRaw = (property.region ?? '').trim();
    final governorateRaw = (property.province ?? '').trim();
    final regionText = LocaleContent.forUi(regionRaw, isAr: isAr);
    final cityRaw = PropertyListingDisplay.cityLine(property);
    final cityText =
        cityRaw == '-' ? '' : LocaleContent.forUi(cityRaw, isAr: isAr);
    final districtText = LocaleContent.forUi(
      (property.location ?? '').trim(),
      isAr: isAr,
    );
    final locationCopy = PropertyListingDisplay.addressLine(
      property,
      isAr: isAr,
      separator: isAr ? '، ' : ', ',
    );
    final extraChips = PropertyListingDisplay.diversifySpecChips(
      property,
      isAr,
      max: 2,
    );

    final dataColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (property.isAuction) ...[
          Text(
            isAr ? 'مزايدة علنية' : 'Open auction',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 12,
              color: Colors.orange.shade800,
            ),
          ),
          const SizedBox(height: 2),
        ],
        SizedBox(
          width: double.infinity,
          child: UnifiedCardSpecRow(
            bankColor: bankColor,
            areaText: areaText,
            roomsText: roomsText,
            regionText: regionText,
            governorateText: LocaleContent.forUi(governorateRaw, isAr: isAr),
            cityText: cityText,
            districtText: districtText,
            extraChips: extraChips,
            onCopyLocation: locationCopy.isEmpty
                ? null
                : () => unawaited(_copyValue(context, locationCopy)),
          ),
        ),
        if (marketerLine != null && marketerLine.trim().isNotEmpty) ...[
          SizedBox(height: gapSm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (property.marketerBrandImagePublicUrl != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CachedNetworkImage(
                          imageUrl: property.marketerBrandImagePublicUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => Icon(
                            Icons.business_outlined,
                            size: 14,
                            color: bankColor,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6, top: 1),
                    child: Icon(
                      Icons.apartment_outlined,
                      size: 16,
                      color: bankColor,
                    ),
                  ),
                Expanded(
                  child: Text(
                    '${publishedByCaptionFor(property, isAr)} ${marketerLine.trim()}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      color: CatalogReadableInk.title(cs),
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      height: 1.25,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
                if (PropertyListingDisplay.showMarketerVerifiedBadge(
                  property,
                ))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Icon(
                      appGlyph(Icons.verified_rounded),
                      size: 17,
                      color: const Color(0xFF10B981),
                    ),
                  ),
              ],
            ),
          ),
          if (!hideLicenses && licenseEntries.isNotEmpty) ...[
            const SizedBox(height: 4),
            _elegantLicenseCopyGrid(
              context,
              theme: theme,
              cs: cs,
              entries: licenseEntries,
            ),
          ],
        ] else if (!hideLicenses && licenseEntries.isNotEmpty) ...[
          const SizedBox(height: 4),
          _elegantLicenseCopyGrid(
            context,
            theme: theme,
            cs: cs,
            entries: licenseEntries,
          ),
        ] else if (ownerPrePublish) ...[
          ..._ownerHubPrePublishIdentitySlice(context, theme, cs, layoutWidth),
        ],
        if ((ownerHubListingCard || property.canShowAdvertiserName) &&
            property.orgListingSnapshot != null &&
            property.orgListingSnapshot!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Builder(
            builder: (ctx) {
              final o = property.orgListingSnapshot!;
              final id = (o['id'] ?? o['org_unit_id'] ?? '').toString().trim();
              final nameAr = (o['display_name_ar'] ?? '').toString().trim();
              final nameEn = (o['display_name_en'] ?? '').toString().trim();
              final name = isAr
                  ? (nameAr.isNotEmpty ? nameAr : nameEn)
                  : (nameEn.isNotEmpty ? nameEn : nameAr);
              final fal = (o['fal_public_code'] ?? '').toString().trim();
              final mc = int.tryParse('${o['member_count']}') ?? 0;
              if (name.isEmpty && fal.isEmpty) {
                return const SizedBox.shrink();
              }
              final t = AppLocalizations.of(ctx);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(Icons.apartment_outlined,
                          size: 16, color: cs.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: InkWell(
                          onTap: id.isEmpty
                              ? null
                              : () {
                                  Navigator.push(
                                    ctx,
                                    MaterialPageRoute<void>(
                                      builder: (_) => OrganizationProfileScreen(
                                        orgId: id,
                                        lang: isAr ? 'ar' : 'en',
                                      ),
                                    ),
                                  );
                                },
                          child: Text(
                            '${t?.orgListingOrgTap ?? 'Org'}: ${name.isEmpty ? '—' : name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      ),
                      if (mc > 0) ...[
                        Icon(Icons.people_outline, size: 14, color: cs.outline),
                        const SizedBox(width: 2),
                        Text(
                          '$mc',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ],
                  ),
                  if (!omitMarketingLicenseEntries && fal.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    OrgLicenseBadge(code: fal, compact: true),
                  ],
                ],
              );
            },
          ),
        ],
        if (!hideAdvertiserRow && advertiserName.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '${publishedByCaptionFor(property, isAr)} $advertiserName',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: cs.onSurface,
              fontSize: 12.5,
              height: 1.25,
              fontFamily: 'Cairo',
            ),
          ),
        ],
        const SizedBox(height: 2),
        Builder(
          builder: (ctx) {
            final raw = (property.listingPublicCode ?? '').trim();
            final amountWidget = _listingCardAmountWidget(
              context: ctx,
              amount: baseAmount,
              isAr: isAr,
              isAuction: property.isAuction,
            );
            if (raw.isEmpty) {
              if (ownerHubListingCard) return const SizedBox.shrink();
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: amountWidget,
              );
            }
            final code = DisplayIds.tenDigit(raw);
            if (ownerHubListingCard) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      isAr ? 'رقم الإعلان: $code' : 'Listing no.: $code',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
                        fontFamily: 'Cairo',
                        fontSize: 12,
                      ),
                    ),
                  ),
                  _copyInlineIcon(ctx, code),
                ],
              );
            }
            if (layoutWidth >= 460) {
              return Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isAr ? 'رقم الإعلان: $code' : 'Listing no.: $code',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                              fontFamily: 'Cairo',
                              fontSize: 12,
                            ),
                          ),
                        ),
                        _copyInlineIcon(ctx, code),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: amountWidget,
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isAr ? 'رقم الإعلان: $code' : 'Listing no.: $code',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: cs.primary,
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 3),
                      amountWidget,
                    ],
                  ),
                ),
                _copyInlineIcon(ctx, code),
              ],
            );
          },
        ),
        if (ownerHubListingCard) ...[
          const SizedBox(height: 4),
          _propertyCardMetricRow(
            context,
            icon: Icons.description_outlined,
            label: isAr ? 'رقم الصك' : 'Deed no.',
            value:
                deedNo.isEmpty ? (isAr ? 'غير مُدخل' : 'Not provided') : deedNo,
            copyValue: deedNo,
          ),
          _propertyCardMetricRow(
            context,
            icon: Icons.event_available_outlined,
            label: isAr ? 'تاريخ الصك' : 'Deed date',
            value: deedDate.isEmpty
                ? (isAr ? 'غير مُدخل' : 'Not provided')
                : deedDate,
          ),
          const SizedBox(height: 2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _listingCardAmountWidget(
              context: context,
              amount: baseAmount,
              isAr: isAr,
              isAuction: property.isAuction,
            ),
          ),
        ],
        const SizedBox(height: 2),
        listingCardCreatedPublishedTimes(
          context: context,
          property: property,
          isAr: isAr,
          relaxClamp: relaxText,
          relativeTime: timeAgo,
          compactInline: true,
          style: (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
            color: cs.onSurfaceVariant,
            height: 1.15,
          ),
        ),
      ],
    );

    Widget? listingPresenceUnderImage() {
      final publishedBy = (property.publishedByMarketerId ?? '').trim();
      final ownerUid = property.ownerId.trim();
      final selfUid = currentUserId.trim();
      var id = '';
      if (publishedBy.isNotEmpty && publishedBy != selfUid) {
        id = publishedBy;
      } else if (!isOwner &&
          ownerUid.isNotEmpty &&
          ownerUid != selfUid &&
          publishedBy.isEmpty) {
        id = ownerUid;
      }
      if (id.isEmpty) return null;
      if (!isOwner && !property.publisherPublishPresence) {
        return null;
      }
      return UserPresenceStrip(
        userId: id,
        isAr: isAr,
        compact: true,
        photoOverlay: false,
        showInfoButton: false,
        surface: PresenceDisplaySurface.listingCards,
        fallbackTimestamp: property.publishedAt ?? property.createdAt,
      );
    }

    final Widget? dateBelow = belowMainRow;

    Widget? slotA;
    Widget? slotB;

    if (canAddToCart || canBidFromCard) {
      slotA = ElevatedButton.icon(
        onPressed: canAddToCart
            ? () async => onAddToCart?.call()
            : (currentUserId == 'guest'
                ? () async => onAddToCart?.call()
                : onOpenDetails),
        icon: canAddToCart
            ? const DealClaspIcon(size: 20, color: Colors.white)
            : const Icon(Icons.gavel_outlined),
        label: Text(
          canAddToCart
              ? (isAr ? 'إتمام الصفقة' : 'Complete deal')
              : (isAr ? 'المزايدة' : 'Place bid'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor:
              canAddToCart ? const Color(0xFF0B4D3E) : Colors.orange.shade800,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          elevation: 2,
          shadowColor: const Color(0xFF0B4D3E).withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        ),
      );
      final dealBtn = slotA;
      if (canAddToCart && activeCartHoldsCount > 0) {
        slotA = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dealBtn,
            const SizedBox(height: 4),
            Text(
              isAr
                  ? 'طلبات الإتمام: ${DateHelper.ltrIsolate('$activeCartHoldsCount/${DealInventoryPolicy.maxApplicantsPerCard}')}'
                  : 'Complete-deal requests: ${DateHelper.ltrIsolate('$activeCartHoldsCount/${DealInventoryPolicy.maxApplicantsPerCard}')}',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        );
      }
    } else if (showListingQuickActions) {
      slotA = OutlinedButton.icon(
        onPressed: onOpenDetails,
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(
          isAr ? 'تفاصيل العقار' : 'Property details',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        ),
      );
    }

    Widget? footer;
    final slotAF = slotA;
    final slotBF = slotB;
    if (slotAF != null || slotBF != null) {
      footer = Row(
        children: [
          if (slotAF != null) Expanded(child: slotAF),
          if (slotAF != null && slotBF != null) const SizedBox(width: 8),
          if (slotBF != null) Expanded(child: slotBF),
        ],
      );
    }

    return UnifiedRealEstateCard(
      decoration: _homeFeedCardFaceDecoration(
        cs: cs,
        typeAccent: typeAccent,
        purposeAccent: purposeAccent,
        borderHint: borderHint,
        borderStrong: property.isAuction
            ? listingBorder
            : Color.alphaBlend(
                cs.outlineVariant.withValues(alpha: 0.75),
                borderHint,
              ),
        borderWidth: property.isAuction ? 1.55 : 1.15,
        emphasizePaid: property.isAuction,
      ),
      isAr: isAr,
      kind: UnifiedCardKind.ad,
      onCardTap: onOpenDetails,
      onCardDoubleTap: onToggleFav,
      cardRadius: _kHomeCardRadius,
      compactContent: ownerHubListingCard || showMyPageCardMetrics,
      fullWidthHeroImage: true,
      heroAspectRatio: _homeListingHeroAspectRatio(context),
      heroHeight: _homeListingHeroImageHeight(context),
      topChrome: UnifiedCardTitleChrome(
        isAr: isAr,
        title: PropertyListingDisplay.compactListingTitle(property, isAr),
        leading: [
          UnifiedCardKindPill.forKind(
            kind: UnifiedCardKind.ad,
            isAr: isAr,
            cs: Theme.of(context).colorScheme,
          ),
        ],
      ),
      dataColumn: dataColumn,
      imageColumn: _imageBlockUnifiedList(
        context,
        canAddToCart: canAddToCart,
        canBidFromCard: canBidFromCard,
      ),
      underImage: listingPresenceUnderImage(),
      belowMainRow: dateBelow,
      footer: footer,
    );
  }

  @override
  Widget build(BuildContext context) {
    try {
      return _buildSafe(context);
    } catch (e, st) {
      assert(() {
        // ignore: avoid_print
        print('[DBG][HOME][LISTING_CARD] build failed: $e\n$st');
        return true;
      }());
      final cs = Theme.of(context).colorScheme;
      return Material(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(_kHomeCardRadius),
        child: InkWell(
          onTap: onOpenDetails,
          borderRadius: BorderRadius.circular(_kHomeCardRadius),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              property.title.trim().isEmpty
                  ? (isAr ? 'إعلان عقاري' : 'Listing')
                  : property.title.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
          ),
        ),
      );
    }
  }

  Widget _buildSafe(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final locationText = locationTextFor(property, isAr: isAr);
    final marketerLineResolved = marketerLineFor(property, isAr);
    final ownerPhoneWhenBrokerHidden =
        (!showRegulatoryIdentityOnCard && isOwner)
            ? (property.ownerPhone ?? '').trim()
            : '';
    final purposeAccent = PropertyListingDisplay.accentColor(property);
    final typeKey = property.listingTypeKey.trim().isNotEmpty
        ? property.listingTypeKey
        : property.type.name;
    final typeAccent = PropertyTypeCatalog.accentFor(typeKey);

    final isGuest = currentUserId == 'guest';
    final canAddToCart =
        ListingPermissionsHelper.shouldShowHomeListingDealButton(
              property: property,
              currentUserId: isGuest ? null : currentUserId,
              isGuest: isGuest,
            ) &&
            onAddToCart != null;
    final canBidFromCard =
        ListingPermissionsHelper.shouldShowHomeListingBidButton(
              property: property,
              currentUserId: isGuest ? null : currentUserId,
              isGuest: isGuest,
            ) &&
            (ListingPermissionsHelper.canOpenBidFromHomeCard(
                  property: property,
                  currentUserId: isGuest ? null : currentUserId,
                  isGuest: isGuest,
                ) ||
                onAddToCart != null);

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final advertiserName = ownerNameForCard(
          property,
          isAr,
          w,
          viewingAsPropertyOwner: isOwner,
          suppressPublicOwnerIdentity: suppressPublicOwnerIdentity,
          showFullOwnerLegalNameOnCard: showFullOwnerLegalNameOnCard,
        );
        final publishedBy = (property.publishedByMarketerId ?? '').trim();
        final ownerUid = property.ownerId.trim();
        final selfUid = isGuest ? '' : currentUserId.trim();
        String peerPresenceId = '';
        final allowPublicPresence =
            isOwner || property.publisherPublishPresence;
        if (allowPublicPresence) {
          if (publishedBy.isNotEmpty && publishedBy != selfUid) {
            peerPresenceId = publishedBy;
          } else if (!isOwner &&
              ownerUid.isNotEmpty &&
              ownerUid != selfUid &&
              publishedBy.isEmpty) {
            peerPresenceId = ownerUid;
          }
        }
        final rawBase = property.isAuction
            ? (property.currentBid ?? property.price).toDouble()
            : property.displayTotalPrice;
        final baseAmount = rawBase;
        return _unifiedListCard(
          context,
          theme: theme,
          cs: cs,
          locationText: locationText,
          marketerLine: marketerLineResolved,
          advertiserName: advertiserName,
          baseAmount: baseAmount,
          purposeAccent: purposeAccent,
          typeAccent: typeAccent,
          canAddToCart: canAddToCart,
          canBidFromCard: canBidFromCard,
          relaxText: relaxTextTruncation,
          ownerPhoneWhenBrokerHidden: ownerPhoneWhenBrokerHidden.isEmpty
              ? null
              : ownerPhoneWhenBrokerHidden,
          peerPresenceId: peerPresenceId,
          layoutWidth: w,
          ownerHubListingCard: ownerHubListingCard,
          showMyPageCardMetrics: showMyPageCardMetrics,
          belowMainRow: cardBelowMainRow,
          omitMarketingLicenseEntries: omitMarketingLicenseEntriesOnCard,
        );
      },
    );
  }
}

/// شارة على بطاقة الرئيسية: إعلان نُشر عبر مسوّق عقاري (للزوار والمالك).
class _PublishedByMarketerChip extends StatelessWidget {
  const _PublishedByMarketerChip({required this.isAr});
  final bool isAr;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 390;
    final label = narrow
        ? (isAr ? 'مسوّق معتمد' : 'Licensed marketer')
        : (isAr ? 'منشور بواسطة المسوّق' : 'Published by marketer');
    return Material(
      color: Colors.transparent,
      elevation: 4,
      borderRadius: BorderRadius.circular(999),
      shadowColor: Colors.black.withValues(alpha: 0.18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF0F766E),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.88),
            width: 1.1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.campaign_outlined, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _wrapMinePublishedListingCard({
  required Widget card,
  required Property property,
  required String currentUserId,
  required bool isAr,
}) {
  return card;
}

class _HeartTapScale extends StatefulWidget {
  const _HeartTapScale({required this.child});

  final Widget child;

  @override
  State<_HeartTapScale> createState() => _HeartTapScaleState();
}

class _HeartTapScaleState extends State<_HeartTapScale> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => setState(() => _scale = 0.9),
      onPointerUp: (_) => setState(() => _scale = 1.0),
      onPointerCancel: (_) => setState(() => _scale = 1.0),
      child: Transform.scale(
        scale: _scale,
        alignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

class _PropertyImage extends StatelessWidget {
  final List<String> urls;
  final BoxFit fit;
  final String? videoPathOrUrl;
  final String? tourPathOrUrl;
  final VoidCallback? onOpenTour;
  final VoidCallback? onImageTap;
  final bool isAr;

  final String? listingIdForWatermark;
  final bool showListingWatermark;
  final Map<String, String> photographerMediaAttributions;
  final List<String> photographerMediaPaths;

  /// عند true مع فيديو: يبدأ المعرض بشريحة الفيديو.
  final bool preferVideoCover;
  final List<Widget> coverOverlays;

  const _PropertyImage({
    super.key,
    required this.urls,
    this.fit = BoxFit.cover,
    this.videoPathOrUrl,
    this.tourPathOrUrl,
    this.onOpenTour,
    this.onImageTap,
    this.isAr = true,
    this.listingIdForWatermark,
    this.showListingWatermark = false,
    this.photographerMediaAttributions = const {},
    this.photographerMediaPaths = const [],
    this.preferVideoCover = false,
    this.coverOverlays = const [],
  });

  static const String _imagesBucket = 'property-images';
  static const String _videosBucket = 'property-videos';

  bool _isUrl(String s) => s.startsWith('http://') || s.startsWith('https://');

  String _normalizeImagePublicUrl(String value) {
    final v = value.trim();
    if (v.isEmpty) return v;

    if (_isUrl(v)) return v;

    return Supabase.instance.client.storage.from(_imagesBucket).getPublicUrl(v);
  }

  String _normalizeVideoPlayableUrl(String value) {
    final v = value.trim();
    if (v.isEmpty) return v;
    if (_isUrl(v)) return v;
    return Supabase.instance.client.storage.from(_videosBucket).getPublicUrl(v);
  }

  String _wmTrace(String? id) {
    final s = (id ?? '').trim();
    if (s.length <= 8) return s;
    return s.substring(s.length - 8);
  }

  Widget? _photographerWatermark(String source) {
    if (!showListingWatermark) return null;
    final sourcePath = Uri.tryParse(source.trim())?.path ?? source.trim();
    for (final rawPath in photographerMediaPaths) {
      final mediaPath = Uri.tryParse(rawPath)?.path ?? rawPath;
      if (sourcePath != mediaPath && !sourcePath.endsWith('/$mediaPath')) {
        continue;
      }
      final attribution = photographerMediaAttributions[rawPath]?.trim() ?? '';
      if (attribution.isEmpty) return null;
      return ListingWatermarkOverlay(
        traceId: _wmTrace(listingIdForWatermark),
        isAr: isAr,
        headline:
            isAr ? 'حقوق الصورة: $attribution' : 'Photo credit: $attribution',
      );
    }
    return null;
  }

  Widget _withWatermark(Widget child, {required String source}) {
    final watermark = _photographerWatermark(source);
    if (watermark == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        watermark,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget placeholder() => ColoredBox(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
          child: const BrandingLogoImage(
            fillFrame: true,
            filterQuality: FilterQuality.high,
            errorIcon: Icons.image_not_supported_outlined,
          ),
        );

    final vid = (videoPathOrUrl ?? '').trim();
    final cleanUrls =
        urls.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final normalized = cleanUrls
        .map(_normalizeImagePublicUrl)
        .where((s) => s.isNotEmpty)
        .toList();
    final videoUrl = vid.isEmpty ? null : _normalizeVideoPlayableUrl(vid);
    final rawTour = (tourPathOrUrl ?? '').trim();
    final tourUrl =
        ListingMediaUrls.looksLikePlayableTourUrl(rawTour) ? rawTour : null;

    return ListingMediaGallery(
      key: ValueKey<String>(
        'listing-media-gallery-${listingIdForWatermark ?? ''}',
      ),
      imageUrls: normalized,
      videoUrl: videoUrl,
      tourUrl: tourUrl,
      fillAvailableHeight: true,
      preferVideoFirst: preferVideoCover || normalized.isEmpty,
      mediaOwnerKey: listingIdForWatermark,
      isAr: isAr,
      aspectRatio: 2.2,
      maxHeight: 164,
      borderRadius: 0,
      fit: fit,
      emptyChild: placeholder(),
      onOpenVideo: videoUrl == null
          ? null
          : () => unawaited(
                PropertyVideoSheet.open(
                  context,
                  isAr: isAr,
                  title: isAr ? 'فيديو العقار' : 'Property video',
                  videoUrl: videoUrl,
                ),
              ),
      onOpenTour: onOpenTour ??
          (tourUrl == null
              ? null
              : () => unawaited(
                    launchUrl(
                      Uri.parse(tourUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                  )),
      onOpenImage: onImageTap,
      coverOverlays: coverOverlays,
      watermarkBuilder: (context, index) => index < cleanUrls.length
          ? _photographerWatermark(cleanUrls[index])
          : null,
    );
  }
}

/// Swipeable gallery + dot indicators for listing cards (home / favorites).
class _ListingImagePager extends StatefulWidget {
  const _ListingImagePager({
    required this.urls,
    required this.buildOne,
    this.watermarkForUrl,
  });

  final List<String> urls;
  final Widget Function(String url) buildOne;
  final Widget? Function(String url)? watermarkForUrl;

  @override
  State<_ListingImagePager> createState() => _ListingImagePagerState();
}

class _ListingImagePagerState extends State<_ListingImagePager> {
  late final PageController _pc;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pc = PageController();
  }

  @override
  void didUpdateWidget(covariant _ListingImagePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    var changed = oldWidget.urls.length != widget.urls.length;
    for (var i = 0; !changed && i < widget.urls.length; i++) {
      changed = oldWidget.urls[i] != widget.urls[i];
    }
    if (!changed) return;
    _page = 0;
    if (_pc.hasClients) _pc.jumpToPage(0);
  }

  void _go(int delta) {
    final next = (_page + delta).clamp(0, widget.urls.length - 1);
    _pc.animateToPage(
      next,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.urls.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _pc,
          itemCount: n,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => widget.buildOne(widget.urls[i]),
        ),
        if (n > 1) ...[
          Positioned(
            left: 4,
            top: 0,
            bottom: 0,
            child: Center(
              child: IconButton(
                onPressed: () => _go(-1),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(4),
                ),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ),
          ),
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: Center(
              child: IconButton(
                onPressed: () => _go(1),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(4),
                ),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ),
        ],
        if (widget.watermarkForUrl != null)
          widget.watermarkForUrl!(widget.urls[_page]) ??
              const SizedBox.shrink(),
        if (n > 1)
          PositionedDirectional(
            bottom: 8,
            start: 0,
            end: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(n, (i) {
                final on = i == _page;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: on ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: on
                          ? Colors.white.withValues(alpha: 0.95)
                          : Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color? background;
  final Color? foreground;

  const _Pill({
    required this.text,
    required this.icon,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final bg = background ?? cs.surface.withValues(alpha: 0.92);
    final fg = foreground ?? cs.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      constraints: const BoxConstraints(minHeight: 28),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w900,
                fontSize: 12,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// وسام صغير في زاوية الصورة — أخف من الشريط العريض.
class _CornerBadge extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color background;
  final Color foreground;

  const _CornerBadge({
    required this.text,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w900,
                fontSize: 11,
                height: 1.05,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================
// Search Field (Text + city filter)
// =========================

class _SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final bool isAr;
  final String nearbyValue;
  final ValueChanged<String> onNearbyChanged;
  final List<String> cityOptions;
  final String Function(String) cityLabel;
  final String Function() nearbyChipText;

  const _SearchField({
    required this.hint,
    required this.onChanged,
    required this.isAr,
    required this.nearbyValue,
    required this.onNearbyChanged,
    required this.cityOptions,
    required this.cityLabel,
    required this.nearbyChipText,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = MediaQuery.of(context).size.width;
    final isSmall = w < 600;

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border:
            Border.all(color: const Color(0xFF0F766E).withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.near_me_outlined,
            size: 16,
            color: Color(0xFF0F766E),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              nearbyChipText(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
                fontSize: isSmall ? 12 : 13,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );

    final dd = DropdownButtonHideUnderline(
      child: Container(
        height: isSmall ? 48 : 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: DropdownButton<String>(
          value: cityOptions.contains(nearbyValue) ? nearbyValue : '',
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down, color: cs.onSurfaceVariant),
          style: TextStyle(
            fontSize: isSmall ? 14 : 15,
            fontWeight: FontWeight.w900,
            color: cs.onSurface,
          ),
          items: cityOptions
              .map(
                (v) => DropdownMenuItem<String>(
                  value: v,
                  child: Text(
                    cityLabel(v),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v == null) return;
            onNearbyChanged(v);
          },
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                blurRadius: 14,
                offset: const Offset(0, 8),
                color: cs.shadow.withValues(alpha: 0.05),
              ),
            ],
          ),
          child: AqarTextField(
            onChanged: onChanged,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: isSmall ? 14 : 16,
            ),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                fontSize: isSmall ? 13 : 15,
              ),
              prefixIcon: Icon(
                Icons.search,
                color: cs.onSurfaceVariant,
                size: isSmall ? 20 : 24,
              ),
              suffixIcon: Icon(
                Icons.travel_explore_outlined,
                color: const Color(0xFF0F766E).withValues(alpha: 0.80),
                size: isSmall ? 20 : 22,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: cs.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFF0F766E),
                  width: 1.6,
                ),
              ),
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.35),
              contentPadding: isSmall
                  ? const EdgeInsets.symmetric(vertical: 12, horizontal: 12)
                  : const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            ),
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            final ww = c.maxWidth;
            final tight = ww < 520;

            if (tight) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment:
                        isAr ? Alignment.centerRight : Alignment.centerLeft,
                    child: chip,
                  ),
                  const SizedBox(height: 10),
                  dd,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: dd),
                const SizedBox(width: 10),
                Flexible(child: chip),
              ],
            );
          },
        ),
      ],
    );
  }
}

// =========================
// Sort Menu
// =========================

/// قسم البحث الجغرافي الهرمي + اختصار «خريطة» داخل ورقة «البحث المتقدّم».
/// يظهر القيم المختارة كشرائح (Chips) قابلة للنقر لإعادة تشغيل المختار، مع زر
/// مسح كامل وزر فتح الخريطة لاستكشاف الإعلانات/الطلبات بإحداثياتها.
class _AdvSearchLocationSection extends StatelessWidget {
  const _AdvSearchLocationSection({
    required this.isAr,
    required this.brandPrimary,
    required this.region,
    required this.governorate,
    required this.city,
    required this.district,
    required this.onPickLocation,
    required this.onClearLocation,
    required this.onOpenMap,
  });

  final bool isAr;
  final Color brandPrimary;
  final String region;
  final String governorate;
  final String city;
  final String district;
  final VoidCallback onPickLocation;
  final VoidCallback onClearLocation;
  final VoidCallback onOpenMap;

  bool get _anySelected =>
      region.isNotEmpty ||
      governorate.isNotEmpty ||
      city.isNotEmpty ||
      district.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final chips = <_AdvLocChipData>[
      if (region.isNotEmpty)
        _AdvLocChipData(
          label: isAr ? 'المنطقة' : 'Region',
          value: region,
          icon: Icons.public_outlined,
        ),
      if (governorate.isNotEmpty)
        _AdvLocChipData(
          label: isAr ? 'المحافظة' : 'Governorate',
          value: governorate,
          icon: Icons.account_balance_outlined,
        ),
      if (city.isNotEmpty)
        _AdvLocChipData(
          label: isAr ? 'المدينة' : 'City',
          value: city,
          icon: Icons.location_city_outlined,
        ),
      if (district.isNotEmpty)
        _AdvLocChipData(
          label: isAr ? 'الحيّ' : 'District',
          value: district,
          icon: Icons.holiday_village_outlined,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.travel_explore_outlined, color: brandPrimary, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                isAr ? 'الموقع الجغرافي' : 'Geographic location',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
            ),
            if (_anySelected)
              TextButton.icon(
                onPressed: onClearLocation,
                icon: const Icon(Icons.close, size: 16),
                label: Text(isAr ? 'مسح' : 'Clear'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Material(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.32),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onPickLocation,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: brandPrimary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.map_outlined,
                      color: brandPrimary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _anySelected
                              ? (isAr
                                  ? 'حدّد البحث بالمنطقة/المحافظة/المدينة/الحي'
                                  : 'Region / Governorate / City / District')
                              : (isAr
                                  ? 'ابحث بالمنطقة ثم المحافظة ثم المدينة ثم الحيّ'
                                  : 'Drill down: Region → Governorate → City → District'),
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (chips.isEmpty)
                          Text(
                            isAr
                                ? 'لم يتم تحديد موقع — اضغط للاختيار التدرّجي.'
                                : 'No location chosen — tap to browse hierarchically.',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: chips
                                .map(
                                  (c) => _AdvLocChip(
                                    data: c,
                                    color: brandPrimary,
                                  ),
                                )
                                .toList(),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isAr
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                    color: cs.outline,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: BorderSide(
                    color: brandPrimary.withValues(alpha: 0.55),
                  ),
                  foregroundColor: brandPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: onOpenMap,
                icon: const Icon(Icons.map_rounded),
                label: Text(
                  isAr ? 'البحث في الخريطة' : 'Search on map',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AdvLocChipData {
  const _AdvLocChipData({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;
}

class _AdvLocChip extends StatelessWidget {
  const _AdvLocChip({required this.data, required this.color});

  final _AdvLocChipData data;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(data.icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '${data.label}: ',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
          Text(
            data.value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _SortMenu extends StatelessWidget {
  final bool isAr;
  final String value;
  final ValueChanged<String> onChanged;

  /// صف أدوات ضيّق (مثل صف «صفحتي» بجانب البحث على الويب).
  final bool compactToolbar;

  const _SortMenu({
    required this.isAr,
    required this.value,
    required this.onChanged,
    this.compactToolbar = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isSmall = MediaQuery.of(context).size.width < 600;

    final double barHeight = compactToolbar ? 44 : (isSmall ? 48 : 52);
    final double fontSz = compactToolbar ? 13 : (isSmall ? 14 : 16);

    return DropdownButtonHideUnderline(
      child: Container(
        height: barHeight,
        padding: EdgeInsets.symmetric(horizontal: compactToolbar ? 8 : 10),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          style: TextStyle(
            fontSize: fontSz,
            fontWeight: FontWeight.w900,
            color: cs.onSurface,
          ),
          items: [
            DropdownMenuItem(
              value: 'latest',
              child: Text(
                isAr ? 'الأحدث' : 'Latest',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 'nearest',
              child: Text(
                isAr ? 'الأقرب' : 'Nearest',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 'price_low',
              child: Text(
                isAr ? 'السعر: الأقل' : 'Price: Low',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 'price_high',
              child: Text(
                isAr ? 'السعر: الأعلى' : 'Price: High',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 'area_high',
              child: Text(
                isAr ? 'المساحة: الأكبر' : 'Area: High',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 'most_viewed',
              child: Text(
                isAr ? 'الأكثر مشاهدة' : 'Most viewed',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
