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

part 'shell_info_atoms_extra.dart';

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
  const ShellVitalsStripAtom({
    required this.compact,
    required this.detailed,
    this.services,
    super.key,
  });

  final bool compact;
  final bool detailed;
  final ShellServices? services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(systemTelemetryProvider);
    final hostCpu = services == null ? null : ref.watch(services!.cpu).current;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final cpu = ((telemetry.cpuUsage ?? hostCpu ?? 0) * 100).round().clamp(
      0,
      100,
    );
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

class ShellDigitalClockAtom extends ConsumerStatefulWidget {
  const ShellDigitalClockAtom({
    required this.compact,
    this.options = const <String, Object?>{},
    super.key,
  });

  final bool compact;
  final Map<String, Object?> options;

  @override
  ConsumerState<ShellDigitalClockAtom> createState() =>
      _ShellDigitalClockAtomState();
}

class _ShellDigitalClockAtomState extends ConsumerState<ShellDigitalClockAtom> {
  Timer? _secTimer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(ShellDigitalClockAtom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options['clockShowSeconds'] !=
        widget.options['clockShowSeconds']) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    final wantSec = widget.options['clockShowSeconds'] == true;
    if (wantSec && _secTimer == null) {
      _secTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => mounted ? setState(() {}) : null,
      );
    } else if (!wantSec && _secTimer != null) {
      _secTimer?.cancel();
      _secTimer = null;
    }
  }

  @override
  void dispose() {
    _secTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseNow = ref.watch(clockProvider).value ?? DateTime.now();
    final showSeconds = widget.options['clockShowSeconds'] == true;
    final now = showSeconds ? DateTime.now() : baseNow;
    final format24h = widget.options['clock24h'] != false;
    final showDate = widget.options['clockShowDate'] != false;
    final theme = context.shellTheme;
    final hourVal = format24h ? now.hour : (((now.hour + 11) % 12) + 1);
    final hh = format24h ? hourVal.toString().padLeft(2, '0') : '$hourVal';
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = showSeconds ? ':${now.second.toString().padLeft(2, '0')}' : '';
    final amPm = format24h ? '' : (now.hour >= 12 ? ' PM' : ' AM');
    final timeLabel = '$hh:$mm$ss$amPm';
    final dateStr = calendarDayLabel(context, now);
    if (widget.compact) {
      return Row(
        children: <Widget>[
          Text(
            timeLabel,
            style: KitTypography.clock.copyWith(
              fontSize: 18,
              color: theme.colors.textPrimary,
            ),
          ),
          if (showDate) ...<Widget>[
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
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          timeLabel,
          style: KitTypography.display.copyWith(
            fontSize: showSeconds ? 24 : 28,
            color: theme.colors.textPrimary,
          ),
        ),
        if (showDate) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            dateStr,
            style: KitTypography.menuRow.copyWith(
              fontSize: 12.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class ShellWeatherSummaryAtom extends StatefulWidget {
  const ShellWeatherSummaryAtom({
    required this.compact,
    this.options = const <String, Object?>{},
    super.key,
  });

  final bool compact;
  final Map<String, Object?> options;

  @override
  State<ShellWeatherSummaryAtom> createState() => ShellWeatherSummaryAtomState();
}

class ShellWeatherSummaryAtomState extends State<ShellWeatherSummaryAtom> {
  WeatherSummary? _summary = cachedWeatherSummary;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _syncCityAndLoad();
  }

  @override
  void didUpdateWidget(ShellWeatherSummaryAtom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options['weatherCity'] != widget.options['weatherCity']) {
      _syncCityAndLoad(force: true);
    }
  }

  void _syncCityAndLoad({bool force = false}) {
    final city = widget.options['weatherCity']?.toString().trim() ?? '';
    if (city.isNotEmpty && city != widgetWeatherCity.value) {
      setWidgetWeatherCity(city);
      unawaited(_load(force: true));
      return;
    }
    unawaited(_load(force: force));
  }

  Future<void> _load({bool force = false}) async {
    final data = await fetchWeatherSummary(force: force);
    if (mounted && data != null) setState(() => _summary = data);
  }

  int _dispTemp(int c, bool fahrenheit) =>
      fahrenheit ? ((c * 9 / 5) + 32).round() : c;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final s = _summary;
    final zh = kitIsChinese(context);
    final fahrenheit =
        (widget.options['weatherUnit'] ?? widget.options['unit']) == 'f';
    final unitSuffix = fahrenheit ? '°F' : '°';
    final icon = s?.icon ?? KitIcons.sunMaxFill;
    final customCity = widget.options['weatherCity']?.toString().trim() ?? '';
    final city = s?.city ??
        (customCity.isNotEmpty
            ? customCity
            : (zh ? '本地天气' : 'Weather'));
    final condition = s != null
        ? '${s.condition}  H:${_dispTemp(s.highC, fahrenheit)}$unitSuffix L:${_dispTemp(s.lowC, fahrenheit)}$unitSuffix'
        : (zh ? '更新中…' : 'Updating…');
    final tempLabel = s != null
        ? '${_dispTemp(s.tempC, fahrenheit)}$unitSuffix'
        : '--$unitSuffix';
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
