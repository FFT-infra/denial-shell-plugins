import 'dart:math' as math;

import 'package:denial_shell_kit/kit_cached_vector.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/widgets.dart';

import 'bar_icons.dart';

/// The two-switch Control Centre mark macOS 27 draws in the menu bar.
///
/// Custom Control Centre toggle glyph: a hollow pill with its knob on the left, over a solid pill
/// whose knob is punched out on the right. Drawn at 18 × 18 like the reference
/// and scaled to whatever the caller asks for.
class ControlCentreGlyph extends StatelessWidget {
  const ControlCentreGlyph({
    required this.size,
    required this.color,
    super.key,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    return KitCachedVector(
      cacheKey: ('cc_glyph', color.toARGB32(), (weight * 100).round()),
      width: size,
      height: size,
      painter: _ControlCentrePainter(color, weight),
    );
  }
}

class _ControlCentrePainter extends CustomPainter {
  const _ControlCentrePainter(this.color, this.weight);

  final Color color;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 18;
    canvas.scale(unit);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 * weight;
    final fill = Paint()..color = color;

    // Top: outline pill with the knob filled on the left.
    canvas.drawRRect(
      RRect.fromLTRBR(1.55, 1.55, 16.45, 7.05, const Radius.circular(2.75)),
      stroke,
    );
    canvas.drawCircle(const Offset(4.5, 4.3), 1.95, fill);

    // Bottom: solid pill with the knob carved out analytically so Impeller
    // skips an offscreen saveLayer pass on every draw.
    final lower = RRect.fromLTRBR(
      0.9,
      10.3,
      17.1,
      17.1,
      const Radius.circular(3.4),
    );
    final pillPath = Path()..addRRect(lower);
    final knobCutout = Path()
      ..addOval(Rect.fromCircle(center: const Offset(13.5, 13.7), radius: 2.3));
    final carved = Path.combine(PathOperation.difference, pillPath, knobCutout);
    canvas.drawPath(carved, fill);
  }

  @override
  bool shouldRepaint(_ControlCentrePainter old) =>
      old.color != color || old.weight != weight;
}

/// The Wi-Fi mark at three signal strengths.
///
/// Custom stepped Wi-Fi arc painter for consistent subpixel weight since SF Symbols has no
/// strength-dependent variant in the icon font. This ports that shape: three
/// arcs over a dot, with the weakest strength dropping the outer arc.
class WifiGlyph extends StatelessWidget {
  const WifiGlyph({
    required this.size,
    required this.color,
    this.strength = 3,
    super.key,
  });

  final double size;
  final Color color;

  /// 0..3 arcs drawn, weakest first.
  final int strength;

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    final bars = strength.clamp(0, 3);
    return KitCachedVector(
      cacheKey: ('wifi_glyph', color.toARGB32(), bars, (weight * 100).round()),
      width: size * 17 / 13,
      height: size,
      painter: _WifiPainter(color, bars, weight),
    );
  }
}

class _WifiPainter extends CustomPainter {
  const _WifiPainter(this.color, this.strength, this.weight);

  final Color color;
  final int strength;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 13;
    canvas.scale(unit);
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65 * weight
      ..strokeCap = StrokeCap.round;
    final dimPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65 * weight
      ..strokeCap = StrokeCap.round;
    const centre = Offset(8.5, 11.4);
    // Radii from the innermost arc out, tuned to macOS 90-degree SF Symbol fan.
    const radii = <double>[3.2, 6.1, 9.0];
    for (var index = 0; index < radii.length; index++) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: radii[index]),
        math.pi * 1.25,
        math.pi * 0.50,
        false,
        index < strength ? activePaint : dimPaint,
      );
    }
    canvas.drawCircle(centre, 1.32, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WifiPainter old) =>
      old.color != color || old.strength != strength || old.weight != weight;
}

/// The interlocking chain-link mark macOS draws for Personal Hotspot rows.
class PersonalHotspotGlyph extends StatelessWidget {
  const PersonalHotspotGlyph({
    required this.size,
    required this.color,
    super.key,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    return KitCachedVector(
      cacheKey: ('hotspot_glyph', color.toARGB32(), (weight * 100).round()),
      width: size * 18 / 14,
      height: size,
      painter: _PersonalHotspotPainter(color, weight),
    );
  }
}

class _PersonalHotspotPainter extends CustomPainter {
  const _PersonalHotspotPainter(this.color, this.weight);

  final Color color;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 14;
    canvas.scale(unit);

    final strokeWidth = 1.45 * weight;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final clearHole = Paint()..blendMode = BlendMode.clear;
    final gapRadius = strokeWidth * 1.15;

    final leftLink = RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.2, 4.4, 9.2, 5.4),
      const Radius.circular(2.7),
    );
    final rightLink = RRect.fromRectAndRadius(
      const Rect.fromLTWH(7.6, 4.4, 9.2, 5.4),
      const Radius.circular(2.7),
    );

    canvas.saveLayer(const Rect.fromLTWH(0, 0, 18, 14), Paint());
    canvas.translate(9, 7);
    canvas.rotate(-0.35);
    canvas.translate(-9, -7);

    // Interlocking weave: right link crosses over at bottom (9.0, 9.47),
    // left link crosses over at top (9.0, 4.73).
    canvas.drawRRect(leftLink, stroke);
    canvas.drawCircle(const Offset(9.0, 9.47), gapRadius, clearHole);
    canvas.drawRRect(rightLink, stroke);
    canvas.drawCircle(const Offset(9.0, 4.73), gapRadius, clearHole);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(7.7, 7.1), radius: 2.7),
      -math.pi * 0.45,
      math.pi * 0.35,
      false,
      stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PersonalHotspotPainter old) =>
      old.color != color || old.weight != weight;
}

