import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/linux_shell_services.dart'
    show systemInfoProvider;
import 'package:denial_services/system_telemetry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live CPU line graph card with current CPU / GPU / RAM values and package
/// temperature (`vitals.graph`).
class ShellVitalsGraphAtom extends ConsumerWidget {
  const ShellVitalsGraphAtom({
    required this.services,
    this.compact = false,
    this.showTemp = true,
    this.height = 64,
    super.key,
  });

  final ShellServices services;
  final bool compact;
  final bool showTemp;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final hostCpu = ref.watch(services.cpu);
    final gpus = ref.watch(services.gpus);
    final gpu = gpus.isEmpty ? null : gpus.first;

    final cpu = (telemetry.cpuUsage ?? hostCpu.current ?? 0)
        .clamp(0.0, 1.0)
        .toDouble();
    final ram = telemetry.memory.ramUsageRatio.clamp(0.0, 1.0).toDouble();
    final gpuLoad = (gpu?.series.current ?? 0).clamp(0.0, 1.0).toDouble();
    final temp = (telemetry.temperatureC ?? hostCpu.temperatureC)?.round();
    final history = telemetry.cpuHistory.length > 1
        ? telemetry.cpuHistory
        : (hostCpu.history.length > 1
            ? hostCpu.history
            : List<double>.filled(32, cpu));

    Widget chip(String label, String value, Color color) => Expanded(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: KitTypography.caption.copyWith(
              fontSize: 10.5,
              color: theme.colors.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      ),
    );

