import 'dart:math' as math;

import 'package:flutter/material.dart';

/// كفّان متقابلان. رمز إتمام الصفقة على كل المنصات، بما فيها ويب الجوال
/// حيث أيقونة المصافحة في الخط لا تُرسم وتظهر ككف واحدة.
class DealClaspIcon extends StatelessWidget {
  const DealClaspIcon({
    super.key,
    this.size = 24,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final paint = color ?? IconTheme.of(context).color ?? const Color(0xFF0F766E);
    final hand = size * 0.62;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(-size * 0.16, size * 0.02),
            child: Transform.rotate(
              angle: -0.55,
              child: Icon(Icons.pan_tool_rounded, size: hand, color: paint),
            ),
          ),
          Transform.translate(
            offset: Offset(size * 0.16, size * 0.02),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..rotateY(math.pi)
                ..rotateZ(0.55),
              child: Icon(Icons.pan_tool_rounded, size: hand, color: paint),
            ),
          ),
        ],
      ),
    );
  }
}