/// Maps normalized volume (`0.0..1.0`) to the number of lit SF-Symbol wave
/// arcs (`0` when muted, `1..3` otherwise).
int volumeWaveCount(double volume, {required bool muted}) {
  if (muted || volume <= 0.001) return 0;
  if (volume <= 0.335) return 1;
  if (volume <= 0.665) return 2;
  return 3;
}

/// Low-level vector painter for macOS 26 Tahoe's `speaker.wave.3.fill` and
/// `speaker.slash.fill` SF Symbols with per-layer animation hooks:
/// - Independent per-arc opacity (`variableValue`: active `1.0`, dim `0.34`)
/// - Independent per-arc radial ripple pulse when stepping up tiers
/// - Midpoint-outward arc `drawOn` (`· · ·` -> `) ) )`)
/// - Center-split outward arc `drawOff` (`) ) )` -> `: :` -> `· ·`)
/// - Continuous horizontal speaker glide (`speakerShiftX`) for Magic Replace
/// - Diagonal slash `drawOn` / `drawOff` with analytic transparent knockout gap
class VolumeGlyphPainter extends CustomPainter {
  const VolumeGlyphPainter({
    required this.color,
    required this.weight,
    this.speakerScale = 1.0,
    this.speakerOpacity = 1.0,
    this.speakerShiftX = 0.0,
    this.waveAlphas = const <double>[1.0, 0.34, 0.34],
    this.waveDrawOn = const <double>[1.0, 1.0, 1.0],
    this.waveErase = const <double>[0.0, 0.0, 0.0],
    this.wavePulse = const <double>[0.0, 0.0, 0.0],
    this.slashStart = 0.0,
    this.slashEnd = 0.0,
    this.showWaves = true,
  });

  final Color color;
  final double weight;
  final double speakerScale;
  final double speakerOpacity;
  final double speakerShiftX;
  final List<double> waveAlphas;
  final List<double> waveDrawOn;
  final List<double> waveErase;
  final List<double> wavePulse;
  final double slashStart;
  final double slashEnd;
  final bool showWaves;

  static const double _designW = 21.0;
  static const double _designH = 14.0;
  static const double _cy = 7.0;
  static const Offset _waveCenter = Offset(6.4, _cy);
  static const List<double> _waveRadii = <double>[5.0, 8.1, 11.2];
  static const List<double> _waveHalfAngles = <double>[0.58, 0.56, 0.53];
  static const Offset _slashP0 = Offset(4.5, 1.15);
  static const Offset _slashP1 = Offset(15.0, 12.85);

  static Path _buildSpeakerPath(double shiftX, double scale) {
    // Optical SF Symbols `speaker.fill` silhouette: slightly fuller left box
    // with softened inner elbow curves so 16px rendering matches Apple's
    // optical font geometry.
    final base = Path()
      ..moveTo(1.85 + shiftX, 4.10)
      ..lineTo(3.65 + shiftX, 4.10)
      ..quadraticBezierTo(4.20 + shiftX, 4.10, 4.65 + shiftX, 3.75)
      ..lineTo(8.05 + shiftX, 1.35)
      ..quadraticBezierTo(8.95 + shiftX, 0.75, 8.95 + shiftX, 1.85)
      ..lineTo(8.95 + shiftX, 12.15)
      ..quadraticBezierTo(8.95 + shiftX, 13.25, 8.05 + shiftX, 12.65)
      ..lineTo(4.65 + shiftX, 10.25)
      ..quadraticBezierTo(4.20 + shiftX, 9.90, 3.65 + shiftX, 9.90)
      ..lineTo(1.85 + shiftX, 9.90)
      ..quadraticBezierTo(0.65 + shiftX, 9.90, 0.65 + shiftX, 8.65)
      ..lineTo(0.65 + shiftX, 5.35)
      ..quadraticBezierTo(0.65 + shiftX, 4.10, 1.85 + shiftX, 4.10)
      ..close();
    if ((scale - 1.0).abs() < 0.001) return base;
    final cx = 4.9 + shiftX;
    final m = Matrix4.identity()
      ..translateByDouble(cx, _cy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -_cy, 0, 1);
    return base.transform(m.storage);
  }

