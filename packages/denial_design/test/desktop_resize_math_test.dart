import 'dart:math' as math;

import 'package:denial_design/desktop_resize_math.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('desktop_resize_math_test failed: $message');
  }
}

({double x, double y}) _cornerWorld(
  DesktopResizeCorner corner,
  double left,
  double top,
  double width,
  double height,
  double rotationDeg,
) {
  final sx =
      (corner == DesktopResizeCorner.topRight ||
          corner == DesktopResizeCorner.bottomRight)
      ? 1.0
      : -1.0;
  final sy =
      (corner == DesktopResizeCorner.bottomLeft ||
          corner == DesktopResizeCorner.bottomRight)
      ? 1.0
      : -1.0;
  final cx = left + width * 0.5;
  final cy = top + height * 0.5;
  final lx = sx * width * 0.5;
  final ly = sy * height * 0.5;
  final rad = rotationDeg * math.pi / 180.0;
  final c = math.cos(rad);
  final s = math.sin(rad);
  return (x: cx + lx * c - ly * s, y: cy + lx * s + ly * c);
}

DesktopResizeCorner _opposite(DesktopResizeCorner c) => switch (c) {
  DesktopResizeCorner.topLeft => DesktopResizeCorner.bottomRight,
  DesktopResizeCorner.topRight => DesktopResizeCorner.bottomLeft,
  DesktopResizeCorner.bottomLeft => DesktopResizeCorner.topRight,
  DesktopResizeCorner.bottomRight => DesktopResizeCorner.topLeft,
};

bool _near(double a, double b, [double eps = 1e-6]) => (a - b).abs() <= eps;

void main() {
  // 1. Unrotated 4-corner resize sanity checks.
  final br = computeRotatedCornerResize(
    corner: DesktopResizeCorner.bottomRight,
    startLeft: 100,
    startTop: 100,
    startWidth: 200,
    startHeight: 150,
    dxGlobal: 40,
    dyGlobal: 30,
    rotationDeg: 0,
  );
  _expect(
    _near(br.left, 100) &&
        _near(br.top, 100) &&
        _near(br.width, 240) &&
        _near(br.height, 180),
    'unrotated bottomRight keeps topLeft pinned',
  );

  final tl = computeRotatedCornerResize(
    corner: DesktopResizeCorner.topLeft,
    startLeft: 100,
    startTop: 100,
    startWidth: 200,
    startHeight: 150,
    dxGlobal: 25,
    dyGlobal: -20,
    rotationDeg: 0,
  );
  _expect(
    _near(tl.left + tl.width, 300) &&
        _near(tl.top + tl.height, 250) &&
        _near(tl.width, 175) &&
        _near(tl.height, 170),
    'unrotated topLeft keeps bottomRight pinned',
  );

  // 2. Rotated (35deg, 90deg, -45deg) opposite-corner world-space invariance.
  for (final deg in const <double>[35.0, 90.0, -45.0, 180.0]) {
    for (final corner in DesktopResizeCorner.values) {
      final opp = _opposite(corner);
      final beforeOpp = _cornerWorld(opp, 220, 180, 260, 160, deg);
      final next = computeRotatedCornerResize(
        corner: corner,
        startLeft: 220,
        startTop: 180,
        startWidth: 260,
        startHeight: 160,
        dxGlobal: 28,
        dyGlobal: -19,
        rotationDeg: deg,
      );
      final afterOpp = _cornerWorld(
        opp,
        next.left,
        next.top,
        next.width,
        next.height,
        deg,
      );
      _expect(
        _near(beforeOpp.x, afterOpp.x, 1e-5) &&
            _near(beforeOpp.y, afterOpp.y, 1e-5),
        'opposite corner invariant at $deg deg for $corner',
      );
    }
  }

  // 3. Minimum size clamping keeps opposite corner stationary.
  const opp = DesktopResizeCorner.topLeft;
  final before = _cornerWorld(opp, 100, 100, 200, 140, 25.0);
  final clamped = computeRotatedCornerResize(
    corner: DesktopResizeCorner.bottomRight,
    startLeft: 100,
    startTop: 100,
    startWidth: 200,
    startHeight: 140,
    dxGlobal: -500,
    dyGlobal: -500,
    rotationDeg: 25.0,
    minWidth: 120.0,
    minHeight: 64.0,
  );
  final after = _cornerWorld(
    opp,
    clamped.left,
    clamped.top,
    clamped.width,
    clamped.height,
    25.0,
  );
  _expect(
    _near(clamped.width, 120.0) &&
        _near(clamped.height, 64.0) &&
        _near(before.x, after.x, 1e-5) &&
        _near(before.y, after.y, 1e-5),
    'min clamp maintains opposite corner anchor',
  );
}
