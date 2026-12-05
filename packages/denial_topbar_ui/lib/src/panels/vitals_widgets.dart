import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:denial_design/mac_kit.dart';

/// Detailed telemetry popover for the `status.vitals` bar module: CPU/GPU % and
/// temperatures, RAM & Swap, live network RX/TX sparkline, mounted disks, and
/// extended power thermal sensors.
class SystemVitalsPopover extends ConsumerWidget {
  const SystemVitalsPopover({
    required this.services,
    this.onOpenSettings,
    this.onBack,
    this.embedded = false,
    super.key,
  });

  final ShellServices services;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onBack;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuSeries = ref.watch(services.cpu);
    final gpus = ref.watch(services.gpus);
    final power = ref.watch(powerStatusProvider);

    final cpuLoad = telemetry.cpuUsage ?? cpuSeries.current;
    final cpuTemp = telemetry.temperatureC ?? cpuSeries.temperatureC;
    final cpuHistory = telemetry.cpuHistory.length > 1
        ? telemetry.cpuHistory
        : cpuSeries.history;
    final mem = telemetry.memory;
    final netIfaces = telemetry.networkInterfaces;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
            MacHeader(
              title: context.tr('System Vitals'),
              onBack: onBack,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Pressable(
                    onTap: () => unawaited(
                      ref
                          .read(systemTelemetryProvider.notifier)
                          .refresh(includeDisks: true),
                    ),
                    scale: Pressable.small,
                    wash: true,
                    shape: KitStyle.of(context).disc(24),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: BarGlyph(
                          BarIcons.arrowClockwise,
                          size: 13,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  if (onOpenSettings != null) ...<Widget>[
                    const SizedBox(width: 4),
                    Pressable(
                      onTap: onOpenSettings,
                      scale: Pressable.small,
                      wash: true,
                      shape: KitStyle.of(context).disc(24),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: BarGlyph(
                            BarIcons.gear,
                            size: 13,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            _MetricBarRow(
              icon: BarIcons.cpu,
              label: context.tr('CPU'),
              valueText: cpuLoad == null ? '--' : '${(cpuLoad * 100).round()}%',
              trailingText: cpuTemp == null ? null : '${cpuTemp.round()}°C',
              ratio: cpuLoad ?? 0,
              color: (cpuLoad ?? 0) > 0.85 ? macRed : accent,
            ),
            if (cpuHistory.length > 1) ...<Widget>[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SizedBox(
                  height: 28,
                  child: CustomPaint(
                    painter: _SparklinePainter(
                      samples: cpuHistory,
                      color: (cpuLoad ?? 0) > 0.85 ? macRed : accent,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
            for (final gpu in gpus) ...<Widget>[
              const SizedBox(height: 6),
              _MetricBarRow(
                icon: BarIcons.display,
                label: 'GPU · ${gpu.label}',
                valueText: gpu.series.current == null
                    ? '--'
                    : '${(gpu.series.current! * 100).round()}%',
                trailingText: gpu.series.temperatureC == null
                    ? null
                    : '${gpu.series.temperatureC!.round()}°C',
                ratio: gpu.series.current ?? 0,
                color: (gpu.series.current ?? 0) > 0.85 ? macRed : macOrange,
              ),
            ],
            const MacDivider(),
            _MetricBarRow(
              icon: BarIcons.rectangleStack,
              label: context.tr('Memory'),
              valueText: mem.ramTotalBytes > 0
                  ? '${mem.ramUsedGiB.toStringAsFixed(1)} / ${mem.ramTotalGiB.toStringAsFixed(0)} GB'
                  : '--',
              trailingText: mem.ramTotalBytes > 0
                  ? '${(mem.ramUsageRatio * 100).round()}%'
                  : null,
              ratio: mem.ramUsageRatio,
              color: macPurple,
            ),
            if (mem.hasSwap) ...<Widget>[
              const SizedBox(height: 6),
              _MetricBarRow(
                icon: BarIcons.squareGrid,
                label: context.tr('Swap'),
                valueText:
                    '${mem.swapUsedGiB.toStringAsFixed(1)} / ${mem.swapTotalGiB.toStringAsFixed(1)} GB',
                trailingText: '${(mem.swapUsageRatio * 100).round()}%',
                ratio: mem.swapUsageRatio,
                color: macBlue,
              ),
            ],
            const MacDivider(),
            MacSection(
              context.tr('Network'),
              trailing: Text(
                '↓ ${SystemTelemetryParsers.formatRate(telemetry.totalRxBytesPerSec)}  ↑ ${SystemTelemetryParsers.formatRate(telemetry.totalTxBytesPerSec)}',
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  color: theme.colors.textSecondary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            if (netIfaces.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  context.tr('No active network interface'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              )
            else ...<Widget>[
              if (telemetry.totalRxHistory.length > 1 ||
                  telemetry.totalTxHistory.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: SizedBox(
                    height: 30,
                    child: CustomPaint(
                      painter: _DualRateSparkPainter(
                        rxSamples: telemetry.totalRxHistory,
                        txSamples: telemetry.totalTxHistory,
                        rxColor: macGreen,
                        txColor: macBlue,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              for (final iface in netIfaces.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        BarIcons.wifi,
                        size: 12,
                        color: iface.operUp
                            ? macGreen
                            : theme.colors.textTertiary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          iface.interfaceName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '↓ ${SystemTelemetryParsers.formatRate(iface.rxBytesPerSec)} · ↑ ${SystemTelemetryParsers.formatRate(iface.txBytesPerSec)}',
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (telemetry.disks.isNotEmpty) ...<Widget>[
              const MacDivider(),
              MacSection(context.tr('Storage')),
              for (final disk in telemetry.disks.take(3)) ...<Widget>[
                _MetricBarRow(
                  icon: BarIcons.folder,
                  label: disk.mountPoint,
                  valueText:
                      '${SystemTelemetryParsers.formatBytes(disk.usedBytes)} / ${SystemTelemetryParsers.formatBytes(disk.totalBytes)}',
                  trailingText: '${disk.usedPercent}%',
                  ratio: disk.usedRatio,
                  color: disk.usedRatio > 0.9 ? macRed : accent,
                ),
                const SizedBox(height: 4),
              ],
            ],
            if (power.thermalReadings.isNotEmpty) ...<Widget>[
              const MacDivider(),
              MacSection(context.tr('Thermals')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: <Widget>[
                    for (final reading in power.thermalReadings)
                      Text(
                        '${reading.sensor.name.toUpperCase()} ${(reading.deciC / 10).toStringAsFixed(1)}°C',
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
      ],
    );
    if (embedded) {
      return Padding(padding: const EdgeInsets.only(bottom: 2), child: body);
    }
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        child: body,
      ),
    );
  }
}

/// Notification Centre widget card for mounted filesystem capacities (`df -kP`).
class StorageWidgetCard extends ConsumerWidget {
  const StorageWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final disks = telemetry.disks;
    final root = telemetry.rootDisk;

    if (size == KitWidgetSize.small) {
      final usedRatio = root?.usedRatio ?? 0.0;
      final freeText = root == null
          ? '--'
          : SystemTelemetryParsers.formatBytes(root.availableBytes);
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(
                  BarIcons.folder,
                  size: 14,
                  color: usedRatio > 0.9 ? macRed : accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    root?.mountPoint ?? '/',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              root == null ? '--' : '${root.usedPercent}%',
              style: BarType.display.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            Text(
              '$freeText ${context.tr('free')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11,
                color: theme.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            _ProgressTrack(
              ratio: usedRatio,
              color: usedRatio > 0.9 ? macRed : accent,
            ),
          ],
        ),
      );
    }

    final maxRows = size == KitWidgetSize.large ? 5 : 2;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.folder, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Storage'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Pressable(
                onTap: () => unawaited(
                  ref.read(systemTelemetryProvider.notifier).refreshDisks(),
                ),
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: BarGlyph(
                      BarIcons.arrowClockwise,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (disks.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  telemetry.loading
                      ? context.tr('Reading filesystems…')
                      : context.tr('No mounted filesystems'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  for (final disk in disks.take(maxRows))
                    _DiskRow(
                      disk: disk,
                      color: disk.usedRatio > 0.9 ? macRed : accent,
                      showFilesystem: size == KitWidgetSize.large,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Notification Centre widget card for live network link & RX/TX throughput.
class NetworkWidgetCard extends ConsumerWidget {
  const NetworkWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final netState = ref.watch(networkConnectivityProvider);
    final connectedWifi = netState.snapshot.connectedNetwork;
    final primary = telemetry.primaryNetwork;

    final linkLabel = connectedWifi != null && connectedWifi.ssid.isNotEmpty
        ? connectedWifi.ssid
        : (primary?.interfaceName ??
              switch (netState.snapshot.status) {
                NetworkConnectivityStatus.online => context.tr('Connected'),
                NetworkConnectivityStatus.disabled => context.tr('Disabled'),
                _ => context.tr('Offline'),
              });
    final online =
        connectedWifi != null ||
        (primary?.operUp ?? false) ||
        netState.snapshot.status == NetworkConnectivityStatus.online;

    if (size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(
                  online ? BarIcons.wifi : BarIcons.wifiSlash,
                  size: 15,
                  color: online ? macGreen : theme.colors.textTertiary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    linkLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              '↓ ${SystemTelemetryParsers.formatRate(telemetry.totalRxBytesPerSec)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '↑ ${SystemTelemetryParsers.formatRate(telemetry.totalTxBytesPerSec)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 12,
                color: theme.colors.textSecondary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(
                online ? BarIcons.wifi : BarIcons.wifiSlash,
                size: 15,
                color: online ? macGreen : theme.colors.textTertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  linkLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Text(
                '↓ ${SystemTelemetryParsers.formatRate(telemetry.totalRxBytesPerSec)}',
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: macGreen,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '↑ ${SystemTelemetryParsers.formatRate(telemetry.totalTxBytesPerSec)}',
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: accent,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: telemetry.totalRxHistory.length > 1 ||
                    telemetry.totalTxHistory.length > 1
                ? CustomPaint(
                    painter: _DualRateSparkPainter(
                      rxSamples: telemetry.totalRxHistory,
                      txSamples: telemetry.totalTxHistory,
                      rxColor: macGreen,
                      txColor: accent,
                    ),
                    child: const SizedBox.expand(),
                  )
                : Center(
                    child: Text(
                      context.tr('Sampling traffic…'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  ),
          ),
          if (size == KitWidgetSize.large &&
              telemetry.networkInterfaces.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            for (final iface in telemetry.networkInterfaces.take(3))
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        iface.interfaceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '↓ ${SystemTelemetryParsers.formatRate(iface.rxBytesPerSec)}  ↑ ${SystemTelemetryParsers.formatRate(iface.txBytesPerSec)}',
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        color: theme.colors.textSecondary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Embeddable battery health & charge-threshold details powered by
/// [upowerProvider] and [powerStatusProvider].
class BatteryHealthDetails extends ConsumerWidget {
  const BatteryHealthDetails({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final upower = ref.watch(upowerProvider);
    final power = ref.watch(powerStatusProvider);
    final batteries = upower.snapshot?.batteries ?? const <UPowerBattery>[];
    final primary = batteries.firstOrNull;

    if (primary == null && power.chargeProtocol == null) {
      return const SizedBox.shrink();
    }

    final protocol = power.chargeProtocol;
    final watts = power.chargeProtocolWatts;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MacSection(context.tr('Battery Health')),
        if (primary != null) ...<Widget>[
          if (primary.healthPercentage != null)
            _DetailRow(
              label: context.tr('Health'),
              value: '${primary.healthPercentage!.round()}%',
              accentColor: primary.healthPercentage! < 80 ? macOrange : macGreen,
            ),
          if (primary.chargeCycles != null && primary.chargeCycles! >= 0)
            _DetailRow(
              label: context.tr('Cycle Count'),
              value: '${primary.chargeCycles}',
            ),
          if (primary.energyRate != null && primary.energyRate! > 0)
            _DetailRow(
              label: context.tr('Power Draw'),
              value: '${primary.energyRate!.toStringAsFixed(1)} W',
            ),
          if (!compact &&
              primary.energyFull != null &&
              primary.energyFullDesign != null &&
              primary.energyFullDesign! > 0)
            _DetailRow(
              label: context.tr('Full Charge Capacity'),
              value:
                  '${primary.energyFull!.toStringAsFixed(1)} / ${primary.energyFullDesign!.toStringAsFixed(1)} Wh',
            ),
          if (primary.temperature != null)
            _DetailRow(
              label: context.tr('Battery Temperature'),
              value: '${primary.temperature!.toStringAsFixed(1)}°C',
            ),
          if (primary.chargeThresholdSupported)
            MacRow(
              title: context.tr('Charge Limit'),
              detail: primary.chargeStartThreshold != null &&
                      primary.chargeEndThreshold != null
                  ? '${primary.chargeStartThreshold}% – ${primary.chargeEndThreshold}%'
                  : null,
              trailing: MacSwitch(
                value: primary.chargeThresholdEnabled,
                busy: upower.changingThresholds.contains(primary.objectPath),
                onChanged: (next) => unawaited(
                  ref
                      .read(upowerProvider.notifier)
                      .setChargeThresholdEnabled(primary, next),
                ),
              ),
            ),
        ],
        if (protocol != null)
          _DetailRow(
            label: context.tr('Charging Protocol'),
            value: watts != null
                ? '${protocol.name.toUpperCase()} · $watts W'
                : protocol.name.toUpperCase(),
            accentColor: macGreen,
          ),
        if (!compact && power.thermalReadings.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              children: <Widget>[
                for (final reading in power.thermalReadings)
                  Text(
                    '${reading.sensor.name.toUpperCase()}: ${(reading.deciC / 10).toStringAsFixed(1)}°C',
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      color: theme.colors.textSecondary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: BarType.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: accentColor ?? theme.colors.textPrimary,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricBarRow extends StatelessWidget {
  const _MetricBarRow({
    required this.icon,
    required this.label,
    required this.valueText,
    required this.ratio,
    required this.color,
    this.trailingText,
  });

  final IconData icon;
  final String label;
  final String valueText;
  final String? trailingText;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(icon, size: 12, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Text(
                valueText,
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (trailingText != null) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  trailingText!,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    color: theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _ProgressTrack(ratio: ratio, color: color),
        ],
      ),
    );
  }
}

class _DiskRow extends StatelessWidget {
  const _DiskRow({
    required this.disk,
    required this.color,
    this.showFilesystem = false,
  });

  final DiskUsageEntry disk;
  final Color color;
  final bool showFilesystem;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                showFilesystem
                    ? '${disk.mountPoint} (${disk.filesystem.split('/').last})'
                    : disk.mountPoint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            Text(
              '${SystemTelemetryParsers.formatBytes(disk.usedBytes)} / ${SystemTelemetryParsers.formatBytes(disk.totalBytes)}',
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                color: theme.colors.textSecondary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _ProgressTrack(ratio: disk.usedRatio, color: color),
      ],
    );
  }
}

class _ProgressTrack extends StatelessWidget {
  const _ProgressTrack({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return ClipRRect(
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
              widthFactor: ratio.clamp(0.0, 1.0),
              child: ColoredBox(
                color: color,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.samples, required this.color});

  final List<double> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    final step = size.width / math.max(1, samples.length - 1);
    final line = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = step * i;
      final y =
          size.height - 1 - samples[i].clamp(0.0, 1.0) * (size.height - 2);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..drawPath(area, Paint()..color = color.withValues(alpha: 0.16))
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.samples != samples || oldDelegate.color != color;
}

class _DualRateSparkPainter extends CustomPainter {
  const _DualRateSparkPainter({
    required this.rxSamples,
    required this.txSamples,
    required this.rxColor,
    required this.txColor,
  });

  final List<double> rxSamples;
  final List<double> txSamples;
  final Color rxColor;
  final Color txColor;

  @override
  void paint(Canvas canvas, Size size) {
    var peak = 1024.0;
    for (final v in rxSamples) {
      if (v > peak) peak = v;
    }
    for (final v in txSamples) {
      if (v > peak) peak = v;
    }
    _drawSeries(canvas, size, txSamples, peak, txColor, fillAlpha: 0.10);
    _drawSeries(canvas, size, rxSamples, peak, rxColor, fillAlpha: 0.16);
  }

  void _drawSeries(
    Canvas canvas,
    Size size,
    List<double> samples,
    double peak,
    Color color, {
    required double fillAlpha,
  }) {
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
      ..drawPath(area, Paint()..color = color.withValues(alpha: fillAlpha))
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_DualRateSparkPainter oldDelegate) =>
      oldDelegate.rxSamples != rxSamples ||
      oldDelegate.txSamples != txSamples ||
      oldDelegate.rxColor != rxColor ||
      oldDelegate.txColor != txColor;
}