  static Path _capsulePath(Offset a, Offset b, double r) {
    final p = Path()..addOval(Rect.fromCircle(center: a, radius: r));
    final d = b - a;
    final len = d.distance;
    if (len < 0.001) return p;
    p.addOval(Rect.fromCircle(center: b, radius: r));
    final nx = -d.dy / len * r;
    final ny = d.dx / len * r;
    final quad = Path()
      ..moveTo(a.dx + nx, a.dy + ny)
      ..lineTo(b.dx + nx, b.dy + ny)
      ..lineTo(b.dx - nx, b.dy - ny)
      ..lineTo(a.dx - nx, a.dy - ny)
      ..close();
    return Path.combine(PathOperation.union, p, quad);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final unit = math.min(size.height / _designH, size.width / _designW);
    final ox = (size.width - _designW * unit) / 2;
    final oy = (size.height - _designH * unit) / 2;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(unit);

    final sw = 1.44 * weight;
    final hasSlash = slashEnd - slashStart > 0.002;
    final slashA = Offset.lerp(_slashP0, _slashP1, slashStart.clamp(0.0, 1.0))!;
    final slashB = Offset.lerp(_slashP0, _slashP1, slashEnd.clamp(0.0, 1.0))!;

    // 1. Speaker body (carved analytically by the slash knockout when muting).
    if (speakerOpacity > 0.01 && speakerScale > 0.02) {
      var speaker = _buildSpeakerPath(speakerShiftX, speakerScale);
      if (hasSlash) {
        final knockout = _capsulePath(slashA, slashB, sw * 0.5 + 1.15);
        speaker = Path.combine(PathOperation.difference, speaker, knockout);
      }
      canvas.drawPath(
        speaker,
        Paint()..color = color.withValues(alpha: color.a * speakerOpacity),
      );
    }

    // 2. Three concentric variable-color sound wave arcs.
    if (showWaves) {
      for (var i = 0; i < 3; i++) {
        final baseAlpha = i < waveAlphas.length ? waveAlphas[i] : 0.0;
        final drawOn = (i < waveDrawOn.length ? waveDrawOn[i] : 1.0)
            .clamp(0.0, 1.12);
        final erase = (i < waveErase.length ? waveErase[i] : 0.0)
            .clamp(0.0, 1.0);
        final pulse = i < wavePulse.length ? wavePulse[i] : 0.0;
        if (baseAlpha <= 0.01 || drawOn <= 0.001 || erase >= 0.999) continue;

        final fadeTail = erase > 0.72
            ? ((1.0 - erase) / 0.28).clamp(0.0, 1.0)
            : 1.0;
        final drawFade = drawOn < 0.14
            ? (drawOn / 0.14).clamp(0.0, 1.0)
            : 1.0;
        final effectiveAlpha = color.a * baseAlpha * fadeTail * drawFade;
        if (effectiveAlpha <= 0.005) continue;

        final arcPaint = Paint()
          ..color = color.withValues(alpha: effectiveAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw * (1.0 + pulse * 0.08)
          ..strokeCap = StrokeCap.round;

        final radius = _waveRadii[i] + pulse * 0.55;
        final rect = Rect.fromCircle(
          center: Offset(_waveCenter.dx + speakerShiftX * 0.35, _waveCenter.dy),
          radius: radius,
        );
        final half = _waveHalfAngles[i];

        if (erase <= 0.001) {
          // Draw-on: expand symmetrically outward from arc midpoint with subtle
          // spring overshoot when drawOn > 1.0.
          final sweep = math.max(0.002, 2 * half * drawOn);
          canvas.drawArc(rect, -sweep / 2, sweep, false, arcPaint);
        } else {
          // Draw-off: split from midpoint outward into shrinking top & bottom tips.
          final rem = (1.0 - erase).clamp(0.0, 1.0);
          final tipSweep = math.max(0.002, half * rem);
          canvas.drawArc(rect, -half, tipSweep, false, arcPaint);
          canvas.drawArc(rect, half - tipSweep, tipSweep, false, arcPaint);
        }
      }
    }

    // 3. Diagonal mute slash stroke (drawn top-left -> bottom-right).
    if (hasSlash) {
      final segLen = (slashEnd - slashStart).clamp(0.0, 1.0);
      final slashAlpha = segLen < 0.06
          ? (segLen / 0.06).clamp(0.0, 1.0)
          : 1.0;
      final slashPaint = Paint()
        ..color = color.withValues(alpha: color.a * slashAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(slashA, slashB, slashPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(VolumeGlyphPainter old) {
    if (old.color != color ||
        old.weight != weight ||
        old.speakerScale != speakerScale ||
        old.speakerOpacity != speakerOpacity ||
        old.speakerShiftX != speakerShiftX ||
        old.slashStart != slashStart ||
        old.slashEnd != slashEnd ||
        old.showWaves != showWaves) {
      return true;
    }
    for (var i = 0; i < 3; i++) {
      if (old.waveAlphas[i] != waveAlphas[i] ||
          old.waveDrawOn[i] != waveDrawOn[i] ||
          old.waveErase[i] != waveErase[i] ||
          old.wavePulse[i] != wavePulse[i]) {
        return true;
      }
    }
    return false;
  }
}

/// Smoothly computes `(speakerScale, speakerOpacity, shiftX, waveDrawOn,
/// waveErase, slashStart, slashEnd)` for SF Symbols 6 Magic Replace, appear,
/// and disappear poses — zero blank gap, continuous in-place speaker glide.
class _VolumeLayerPose {
  const _VolumeLayerPose({
    required this.speakerScale,
    required this.speakerOpacity,
    required this.shiftX,
    required this.waveDrawOn,
    required this.waveErase,
    required this.slashStart,
    required this.slashEnd,
  });

  final double speakerScale;
  final double speakerOpacity;
  final double shiftX;
  final List<double> waveDrawOn;
  final List<double> waveErase;
  final double slashStart;
  final double slashEnd;

  static double _seg(double t, double a, double b, [Curve curve = Curves.linear]) {
    if (t <= a) return 0.0;
    if (t >= b) return 1.0;
    return curve.transform((t - a) / (b - a));
  }

  /// Apple SF Symbols 6 damped spring curve (`ζ ≈ 0.78`, restrained ~2.2%
  /// micro-overshoot — crisp and authoritative at 16px).
  static double _springPop(double t) {
    if (t <= 0) return 0.0;
    if (t >= 1) return 1.0;
    return 1.0 - math.exp(-6.5 * t) * math.cos(t * math.pi * 1.32);
  }

  /// Steady state (no enter/exit/mute transition active).
  factory _VolumeLayerPose.steady({
    required bool muted,
    required bool showWaves,
  }) => _VolumeLayerPose(
    speakerScale: 1.0,
    speakerOpacity: 1.0,
    shiftX: (muted || !showWaves) ? 4.2 : 0.0,
    waveDrawOn: muted || !showWaves
        ? const <double>[0.0, 0.0, 0.0]
        : const <double>[1.0, 1.0, 1.0],
    waveErase: const <double>[0.0, 0.0, 0.0],
    slashStart: 0.0,
    slashEnd: muted ? 1.0 : 0.0,
  );

  /// Continuous SF Symbols Magic Replace between unmuted waves and muted slash.
  ///
  /// The speaker body NEVER disappears — it glides horizontally in place while
  /// the outgoing layer (waves or slash) overlaps smoothly with the incoming
  /// layer, eliminating any blank-frame flash.
  factory _VolumeLayerPose.magicMute({
    required double t,
    required bool toMuted,
    required bool showWaves,
  }) {
    if (toMuted) {
      final glide = _seg(t, 0.04, 0.64, Curves.easeOutCubic);
      final shiftX = showWaves ? 4.2 * glide : 4.2;
      // Subtle tactile weight settle as the diagonal slash carves across.
      final dip = math.sin(_seg(t, 0.14, 0.76) * math.pi);
      final scale = 1.0 - 0.045 * dip;
      return _VolumeLayerPose(
        speakerScale: scale,
        speakerOpacity: 1.0,
        shiftX: shiftX,
        waveDrawOn: showWaves
            ? const <double>[1.0, 1.0, 1.0]
            : const <double>[0.0, 0.0, 0.0],
        waveErase: showWaves
            ? <double>[
                _seg(t, 0.00, 0.34, Curves.easeInOutCubic),
                _seg(t, 0.05, 0.40, Curves.easeInOutCubic),
                _seg(t, 0.10, 0.46, Curves.easeInOutCubic),
              ]
            : const <double>[0.0, 0.0, 0.0],
        // Slash snaps crisply across (Apple Pencil-style easeOutQuart).
        slashStart: 0.0,
        slashEnd: _seg(t, 0.14, 0.90, Curves.easeOutQuart),
      );
    }

    // Muted -> Unmuted: speaker glides back left while slash zips out and the
    // 3 wave arcs ripple out from midpoint dots with crisp damped spring.
    final glide = _seg(t, 0.10, 0.66, Curves.easeOutCubic);
    final shiftX = showWaves ? 4.2 * (1.0 - glide) : 4.2;
    final pop = math.sin(_seg(t, 0.22, 0.80) * math.pi);
    final scale = 1.0 + 0.035 * pop;
    return _VolumeLayerPose(
      speakerScale: scale,
      speakerOpacity: 1.0,
      shiftX: shiftX,
      waveDrawOn: showWaves
          ? <double>[
              _springPop(_seg(t, 0.22, 0.74)),
              _springPop(_seg(t, 0.32, 0.87)),
              _springPop(_seg(t, 0.42, 1.00)),
            ]
          : const <double>[0.0, 0.0, 0.0],
      waveErase: const <double>[0.0, 0.0, 0.0],
      slashStart: _seg(t, 0.00, 0.40, Curves.easeInOutCubic),
      slashEnd: 1.0,
    );
  }

  /// SF Symbols `appear` (`drawOn` with damped spring bloom and inner->outer
  /// wave ripple).
  factory _VolumeLayerPose.entering({
    required double t,
    required bool muted,
    required bool showWaves,
  }) {
    final sT = _springPop(_seg(t, 0.0, 0.72));
    final speakerScale = 0.56 + 0.44 * sT;
    final speakerOpacity = _seg(t, 0.0, 0.26, Curves.easeOut);
    if (muted) {
      return _VolumeLayerPose(
        speakerScale: speakerScale,
        speakerOpacity: speakerOpacity,
        shiftX: 4.2,
        waveDrawOn: const <double>[0.0, 0.0, 0.0],
        waveErase: const <double>[0.0, 0.0, 0.0],
        slashStart: 0.0,
        slashEnd: _seg(t, 0.08, 1.0, Curves.easeOutCubic),
      );
    }
    return _VolumeLayerPose(
      speakerScale: speakerScale,
      speakerOpacity: speakerOpacity,
      shiftX: showWaves ? 0.0 : 4.2,
      waveDrawOn: showWaves
          ? <double>[
              _springPop(_seg(t, 0.08, 0.76)),
              _springPop(_seg(t, 0.18, 0.88)),
              _springPop(_seg(t, 0.28, 1.00)),
            ]
          : const <double>[0.0, 0.0, 0.0],
      waveErase: const <double>[0.0, 0.0, 0.0],
      slashStart: 0.0,
      slashEnd: 0.0,
    );
  }

  /// SF Symbols `disappear` (`drawOff`: waves split from center outward, or
  /// speaker shrinks while diagonal slash zips top-left -> bottom-right).
  factory _VolumeLayerPose.exiting({
    required double t,
    required bool muted,
    required bool showWaves,
  }) {
    if (muted) {
      final sp = _seg(t, 0.0, 0.52, Curves.easeInCubic);
      return _VolumeLayerPose(
        speakerScale: 1.0 - 0.48 * sp,
        speakerOpacity: 1.0 - _seg(t, 0.16, 0.52, Curves.easeIn),
        shiftX: 4.2,
        waveDrawOn: const <double>[0.0, 0.0, 0.0],
        waveErase: const <double>[0.0, 0.0, 0.0],
        slashStart: _seg(t, 0.12, 1.0, Curves.easeInOutCubic),
        slashEnd: 1.0,
      );
    }
    final sp = _seg(t, 0.26, 0.92, Curves.easeInCubic);
    return _VolumeLayerPose(
      speakerScale: 1.0 - 0.48 * sp,
      speakerOpacity: 1.0 - _seg(t, 0.48, 0.92, Curves.easeIn),
      shiftX: showWaves ? 0.0 : 4.2,
      waveDrawOn: showWaves
          ? const <double>[1.0, 1.0, 1.0]
          : const <double>[0.0, 0.0, 0.0],
      waveErase: showWaves
          ? <double>[
              _seg(t, 0.00, 0.78, Curves.easeInOutCubic),
              _seg(t, 0.08, 0.89, Curves.easeInOutCubic),
              _seg(t, 0.16, 1.00, Curves.easeInOutCubic),
            ]
          : const <double>[0.0, 0.0, 0.0],
      slashStart: 0.0,
      slashEnd: 0.0,
    );
  }
}

/// Animated macOS 26 Tahoe speaker glyph with SF-Symbols variable-color wave
/// fading (`1.0` active vs `0.34` dim), subtle upward tier ripple pulse, and
/// continuous Magic Replace mute/unmute transitions (zero blank-frame gap).
class AnimatedVolumeGlyph extends StatefulWidget {
  const AnimatedVolumeGlyph({
    required this.volume,
    required this.muted,
    required this.size,
    required this.color,
    this.showWaves = true,
    super.key,
  });

  final double volume;
  final bool muted;
  final double size;
  final Color color;
  final bool showWaves;

  @override
  State<AnimatedVolumeGlyph> createState() => _AnimatedVolumeGlyphState();
}

class _AnimatedVolumeGlyphState extends State<AnimatedVolumeGlyph>
    with TickerProviderStateMixin {
  static const double _dimAlpha = 0.34;

  late final AnimationController _waveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 165),
  );
  late final AnimationController _muteController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  late List<double> _waveFrom;
  late List<double> _waveTo;
  int _pulsingWave = -1;
  late int _lastActiveCount;
  late bool _shownMuted;
  bool _transitioningToMuted = false;

  bool get _effectiveMuted => widget.muted || widget.volume <= 0.001;

  List<double> _alphasFor(double volume, bool muted) {
    final active = volumeWaveCount(volume, muted: muted);
    return <double>[
      active >= 1 ? 1.0 : _dimAlpha,
      active >= 2 ? 1.0 : _dimAlpha,
      active >= 3 ? 1.0 : _dimAlpha,
    ];
  }

  List<double> _currentWaveAlphas() {
    final t = Curves.easeOutCubic.transform(_waveController.value);
    return <double>[
      _waveFrom[0] + (_waveTo[0] - _waveFrom[0]) * t,
      _waveFrom[1] + (_waveTo[1] - _waveFrom[1]) * t,
      _waveFrom[2] + (_waveTo[2] - _waveFrom[2]) * t,
    ];
  }

  List<double> _currentWavePulses() {
    if (_pulsingWave < 0 || _waveController.value >= 0.999) {
      return const <double>[0.0, 0.0, 0.0];
    }
    final env = math.sin(_waveController.value * math.pi);
    return <double>[
      _pulsingWave == 0 ? env : 0.0,
      _pulsingWave == 1 ? env : 0.0,
      _pulsingWave == 2 ? env : 0.0,
    ];
  }

  @override
  void initState() {
    super.initState();
    _shownMuted = _effectiveMuted;
    _lastActiveCount = volumeWaveCount(widget.volume, muted: _shownMuted);
    _waveTo = _alphasFor(widget.volume, _shownMuted);
    _waveFrom = List<double>.from(_waveTo);
    _waveController.value = 1.0;
    _muteController.value = 1.0;
  }

  @override
  void didUpdateWidget(AnimatedVolumeGlyph old) {
    super.didUpdateWidget(old);
    final nextMuted = _effectiveMuted;
    final reduced = KitMotion.reduced(context);
    final nextCount = volumeWaveCount(widget.volume, muted: nextMuted);

    // Update per-wave variable-color brightness & subtle upward ripple pulse.
    if (!nextMuted) {
      final target = _alphasFor(widget.volume, false);
      if (target[0] != _waveTo[0] ||
          target[1] != _waveTo[1] ||
          target[2] != _waveTo[2]) {
        if (reduced) {
          _waveFrom = List<double>.from(target);
          _waveTo = target;
          _pulsingWave = -1;
          _waveController.value = 1.0;
        } else {
          _waveFrom = _currentWaveAlphas();
          _waveTo = target;
          _pulsingWave = nextCount > _lastActiveCount ? nextCount - 1 : -1;
          _waveController.forward(from: 0.0);
        }
      }
    }
    _lastActiveCount = nextCount;

    // Continuous Magic Replace on mute <-> unmute (speaker glides in place!).
    if (nextMuted != _shownMuted) {
      _shownMuted = nextMuted;
      _transitioningToMuted = nextMuted;
      if (reduced) {
        _muteController.value = 1.0;
      } else {
        if (!nextMuted) {
          final target = _alphasFor(widget.volume, false);
          _waveFrom = List<double>.from(target);
          _waveTo = target;
          _pulsingWave = -1;
          _waveController.value = 1.0;
        }
        _muteController.duration = Duration(
          milliseconds: widget.showWaves ? (nextMuted ? 300 : 290) : 240,
        );
        _muteController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    _muteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    final h = widget.size * (widget.showWaves ? 0.90 : 0.94);
    final w = widget.showWaves ? h * (21.0 / 14.0) : h * (16.0 / 14.0);

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_waveController, _muteController]),
      builder: (context, _) {
        final m = _muteController.value;
        final _VolumeLayerPose pose = m >= 0.999
            ? _VolumeLayerPose.steady(
                muted: _shownMuted,
                showWaves: widget.showWaves,
              )
            : _VolumeLayerPose.magicMute(
                t: m,
                toMuted: _transitioningToMuted,
                showWaves: widget.showWaves,
              );
        return SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: VolumeGlyphPainter(
              color: widget.color,
              weight: weight,
              speakerScale: pose.speakerScale,
              speakerOpacity: pose.speakerOpacity,
              speakerShiftX: pose.shiftX,
              waveAlphas: _currentWaveAlphas(),
              waveDrawOn: pose.waveDrawOn,
              waveErase: pose.waveErase,
              wavePulse: _currentWavePulses(),
              slashStart: pose.slashStart,
              slashEnd: pose.slashEnd,
              showWaves: widget.showWaves,
            ),
          ),
        );
      },
    );
  }
}

