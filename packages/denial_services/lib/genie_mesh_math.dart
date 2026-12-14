/// Pure-Dart mathematical engine for macOS Dock Genie (Magic Lamp) and Scale
/// minimize/unminimize animations, derived from KWin `YetAnotherMagicLamp`
/// (`Model.cc` two-phase Stretch + Squash S-curve funnel) and Compiz/GNOME
/// Magic Lamp strip deformation.
///
/// Zero Flutter imports so it can be unit-tested directly under standalone
/// `dart` and shared across packages.
library;

import 'dart:math' as math;

/// Edge of the screen where the Dock sits.
enum GenieDockEdge { bottom, top, left, right }

/// Simple pure-Dart rectangle so math stays free of `dart:ui`.
class GenieRect {
  const GenieRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width * 0.5;
  double get centerY => top + height * 0.5;
}

/// One trapezoid strip of a deformed window texture in screen space.
///
/// For `bottom` and `top` docks, the strip spans normalized vertical texture
/// range `[texStart, texEnd]` with parallel horizontal edges at `mainStart` and
/// `mainEnd` and cross-axis spans `[crossStart0, crossEnd0]` (at `mainStart`)
/// and `[crossStart1, crossEnd1]` (at `mainEnd`).
///
/// For `left` and `right` docks, the strip spans normalized horizontal texture
/// range `[texStart, texEnd]` with parallel vertical edges at `mainStart` and
/// `mainEnd` and cross-axis (Y) spans `[crossStart0, crossEnd0]` and
/// `[crossStart1, crossEnd1]`.
class GenieSlice {
  const GenieSlice({
    required this.texStart,
    required this.texEnd,
    required this.mainStart,
    required this.mainEnd,
    required this.crossStart0,
    required this.crossEnd0,
    required this.crossStart1,
    required this.crossEnd1,
    required this.verticalAxis,
  });

  final double texStart;
  final double texEnd;
  final double mainStart;
  final double mainEnd;
  final double crossStart0;
  final double crossEnd0;
  final double crossStart1;
  final double crossEnd1;

  /// `true` for bottom/top dock (horizontal strips moving vertically);
  /// `false` for left/right dock (vertical strips moving horizontally).
  final bool verticalAxis;

  double get width0 => (crossEnd0 - crossStart0).abs();
  double get width1 => (crossEnd1 - crossStart1).abs();
  double get mainSpan => (mainEnd - mainStart).abs();
}

/// Two-phase progress breakdown matching `Model.cc` (Stretch then Squash).
({double stretch, double squash}) resolveGeniePhases(
  double rawT, {
  double split = 0.36,
}) {
  final t = rawT.clamp(0.0, 1.0);
  if (t <= split) {
    final u = (t / split).clamp(0.0, 1.0);
    // Smooth S-ramp so the funnel opens naturally with zero pop.
    final stretch = 0.5 * (1.0 - math.cos(math.pi * u));
    return (stretch: stretch, squash: 0.0);
  }
  final u = ((t - split) / (1.0 - split)).clamp(0.0, 1.0);
  // Gentle acceleration into the dock slot (macOS Genie suction feel).
  final squash = u * u * (2.2 - 1.2 * u);
  return (stretch: 1.0, squash: squash.clamp(0.0, 1.0));
}

