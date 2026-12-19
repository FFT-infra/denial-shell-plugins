import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import '../shell_power_profiles.dart';
import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;
import 'calendar_widget.dart' show calendarRed;
import 'widgets_shared_primitives.dart';

// ── Clock Widget (S / M / L + Analog/Digital + 24h/Seconds options) ──

class ClockWidget extends StatefulWidget {
  const ClockWidget({
    required this.size,
    this.rawOptions = const <String, Object?>{},
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
  });

  final KitWidgetSize size;
  final Map<String, Object?> rawOptions;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<ClockWidget> createState() => _ClockWidgetState();
}

class _ClockWidgetState extends State<ClockWidget> {
  bool _occluded = false;
  late final Timer _tick = Timer.periodic(
    const Duration(seconds: 1),
    (_) {
      if (mounted && !_occluded) setState(() {});
    },
  );

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextOcc = DesktopVisibilityScope.maybeOf(context)?.occluded ?? false;
    if (nextOcc != _occluded) {
      final was = _occluded;
      _occluded = nextOcc;
      if (was && !_occluded && mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  String _hourText(DateTime now, {required bool format24h}) {
    if (format24h) return _two(now.hour);
    final h = ((now.hour + 11) % 12) + 1;
    return '$h';
  }

  void _toggleDigital(bool next) {
    setWidgetClockDigital(next);
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'digital': next,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final now = DateTime.now();
    final format24h = widget.options['format24h'] != false;
    final showSeconds = widget.options['showSeconds'] == true;
    final hasExplicitDigital = widget.rawOptions['digital'] is bool;
    return ValueListenableBuilder<bool>(
      valueListenable: widgetClockDigital,
      builder: (context, storedDigital, _) {
        final digital = hasExplicitDigital
            ? widget.rawOptions['digital'] == true
            : storedDigital;
        final hmText = '${_hourText(now, format24h: format24h)}:${_two(now.minute)}';
        final amPm = format24h ? '' : (now.hour >= 12 ? ' PM' : ' AM');
        final hmsText = '$hmText:${_two(now.second)}$amPm';
        final face = RepaintBoundary(
          child: CustomPaint(
            painter: _ClockPainter(
              now: now,
              ink: theme.colors.textPrimary,
              dim: theme.colors.textSecondary,
            ),
            child: const SizedBox.expand(),
          ),
        );
        if (widget.size == KitWidgetSize.small) {
          if (digital) {
            return GestureDetector(
              onDoubleTap: () => _toggleDigital(false),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      localizedWeekday(context.kitL10n, now.weekday).toUpperCase(),
                      maxLines: 1,
                      style: BarType.section.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: calendarRed,
                      ),
                    ),
                    const Spacer(),
                    WidgetFit(
                      child: Text(
                        hmText,
                        style: BarType.display.copyWith(
                          fontSize: 40,
                          height: 1.05,
                          fontWeight: FontWeight.w300,
                          letterSpacing: -1.5,
                          color: theme.colors.textPrimary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      ':${_two(now.second)}$amPm ${now.timeZoneName}',
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return GestureDetector(
            onDoubleTap: () => _toggleDigital(true),
            child: Padding(padding: const EdgeInsets.all(12), child: face),
          );
        }

        if (widget.size == KitWidgetSize.large) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: Center(child: AspectRatio(aspectRatio: 1, child: face)),
                ),
                const SizedBox(height: 12),
                Text(
                  showSeconds || format24h ? hmsText : '$hmText$amPm',
                  style: BarType.display.copyWith(
                    fontSize: 32,
                    fontWeight: FontWeight.w300,
                    letterSpacing: -1,
                    color: theme.colors.textPrimary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${localizedWeekday(context.kitL10n, now.weekday)} ${localizedMonth(context.kitL10n, now.month)} ${now.day}, ${now.timeZoneName}',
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

        // Medium (2×1)
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          child: Row(
            children: <Widget>[
              AspectRatio(aspectRatio: 1, child: face),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    WidgetFit(
                      child: Text(
                        localizedWeekday(context.kitL10n, now.weekday)
                            .toUpperCase(),
                        maxLines: 1,
                        style: BarType.section.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: calendarRed,
                        ),
                      ),
                    ),
                    WidgetFit(
                      child: Text(
                        showSeconds ? hmsText : '$hmText$amPm',
                        style: BarType.display.copyWith(
                          fontSize: 40,
                          height: 1.15,
                          fontWeight: FontWeight.w300,
                          letterSpacing: -1,
                          color: theme.colors.textPrimary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      '${localizedMonth(context.kitL10n, now.month)} ${now.day}, ${now.timeZoneName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 12,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ClockPainter extends CustomPainter {
  const _ClockPainter({
    required this.now,
    required this.ink,
    required this.dim,
  });

  final DateTime now;
  final Color ink;
  final Color dim;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = ink.withValues(alpha: 0.07));
    Offset at(double turns, double length) =>
        c +
        Offset(math.sin(turns * 2 * math.pi), -math.cos(turns * 2 * math.pi)) *
            length;
    for (var i = 0; i < 60; i++) {
      final hour = i % 5 == 0;
      canvas.drawLine(
        at(i / 60, r * (hour ? 0.84 : 0.90)),
        at(i / 60, r * 0.94),
        Paint()
          ..color = hour ? ink : dim.withValues(alpha: 0.5)
          ..strokeWidth = hour ? 1.6 : 0.8
          ..strokeCap = StrokeCap.round,
      );
    }
    void hand(double turns, double length, double width, Color colour) =>
        canvas.drawLine(
          at(turns, -r * 0.1),
          at(turns, r * length),
          Paint()
            ..color = colour
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
    final minutes = now.minute + now.second / 60;
    hand((now.hour % 12 + minutes / 60) / 12, 0.48, 4, ink);
    hand(minutes / 60, 0.72, 3, ink);
    hand(now.second / 60, 0.78, 1.2, macOrange);
    canvas.drawCircle(c, 2.6, Paint()..color = macOrange);
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.now.second != now.second ||
      old.now.minute != now.minute ||
      old.now.hour != now.hour ||
      old.ink != ink ||
      old.dim != dim;
}


// ── Battery Widget (S / M / L — host + UPower peripherals + Energy Mode) ──

class BatteryWidget extends ConsumerWidget {
  const BatteryWidget({required this.services, required this.size});

  final ShellServices services;
  final KitWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final battery = ref.watch(services.battery);
    final upower = ref.watch(upowerProvider).snapshot;
    final plugged = battery.charging || (upower?.onBattery == false);
    final capacity = battery.capacity;
    final cells = upower?.batteries ?? const [];

    if (size == KitWidgetSize.small) {
      return WidgetGauge(
        level: (capacity ?? 0) / 100,
        colour: capacity != null && capacity <= 20 && !plugged
            ? macRed
            : macGreen,
        icon: plugged ? BarIcons.boltFill : BarIcons.batteryFull,
        value: capacity == null ? '--' : '$capacity%',
        caption: context.tr(plugged ? 'Charging' : 'On Battery'),
      );
    }

    if (size == KitWidgetSize.large) {
      final power = ref.watch(desktopPowerModesProvider);
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(
                  plugged ? BarIcons.boltFill : BarIcons.batteryFull,
                  size: 16,
                  color: macGreen,
                ),
                const SizedBox(width: 6),
                Text(
                  context.tr('Battery'),
                  style: BarType.title.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  capacity == null ? '--' : '$capacity%',
                  style: BarType.title.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: <Widget>[
                  if (cells.isEmpty)
                    _BatteryDeviceRow(
                      name: context.tr('This Device'),
                      pct: capacity ?? 0,
                      charging: plugged,
                    )
                  else
                    for (final dev in cells.take(4))
                      _BatteryDeviceRow(
                        name: dev.displayName.isEmpty
                            ? context.tr('This Device')
                            : dev.displayName,
                        pct: (dev.percentage ?? capacity ?? 0).round(),
                        charging: dev.state.name == 'charging',
                        detail: dev.energyRate != null && dev.energyRate! > 0
                            ? '${dev.energyRate!.toStringAsFixed(1)} W'
                            : null,
                      ),
                ],
              ),
            ),
            if (power.systemAvailable) ...<Widget>[
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final available =
                      ref.watch(availablePowerProfilesProvider).asData?.value ??
                      const <String>[];
                  final offered = filterOfferedPowerProfiles(
                    const <(String, String)>[
                      ('power-save', 'Low Power'),
                      ('balanced', 'Automatic'),
                      ('performance', 'High Power'),
                    ],
                    (entry) => entry.$1,
                    available,
                  );
                  return Row(
                    children: <Widget>[
                      for (var i = 0; i < offered.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Pressable(
                            onTap: () => ref
                                .read(desktopPowerModesProvider.notifier)
                                .selectSystemProfile(offered[i].$1),
                            scale: Pressable.small,
                            wash: true,
                            shape: BorderRadius.circular(style.pill(28)),
                            child: Container(
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  style.pill(28),
                                ),
                                color: power.systemProfile == offered[i].$1
                                    ? style.accent(theme)
                                    : theme.colors.textPrimary.withValues(
                                        alpha: 0.08,
                                      ),
                              ),
                              child: Text(
                                context.tr(offered[i].$2),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.caption.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: power.systemProfile == offered[i].$1
                                      ? style.onAccent(theme)
                                      : theme.colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      );
    }

    // Medium (2×1): if multiple batteries exist, show macOS multi-ring grid;
    // otherwise show host gauge + time remaining & wattage.
    if (cells.length > 1) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            for (final dev in cells.take(4))
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: WidgetRing(
                        level: (dev.percentage ?? 0) / 100,
                        stroke: 5.5,
                        colour: (dev.percentage ?? 100) <= 20 ? macRed : macGreen,
                        child: Text(
                          '${(dev.percentage ?? 0).round()}%',
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      dev.displayName.isEmpty
                          ? context.tr('Battery')
                          : dev.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    final cell = cells.firstOrNull;
    final left = plugged ? cell?.timeToFull : cell?.timeToEmpty;
    final rate = cell?.energyRate;
    return WidgetGauge(
      wide: true,
      lines: <String>[
        if (left != null && left > Duration.zero)
          context.tr(
            plugged ? '{} until full' : '{} remaining',
            widgetSpan(context, left),
          ),
        if (rate != null && rate > 0) '${rate.toStringAsFixed(1)} W',
      ],
      level: (capacity ?? 0) / 100,
      colour: capacity != null && capacity <= 20 && !plugged
          ? macRed
          : macGreen,
      icon: plugged ? BarIcons.boltFill : BarIcons.batteryFull,
      value: capacity == null ? '--' : '$capacity%',
      caption: context.tr(plugged ? 'Charging' : 'On Battery'),
    );
  }
}

class _BatteryDeviceRow extends StatelessWidget {
  const _BatteryDeviceRow({
    required this.name,
    required this.pct,
    required this.charging,
    this.detail,
  });

  final String name;
  final int pct;
  final bool charging;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colour = pct <= 20 && !charging ? macRed : macGreen;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              if (detail != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    detail!,
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              Text(
                '$pct%',
                style: BarType.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: <Widget>[
                  ColoredBox(
                    color: theme.colors.textPrimary.withValues(alpha: 0.12),
                    child: const SizedBox.expand(),
                  ),
                  FractionallySizedBox(
                    widthFactor: (pct / 100).clamp(0.0, 1.0),
                    child: ColoredBox(
                      color: colour,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