/// Animated macOS 26 Tahoe Display brightness sun glyph (`sun.max.fill`).
///
/// Smoothly rotates (`0° -> 90°`) and breathes its 8 outer rays in proportion
/// to the live brightness [level] (`0.0..1.0`).
class AnimatedBrightnessGlyph extends StatefulWidget {
  const AnimatedBrightnessGlyph({
    required this.level,
    required this.size,
    required this.color,
    super.key,
  });

  final double level;
  final double size;
  final Color color;

  @override
  State<AnimatedBrightnessGlyph> createState() =>
      _AnimatedBrightnessGlyphState();
}

class _AnimatedBrightnessGlyphState extends State<AnimatedBrightnessGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late double _from;
  late double _to;

  double get _shown =>
      _from + (_to - _from) * Curves.easeOutCubic.transform(_controller.value);

  @override
  void initState() {
    super.initState();
    _from = widget.level.clamp(0.0, 1.0);
    _to = _from;
    _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(AnimatedBrightnessGlyph old) {
    super.didUpdateWidget(old);
    final next = widget.level.clamp(0.0, 1.0);
    if ((next - _to).abs() < 0.002) return;
    if (KitMotion.reduced(context)) {
      _from = next;
      _to = next;
      _controller.value = 1.0;
    } else {
      _from = _shown;
      _to = next;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _BrightnessSunPainter(
            level: _shown,
            color: widget.color,
            weight: weight,
          ),
        ),
      ),
    );
  }
}

