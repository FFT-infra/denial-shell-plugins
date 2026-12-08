/// Pure-Dart math for rotated 4-corner resize handles on the Desktop Canvas.
///
/// Inverse-rotates pointer deltas into the widget's local rotated frame and
/// keeps the opposite corner anchored in world coordinates regardless of
/// `rotationDeg`.
library;

import 'dart:math' as math;

/// The four interactive corner resize handles surrounding a selected widget.
enum DesktopResizeCorner { topLeft, topRight, bottomLeft, bottomRight }

/// Computes the updated unrotated layout rect `(left, top, width, height)` for
/// dragging [corner] by global delta `(dxGlobal, dyGlobal)` while keeping the
/// opposite corner fixed under [rotationDeg].
({double left, double top, double width, double height})
computeRotatedCornerResize({
  required DesktopResizeCorner corner,
  required double startLeft,
  required double startTop,
  required double startWidth,
  required double startHeight,
  required double dxGlobal,
  required double dyGlobal,
  required double rotationDeg,
  double minWidth = 120.0,
  double minHeight = 64.0,
  double maxWidth = 4096.0,
  double maxHeight = 4096.0,
}) {
  final double sx =
      (corner == DesktopResizeCorner.topRight ||
          corner == DesktopResizeCorner.bottomRight)
      ? 1.0
      : -1.0;
  final double sy =
      (corner == DesktopResizeCorner.bottomLeft ||
          corner == DesktopResizeCorner.bottomRight)
      ? 1.0
      : -1.0;
  final double oppSx = -sx;
  final double oppSy = -sy;

  final rad = rotationDeg * math.pi / 180.0;
  final c = math.cos(rad);
  final s = math.sin(rad);

  final startCx = startLeft + startWidth * 0.5;
  final startCy = startTop + startHeight * 0.5;
  final oppLocalStartX = oppSx * startWidth * 0.5;
  final oppLocalStartY = oppSy * startHeight * 0.5;
  final oppWorldX = startCx + oppLocalStartX * c - oppLocalStartY * s;
  final oppWorldY = startCy + oppLocalStartX * s + oppLocalStartY * c;

  // Rotate global pointer displacement by -rad into widget local space.
  final localDx = dxGlobal * c + dyGlobal * s;
  final localDy = -dxGlobal * s + dyGlobal * c;

  final effMaxW = math.max(minWidth, maxWidth);
  final effMaxH = math.max(minHeight, maxHeight);
  final newWidth = (startWidth + sx * localDx).clamp(minWidth, effMaxW).toDouble();
  final newHeight = (startHeight + sy * localDy).clamp(minHeight, effMaxH).toDouble();

  final oppLocalNewX = oppSx * newWidth * 0.5;
  final oppLocalNewY = oppSy * newHeight * 0.5;
  final newCx = oppWorldX - (oppLocalNewX * c - oppLocalNewY * s);
  final newCy = oppWorldY - (oppLocalNewX * s + oppLocalNewY * c);

  return (
    left: newCx - newWidth * 0.5,
    top: newCy - newHeight * 0.5,
    width: newWidth,
    height: newHeight,
  );
}
