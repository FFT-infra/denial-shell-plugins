import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'bar_icons.dart';
import 'bar_tokens.dart';
import 'system_menu_icon_data.dart';

export 'system_menu_icon_data.dart';

class SystemMenuIconMeta {
  const SystemMenuIconMeta({required this.id, required this.label});

  final String id;
  final String label;
}

const List<SystemMenuIconMeta> systemMenuIconCatalog = <SystemMenuIconMeta>[
  SystemMenuIconMeta(id: 'auto', label: 'Auto (System)'),
  SystemMenuIconMeta(id: 'apple', label: 'Apple'),
  SystemMenuIconMeta(id: 'fedora', label: 'Fedora'),
  SystemMenuIconMeta(id: 'arch', label: 'Arch'),
  SystemMenuIconMeta(id: 'ubuntu', label: 'Ubuntu'),
  SystemMenuIconMeta(id: 'debian', label: 'Debian'),
  SystemMenuIconMeta(id: 'nixos', label: 'NixOS'),
  SystemMenuIconMeta(id: 'manjaro', label: 'Manjaro'),
  SystemMenuIconMeta(id: 'denial', label: 'Denial'),
  SystemMenuIconMeta(id: 'grid', label: 'Apps Grid'),
  SystemMenuIconMeta(id: 'terminal', label: 'Terminal'),
  SystemMenuIconMeta(id: 'spark', label: 'Spark'),
];

/// Monochrome system-menu mark rendered in [ink]. Supports automatic OS
/// detection (`'auto'`) as well as built-in Apple, distro, and minimal glyphs.
class SystemMenuGlyph extends StatelessWidget {
  const SystemMenuGlyph({
    required this.iconId,
    required this.ink,
    this.size = BarTokens.systemMenuGlyph,
    super.key,
  });

  final String iconId;
  final Color ink;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveSystemMenuIconId(iconId);
    if (resolved == 'fedora') {
      return Image.asset(
        'assets/distro-fedora.png',
        width: size,
        height: size,
        color: ink,
        filterQuality: FilterQuality.high,
        package: 'denial_topbar',
        errorBuilder: (context, error, stack) =>
            BarGlyph(BarIcons.circleFill, size: size, color: ink),
      );
    }
    if (resolved == 'grid') {
      return BarGlyph(BarIcons.squareGrid, size: size, color: ink);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _SystemVectorIconPainter(iconId: resolved, color: ink),
    );
  }
}

class _SystemVectorIconPainter extends CustomPainter {
  const _SystemVectorIconPainter({required this.iconId, required this.color});

