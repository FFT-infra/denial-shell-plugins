import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:flutter/widgets.dart';

import 'dux_theme.dart';

/// 1:1 translation of `Widgets/BatteryMeter.qml` (horizontal solid style).
///
/// Draws the exact Dux bar gauge: a 16px tall rounded body with the level
/// number inside, a translucent track at the fill colour, a 2px terminal cap
/// after a 1.5px gap, and an optional charging bolt. The body widens from
/// 28px to 32px at full charge so a three-digit level still fits.
class DuxBatteryMeter extends StatelessWidget {
  const DuxBatteryMeter({
    required this.level,
    this.charging = false,
    this.available = true,
    this.scale = 1.0,
    super.key,
  });

  /// 0 to 100; null renders an unavailable placeholder.
  final int? level;
  final bool charging;
  final bool available;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final pct = (level ?? 0).clamp(0, 100).toInt();
    final lowState = available && !charging && pct <= 20;
    final fill = !available
        ? c.textMuted.withValues(alpha: 0.38)
        : lowState
        ? c.danger
        : charging
        ? c.success
        : c.primary;
    final track = fill.withValues(alpha: 0.36);
    final bodyW = (pct >= 100 ? 32.0 : 28.0) * scale;
    final bodyH = 16.0 * scale;
    final capW = 2.0 * scale;
    final capGap = 1.5 * scale;
    final ink = DuxThemeColors.inkOn(fill);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: bodyW + capGap + capW,
          height: bodyH,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CustomPaint(
                size: Size(bodyW + capGap + capW, bodyH),
                painter: _DuxBatteryMeterPainter(
                  bodyWidth: bodyW,
                  bodyHeight: bodyH,
                  fillWidth: (pct / 100 * bodyW).clamp(4.0 * scale, bodyW),
                  capWidth: capW,
                  capGap: capGap,
                  radius: 4.5 * scale,
                  track: track,
                  fill: fill,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(right: capW + capGap),
                child: Text(
                  available ? '$pct' : '--',
                  style: TextStyle(
                    fontSize: 10.5 * scale,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    color: ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (charging) ...<Widget>[
          SizedBox(width: 3 * scale),
          BarGlyph(BarIcons.boltFill, size: 11 * scale, color: c.success),
        ],
      ],
    );
  }
}

class _DuxBatteryMeterPainter extends CustomPainter {
  const _DuxBatteryMeterPainter({
    required this.bodyWidth,
    required this.bodyHeight,
    required this.fillWidth,
    required this.capWidth,
    required this.capGap,
    required this.radius,
    required this.track,
    required this.fill,
  });

  final double bodyWidth;
  final double bodyHeight;
  final double fillWidth;
  final double capWidth;
  final double capGap;
  final double radius;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, bodyWidth, bodyHeight),
      Radius.circular(radius),
    );
    canvas.drawRRect(body, Paint()..color = track);
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, fillWidth, bodyHeight),
        Radius.circular(radius),
      ),
      Paint()..color = fill,
    );
    canvas.restore();
    final capH = bodyHeight * (7 / 16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          bodyWidth + capGap,
          (bodyHeight - capH) / 2,
          capWidth,
          capH,
        ),
        Radius.circular(1 * capWidth / 2),
      ),
      Paint()..color = fill.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _DuxBatteryMeterPainter old) =>
      old.bodyWidth != bodyWidth ||
      old.bodyHeight != bodyHeight ||
      old.fillWidth != fillWidth ||
      old.track != track ||
      old.fill != fill;
}
