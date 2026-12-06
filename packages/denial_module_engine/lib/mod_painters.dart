import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

class KitModRingPainter extends CustomPainter {
  const KitModRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = strokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(KitModRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

class KitModSparklinePainter extends CustomPainter {
  const KitModSparklinePainter({required this.series, required this.color});

  final List<double> series;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2 || size.width <= 0 || size.height <= 0) return;
    var minV = series.first;
    var maxV = series.first;
    for (final v in series) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    final span = (maxV - minV).abs() < 1e-6 ? 1.0 : (maxV - minV);
    final line = Path();
    final fill = Path();
    for (var i = 0; i < series.length; i++) {
      final x = size.width * i / (series.length - 1);
      final norm = (series[i] - minV) / span;
      final y = size.height - 2 - norm * math.max(1, size.height - 4);
      if (i == 0) {
        line.moveTo(x, y);
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
      } else {
        line.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height);
    fill.close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(KitModSparklinePainter old) =>
      old.color != color || old.series != series;
}

/// Smooth cubic-Bezier multi-series telemetry chart painter supporting
/// overlaid series (e.g. CPU + GPU + RAM or network RX + TX) on a shared scale.
class KitModMultiSeriesChartPainter extends CustomPainter {
  const KitModMultiSeriesChartPainter({
    required this.seriesList,
    required this.colors,
    this.fillAlpha = 0.22,
    this.strokeWidth = 1.8,
  });

  final List<List<double>> seriesList;
  final List<Color> colors;
  final double fillAlpha;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    double? minV;
    double? maxV;
    for (final s in seriesList) {
      for (final v in s) {
        if (!v.isFinite) continue;
        minV = minV == null ? v : math.min(minV, v);
        maxV = maxV == null ? v : math.max(maxV, v);
      }
    }
    if (minV == null || maxV == null) return;
    final span = (maxV - minV).abs() < 1e-6 ? 1.0 : (maxV - minV);

    for (var sIdx = 0; sIdx < seriesList.length; sIdx++) {
      final series = seriesList[sIdx];
      if (series.length < 2) continue;
      final color = colors[sIdx % colors.length];
      final pts = <Offset>[
        for (var i = 0; i < series.length; i++)
          Offset(
            size.width * i / (series.length - 1),
            size.height -
                2 -
                ((series[i] - minV) / span) * math.max(1.0, size.height - 4),
          ),
      ];

      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final midX = (p0.dx + p1.dx) * 0.5;
        line.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      if (fillAlpha > 0) {
        final fill = Path.from(line)
          ..lineTo(pts.last.dx, size.height)
          ..lineTo(pts.first.dx, size.height)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                color.withValues(alpha: fillAlpha),
                color.withValues(alpha: 0.01),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(KitModMultiSeriesChartPainter old) =>
      old.seriesList != seriesList ||
      old.colors != colors ||
      old.fillAlpha != fillAlpha ||
      old.strokeWidth != strokeWidth;
}

/// Material 3 Expressive wavy progress track painter (`barStyle: 'wavy'`),
/// supporting both horizontal and vertical orientations.
class KitModWavyBarPainter extends CustomPainter {
  const KitModWavyBarPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    this.vertical = false,
    this.wavelength = 14.0,
    this.amplitude = 2.6,
    this.strokeWidth = 2.8,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final bool vertical;
  final double wavelength;
  final double amplitude;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final p = progress.clamp(0.0, 1.0);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (!vertical) {
      final cy = size.height * 0.5;
      final splitX = size.width * p;
      final amp = math.min(amplitude, math.max(0.5, cy - strokeWidth * 0.6));
      if (splitX < size.width) {
        canvas.drawLine(
          Offset(math.min(size.width, splitX + 3), cy),
          Offset(size.width, cy),
          trackPaint,
        );
      }
      if (splitX > 1.0) {
        final wave = Path();
        const step = 1.5;
        for (double x = 0; x <= splitX; x += step) {
          final y = cy + math.sin((x / wavelength) * math.pi * 2) * amp;
          if (x == 0) {
            wave.moveTo(x, y);
          } else {
            wave.lineTo(x, y);
          }
        }
        canvas.drawPath(wave, activePaint);
      }
    } else {
      final cx = size.width * 0.5;
      final activeH = size.height * p;
      final splitY = size.height - activeH;
      final amp = math.min(amplitude, math.max(0.5, cx - strokeWidth * 0.6));
      if (splitY > 0) {
        canvas.drawLine(
          Offset(cx, 0),
          Offset(cx, math.max(0.0, splitY - 3)),
          trackPaint,
        );
      }
      if (activeH > 1.0) {
        final wave = Path();
        const step = 1.5;
        for (double dy = 0; dy <= activeH; dy += step) {
          final y = size.height - dy;
          final x = cx + math.sin((dy / wavelength) * math.pi * 2) * amp;
          if (dy == 0) {
            wave.moveTo(x, y);
          } else {
            wave.lineTo(x, y);
          }
        }
        canvas.drawPath(wave, activePaint);
      }
    }
  }

  @override
  bool shouldRepaint(KitModWavyBarPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.vertical != vertical ||
      old.wavelength != wavelength ||
      old.amplitude != amplitude ||
      old.strokeWidth != strokeWidth;
}

/// Lightweight Material-free text input for declarative modules (`input` node).
class KitModTextInput extends StatefulWidget {
  const KitModTextInput({
    required this.value,
    required this.placeholder,
    required this.icon,
    required this.fg,
    required this.radius,
    required this.enabled,
    required this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.multiline = false,
    this.obscureText = false,
  });

  final String value;
  final String placeholder;
  final String icon;
  final Color fg;
  final double radius;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool multiline;
  final bool obscureText;

  @override
  State<KitModTextInput> createState() => KitModTextInputState();
}

class KitModTextInputState extends State<KitModTextInput> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(KitModTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final textStyle = TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontSize: 12.5 * style.fontScale,
      color: widget.fg,
      decoration: TextDecoration.none,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: _focusNode.hasFocus
              ? accent.withValues(alpha: 0.72)
              : theme.colors.textPrimary.withValues(alpha: 0.14),
          width: 0.9,
        ),
      ),
      child: Row(
        children: <Widget>[
          if (widget.icon.isNotEmpty) ...<Widget>[
            Icon(
              kitIconForName(widget.icon),
              size: 13,
              color: theme.colors.textSecondary,
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[
                if (_controller.text.isEmpty)
                  IgnorePointer(
                    child: Text(
                      widget.placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ),
                EditableText(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: widget.autofocus,
                  obscureText: widget.obscureText,
                  maxLines: widget.obscureText ? 1 : (widget.multiline ? 4 : 1),
                  style: textStyle,
                  cursorColor: accent,
                  backgroundCursorColor: accent.withValues(alpha: 0.25),
                  readOnly: !widget.enabled,
                  onChanged: (next) {
                    setState(() {});
                    widget.onChanged(next);
                  },
                  onSubmitted: widget.onSubmitted,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
