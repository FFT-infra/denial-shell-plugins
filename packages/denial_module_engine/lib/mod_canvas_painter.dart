/// 120fps pure-JSON 2D vector canvas painter for `KitModNodeKind.canvas`.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'mod_canvas_schema.dart';

/// Paints up to [kMaxCanvasCommands] pure-JSON vector commands inside a
/// dedicated `RepaintBoundary`.
class KitModCanvasView extends StatelessWidget {
  const KitModCanvasView({
    super.key,
    required this.commands,
    required this.fg,
    this.width,
    this.height,
  });

  final List<KitModCanvasCommand> commands;
  final Color fg;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final palette = <String, Color>{
      'primary': fg,
      'fg': fg,
      'text': theme.colors.textPrimary,
      'secondary': theme.colors.textSecondary,
      'muted': theme.colors.textSecondary,
      'accent': style.accent(theme),
      'surface': theme.colors.panelBackground,
      'danger': const Color(0xffff453a),
      'ok': const Color(0xff30d158),
      'warning': const Color(0xffff9f0a),
    };
    return SizedBox(
      width: width ?? 160,
      height: height ?? 96,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _KitModCanvasPainter(
            commands: commands,
            palette: palette,
            fontFamily: style.fontFamily,
          ),
        ),
      ),
    );
  }
}

class _KitModCanvasPainter extends CustomPainter {
  _KitModCanvasPainter({
    required this.commands,
    required this.palette,
    required this.fontFamily,
  });

  final List<KitModCanvasCommand> commands;
  final Map<String, Color> palette;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    var savedClips = 0;

