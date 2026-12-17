import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// Shimmer loading aligned with theme primary (accent) + surface — no bitmap assets.
class AqarShimmer {
  AqarShimmer._();

  static Widget wrap(BuildContext context, {required Widget child}) {
    // الويب: توهج خفيف بدون shader حتى لا تتجمد اللوحة.
    if (kIsWeb) return _WebPulse(child: child);

    final cs = Theme.of(context).colorScheme;
    final base = cs.surfaceContainerHighest;
    final highlight = Color.lerp(cs.primary, cs.surface, 0.42) ?? cs.primaryContainer;
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      period: const Duration(milliseconds: 1300),
      child: child,
    );
  }
}

class _WebPulse extends StatefulWidget {
  const _WebPulse({required this.child});

  final Widget child;

  @override
  State<_WebPulse> createState() => _WebPulseState();
}

class _WebPulseState extends State<_WebPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

/// Skeleton approximating a property list card (image + text lines).
class PropertyCardSkeleton extends StatelessWidget {
  const PropertyCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bone = cs.surfaceContainerHigh.withValues(alpha: 0.9);
    return AqarShimmer.wrap(
      context,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 108,
                height: 88,
                decoration: BoxDecoration(
                  color: bone,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 16,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: bone,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 14,
                      width: 160,
                      decoration: BoxDecoration(
                        color: bone,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 12,
                      width: 120,
                      decoration: BoxDecoration(
                        color: bone,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scrollable list of [PropertyCardSkeleton] for home / grid loading states.
class PropertyCardSkeletonList extends StatelessWidget {
  const PropertyCardSkeletonList({
    super.key,
    this.count = 5,
    this.topPadding = 8,
    this.header,
    this.bottomPadding = 24,
    this.scrollController,
  });

  final int count;
  final double topPadding;
  final double bottomPadding;

  /// Optional title / message above the skeleton cards (e.g. tab-specific loading).
  final Widget? header;

  /// Optional scroll controller (e.g. dashboard tab onboarding scroll).
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: EdgeInsets.fromLTRB(12, topPadding, 12, bottomPadding),
      children: [
        if (header != null) ...[
          header!,
          const SizedBox(height: 16),
        ],
        for (var i = 0; i < count; i++) ...[
          const PropertyCardSkeleton(),
          if (i < count - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Shaped like a cart / reservation row: thumbnail + two text lines.
class CartRowSkeleton extends StatelessWidget {
  const CartRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bone = cs.surfaceContainerHigh.withValues(alpha: 0.9);
    return AqarShimmer.wrap(
      context,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: bone,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 14,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: bone,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 12,
                      width: 140,
                      decoration: BoxDecoration(
                        color: bone,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// List of [CartRowSkeleton] for cart / reservations tab loading.
class CartRowSkeletonList extends StatelessWidget {
  const CartRowSkeletonList({
    super.key,
    this.count = 4,
    this.topPadding = 12,
    this.scrollController,
  });

  final int count;
  final double topPadding;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: EdgeInsets.fromLTRB(12, topPadding, 12, 24),
      children: [
        for (var i = 0; i < count; i++) ...[
          const CartRowSkeleton(),
          if (i < count - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Page-shaped bones: a wide block, then fact lines. Used while a details
/// screen, plan list, or desk is still loading.
class DetailPageSkeleton extends StatelessWidget {
  const DetailPageSkeleton({super.key, this.rows = 6});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bone = cs.surfaceContainerHigh.withValues(alpha: 0.9);
    Widget bar(double width, double height) => Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: bone,
            borderRadius: BorderRadius.circular(8),
          ),
        );
    return AqarShimmer.wrap(
      context,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Container(
            height: 148,
            decoration: BoxDecoration(
              color: bone,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          const SizedBox(height: 16),
          bar(180, 18),
          const SizedBox(height: 14),
          for (var i = 0; i < rows; i++) ...[
            bar(i.isEven ? double.infinity : 220, 12),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// Alternating chat bubbles while a thread's first page is loading.
class MessageThreadSkeleton extends StatelessWidget {
  const MessageThreadSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bone = cs.surfaceContainerHigh.withValues(alpha: 0.9);
    Widget bubble(bool mine, double width) => Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: width,
            height: mine ? 42 : 56,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: bone,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        );
    return AqarShimmer.wrap(
      context,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          bubble(false, 220),
          bubble(true, 160),
          bubble(false, 260),
          bubble(true, 190),
          bubble(false, 180),
        ],
      ),
    );
  }
}
