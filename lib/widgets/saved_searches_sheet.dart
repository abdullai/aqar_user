import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/notifications/in_app_notification_sound.dart';
import '../core/search/arabic_search_intent.dart';
import '../services/saved_search_service.dart';
import 'package:aqar_user/widgets/app_notice.dart';

class SavedSearchMatchItem {
  const SavedSearchMatchItem({
    required this.notificationId,
    required this.title,
    required this.propertyId,
    required this.requestId,
    required this.savedSearchId,
  });

  final String notificationId;
  final String title;
  final String propertyId;
  final String requestId;
  final String savedSearchId;
}

/// نافذة تحت رمز البحث المحفوظ: كتابة بحث، تثبيت، ونتائج وصلت.
Future<void> showSavedSearchesSheet(
  BuildContext context, {
  required bool arabic,
  required void Function(String query) onApply,
  List<SavedSearchMatchItem> matches = const [],
  Future<void> Function()? onOpened,
  Future<void> Function(SavedSearchMatchItem item)? onOpenMatch,
  Future<void> Function(SavedSearchMatchItem item)? onHideMatch,
  Future<void> Function(SavedSearchMatchItem item)? onDeleteMatch,
}) async {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return;
  final origin = box.localToGlobal(Offset.zero);
  final anchor = Rect.fromLTWH(
    origin.dx,
    origin.dy,
    box.size.width,
    box.size.height,
  );
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: arabic ? 'إغلاق البحث المحفوظ' : 'Close saved search',
    barrierColor: Colors.black26,
    pageBuilder: (ctx, _, __) {
      return _SavedSearchPopover(
        onOpened: onOpened,
        arabic: arabic,
        anchor: anchor,
        matches: matches,
        onApply: (q) {
          Navigator.of(ctx).pop();
          onApply(q);
        },
        onOpenMatch: (item) async {
          Navigator.of(ctx).pop();
          await onOpenMatch?.call(item);
        },
        onHideMatch: onHideMatch,
        onDeleteMatch: onDeleteMatch,
      );
    },
  );
}

class _SavedSearchPopover extends StatefulWidget {
  const _SavedSearchPopover({
    required this.arabic,
    required this.anchor,
    required this.matches,
    this.onOpened,
    required this.onApply,
    required this.onOpenMatch,
    this.onHideMatch,
    this.onDeleteMatch,
  });

  final bool arabic;
  final Rect anchor;
  final List<SavedSearchMatchItem> matches;
  final Future<void> Function()? onOpened;
  final void Function(String query) onApply;
  final Future<void> Function(SavedSearchMatchItem item) onOpenMatch;
  final Future<void> Function(SavedSearchMatchItem item)? onHideMatch;
  final Future<void> Function(SavedSearchMatchItem item)? onDeleteMatch;

  @override
  State<_SavedSearchPopover> createState() => _SavedSearchPopoverState();
}

class _SavedSearchPopoverState extends State<_SavedSearchPopover> {
  final _ctrl = TextEditingController();
  List<SavedPropertySearch>? _items;
  bool _saving = false;
  late List<SavedSearchMatchItem> _matches;

