import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/kit_cached_vector.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_icons.dart';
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
  SystemMenuIconMeta(id: 'power', label: 'Power'),
];

/// System-menu mark rendered in [ink] (monochrome by default) or full brand
/// colors when [colorful] is enabled. Supports automatic OS detection (`'auto'`)
/// as well as built-in Apple, distro, and minimal glyphs.
class SystemMenuGlyph extends StatelessWidget {
  const SystemMenuGlyph({
    required this.iconId,
    required this.ink,
    this.size = BarTokens.systemMenuGlyph,
    this.colorful = false,
    this.customImagePath = '',
    super.key,
  });

  final String iconId;
  final Color ink;
  final double size;
  final bool colorful;
  final String customImagePath;

  Widget _buildBuiltin() {
    final resolved = resolveSystemMenuIconId(iconId);
    if (resolved == 'fedora') {
      if (colorful) {
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Color(0xFF3C6EB4),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Image.asset(
            'assets/distro-fedora.png',
            width: size * 0.72,
            height: size * 0.72,
            color: const Color(0xFFFFFFFF),
            filterQuality: FilterQuality.high,
            package: 'denial_topbar_ui',
            errorBuilder: (context, error, stack) =>
                BarGlyph(BarIcons.circleFill, size: size, color: ink),
          ),
        );
      }
      return Image.asset(
        'assets/distro-fedora.png',
        width: size,
        height: size,
        color: ink,
        filterQuality: FilterQuality.high,
        package: 'denial_topbar_ui',
        errorBuilder: (context, error, stack) =>
            BarGlyph(BarIcons.circleFill, size: size, color: ink),
      );
    }
    if (resolved == 'grid' && !colorful) {
      return BarGlyph(BarIcons.squareGrid, size: size, color: ink);
    }
    if (resolved == 'power') {
      return BarGlyph(BarIcons.power, size: size, color: ink);
    }
    return KitCachedVector(
      cacheKey: ('sys_icon', resolved, ink.toARGB32(), colorful),
      width: size,
      height: size,
      painter: _SystemVectorIconPainter(
        iconId: resolved,
        color: ink,
        colorful: colorful,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = customImagePath.trim();
    if (path.isNotEmpty) {
      final file = File(path);
      final decodePx = (size * 3).round().clamp(32, 256);
      if (colorful) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.22),
          child: Image.file(
            file,
            width: size,
            height: size,
            cacheWidth: decodePx,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => _buildBuiltin(),
          ),
        );
      }
      return Image.file(
        file,
        width: size,
        height: size,
        cacheWidth: decodePx,
        color: ink,
        colorBlendMode: BlendMode.srcIn,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => _buildBuiltin(),
      );
    }
    return _buildBuiltin();
  }
}

class _SystemVectorIconPainter extends CustomPainter {
  const _SystemVectorIconPainter({
    required this.iconId,
    required this.color,
    required this.colorful,
  });