/// Classic InOutSine funnel curve (`0.5 * (1 - cos(pi * u))`).
double genieFunnelCurve(double u) {
  final clamped = u.clamp(0.0, 1.0);
  return 0.5 * (1.0 - math.cos(math.pi * clamped));
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Computes seamless trapezoid strips for a Genie animation frame at progress
/// [t] (`0.0` = full window at [windowRect], `1.0` = fully swallowed into
/// [targetRect] on [edge]).
List<GenieSlice> computeGenieSlices({
  required GenieRect windowRect,
  required GenieRect targetRect,
  required GenieDockEdge edge,
  required double t,
  int sliceCount = 24,
}) {
  final count = sliceCount.clamp(6, 48);
  final phases = resolveGeniePhases(t);
  final stretch = phases.stretch;
  final squash = phases.squash;
  final out = <GenieSlice>[];

  switch (edge) {
    case GenieDockEdge.bottom:
      final distance = math.max(1.0, targetRect.bottom - windowRect.top);
      final span = _lerp(windowRect.height, distance, stretch);
      final slide = squash * distance;
      final clipLimit = targetRect.bottom;
      for (var i = 0; i < count; i++) {
        final v0 = i / count;
        final v1 = (i + 1) / count;
        var y0 = windowRect.top + v0 * span + slide;
        var y1 = windowRect.top + v1 * span + slide;
        if (y0 >= clipLimit) continue;
        var tv1 = v1;
        if (y1 > clipLimit) {
          final frac = (clipLimit - y0) / math.max(0.001, y1 - y0);
          tv1 = v0 + (v1 - v0) * frac.clamp(0.0, 1.0);
          y1 = clipLimit;
        }
        if (y1 - y0 < 0.25) continue;
        final s0 = stretch * genieFunnelCurve((y0 - windowRect.top) / distance);
        final s1 = stretch * genieFunnelCurve((y1 - windowRect.top) / distance);
        out.add(
          GenieSlice(
            texStart: v0,
            texEnd: tv1,
            mainStart: y0,
            mainEnd: y1,
            crossStart0: _lerp(windowRect.left, targetRect.left, s0),
            crossEnd0: _lerp(windowRect.right, targetRect.right, s0),
            crossStart1: _lerp(windowRect.left, targetRect.left, s1),
            crossEnd1: _lerp(windowRect.right, targetRect.right, s1),
            verticalAxis: true,
          ),
        );
      }

    case GenieDockEdge.top:
      final distance = math.max(1.0, windowRect.bottom - targetRect.top);
      final span = _lerp(windowRect.height, distance, stretch);
      final slide = squash * distance;
      final clipLimit = targetRect.top;
      final startTop = windowRect.bottom - span;
      for (var i = 0; i < count; i++) {
        final v0 = i / count;
        final v1 = (i + 1) / count;
        var y0 = startTop + v0 * span - slide;
        var y1 = startTop + v1 * span - slide;
        if (y1 <= clipLimit) continue;
        var tv0 = v0;
        if (y0 < clipLimit) {
          final frac = (clipLimit - y0) / math.max(0.001, y1 - y0);
          tv0 = v0 + (v1 - v0) * frac.clamp(0.0, 1.0);
          y0 = clipLimit;
        }
        if (y1 - y0 < 0.25) continue;
        final s0 =
            stretch * genieFunnelCurve((windowRect.bottom - y0) / distance);
        final s1 =
            stretch * genieFunnelCurve((windowRect.bottom - y1) / distance);
        out.add(
          GenieSlice(
            texStart: tv0,
            texEnd: v1,
            mainStart: y0,
            mainEnd: y1,
            crossStart0: _lerp(windowRect.left, targetRect.left, s0),
            crossEnd0: _lerp(windowRect.right, targetRect.right, s0),
            crossStart1: _lerp(windowRect.left, targetRect.left, s1),
            crossEnd1: _lerp(windowRect.right, targetRect.right, s1),
            verticalAxis: true,
          ),
        );
      }

    case GenieDockEdge.right:
      final distance = math.max(1.0, targetRect.right - windowRect.left);
      final span = _lerp(windowRect.width, distance, stretch);
      final slide = squash * distance;
      final clipLimit = targetRect.right;
      for (var i = 0; i < count; i++) {
        final u0 = i / count;
        final u1 = (i + 1) / count;
        var x0 = windowRect.left + u0 * span + slide;
        var x1 = windowRect.left + u1 * span + slide;
        if (x0 >= clipLimit) continue;
        var tu1 = u1;
        if (x1 > clipLimit) {
          final frac = (clipLimit - x0) / math.max(0.001, x1 - x0);
          tu1 = u0 + (u1 - u0) * frac.clamp(0.0, 1.0);
          x1 = clipLimit;
        }
        if (x1 - x0 < 0.25) continue;
        final s0 =
            stretch * genieFunnelCurve((x0 - windowRect.left) / distance);
        final s1 =
            stretch * genieFunnelCurve((x1 - windowRect.left) / distance);
        out.add(
          GenieSlice(
            texStart: u0,
            texEnd: tu1,
            mainStart: x0,
            mainEnd: x1,
            crossStart0: _lerp(windowRect.top, targetRect.top, s0),
            crossEnd0: _lerp(windowRect.bottom, targetRect.bottom, s0),
            crossStart1: _lerp(windowRect.top, targetRect.top, s1),
            crossEnd1: _lerp(windowRect.bottom, targetRect.bottom, s1),
            verticalAxis: false,
          ),
        );
      }

    case GenieDockEdge.left:
      final distance = math.max(1.0, windowRect.right - targetRect.left);
      final span = _lerp(windowRect.width, distance, stretch);
      final slide = squash * distance;
      final clipLimit = targetRect.left;
      final startLeft = windowRect.right - span;
      for (var i = 0; i < count; i++) {
        final u0 = i / count;
        final u1 = (i + 1) / count;
        var x0 = startLeft + u0 * span - slide;
        var x1 = startLeft + u1 * span - slide;
        if (x1 <= clipLimit) continue;
        var tu0 = u0;
        if (x0 < clipLimit) {
          final frac = (clipLimit - x0) / math.max(0.001, x1 - x0);
          tu0 = u0 + (u1 - u0) * frac.clamp(0.0, 1.0);
          x0 = clipLimit;
        }
        if (x1 - x0 < 0.25) continue;
        final s0 =
            stretch * genieFunnelCurve((windowRect.right - x0) / distance);
        final s1 =
            stretch * genieFunnelCurve((windowRect.right - x1) / distance);
        out.add(
          GenieSlice(
            texStart: tu0,
            texEnd: u1,
            mainStart: x0,
            mainEnd: x1,
            crossStart0: _lerp(windowRect.top, targetRect.top, s0),
            crossEnd0: _lerp(windowRect.bottom, targetRect.bottom, s0),
            crossStart1: _lerp(windowRect.top, targetRect.top, s1),
            crossEnd1: _lerp(windowRect.bottom, targetRect.bottom, s1),
            verticalAxis: false,
          ),
        );
      }
  }

  return out;
}

/// Computes an exact 4x4 column-major projective homography mapping source
/// rectangle `(0, 0) - (srcW, srcH)` directly onto a horizontal trapezoid
/// `(x0L, y0) -> (x0R, y0) -> (x1R, y1) -> (x1L, y1)`.
///
/// Adjacent Genie slices share exact edge vertices with zero seams or
/// stair-stepping.
List<double> computeHorizontalTrapezoidMatrix4({
  required double srcW,
  required double srcH,
  required double x0L,
  required double x0R,
  required double y0,
  required double x1L,
  required double x1R,
  required double y1,
}) {
  final sw = math.max(0.001, srcW);
  final sh = math.max(0.001, srcH);
  final w0 = math.max(0.5, x0R - x0L);
  final w1 = math.max(0.5, x1R - x1L);
  final r = w0 / w1;

  // Column-major 4x4 matrix where input (x, y, 0, 1) has u = x/sw, v = y/sh:
  // X' = x0L + (w0 / sw) * x + ((r * x1L - x0L) / sh) * y
  // Y' = y0                  + ((r * y1  - y0 ) / sh) * y
  // W' = 1                   + ((r - 1)         / sh) * y
  return <double>[
    w0 / sw, 0.0, 0.0, 0.0, // col 0
    (r * x1L - x0L) / sh, (r * y1 - y0) / sh, 0.0, (r - 1.0) / sh, // col 1
    0.0, 0.0, 1.0, 0.0, // col 2
    x0L, y0, 0.0, 1.0, // col 3
  ];
}

/// Computes an exact 4x4 column-major projective homography mapping source
/// rectangle `(0, 0) - (srcW, srcH)` onto a vertical trapezoid
/// `(x0, y0T) -> (x1, y1T) -> (x1, y1B) -> (x0, y0B)` (for left/right docks).
List<double> computeVerticalTrapezoidMatrix4({
  required double srcW,
  required double srcH,
  required double x0,
  required double y0T,
  required double y0B,
  required double x1,
  required double y1T,
  required double y1B,
}) {
  final sw = math.max(0.001, srcW);
  final sh = math.max(0.001, srcH);
  final h0 = math.max(0.5, y0B - y0T);
  final h1 = math.max(0.5, y1B - y1T);
  final r = h0 / h1;

  // Column-major 4x4 matrix where u = x/sw, v = y/sh:
  // X' = x0 + ((r * x1  - x0 ) / sw) * x
  // Y' = y0T + ((r * y1T - y0T) / sw) * x + (h0 / sh) * y
  // W' = 1  + ((r - 1)          / sw) * x
  return <double>[
    (r * x1 - x0) / sw, (r * y1T - y0T) / sw, 0.0, (r - 1.0) / sw, // col 0
    0.0, h0 / sh, 0.0, 0.0, // col 1
    0.0, 0.0, 1.0, 0.0, // col 2
    x0, y0T, 0.0, 1.0, // col 3
  ];
}

/// Interpolated rectangle and opacity for macOS Scale minimize effect.
({GenieRect rect, double opacity, double radius}) computeScaleMinimizeFrame({
  required GenieRect windowRect,
  required GenieRect targetRect,
  required double t,
}) {
  final clamped = t.clamp(0.0, 1.0);
  // Smooth easeInOutCubic trajectory.
  final eased = clamped < 0.5
      ? 4.0 * clamped * clamped * clamped
      : 1.0 - math.pow(-2.0 * clamped + 2.0, 3) / 2.0;
  final left = _lerp(windowRect.left, targetRect.left, eased);
  final top = _lerp(windowRect.top, targetRect.top, eased);
  final width = math.max(1.0, _lerp(windowRect.width, targetRect.width, eased));
  final height = math.max(
    1.0,
    _lerp(windowRect.height, targetRect.height, eased),
  );
  final opacity = clamped > 0.82
      ? (1.0 - (clamped - 0.82) / 0.18).clamp(0.0, 1.0)
      : 1.0;
  final radius = _lerp(12.0, 8.0, eased);
  return (
    rect: GenieRect(left, top, width, height),
    opacity: opacity,
    radius: radius,
  );
}