class _BrightnessSunPainter extends CustomPainter {
  const _BrightnessSunPainter({
    required this.level,
    required this.color,
    required this.weight,
  });

  final double level;
  final Color color;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 18.0;
    final lv = level.clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    canvas.rotate(lv * math.pi * 0.5);

    final fill = Paint()..color = color;
    final coreR = 3.45 + lv * 0.55;
    canvas.drawCircle(Offset.zero, coreR, fill);

    final rayPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.48 * weight
      ..strokeCap = StrokeCap.round;
    final innerR = coreR + 1.55;
    final rayLen = 1.65 + lv * 1.25;
    for (var i = 0; i < 8; i++) {
      final a = i * (math.pi / 4);
      final cosA = math.cos(a);
      final sinA = math.sin(a);
      canvas.drawLine(
        Offset(cosA * innerR, sinA * innerR),
        Offset(cosA * (innerR + rayLen), sinA * (innerR + rayLen)),
        rayPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrightnessSunPainter old) =>
      old.level != level || old.color != color || old.weight != weight;
}

/// SF Symbols-style continuous geometric morph between `play.fill` and
/// `pause.fill`: the two vertical pause bars fluidly deform into the two halves
/// of the play triangle with subtle spring overshoot.
class AnimatedPlayPauseGlyph extends StatefulWidget {
  const AnimatedPlayPauseGlyph({
    required this.playing,
    required this.size,
    required this.color,
    super.key,
  });

