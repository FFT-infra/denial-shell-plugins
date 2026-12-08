/// The arithmetic behind the kit's hand-driven controls: where a slider's
/// value sits under a pointer, how a switch decides which way to fall, and
/// how one progress value is cut into overlapping phases.
///
/// No Flutter import, so it runs as an ordinary Dart test.
library;

import 'dart:math' as math;

/// What one notch of a wheel moves a slider by.
const double sliderWheelStep = 0.05;

/// What one arrow key press moves a slider by.
const double sliderKeyStep = 1 / 16;

/// The value under a pointer at [dx] on a slider [width] wide whose knob is
/// [knob] wide. The knob's centre is the value, so the first and last half
/// knob of the track are already the ends.
double sliderValueAt(double dx, double width, double knob) {
  final run = width - knob;
  if (run <= 0) return 0;
  return ((dx - knob / 2) / run).clamp(0.0, 1.0).toDouble();
}

/// The knob's centre for [value], the inverse of [sliderValueAt].
double sliderCentreFor(double value, double width, double knob) =>
    knob / 2 + value.clamp(0.0, 1.0) * (width - knob);

/// [value] moved by [step] and held inside the track. There is no rubber
/// band: the ends are hard.
double sliderNudge(double value, double step) =>
    (value + step).clamp(0.0, 1.0).toDouble();

/// A switch knob's place, -1 off to 1 on, after a drag of [dx] across a
/// track whose knob can travel [travel].
double switchDragTo(double from, double dx, double travel) {
  if (travel <= 0) return from;
  return (from + dx / travel * 2).clamp(-1.0, 1.0).toDouble();
}

/// Which way a released switch falls: a flick faster than [fling] decides by
/// its direction, anything slower by the half the knob was let go in.
bool switchRelease({
  required double at,
  required double velocity,
  double fling = 200,
}) => velocity.abs() > fling ? velocity > 0 : at > 0;

/// The share of the stretch [from]..[to] that [progress] has covered, held
/// to 0..1. One spring can then drive several things that start and end at
/// different points of its travel, and an overshoot never leaves the range.
double kitPhase(double progress, double from, double to) {
  if (to <= from) return progress >= to ? 1 : 0;
  return ((progress - from) / (to - from)).clamp(0.0, 1.0).toDouble();
}

/// When a staggered item starts, as a share of the whole entrance: later
/// rows wait longer, columns a little, and nothing waits past [cap], so a
/// tall grid does not trail in.
double staggerDelay(int row, int col, {double cap = 0.36}) {
  final delay = row * 0.085 + col * 0.025;
  return delay > cap ? cap : delay;
}

/// What a scroll of ([dx], [dy]) pixels moves a slider by. Up and right
/// raise it. A wheel notch is worth [sliderWheelStep]; a touchpad's stream
/// of small deltas adds up to about the same over the same distance.
double sliderWheelDelta(double dx, double dy) {
  final along = dx.abs() > dy.abs() ? dx : -dy;
  if (along == 0) return 0;
  final share = (along.abs() / 50).clamp(0.1, 1.0);
  return (along > 0 ? 1 : -1) * sliderWheelStep * share;
}

/// What Escape or a press outside does to a panel with levels. A detail page
/// goes back first, an edit ends next, and only a panel at rest closes.
enum PanelBackStep { leaveDetail, endEditing, close }

PanelBackStep panelBackStep({required bool detail, required bool editing}) =>
    detail
    ? PanelBackStep.leaveDetail
    : editing
    ? PanelBackStep.endEditing
    : PanelBackStep.close;

/// The share of a track that has played, 0 when its length is unknown.
double mediaProgress(int positionMicros, int lengthMicros) {
  if (lengthMicros <= 0) return 0;
  return (positionMicros / lengthMicros).clamp(0.0, 1.0).toDouble();
}

/// Opacity of the Control Centre home grid during a floating [KitMorph]
/// transition from `0` (home) to `1` (detail); exits cleanly across
/// `0.04..0.38` so outgoing tiles never ghost behind the incoming subpage.
double kitFloatingHomeOpacity(double progress) =>
    (1 - kitPhase(progress, 0.04, 0.38)).clamp(0.0, 1.0);

