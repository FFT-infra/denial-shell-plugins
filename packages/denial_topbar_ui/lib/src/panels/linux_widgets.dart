import 'dart:async';

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_services/linux_shell_services.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:denial_services/system_telemetry_data.dart';
import 'package:denial_design/mac_kit.dart';

enum _ColorFormat {
  hex('HEX'),
  rgb('RGB'),
  hsl('HSL');

  const _ColorFormat(this.label);
  final String label;

  static _ColorFormat parse(Object? raw) => switch (raw) {
    'rgb' => _ColorFormat.rgb,
    'hsl' => _ColorFormat.hsl,
    _ => _ColorFormat.hex,
  };
}

/// Interactive screen color picker widget with persisted swatches
/// (`options['swatches']`) and HEX / RGB / HSL copy formatting.
class ColorPickerWidgetCard extends StatefulWidget {
  const ColorPickerWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<ColorPickerWidgetCard> createState() => _ColorPickerWidgetCardState();
}

class _ColorPickerWidgetCardState extends State<ColorPickerWidgetCard> {
  bool _picking = false;
  late _ColorFormat _format = _ColorFormat.parse(
    widget.options['defaultFormat'],
  );

  List<int> get _swatches {
    final raw = widget.options['swatches'];
    if (raw is! List) return const <int>[];
    final parsed = <int>[];
    for (final item in raw) {
      if (item is int) {
        parsed.add(0xff000000 | item);
      } else if (item is String) {
        final color = parseHexColor(item);
        if (color != null) parsed.add(color);
      }
    }
    return parsed;
  }