  @override
  void initState() {
    super.initState();
    _matches = List<SavedSearchMatchItem>.from(widget.matches);
    _load();
    final opened = widget.onOpened;
    if (opened != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(opened());
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final v = await SavedSearchService.list();
    if (mounted) setState(() => _items = v);
  }

  Future<void> _save() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty || _saving) return;
    setState(() => _saving = true);
    final err = await SavedSearchService.save(ArabicSearchIntent.parse(q), q);
    if (!mounted) return;
    setState(() => _saving = false);
    final ar = widget.arabic;
    final msg = switch (err) {
      null => ar
          ? 'تم تثبيت البحث. يصلك تنبيه وصوت عند ظهور مطابق.'
          : 'Search pinned. You will get an alert and a sound when something matches.',
      'not_signed_in' => ar ? 'سجّل الدخول لتثبيت البحث.' : 'Sign in to pin a search.',
      'limit' => ar
          ? 'الحد 20 بحثاً. احذف بحثاً قديماً.'
          : 'Limit is 20. Delete an older search.',
      'empty' => ar ? 'اكتب ما تبحث عنه.' : 'Type what you are looking for.',
      _ => ar ? 'تعذر الحفظ الآن.' : 'Could not save right now.',
    };
    AppNotice.offer(context, SnackBar(content: Text(msg)));
    if (err == null) {
      playInAppNotificationChime(kind: 'success');
      _ctrl.clear();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.arabic;
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 24).clamp(260.0, 420.0);
    final left = (widget.anchor.left + widget.anchor.width - width)
        .clamp(12.0, size.width - width - 12);
    final top = (widget.anchor.bottom + 8)
        .clamp(8.0, size.height * 0.45);
    final items = _items;
    return Material(
      type: MaterialType.transparency,
      child: SizedBox.expand(
        child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: width,
            child: Material(
              elevation: 10,
              color: cs.surface,
              borderRadius: BorderRadius.circular(16),
              child: Directionality(
                textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: size.height * 0.62),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          ar ? 'عمليات بحثي المحفوظة' : 'My saved searches',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _ctrl,
                          maxLines: 1,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => unawaitedSave(),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: ar
                                ? 'مثال: شقة للإيجار الرياض حتى 50 ألف'
                                : 'Example: apartment for rent in Riyadh',
                            hintMaxLines: 1,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.push_pin_outlined, size: 18),
                            label: Text(
                              ar ? 'تثبيت البحث' : 'Pin search',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Flexible(
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              if (_matches.isNotEmpty) ...[
                                Text(
                                  ar ? 'نتائج وصلت' : 'Matches',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final m in _matches)
                                  _matchTile(m, cs, ar),
                                const SizedBox(height: 8),
                              ],
                              if (items == null)
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              else if (items.isEmpty)
                                Text(
                                  ar
                                      ? 'لا توجد عمليات بحث محفوظة. اكتب ما تريده ثم ثبّته.'
                                      : 'No saved searches yet. Type what you want, then pin it.',
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                )
                              else
                                for (final s in items) _savedTile(s, cs, ar),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  void unawaitedSave() => _save();

  Widget _savedTile(SavedPropertySearch s, ColorScheme cs, bool ar) {
    final parts = s.intent.describe(arabic: ar);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        s.queryText.isEmpty ? parts.join(' · ') : s.queryText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: parts.isEmpty
          ? null
          : Text(
              parts.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      onTap: () => widget.onApply(s.queryText),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: ar ? 'التنبيه' : 'Alerts',
            icon: Icon(
              s.notify
                  ? appGlyph(Icons.notifications_active_rounded)
                  : Icons.notifications_off_outlined,
              color: s.notify ? cs.primary : null,
            ),
            onPressed: () async {
              await SavedSearchService.setNotify(s.id, !s.notify);
              await _load();
            },
          ),
          IconButton(
            tooltip: ar ? 'حذف' : 'Delete',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await SavedSearchService.delete(s.id);
              await _load();
            },
          ),
        ],
      ),
    );
  }

  Widget _matchTile(SavedSearchMatchItem m, ColorScheme cs, bool ar) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        m.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      onTap: () => widget.onOpenMatch(m),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: ar ? 'بحث شبيه' : 'Similar search',
            icon: const Icon(Icons.manage_search_rounded),
            onPressed: () {
              final saved = _items?.where((s) => s.id == m.savedSearchId);
              final q = (saved != null && saved.isNotEmpty)
                  ? saved.first.queryText
                  : m.title;
              widget.onApply(q);
            },
          ),
          IconButton(
            tooltip: ar ? 'إخفاء' : 'Hide',
            icon: const Icon(Icons.visibility_off_outlined),
            onPressed: () async {
              await widget.onHideMatch?.call(m);
              if (mounted) {
                setState(() => _matches.removeWhere(
                      (e) => e.notificationId == m.notificationId,
                    ));
              }
            },
          ),
          IconButton(
            tooltip: ar ? 'حذف' : 'Delete',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await widget.onDeleteMatch?.call(m);
              if (mounted) {
                setState(() => _matches.removeWhere(
                      (e) => e.notificationId == m.notificationId,
                    ));
              }
            },
          ),
        ],
      ),
    );
  }
}
