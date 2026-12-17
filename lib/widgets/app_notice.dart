import 'dart:async';

import 'package:flutter/material.dart';

enum AppNoticeTone { info, success, error }

class _Notice {
  const _Notice({
    required this.id,
    required this.message,
    this.title,
    required this.tone,
  });

  final int id;
  final String message;
  final String? title;
  final AppNoticeTone tone;
}

/// إشعار نصي موحّد: أعلى الشاشة، صغير، في مكان واحد، ويختفي بنعومة.
class AppNoticeHost extends StatefulWidget {
  const AppNoticeHost({super.key, required this.child});

  final Widget child;

  @override
  State<AppNoticeHost> createState() => _AppNoticeHostState();
}

class _AppNoticeHostState extends State<AppNoticeHost> {
  final GlobalKey<_NoticeCardState> _cardKey = GlobalKey<_NoticeCardState>();

  @override
  void initState() {
    super.initState();
    AppNotice._host = this;
  }

  Future<void> playOut() {
    return _cardKey.currentState?.close() ?? Future<void>.value();
  }

  @override
  void dispose() {
    if (identical(AppNotice._host, this)) AppNotice._host = null;
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final notice = AppNotice._current;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (notice != null)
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
                  child: _NoticeCard(
                    key: _cardKey,
                    notice: notice,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NoticeCard extends StatefulWidget {
  const _NoticeCard({super.key, required this.notice});

  final _Notice notice;

  @override
  State<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<_NoticeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  Future<void> close() {
    if (!mounted) return Future<void>.value();
    return _controller.reverse();
  }

  @override
  void didUpdateWidget(covariant _NoticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notice.id != widget.notice.id) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tone = widget.notice.tone;
    final accent = switch (tone) {
      AppNoticeTone.error => cs.error,
      AppNoticeTone.success => const Color(0xFF16834A),
      AppNoticeTone.info => cs.primary,
    };
    final icon = switch (tone) {
      AppNoticeTone.error => Icons.error_outline_rounded,
      AppNoticeTone.success => Icons.check_circle_outline_rounded,
      AppNoticeTone.info => Icons.info_outline_rounded,
    };
    final title = (widget.notice.title ?? '').trim();
    final message = widget.notice.message.trim();
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.35),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: GestureDetector(
            onVerticalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0) < -80) {
                AppNotice.dismiss(widget.notice.id);
              }
            },
            child: Material(
              color: cs.surface,
              elevation: 8,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(14),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      Icon(icon, color: accent, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (title.isNotEmpty)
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
                            if (message.isNotEmpty)
                              Text(
                                message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  height: 1.25,
                                  color: title.isEmpty
                                      ? cs.onSurface
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        onPressed: () => AppNotice.dismiss(widget.notice.id),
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
          ),
        ),
      ),
    );
  }
}

abstract final class AppNotice {
  static _AppNoticeHostState? _host;
  static _Notice? _current;
  static final List<_Notice> _queue = [];
  static Timer? _timer;
  static int _seq = 0;

  static void show(
    String message, {
    String? title,
    bool error = false,
    bool success = false,
  }) {
    final text = message.trim();
    final heading = (title ?? '').trim();
    if (text.isEmpty && heading.isEmpty) return;
    final tone = error
        ? AppNoticeTone.error
        : success
            ? AppNoticeTone.success
            : AppNoticeTone.info;
    final duplicate = (_current != null &&
            _current!.message == text &&
            _current!.tone == tone) ||
        _queue.any((n) => n.message == text && n.tone == tone);
    if (duplicate) return;
    _queue.add(
      _Notice(
        id: ++_seq,
        message: text,
        title: heading.isEmpty ? null : heading,
        tone: tone,
      ),
    );
    if (_current == null) _advance();
  }

  static bool _closing = false;

  static void dismiss([int? id]) {
    if (_current == null || _closing) return;
    if (id != null && _current!.id != id) return;
    _timer?.cancel();
    final closingId = _current!.id;
    _closing = true;
    final played = _host?.playOut() ?? Future<void>.value();
    played.whenComplete(() {
      _closing = false;
      if (_current?.id != closingId) return;
      _current = null;
      _host?.refresh();
      _advance();
    });
  }

  /// Routes an existing [SnackBar] into the shared notice card.
  /// SnackBars that carry an action stay on the scaffold messenger.
  static void offer(BuildContext context, SnackBar bar) {
    if (bar.action != null) {
      ScaffoldMessenger.of(context).showSnackBar(bar);
      return;
    }
    final text = _plain(bar.content).trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(bar);
      return;
    }
    final tone = _toneFor(bar.backgroundColor);
    show(
      text,
      error: tone == AppNoticeTone.error,
      success: tone == AppNoticeTone.success,
    );
  }

  static AppNoticeTone _toneFor(Color? background) {
    if (background != null) {
      if (background.r > 0.55 &&
          background.r > background.g + 0.15 &&
          background.r > background.b + 0.15) {
        return AppNoticeTone.error;
      }
      if (background.g > 0.35 &&
          background.g > background.r + 0.08 &&
          background.g >= background.b) {
        return AppNoticeTone.success;
      }
    }
    return AppNoticeTone.info;
  }

  static String _plain(Widget? widget) {
    if (widget == null) return '';
    if (widget is Text) {
      final data = widget.data?.trim();
      if (data != null && data.isNotEmpty) return data;
      final span = widget.textSpan;
      if (span != null) {
        final plain = span.toPlainText().trim();
        if (plain.isNotEmpty) return plain;
      }
      return '';
    }
    if (widget is RichText) return widget.text.toPlainText().trim();
    if (widget is Padding) return _plain(widget.child);
    if (widget is Align) return _plain(widget.child);
    if (widget is Center) return _plain(widget.child);
    if (widget is SizedBox) return _plain(widget.child);
    if (widget is LimitedBox) return _plain(widget.child);
    if (widget is DefaultTextStyle) return _plain(widget.child);
    if (widget is IconTheme) return _plain(widget.child);
    if (widget is Flexible) return _plain(widget.child);
    if (widget is Directionality) return _plain(widget.child);
    if (widget is SafeArea) return _plain(widget.child);
    if (widget is Opacity) return _plain(widget.child);
    if (widget is ColoredBox) return _plain(widget.child);
    if (widget is DecoratedBox) return _plain(widget.child);
    if (widget is Material) return _plain(widget.child);
    if (widget is Flex || widget is Wrap) {
      final children =
          widget is Flex ? widget.children : (widget as Wrap).children;
      final parts = <String>[];
      for (final child in children) {
        final piece = _plain(child).trim();
        if (piece.isNotEmpty) parts.add(piece);
      }
      return parts.join(' ');
    }
    return '';
  }

  static void _advance() {
    if (_current != null || _queue.isEmpty) return;
    final next = _queue.removeAt(0);
    _current = next;
    _host?.refresh();
    final length = next.message.length + (next.title?.length ?? 0);
    var ms = 1500 + length * 28;
    if (next.tone == AppNoticeTone.error) ms += 500;
    ms = ms.clamp(1600, 3400);
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: ms), () => dismiss(next.id));
  }
}
