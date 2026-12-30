import 'dart:async';

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/gestures/app_keyboard_inset.dart';
import '../core/profile/publisher_identity_prefs.dart';
import '../core/shorts/shorts_canned_comments.dart';
import '../core/shorts/shorts_comment_guard.dart';
import '../l10n/app_localizations.dart';
import '../services/shorts_feed_comments_service.dart';
import 'app_page_close_button.dart';
import 'aqar_text_field.dart';

/// ورقة تعليقات التصفح السريع: الحقل فوق لوحة المفاتيح مباشرة،
/// والتعليق يظهر فور الإرسال قبل رد الخادم.
class ShortsCommentsSheet extends StatefulWidget {
  const ShortsCommentsSheet({
    super.key,
    required this.isProperty,
    required this.id,
    required this.isRent,
    required this.isAr,
    required this.onAdded,
    this.load = ShortsFeedCommentsService.load,
    this.add = ShortsFeedCommentsService.add,
  });

  final bool isProperty;
  final String id;
  final bool isRent;
  final bool isAr;

  /// يُستدعى بعد حفظ كل تعليق، حتى لو أُغلقت الورقة بالسحب.
  final VoidCallback onAdded;

  final Future<List<ShortsFeedComment>> Function({
    required bool isProperty,
    required String id,
  }) load;

  final Future<ShortsFeedComment?> Function({
    required bool isProperty,
    required String id,
    required String body,
  }) add;

  @override
  State<ShortsCommentsSheet> createState() => _ShortsCommentsSheetState();
}

class _ShortsCommentsSheetState extends State<ShortsCommentsSheet> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final Set<String> _pending = {};
  List<ShortsFeedComment> _rows = const [];
  bool _loading = true;
  int _seq = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var rows = const <ShortsFeedComment>[];
    try {
      rows = await widget.load(isProperty: widget.isProperty, id: widget.id);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      final shown = {for (final c in _rows) c.id};
      _rows = [..._rows, ...rows.where((c) => !shown.contains(c.id))];
      _loading = false;
    });
  }

  String get _myName {
    try {
      return PublisherIdentityPrefs.instance
          .resolvedPublicName(isAr: widget.isAr)
          .trim();
    } catch (_) {
      return '';
    }
  }

  static String get _myId {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _send([String? canned]) async {
    final body = (canned ?? _ctrl.text).trim();
    if (body.isEmpty) return;
    final blocked =
        ShortsCommentGuard.blockReason(body: body, isAr: widget.isAr);
    if (blocked != null) {
      setState(() => _error = blocked);
      return;
    }
    if (_rows.any((c) => _pending.contains(c.id) && c.body == body)) return;

    final tempId = 'pending-${_seq++}';
    final temp = ShortsFeedComment(
      id: tempId,
      body: body,
      createdAt: DateTime.now(),
      userId: _myId,
      authorLabel: _myName,
    );
    if (canned == null) _ctrl.clear();
    setState(() {
      _error = null;
      _pending.add(tempId);
      _rows = [temp, ..._rows];
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);

    ShortsFeedComment? saved;
    try {
      saved = await widget.add(
        isProperty: widget.isProperty,
        id: widget.id,
        body: body,
      );
    } catch (_) {}
    if (saved != null) widget.onAdded();
    if (!mounted) return;
    setState(() {
      _pending.remove(tempId);
      _rows = [
        for (final c in _rows)
          if (c.id == tempId) ...[
            if (saved != null) saved,
          ] else if (c.id != saved?.id)
            c,
      ];
      if (saved == null) {
        _error = widget.isAr
            ? 'تعذر إرسال التعليق، حاول مرة أخرى.'
            : 'Could not send the comment. Try again.';
        if (_ctrl.text.isEmpty) _ctrl.text = body;
      }
    });
  }

  Widget _commentTile(AppLocalizations? l10n, ShortsFeedComment c) {
    final mine = c.userId.isNotEmpty && c.userId == _myId;
    final sending = _pending.contains(c.id);
    final name = c.authorLabel.trim().isNotEmpty
        ? c.authorLabel.trim()
        : (l10n?.shortsCommenterFallback ??
            (widget.isAr ? 'شريك مهتم' : 'Interested partner'));
    return Opacity(
      opacity: sending ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF7EE0D6),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (mine || sending) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      l10n?.shortsCommenterMyDeal ??
                          (widget.isAr ? 'أنت' : 'You'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
                if (sending) ...[
                  const SizedBox(width: 8),
                  Icon(
                    appGlyph(Icons.schedule_rounded),
                    size: 12,
                    color: Colors.white54,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              c.body,
              style: const TextStyle(color: Colors.white, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mq = MediaQuery.of(context);
    // غلاف الورقة يصفّر insets، لذا نقرأ ارتفاع اللوحة من المصدر العام.
    final kb = AppKeyboardScope.maybeOf(context) ??
        AppKeyboardInset.rawInsetOf(context);
    final lift = kb > 48 ? kb : 0.0;
    final compact = mq.size.height - lift < 360;
    final canned = ShortsCannedComments.forItem(
      isAr: widget.isAr,
      isProperty: widget.isProperty,
      isRent: widget.isRent,
    );
    return SizedBox.expand(
      child: Padding(
        padding: EdgeInsets.only(
          top: mq.padding.top,
          bottom: lift > 0 ? lift : mq.padding.bottom,
        ),
        child: Column(
          children: [
            if (!compact) ...[
              const SizedBox(height: 8),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ],
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                compact ? 0 : 12,
                8,
                compact ? 0 : 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.shortsCommentsTitle ??
                          (widget.isAr ? 'التعليقات' : 'Comments'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  AppPageCloseButton(
                    color: Colors.white70,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _rows.isEmpty
                  ? Center(
                      child: _loading
                          ? const CircularProgressIndicator(
                              color: Colors.white70,
                            )
                          : Text(
                              l10n?.shortsCommentEmpty ??
                                  (widget.isAr
                                      ? 'لا تعليقات بعد'
                                      : 'No comments yet'),
                              style: const TextStyle(color: Colors.white70),
                            ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.manual,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) => _commentTile(l10n, _rows[i]),
                    ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFFB4AB),
                    fontSize: 12,
                  ),
                ),
              ),
            // لمس الردود الجاهزة أو زر الإرسال لا يغلق لوحة المفاتيح.
            TextFieldTapRegion(
              child: Column(
                children: [
                  if (!compact)
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: canned.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => ActionChip(
                          label: Text(
                            canned[i],
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () => unawaited(_send(canned[i])),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      compact ? 4 : 8,
                      12,
                      compact ? 4 : 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: AqarTextField(
                            controller: _ctrl,
                            focusNode: _focus,
                            style: const TextStyle(color: Colors.white),
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.send,
                            minLines: 1,
                            maxLines: compact ? 1 : 4,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(500),
                            ],
                            decoration: InputDecoration(
                              hintText: l10n?.shortsCommentHint ??
                                  (widget.isAr
                                      ? 'اكتب تعليقاً'
                                      : 'Write a comment'),
                              hintStyle:
                                  const TextStyle(color: Colors.white54),
                              filled: true,
                              fillColor: Colors.white10,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                              isDense: true,
                            ),
                            onSubmitted: (_) {
                              unawaited(_send());
                              _focus.requestFocus();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: () => unawaited(_send()),
                          icon: Icon(appGlyph(Icons.send_rounded)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
