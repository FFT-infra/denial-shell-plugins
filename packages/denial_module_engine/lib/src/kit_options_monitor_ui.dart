import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../kit_options_ui.dart';

/// Shared collapsible multi-monitor scope and per-display override editor for
/// Top Bar (`surface: 'bar'`) and Dock (`surface: 'dock'`).
class KitMonitorOverridesEditor extends StatefulWidget {
  const KitMonitorOverridesEditor({
    required this.surface,
    required this.outputs,
    super.key,
  });

  final String surface;
  final List<({String name, bool isMain})> outputs;

  @override
  State<KitMonitorOverridesEditor> createState() =>
      _KitMonitorOverridesEditorState();
}

class _KitMonitorOverridesEditorState extends State<KitMonitorOverridesEditor> {
  bool _expanded = false;
  String? _selectedOutput;

  bool get _isBar => widget.surface == 'bar';

  @override
  void initState() {
    super.initState();
    kitBarMonitorScope.addListener(_changed);
    kitBarMonitorOverrides.addListener(_changed);
    kitDockMonitorOverrides.addListener(_changed);
  }

  @override
  void dispose() {
    kitBarMonitorScope.removeListener(_changed);
    kitBarMonitorOverrides.removeListener(_changed);
    kitDockMonitorOverrides.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  List<String> _allOutputNames() {
    final names = <String>{
      for (final o in widget.outputs)
        if (o.name.trim().isNotEmpty) o.name.trim(),
      ...(_isBar
          ? kitBarMonitorOverrides.value.keys
          : kitDockMonitorOverrides.value.keys),
    };
    return names.toList();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final names = _allOutputNames();
    final selected =
        (_selectedOutput != null && names.contains(_selectedOutput))
            ? _selectedOutput!
            : (names.isNotEmpty ? names.first : null);
    final overrideCount = _isBar
        ? kitBarMonitorOverrides.value.length
        : kitDockMonitorOverrides.value.length;

    return KitSettingsSection(
      title: _isBar
          ? (zh ? '多显示器与单屏独立配置' : 'Multi-Display & Per-Monitor Overrides')
          : (zh ? '程序坞单屏独立配置' : 'Per-Monitor Dock Overrides'),
      note: _isBar
          ? (zh
                ? '控制顶栏在多屏下的可见范围，并可为每个显示器单独覆盖高度、字号、停靠边或隐藏状态。'
                : 'Choose which displays show the bar and optionally override height, text scale, edge, or visibility per display.')
          : (zh
                ? '为特定显示器单独覆盖程序坞的可见性、图标尺寸或停靠位置。'
                : 'Override Dock visibility, icon size, or edge independently per display.'),
      onReset: (_isBar && kitBarMonitorScope.value != KitMonitorScope.all) ||
              overrideCount > 0
          ? () {
              if (_isBar) {
                kitBarMonitorScope.value = KitMonitorScope.all;
                kitBarMonitorOverrides.clearAll();
              } else {
                kitDockMonitorOverrides.clearAll();
              }
            }
          : null,
      children: <Widget>[
        if (_isBar)
          KitSettingsSegmentedRow<KitMonitorScope>(
            label: zh ? '显示范围' : 'Display Scope',
            expanded: true,
            value: kitBarMonitorScope.value,
            options: <KitSegmentOption<KitMonitorScope>>[
              for (final scope in KitMonitorScope.values)
                KitSegmentOption<KitMonitorScope>(
                  value: scope,
                  label: scope.label(chinese: zh),
                ),
            ],
            onChanged: (next) => kitBarMonitorScope.value = next,
          ),
        KitSettingsActionRow(
          icon: Icons.monitor_outlined,
          label: zh ? '按显示器独立覆盖' : 'Per-display overrides',
          trailingText: overrideCount == 0
              ? (zh ? '跟随全局' : 'Global')
              : (zh ? '已定制 $overrideCount 块屏' : '$overrideCount customized'),
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded && selected != null) ...<Widget>[
          KitOptionChipGroupRow(
            label: zh ? '选择显示器' : 'Select Display',
            children: <Widget>[
              for (final name in names)
                KitSettingsChip(
                  label: widget.outputs.any((o) => o.name == name && o.isMain)
                      ? '$name (${zh ? '主屏' : 'Primary'})'
                      : name,
                  selected: selected == name,
                  onTap: () => setState(() => _selectedOutput = name),
                ),
            ],
          ),
          if (_isBar)
            ..._buildBarMonitorControls(context, selected, zh)
          else
            ..._buildDockMonitorControls(context, selected, zh),
        ],
      ],
    );
  }

  List<Widget> _buildBarMonitorControls(
    BuildContext context,
    String output,
    bool zh,
  ) {
    final ov = kitBarMonitorOverrides.of(output);
    return <Widget>[
      KitSettingsToggle(
        label: zh ? '在此显示器隐藏顶栏' : 'Hide top bar on this display',
        value: ov.hidden,
        onChanged: (v) => kitBarMonitorOverrides.updateOutput(
          output,
          (c) => c.copyWith(hidden: v),
        ),
      ),
      if (!ov.hidden) ...<Widget>[
        KitSettingsSlider(
          label: zh ? '独立栏高' : 'Custom bar height',
          value: ov.barHeight ?? 30.0,
          min: 22,
          max: 56,
          step: 1,
          text: (v) => ov.barHeight == null
              ? (zh ? '全局' : 'Global')
              : '${v.round()} px',
          onReset: ov.barHeight != null
              ? () => kitBarMonitorOverrides.updateOutput(
                    output,
                    (c) => c.copyWith(barHeight: () => null),
                  )
              : null,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(barHeight: () => v.roundToDouble()),
          ),
        ),
        KitSettingsSlider(
          label: zh ? '独立文字缩放' : 'Custom text scale',
          value: ov.textScale ?? 1.0,
          min: 0.75,
          max: 1.50,
          step: 0.05,
          text: (v) => ov.textScale == null
              ? (zh ? '全局' : 'Global')
              : '${(v * 100).round()}%',
          onReset: ov.textScale != null
              ? () => kitBarMonitorOverrides.updateOutput(
                    output,
                    (c) => c.copyWith(textScale: () => null),
                  )
              : null,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(textScale: () => v),
          ),
        ),
        KitSettingsToggle(
          label: zh ? '在此显示器隐藏灵动岛' : 'Hide Dynamic Island on this display',
          value: ov.hideIsland,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(hideIsland: v),
          ),
        ),
      ],
      if (ov.hasOverrides)
        KitSettingsRow(
          label: zh ? '恢复 $output 跟随全局设置' : 'Reset $output to global',
          trailing: KitSettingsButton(
            label: zh ? '重置此屏' : 'Reset Display',
            onTap: () => kitBarMonitorOverrides.clearOutput(output),
          ),
        ),
    ];
  }

  List<Widget> _buildDockMonitorControls(
    BuildContext context,
    String output,
    bool zh,
  ) {
    final ov = kitDockMonitorOverrides.of(output);
    return <Widget>[
      KitSettingsToggle(
        label: zh ? '在此显示器隐藏程序坞' : 'Hide Dock on this display',
        value: ov.hidden,
        onChanged: (v) => kitDockMonitorOverrides.updateOutput(
          output,
          (c) => c.copyWith(hidden: v),
        ),
      ),
      if (!ov.hidden) ...<Widget>[
        KitSettingsSlider(
          label: zh ? '独立图标尺寸' : 'Custom icon size',
          value: ov.iconSize ?? 42.0,
          min: 24,
          max: 88,
          step: 2,
          text: (v) => ov.iconSize == null
              ? (zh ? '全局' : 'Global')
              : '${v.round()} px',
          onReset: ov.iconSize != null
              ? () => kitDockMonitorOverrides.updateOutput(
                    output,
                    (c) => c.copyWith(iconSize: () => null),
                  )
              : null,
          onChanged: (v) => kitDockMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(iconSize: () => v.roundToDouble()),
          ),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '独立停靠边' : 'Custom edge',
          expanded: true,
          value: ov.position ?? 'global',
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(
              value: 'global',
              label: zh ? '全局' : 'Global',
            ),
            KitSegmentOption<String>(
              value: 'bottom',
              label: zh ? '底边' : 'Bottom',
            ),
            KitSegmentOption<String>(
              value: 'left',
              label: zh ? '左侧' : 'Left',
            ),
            KitSegmentOption<String>(
              value: 'right',
              label: zh ? '右侧' : 'Right',
            ),
          ],
          onChanged: (next) => kitDockMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(position: () => next == 'global' ? null : next),
          ),
        ),
      ],
      if (ov.hasOverrides)
        KitSettingsRow(
          label: zh ? '恢复 $output 跟随全局设置' : 'Reset $output to global',
          trailing: KitSettingsButton(
            label: zh ? '重置此屏' : 'Reset Display',
            onTap: () => kitDockMonitorOverrides.clearOutput(output),
          ),
        ),
    ];
  }
}
