import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Screen edge an attached surface merges into via concave corner fillets.
enum KitConcaveEdge { none, top, bottom, left, right }

/// Paints a continuous 4-edge screen bezel frame and/or inner rounded screen
/// corners using a single non-intercepting path difference cutout.
///
/// When `top == right == bottom == left == 0` and `innerRadius > 0`, this
/// draws classic 4-corner inner rounded bezels (`ScreenCorners`). When any edge
/// thickness > 0, it paints a continuous connected screen frame around all four
/// edges (used by Caelestia / Noctalia / HyprPanel framed desktops).
class KitScreenFramePainter extends CustomPainter {
  const KitScreenFramePainter({
    required this.innerRadius,
    required this.color,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
  });

  final double innerRadius;
  final Color color;
  final double top;
  final double right;
  final double bottom;
  final double left;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || color.a <= 0) return;
    final outer = Offset.zero & size;
    final clampedLeft = left.clamp(0.0, size.width / 2);
    final clampedRight = right.clamp(0.0, size.width - clampedLeft);
    final clampedTop = top.clamp(0.0, size.height / 2);
    final clampedBottom = bottom.clamp(0.0, size.height - clampedTop);
    final innerRect = Rect.fromLTRB(
      clampedLeft,
      clampedTop,
      math.max(clampedLeft, size.width - clampedRight),
      math.max(clampedTop, size.height - clampedBottom),
    );
    if (innerRect.isEmpty) {
      canvas.drawRect(outer, Paint()..color = color);
      return;
    }
    final r = innerRadius.clamp(0.0, innerRect.shortestSide / 2);
    if (r <= 0 &&
        clampedLeft == 0 &&
        clampedRight == 0 &&
        clampedTop == 0 &&
        clampedBottom == 0) {
      return;
    }
    final bezel = Path.combine(
      PathOperation.difference,
      Path()..addRect(outer),
      Path()..addRRect(RRect.fromRectAndRadius(innerRect, Radius.circular(r))),
    );
    canvas.drawPath(
      bezel,
      Paint()
        ..color = color
        ..isAntiAlias = true
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(KitScreenFramePainter old) =>
      old.innerRadius != innerRadius ||
      old.color != color ||
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.left != left;
}

/// Paints two symmetrical inward concave quarter-circle fillets connecting an
/// attached surface (bar, drawer, notch, or edge-docked panel) seamlessly into
/// the screen edge specified by [edge].
class KitConcaveCornerJoiner extends StatelessWidget {
  const KitConcaveCornerJoiner({
    required this.edge,
    required this.concaveRadius,
    required this.color,
    required this.child,
    super.key,
  });

  final KitConcaveEdge edge;
  final double concaveRadius;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (edge == KitConcaveEdge.none || concaveRadius <= 0 || color.a <= 0) {
      return child;
    }
    return CustomPaint(
      foregroundPainter: _ConcaveFilletPainter(
        edge: edge,
        radius: concaveRadius,
        color: color,
      ),
      child: child,
    );
  }
}

class _ConcaveFilletPainter extends CustomPainter {
  const _ConcaveFilletPainter({
    required this.edge,
    required this.radius,
    required this.color,
  });

  final KitConcaveEdge edge;
  final double radius;
  final Color color;

  void _drawQuarterFillet(
    Canvas canvas,
    Paint paint,
    Offset corner,
    Offset p1,
    Offset p2,
  ) {
    final path = Path()
      ..moveTo(corner.dx, corner.dy)
      ..lineTo(p1.dx, p1.dy)
      ..arcToPoint(
        p2,
        radius: Radius.circular(radius),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || radius <= 0) return;
    final r = radius.clamp(1.0, 48.0);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;

    switch (edge) {
      case KitConcaveEdge.none:
        return;
      case KitConcaveEdge.top:
        _drawQuarterFillet(canvas, paint, Offset.zero, Offset(0, r), Offset(-r, 0));
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(size.width, 0),
          Offset(size.width + r, 0),
          Offset(size.width, r),
        );
      case KitConcaveEdge.bottom:
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(0, size.height),
          Offset(-r, size.height),
          Offset(0, size.height - r),
        );
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(size.width, size.height),
          Offset(size.width, size.height - r),
          Offset(size.width + r, size.height),
        );
      case KitConcaveEdge.left:
        _drawQuarterFillet(canvas, paint, Offset.zero, Offset(0, -r), Offset(r, 0));
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(0, size.height),
          Offset(r, size.height),
          Offset(0, size.height + r),
        );
      case KitConcaveEdge.right:
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(size.width, 0),
          Offset(size.width - r, 0),
          Offset(size.width, -r),
        );
        _drawQuarterFillet(
          canvas,
          paint,
          Offset(size.width, size.height),
          Offset(size.width, size.height + r),
          Offset(size.width - r, size.height),
        );
    }
  }

  @override
  bool shouldRepaint(_ConcaveFilletPainter old) =>
      old.edge != edge || old.radius != radius || old.color != color;
}
