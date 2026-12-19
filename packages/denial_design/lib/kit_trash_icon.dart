import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'kit_cached_vector.dart';

/// High-precision macOS-style frosted wire/glass trash can icon shared across
/// Desktop File Icons and Dock.
///
/// Rendered through [KitCachedVector] (2x supersampled MSAA offscreen cache)
/// for crisp curved contours, subtle vertical mesh flutes, 3D elliptical mouth
/// cavity, and soft crumpled paper sheets when [full] is true.
class KitTrashCanIcon extends StatelessWidget {
  const KitTrashCanIcon({
    required this.size,
    this.full = false,
    this.pressed = false,
    super.key,
  });

  final double size;
  final bool full;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return KitCachedVector(
      cacheKey: ('kit_trash_can_v2', full, pressed),
      width: size,
      height: size,
      painter: KitTrashCanPainter(full: full, pressed: pressed),
    );
  }
}

/// CustomPainter drawing a tapered translucent macOS frosted glass & mesh
/// wastebasket with elliptical open mouth, inner wall depth, curved flutes,
/// thick glass foot, and layered white crumpled paper when [full] is true.
class KitTrashCanPainter extends CustomPainter {
  const KitTrashCanPainter({
    this.full = false,
    this.pressed = false,
  });

  final bool full;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topY = h * 0.175;
    final botY = h * 0.905;
    final topHalfW = w * 0.335;
    final botHalfW = w * 0.242;
    final cx = w * 0.5;
    final topRx = topHalfW;
    final topRy = h * 0.068;
    final botRx = botHalfW;
    final botRy = h * 0.048;

