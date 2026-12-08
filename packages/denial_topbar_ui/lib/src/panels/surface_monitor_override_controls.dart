import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellSurfaceInstanceConfig, ShellSurfaceInstanceKind;
import 'package:denial_module_engine/kit_options_ui.dart'
    show KitOptionChipGroupRow;
import 'package:flutter/widgets.dart';

/// Shared 4-corner border-radius sliders reused by per-instance and
/// per-display override editors.
class SurfaceCornerRadiiControls extends StatelessWidget {
  const SurfaceCornerRadiiControls({
    required this.zh,
    required this.topLeft,
    required this.topRight,
    required this.bottomLeft,
    required this.bottomRight,
    required this.onChanged,
    super.key,
  });

  final bool zh;
  final double? topLeft;
  final double? topRight;
  final double? bottomLeft;
  final double? bottomRight;
  final void Function({
    double? tl,
    double? tr,
    double? bl,
    double? br,
    bool resetAll,
  })
  onChanged;

  @override
  Widget build(BuildContext context) {
    Widget slider(String label, double? val, void Function(double?) setVal) =>
        KitSettingsSlider(
          label: label,
          value: val ?? 14.0,
          min: 0,
          max: 48,
          step: 2,
          text: (v) => val == null ? (zh ? '默认' : 'Default') : '${v.round()} px',
          onReset: val != null ? () => setVal(null) : null,
          onChanged: (v) => setVal(v.roundToDouble()),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        slider(
          zh ? '左上角圆角' : 'Top-left radius',
          topLeft,
          (v) => onChanged(tl: v),
        ),
        slider(
          zh ? '右上角圆角' : 'Top-right radius',
          topRight,
          (v) => onChanged(tr: v),
        ),
        slider(
          zh ? '左下角圆角' : 'Bottom-left radius',
          bottomLeft,
          (v) => onChanged(bl: v),
        ),
        slider(
          zh ? '右下角圆角' : 'Bottom-right radius',
          bottomRight,
          (v) => onChanged(br: v),
        ),
      ],
    );
  }
}

/// Inline per-display override controls for Bar, Dock, or Dynamic Island.
class SurfacePerDisplayOverridePanel extends StatefulWidget {
  const SurfacePerDisplayOverridePanel({
    required this.kind,
    required this.outputNames,
    required this.primaryOutputName,
    this.selectedInstance,
    this.onUpsertInstance,
    super.key,
  });

  final ShellSurfaceInstanceKind kind;
  final List<String> outputNames;
  final String? primaryOutputName;
  final ShellSurfaceInstanceConfig? selectedInstance;
  final ValueChanged<ShellSurfaceInstanceConfig>? onUpsertInstance;

  @override
  State<SurfacePerDisplayOverridePanel> createState() =>
      _SurfacePerDisplayOverridePanelState();
}

