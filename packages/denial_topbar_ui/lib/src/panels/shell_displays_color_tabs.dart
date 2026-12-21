import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, forceCloseKitLayer, showKitLayer;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart'
    show DenialOutput, DenialOutputMode;
import 'package:denial_flutter_sdk/state.dart'
    show
        denialBridgeProvider,
        displayLayoutProvider,
        outputConfigurationProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/color_grade_controller.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_toast_host.dart';

/// Visual multi-monitor drag arrangement canvas + mode/scale/primary/identify
/// controls backed by Denial SDK's `outputConfigurationProvider` (`outputs.apply`
/// with 15-second confirmation / automatic rollback).
class ShellVisualDisplaysTab extends ConsumerStatefulWidget {
  const ShellVisualDisplaysTab({super.key});

  @override
  ConsumerState<ShellVisualDisplaysTab> createState() =>
      _ShellVisualDisplaysTabState();
}

class _ShellVisualDisplaysTabState
    extends ConsumerState<ShellVisualDisplaysTab> {
  static const List<double> _scalePresets = <double>[
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];
  Timer? _identifyTimer;
  final Set<String> _identifyKeys = <String>{};

  void _clearIdentifyOverlays() {
    _identifyTimer?.cancel();
    _identifyTimer = null;
    for (final key in _identifyKeys.toList()) {
      if (!closeKitDialog(key)) {
        forceCloseKitLayer(key);
      }
    }
    _identifyKeys.clear();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(outputConfigurationProvider.notifier).refresh());
      }
    });
  }

  @override
  void dispose() {
    _clearIdentifyOverlays();
    super.dispose();
  }

  void _identifyOutputs(List<DenialOutput> outputs) {
    _clearIdentifyOverlays();
    for (var i = 0; i < outputs.length; i++) {
      final o = outputs[i];
      final key = 'display-identify-${o.name}';
      _identifyKeys.add(key);
      final center = Offset(
        o.x + o.logicalWidth / 2,
        o.y + o.logicalHeight / 2,
      );
      showKitLayer(
        ref: ref,
        keyName: key,
        debugLabel: 'Identify ${o.name}',
        near: center,
        dismissOnOutsideTap: false,
        passthrough: true,
        trackDialog: true,
        builder: (_, _) => Center(
          child: GlassCard(
            radius: 18,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${i + 1}',
                    style: KitTypography.title.copyWith(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${o.name} (${o.logicalWidth} x ${o.logicalHeight})',
                    style: KitTypography.caption.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    _identifyTimer = Timer(const Duration(seconds: 3), _clearIdentifyOverlays);
  }

  @override
  Widget build(BuildContext context) {
    final cfgState = ref.watch(outputConfigurationProvider);
    final ctrl = ref.read(outputConfigurationProvider.notifier);
    final layout = ref.watch(displayLayoutProvider);
    final draftOutputs = cfgState.draftOutputs;
    final selected = cfgState.selectedOutput;
    final pendingConfirm = cfgState.configuration?.pendingConfirmation;

    // Deduplicate display modes by (width, height, rounded Hz) capped cleanly.
    final distinctModes = <DenialOutputMode>[];
    if (selected != null) {
      final seen = <String>{};
      for (final m in selected.modes) {
        final key = '${m.width}x${m.height}@${m.refreshHz.round()}';
        if (seen.add(key)) distinctModes.add(m);
        if (distinctModes.length >= 12) break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (pendingConfirm != null)
          KitSettingsBanner(
            icon: Icons.timer_outlined,
            accentTone: true,
            message:
                '${kitTr(context, 'Apply Layout')} - ${kitTr(context, 'Keep Changes')}',
            actionLabel: kitTr(context, 'Keep Changes'),
            onAction: () => unawaited(ctrl.keepChanges()),
          ),
        if (cfgState.error != null && cfgState.error!.isNotEmpty)
          KitSettingsBanner(
            icon: Icons.warning_amber_rounded,
            message: cfgState.error!,
          ),
        KitSettingsSection(
          title: '${kitTr(context, 'Displays')} (${draftOutputs.length})',
          note:
              '${kitTr(context, 'Drag')} / ${kitTr(context, 'Resolution')} / ${kitTr(context, 'Display Scale')}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (draftOutputs.isNotEmpty) ...<Widget>[
                KitSettingsButton(
                  label: kitTr(context, 'Identify'),
                  icon: Icons.tag_rounded,
                  onTap: () => _identifyOutputs(draftOutputs),
                ),
                const SizedBox(width: 6),
              ],
              KitSettingsButton(
                label: kitTr(context, 'Refresh'),
                icon: Icons.refresh_rounded,
                onTap: () => unawaited(ctrl.refresh()),
              ),
            ],
          ),
          children: <Widget>[
            if (draftOutputs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: KitEmptyState(
                  icon: Icons.monitor_rounded,
                  title: kitTr(context, 'Displays'),
                  description: layout != null && layout.outputs.isNotEmpty
                      ? layout.outputs.map((o) => o.name).join(' / ')
                      : kitTr(context, 'Unavailable'),
                  actionLabel: kitTr(context, 'Refresh'),
                  onAction: () => unawaited(ctrl.refresh()),
                  compact: true,
                ),
              )
            else ...<Widget>[
              Padding(
                padding: const EdgeInsets.all(14),
                child: _MonitorArrangementCanvas(
                  outputs: draftOutputs,
                  selectedName: selected?.name,
                  primaryName: cfgState.draftPrimaryOutput,
                  onSelect: ctrl.select,
                  onMove: (name, x, y) => ctrl.setPosition(name, x, y),
                ),
              ),
              if (selected != null) ...<Widget>[
                KitSettingsRow(
                  label: selected.name,
                  note:
                      '${selected.logicalWidth} x ${selected.logicalHeight} @ ${selected.scale.toStringAsFixed(2)}x (${selected.x}, ${selected.y})',
                  trailing: KitSettingsButton(
                    label: cfgState.draftPrimaryOutput == selected.name
                        ? kitTr(context, 'Primary')
                        : kitTr(context, 'Set Primary'),
                    primary: cfgState.draftPrimaryOutput == selected.name,
                    onTap: cfgState.draftPrimaryOutput == selected.name
                        ? null
                        : () => ctrl.setPrimaryOutput(selected.name),
                  ),
                ),
                if (distinctModes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${kitTr(context, 'Resolution')} / ${kitTr(context, 'Refresh Rate')}',
                          style: KitSettingsType.caption(context),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final m in distinctModes)
                              KitSettingsChip(
                                label:
                                    '${m.width}x${m.height} ${m.refreshHz.round()}Hz',
                                selected: selected.currentMode == m,
                                onTap: () => ctrl.setMode(selected.name, m),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                KitSettingsSegmentedRow<double>(
                  label: kitTr(context, 'Display Scale'),
                  value: _scalePresets.reduce(
                    (a, b) =>
                        (selected.scale - a).abs() <= (selected.scale - b).abs()
                        ? a
                        : b,
                  ),
                  options: <KitSegmentOption<double>>[
                    for (final s in _scalePresets)
                      KitSegmentOption<double>(
                        value: s,
                        label: '${(s * 100).round()}%',
                      ),
                  ],
                  onChanged: (s) => ctrl.setScale(selected.name, s),
                ),
                if (draftOutputs.length > 1)
                  KitSettingsRow(
                    label: kitTr(context, 'Position'),
                    note: 'X = ${selected.x}, Y = ${selected.y}',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        KitSettingsButton(
                          label: kitTr(context, 'Left'),
                          onTap: () => ctrl.setPosition(
                            selected.name,
                            math.max(0, selected.x - 160),
                            selected.y,
                          ),
                        ),
                        const SizedBox(width: 6),
                        KitSettingsButton(
                          label: kitTr(context, 'Right'),
                          onTap: () => ctrl.setPosition(
                            selected.name,
                            selected.x + 160,
                            selected.y,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (cfgState.dirty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        KitSettingsButton(
                          label: kitTr(context, 'Discard'),
                          onTap: ctrl.discard,
                        ),
                        const SizedBox(width: 8),
                        KitSettingsButton(
                          label: kitTr(context, 'Apply Layout'),
                          primary: true,
                          onTap: cfgState.applying
                              ? null
                              : () async {
                                  await ctrl.apply();
                                  if (!context.mounted) return;
                                  shellToastStore.show(
                                    title: kitTr(context, 'Saved'),
                                    tone: 'success',
                                  );
                                },
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ],
        ),
      ],
    );
  }
}

class _MonitorArrangementCanvas extends StatefulWidget {
  const _MonitorArrangementCanvas({
    required this.outputs,
    required this.selectedName,
    required this.primaryName,
    required this.onSelect,
    required this.onMove,
  });

  final List<DenialOutput> outputs;
  final String? selectedName;
  final String? primaryName;
  final ValueChanged<String> onSelect;
  final void Function(String name, int x, int y) onMove;

  @override
  State<_MonitorArrangementCanvas> createState() =>
      _MonitorArrangementCanvasState();
}

class _MonitorArrangementCanvasState extends State<_MonitorArrangementCanvas> {
  String? _dragName;
  Offset _dragAccum = Offset.zero;
  int _dragStartX = 0;
  int _dragStartY = 0;

  @override
  Widget build(BuildContext context) {
    final outputs = widget.outputs;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    var minX = outputs.first.x.toDouble();
    var minY = outputs.first.y.toDouble();
    var maxX = (outputs.first.x + outputs.first.logicalWidth).toDouble();
    var maxY = (outputs.first.y + outputs.first.logicalHeight).toDouble();
    for (final o in outputs) {
      minX = math.min(minX, o.x.toDouble());
      minY = math.min(minY, o.y.toDouble());
      maxX = math.max(maxX, (o.x + o.logicalWidth).toDouble());
      maxY = math.max(maxY, (o.y + o.logicalHeight).toDouble());
    }
    final spanW = math.max(1.0, maxX - minX);
    final spanH = math.max(1.0, maxY - minY);

    return Container(
      height: 164,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(color: theme.colors.hairlineSoft, width: 0.9),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = math.min(box.maxWidth / spanW, box.maxHeight / spanH);
          final offX = (box.maxWidth - spanW * scale) / 2;
          final offY = (box.maxHeight - spanH * scale) / 2;
          return Stack(
            children: <Widget>[
              for (var idx = 0; idx < outputs.length; idx++)
                () {
                  final o = outputs[idx];
                  final isSelected = o.name == widget.selectedName;
                  final isDragging = o.name == _dragName;
                  final dxPx = isDragging ? _dragAccum.dx : 0.0;
                  final dyPx = isDragging ? _dragAccum.dy : 0.0;
                  return Positioned(
                    left: offX + (o.x - minX) * scale + dxPx,
                    top: offY + (o.y - minY) * scale + dyPx,
                    width: math.max(58, o.logicalWidth * scale),
                    height: math.max(40, o.logicalHeight * scale),
                    child: MouseRegion(
                      cursor: outputs.length > 1
                          ? SystemMouseCursors.grab
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        onPanStart: outputs.length > 1
                            ? (_) {
                                widget.onSelect(o.name);
                                setState(() {
                                  _dragName = o.name;
                                  _dragAccum = Offset.zero;
                                  _dragStartX = o.x;
                                  _dragStartY = o.y;
                                });
                              }
                            : null,
                        onPanUpdate: outputs.length > 1
                            ? (d) => setState(() => _dragAccum += d.delta)
                            : null,
                        onPanEnd: outputs.length > 1
                            ? (_) {
                                final safeScale = math.max(0.02, scale);
                                final rawX =
                                    _dragStartX + (_dragAccum.dx / safeScale);
                                final rawY =
                                    _dragStartY + (_dragAccum.dy / safeScale);
                                final snappedX = math.max(
                                  0,
                                  (rawX / 16).round() * 16,
                                );
                                final snappedY = math.max(
                                  0,
                                  (rawY / 16).round() * 16,
                                );
                                setState(() {
                                  _dragName = null;
                                  _dragAccum = Offset.zero;
                                });
                                widget.onMove(o.name, snappedX, snappedY);
                              }
                            : null,
                        onPanCancel: () => setState(() {
                          _dragName = null;
                          _dragAccum = Offset.zero;
                        }),
                        child: Pressable(
                          onTap: () => widget.onSelect(o.name),
                          scale: 0.98,
                          semanticLabel: '${idx + 1} ${o.name}',
                          semanticSelected: isSelected,
                          shape: BorderRadius.circular(style.corner(8)),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? accent.withValues(alpha: 0.22)
                                  : ink.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(
                                style.corner(8),
                              ),
                              border: Border.all(
                                color: isSelected
                                    ? accent
                                    : theme.colors.hairline,
                                width: isSelected ? 1.5 : 0.9,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                o.name == widget.primaryName
                                    ? '${idx + 1}: ${o.name} ★'
                                    : '${idx + 1}: ${o.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KitSettingsType.caption(
                                  context,
                                  color: isSelected ? accent : ink,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }(),
            ],
          );
        },
      ),
    );
  }
}

/// Color grading, gamma, saturation, contrast, and `.cube` LUT settings tab
/// backed by `denialBridgeProvider` with explicit CLI fallback when the
/// control socket is unavailable.
class ShellColorGradeTab extends ConsumerStatefulWidget {
  const ShellColorGradeTab({super.key});

  @override
  ConsumerState<ShellColorGradeTab> createState() => _ShellColorGradeTabState();
}

class _ShellColorGradeTabState extends ConsumerState<ShellColorGradeTab> {
  ColorGradeSnapshot _snap = const ColorGradeSnapshot();
  List<ColorOutputPipelineStatus> _pipelines =
      const <ColorOutputPipelineStatus>[];
  final TextEditingController _lutCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _lutCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshPipelines() async {
    final pipes = await ColorControlSocketClient.readColorOutputs();
    if (!mounted) return;
    setState(() => _pipelines = pipes);
  }

  Future<void> _load() async {
    unawaited(_refreshPipelines());
    try {
      final bridge = ref.read(denialBridgeProvider);
      final raw = await bridge.readColorGrade();
      if (!mounted) return;
      setState(() {
        _snap = ColorGradeSnapshot.fromGradeMap(raw);
        _loaded = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _snap = _snap.copyWith(
          usingFallback: true,
          statusNote: 'Control socket unavailable; LUT commands use denialctl.',
        );
        _loaded = true;
      });
    }
  }

  Future<void> _commitGrade(BuildContext context, ColorGradeSnapshot next) async {
    setState(() => _snap = next);
    try {
      final bridge = ref.read(denialBridgeProvider);
      await bridge.writeColorGrade(grade: next.toGradeMap(), save: true);
      unawaited(_refreshPipelines());
    } on Object {
      if (!mounted) return;
      setState(() => _snap = next.copyWith(usingFallback: true));
      if (!context.mounted) return;
      shellToastStore.show(
        title: kitTr(context, 'Unavailable'),
        body: '${kitTr(context, 'Color Profile')} / ${kitTr(context, 'Night Light')}',
        tone: 'warning',
      );
    }
  }

  Future<void> _applyLut(BuildContext context, String path) async {
    final clean = path.trim();
    try {
      await ref.read(denialBridgeProvider).setColorBase(
        path: clean.isEmpty ? null : clean,
      );
      if (!mounted) return;
      setState(() => _snap = _snap.copyWith(lutPath: clean));
      unawaited(_refreshPipelines());
      if (!context.mounted) return;
      shellToastStore.show(
        title: kitTr(context, 'Saved'),
        tone: 'success',
      );
    } on Object {
      final ok = await ColorGradeCliFallback.applyLut(clean);
      if (!mounted || !context.mounted) return;
      shellToastStore.show(
        title: ok ? kitTr(context, 'Saved') : kitTr(context, 'Failed'),
        tone: ok ? 'success' : 'error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_loaded && _snap.usingFallback)
          KitSettingsBanner(
            icon: Icons.info_outline_rounded,
            message:
                '${kitTr(context, 'Color')}: ${kitTr(context, 'Unavailable')} (.cube LUT / ${kitTr(context, 'Night Light')})',
          ),
        if (_pipelines.isNotEmpty) _ColorPipelineStatusCard(pipelines: _pipelines),
        KitSettingsSection(
          title: kitIsChinese(context) ? '色彩与伽马' : 'Color & Gamma',
          note: kitIsChinese(context)
              ? '作用于整个合成器输出（可叠加 .cube 色彩配置）；护眼夜览的定时与色温在「显示与系统」页。'
              : 'Applies to the whole compositor output and can layer a .cube LUT; Night Light timing and warmth live under Display & System.',
          trailing: KitSettingsButton(
            label: kitTr(context, 'Reset'),
            onTap: _snap.isNeutral
                ? null
                : () {
                    final prev = _snap;
                    unawaited(_commitGrade(context, const ColorGradeSnapshot()));
                    shellToastStore.show(
                      title: kitTr(context, 'Reset'),
                      actionLabel: kitTr(context, 'Undo'),
                      onAction: () => unawaited(_commitGrade(context, prev)),
                    );
                  },
          ),
          children: <Widget>[
            KitSettingsSlider(
              label: kitTr(context, 'Temperature'),
              value: _snap.temperature,
              min: -1.0,
              max: 1.0,
              step: 0.05,
              text: (v) => v == 0
                  ? kitTr(context, 'Neutral')
                  : (v > 0 ? '+${(v * 100).round()}' : '${(v * 100).round()}'),
              onChanged: (v) => unawaited(
                _commitGrade(context, _snap.copyWith(temperature: v)),
              ),
            ),
            KitSettingsSlider(
              label: kitTr(context, 'Gamma'),
              value: _snap.gamma,
              min: 0.6,
              max: 1.6,
              step: 0.02,
              text: (v) => v.toStringAsFixed(2),
              onChanged: (v) => unawaited(
                _commitGrade(context, _snap.copyWith(gamma: v)),
              ),
            ),
            KitSettingsSlider(
              label: kitTr(context, 'Saturation'),
              value: _snap.saturation,
              min: 0.2,
              max: 1.6,
              step: 0.05,
              text: (v) => '${(v * 100).round()}%',
              onChanged: (v) => unawaited(
                _commitGrade(context, _snap.copyWith(saturation: v)),
              ),
            ),
            KitSettingsSlider(
              label: kitTr(context, 'Contrast'),
              value: _snap.contrast,
              min: 0.6,
              max: 1.4,
              step: 0.05,
              text: (v) => '${(v * 100).round()}%',
              onChanged: (v) => unawaited(
                _commitGrade(context, _snap.copyWith(contrast: v)),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: '${kitTr(context, 'Color Profile')} (.cube LUT)',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: KitSettingsTextField(
                      controller: _lutCtrl,
                      hint: '/path/to/profile.cube',
                      autofocus: false,
                      maxLength: 260,
                      onSubmitted: () => unawaited(_applyLut(context, _lutCtrl.text)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: kitTr(context, 'Apply LUT'),
                    primary: true,
                    onTap: () => unawaited(_applyLut(context, _lutCtrl.text)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ColorPipelineStatusCard extends StatelessWidget {
  const _ColorPipelineStatusCard({required this.pipelines});

  final List<ColorOutputPipelineStatus> pipelines;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final hasGpu = pipelines.any((p) => p.usesGpuCopy);
    return KitSettingsSection(
      title: zh ? '硬件调色管线 (CRTC)' : 'Color Pipeline (CRTC)',
      note: hasGpu
          ? (zh
              ? '检测到部分输出走 GPU 场景复制；3D LUT 或超出 CRTC 能力的调整会触发复制路径。'
              : 'One or more outputs use GPU scene copy; 3D LUTs or unsupported CRTC stages use the GPU path.')
          : (zh
              ? '白平衡、曝光与饱和度优先由显示引擎 CRTC 硬件零拷贝执行。'
              : 'White balance, exposure, and saturation run zero-copy in the display engine CRTC when supported.'),
      children: <Widget>[
        for (final p in pipelines)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        p.display.isNotEmpty
                            ? '${p.display} (${p.output})'
                            : p.output,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Matrix: ${p.matrix} / Curves: ${p.curves} / LUT: ${p.table}',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: (p.isHardwareCrtc
                            ? const Color(0xFF30D158)
                            : (p.usesGpuCopy
                                ? const Color(0xFFFF9F0A)
                                : theme.colors.textSecondary))
                        .withValues(alpha: 0.16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    child: Text(
                      p.isHardwareCrtc
                          ? (zh ? 'CRTC 硬件直出' : 'CRTC Hardware')
                          : (p.usesGpuCopy
                              ? (zh ? 'GPU 复制' : 'GPU Copy')
                              : (zh ? '直通' : 'Bypass')),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: p.isHardwareCrtc
                            ? const Color(0xFF30D158)
                            : (p.usesGpuCopy
                                ? const Color(0xFFFF9F0A)
                                : theme.colors.textSecondary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
