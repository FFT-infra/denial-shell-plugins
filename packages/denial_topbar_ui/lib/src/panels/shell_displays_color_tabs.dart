import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show DenialOutput;
import 'package:denial_flutter_sdk/state.dart'
    show
        denialBridgeProvider,
        displayLayoutProvider,
        outputConfigurationProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/color_grade_controller.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_toast_host.dart';

/// Visual multi-monitor arrangement canvas + per-output scale/primary/enable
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
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final cfgState = ref.watch(outputConfigurationProvider);
    final ctrl = ref.read(outputConfigurationProvider.notifier);
    final layout = ref.watch(displayLayoutProvider);
    final draftOutputs = cfgState.draftOutputs;
    final selected = cfgState.selectedOutput;
    final pendingConfirm = cfgState.configuration?.pendingConfirmation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (pendingConfirm != null)
          KitSettingsBanner(
            icon: Icons.timer_outlined,
            accentTone: true,
            message: zh
                ? '显示器配置已应用，请确认画面正常，否则将自动回退。'
                : 'Display changes applied. Confirm to keep or roll back automatically.',
            actionLabel: zh ? '确认保留' : 'Keep Changes',
            onAction: () => unawaited(ctrl.keepChanges()),
          ),
        if (cfgState.error != null && cfgState.error!.isNotEmpty)
          KitSettingsBanner(
            icon: Icons.warning_amber_rounded,
            message: cfgState.error!,
          ),
        KitSettingsSection(
          title: zh
              ? '显示器排布与缩放 (${draftOutputs.length})'
              : 'Display Arrangement & Scale (${draftOutputs.length})',
          note: zh
              ? '点击画布中的屏幕块选择显示器，支持快捷左右偏移、缩放调整与安全确认回退。'
              : 'Click a display tile to adjust scale, primary role, or relative position with safe rollback.',
          trailing: KitSettingsButton(
            label: zh ? '刷新' : 'Refresh',
            icon: Icons.refresh_rounded,
            onTap: () => unawaited(ctrl.refresh()),
          ),
          children: <Widget>[
            if (draftOutputs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: KitEmptyState(
                  icon: Icons.monitor_rounded,
                  title: zh ? '未读取到可配置显示器' : 'No configurable displays yet',
                  description: layout != null && layout.outputs.isNotEmpty
                      ? layout.outputs.map((o) => o.name).join(' / ')
                      : null,
                  actionLabel: zh ? '重新扫描' : 'Rescan',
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
                ),
              ),
              if (selected != null) ...<Widget>[
                KitSettingsRow(
                  label: selected.name,
                  note:
                      '${selected.logicalWidth} x ${selected.logicalHeight} @ ${(selected.scale).toStringAsFixed(2)}x  (${selected.x}, ${selected.y})',
                  trailing: KitSettingsButton(
                    label: cfgState.draftPrimaryOutput == selected.name
                        ? (zh ? '主显示器' : 'Primary')
                        : (zh ? '设为主屏' : 'Set Primary'),
                    primary: cfgState.draftPrimaryOutput == selected.name,
                    onTap: cfgState.draftPrimaryOutput == selected.name
                        ? null
                        : () => ctrl.setPrimaryOutput(selected.name),
                  ),
                ),
                KitSettingsSegmentedRow<double>(
                  label: zh ? '显示缩放' : 'Display Scale',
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
                    label: zh ? '水平位置微调' : 'Horizontal Position',
                    note: 'X = ${selected.x}, Y = ${selected.y}',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        KitSettingsButton(
                          label: zh ? '左移' : 'Left',
                          onTap: () => ctrl.setPosition(
                            selected.name,
                            math.max(0, selected.x - 160),
                            selected.y,
                          ),
                        ),
                        const SizedBox(width: 6),
                        KitSettingsButton(
                          label: zh ? '右移' : 'Right',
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
                          label: zh ? '放弃更改' : 'Discard',
                          onTap: ctrl.discard,
                        ),
                        const SizedBox(width: 8),
                        KitSettingsButton(
                          label: zh ? '应用排布' : 'Apply Layout',
                          primary: true,
                          onTap: cfgState.applying
                              ? null
                              : () async {
                                  await ctrl.apply();
                                  if (!context.mounted) return;
                                  shellToastStore.show(
                                    title: zh
                                        ? '已应用显示器配置'
                                        : 'Display layout applied',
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

class _MonitorArrangementCanvas extends StatelessWidget {
  const _MonitorArrangementCanvas({
    required this.outputs,
    required this.selectedName,
    required this.primaryName,
    required this.onSelect,
  });

  final List<DenialOutput> outputs;
  final String? selectedName;
  final String? primaryName;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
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
      height: 150,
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
              for (final o in outputs)
                Positioned(
                  left: offX + (o.x - minX) * scale,
                  top: offY + (o.y - minY) * scale,
                  width: math.max(54, o.logicalWidth * scale),
                  height: math.max(38, o.logicalHeight * scale),
                  child: Pressable(
                    onTap: () => onSelect(o.name),
                    scale: 0.98,
                    semanticLabel: o.name,
                    semanticSelected: o.name == selectedName,
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: o.name == selectedName
                            ? accent.withValues(alpha: 0.22)
                            : ink.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(style.corner(8)),
                        border: Border.all(
                          color: o.name == selectedName
                              ? accent
                              : theme.colors.hairline,
                          width: o.name == selectedName ? 1.5 : 0.9,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          o.name == primaryName ? '${o.name} ★' : o.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitSettingsType.caption(
                            context,
                            color: o.name == selectedName ? accent : ink,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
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

  Future<void> _load() async {
    try {
      final bridge = ref.read(denialBridgeProvider);
      await bridge.prepareColorTuning();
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

  Future<void> _commitGrade(ColorGradeSnapshot next, bool zh) async {
    setState(() => _snap = next);
    try {
      final bridge = ref.read(denialBridgeProvider);
      await bridge.writeColorGrade(grade: next.toGradeMap(), save: true);
    } on Object {
      if (!mounted) return;
      setState(() => _snap = next.copyWith(usingFallback: true));
      shellToastStore.show(
        title: zh ? '色彩控制通道暂不可用' : 'Color control socket unavailable',
        body: zh
            ? '当前会话仅支持通过 LUT 文件或护眼夜览调节色彩。'
            : 'Use LUT files or Night Light when direct grading is unavailable.',
        tone: 'warning',
      );
    }
  }

  Future<void> _applyLut(String path, bool zh) async {
    final clean = path.trim();
    try {
      await ref.read(denialBridgeProvider).setColorBase(
        path: clean.isEmpty ? null : clean,
      );
      if (!mounted) return;
      setState(() => _snap = _snap.copyWith(lutPath: clean));
      shellToastStore.show(
        title: clean.isEmpty
            ? (zh ? '已清除 LUT 色彩配置' : 'Cleared color LUT')
            : (zh ? '已加载色彩 LUT' : 'Loaded color LUT'),
        tone: 'success',
      );
    } on Object {
      final ok = await ColorGradeCliFallback.applyLut(clean);
      if (!mounted) return;
      shellToastStore.show(
        title: ok
            ? (zh ? '已通过命令行应用 LUT' : 'Applied LUT via denialctl')
            : (zh ? '加载 LUT 失败' : 'Failed to load LUT'),
        tone: ok ? 'success' : 'error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_loaded && _snap.usingFallback)
          KitSettingsBanner(
            icon: Icons.info_outline_rounded,
            message: zh
                ? '当前会话未开启色彩直控通道，实时微调已切换为降级兼容模式（仍可加载 .cube LUT）。'
                : 'Direct color grading socket unavailable; running in fallback mode (.cube LUT supported).',
          ),
        KitSettingsSection(
          title: zh ? '屏幕色彩分级与 Gamma' : 'Color Grading & Gamma',
          note: zh
              ? '实时调节色温、伽马、饱和度与对比度，随时可一键还原中性色彩。'
              : 'Tune temperature, gamma, saturation, and contrast with one-click neutral reset.',
          trailing: KitSettingsButton(
            label: zh ? '恢复中性' : 'Reset',
            onTap: _snap.isNeutral
                ? null
                : () {
                    final prev = _snap;
                    unawaited(_commitGrade(const ColorGradeSnapshot(), zh));
                    shellToastStore.show(
                      title: zh ? '已恢复中性色彩' : 'Color grading reset',
                      actionLabel: zh ? '撤销' : 'Undo',
                      onAction: () => unawaited(_commitGrade(prev, zh)),
                    );
                  },
          ),
          children: <Widget>[
            KitSettingsSlider(
              label: zh ? '色温倾向' : 'Temperature',
              value: _snap.temperature,
              min: -1.0,
              max: 1.0,
              step: 0.05,
              text: (v) => v == 0
                  ? (zh ? '中性' : '0')
                  : (v > 0 ? '+${(v * 100).round()}' : '${(v * 100).round()}'),
              onChanged: (v) =>
                  unawaited(_commitGrade(_snap.copyWith(temperature: v), zh)),
            ),
            KitSettingsSlider(
              label: zh ? '伽马 (Gamma)' : 'Gamma',
              value: _snap.gamma,
              min: 0.6,
              max: 1.6,
              step: 0.02,
              text: (v) => v.toStringAsFixed(2),
              onChanged: (v) =>
                  unawaited(_commitGrade(_snap.copyWith(gamma: v), zh)),
            ),
            KitSettingsSlider(
              label: zh ? '饱和度' : 'Saturation',
              value: _snap.saturation,
              min: 0.2,
              max: 1.6,
              step: 0.05,
              text: (v) => '${(v * 100).round()}%',
              onChanged: (v) =>
                  unawaited(_commitGrade(_snap.copyWith(saturation: v), zh)),
            ),
            KitSettingsSlider(
              label: zh ? '对比度' : 'Contrast',
              value: _snap.contrast,
              min: 0.6,
              max: 1.4,
              step: 0.05,
              text: (v) => '${(v * 100).round()}%',
              onChanged: (v) =>
                  unawaited(_commitGrade(_snap.copyWith(contrast: v), zh)),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '色彩查找表 (.cube LUT)' : 'Color Profile (.cube LUT)',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: KitSettingsTextField(
                      controller: _lutCtrl,
                      hint: zh
                          ? '输入 .cube 文件路径，留空并点击应用可清除'
                          : 'Path to .cube LUT file (leave empty to clear)',
                      autofocus: false,
                      maxLength: 260,
                      onSubmitted: () => unawaited(_applyLut(_lutCtrl.text, zh)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '应用 LUT' : 'Apply LUT',
                    primary: true,
                    onTap: () => unawaited(_applyLut(_lutCtrl.text, zh)),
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
