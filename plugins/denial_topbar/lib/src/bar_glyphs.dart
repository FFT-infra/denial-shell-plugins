import 'dart:math' as math;

import 'package:denial_shell_kit/kit_cached_vector.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/widgets.dart';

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