  final bool playing;
  final double size;
  final Color color;

  @override
  State<AnimatedPlayPauseGlyph> createState() => _AnimatedPlayPauseGlyphState();
}

class _AnimatedPlayPauseGlyphState extends State<AnimatedPlayPauseGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void initState() {
    super.initState();
    _controller.value = widget.playing ? 1.0 : 0.0;
  }

  @override
  void didUpdateWidget(AnimatedPlayPauseGlyph old) {
    super.didUpdateWidget(old);
    if (widget.playing == old.playing) return;
    if (KitMotion.reduced(context)) {
      _controller.value = widget.playing ? 1.0 : 0.0;
    } else if (widget.playing) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final raw = _controller.value;
        // Subtle underdamped spring feel in both directions.
        final t = Curves.easeInOutCubic.transform(raw);
        final scale = 1.0 + math.sin(raw * math.pi) * 0.06;
        return SizedBox.square(
          dimension: widget.size,
          child: Transform.scale(
            scale: scale,
            child: CustomPaint(
              painter: _PlayPauseMorphPainter(progress: t, color: widget.color),
            ),
          ),
        );
      },
    );
  }
}

class _PlayPauseMorphPainter extends CustomPainter {
  const _PlayPauseMorphPainter({required this.progress, required this.color});

  /// `0.0` = Play triangle (`play.fill`), `1.0` = Pause bars (`pause.fill`).
  final double progress;
  final Color color;

  static Offset _lerp(Offset a, Offset b, double t) => Offset.lerp(a, b, t)!;