  void _saveSwatches(List<int> swatches) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'defaultFormat': _format.name,
      'swatches': <String>[for (final argb in swatches) colorToHex(argb)],
    });
  }

  String _formatColor(int argb) => switch (_format) {
    _ColorFormat.hex => colorToHex(argb),
    _ColorFormat.rgb => colorToRgbString(argb),
    _ColorFormat.hsl => colorToHslString(argb),
  };

  Future<void> _copyText(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    unawaited(runDetached('wl-copy', const <String>[], input: value));
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      await ScreenTools.pickColor();
      var text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
      if (text == null || parseHexColor(text) == null) {
        final paste = await runDetached(
          'wl-paste',
          const <String>['-n'],
          timeout: const Duration(seconds: 1),
        );
        if (paste.exitCode == 0) text = paste.stdout.trim();
      }
      final picked = text == null ? null : parseHexColor(text);
      if (picked != null && mounted) {
        final next = <int>[
          picked,
          ..._swatches.where((c) => c != picked),
        ].take(12).toList(growable: false);
        _saveSwatches(next);
        unawaited(_copyText(_formatColor(picked)));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final swatches = _swatches;
    final latest = swatches.firstOrNull;

    if (widget.size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.paintbrushFill, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('Color Picker'),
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
            if (latest != null)
              Pressable(
                onTap: () => unawaited(_copyText(_formatColor(latest))),
                scale: Pressable.small,
                shape: BorderRadius.circular(style.corner(8)),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Color(latest),
                        borderRadius: BorderRadius.circular(style.corner(6)),
                        border: Border.all(color: theme.colors.hairline),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        colorToHex(latest),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            _WidgetChip(
              label: _picking ? context.tr('Picking…') : context.tr('Pick'),
              selected: true,
              color: accent,
              onTap: _picking ? null : () => unawaited(_pick()),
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
              BarGlyph(BarIcons.paintbrushFill, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Color Picker'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _WidgetChip(
                label: _format.label,
                selected: false,
                color: accent,
                onTap: () {
                  final next = _ColorFormat
                      .values[(_format.index + 1) % _ColorFormat.values.length];
                  setState(() => _format = next);
                  _saveSwatches(swatches);
                },
              ),
              const SizedBox(width: 6),
              _WidgetChip(
                label: _picking ? context.tr('Picking…') : context.tr('Pick'),
                selected: true,
                color: accent,
                onTap: _picking ? null : () => unawaited(_pick()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (swatches.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final argb in swatches.take(10))
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: Pressable(
                              onTap: () =>
                                  unawaited(_copyText(_formatColor(argb))),
                              scale: Pressable.small,
                              shape: BorderRadius.circular(style.corner(6)),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: Color(argb),
                                  borderRadius: BorderRadius.circular(
                                    style.corner(6),
                                  ),
                                  border: Border.all(
                                    color: theme.colors.hairline,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _WidgetChip(
                  label: context.tr('Clear'),
                  selected: false,
                  color: accent,
                  onTap: () => _saveSwatches(const <int>[]),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (swatches.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('Pick a screen color to copy'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: widget.size == KitWidgetSize.medium
                    ? swatches.length.clamp(0, 3)
                    : swatches.length,
                separatorBuilder: (_, _) => const SizedBox(height: 5),
                itemBuilder: (context, index) {
                  final argb = swatches[index];
                  final label = _formatColor(argb);
                  return Pressable(
                    onTap: () => unawaited(_copyText(label)),
                    scale: Pressable.large,
                    wash: true,
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colors.textPrimary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(style.corner(8)),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: Color(argb),
                              borderRadius: BorderRadius.circular(
                                style.corner(5),
                              ),
                              border: Border.all(color: theme.colors.hairline),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textPrimary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          _WidgetIconBtn(
                            icon: BarIcons.xmark,
                            color: theme.colors.textTertiary,
                            onTap: () {
                              final next = List<int>.of(swatches)
                                ..removeAt(index);
                              _saveSwatches(next);
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Pending Fedora DNF + Flatpak updates widget powered by
/// [systemUpdatesProvider].
class UpdatesWidgetCard extends ConsumerWidget {
  const UpdatesWidgetCard({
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
    final includeFlatpak = options['includeFlatpak'] != false;
    final state = ref.watch(systemUpdatesProvider);
    final entries = includeFlatpak ? state.entries : state.systemEntries;
    final manager = state.resolvedManager;

    if (size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(
                  BarIcons.arrowDown,
                  size: 14,
                  color: entries.isEmpty ? macGreen : accent,
                ),
                const Spacer(),
                _WidgetIconBtn(
                  icon: BarIcons.arrowClockwise,
                  color: theme.colors.textSecondary,
                  onTap: state.loading
                      ? null
                      : () => unawaited(
                          ref
                              .read(systemUpdatesProvider.notifier)
                              .refresh(includeFlatpak: includeFlatpak),
                        ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              state.loading ? '…' : '${entries.length}',
              style: BarType.display.copyWith(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            Text(
              entries.isEmpty
                  ? context.tr('Up to date')
                  : context.tr('Updates'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    final updateCmd = includeFlatpak
        ? manager.upgradeCommand
        : manager.upgradeCommand.replaceFirst(' && flatpak update -y', '');
    final visibleBadges = <String>[
      for (final b in manager.summaryBadges)
        if (includeFlatpak || b.label != 'Flatpak') '${b.label} ${b.count}',
    ];
    final summaryText = visibleBadges.isNotEmpty
        ? visibleBadges.join(' / ')
        : '${manager.primaryLabel} ${entries.length}';

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(
                BarIcons.arrowDown,
                size: 15,
                color: entries.isEmpty ? macGreen : accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('System Updates'),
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
                summaryText,
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  color: theme.colors.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              _WidgetIconBtn(
                icon: BarIcons.arrowClockwise,
                color: theme.colors.textSecondary,
                onTap: state.loading
                    ? null
                    : () => unawaited(
                        ref
                            .read(systemUpdatesProvider.notifier)
                            .refresh(includeFlatpak: includeFlatpak),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: state.loading && entries.isEmpty
                ? Center(
                    child: Text(
                      context.tr('Checking updates…'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : entries.isEmpty
                ? Center(
                    child: Text(
                      context.tr('System is up to date'),
                      style: BarType.caption.copyWith(color: macGreen),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: size == KitWidgetSize.medium
                        ? entries.length.clamp(0, 3)
                        : entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final pkg = entries[index];
                      return Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (pkg.source == 'flatpak' ? macPurple : accent)
                                      .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                style.corner(4),
                              ),
                            ),
                            child: Text(
                              pkg.source.toUpperCase(),
                              style: BarType.caption.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: pkg.source == 'flatpak'
                                    ? macPurple
                                    : accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              pkg.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (pkg.version.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 6),
                            Text(
                              pkg.version,
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
          ),
          if (entries.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            _WidgetChip(
              label: context.tr('Copy Update Command'),
              selected: false,
              color: accent,
              onTap: () {
                unawaited(Clipboard.setData(ClipboardData(text: updateCmd)));
                unawaited(
                  runDetached('wl-copy', const <String>[], input: updateCmd),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Live top processes widget (`ps`) with CPU/RAM sort and two-tap terminate
/// confirmation.
class ProcessesWidgetCard extends ConsumerStatefulWidget {
  const ProcessesWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  ConsumerState<ProcessesWidgetCard> createState() =>
      _ProcessesWidgetCardState();
}

class _ProcessesWidgetCardState extends ConsumerState<ProcessesWidgetCard> {
  int? _confirmPid;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (!mounted) return;
      final ctrl = ref.read(topProcessesProvider.notifier);
      final sortOption = widget.options['sortBy'];
      if (sortOption == 'memory') {
        ctrl.setSortBy(ProcessSortBy.memory);
      }
      final maxRowsOption = widget.options['maxRows'];
      if (maxRowsOption is num) {
        ctrl.setMaxRows(maxRowsOption.round());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(topProcessesProvider);
    final controller = ref.read(topProcessesProvider.notifier);
    final limit = widget.size == KitWidgetSize.medium
        ? 3
        : (widget.options['maxRows'] is num
              ? (widget.options['maxRows'] as num).round().clamp(3, 12)
              : 8);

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
                  context.tr('Top Processes'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _WidgetChip(
                label: 'CPU',
                selected: state.sortBy == ProcessSortBy.cpu,
                color: accent,
                onTap: () => controller.setSortBy(ProcessSortBy.cpu),
              ),
              const SizedBox(width: 4),
              _WidgetChip(
                label: 'RAM',
                selected: state.sortBy == ProcessSortBy.memory,
                color: macPurple,
                onTap: () => controller.setSortBy(ProcessSortBy.memory),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: state.processes.isEmpty
                ? Center(
                    child: Text(
                      state.loading
                          ? context.tr('Loading…')
                          : context.tr('No processes'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: state.processes.length.clamp(0, limit),
                    separatorBuilder: (_, _) => const SizedBox(height: 5),
                    itemBuilder: (context, index) {
                      final proc = state.processes[index];
                      final pct = state.sortBy == ProcessSortBy.memory
                          ? proc.memPercent
                          : proc.cpuPercent;
                      final confirming = _confirmPid == proc.pid;
                      final barColor = pct > 50 ? macRed : accent;
                      return Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        proc.command,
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
                                      '${pct.toStringAsFixed(1)}%',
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
                                const SizedBox(height: 2),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: SizedBox(
                                    height: 3,
                                    child: Stack(
                                      children: <Widget>[
                                        ColoredBox(
                                          color: theme.colors.textPrimary
                                              .withValues(alpha: 0.10),
                                          child: const SizedBox.expand(),
                                        ),
                                        FractionallySizedBox(
                                          widthFactor: (pct / 100.0)
                                              .clamp(0.02, 1.0),
                                          child: ColoredBox(
                                            color: barColor,
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Pressable(
                            onTap: () {
                              if (confirming) {
                                setState(() => _confirmPid = null);
                                unawaited(controller.terminatePid(proc.pid));
                              } else {
                                setState(() => _confirmPid = proc.pid);
                              }
                            },
                            scale: Pressable.small,
                            wash: true,
                            shape: style.disc(20),
                            child: Container(
                              padding: confirming
                                  ? const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    )
                                  : const EdgeInsets.all(4),
                              decoration: confirming
                                  ? BoxDecoration(
                                      color: macRed,
                                      borderRadius: BorderRadius.circular(
                                        style.corner(6),
                                      ),
                                    )
                                  : null,
                              child: confirming
                                  ? Text(
                                      context.tr('End'),
                                      style: BarType.caption.copyWith(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xffffffff),
                                      ),
                                    )
                                  : BarGlyph(
                                      BarIcons.xmark,
                                      size: 11,
                                      color: theme.colors.textTertiary,
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Neofetch-style Linux host specification summary widget powered by
/// [systemInfoProvider].
class SystemInfoWidgetCard extends ConsumerWidget {
  const SystemInfoWidgetCard({
    required this.size,
    this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices? services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final info = ref.watch(systemInfoProvider);
    final showKernel = options['showKernel'] != false;
    final gpus = services == null
        ? const <GpuLoad>[]
        : ref.watch(services!.gpus);
    final ramLabel = info.ramTotalBytes > 0
        ? SystemTelemetryParsers.formatBytes(info.ramTotalBytes)
        : '--';

    final lines = <(String, String)>[
      (context.tr('OS'), info.os.displayName),
      if (showKernel && info.kernel.isNotEmpty)
        (context.tr('Kernel'), info.kernel),
      (context.tr('Uptime'), info.uptimeLabel),
      if (info.cpuModel.isNotEmpty) (context.tr('CPU'), info.cpuModel),
      if (gpus.isNotEmpty)
        (context.tr('GPU'), gpus.map((g) => g.label).join(', ')),
      (context.tr('Memory'), ramLabel),
    ];

    final specsSummary = <String>[
      for (final (k, v) in lines) '$k: $v',
    ].join('\n');

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.desktopcomputer, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('System Info'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _WidgetIconBtn(
                icon: BarIcons.clipboard,
                color: theme.colors.textSecondary,
                onTap: () {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: specsSummary)),
                  );
                  unawaited(
                    runDetached(
                      'wl-copy',
                      const <String>[],
                      input: specsSummary,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                for (final (label, value) in lines.take(
                  size == KitWidgetSize.large ? 6 : 3,
                ))
                  Row(
                    children: <Widget>[
                      SizedBox(
                        width: 58,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                          ),
                        ),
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

/// Interactive stopwatch widget with tabular millisecond display and laps.
class StopwatchWidgetCard extends StatefulWidget {
  const StopwatchWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  State<StopwatchWidgetCard> createState() => _StopwatchWidgetCardState();
}

class _StopwatchWidgetCardState extends State<StopwatchWidgetCard> {
  final Stopwatch _watch = Stopwatch();
  final List<Duration> _laps = <Duration>[];
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    _tick = null;
    super.dispose();
  }

  void _toggle() {
    if (_watch.isRunning) {
      _watch.stop();
      _tick?.cancel();
      _tick = null;
    } else {
      _watch.start();
      _tick ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (mounted) setState(() {});
      });
    }
    setState(() {});
  }

  void _lapOrReset() {
    if (_watch.isRunning) {
      setState(() => _laps.insert(0, _watch.elapsed));
    } else {
      _watch.reset();
      _laps.clear();
      setState(() {});
    }
  }

  static String _formatElapsed(Duration d) {
    final totalCs = d.inMilliseconds ~/ 10;
    final cs = (totalCs % 100).toString().padLeft(2, '0');
    final s = ((totalCs ~/ 100) % 60).toString().padLeft(2, '0');
    final m = ((totalCs ~/ 6000) % 60).toString().padLeft(2, '0');
    final h = totalCs ~/ 360000;
    return h > 0 ? '$h:$m:$s.$cs' : '$m:$s.$cs';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final running = _watch.isRunning;
    final showLaps = widget.options['showLaps'] != false;
    final timeText = _formatElapsed(_watch.elapsed);

    if (widget.size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.timer, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('Stopwatch'),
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
              timeText,
              style: BarType.display.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: _WidgetChip(
                    label: running
                        ? context.tr('Pause')
                        : context.tr('Start'),
                    selected: true,
                    color: running ? macOrange : macGreen,
                    onTap: _toggle,
                  ),
                ),
                const SizedBox(width: 6),
                _WidgetIconBtn(
                  icon: running ? BarIcons.plus : BarIcons.arrowClockwise,
                  color: theme.colors.textSecondary,
                  onTap: _lapOrReset,
                ),
              ],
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
              BarGlyph(BarIcons.timer, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Stopwatch'),
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _WidgetChip(
                label: running ? context.tr('Lap') : context.tr('Reset'),
                selected: false,
                color: theme.colors.textSecondary,
                onTap: _lapOrReset,
              ),
              const SizedBox(width: 6),
              _WidgetChip(
                label: running ? context.tr('Pause') : context.tr('Start'),
                selected: true,
                color: running ? macOrange : macGreen,
                onTap: _toggle,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            timeText,
            style: BarType.display.copyWith(
              fontSize: widget.size == KitWidgetSize.large ? 34 : 28,
              fontWeight: FontWeight.w400,
              color: theme.colors.textPrimary,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
          if (showLaps && widget.size == KitWidgetSize.large) ...<Widget>[
            const SizedBox(height: 8),
            Expanded(
              child: _laps.isEmpty
                  ? Center(
                      child: Text(
                        context.tr('No laps recorded'),
                        style: BarType.caption.copyWith(
                          color: theme.colors.textTertiary,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: _laps.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final lapNumber = _laps.length - index;
                        return Row(
                          children: <Widget>[
                            Text(
                              '${context.tr('Lap')} $lapNumber',
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _formatElapsed(_laps[index]),
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textPrimary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Quick Wi-Fi widget card backed by [networkConnectivityProvider].
class WifiQuickWidgetCard extends ConsumerWidget {
  const WifiQuickWidgetCard({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(networkConnectivityProvider);
    final controller = ref.read(networkConnectivityProvider.notifier);
    final enabled = state.snapshot.wirelessEnabled;
    final connected = state.snapshot.connectedNetwork;
    final networks = state.snapshot.networks
        .where((n) => n.ssid.isNotEmpty && (n.connected || n.saved || n.available))
        .toList(growable: false);

    if (size == KitWidgetSize.small) {
      return Pressable(
        onTap: state.radioChanging
            ? null
            : () => controller.setWirelessEnabled(!enabled),
        wash: true,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BarGlyph(
                    enabled ? BarIcons.wifi : BarIcons.wifiSlash,
                    size: 16,
                    color: connected != null
                        ? KitStyle.of(context).accent(theme)
                        : theme.colors.textSecondary,
                  ),
                  const Spacer(),
                  Text(
                    enabled ? context.tr('On') : context.tr('Off'),
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: enabled
                          ? KitStyle.of(context).accent(theme)
                          : theme.colors.textTertiary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                connected?.ssid ?? context.tr(enabled ? 'Not Connected' : 'Wi-Fi Off'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colors.textPrimary,
                ),
              ),
              if (connected != null && connected.strength > 0)
                Text(
                  '${connected.strength}%',
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    color: theme.colors.textSecondary,
                  ),
                ),
            ],
          ),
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
                enabled ? BarIcons.wifi : BarIcons.wifiSlash,
                size: 15,
                color: enabled
                    ? KitStyle.of(context).accent(theme)
                    : theme.colors.textTertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  connected?.ssid ?? 'Wi-Fi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _WidgetIconBtn(
                icon: BarIcons.arrowClockwise,
                color: theme.colors.textSecondary,
                onTap: state.scanning || !enabled ? null : controller.scan,
              ),
              const SizedBox(width: 6),
              MacSwitch(
                value: enabled,
                busy: state.radioChanging,
                onChanged: controller.setWirelessEnabled,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!enabled)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('Wi-Fi is turned off'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else if (networks.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  state.scanning
                      ? context.tr('Looking for networks…')
                      : context.tr('No networks found'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: networks.length.clamp(0, 4),
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final net = networks[index];
                  final busy = state.busyNetworks.contains(net.identity);
                  return Pressable(
                    onTap: busy
                        ? null
                        : () {
                            if (net.connected) {
                              controller.disconnect(net);
                            } else if (net.saved ||
                                !net.security.requiresPassword) {
                              controller.connect(net);
                            }
                          },
                    scale: Pressable.large,
                    wash: true,
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        children: <Widget>[
                          BarGlyph(
                            BarIcons.wifi,
                            size: 13,
                            color: net.connected
                                ? accent
                                : theme.colors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              net.ssid,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: net.connected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (net.strength > 0)
                            Text(
                              busy ? '…' : '${net.strength}%',
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Quick Bluetooth widget card backed by [bluetoothProvider].
class BluetoothQuickWidgetCard extends ConsumerWidget {
  const BluetoothQuickWidgetCard({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(bluetoothProvider);
    final controller = ref.read(bluetoothProvider.notifier);
    final powered = state.available && state.powered;
    final paired =
        state.devices
            .where((d) => d.name.isNotEmpty && d.paired)
            .toList()
          ..sort((a, b) {
            if (a.connected != b.connected) return a.connected ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    final connectedCount = paired.where((d) => d.connected).length;

    if (size == KitWidgetSize.small) {
      return Pressable(
        onTap: state.available && !state.powerChanging
            ? controller.togglePower
            : null,
        wash: true,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BarGlyph(
                    BarIcons.bluetooth,
                    size: 16,
                    color: powered
                        ? KitStyle.of(context).accent(theme)
                        : theme.colors.textTertiary,
                  ),
                  const Spacer(),
                  Text(
                    powered ? context.tr('On') : context.tr('Off'),
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: powered
                          ? KitStyle.of(context).accent(theme)
                          : theme.colors.textTertiary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                context.tr('Bluetooth'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colors.textPrimary,
                ),
              ),
              Text(
                powered
                    ? context.tr('{} connected', connectedCount)
                    : context.tr('Off'),
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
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
                BarIcons.bluetooth,
                size: 15,
                color: powered
                    ? KitStyle.of(context).accent(theme)
                    : theme.colors.textTertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Bluetooth'),
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              MacSwitch(
                value: powered,
                busy: state.powerChanging,
                onChanged: state.available
                    ? (_) => controller.togglePower()
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!powered)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('Bluetooth is turned off'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else if (paired.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('No paired devices'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: paired.length.clamp(0, 4),
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final device = paired[index];
                  final busy = state.busyDevices.contains(device.objectPath);
                  return Pressable(
                    onTap: busy
                        ? null
                        : () => controller.toggleConnection(device),
                    scale: Pressable.large,
                    wash: true,
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        children: <Widget>[
                          BarGlyph(
                            device.icon.contains('head') ||
                                    device.icon.contains('audio')
                                ? BarIcons.headphones
                                : BarIcons.bluetooth,
                            size: 13,
                            color: device.connected
                                ? accent
                                : theme.colors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              device.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: device.connected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            busy
                                ? '…'
                                : (device.connected
                                      ? context.tr('Connected')
                                      : context.tr('Connect')),
                            style: BarType.caption.copyWith(
                              fontSize: 10.5,
                              color: device.connected
                                  ? macGreen
                                  : theme.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _WidgetIconBtn extends StatelessWidget {
  const _WidgetIconBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: KitStyle.of(context).disc(22),
      child: SizedBox(
        width: 22,
        height: 22,
        child: Center(child: BarGlyph(icon, size: 12, color: color)),
      ),
    );
  }
}

class _WidgetChip extends StatelessWidget {
  const _WidgetChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(8)),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(8)),
          color: selected
              ? color
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
