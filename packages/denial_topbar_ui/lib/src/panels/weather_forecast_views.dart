import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter/widgets.dart';

/// Maps a WMO weather interpretation code to its SF-style [KitIcons] glyph and
/// canonical condition label (Rain -> raindrop/cloud rain, Snow -> cloud snow,
/// never misusing bolt or moon).
(IconData, String) weatherIconAndLabelForWmo(int code) {
  final desc = describeWmoCode(code);
  return (kitIconForName(desc.iconName, fallback: KitIcons.cloudFill), desc.condition);
}

/// Formats an epoch millisecond timestamp into `HH:00` (or `Now` for index 0).
String formatForecastHourLabel(int epochMs, {bool isFirst = false}) {
  if (isFirst) return 'Now';
  if (epochMs <= 0) return '--';
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${dt.hour.toString().padLeft(2, '0')}:00';
}

/// Formats an ISO date string (`YYYY-MM-DD`) into a compact weekday label.
String formatForecastWeekdayLabel(
  String isoDate, {
  bool isFirst = false,
  bool zh = false,
}) {
  if (isFirst) return zh ? '今天' : 'Today';
  final dt = DateTime.tryParse(isoDate);
  if (dt == null) return isoDate.length >= 5 ? isoDate.substring(5) : '--';
  const enDays = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const zhDays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  final idx = (dt.weekday - 1).clamp(0, 6);
  return zh ? zhDays[idx] : enDays[idx];
}

/// Compact horizontally scrollable 24-hour weather forecast strip backed by
/// [WeatherHourlyPoint] data from [WeatherService].
class WeatherHourlyForecastStrip extends StatelessWidget {
  const WeatherHourlyForecastStrip({
    required this.hourly,
    required this.ink,
    required this.sub,
    required this.accent,
    this.useFahrenheit = false,
    this.maxItems = 24,
    this.compact = false,
    super.key,
  });

  final List<WeatherHourlyPoint> hourly;
  final Color ink;
  final Color sub;
  final Color accent;
  final bool useFahrenheit;
  final int maxItems;
  final bool compact;

  int _fmtTemp(double c) =>
      useFahrenheit ? (c * 9 / 5 + 32).round() : c.round();

  @override
  Widget build(BuildContext context) {
    if (hourly.isEmpty) return const SizedBox.shrink();
    final items = hourly.take(maxItems).toList(growable: false);
    final height = compact ? 52.0 : 62.0;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => SizedBox(width: compact ? 8 : 10),
        itemBuilder: (context, idx) {
          final p = items[idx];
          final (icon, _) = weatherIconAndLabelForWmo(p.wmoCode);
          return SizedBox(
            width: compact ? 36 : 42,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  formatForecastHourLabel(p.timeMs, isFirst: idx == 0),
                  maxLines: 1,
                  style: BarType.caption.copyWith(
                    fontSize: compact ? 9.5 : 10,
                    color: sub,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 3 : 4),
                BarGlyph(icon, size: compact ? 13 : 14, color: accent),
                SizedBox(height: compact ? 3 : 4),
                Text(
                  '${_fmtTemp(p.tempC)}°',
                  maxLines: 1,
                  style: BarType.caption.copyWith(
                    fontSize: compact ? 10.5 : 11.5,
                    fontWeight: FontWeight.w600,
                    color: ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                if (!compact && p.precipProb > 0)
                  Text(
                    '${p.precipProb}%',
                    maxLines: 1,
                    style: BarType.caption.copyWith(
                      fontSize: 9,
                      color: accent.withValues(alpha: 0.85),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Compact 7-day weather forecast list with relative temperature range bars.
class WeatherDailyForecastList extends StatelessWidget {
  const WeatherDailyForecastList({
    required this.daily,
    required this.ink,
    required this.sub,
    required this.accent,
    this.useFahrenheit = false,
    this.zh = false,
    this.maxDays = 7,
    super.key,
  });

  final List<WeatherDailyPoint> daily;
  final Color ink;
  final Color sub;
  final Color accent;
  final bool useFahrenheit;
  final bool zh;
  final int maxDays;

  int _fmtTemp(double c) =>
      useFahrenheit ? (c * 9 / 5 + 32).round() : c.round();

  @override
  Widget build(BuildContext context) {
    if (daily.isEmpty) return const SizedBox.shrink();
    final rows = daily.take(maxDays).toList(growable: false);
    var minLow = rows.first.tempMinC;
    var maxHigh = rows.first.tempMaxC;
    for (final r in rows) {
      if (r.tempMinC < minLow) minLow = r.tempMinC;
      if (r.tempMaxC > maxHigh) maxHigh = r.tempMaxC;
    }
    final span = (maxHigh - minLow).abs() < 0.5 ? 1.0 : (maxHigh - minLow);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Builder(
              builder: (context) {
                final d = rows[i];
                final (icon, _) = weatherIconAndLabelForWmo(d.wmoCode);
                final startFrac =
                    ((d.tempMinC - minLow) / span).clamp(0.0, 1.0);
                final endFrac = ((d.tempMaxC - minLow) / span).clamp(
                  startFrac + 0.08,
                  1.0,
                );
                return Row(
                  children: <Widget>[
                    SizedBox(
                      width: 40,
                      child: Text(
                        formatForecastWeekdayLabel(
                          d.date,
                          isFirst: i == 0,
                          zh: zh,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w500,
                          color: ink,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 22,
                      child: BarGlyph(icon, size: 13.5, color: accent),
                    ),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${_fmtTemp(d.tempMinC)}°',
                        textAlign: TextAlign.right,
                        style: BarType.caption.copyWith(
                          fontSize: 10.8,
                          color: sub,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SizedBox(
                        height: 4,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final w = constraints.maxWidth;
                            final barLeft = w * startFrac;
                            final barWidth =
                                (w * (endFrac - startFrac)).clamp(6.0, w);
                            return Stack(
                              children: <Widget>[
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: ink.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: barLeft.clamp(0.0, w - barWidth),
                                  top: 0,
                                  bottom: 0,
                                  width: barWidth,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${_fmtTemp(d.tempMaxC)}°',
                        textAlign: TextAlign.right,
                        style: BarType.caption.copyWith(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w600,
                          color: ink,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
