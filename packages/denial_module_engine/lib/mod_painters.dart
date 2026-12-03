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
  });

  final String value;
  final String placeholder;
  final String icon;
  final Color fg;
  final double radius;
  final bool enabled;
  final ValueChanged<String> onChanged;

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
                  style: textStyle,
                  cursorColor: accent,
                  backgroundCursorColor: accent.withValues(alpha: 0.25),
                  readOnly: !widget.enabled,
                  onChanged: (next) {
                    setState(() {});
                    widget.onChanged(next);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