    final graph = SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _MultiLineVitalsPainter(
          series: <List<double>>[history],
          colors: <Color>[accent],
          marks: <({double value, Color color})>[
            (value: ram, color: const Color(0xff30d158)),
            if (gpu != null) (value: gpuLoad, color: const Color(0xffff9f0a)),
          ],
        ),
      ),
    );

    final chips = Row(
      children: <Widget>[
        chip('CPU', '${(cpu * 100).round()}%', accent),
        chip(
          'GPU',
          gpu == null ? '--' : '${(gpuLoad * 100).round()}%',
          const Color(0xffff9f0a),
        ),
        chip('RAM', '${(ram * 100).round()}%', const Color(0xff30d158)),
      ],
    );

    if (compact) {
      return Row(
        children: <Widget>[
          Expanded(child: SizedBox(height: 26, child: graph)),
          const SizedBox(width: 8),
          chips,
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(style.corner(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          chips,
          const SizedBox(height: 7),
          graph,
          if (showTemp && temp != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Package $temp°C',
              style: KitTypography.caption.copyWith(
                fontSize: 10.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Vertical bar telemetry group: CPU, RAM, temperature and root disk
/// (`vitals.bars`).
class ShellVitalsBarsAtom extends ConsumerWidget {
  const ShellVitalsBarsAtom({
    required this.services,
    this.compact = false,
    this.showLabels = true,
    this.height = 58,
    super.key,
  });

  final ShellServices services;
  final bool compact;
  final bool showLabels;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final hostCpu = ref.watch(services.cpu);
    final disk = telemetry.rootDisk;
    final cpu = (telemetry.cpuUsage ?? hostCpu.current ?? 0)
        .clamp(0.0, 1.0)
        .toDouble();
    final ram = telemetry.memory.ramUsageRatio.clamp(0.0, 1.0).toDouble();
    final temp = telemetry.temperatureC;
    final tempRatio = ((temp ?? 0) / 100).clamp(0.0, 1.0).toDouble();

    final entries = <({String label, String value, double ratio, Color color})>[
      (label: 'CPU', value: '${(cpu * 100).round()}%', ratio: cpu, color: accent),
      (
        label: 'RAM',
        value: '${(ram * 100).round()}%',
        ratio: ram,
        color: const Color(0xff30d158),
      ),
      (
        label: 'TEMP',
        value: temp == null ? '--' : '${temp.round()}°',
        ratio: tempRatio,
        color: const Color(0xffff9f0a),
      ),
      (
        label: 'DISK',
        value: disk == null ? '--' : '${disk.usedPercent}%',
        ratio: (disk?.usedRatio ?? 0).clamp(0.0, 1.0).toDouble(),
        color: const Color(0xffbf5af2),
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: compact ? 6 : 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  entries[i].value,
                  maxLines: 1,
                  style: KitTypography.caption.copyWith(
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: height,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: <Widget>[
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colors.textPrimary.withValues(
                              alpha: 0.08,
                            ),
                            borderRadius: BorderRadius.circular(
                              style.corner(4),
                            ),
                          ),
                        ),
                      ),
                      FractionallySizedBox(
                        heightFactor: entries[i].ratio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: entries[i].color,
                            borderRadius: BorderRadius.circular(
                              style.corner(4),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (showLabels) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    entries[i].label,
                    maxLines: 1,
                    style: KitTypography.caption.copyWith(
                      fontSize: 10,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Ring gauge group for CPU, memory, GPU, root disk and uptime
/// (`vitals.rings`).
class ShellVitalsRingsAtom extends ConsumerWidget {
  const ShellVitalsRingsAtom({
    required this.services,
    this.compact = false,
    this.columns = 3,
    this.showUptime = true,
    super.key,
  });

  final ShellServices services;
  final bool compact;
  final int columns;
  final bool showUptime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final telemetry = ref.watch(systemTelemetryProvider);
    final hostCpu = ref.watch(services.cpu);
    final gpus = ref.watch(services.gpus);
    final info = ref.watch(systemInfoProvider);
    final disk = telemetry.rootDisk;
    final gpu = gpus.isEmpty ? null : gpus.first;
    final cpu = (telemetry.cpuUsage ?? hostCpu.current ?? 0)
        .clamp(0.0, 1.0)
        .toDouble();

    final entries = <({String label, String value, double ratio, Color color})>[
      (
        label: 'CPU',
        value: '${(cpu * 100).round()}%',
        ratio: cpu,
        color: accent,
      ),
      (
        label: 'MEM',
        value: '${(telemetry.memory.ramUsageRatio * 100).round()}%',
        ratio: telemetry.memory.ramUsageRatio.clamp(0.0, 1.0).toDouble(),
        color: const Color(0xff30d158),
      ),
      (
        label: 'GPU',
        value: gpu?.series.current == null
            ? '--'
            : '${(gpu!.series.current! * 100).round()}%',
        ratio: (gpu?.series.current ?? 0).clamp(0.0, 1.0).toDouble(),
        color: const Color(0xffff9f0a),
      ),
      (
        label: 'DISK',
        value: disk == null ? '--' : '${disk.usedPercent}%',
        ratio: (disk?.usedRatio ?? 0).clamp(0.0, 1.0).toDouble(),
        color: const Color(0xffbf5af2),
      ),
      if (showUptime)
        (
          label: 'UPTIME',
          value: info.uptimeSeconds == 0 ? '--' : info.uptimeLabel,
          ratio: 1,
          color: theme.colors.textSecondary,
        ),
    ];

    final size = compact ? 46.0 : 62.0;
    final count = columns.clamp(2, 6);

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = compact ? 6.0 : 10.0;
        final cellWidth = (constraints.maxWidth - gap * (count - 1)) / count;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final entry in entries)
              SizedBox(
                width: cellWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _VitalRingPainter(
                                progress: entry.ratio,
                                color: entry.color,
                                track: theme.colors.textPrimary.withValues(
                                  alpha: 0.10,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                entry.value,
                                style: KitTypography.caption.copyWith(
                                  fontSize: compact ? 10 : 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.label,
                      maxLines: 1,
                      style: KitTypography.caption.copyWith(
                        fontSize: 9.5,
                        letterSpacing: 0.5,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MultiLineVitalsPainter extends CustomPainter {
  const _MultiLineVitalsPainter({
    required this.series,
    required this.colors,
    this.marks = const <({double value, Color color})>[],
  });

  final List<List<double>> series;
  final List<Color> colors;
  final List<({double value, Color color})> marks;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final grid = Paint()
      ..color = const Color(0x22ffffff)
      ..strokeWidth = 0.5;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (var s = 0; s < series.length; s++) {
      final samples = series[s];
      if (samples.length < 2) continue;
      final color = colors[s % colors.length];
      final step = size.width / math.max(1, samples.length - 1);
      Offset point(int i) => Offset(
        step * i,
        size.height -
            1 -
            samples[i].clamp(0.0, 1.0).toDouble() * (size.height - 2),
      );
      final line = Path()..moveTo(point(0).dx, point(0).dy);
      for (var i = 0; i < samples.length - 1; i++) {
        final p0 = point(i);
        final p1 = point(i + 1);
        final midX = (p0.dx + p1.dx) / 2;
        line.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }
      final area = Path.from(line)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas
        ..drawPath(area, Paint()..color = color.withValues(alpha: 0.14))
        ..drawPath(
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..color = color,
        );
    }

    for (final mark in marks) {
      final y =
          size.height -
          1 -
          mark.value.clamp(0.0, 1.0).toDouble() * (size.height - 2);
      final dash = Paint()
        ..color = mark.color.withValues(alpha: 0.55)
        ..strokeWidth = 1;
      var x = 0.0;
      while (x < size.width) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
        x += 8;
      }
    }
  }

  @override
  bool shouldRepaint(_MultiLineVitalsPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.colors != colors ||
      oldDelegate.marks != marks;
}

class _VitalRingPainter extends CustomPainter {
  const _VitalRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2 - 3,
    );
    final stroke = math.min(size.width, size.height) / 11;
    canvas
      ..drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track,
      )
      ..drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0).toDouble(),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_VitalRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}