class _SurfacePerDisplayOverridePanelState
    extends State<SurfacePerDisplayOverridePanel> {
  String? _selectedOutput;
  bool _showCorners = false;

  bool get _usesPerInstanceMap {
    final sid = widget.selectedInstance?.surfaceId.trim() ?? '';
    if (sid.isEmpty || widget.onUpsertInstance == null) return false;
    return switch (widget.kind) {
      ShellSurfaceInstanceKind.bar =>
        sid != 'primary' && sid != 'topBar' && sid != 'primaryBar',
      ShellSurfaceInstanceKind.dock =>
        sid != 'primary' && sid != 'dock' && sid != 'primaryDock',
      ShellSurfaceInstanceKind.island =>
        sid != 'island' && sid != 'primaryIsland',
    };
  }

  void _updateInstanceMonitor(
    String out,
    Map<String, Object?> Function(Map<String, Object?> cur) change,
  ) {
    final inst = widget.selectedInstance;
    final upsert = widget.onUpsertInstance;
    if (inst == null || upsert == null) return;
    final curMap = Map<String, Object?>.of(
      inst.monitorOverrides[out] ?? const <String, Object?>{},
    );
    final updated = change(curMap);
    final nextOverrides =
        Map<String, Map<String, Object?>>.of(inst.monitorOverrides);
    if (updated.isEmpty) {
      nextOverrides.remove(out);
    } else {
      nextOverrides[out] = Map<String, Object?>.unmodifiable(updated);
    }
    upsert(inst.copyWith(monitorOverrides: nextOverrides));
  }

  Widget _buildSecondaryInstanceOverride(
    BuildContext context,
    String out,
    bool zh,
  ) {
    final raw =
        widget.selectedInstance?.monitorOverrides[out] ??
        const <String, Object?>{};
    final hidden = raw['hidden'] == true;
    final opacity =
        (raw['backgroundOpacity'] as num?)?.toDouble();
    final extentKey = widget.kind == ShellSurfaceInstanceKind.dock
        ? 'iconSize'
        : (widget.kind == ShellSurfaceInstanceKind.bar
              ? 'barHeight'
              : 'height');
    final curExtent = (raw[extentKey] as num?)?.toDouble();
    final tl = (raw['radiusTopLeft'] as num?)?.toDouble();
    final tr = (raw['radiusTopRight'] as num?)?.toDouble();
    final bl = (raw['radiusBottomLeft'] as num?)?.toDouble();
    final br = (raw['radiusBottomRight'] as num?)?.toDouble();
    final hasCorners = tl != null || tr != null || bl != null || br != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh
              ? '在此屏隐藏 ${widget.selectedInstance!.name}'
              : 'Hide ${widget.selectedInstance!.name} on $out',
          value: hidden,
          onChanged: (v) => _updateInstanceMonitor(
            out,
            (c) => v ? (<String, Object?>{...c, 'hidden': true}) : (c..remove('hidden')),
          ),
        ),
        if (!hidden) ...<Widget>[
          KitSettingsSlider(
            label: widget.kind == ShellSurfaceInstanceKind.dock
                ? (zh ? '此屏图标尺寸' : 'Display Icon Size')
                : (zh ? '此屏厚度高度' : 'Display Thickness'),
            value: curExtent ?? (widget.kind == ShellSurfaceInstanceKind.dock ? 42.0 : 32.0),
            min: 22,
            max: widget.kind == ShellSurfaceInstanceKind.dock ? 88 : 64,
            step: 1,
            text: (v) => curExtent == null
                ? (zh ? '跟随实例' : 'Follow')
                : '${v.round()} px',
            onReset: curExtent != null
                ? () => _updateInstanceMonitor(out, (c) => c..remove(extentKey))
                : null,
            onChanged: (v) => _updateInstanceMonitor(
              out,
              (c) => <String, Object?>{...c, extentKey: v.roundToDouble()},
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏背景不透明度' : 'Display Opacity',
            value: opacity ?? 0.65,
            min: 0.0,
            max: 1.0,
            step: 0.05,
            text: (v) => opacity == null
                ? (zh ? '跟随实例' : 'Follow')
                : '${(v * 100).round()}%',
            onReset: opacity != null
                ? () => _updateInstanceMonitor(
                    out,
                    (c) => c..remove('backgroundOpacity'),
                  )
                : null,
            onChanged: (v) => _updateInstanceMonitor(
              out,
              (c) => <String, Object?>{...c, 'backgroundOpacity': v},
            ),
          ),
          KitSettingsActionRow(
            label: zh ? '此屏四角圆角覆写' : 'Display 4-Corner Radii',
            trailingText: hasCorners
                ? (zh ? '已定制' : 'Custom')
                : (zh ? '默认' : 'Default'),
            onTap: () => setState(() => _showCorners = !_showCorners),
          ),
          if (_showCorners)
            SurfaceCornerRadiiControls(
              zh: zh,
              topLeft: tl,
              topRight: tr,
              bottomLeft: bl,
              bottomRight: br,
              onChanged: ({tl, tr, bl, br, bool resetAll = false}) =>
                  _updateInstanceMonitor(out, (c) {
                    final next = Map<String, Object?>.of(c);
                    void put(String k, double? v) {
                      if (v == null && resetAll) {
                        next.remove(k);
                      } else if (v != null) {
                        next[k] = v;
                      }
                    }

                    put('radiusTopLeft', tl);
                    put('radiusTopRight', tr);
                    put('radiusBottomLeft', bl);
                    put('radiusBottomRight', br);
                    return next;
                  }),
            ),
        ],
        if (raw.isNotEmpty)
          KitSettingsRow(
            label: zh ? '重置 $out 实例覆写' : 'Reset $out Instance Override',
            trailing: KitSettingsButton(
              label: zh ? '重置此屏' : 'Reset Display',
              onTap: () => _updateInstanceMonitor(out, (_) => <String, Object?>{}),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final instMonKeys =
        widget.selectedInstance?.monitorOverrides.keys ?? const <String>[];
    final names = <String>{
      for (final n in widget.outputNames)
        if (n.trim().isNotEmpty) n.trim(),
      ...instMonKeys,
      if (!_usesPerInstanceMap)
        ...switch (widget.kind) {
          ShellSurfaceInstanceKind.bar => kitBarMonitorOverrides.value.keys,
          ShellSurfaceInstanceKind.dock => kitDockMonitorOverrides.value.keys,
          ShellSurfaceInstanceKind.island =>
            kitIslandMonitorOverrides.value.keys,
        },
    }.toList();
    if (names.isEmpty) {
      return KitSettingsRow(
        label: zh ? '分屏独立覆盖' : 'Per-Display Overrides',
        trailing: Text(
          zh ? '未检测到显示器输出' : 'No displays detected',
          style: KitSettingsType.note(context),
        ),
      );
    }
    final selected = (_selectedOutput != null && names.contains(_selectedOutput))
        ? _selectedOutput!
        : names.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitOptionChipGroupRow(
          label: zh ? '选择覆写显示器' : 'Display Override Target',
          children: <Widget>[
            for (final name in names)
              KitSettingsChip(
                label: name == widget.primaryOutputName
                    ? '$name (${zh ? '主屏' : 'Primary'})'
                    : name,
                selected: name == selected,
                onTap: () => setState(() => _selectedOutput = name),
              ),
          ],
        ),
        if (_usesPerInstanceMap)
          _buildSecondaryInstanceOverride(context, selected, zh)
        else
          switch (widget.kind) {
            ShellSurfaceInstanceKind.bar =>
              _buildBarOverride(context, selected, zh),
            ShellSurfaceInstanceKind.dock =>
              _buildDockOverride(context, selected, zh),
            ShellSurfaceInstanceKind.island =>
              _buildIslandOverride(context, selected, zh),
          },
      ],
    );
  }

  Widget _buildBarOverride(BuildContext context, String out, bool zh) {
    final ov = kitBarMonitorOverrides.of(out);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '在此屏隐藏主栏' : 'Hide Bar on $out',
          value: ov.hidden,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            out,
            (c) => c.copyWith(hidden: v),
          ),
        ),
        if (!ov.hidden) ...<Widget>[
          KitSettingsSegmentedRow<String>(
            label: zh ? '此屏停靠边' : 'Display Edge',
            expanded: true,
            value: ov.barSide ?? 'global',
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'global',
                label: zh ? '跟随' : 'Follow',
              ),
              KitSegmentOption<String>(value: 'top', label: zh ? '顶' : 'Top'),
              KitSegmentOption<String>(
                value: 'bottom',
                label: zh ? '底' : 'Bottom',
              ),
              KitSegmentOption<String>(value: 'left', label: zh ? '左' : 'Left'),
              KitSegmentOption<String>(
                value: 'right',
                label: zh ? '右' : 'Right',
              ),
            ],
            onChanged: (v) => kitBarMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(barSide: () => v == 'global' ? null : v),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏栏高' : 'Display Bar Height',
            value: ov.barHeight ?? 30.0,
            min: 22,
            max: 56,
            step: 1,
            text: (v) =>
                ov.barHeight == null ? (zh ? '跟随' : 'Follow') : '${v.round()} px',
            onReset: ov.barHeight != null
                ? () => kitBarMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(barHeight: () => null),
                  )
                : null,
            onChanged: (v) => kitBarMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(barHeight: () => v.roundToDouble()),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏背景不透明度' : 'Display Opacity',
            value: ov.backgroundOpacity ?? 0.55,
            min: 0.0,
            max: 1.0,
            step: 0.05,
            text: (v) => ov.backgroundOpacity == null
                ? (zh ? '跟随' : 'Follow')
                : '${(v * 100).round()}%',
            onReset: ov.backgroundOpacity != null
                ? () => kitBarMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(backgroundOpacity: () => null),
                  )
                : null,
            onChanged: (v) => kitBarMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(backgroundOpacity: () => v),
            ),
          ),
          KitSettingsToggle(
            label: zh ? '此屏自动隐藏' : 'Auto-hide on $out',
            value: ov.autoHide ?? false,
            onReset: ov.autoHide != null
                ? () => kitBarMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(autoHide: () => null),
                  )
                : null,
            onChanged: (v) => kitBarMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(autoHide: () => v),
            ),
          ),
          KitSettingsActionRow(
            label: zh ? '此屏四角圆角覆写' : 'Display 4-Corner Radii',
            trailingText: ov.hasCustomCorners
                ? (zh ? '已定制' : 'Custom')
                : (zh ? '默认' : 'Default'),
            onTap: () => setState(() => _showCorners = !_showCorners),
          ),
          if (_showCorners)
            SurfaceCornerRadiiControls(
              zh: zh,
              topLeft: ov.radiusTopLeft,
              topRight: ov.radiusTopRight,
              bottomLeft: ov.radiusBottomLeft,
              bottomRight: ov.radiusBottomRight,
              onChanged: ({tl, tr, bl, br, bool resetAll = false}) =>
                  kitBarMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(
                      radiusTopLeft: tl == null && !resetAll
                          ? null
                          : () => tl,
                      radiusTopRight: tr == null && !resetAll
                          ? null
                          : () => tr,
                      radiusBottomLeft: bl == null && !resetAll
                          ? null
                          : () => bl,
                      radiusBottomRight: br == null && !resetAll
                          ? null
                          : () => br,
                    ),
                  ),
            ),
        ],
        if (ov.hasOverrides)
          KitSettingsRow(
            label: zh ? '重置 $out 顶栏覆写' : 'Reset $out bar override',
            trailing: KitSettingsButton(
              label: zh ? '重置此屏' : 'Reset Display',
              onTap: () => kitBarMonitorOverrides.clearOutput(out),
            ),
          ),
      ],
    );
  }

  Widget _buildDockOverride(BuildContext context, String out, bool zh) {
    final ov = kitDockMonitorOverrides.of(out);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '在此屏隐藏程序坞' : 'Hide Dock on $out',
          value: ov.hidden,
          onChanged: (v) => kitDockMonitorOverrides.updateOutput(
            out,
            (c) => c.copyWith(hidden: v),
          ),
        ),
        if (!ov.hidden) ...<Widget>[
          KitSettingsSegmentedRow<String>(
            label: zh ? '此屏程序坞位置' : 'Display Dock Edge',
            expanded: true,
            value: ov.position ?? 'global',
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'global',
                label: zh ? '跟随' : 'Follow',
              ),
              KitSegmentOption<String>(
                value: 'bottom',
                label: zh ? '底边' : 'Bottom',
              ),
              KitSegmentOption<String>(value: 'left', label: zh ? '左侧' : 'Left'),
              KitSegmentOption<String>(
                value: 'right',
                label: zh ? '右侧' : 'Right',
              ),
            ],
            onChanged: (v) => kitDockMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(position: () => v == 'global' ? null : v),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏图标尺寸' : 'Display Icon Size',
            value: ov.iconSize ?? 42.0,
            min: 24,
            max: 88,
            step: 2,
            text: (v) =>
                ov.iconSize == null ? (zh ? '跟随' : 'Follow') : '${v.round()} px',
            onReset: ov.iconSize != null
                ? () => kitDockMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(iconSize: () => null),
                  )
                : null,
            onChanged: (v) => kitDockMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(iconSize: () => v.roundToDouble()),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏背景不透明度' : 'Display Opacity',
            value: ov.backgroundOpacity ?? 0.36,
            min: 0.0,
            max: 1.0,
            step: 0.05,
            text: (v) => ov.backgroundOpacity == null
                ? (zh ? '跟随' : 'Follow')
                : '${(v * 100).round()}%',
            onReset: ov.backgroundOpacity != null
                ? () => kitDockMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(backgroundOpacity: () => null),
                  )
                : null,
            onChanged: (v) => kitDockMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(backgroundOpacity: () => v),
            ),
          ),
          KitSettingsToggle(
            label: zh ? '此屏智能避让隐藏' : 'Auto-hide on $out',
            value: ov.autoHide ?? false,
            onReset: ov.autoHide != null
                ? () => kitDockMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(autoHide: () => null),
                  )
                : null,
            onChanged: (v) => kitDockMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(autoHide: () => v),
            ),
          ),
          KitSettingsActionRow(
            label: zh ? '此屏四角圆角覆写' : 'Display 4-Corner Radii',
            trailingText: ov.hasCustomCorners
                ? (zh ? '已定制' : 'Custom')
                : (zh ? '默认' : 'Default'),
            onTap: () => setState(() => _showCorners = !_showCorners),
          ),
          if (_showCorners)
            SurfaceCornerRadiiControls(
              zh: zh,
              topLeft: ov.radiusTopLeft,
              topRight: ov.radiusTopRight,
              bottomLeft: ov.radiusBottomLeft,
              bottomRight: ov.radiusBottomRight,
              onChanged: ({tl, tr, bl, br, bool resetAll = false}) =>
                  kitDockMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(
                      radiusTopLeft: tl == null && !resetAll
                          ? null
                          : () => tl,
                      radiusTopRight: tr == null && !resetAll
                          ? null
                          : () => tr,
                      radiusBottomLeft: bl == null && !resetAll
                          ? null
                          : () => bl,
                      radiusBottomRight: br == null && !resetAll
                          ? null
                          : () => br,
                    ),
                  ),
            ),
        ],
        if (ov.hasOverrides)
          KitSettingsRow(
            label: zh ? '重置 $out 程序坞覆写' : 'Reset $out dock override',
            trailing: KitSettingsButton(
              label: zh ? '重置此屏' : 'Reset Display',
              onTap: () => kitDockMonitorOverrides.clearOutput(out),
            ),
          ),
      ],
    );
  }

  Widget _buildIslandOverride(BuildContext context, String out, bool zh) {
    final ov = kitIslandMonitorOverrides.of(out);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '在此屏隐藏灵动岛' : 'Hide Island on $out',
          value: ov.hidden,
          onChanged: (v) => kitIslandMonitorOverrides.updateOutput(
            out,
            (c) => c.copyWith(hidden: v),
          ),
        ),
        if (!ov.hidden) ...<Widget>[
          KitSettingsSegmentedRow<String>(
            label: zh ? '此屏放置方式' : 'Display Island Placement',
            expanded: true,
            value: ov.placement ?? 'global',
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'global',
                label: zh ? '跟随' : 'Follow',
              ),
              KitSegmentOption<String>(value: 'bar', label: zh ? '顶栏' : 'Bar'),
              KitSegmentOption<String>(
                value: 'edgeNotch',
                label: zh ? '刘海' : 'Notch',
              ),
              KitSegmentOption<String>(
                value: 'topFloating',
                label: zh ? '顶浮' : 'Top',
              ),
              KitSegmentOption<String>(
                value: 'bottomFloating',
                label: zh ? '底浮' : 'Bottom',
              ),
              KitSegmentOption<String>(
                value: 'cornerHud',
                label: zh ? '角标' : 'Corner',
              ),
            ],
            onChanged: (v) => kitIslandMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(placement: () => v == 'global' ? null : v),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏岛高' : 'Display Island Height',
            value: ov.height ?? 32.0,
            min: 24,
            max: 56,
            step: 1,
            text: (v) =>
                ov.height == null ? (zh ? '跟随' : 'Follow') : '${v.round()} px',
            onReset: ov.height != null
                ? () => kitIslandMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(height: () => null),
                  )
                : null,
            onChanged: (v) => kitIslandMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(height: () => v.roundToDouble()),
            ),
          ),
          KitSettingsSlider(
            label: zh ? '此屏背景不透明度' : 'Display Opacity',
            value: ov.backgroundOpacity ?? 0.96,
            min: 0.0,
            max: 1.0,
            step: 0.05,
            text: (v) => ov.backgroundOpacity == null
                ? (zh ? '跟随' : 'Follow')
                : '${(v * 100).round()}%',
            onReset: ov.backgroundOpacity != null
                ? () => kitIslandMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(backgroundOpacity: () => null),
                  )
                : null,
            onChanged: (v) => kitIslandMonitorOverrides.updateOutput(
              out,
              (c) => c.copyWith(backgroundOpacity: () => v),
            ),
          ),
          KitSettingsActionRow(
            label: zh ? '此屏四角圆角覆写' : 'Display 4-Corner Radii',
            trailingText: ov.hasCustomCorners
                ? (zh ? '已定制' : 'Custom')
                : (zh ? '默认' : 'Default'),
            onTap: () => setState(() => _showCorners = !_showCorners),
          ),
          if (_showCorners)
            SurfaceCornerRadiiControls(
              zh: zh,
              topLeft: ov.radiusTopLeft,
              topRight: ov.radiusTopRight,
              bottomLeft: ov.radiusBottomLeft,
              bottomRight: ov.radiusBottomRight,
              onChanged: ({tl, tr, bl, br, bool resetAll = false}) =>
                  kitIslandMonitorOverrides.updateOutput(
                    out,
                    (c) => c.copyWith(
                      radiusTopLeft: tl == null && !resetAll
                          ? null
                          : () => tl,
                      radiusTopRight: tr == null && !resetAll
                          ? null
                          : () => tr,
                      radiusBottomLeft: bl == null && !resetAll
                          ? null
                          : () => bl,
                      radiusBottomRight: br == null && !resetAll
                          ? null
                          : () => br,
                    ),
                  ),
            ),
        ],
        if (ov.hasOverrides)
          KitSettingsRow(
            label: zh ? '重置 $out 灵动岛覆写' : 'Reset $out island override',
            trailing: KitSettingsButton(
              label: zh ? '重置此屏' : 'Reset Display',
              onTap: () => kitIslandMonitorOverrides.clearOutput(out),
            ),
          ),
      ],
    );
  }
}