    // 1. Soft elliptical contact shadow grounding the basket.
    final shadowRect = Rect.fromCenter(
      center: Offset(cx, botY + botRy * 0.55),
      width: botHalfW * 2.38,
      height: botRy * 2.55,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[
            Color(0x47000000),
            Color(0x1E000000),
            Color(0x00000000),
          ],
          stops: <double>[0.0, 0.58, 1.0],
        ).createShader(shadowRect),
    );

    final bodyPath = Path()
      ..moveTo(cx - topHalfW, topY)
      ..lineTo(cx - botHalfW, botY)
      ..arcToPoint(
        Offset(cx + botHalfW, botY),
        radius: Radius.elliptical(botRx, botRy),
        clockwise: false,
      )
      ..lineTo(cx + topHalfW, topY)
      ..arcToPoint(
        Offset(cx - topHalfW, topY),
        radius: Radius.elliptical(topRx, topRy),
        clockwise: false,
      )
      ..close();

    final bodyBounds = Rect.fromLTRB(
      cx - topHalfW,
      topY - topRy,
      cx + topHalfW,
      botY + botRy,
    );

    final mouthRect = Rect.fromCenter(
      center: Offset(cx, topY),
      width: topRx * 2,
      height: topRy * 2,
    );

    // 2. Inner back-wall cavity (gives immediate 3D hollow cylinder depth).
    canvas.save();
    canvas.clipPath(bodyPath);
    canvas.drawRect(
      bodyBounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Color(0xA6AEB5C0),
            Color(0x88D0D5DD),
            Color(0x78C2C8D2),
            Color(0xA69EA6B2),
          ],
          stops: <double>[0.0, 0.34, 0.68, 1.0],
        ).createShader(bodyBounds),
    );
    canvas.drawOval(
      mouthRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x965E6673), Color(0x528E96A4)],
        ).createShader(mouthRect),
    );

    // 3. Crumpled translucent paper inside the basket (visible through glass).
    if (full) {
      _paintCrumpledPaperInside(canvas, w, h);
    }

    // 4. Translucent frosted glass cylindrical front shell + specular sides.
    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Color(0xDCF6F8FB),
            Color(0x8CDCE2EA),
            Color(0x73EEF1F6),
            Color(0xB8F9FAFC),
            Color(0xD8D4DBE4),
          ],
          stops: <double>[0.0, 0.24, 0.56, 0.84, 1.0],
        ).createShader(bodyBounds),
    );

    // Subtle vertical glass ribs / wire mesh flutes following the taper.
    const int ribCount = 7;
    final ribStroke = math.max(0.75, w * 0.0115);
    for (var i = 1; i <= ribCount; i++) {
      final frac = i / (ribCount + 1);
      final u = frac * 2.0 - 1.0; // -1..1 across cylinder
      final curveX = math.sin(u * math.pi * 0.48);
      final xTop = cx + curveX * topHalfW * 0.94;
      final xBot = cx + curveX * botHalfW * 0.94;
      final yStart = topY + math.sqrt(math.max(0.0, 1.0 - curveX * curveX)) * topRy * 0.92;
      final yEnd = botY + math.sqrt(math.max(0.0, 1.0 - curveX * curveX)) * botRy * 0.90;
      canvas.drawLine(
        Offset(xTop, yStart),
        Offset(xBot, yEnd),
        Paint()
          ..color = const Color(0x36697282)
          ..strokeWidth = ribStroke
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        Offset(xTop + ribStroke * 0.75, yStart),
        Offset(xBot + ribStroke * 0.75, yEnd),
        Paint()
          ..color = const Color(0x66FFFFFF)
          ..strokeWidth = ribStroke * 0.7
          ..strokeCap = StrokeCap.round,
      );
    }

    // Thickened bottom glass base + cool floor reflection.
    final baseBandRect = Rect.fromLTRB(
      cx - botHalfW - w * 0.03,
      botY - h * 0.13,
      cx + botHalfW + w * 0.03,
      botY + botRy + 2,
    );
    canvas.drawRect(
      baseBandRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00464E5B),
            Color(0x284D5666),
            Color(0x523E4654),
          ],
          stops: <double>[0.0, 0.58, 1.0],
        ).createShader(baseBandRect),
    );

    final innerFootOval = Rect.fromCenter(
      center: Offset(cx, botY - h * 0.012),
      width: botRx * 1.92,
      height: botRy * 1.65,
    );
    canvas.drawOval(
      innerFootOval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9, w * 0.015)
        ..color = const Color(0x6BFFFFFF),
    );

    // Crisp left & right vertical specular sheen highlights.
    final leftGloss = Path()
      ..moveTo(cx - topHalfW * 0.78, topY + topRy * 0.45)
      ..lineTo(cx - botHalfW * 0.74, botY - h * 0.03)
      ..lineTo(cx - botHalfW * 0.56, botY - h * 0.02)
      ..lineTo(cx - topHalfW * 0.58, topY + topRy * 0.65)
      ..close();
    canvas.drawPath(
      leftGloss,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x66FFFFFF), Color(0x14FFFFFF)],
        ).createShader(bodyBounds),
    );
    canvas.restore();

    // 5. Outer contour hairline for crisp definition on bright & dark walls.
    canvas.drawPath(
      bodyPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9, w * 0.015)
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x6B4B5361),
    );

    // 6. Paper crown poking above the rim when full (drawn behind front lip).
    if (full) {
      _paintCrumpledPaperCrown(canvas, w, h, mouthRect);
    }

    // 7. Polished metallic-glass top rim ellipse (back arc + bright front lip).
    canvas.drawOval(
      mouthRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.6, w * 0.034)
        ..color = const Color(0xECF4F6F9),
    );
    canvas.drawOval(
      mouthRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.85, w * 0.014)
        ..color = const Color(0x73525B6B),
    );
    // Front half bright specular rim accent.
    canvas.drawArc(
      mouthRect.deflate(math.max(0.5, w * 0.008)),
      0.08 * math.pi,
      0.84 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.1, w * 0.020)
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xE6FFFFFF),
    );

    if (pressed) {
      canvas.drawPath(bodyPath, Paint()..color = const Color(0x26000000));
    }
  }

  void _paintCrumpledPaperInside(Canvas canvas, double w, double h) {
    // Soft neutral white/cool-gray crumpled paper mass visible inside glass.
    void blob(Path path, List<Color> colors, Rect bounds) {
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(bounds),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, w * 0.010)
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0x456B7484),
      );
    }

    final p1 = Path()
      ..moveTo(w * 0.25, h * 0.44)
      ..quadraticBezierTo(w * 0.34, h * 0.25, w * 0.54, h * 0.30)
      ..quadraticBezierTo(w * 0.68, h * 0.34, w * 0.72, h * 0.52)
      ..quadraticBezierTo(w * 0.56, h * 0.66, w * 0.30, h * 0.60)
      ..close();
    blob(
      p1,
      const <Color>[Color(0xF5FFFFFF), Color(0xE8D8DFE8)],
      Rect.fromLTWH(w * 0.24, h * 0.25, w * 0.50, h * 0.40),
    );

    final p2 = Path()
      ..moveTo(w * 0.30, h * 0.62)
      ..quadraticBezierTo(w * 0.48, h * 0.50, w * 0.70, h * 0.58)
      ..quadraticBezierTo(w * 0.72, h * 0.77, w * 0.56, h * 0.85)
      ..quadraticBezierTo(w * 0.36, h * 0.86, w * 0.28, h * 0.74)
      ..close();
    blob(
      p2,
      const <Color>[Color(0xEEF0F3F8), Color(0xDEC3CBD8)],
      Rect.fromLTWH(w * 0.28, h * 0.50, w * 0.46, h * 0.36),
    );
  }

  void _paintCrumpledPaperCrown(
    Canvas canvas,
    double w,
    double h,
    Rect mouthRect,
  ) {
    // Clip above the front lip curve so crumpled sheets emerge cleanly out of
    // the elliptical opening without overlapping the front rim.
    final crownClip = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, mouthRect.center.dy)
      ..lineTo(mouthRect.right, mouthRect.center.dy)
      ..arcToPoint(
        Offset(mouthRect.left, mouthRect.center.dy),
        radius: Radius.elliptical(mouthRect.width * 0.5, mouthRect.height * 0.5),
        clockwise: true,
      )
      ..lineTo(0, mouthRect.center.dy)
      ..close();

    canvas.save();
    canvas.clipPath(crownClip);

    void drawSheet(Path p, Rect bounds, List<Color> colors, List<Offset> crease) {
      canvas.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(bounds),
      );
      if (crease.length >= 2) {
        final cp = Path()..moveTo(crease.first.dx, crease.first.dy);
        for (var i = 1; i < crease.length; i++) {
          cp.lineTo(crease[i].dx, crease[i].dy);
        }
        canvas.drawPath(
          cp,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.7, w * 0.011)
            ..strokeCap = StrokeCap.round
            ..color = const Color(0x3D6E7786),
        );
      }
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, w * 0.013)
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0x5A596272),
      );
    }

    // Left crumpled sheet
    final leftSheet = Path()
      ..moveTo(w * 0.22, h * 0.22)
      ..lineTo(w * 0.29, h * 0.095)
      ..lineTo(w * 0.44, h * 0.125)
      ..lineTo(w * 0.49, h * 0.24)
      ..close();
    drawSheet(
      leftSheet,
      Rect.fromLTWH(w * 0.22, h * 0.09, w * 0.28, h * 0.16),
      const <Color>[Color(0xFFFCFDFF), Color(0xFFDFE5EE)],
      <Offset>[Offset(w * 0.30, h * 0.10), Offset(w * 0.37, h * 0.19)],
    );

    // Center tall crumpled ball
    final centerSheet = Path()
      ..moveTo(w * 0.36, h * 0.25)
      ..lineTo(w * 0.45, h * 0.075)
      ..lineTo(w * 0.60, h * 0.115)
      ..lineTo(w * 0.66, h * 0.24)
      ..close();
    drawSheet(
      centerSheet,
      Rect.fromLTWH(w * 0.36, h * 0.07, w * 0.30, h * 0.19),
      const <Color>[Color(0xFFFFFFFF), Color(0xFFE7ECF3)],
      <Offset>[
        Offset(w * 0.46, h * 0.085),
        Offset(w * 0.51, h * 0.17),
        Offset(w * 0.59, h * 0.13),
      ],
    );

    // Right tilted sheet
    final rightSheet = Path()
      ..moveTo(w * 0.54, h * 0.24)
      ..lineTo(w * 0.67, h * 0.105)
      ..lineTo(w * 0.78, h * 0.165)
      ..lineTo(w * 0.75, h * 0.25)
      ..close();
    drawSheet(
      rightSheet,
      Rect.fromLTWH(w * 0.54, h * 0.10, w * 0.25, h * 0.16),
      const <Color>[Color(0xFFF6F8FC), Color(0xFFD2DAE5)],
      <Offset>[Offset(w * 0.67, h * 0.115), Offset(w * 0.64, h * 0.21)],
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(KitTrashCanPainter oldDelegate) =>
      oldDelegate.full != full || oldDelegate.pressed != pressed;
}