  final String iconId;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    if (s <= 0) return;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (iconId) {
      case 'apple':
        _paintApple(canvas, s, fill);
      case 'arch':
        _paintArch(canvas, s, fill);
      case 'ubuntu':
        _paintUbuntu(canvas, s, fill, stroke);
      case 'debian':
        _paintDebian(canvas, s, stroke);
      case 'nixos':
        _paintNixOs(canvas, s, stroke);
      case 'manjaro':
        _paintManjaro(canvas, s, fill);
      case 'terminal':
        _paintTerminal(canvas, s, fill, stroke);
      case 'spark':
        _paintSpark(canvas, s, fill);
      default:
        _paintDenial(canvas, s, fill, stroke);
    }
    canvas.restore();
  }

  static void _paintApple(Canvas canvas, double s, Paint fill) {
    // Leaf tilted above the cleft.
    final leaf = Path()
      ..moveTo(s * 0.52, s * 0.23)
      ..cubicTo(s * 0.52, s * 0.11, s * 0.62, s * 0.04, s * 0.69, s * 0.05)
      ..cubicTo(s * 0.69, s * 0.16, s * 0.60, s * 0.24, s * 0.52, s * 0.23)
      ..close();
    canvas.drawPath(leaf, fill);

    // Classic bitten apple silhouette via even-odd bite cutout.
    final body = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(s * 0.50, s * 0.29)
      ..cubicTo(s * 0.42, s * 0.26, s * 0.29, s * 0.26, s * 0.21, s * 0.35)
      ..cubicTo(s * 0.10, s * 0.48, s * 0.13, s * 0.72, s * 0.24, s * 0.87)
      ..cubicTo(s * 0.30, s * 0.95, s * 0.37, s * 0.96, s * 0.43, s * 0.92)
      ..cubicTo(s * 0.47, s * 0.90, s * 0.53, s * 0.90, s * 0.57, s * 0.92)
      ..cubicTo(s * 0.63, s * 0.96, s * 0.70, s * 0.95, s * 0.77, s * 0.86)
      ..cubicTo(s * 0.81, s * 0.80, s * 0.84, s * 0.73, s * 0.85, s * 0.67)
      ..cubicTo(s * 0.71, s * 0.62, s * 0.70, s * 0.42, s * 0.83, s * 0.36)
      ..cubicTo(s * 0.77, s * 0.27, s * 0.64, s * 0.26, s * 0.56, s * 0.29)
      ..cubicTo(s * 0.53, s * 0.30, s * 0.52, s * 0.30, s * 0.50, s * 0.29)
      ..close();
    canvas.drawPath(body, fill);
  }

  static void _paintArch(Canvas canvas, double s, Paint fill) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(s * 0.50, s * 0.08)
      ..cubicTo(s * 0.44, s * 0.24, s * 0.39, s * 0.34, s * 0.32, s * 0.47)
      ..lineTo(s * 0.42, s * 0.54)
      ..lineTo(s * 0.29, s * 0.52)
      ..cubicTo(s * 0.23, s * 0.66, s * 0.16, s * 0.80, s * 0.09, s * 0.92)
      ..cubicTo(s * 0.23, s * 0.84, s * 0.34, s * 0.80, s * 0.43, s * 0.81)
      ..lineTo(s * 0.43, s * 0.67)
      ..cubicTo(s * 0.43, s * 0.56, s * 0.57, s * 0.56, s * 0.57, s * 0.67)
      ..lineTo(s * 0.57, s * 0.81)
      ..cubicTo(s * 0.66, s * 0.80, s * 0.77, s * 0.84, s * 0.91, s * 0.92)
      ..cubicTo(s * 0.77, s * 0.66, s * 0.63, s * 0.38, s * 0.50, s * 0.08)
      ..close();
    canvas.drawPath(p, fill);
  }

  static void _paintUbuntu(Canvas canvas, double s, Paint fill, Paint stroke) {
    final center = Offset(s * 0.50, s * 0.50);
    final ringR = s * 0.29;
    stroke.strokeWidth = math.max(1.5, s * 0.11);
    for (final angle in <double>[0.18, 2.27, 4.37]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: ringR),
        angle,
        1.48,
        false,
        stroke,
      );
    }
    final dotR = math.max(1.2, s * 0.085);
    for (final angle in <double>[0.0, 2.094, 4.189]) {
      final pos = Offset(
        center.dx + (ringR + s * 0.09) * math.cos(angle),
        center.dy + (ringR + s * 0.09) * math.sin(angle),
      );
      canvas.drawCircle(pos, dotR, fill);
    }
  }

  static void _paintDebian(Canvas canvas, double s, Paint stroke) {
    stroke.strokeWidth = math.max(1.6, s * 0.11);
    final swirl = Path()
      ..moveTo(s * 0.56, s * 0.52)
      ..cubicTo(s * 0.52, s * 0.40, s * 0.66, s * 0.33, s * 0.73, s * 0.44)
      ..cubicTo(s * 0.80, s * 0.58, s * 0.64, s * 0.76, s * 0.46, s * 0.70)
      ..cubicTo(s * 0.25, s * 0.64, s * 0.21, s * 0.33, s * 0.40, s * 0.19)
      ..cubicTo(s * 0.63, s * 0.04, s * 0.90, s * 0.23, s * 0.85, s * 0.56)
      ..cubicTo(s * 0.81, s * 0.79, s * 0.58, s * 0.93, s * 0.36, s * 0.88);
    canvas.drawPath(swirl, stroke);
  }

  static void _paintNixOs(Canvas canvas, double s, Paint stroke) {
    stroke.strokeWidth = math.max(1.4, s * 0.105);
    final cx = s * 0.5;
    final cy = s * 0.5;
    for (var i = 0; i < 6; i++) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(i * math.pi / 3);
      canvas.drawLine(
        Offset(-s * 0.11, -s * 0.19),
        Offset(s * 0.27, -s * 0.19),
        stroke,
      );
      canvas.drawLine(
        Offset(s * 0.08, -s * 0.19),
        Offset(s * 0.22, -s * 0.35),
        stroke,
      );
      canvas.restore();
    }
  }

  static void _paintManjaro(Canvas canvas, double s, Paint fill) {
    final r = Radius.circular(s * 0.07);
    final pad = s * 0.13;
    final colW = s * 0.21;
    final gap = s * 0.055;
    // Left L-arm top + leg.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, pad, colW * 2 + gap, colW),
        r,
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, pad, colW, s - pad * 2),
        r,
      ),
      fill,
    );
    // Middle lower bar.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          pad + colW + gap,
          pad + colW + gap,
          colW,
          s - pad * 2 - colW - gap,
        ),
        r,
      ),
      fill,
    );
    // Right full bar.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad + (colW + gap) * 2, pad, colW, s - pad * 2),
        r,
      ),
      fill,
    );
  }

  static void _paintTerminal(Canvas canvas, double s, Paint fill, Paint stroke) {
    stroke.strokeWidth = math.max(1.4, s * 0.10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.12, s * 0.18, s * 0.76, s * 0.64),
        Radius.circular(s * 0.14),
      ),
      stroke,
    );
    final prompt = Path()
      ..moveTo(s * 0.28, s * 0.39)
      ..lineTo(s * 0.42, s * 0.50)
      ..lineTo(s * 0.28, s * 0.61);
    canvas.drawPath(prompt, stroke);
    canvas.drawLine(
      Offset(s * 0.50, s * 0.61),
      Offset(s * 0.68, s * 0.61),
      stroke,
    );
  }

  static void _paintSpark(Canvas canvas, double s, Paint fill) {
    final p = Path()
      ..moveTo(s * 0.50, s * 0.08)
      ..quadraticBezierTo(s * 0.54, s * 0.46, s * 0.92, s * 0.50)
      ..quadraticBezierTo(s * 0.54, s * 0.54, s * 0.50, s * 0.92)
      ..quadraticBezierTo(s * 0.46, s * 0.54, s * 0.08, s * 0.50)
      ..quadraticBezierTo(s * 0.46, s * 0.46, s * 0.50, s * 0.08)
      ..close();
    canvas.drawPath(p, fill);
  }

  static void _paintDenial(Canvas canvas, double s, Paint fill, Paint stroke) {
    final center = Offset(s * 0.50, s * 0.50);
    stroke.strokeWidth = math.max(1.5, s * 0.115);
    canvas.drawCircle(center, s * 0.34, stroke);
    final inner = Path()
      ..moveTo(s * 0.50, s * 0.29)
      ..lineTo(s * 0.68, s * 0.50)
      ..lineTo(s * 0.50, s * 0.71)
      ..lineTo(s * 0.32, s * 0.50)
      ..close();
    canvas.drawPath(inner, fill);
  }

  @override
  bool shouldRepaint(covariant _SystemVectorIconPainter oldDelegate) =>
      oldDelegate.iconId != iconId || oldDelegate.color != color;
}