    for (final cmd in commands.take(kMaxCanvasCommands)) {
      final m = cmd.data;
      switch (cmd.kind) {
        case KitModCanvasCommandKind.clipRect:
          canvas.save();
          savedClips++;
          canvas.clipRect(_readRect(m, size));
        case KitModCanvasCommandKind.clipRRect:
          canvas.save();
          savedClips++;
          final rect = _readRect(m, size);
          final r = _d(m['r'] ?? m['radius'], 8);
          canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
        case KitModCanvasCommandKind.line:
          final p1 = Offset(_d(m['x1'], 0), _d(m['y1'], 0));
          final p2 = Offset(_d(m['x2'], size.width), _d(m['y2'], size.height));
          canvas.drawLine(p1, p2, _strokePaint(m));
        case KitModCanvasCommandKind.rect:
          _drawShapeRect(canvas, _readRect(m, size), m, radius: 0);
        case KitModCanvasCommandKind.rrect:
          _drawShapeRect(
            canvas,
            _readRect(m, size),
            m,
            radius: _d(m['r'] ?? m['radius'], 8),
          );
        case KitModCanvasCommandKind.circle:
          final center = Offset(_d(m['x'], size.width / 2), _d(m['y'], size.height / 2));
          final radius = _d(m['r'] ?? m['radius'], 12).clamp(0.0, 4096.0);
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawCircle(center, radius, paint),
          );
        case KitModCanvasCommandKind.arc:
          final rect = _readRect(m, size);
          final start = _d(m['startAngle'], 0);
          final sweep = _d(m['sweepAngle'], math.pi);
          final useCenter = m['useCenter'] == true;
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawArc(rect, start, sweep, useCenter, paint),
            defaultStroke: true,
          );
        case KitModCanvasCommandKind.cubic:
          final p = Path()
            ..moveTo(_d(m['x1'], 0), _d(m['y1'], size.height / 2))
            ..cubicTo(
              _d(m['cx1'], size.width * 0.33),
              _d(m['cy1'], 0),
              _d(m['cx2'], size.width * 0.66),
              _d(m['cy2'], size.height),
              _d(m['x2'], size.width),
              _d(m['y2'], size.height / 2),
            );
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawPath(p, paint),
            defaultStroke: true,
          );
        case KitModCanvasCommandKind.path:
          final p = _buildPath(m);
          if (p != null) {
            _paintWithFillAndStroke(
              m,
              (paint) => canvas.drawPath(p, paint),
              defaultStroke: m['fill'] == null,
            );
          }
        case KitModCanvasCommandKind.linearGradient:
          _drawLinearGradient(canvas, size, m);
        case KitModCanvasCommandKind.radialGradient:
          _drawRadialGradient(canvas, size, m);
        case KitModCanvasCommandKind.text:
          _drawText(canvas, m);
      }
    }

    while (savedClips > 0) {
      canvas.restore();
      savedClips--;
    }
    canvas.restore();
  }

  void _drawShapeRect(
    Canvas canvas,
    Rect rect,
    Map<String, Object?> m, {
    required double radius,
  }) {
    _paintWithFillAndStroke(m, (paint) {
      if (radius > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(radius)),
          paint,
        );
      } else {
        canvas.drawRect(rect, paint);
      }
    });
  }

  void _paintWithFillAndStroke(
    Map<String, Object?> m,
    void Function(Paint paint) draw, {
    bool defaultStroke = false,
  }) {
    final hasFill = m['fill'] != null || (!defaultStroke && m['stroke'] == null);
    final hasStroke = m['stroke'] != null || defaultStroke;
    if (hasFill) {
      final fillColor = _resolveColor(m['fill'] ?? m['color'], palette['accent']!);
      final op = _d(m['opacity'], 1.0).clamp(0.0, 1.0);
      draw(
        Paint()
          ..style = PaintingStyle.fill
          ..color = fillColor.withValues(alpha: fillColor.a * op)
          ..isAntiAlias = true,
      );
    }
    if (hasStroke && (m['stroke'] != null || defaultStroke)) {
      draw(_strokePaint(m));
    }
  }

  Paint _strokePaint(Map<String, Object?> m) {
    final c = _resolveColor(m['stroke'] ?? m['color'], palette['primary']!);
    final op = _d(m['opacity'], 1.0).clamp(0.0, 1.0);
    return Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _d(m['strokeWidth'], 2.0).clamp(0.25, 64.0)
      ..strokeCap = m['cap'] == 'square'
          ? StrokeCap.square
          : (m['cap'] == 'butt' ? StrokeCap.butt : StrokeCap.round)
      ..strokeJoin = StrokeJoin.round
      ..color = c.withValues(alpha: c.a * op)
      ..isAntiAlias = true;
  }

  void _drawLinearGradient(Canvas canvas, Size size, Map<String, Object?> m) {
    final rect = _readRect(m, size);
    final colors = _resolveColorList(m['colors']);
    if (colors.length < 2) return;
    final begin = Offset(_d(m['x1'], rect.left), _d(m['y1'], rect.top));
    final end = Offset(_d(m['x2'], rect.right), _d(m['y2'], rect.bottom));
    final paint = Paint()
      ..shader = ui.Gradient.linear(begin, end, colors, _resolveStops(m['stops'], colors.length));
    final r = _d(m['r'] ?? m['radius'], 0);
    if (r > 0) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), paint);
    } else {
      canvas.drawRect(rect, paint);
    }
  }

  void _drawRadialGradient(Canvas canvas, Size size, Map<String, Object?> m) {
    final center = Offset(_d(m['x'], size.width / 2), _d(m['y'], size.height / 2));
    final radius = _d(m['r'] ?? m['radius'], math.min(size.width, size.height) / 2);
    final colors = _resolveColorList(m['colors']);
    if (colors.length < 2 || radius <= 0) return;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        radius,
        colors,
        _resolveStops(m['stops'], colors.length),
      );
    canvas.drawCircle(center, radius, paint);
  }

  void _drawText(Canvas canvas, Map<String, Object?> m) {
    final text = m['text']?.toString() ?? '';
    if (text.isEmpty) return;
    final color = _resolveColor(m['color'] ?? m['fill'], palette['primary']!);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: _d(m['fontSize'], 12).clamp(6.0, 120.0),
          fontWeight: m['fontWeight'] == 'bold'
              ? FontWeight.w700
              : (m['fontWeight'] == 'medium' ? FontWeight.w500 : FontWeight.w400),
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = _d(m['x'], 0);
    final dy = _d(m['y'], 0);
    if (m['align'] == 'center') dx -= tp.width / 2;
    if (m['align'] == 'right' || m['align'] == 'end') dx -= tp.width;
    tp.paint(canvas, Offset(dx, dy));
  }

  Path? _buildPath(Map<String, Object?> m) {
    final path = Path();
    if (m['points'] is List) {
      final pts = <Offset>[];
      for (final raw in m['points'] as List) {
        if (raw is List && raw.length >= 2) {
          pts.add(Offset(_d(raw[0], 0), _d(raw[1], 0)));
        } else if (raw is Map) {
          pts.add(Offset(_d(raw['x'], 0), _d(raw['y'], 0)));
        }
      }
      if (pts.isEmpty) return null;
      path.moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      if (m['close'] == true) path.close();
      return path;
    }
    if (m['ops'] is List) {
      for (final raw in m['ops'] as List) {
        if (raw is! Map) continue;
        switch (raw['op']?.toString()) {
          case 'moveTo':
            path.moveTo(_d(raw['x'], 0), _d(raw['y'], 0));
          case 'lineTo':
            path.lineTo(_d(raw['x'], 0), _d(raw['y'], 0));
          case 'quadTo':
            path.quadraticBezierTo(
              _d(raw['cx'], 0),
              _d(raw['cy'], 0),
              _d(raw['x'], 0),
              _d(raw['y'], 0),
            );
          case 'cubicTo':
            path.cubicTo(
              _d(raw['cx1'], 0),
              _d(raw['cy1'], 0),
              _d(raw['cx2'], 0),
              _d(raw['cy2'], 0),
              _d(raw['x'], 0),
              _d(raw['y'], 0),
            );
          case 'close':
            path.close();
        }
      }
      return path;
    }
    return null;
  }

  Rect _readRect(Map<String, Object?> m, Size size) => Rect.fromLTWH(
    _d(m['x'], 0),
    _d(m['y'], 0),
    _d(m['w'] ?? m['width'], size.width),
    _d(m['h'] ?? m['height'], size.height),
  );

  double _d(Object? raw, double fallback) =>
      raw is num && raw.isFinite ? raw.toDouble() : fallback;

  Color _resolveColor(Object? raw, Color fallback) {
    if (raw is int) return Color(raw <= 0xffffff ? (0xff000000 | raw) : raw);
    if (raw is String) {
      final clean = raw.trim();
      final token = palette[clean.toLowerCase()];
      if (token != null) return token;
      if (clean.startsWith('#')) {
        final hex = clean.substring(1);
        final val = int.tryParse(hex, radix: 16);
        if (val != null) {
          return Color(hex.length <= 6 ? (0xff000000 | val) : val);
        }
      }
    }
    return fallback;
  }

  List<Color> _resolveColorList(Object? raw) {
    if (raw is! List) return const <Color>[];
    return <Color>[
      for (final c in raw) _resolveColor(c, palette['accent']!),
    ];
  }

  List<double>? _resolveStops(Object? raw, int len) {
    if (raw is! List || raw.length != len) return null;
    return <double>[
      for (final s in raw) _d(s, 0).clamp(0.0, 1.0),
    ];
  }

  @override
  bool shouldRepaint(_KitModCanvasPainter old) =>
      old.commands != commands || old.palette['accent'] != palette['accent'];
}
