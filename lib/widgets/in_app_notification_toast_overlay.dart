import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/in_app_notification_hub.dart';
import '../services/in_app_notification_router.dart';

/// يركّب فوق [child] شريط إشعار علوي يختفي تلقائياً أو بالضغط.
class InAppNotificationToastHost extends StatefulWidget {
  final String lang;
  final Widget child;

  const InAppNotificationToastHost({
    super.key,
    required this.lang,
    required this.child,
  });

  @override
  State<InAppNotificationToastHost> createState() =>
      _InAppNotificationToastHostState();
}

class _InAppNotificationToastHostState extends State<InAppNotificationToastHost> {
  Timer? _autoHide;

  @override
  void initState() {
    super.initState();
    InAppNotificationHub.toast.addListener(_onToastChanged);
  }

  @override
  void dispose() {
    InAppNotificationHub.toast.removeListener(_onToastChanged);
    _autoHide?.cancel();
    super.dispose();
  }

  void _onToastChanged() {
    _autoHide?.cancel();
    if (InAppNotificationHub.toast.value != null) {
      _autoHide = Timer(const Duration(seconds: 4), () {
        if (mounted && InAppNotificationHub.toast.value != null) {
          InAppNotificationHub.dismiss();
        }
      });
    }
    if (mounted) setState(() {});
  }

  bool get _isAr => widget.lang != 'en';

  @override
  Widget build(BuildContext context) {
    final payload = InAppNotificationHub.toast.value;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (payload != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: _InAppToastCard(
                    payload: payload,
                    lang: widget.lang,
                    onOpen: () async {
                      final nav = Navigator.maybeOf(context);
                      if (nav == null) return;
                      final row = Map<String, dynamic>.from(payload.rawRow);
                      InAppNotificationHub.dismiss();
                      await InAppNotificationRouter.open(
                        context,
                        row,
                        lang: widget.lang,
                        markAsRead: true,
                      );
                    },
                    onDismiss: () {
                      final row = Map<String, dynamic>.from(payload.rawRow);
                      InAppNotificationHub.dismiss();
                      unawaited(InAppNotificationRouter.markRead(row));
                    },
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

class _InAppToastCard extends StatelessWidget {
  final InAppNotificationPayload payload;
  final String lang;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  const _InAppToastCard({
    required this.payload,
    required this.lang,
    required this.onOpen,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ent =
        (payload.rawRow['entity_type'] ?? '').toString();
    final accent =
        InAppNotificationHub.accentForType(payload.type, entityType: ent);
    final icon =
        InAppNotificationHub.iconForType(payload.type, entityType: ent);
    final title = payload.titleForLang(lang);
    final body = payload.bodyForLang(lang);
    final isAr = lang != 'en';
    final l10n = AppLocalizations.of(context);
    final grouped = payload.groupCount > 1
        ? (l10n?.alertGroupedSummary(payload.groupCount) ??
            (isAr
                ? '${payload.groupCount} تنبيهات في هذا الخيط'
                : '${payload.groupCount} alerts in this thread'))
        : '';

    return Material(
      color: cs.surface,
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Icon(icon, color: accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          height: 1.2,
                        ),
                      ),
                      if (body.trim().isNotEmpty)
                        Text(
                          body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            height: 1.25,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      if (grouped.isNotEmpty)
                        Text(
                          grouped,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: accent,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n?.alertDismiss ?? (isAr ? 'إغلاق' : 'Close'),
                  onPressed: onDismiss,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