  final String iconId;
  final Color color;
  final bool colorful;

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
        _paintApple(canvas, s, fill, colorful: colorful);
      case 'arch':
        if (colorful) fill.color = const Color(0xFF1793D1);
        _paintArch(canvas, s, fill);
      case 'ubuntu':
        if (colorful) {
          fill.color = const Color(0xFFE95420);
          stroke.color = const Color(0xFFE95420);
        }
        _paintUbuntu(canvas, s, fill, stroke);
      case 'debian':
        if (colorful) stroke.color = const Color(0xFFA81D33);
        _paintDebian(canvas, s, stroke);
      case 'nixos':
        _paintNixOs(canvas, s, stroke, colorful: colorful);
      case 'manjaro':
        if (colorful) fill.color = const Color(0xFF35BF5C);
        _paintManjaro(canvas, s, fill);
      case 'grid':
        _paintColorfulGrid(canvas, s);
      case 'terminal':
        _paintTerminal(canvas, s, fill, stroke, colorful: colorful);
      case 'spark':
        _paintSpark(canvas, s, fill, colorful: colorful);
      default:
        _paintDenial(canvas, s, fill, stroke, colorful: colorful);
    }
    canvas.restore();
  }

  static void _paintApple(
    Canvas canvas,
    double s,
    Paint fill, {
    required bool colorful,
  }) {
    final leaf = Path()
      ..moveTo(s * 0.52, s * 0.23)
      ..cubicTo(s * 0.52, s * 0.11, s * 0.62, s * 0.04, s * 0.69, s * 0.05)
      ..cubicTo(s * 0.69, s * 0.16, s * 0.60, s * 0.24, s * 0.52, s * 0.23)
      ..close();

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

    if (!colorful) {
      canvas.drawPath(leaf, fill);
      canvas.drawPath(body, fill);
      return;
    }

    // Classic 6-stripe retro rainbow Apple mark.
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF61BB46));
    const stripes = <Color>[
      Color(0xFF61BB46),
      Color(0xFFFDB827),
      Color(0xFFF5821F),
      Color(0xFFE03A3E),
      Color(0xFF963D97),
      Color(0xFF009DDC),
    ];
    canvas.save();
    canvas.clipPath(body);
    final top = s * 0.26;
    final bandH = (s * 0.96 - top) / stripes.length;
    for (var i = 0; i < stripes.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(0, top + i * bandH, s, bandH + 0.5),
        Paint()..color = stripes[i],
      );
    }
    canvas.restore();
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

  static void _paintNixOs(
    Canvas canvas,
    double s,
    Paint stroke, {
    required bool colorful,
  }) {
    stroke.strokeWidth = math.max(1.4, s * 0.105);
    final cx = s * 0.5;
    final cy = s * 0.5;
    for (var i = 0; i < 6; i++) {
      if (colorful) {
        stroke.color = i.isEven
            ? const Color(0xFF5277C3)
            : const Color(0xFF7EBAE4);
      }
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad + (colW + gap) * 2, pad, colW, s - pad * 2),
        r,
      ),
      fill,
    );
  }

  static void _paintColorfulGrid(Canvas canvas, double s) {
    final pad = s * 0.14;
    final gap = s * 0.10;
    final cell = (s - pad * 2 - gap) / 2;
    final r = Radius.circular(cell * 0.32);
    const colors = <Color>[
      Color(0xFFFF453A),
      Color(0xFF30D158),
      Color(0xFF0A84FF),
      Color(0xFFFF9F0A),
    ];
    for (var i = 0; i < 4; i++) {
      final row = i ~/ 2;
      final col = i % 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            pad + col * (cell + gap),
            pad + row * (cell + gap),
            cell,
            cell,
          ),
          r,
        ),
        Paint()..color = colors[i],
      );
    }
  }

  static void _paintTerminal(
    Canvas canvas,
    double s,
    Paint fill,
    Paint stroke, {
    required bool colorful,
  }) {
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.12, s * 0.18, s * 0.76, s * 0.64),
      Radius.circular(s * 0.14),
    );
    stroke.strokeWidth = math.max(1.4, s * 0.10);
    if (colorful) {
      canvas.drawRRect(frame, Paint()..color = const Color(0xFF232730));
      stroke.color = const Color(0xFF30D158);
    } else {
      canvas.drawRRect(frame, stroke);
    }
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

  static void _paintSpark(
    Canvas canvas,
    double s,
    Paint fill, {
    required bool colorful,
  }) {
    final p = Path()
      ..moveTo(s * 0.50, s * 0.08)
      ..quadraticBezierTo(s * 0.54, s * 0.46, s * 0.92, s * 0.50)
      ..quadraticBezierTo(s * 0.54, s * 0.54, s * 0.50, s * 0.92)
      ..quadraticBezierTo(s * 0.46, s * 0.54, s * 0.08, s * 0.50)
      ..quadraticBezierTo(s * 0.46, s * 0.46, s * 0.50, s * 0.08)
      ..close();
    if (colorful) {
      fill.shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFFFFD60A), Color(0xFFFF9F0A), Color(0xFFFF375F)],
      ).createShader(Rect.fromLTWH(0, 0, s, s));
    }
    canvas.drawPath(p, fill);
  }

  static void _paintDenial(
    Canvas canvas,
    double s,
    Paint fill,
    Paint stroke, {
    required bool colorful,
  }) {
    final center = Offset(s * 0.50, s * 0.50);
    stroke.strokeWidth = math.max(1.5, s * 0.115);
    if (colorful) {
      stroke.color = const Color(0xFF0A84FF);
      fill.color = const Color(0xFF5E5CE6);
    }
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
      oldDelegate.iconId != iconId ||
      oldDelegate.color != color ||
      oldDelegate.colorful != colorful;
}
