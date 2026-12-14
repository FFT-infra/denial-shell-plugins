import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart' show MprisPlaybackState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/media_art.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import 'popovers.dart';
import 'widgets_shared_primitives.dart';

// ── System Monitor Widget (S / M / L — backed by shared systemTelemetryProvider) ──

class SystemWidget extends ConsumerStatefulWidget {
  const SystemWidget({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  ConsumerState<SystemWidget> createState() => _SystemWidgetState();
}

class _SystemWidgetState extends ConsumerState<SystemWidget> {
  int get _pollMs {
    final raw = widget.options['pollMs'];
    return raw is num && raw.isFinite ? raw.round().clamp(500, 10000) : 2000;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(systemTelemetryProvider.notifier)
            .setPollInterval(Duration(milliseconds: _pollMs));
      }
    });
  }

  @override
  void didUpdateWidget(covariant SystemWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options['pollMs'] != widget.options['pollMs']) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(systemTelemetryProvider.notifier)
              .setPollInterval(Duration(milliseconds: _pollMs));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final cpu = ref.watch(widget.services.cpu);
    final gpus = ref.watch(widget.services.gpus);
    final telemetry = ref.watch(systemTelemetryProvider);
    final load = cpu.current ?? telemetry.cpuUsage;
    final temperature = cpu.temperatureC ?? telemetry.temperatureC;
    final cpuHistory = cpu.history.length > 1
        ? cpu.history
        : telemetry.cpuHistory;
    final showGpu = widget.options['showGpu'] != false;
    final showTemp = widget.options['showTemp'] != false;
    final showSwap = widget.options['showSwap'] != false;
    final gpu = showGpu ? gpus.firstOrNull : null;
    final gpuLoad = gpu?.series.current;
    final gpuTemp = showTemp ? gpu?.series.temperatureC : null;
    final mem = telemetry.memory;
    final memRatio = mem.ramTotalBytes > 0 ? mem.ramUsageRatio : 0.0;
    final memText = mem.ramTotalBytes > 0
        ? '${mem.ramUsedGiB.toStringAsFixed(1)}/${mem.ramTotalGiB.toStringAsFixed(0)}G'
        : '--';
    final swapText = (showSwap && mem.hasSwap)
        ? '${mem.swapUsedGiB.toStringAsFixed(1)}/${mem.swapTotalGiB.toStringAsFixed(1)}G'
        : null;
    final hasNetSpark =
        telemetry.totalRxHistory.length > 1 ||
        telemetry.totalTxHistory.length > 1;
    final accent = style.accent(theme);
    final colour = (load ?? 0) > 0.8 ? macRed : accent;

    if (widget.size == KitWidgetSize.small) {
      final cap = gpuLoad != null
          ? 'GPU ${(gpuLoad * 100).round()}%${gpuTemp != null ? ' / ${gpuTemp.round()}°' : ''}'
          : (!showTemp || temperature == null
                ? context.tr('Processor')
                : '${temperature.round()}°C');
      return WidgetGauge(
        level: load ?? 0,
        colour: colour,
        icon: BarIcons.cpu,
        value: load == null ? '--' : '${(load * 100).round()}%',
        caption: cap,
      );
    }

    if (widget.size == KitWidgetSize.large) {
      Widget quad(
        String label,
        String val,
        double? pct,
        Color c, {
        String? sub,
      }) => Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(style.corner(13)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: BarType.caption.copyWith(
                      fontSize: 10,
                      color: theme.colors.textTertiary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
              ],
            ),
            const Spacer(),
            WidgetFit(
              child: Text(
                val,
                style: BarType.title.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            if (pct != null) ...<Widget>[
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 4,
                  child: Stack(
                    children: <Widget>[
                      ColoredBox(
                        color: theme.colors.textPrimary.withValues(alpha: 0.12),
                        child: const SizedBox.expand(),
                      ),
                      FractionallySizedBox(
                        widthFactor: pct.clamp(0.0, 1.0),
                        child: ColoredBox(
                          color: c,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.cpu, size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('System Monitor'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.title.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
                if (showTemp && temperature != null)
                  Text(
                    '${temperature.round()}°C',
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      color: theme.colors.textTertiary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: quad(
                      context.tr('Processor'),
                      load == null ? '--' : '${(load * 100).round()}%',
                      load ?? 0,
                      colour,
                      sub: (!showTemp || temperature == null)
                          ? null
                          : '${temperature.round()}°C',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: quad(
                      context.tr('Memory'),
                      memText,
                      memRatio,
                      macPurple,
                      sub: swapText != null ? 'SW $swapText' : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: gpu != null
                        ? quad(
                            'GPU (${gpu.label})',
                            gpuLoad == null
                                ? '--'
                                : '${(gpuLoad * 100).round()}%',
                            gpuLoad ?? 0,
                            (gpuLoad ?? 0) > 0.85 ? macRed : macOrange,
                            sub: gpuTemp == null ? null : '${gpuTemp.round()}°C',
                          )
                        : quad(
                            context.tr('Temperature'),
                            temperature == null
                                ? '--'
                                : '${temperature.round()}°C',
                            temperature == null
                                ? null
                                : (temperature / 100).clamp(0, 1),
                            (temperature ?? 0) > 75 ? macRed : macOrange,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: (showSwap && swapText != null)
                        ? quad(
                            context.tr('Swap'),
                            swapText,
                            mem.swapUsageRatio,
                            macBlue,
                            sub: '${(mem.swapUsageRatio * 100).round()}%',
                          )
                        : quad(
                            context.tr('Network'),
                            '↓ ${SystemTelemetryParsers.formatRate(telemetry.totalRxBytesPerSec)}',
                            null,
                            macGreen,
                            sub:
                                '↑ ${SystemTelemetryParsers.formatRate(telemetry.totalTxBytesPerSec)}',
                          ),
                  ),
                ],
              ),
            ),
            if (cpuHistory.length > 1 || hasNetSpark)
              ..._buildSystemSparklines(
                theme: theme,
                telemetry: telemetry,
                cpuHistory: cpuHistory,
                hasNetSpark: hasNetSpark,
                colour: colour,
              ),
          ],
        ),
      );
    }

    // Medium (2×1)
    return WidgetGauge(
      wide: true,
      lines: <String>[
        '${context.tr('Memory')}: $memText${swapText != null ? '  SW $swapText' : ''}',
        if (gpu != null)
          'GPU ${gpu.label}: ${gpuLoad == null ? '--' : '${(gpuLoad * 100).round()}%'}${gpuTemp != null ? ' (${gpuTemp.round()}°C)' : ''}',
      ],
      extra: hasNetSpark
          ? CustomPaint(
              painter: WidgetDualNetSparkPainter(
                rxSamples: telemetry.totalRxHistory,
                txSamples: telemetry.totalTxHistory,
                rxColour: macGreen,
                txColour: macBlue,
              ),
              child: const SizedBox.expand(),
            )
          : (cpuHistory.length > 1
                ? CustomPaint(
                    painter: WidgetSparkPainter(samples: cpuHistory, colour: colour),
                    child: const SizedBox.expand(),
                  )
                : null),
      level: load ?? 0,
      colour: colour,
      icon: BarIcons.cpu,
      value: load == null ? '--' : '${(load * 100).round()}%',
      caption: temperature == null
          ? context.tr('Processor')
          : '${context.tr('Processor')}: ${temperature.round()}°C',
    );
  }

  List<Widget> _buildSystemSparklines({
    required ShellThemeData theme,
    required SystemTelemetryState telemetry,
    required List<double> cpuHistory,
    required bool hasNetSpark,
    required Color colour,
  }) {
    return <Widget>[
      const SizedBox(height: 8),
      Row(
        children: <Widget>[
          Text(
            '↓ ${SystemTelemetryParsers.formatRate(telemetry.totalRxBytesPerSec)}  ↑ ${SystemTelemetryParsers.formatRate(telemetry.totalTxBytesPerSec)}',
            style: BarType.caption.copyWith(
              fontSize: 10,
              color: theme.colors.textSecondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      SizedBox(
        height: 28,
        child: Row(
          children: <Widget>[
            if (cpuHistory.length > 1)
              Expanded(
                child: CustomPaint(
                  painter: WidgetSparkPainter(samples: cpuHistory, colour: colour),
                  child: const SizedBox.expand(),
                ),
              ),
            if (cpuHistory.length > 1 && hasNetSpark) const SizedBox(width: 8),
            if (hasNetSpark)
              Expanded(
                child: CustomPaint(
                  painter: WidgetDualNetSparkPainter(
                    rxSamples: telemetry.totalRxHistory,
                    txSamples: telemetry.totalTxHistory,
                    rxColour: macGreen,
                    txColour: macBlue,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}


// ── Media Widget (M / L + Audio Output switcher) ──

class MediaWidget extends ConsumerWidget {
  const MediaWidget({
    required this.services,
    required this.art,
    required this.size,
    this.options = const <String, Object?>{},
  });

  final ShellServices services;
  final double art;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final showArt = options['showArt'] != false;
    final showProgress = options['showProgress'] != false;
    final compactControls = options['compactControls'] == true;
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final has = playback != null && playback.title.isNotEmpty;
    final trackLen = playback?.length ?? Duration.zero;
    final double? progressRatio =
        (showProgress && playback != null && trackLen > Duration.zero)
        ? (playback.positionAt(DateTime.now()).inMilliseconds /
                  trackLen.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble()
        : null;

    Widget control(IconData icon, bool enabled, VoidCallback onTap, double s) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: 0.82,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(36)),
          child: SizedBox(
            width: compactControls ? 36 : 44,
            height: compactControls ? 30 : 36,
            child: BarGlyph(
              icon,
              size: compactControls ? s * 0.85 : s,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    Widget? progressBar() {
      if (progressRatio == null) return null;
      return ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: 3,
          child: Stack(
            children: <Widget>[
              ColoredBox(
                color: ink.withValues(alpha: 0.14),
                child: const SizedBox.expand(),
              ),
              FractionallySizedBox(
                widthFactor: progressRatio,
                child: ColoredBox(
                  color: accent,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (size == KitWidgetSize.large) {
      final devices = ref
          .watch(audioDevicesProvider)
          .devices
          .where((d) => d.available || d.active)
          .toList();
      final activeOut = devices.where((d) => d.active).firstOrNull;
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Row(
                children: <Widget>[
                  if (showArt) ...<Widget>[
                    MediaArtwork(
                      url: playback?.artUrl ?? '',
                      size: art,
                      radius: style.corner(16),
                      fallback: Container(
                        width: art,
                        height: art,
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(style.corner(16)),
                        ),
                        child: BarGlyph(
                          BarIcons.playFill,
                          size: 38,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          has ? playback.title : context.tr('Not Playing'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.title.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: has ? ink : theme.colors.textSecondary,
                          ),
                        ),
                        if (has && playback.artistLabel.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            playback.artistLabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.menuRow.copyWith(
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (progressBar() case final bar?) ...<Widget>[
              const SizedBox(height: 8),
              bar,
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                control(
                  BarIcons.backward,
                  playback?.canGoPrevious ?? false,
                  commands.previous,
                  22,
                ),
                control(
                  playback?.playing == true
                      ? BarIcons.pauseFill
                      : BarIcons.playFill,
                  playback?.available ?? false,
                  commands.playPause,
                  30,
                ),
                control(
                  BarIcons.forward,
                  playback?.canGoNext ?? false,
                  commands.next,
                  22,
                ),
              ],
            ),
            if (devices.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Pressable(
                onTap: devices.length <= 1
                    ? null
                    : () {
                        final idx = devices.indexWhere((d) => d.active);
                        final next = devices[(idx + 1) % devices.length];
                        ref
                            .read(audioDevicesProvider.notifier)
                            .select(next.name);
                      },
                scale: Pressable.large,
                wash: true,
                shape: BorderRadius.circular(style.pill(30)),
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(style.pill(30)),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        activeOut != null
                            ? outputDeviceIcon(activeOut)
                            : BarIcons.speaker3Fill,
                        size: 13,
                        color: style.accent(theme),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          activeOut?.description.isNotEmpty == true
                              ? activeOut!.description
                              : (activeOut?.name ?? context.tr('Output')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            color: ink,
                          ),
                        ),
                      ),
                      if (devices.length > 1)
                        BarGlyph(
                          BarIcons.chevronRight,
                          size: 10,
                          color: theme.colors.textSecondary,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return _buildCompactMediaCard(
      context,
      theme: theme,
      style: style,
      ink: ink,
      playback: playback,
      has: has,
      showArt: showArt,
      commands: commands,
      progressBar: progressBar,
      control: control,
    );
  }

  Widget _buildCompactMediaCard(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required Color ink,
    required MprisPlaybackState? playback,
    required bool has,
    required bool showArt,
    required MediaCommands commands,
    required Widget? Function() progressBar,
    required Widget Function(
      IconData icon,
      bool enabled,
      Future<void> Function() action,
      double iconSize,
    )
    control,
  }) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          if (showArt) ...<Widget>[
            MediaArtwork(
              url: playback?.artUrl ?? '',
              size: art,
              radius: style.corner(14),
              fallback: Container(
                width: art,
                height: art,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(style.corner(14)),
                ),
                child: BarGlyph(
                  BarIcons.playFill,
                  size: 34,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 4),
                Text(
                  has ? playback!.title : context.tr('Not Playing'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 15,
                    color: has ? ink : theme.colors.textSecondary,
                  ),
                ),
                if (has && playback!.artistLabel.isNotEmpty)
                  Text(
                    playback.artistLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.menuRow.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                const Spacer(),
                if (progressBar() case final bar?) ...<Widget>[
                  bar,
                  const SizedBox(height: 6),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    control(
                      BarIcons.backward,
                      playback?.canGoPrevious ?? false,
                      commands.previous,
                      20,
                    ),
                    control(
                      playback?.playing == true
                          ? BarIcons.pauseFill
                          : BarIcons.playFill,
                      playback?.available ?? false,
                      commands.playPause,
                      27,
                    ),
                    control(
                      BarIcons.forward,
                      playback?.canGoNext ?? false,
                      commands.next,
                      20,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

