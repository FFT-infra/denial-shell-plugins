import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../l10n.dart';

/// Whether the Clock widget draws a digital face instead of analog hands.
final ValueNotifier<bool> widgetClockDigital = ValueNotifier<bool>(
  kitStore.read()['widgetClockDigital'] == true,
);

void setWidgetClockDigital(bool digital) {
  widgetClockDigital.value = digital;
  kitStore.put('widgetClockDigital', digital);
}


// ── Shared Ring & Gauge ──

class WidgetRing extends StatelessWidget {
  const WidgetRing({
    required this.level,
    required this.colour,
    required this.child,
    this.stroke = 7.0,
  });

  final double level;
  final Color colour;
  final double stroke;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: level.clamp(0.0, 1.0)),
      duration: KitMotion.duration(context, KitMotion.fillSlow),
      curve: KitMotion.outCubic,
      builder: (context, value, child) => CustomPaint(
        painter: _RingPainter(
          level: value,
          colour: colour,
          stroke: stroke,
          track: context.shellTheme.colors.textPrimary.withValues(alpha: 0.12),
        ),
        child: child,
      ),
      child: Center(child: child),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.level,
    required this.colour,
    required this.track,
    required this.stroke,
  });

  final double level;
  final Color colour;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (level > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * level,
        false,
        paint..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.level != level ||
      old.colour != colour ||
      old.track != track ||
      old.stroke != stroke;
}

class WidgetGauge extends StatelessWidget {
  const WidgetGauge({
    required this.level,
    required this.colour,
    required this.icon,
    required this.value,
    required this.caption,
    this.wide = false,
    this.lines = const <String>[],
    this.extra,
  });

  final bool wide;
  final List<String> lines;
  final Widget? extra;
  final double level;
  final Color colour;
  final IconData icon;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 88,
              height: 88,
              child: WidgetRing(
                level: level,
                colour: colour,
                child: BarGlyph(
                  icon,
                  size: 26,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  WidgetFit(
                    child: Text(
                      value,
                      style: BarType.display.copyWith(
                        fontSize: 32,
                        height: 1.1,
                        fontWeight: FontWeight.w500,
                        color: theme.colors.textPrimary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  for (final line in <String>[caption, ...lines])
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 12,
                        height: 1.35,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  if (extra != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SizedBox(height: 30, child: extra),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 56,
            height: 56,
            child: WidgetRing(
              level: level,
              colour: colour,
              child: BarGlyph(icon, size: 20, color: theme.colors.textPrimary),
            ),
          ),
          const Spacer(),
          WidgetFit(
            child: Text(
              value,
              style: BarType.display.copyWith(
                fontSize: 28,
                height: 1.1,
                fontWeight: FontWeight.w500,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BarType.caption.copyWith(
              fontSize: 12,
              color: theme.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}


String widgetSpan(BuildContext context, Duration span) {
  final hours = span.inHours, minutes = span.inMinutes % 60;
  final short = context.tr('{} min', minutes);
  return hours > 0 ? '${context.tr('{} h', hours)} $short' : short;
}

class WidgetDualNetSparkPainter extends CustomPainter {
  const WidgetDualNetSparkPainter({
    required this.rxSamples,
    required this.txSamples,
    required this.rxColour,
    required this.txColour,
  });

  final List<double> rxSamples;
  final List<double> txSamples;
  final Color rxColour;
  final Color txColour;

  @override
  void paint(Canvas canvas, Size size) {
    var peak = 1024.0;
    for (final v in rxSamples) {
      if (v > peak) peak = v;
    }
    for (final v in txSamples) {
      if (v > peak) peak = v;
    }
    _draw(canvas, size, txSamples, peak, txColour, 0.10);
    _draw(canvas, size, rxSamples, peak, rxColour, 0.18);
  }

  void _draw(
    Canvas canvas,
    Size size,
    List<double> samples,
    double peak,
    Color colour,
    double fillAlpha,
  ) {
    if (samples.length < 2) return;
    final step = size.width / math.max(1, samples.length - 1);
    final line = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = step * i;
      final norm = (samples[i] / peak).clamp(0.0, 1.0);
      final y = size.height - 1 - norm * (size.height - 2);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..drawPath(area, Paint()..color = colour.withValues(alpha: fillAlpha))
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = colour,
      );
  }

  @override
  bool shouldRepaint(WidgetDualNetSparkPainter old) =>
      old.rxSamples != rxSamples ||
      old.txSamples != txSamples ||
      old.rxColour != rxColour ||
      old.txColour != txColour;
}

class WidgetSparkPainter extends CustomPainter {
  const WidgetSparkPainter({required this.samples, required this.colour});

  final List<double> samples;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / (LoadSeries.capacity - 1);
    final start = size.width - step * (samples.length - 1);
    final line = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = start + step * i;
      final y =
          size.height - 1 - samples[i].clamp(0.0, 1.0) * (size.height - 2);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(start, size.height)
      ..close();
    canvas
      ..drawPath(area, Paint()..color = colour.withValues(alpha: 0.18))
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = colour,
      );
  }

  @override
  bool shouldRepaint(WidgetSparkPainter old) =>
      old.samples != samples || old.colour != colour;
}

class WidgetFit extends StatelessWidget {
  const WidgetFit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: child,
  );
}