  static Path _roundedQuad(List<Offset> pts, double radius) {
    final p = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final prev = pts[(i - 1 + n) % n];
      final cur = pts[i];
      final next = pts[(i + 1) % n];
      final v1 = prev - cur;
      final v2 = next - cur;
      final d1 = v1.distance;
      final d2 = v2.distance;
      final r = math.min(radius, math.min(d1, d2) * 0.45);
      final p1 = d1 < 1e-4 ? cur : cur + v1 / d1 * r;
      final p2 = d2 < 1e-4 ? cur : cur + v2 / d2 * r;
      if (i == 0) {
        p.moveTo(p1.dx, p1.dy);
      } else {
        p.lineTo(p1.dx, p1.dy);
      }
      p.quadraticBezierTo(cur.dx, cur.dy, p2.dx, p2.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 18.0;
    final t = progress.clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    canvas.translate(-9.0, -9.0);

    // Subtle rotation accent while morphing.
    final rot = math.sin(t * math.pi) * 0.08;
    canvas.translate(9.0, 9.0);
    canvas.rotate(rot);
    canvas.translate(-9.0, -9.0);

    final paint = Paint()..color = color;

    // Left polygon: left half of play triangle (t=0) -> left pause bar (t=1).
    const playLeft = <Offset>[
      Offset(4.0, 2.7),
      Offset(9.8, 5.95),
      Offset(9.8, 12.05),
      Offset(4.0, 15.3),
    ];
    const pauseLeft = <Offset>[
      Offset(3.7, 2.8),
      Offset(7.3, 2.8),
      Offset(7.3, 15.2),
      Offset(3.7, 15.2),
    ];

    // Right polygon: right tip of play triangle (t=0) -> right pause bar (t=1).
    const playRight = <Offset>[
      Offset(9.5, 5.78),
      Offset(15.2, 8.95),
      Offset(15.2, 9.05),
      Offset(9.5, 12.22),
    ];
    const pauseRight = <Offset>[
      Offset(10.7, 2.8),
      Offset(14.3, 2.8),
      Offset(14.3, 15.2),
      Offset(10.7, 15.2),
    ];

    final leftPts = <Offset>[
      for (var i = 0; i < 4; i++) _lerp(playLeft[i], pauseLeft[i], t),
    ];
    final rightPts = <Offset>[
      for (var i = 0; i < 4; i++) _lerp(playRight[i], pauseRight[i], t),
    ];

    final cornerR = 1.05 + t * 0.35;
    if (t < 0.04) {
      // Seamless single play triangle at exact t=0 (no vertical seam!).
      final tri = _roundedQuad(
        const <Offset>[
          Offset(4.0, 2.7),
          Offset(15.2, 9.0),
          Offset(4.0, 15.3),
        ],
        1.2,
      );
      canvas.drawPath(tri, paint);
    } else {
      canvas.drawPath(_roundedQuad(leftPts, cornerR), paint);
      canvas.drawPath(_roundedQuad(rightPts, cornerR), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlayPauseMorphPainter old) =>
      old.progress != progress || old.color != color;
}

/// Active visual state displayed inside the Control Centre menu bar slot.
enum ControlCentreVisual { controlCentre, volume, brightness }

/// macOS 26 Tahoe overlapped spring SF-Symbols morph between the Control Centre
/// toggle glyph and transient Sound / Display icons.
///
/// Outgoing and incoming layers gently overlap across the handoff window so
/// there is NEVER a blank flash frame, while volume uses continuous in-place
/// Magic Replace on mute/unmute and inner->outer rippling wave draw-on.
class ControlCentreMorphIcon extends StatefulWidget {
  const ControlCentreMorphIcon({
    required this.visual,
    required this.volume,
    required this.muted,
    required this.headphones,
    required this.audible,
    required this.ink,
    required this.glyphSize,
    required this.iconSize,
    this.brightnessLevel = 0.75,
    super.key,
  });

  final ControlCentreVisual visual;
  final double volume;
  final bool muted;
  final bool headphones;
  final bool audible;
  final Color ink;
  final double glyphSize;
  final double iconSize;
  final double brightnessLevel;

  @override
  State<ControlCentreMorphIcon> createState() => _ControlCentreMorphIconState();
}

class _ControlCentreMorphIconState extends State<ControlCentreMorphIcon>
    with TickerProviderStateMixin {
  static const double _dimAlpha = 0.34;

  late final AnimationController _morphController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  late final AnimationController _waveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 165),
  );
  late final AnimationController _muteController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  late ControlCentreVisual _fromVisual;
  late ControlCentreVisual _toVisual;
  late bool _fromMuted;
  late bool _shownMuted;
  bool _transitioningToMuted = false;

  late List<double> _waveFrom;
  late List<double> _waveTo;
  int _pulsingWave = -1;
  late int _lastActiveCount;

  bool get _effectiveMuted => widget.muted || widget.volume <= 0.001;

  List<double> _alphasFor(double volume, bool muted) {
    final active = volumeWaveCount(volume, muted: muted);
    return <double>[
      active >= 1 ? 1.0 : _dimAlpha,
      active >= 2 ? 1.0 : _dimAlpha,
      active >= 3 ? 1.0 : _dimAlpha,
    ];
  }

  List<double> _currentWaveAlphas() {
    final t = Curves.easeOutCubic.transform(_waveController.value);
    return <double>[
      _waveFrom[0] + (_waveTo[0] - _waveFrom[0]) * t,
      _waveFrom[1] + (_waveTo[1] - _waveFrom[1]) * t,
      _waveFrom[2] + (_waveTo[2] - _waveFrom[2]) * t,
    ];
  }

  List<double> _currentWavePulses() {
    if (_pulsingWave < 0 || _waveController.value >= 0.999) {
      return const <double>[0.0, 0.0, 0.0];
    }
    final env = math.sin(_waveController.value * math.pi);
    return <double>[
      _pulsingWave == 0 ? env : 0.0,
      _pulsingWave == 1 ? env : 0.0,
      _pulsingWave == 2 ? env : 0.0,
    ];
  }

  @override
  void initState() {
    super.initState();
    _fromVisual = widget.visual;
    _toVisual = widget.visual;
    _shownMuted = _effectiveMuted;
    _fromMuted = _shownMuted;
    _lastActiveCount = volumeWaveCount(widget.volume, muted: _shownMuted);
    _waveTo = _alphasFor(widget.volume, _shownMuted);
    _waveFrom = List<double>.from(_waveTo);
    _morphController.value = 1.0;
    _waveController.value = 1.0;
    _muteController.value = 1.0;
  }

  @override
  void didUpdateWidget(ControlCentreMorphIcon old) {
    super.didUpdateWidget(old);
    final reduced = KitMotion.reduced(context);
    final nextMuted = _effectiveMuted;
    final nextCount = volumeWaveCount(widget.volume, muted: nextMuted);

    // 1. Visual slot morph (CC <-> Volume <-> Brightness).
    if (widget.visual != _toVisual) {
      _fromVisual = _toVisual;
      _fromMuted = _shownMuted;
      _toVisual = widget.visual;
      _shownMuted = nextMuted;
      _lastActiveCount = nextCount;
      _pulsingWave = -1;
      _muteController.value = 1.0;
      if (!nextMuted) {
        final target = _alphasFor(widget.volume, false);
        _waveFrom = List<double>.from(target);
        _waveTo = target;
        _waveController.value = 1.0;
      }
      if (reduced) {
        _morphController.value = 1.0;
      } else {
        final ms = (_fromVisual == ControlCentreVisual.volume && _fromMuted)
            ? 340
            : 290;
        _morphController.duration = Duration(milliseconds: ms);
        _morphController.forward(from: 0.0);
      }
      return;
    }

    // 2. While in Volume visual, animate wave tiers & continuous Magic Replace
    //    mute/unmute transitions.
    if (_toVisual == ControlCentreVisual.volume) {
      if (!nextMuted) {
        final target = _alphasFor(widget.volume, false);
        if (target[0] != _waveTo[0] ||
            target[1] != _waveTo[1] ||
            target[2] != _waveTo[2]) {
          if (reduced) {
            _waveFrom = List<double>.from(target);
            _waveTo = target;
            _pulsingWave = -1;
            _waveController.value = 1.0;
          } else {
            _waveFrom = _currentWaveAlphas();
            _waveTo = target;
            _pulsingWave = nextCount > _lastActiveCount ? nextCount - 1 : -1;
            _waveController.forward(from: 0.0);
          }
        }
      }
      _lastActiveCount = nextCount;
      if (nextMuted != _shownMuted) {
        _shownMuted = nextMuted;
        _transitioningToMuted = nextMuted;
        if (reduced) {
          _muteController.value = 1.0;
        } else {
          if (!nextMuted) {
            final target = _alphasFor(widget.volume, false);
            _waveFrom = List<double>.from(target);
            _waveTo = target;
            _pulsingWave = -1;
            _waveController.value = 1.0;
          }
          _muteController.duration = Duration(
            milliseconds: nextMuted ? 300 : 290,
          );
          _muteController.forward(from: 0.0);
        }
      }
    }
  }

  @override
  void dispose() {
    _morphController.dispose();
    _waveController.dispose();
    _muteController.dispose();
    super.dispose();
  }

  Widget _buildVolumeVector({
    required _VolumeLayerPose pose,
    required double weight,
  }) {
    final volumeColor =
        widget.audible ? widget.ink : widget.ink.withValues(alpha: 0.45);
    final h = widget.iconSize * 0.90;
    final w = h * (21.0 / 14.0);
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: VolumeGlyphPainter(
          color: volumeColor,
          weight: weight,
          speakerScale: pose.speakerScale,
          speakerOpacity: pose.speakerOpacity,
          speakerShiftX: pose.shiftX,
          waveAlphas: _currentWaveAlphas(),
          waveDrawOn: pose.waveDrawOn,
          waveErase: pose.waveErase,
          wavePulse: _currentWavePulses(),
          slashStart: pose.slashStart,
          slashEnd: pose.slashEnd,
          showWaves: true,
        ),
      ),
    );
  }

  Widget _buildScaledGlyph(
    Widget child, {
    required double scale,
    required double opacity,
  }) {
    if (opacity <= 0.01) return const SizedBox.shrink();
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.scale(scale: scale, child: child),
    );
  }

  Widget _buildVisual({
    required ControlCentreVisual visual,
    required bool muted,
    required double weight,
    required double phase, // <0 exiting (0..-1), 0 steady, >0 entering (0..1)
  }) {
    if (visual == ControlCentreVisual.volume && !widget.headphones) {
      final _VolumeLayerPose pose;
      if (phase == 0.0) {
        final m = _muteController.value;
        pose = m >= 0.999
            ? _VolumeLayerPose.steady(muted: muted, showWaves: true)
            : _VolumeLayerPose.magicMute(
                t: m,
                toMuted: _transitioningToMuted,
                showWaves: true,
              );
      } else if (phase < 0.0) {
        pose = _VolumeLayerPose.exiting(
          t: (-phase).clamp(0.0, 1.0),
          muted: muted,
          showWaves: true,
        );
      } else {
        pose = _VolumeLayerPose.entering(
          t: phase.clamp(0.0, 1.0),
          muted: muted,
          showWaves: true,
        );
      }
      return _buildVolumeVector(pose: pose, weight: weight);
    }

    final Widget inner;
    if (visual == ControlCentreVisual.volume && widget.headphones) {
      inner = BarGlyph(
        BarIcons.headphones,
        size: widget.iconSize,
        color: widget.audible ? widget.ink : widget.ink.withValues(alpha: 0.45),
      );
    } else if (visual == ControlCentreVisual.brightness) {
      inner = AnimatedBrightnessGlyph(
        level: widget.brightnessLevel,
        size: widget.iconSize,
        color: widget.ink,
      );
    } else {
      inner = ControlCentreGlyph(
        size: widget.glyphSize,
        color: widget.ink,
      );
    }

    if (phase == 0.0) return inner;
    if (phase < 0.0) {
      final t = Curves.easeInCubic.transform((-phase).clamp(0.0, 1.0));
      return _buildScaledGlyph(
        inner,
        scale: 1.0 - 0.46 * t,
        opacity:
            1.0 - _VolumeLayerPose._seg(-phase, 0.25, 1.0, Curves.easeIn),
      );
    }
    // Damped spring bloom-in (`0.52 -> ~1.03 -> 1.0`).
    final pop = _VolumeLayerPose._springPop(phase.clamp(0.0, 1.0));
    return _buildScaledGlyph(
      inner,
      scale: 0.52 + 0.48 * pop,
      opacity: _VolumeLayerPose._seg(phase, 0.0, 0.36, Curves.easeOut),
    );
  }

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        _morphController,
        _waveController,
        _muteController,
      ]),
      builder: (context, _) {
        final v = _morphController.value;
        if (v >= 0.999) {
          return _buildVisual(
            visual: _toVisual,
            muted: _shownMuted,
            weight: weight,
            phase: 0.0,
          );
        }
        // Overlapped handoff (zero blank frame!): outgoing finishes at
        // `exitEnd`, incoming begins slightly before at `enterStart`.
        final mutedOut =
            _fromVisual == ControlCentreVisual.volume && _fromMuted;
        final exitEnd = mutedOut ? 0.58 : 0.48;
        final enterStart = mutedOut ? 0.44 : 0.32;

        final showOut = v < exitEnd;
        final showIn = v > enterStart;

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: <Widget>[
            if (showOut)
              _buildVisual(
                visual: _fromVisual,
                muted: _fromMuted,
                weight: weight,
                phase: -(v / exitEnd).clamp(0.0, 1.0),
              ),
            if (showIn)
              _buildVisual(
                visual: _toVisual,
                muted: _shownMuted,
                weight: weight,
                phase: ((v - enterStart) / (1.0 - enterStart)).clamp(0.0, 1.0),
              ),
          ],
        );
      },
    );
  }
}