/// Opacity of the morphing floating glass shell during a [KitMorph]
/// transition; rises immediately (`0.02..0.14`) and clears right before
/// docking onto its source tile.
double kitFloatingDetailShellOpacity(double progress) =>
    kitPhase(progress, 0.02, 0.14).clamp(0.0, 1.0);

/// Backdrop blur multiplier for the morphing floating glass shell during a
/// [KitMorph] transition; ramps across `0.04..0.28` while keeping a `0.06`
/// floor so the filter never snaps to opaque [KitMaterial.solid].
double kitFloatingDetailShellBlurScale(double progress) =>
    (0.06 + 0.94 * kitPhase(progress, 0.04, 0.28)).clamp(0.06, 1.0);

/// Opacity of the floating detail card's foreground content during a [KitMorph]
/// transition; enters cleanly across `0.32..0.82` after the home grid clears
/// to eliminate cross-fade ghosting.
double kitFloatingDetailOpacity(double progress) =>
    kitPhase(progress, 0.32, 0.82).clamp(0.0, 1.0);

/// Evaluates a standard CSS/Flutter cubic-bezier easing curve `(p1x, p1y, p2x, p2y)`
/// at normalized time [t] in `0..1` without importing `dart:ui` or `flutter`.
double _cubicBezier(double a, double b, double c, double d, double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  double sampleX(double s) {
    final u = 1 - s;
    return 3 * u * u * s * a + 3 * u * s * s * c + s * s * s;
  }

  double sampleY(double s) {
    final u = 1 - s;
    return 3 * u * u * s * b + 3 * u * s * s * d + s * s * s;
  }

  var lo = 0.0;
  var hi = 1.0;
  var mid = 0.5;
  for (var i = 0; i < 18; i++) {
    mid = 0.5 * (lo + hi);
    if (sampleX(mid) < t) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return sampleY(mid).clamp(0.0, 1.0);
}

double _easeOutCubic(double t) => _cubicBezier(0.215, 0.61, 0.355, 1.0, t);
double _easeInOutCubic(double t) => _cubicBezier(0.645, 0.045, 0.355, 1.0, t);

/// Resolved per-channel transition multipliers for a glass panel frame.
///
/// Kept pure-Dart so open/close/prewarm invariants are verified by CI tests.
({
  bool visible,
  double blur,
  double effect,
  double color,
  double rim,
  double fill,
  double outerShadow,
  double content,
  double focusSigma,
  double fadeProgress,
})
kitGlassTransitionAlphas({
  required double alpha,
  required bool condensing,
  required bool closing,
  required bool condenseOpen,
  required bool opticalWave,
  required double fadeFocusBlur,
}) {
  if (alpha <= 0.002) {
    return (
      visible: false,
      blur: 0.0,
      effect: 0.0,
      color: 0.0,
      rim: 0.0,
      fill: 0.0,
      outerShadow: 0.0,
      content: 0.0,
      focusSigma: 0.0,
      fadeProgress: 0.0,
    );
  }
  final fading = alpha < 0.999;
  if (!fading) {
    return (
      visible: true,
      blur: 1.0,
      effect: 1.0,
      color: 1.0,
      rim: 1.0,
      fill: 1.0,
      outerShadow: 1.0,
      content: 1.0,
      focusSigma: 0.0,
      fadeProgress: 1.0,
    );
  }
  if (alpha <= 0.008) {
    // Frame 0 pre-warm floor: mounts ClipRRect + BackdropFilter + KitSdfSurface
    // with imperceptible sub-pixel blur so shaders & glyphs warm cleanly with
    // zero visible white/blurred flash before Frame 1 begins ticking.
    return (
      visible: true,
      blur: 0.004,
      effect: 0.0,
      color: 0.0,
      rim: 0.0,
      fill: 0.0,
      outerShadow: 0.0,
      content: (!closing && condenseOpen) ? 0.004 : 0.0,
      focusSigma: 0.0,
      fadeProgress: 0.0,
    );
  }
  final t = ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
  if (condensing) {
    // Calibrated to 120fps macOS Control Centre open telemetry:
    // optical blur, refractive lens, and Stagecraft tonal darkening lead
    // together while fill & glyphs bloom right behind so no bleached white
    // silhouette or empty shell stalls early frames.
    final blurLead = _easeOutCubic(kitPhase(t, 0.0, 0.18));
    final blurAlpha = 0.86 * blurLead + 0.14 * kitPhase(t, 0.18, 1.0);
    final body = _easeOutCubic(kitPhase(t, 0.03, 0.80));
    final lensLead = _easeOutCubic(kitPhase(t, 0.0, 0.18));
    final effectAlpha = 0.46 * lensLead + 0.54 * body;
    final colorAlpha = 0.56 * blurLead + 0.44 * body;
    final contentAlpha = _easeOutCubic(kitPhase(t, 0.04, 0.82));
    final rem = (1.0 - t).clamp(0.0, 1.0);
    final focus = opticalWave && contentAlpha > 0.002
        ? fadeFocusBlur * math.pow(rem, 1.15).toDouble()
        : 0.0;
    return (
      visible: true,
      blur: blurAlpha,
      effect: effectAlpha,
      color: colorAlpha,
      rim: _easeOutCubic(kitPhase(t, 0.08, 0.84)),
      fill: body,
      outerShadow: body * body,
      content: contentAlpha,
      focusSigma: focus,
      fadeProgress: colorAlpha,
    );
  }
  if (closing) {
    // macOS close: blur radius, lens, color, fill, rim and ink dissolve in
    // lockstep along the exit curve so neither popovers nor Control Centre
    // leave a lingering full-blur ghost before unmount.
    final drop = _easeInOutCubic(t);
    return (
      visible: true,
      blur: drop,
      effect: drop,
      color: drop,
      rim: drop,
      fill: drop,
      outerShadow: drop * drop,
      content: drop,
      focusSigma: 0.0,
      fadeProgress: t,
    );
  }
  if (!opticalWave) {
    return (
      visible: true,
      blur: math.pow(t, 0.78).toDouble(),
      effect: t,
      color: t,
      rim: t,
      fill: t,
      outerShadow: t * t,
      content: t,
      focusSigma: 0.0,
      fadeProgress: t,
    );
  }
  final contentAlpha = ((t - 0.04) / 0.96).clamp(0.0, 1.0);
  return (
    visible: true,
    blur: math.pow(t, 0.72).toDouble(),
    effect: t,
    color: t,
    rim: t,
    fill: t,
    outerShadow: t * t,
    content: contentAlpha,
    focusSigma: contentAlpha <= 0.002
        ? 0.0
        : fadeFocusBlur * math.pow(1.0 - t, 1.15).toDouble(),
    fadeProgress: t,
  );
}

/// Computes foreground pointer-sheen and specular rim boost parameters from
/// continuous [hover] (`0..1`) and [press] (`0..1`) states so hover tracking
/// illuminates glass without reconfiguring BackdropFilter uniforms.
({
  double centerAlpha,
  double midAlpha,
  double radius,
  double rimAlphaBoost,
  double rimTailBoost,
  double rimReachBoost,
  double originX,
  double originY,
})
kitGlassPointerSheen({
  required double hover,
  required double press,
  double hoverX = 0.0,
  double hoverY = 0.0,
  double pressX = 0.0,
  double pressY = 0.0,
  bool darken = false,
}) {
  final h = hover.clamp(0.0, 1.0).toDouble();
  final p = press.clamp(0.0, 1.0).toDouble();
  final double centerAlpha = darken
      ? (0.065 * h + 0.12 * p * (1.0 - 0.45 * h)).clamp(0.0, 0.14).toDouble()
      : (0.14 * h + 0.16 * p * (1.0 - 0.5 * h)).clamp(0.0, 0.22).toDouble();
  final double midAlpha = darken
      ? (0.032 * h + 0.06 * p * (1.0 - 0.45 * h)).clamp(0.0, 0.07).toDouble()
      : (0.045 * h + 0.055 * p * (1.0 - 0.5 * h)).clamp(0.0, 0.075).toDouble();
  final double radius = 0.92 + 0.14 * h + 0.26 * p;
  final double rimAlphaBoost = darken ? 0.0 : 0.08 * h + 0.14 * p;
  final double rimTailBoost = darken ? 0.0 : 0.025 * h + 0.04 * p;
  final double rimReachBoost = darken ? 0.0 : 1.2 * h + 2.0 * p;
  final double originX;
  final double originY;
  if (p > 0.001 && h > 0.001) {
    originX = (hoverX + (pressX - hoverX) * p).clamp(-1.0, 1.0).toDouble();
    originY = (hoverY + (pressY - hoverY) * p).clamp(-1.0, 1.0).toDouble();
  } else if (p > 0.001) {
    originX = pressX.clamp(-1.0, 1.0).toDouble();
    originY = pressY.clamp(-1.0, 1.0).toDouble();
  } else {
    originX = hoverX.clamp(-1.0, 1.0).toDouble();
    originY = hoverY.clamp(-1.0, 1.0).toDouble();
  }
  return (
    centerAlpha: centerAlpha,
    midAlpha: midAlpha,
    radius: radius,
    rimAlphaBoost: rimAlphaBoost,
    rimTailBoost: rimTailBoost,
    rimReachBoost: rimReachBoost,
    originX: originX,
    originY: originY,
  );
}

/// Whether [KitSwitch]'s travelling lens glass should be active because the
/// knob is crossing the track after a tap or programmatic flip.
bool kitSwitchTravelGlassActive({
  required double position,
  required double target,
  bool dragging = false,
  double threshold = 0.08,
}) => !dragging && (position - target).abs() > threshold;

/// Combines pointer-hold glass [held] and tap-travel glass [travelGlass].
double kitSwitchBlendedGlass({
  required double held,
  required double travelGlass,
}) => math.max(held.clamp(0.0, 1.0), travelGlass.clamp(0.0, 1.0)).toDouble();

/// Maps horizontal pointer drag speed (px/s) on [KitSlider] to a normalized
/// `0..1` velocity stretch target.
double kitSliderVelocityStretchTarget(double speedPxPerSec) {
  if (!speedPxPerSec.isFinite || speedPxPerSec <= 120.0) return 0.0;
  return ((speedPxPerSec - 120.0) / 1100.0).clamp(0.0, 1.0).toDouble();
}

/// Applies restrained `+8%` width / `-4%` height horizontal motion stretch to
/// [KitSlider]'s capsule glass dome during rapid drags.
({double width, double height}) kitSliderStretchedSize({
  required double baseWidth,
  required double baseHeight,
  required double velStretch,
}) {
  final s = velStretch.clamp(0.0, 1.0).toDouble();
  return (
    width: baseWidth * (1.0 + 0.08 * s),
    height: baseHeight * (1.0 - 0.04 * s),
  );
}

/// Scale lift (`1.03x`) and glass tint factor (`0x18ffffff`) for
/// [KitSegmentedControl]'s sliding pill while moving or dragging.
({double scaleX, double scaleY, double glassTint}) kitSegmentedPillMotion(
  double lift,
) {
  final l = lift.clamp(0.0, 1.0).toDouble();
  return (scaleX: 1.0 + 0.03 * l, scaleY: 1.0 + 0.03 * l, glassTint: l);
}

/// Whether [MacAlertLayout] should stack [actionWidths] vertically as
/// full-width capsules instead of keeping a compact right-aligned row.
bool shouldStackAlertActions({
  required double availableWidth,
  required List<double> actionWidths,
  double spacing = 10.0,
  double compactShare = 0.85,
}) {
  if (actionWidths.length <= 1) return false;
  if (actionWidths.length >= 3) return true;
  final total =
      actionWidths.fold<double>(0.0, (sum, w) => sum + w) +
      spacing * (actionWidths.length - 1);
  return total > availableWidth * compactShare;
}
