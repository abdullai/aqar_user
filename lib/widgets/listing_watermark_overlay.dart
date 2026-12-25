import 'package:flutter/material.dart';

/// ختم عرض فقط — أيقونة ركن صغيرة بلا رقم إعلان أو بيانات عقار على الوسائط.
class ListingWatermarkOverlay extends StatefulWidget {
  const ListingWatermarkOverlay({
    super.key,
    this.traceId = '',
    this.isAr = true,
    this.headline,
  });

  /// لم يعد يُعرض على الصورة (يُستخدم أسفل البطاقة عند الحاجة).
  final String traceId;
  final bool isAr;
  final String? headline;

  @override
  State<ListingWatermarkOverlay> createState() =>
      _ListingWatermarkOverlayState();
}

class _ListingWatermarkOverlayState extends State<ListingWatermarkOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = (widget.headline ?? '').trim();
    if (label.isNotEmpty) {
      return IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final x = 8 + (_controller.value * 10);
            return Align(
              alignment: Alignment(-0.65 + (_controller.value * 1.3), -0.15),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: x,
                  end: x,
                  bottom: 8,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }
    return const IgnorePointer(
      child: Align(
        alignment: AlignmentDirectional.bottomEnd,
        child: Padding(
          padding: EdgeInsets.all(7),
          child: Icon(
            Icons.verified_outlined,
            size: 15,
            color: Color(0x4DFFFFFF),
          ),
        ),
      ),
    );
  }
}
