import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'panels/calendar_widget.dart';
import 'panels/nc_card.dart';
import 'panels/nc_parts.dart';
import 'panels/weather_forecast_views.dart';
import 'panels/weather_widget.dart';

class ShellMediaPlayerAtom extends ConsumerWidget {
  const ShellMediaPlayerAtom({required this.services, required this.compact, super.key});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final playing = playback?.playing ?? false;
    final title = playback?.title ?? '';
    final artist = playback?.artistLabel ?? '';
    final zh = kitIsChinese(context);
    final displayTitle = title.isNotEmpty
        ? title
        : (zh ? '未在播放' : 'Not Playing');

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Pressable(
            onTap: commands.playPause,
            scale: Pressable.small,
            child: Icon(
              playing ? KitIcons.pauseFill : KitIcons.playFill,
              size: 13.5,
              color: playing ? style.accent(theme) : theme.colors.textPrimary,
            ),
          ),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.menuRow.copyWith(
                fontSize: 12,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
        ],
      );
    }

    return GlassCard(
      radius: style.corner(13),
      tier: KitTier.card,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.title.copyWith(
                      fontSize: 13,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  if (artist.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.2,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: (playback?.canGoPrevious ?? true)
                  ? commands.previous
                  : null,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Icon(
                  KitIcons.backward,
                  size: 14,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Pressable(
              onTap: commands.playPause,
              scale: Pressable.small,
              shape: const BorderRadius.all(Radius.circular(16)),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playing
                      ? style.accent(theme)
                      : theme.colors.textPrimary.withValues(alpha: 0.14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  playing ? KitIcons.pauseFill : KitIcons.playFill,
                  size: 13.5,
                  color: playing
                      ? style.onAccent(theme)
                      : theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Pressable(
              onTap: (playback?.canGoNext ?? true) ? commands.next : null,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Icon(
                  KitIcons.forward,
                  size: 14,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShellVitalsStripAtom extends ConsumerWidget {
  const ShellVitalsStripAtom({required this.compact, required this.detailed, super.key});

  final bool compact;
  final bool detailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(systemTelemetryProvider);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final cpu = ((telemetry.cpuUsage ?? 0) * 100).round().clamp(0, 100);
    final ram = (telemetry.memory.ramUsageRatio * 100).round().clamp(0, 100);
    final temp = telemetry.temperatureC?.round();

    if (compact) {
      return Text(
        'CPU $cpu% / RAM $ram%',
        style: KitTypography.caption.copyWith(
          fontSize: 11.5,
          color: theme.colors.textPrimary,
        ),
      );
    }

    Widget metric(String label, String value, double ratio, Color color) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(style.corner(10)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: KitTypography.caption.copyWith(
                          fontSize: 9.8,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      value,
                      maxLines: 1,
                      style: KitTypography.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colors.textPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: ratio.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: <Widget>[
        metric('CPU', '$cpu%', cpu / 100.0, accent),
        const SizedBox(width: 6),
        metric('RAM', '$ram%', ram / 100.0, const Color(0xff30d158)),
        if (temp != null || detailed) ...<Widget>[
          const SizedBox(width: 6),
          metric(
            'TEMP',
            temp != null ? '$temp°C' : '--',
            ((temp ?? 0) / 100.0).clamp(0.0, 1.0),
            const Color(0xffff9f0a),
          ),
        ],
      ],
    );
  }
}

class ShellDigitalClockAtom extends ConsumerWidget {
  const ShellDigitalClockAtom({required this.compact, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final theme = context.shellTheme;
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final dateStr = calendarDayLabel(context, now);
    if (compact) {
      return Row(
        children: <Widget>[
          Text(
            '$hh:$mm',
            style: KitTypography.clock.copyWith(
              fontSize: 18,
              color: theme.colors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              dateStr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 12,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '$hh:$mm',
          style: KitTypography.display.copyWith(
            fontSize: 28,
            color: theme.colors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          dateStr,
          style: KitTypography.menuRow.copyWith(
            fontSize: 12.5,
            color: theme.colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class ShellWeatherSummaryAtom extends StatefulWidget {
  const ShellWeatherSummaryAtom({required this.compact, super.key});

  final bool compact;

  @override
  State<ShellWeatherSummaryAtom> createState() => ShellWeatherSummaryAtomState();
}

class ShellWeatherSummaryAtomState extends State<ShellWeatherSummaryAtom> {
  WeatherSummary? _summary = cachedWeatherSummary;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final data = await fetchWeatherSummary();
    if (mounted && data != null) setState(() => _summary = data);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final s = _summary;
    final zh = kitIsChinese(context);
    final icon = s?.icon ?? KitIcons.sunMaxFill;
    final city = s?.city ?? (zh ? '本地天气' : 'Weather');
    final condition = s != null
        ? '${s.condition}  H:${s.highC}° L:${s.lowC}°'
        : (zh ? '更新中…' : 'Updating…');
    final tempLabel = s != null ? '${s.tempC}°' : '--°';
    final hasForecast =
        s != null && (s.hourly.isNotEmpty || s.daily.isNotEmpty);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: hasForecast ? () => setState(() => _expanded = !_expanded) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(style.corner(11)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        city,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.title.copyWith(
                          fontSize: 12,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                      Text(
                        condition,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  tempLabel,
                  style: KitTypography.title.copyWith(
                    fontSize: 16,
                    color: theme.colors.textPrimary,
                  ),
                ),
                if (hasForecast) ...<Widget>[
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? KitIcons.chevronUp : KitIcons.chevronDown,
                    size: 11,
                    color: theme.colors.textSecondary,
                  ),
                ],
              ],
            ),
            if (!widget.compact && s != null && s.hourly.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              WeatherHourlyForecastStrip(
                hourly: s.hourly,
                ink: theme.colors.textPrimary,
                sub: theme.colors.textSecondary,
                accent: accent,
                maxItems: _expanded ? 24 : 6,
                compact: !_expanded,
              ),
            ],
            if (_expanded && s != null && s.daily.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Container(
                height: 1,
                color: theme.colors.textPrimary.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 6),
              WeatherDailyForecastList(
                daily: s.daily,
                ink: theme.colors.textPrimary,
                sub: theme.colors.textSecondary,
                accent: accent,
                zh: zh,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ShellNotificationsFeedAtom extends ConsumerStatefulWidget {
  const ShellNotificationsFeedAtom({
    required this.services,
    required this.showDnd,
    required this.maxHeight,
    super.key,
  });

  final ShellServices services;
  final bool showDnd;
  final double maxHeight;

  @override
  ConsumerState<ShellNotificationsFeedAtom> createState() =>
      ShellNotificationsFeedAtomState();
}

class _FeedNcHost implements NcHost {
  @override
  final ValueNotifier<bool> keys = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<bool> glass = ValueNotifier<bool>(true);

  @override
  double get outward => 1.0;

  @override
  bool get framed => true;

  @override
  void attach(int id, FocusNode node) {}

  @override
  void detach(int id, FocusNode node) {}

  @override
  void leave(int id) {}

  @override
  void showMenu(Rect anchor, List<NcMenuItem> items) {}

  void dispose() {
    keys.dispose();
    glass.dispose();
  }
}

class ShellNotificationsFeedAtomState
    extends ConsumerState<ShellNotificationsFeedAtom> {
  final _FeedNcHost _host = _FeedNcHost();

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final state = ref.watch(desktopNotificationsProvider);
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    final groups = state.groups;
    final zh = kitIsChinese(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              zh ? '通知' : 'Notifications',
              style: KitTypography.section.copyWith(
                color: theme.colors.textPrimary,
              ),
            ),
            const Spacer(),
            if (widget.showDnd) ...<Widget>[
              Text(
                zh ? '勿扰' : 'DND',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Transform.scale(
                scale: 0.78,
                child: KitSwitch(
                  value: state.doNotDisturb,
                  onChanged: (_) => notifier.toggleDoNotDisturb(),
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (groups.isNotEmpty)
              Pressable(
                onTap: notifier.clearAll,
                scale: Pressable.small,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Text(
                    zh ? '清空' : 'Clear',
                    style: KitTypography.caption.copyWith(
                      color: KitStyle.of(context).accent(theme),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  KitIcons.bellSlash,
                  size: 20,
                  color: theme.colors.textSecondary.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 6),
                Text(
                  zh ? '暂无通知' : 'No Notifications',
                  style: KitTypography.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: NcScope(
              host: _host,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: groups.length,
                itemBuilder: (context, index) {
                  final note = groups[index].newest.notification;
                  return NcCard(
                    key: ValueKey<int>(note.id),
                    notification: note,
                    services: widget.services,
                    index: 0,
                    gap: 6,
                    clearable: note.clearable,
                    onTap: () {
                      notifier.invokeDefaultAction(note.id);
                      unawaited(
                        shellActions.dispatch(
                          const ShellActionEnvelope(id: 'surface.close'),
                        ),
                      );
                    },
                    onDismiss: (_) => notifier.dismiss(note.id),
                    onAction: (key) => notifier.invokeAction(note.id, key),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class ShellCalendarAtom extends ConsumerWidget {
  const ShellCalendarAtom({
    required this.compact,
    required this.host,
    required this.options,
    super.key,
  });

  final bool compact;
  final KitModHost host;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    if (compact || host == KitModHost.bar) {
      return Text(
        calendarDayLabel(context, now),
        style: KitTypography.menuRow.copyWith(
          fontSize: 12,
          color: context.shellTheme.colors.textPrimary,
        ),
      );
    }
    if (host == KitModHost.controlCenter || host == KitModHost.drawer) {
      return const CompactMonthCalendar();
    }
    final sizeName = options['size']?.toString();
    final size = switch (sizeName) {
      'medium' => KitWidgetSize.medium,
      'large' => KitWidgetSize.large,
      _ => KitWidgetSize.small,
    };
    return CalendarWidget(size: size, options: options);
  }
}

class ShellAnalogClockAtom extends ConsumerWidget {
  const ShellAnalogClockAtom({required this.compact, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dim = compact ? 20.0 : 72.0;

    return SizedBox(
      width: dim,
      height: dim,
      child: CustomPaint(
        painter: _AnalogClockPainter(
          now: now,
          dialColor: theme.colors.textPrimary.withValues(alpha: 0.12),
          tickColor: theme.colors.textSecondary.withValues(alpha: 0.45),
          handColor: theme.colors.textPrimary,
          secondColor: style.accent(theme),
        ),
      ),
    );
  }
}

class _AnalogClockPainter extends CustomPainter {
  const _AnalogClockPainter({
    required this.now,
    required this.dialColor,
    required this.tickColor,
    required this.handColor,
    required this.secondColor,
  });

  final DateTime now;
  final Color dialColor;
  final Color tickColor;
  final Color handColor;
  final Color secondColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2;
    canvas.drawCircle(c, r, Paint()..color = dialColor);

    if (r >= 24) {
      final tickPaint = Paint()
        ..color = tickColor
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 12; i++) {
        final a = (i * 30 - 90) * math.pi / 180;
        final p1 = c + Offset(math.cos(a) * (r - 5), math.sin(a) * (r - 5));
        final p2 = c + Offset(math.cos(a) * (r - 2), math.sin(a) * (r - 2));
        canvas.drawLine(p1, p2, tickPaint);
      }
    }

    final hourAngle = ((now.hour % 12) + now.minute / 60.0) * 30 - 90;
    final minAngle = (now.minute + now.second / 60.0) * 6 - 90;
    final secAngle = now.second * 6.0 - 90;

    void hand(double deg, double lenRatio, double stroke, Color color) {
      final a = deg * math.pi / 180;
      canvas.drawLine(
        c,
        c + Offset(math.cos(a) * r * lenRatio, math.sin(a) * r * lenRatio),
        Paint()
          ..color = color
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    hand(hourAngle, 0.50, r >= 24 ? 2.4 : 1.5, handColor);
    hand(minAngle, 0.72, r >= 24 ? 1.8 : 1.1, handColor);
    if (r >= 24) {
      hand(secAngle, 0.78, 1.0, secondColor);
    }
    canvas.drawCircle(c, r >= 24 ? 2.4 : 1.4, Paint()..color = secondColor);
  }

  @override
  bool shouldRepaint(_AnalogClockPainter old) =>
      old.now.second != now.second ||
      old.now.minute != now.minute ||
      old.dialColor != dialColor ||
      old.tickColor != tickColor ||
      old.handColor != handColor ||
      old.secondColor != secondColor;
}

class ShellBatteryRingAtom extends ConsumerWidget {
  const ShellBatteryRingAtom({required this.services, required this.compact, super.key});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battery = ref.watch(services.battery);
    final pct = (battery.capacity ?? 100).clamp(0, 100);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ringColor = pct <= 20
        ? const Color(0xffff453a)
        : (battery.charging ? const Color(0xff30d158) : style.accent(theme));
    final dim = compact ? 22.0 : 54.0;

    return SizedBox(
      width: dim,
      height: dim,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CustomPaint(
            size: Size.square(dim),
            painter: _BatteryRingPainter(
              fraction: pct / 100.0,
              trackColor: theme.colors.textPrimary.withValues(alpha: 0.14),
              activeColor: ringColor,
              strokeWidth: compact ? 2.6 : 4.6,
            ),
          ),
          if (!compact)
            Text(
              '$pct%',
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: theme.colors.textPrimary,
              ),
            )
          else if (battery.charging)
            Icon(KitIcons.boltFill, size: 10, color: ringColor)
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _BatteryRingPainter extends CustomPainter {
  const _BatteryRingPainter({
    required this.fraction,
    required this.trackColor,
    required this.activeColor,
    required this.strokeWidth,
  });

  final double fraction;
  final Color trackColor;
  final Color activeColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final arc = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawOval(inset, track);
    final sweep = 2 * math.pi * fraction.clamp(0.0, 1.0);
    if (sweep > 0.01) {
      canvas.drawArc(inset, -math.pi / 2, sweep, false, arc);
    }
  }

  @override
  bool shouldRepaint(_BatteryRingPainter old) =>
      old.fraction != fraction ||
      old.trackColor != trackColor ||
      old.activeColor != activeColor ||
      old.strokeWidth != strokeWidth;
}
