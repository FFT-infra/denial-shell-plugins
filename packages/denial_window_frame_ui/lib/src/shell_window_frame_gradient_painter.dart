import 'dart:math' as math;

import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:flutter/widgets.dart';

/// Gradient frame border ring painted for Niri/Material `borderGradient` specs.
class GradientFrameBorderPainter extends CustomPainter {
  const GradientFrameBorderPainter({
    required this.gradient,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.topRadius,
    required this.bottomRadius,
  });

  final KitWindowFrameGradient gradient;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double topRadius;
  final double bottomRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || gradient.colors.length < 2) return;
    final rect = Offset.zero & size;
    final rad = gradient.angleDeg * math.pi / 180.0;
    final dx = math.cos(rad);
    final dy = math.sin(rad);
    final shader = LinearGradient(
      begin: Alignment(-dx, -dy),
      end: Alignment(dx, dy),
      colors: <Color>[for (final c in gradient.colors) Color(c)],
      stops: gradient.stops != null &&
              gradient.stops!.length == gradient.colors.length
          ? gradient.stops
          : null,
    ).createShader(rect);

    final outer = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(topRadius),
      topRight: Radius.circular(topRadius),
      bottomLeft: Radius.circular(bottomRadius),
      bottomRight: Radius.circular(bottomRadius),
    );
    final innerRect = Rect.fromLTRB(
      left.clamp(0.0, size.width * 0.45),
      top.clamp(0.0, size.height * 0.45),
      (size.width - right).clamp(size.width * 0.55, size.width),
      (size.height - bottom).clamp(size.height * 0.55, size.height),
    );
    final innerTopR = math.max(0.0, topRadius - math.max(left, top));
    final innerBotR = math.max(0.0, bottomRadius - math.max(left, bottom));
    final inner = RRect.fromRectAndCorners(
      innerRect,
      topLeft: Radius.circular(innerTopR),
      topRight: Radius.circular(innerTopR),
      bottomLeft: Radius.circular(innerBotR),
      bottomRight: Radius.circular(innerBotR),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(inner);
    canvas.drawPath(path, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant GradientFrameBorderPainter old) =>
      old.gradient != gradient ||
      old.left != left ||
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.topRadius != topRadius ||
      old.bottomRadius != bottomRadius;
}

/// Solid-color rounded border ring supporting non-uniform edge thicknesses
/// without square corner poke-through outside rounded client windows.
class SolidFrameBorderPainter extends CustomPainter {
  const SolidFrameBorderPainter({
    required this.color,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.topRadius,
    required this.bottomRadius,
  });

  final Color color;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double topRadius;
  final double bottomRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || color.a <= 0.0) return;
    final rect = Offset.zero & size;
    final outer = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(topRadius),
      topRight: Radius.circular(topRadius),
      bottomLeft: Radius.circular(bottomRadius),
      bottomRight: Radius.circular(bottomRadius),
    );
    final innerRect = Rect.fromLTRB(
      left.clamp(0.0, size.width * 0.45),
      top.clamp(0.0, size.height * 0.45),
      (size.width - right).clamp(size.width * 0.55, size.width),
      (size.height - bottom).clamp(size.height * 0.55, size.height),
    );
    final inner = RRect.fromRectAndCorners(
      innerRect,
      topLeft: Radius.circular(math.max(0.0, topRadius - math.max(left, top))),
      topRight: Radius.circular(
        math.max(0.0, topRadius - math.max(right, top)),
      ),
      bottomLeft: Radius.circular(
        math.max(0.0, bottomRadius - math.max(left, bottom)),
      ),
      bottomRight: Radius.circular(
        math.max(0.0, bottomRadius - math.max(right, bottom)),
      ),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(inner);
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant SolidFrameBorderPainter old) =>
      old.color != color ||
      old.left != left ||
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.topRadius != topRadius ||
      old.bottomRadius != bottomRadius;
}
