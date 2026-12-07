import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart'
    show KitGlassSurfaceOverride, KitTier;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

enum _MaterialTargetMode { tier, surfaceInstance }

enum _SemanticRolePreset {
  bar('Bar', '顶栏/边栏', KitTier.dock),
  dock('Dock', '程序坞', KitTier.dock),
  island('Island', '灵动岛', KitTier.popover),
  popover('Popover', '系统弹层', KitTier.popover),
  panel('Panel', '控制/通知面板', KitTier.popover),
  widget('Widget', '桌面小组件', KitTier.card),
  osd('OSD', '状态浮层 / 菜单', KitTier.menu);

  const _SemanticRolePreset(this.label, this.zhLabel, this.tier);
  final String label;
  final String zhLabel;
  final KitTier tier;
}

/// Optical Material Token Tuner tab (`Material / 材质`) in `KitModStudioPage`,
/// tuning per-[KitTier] glass optics (`kitGlassSurfaces`, `kitGlassOpacity`,
/// look shadow/corner/border) AND per-`surfaceId` opacity & 4-corner radii
/// via `shellSurfaceInstances`.
class StudioMaterialOverridesTab extends StatefulWidget {
  const StudioMaterialOverridesTab({super.key});

  @override
  State<StudioMaterialOverridesTab> createState() =>
      _StudioMaterialOverridesTabState();
}

class _StudioMaterialOverridesTabState
    extends State<StudioMaterialOverridesTab> {
  _MaterialTargetMode _mode = _MaterialTargetMode.tier;
  _SemanticRolePreset _selectedRole = _SemanticRolePreset.panel;
  String? _selectedSurfaceId;

  @override
  void initState() {
    super.initState();
    kitGlassSurfaces.addListener(_changed);
    kitGlassOpacity.addListener(_changed);
    kitStyle.addListener(_changed);
    shellSurfaceInstances.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
  }

  @override
  void dispose() {
    kitGlassSurfaces.removeListener(_changed);
    kitGlassOpacity.removeListener(_changed);
    kitStyle.removeListener(_changed);
    shellSurfaceInstances.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _saveLookChange(Map<String, Object?> changes) {
    final current = KitStyle.byId(kitStyle.chosen).look;
    if (current.base != null) {
      final saved = kitLooks.save(current.change(changes));
      if (saved != null) kitStyle.choose(saved);
    } else {
      final customId = 'custom-${current.id}';
      final existing = kitLooks.value
          .where((s) => s.id == customId)
          .firstOrNull;
      final base = existing?.look ?? current;
      final saved = kitLooks.save(
        base.change(<String, Object?>{
          ...changes,
          'id': customId,
          'label': existing?.label ?? '${current.label} (Custom)',
          'base': current.id,
        }),
      );
      if (saved != null) kitStyle.choose(saved);
    }
  }

  void _resetLookTokens() {
    final current = KitStyle.byId(kitStyle.chosen).look;
    if (current.base != null) kitStyle.choose(KitStyle.byId(current.base));
    kitGlassOpacity.value = 0.42;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '材质调节目标' : 'OPTICAL MATERIAL TARGET',
          note: zh
              ? '按 KitTier 光学层级调节全局磨砂/折射/描边/阴影，或按具体 surfaceId 调节单个 Bar / Dock / Island 实例。'
              : 'Tune KitTier optical glass tokens globally or target any specific Bar / Dock / Island surfaceId.',
          children: <Widget>[
            KitSettingsSegmentedRow<_MaterialTargetMode>(
              label: zh ? '目标类型' : 'Target Scope',
              value: _mode,
              options: <KitSegmentOption<_MaterialTargetMode>>[
                KitSegmentOption<_MaterialTargetMode>(
                  value: _MaterialTargetMode.tier,
                  label: zh ? '光学层级 (KitTier)' : 'KitTier Optical',
                ),
                KitSegmentOption<_MaterialTargetMode>(
                  value: _MaterialTargetMode.surfaceInstance,
                  label: zh ? '表面实例 (surfaceId)' : 'Per surfaceId',
                ),
              ],
              onChanged: (next) => setState(() => _mode = next),
            ),
            if (_mode == _MaterialTargetMode.tier)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      zh ? '角色 / KitTier:' : 'Role / KitTier:',
                      style: KitSettingsType.note(context),
                    ),
                    for (final role in _SemanticRolePreset.values)
                      KitSettingsChip(
                        label:
                            '${zh ? role.zhLabel : role.label} (${role.tier.name})',
                        selected: _selectedRole == role,
                        onTap: () => setState(() => _selectedRole = role),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (_mode == _MaterialTargetMode.tier)
          ..._buildTierControls(zh, _selectedRole.tier)
        else
          ..._buildSurfaceInstanceControls(zh),
      ],
    );
  }

  Widget _tierOpticSlider({
    required KitTier tier,
    required bool zh,
    required String label,
    required double? overrideValue,
    required double effectiveValue,
    required double min,
    required double max,
    required double step,
    required KitGlassSurfaceOverride Function(
      KitGlassSurfaceOverride current,
      double? value,
    )
    applyValue,
  }) => KitSettingsSlider(
    label: label,
    value: effectiveValue,
    min: min,
    max: max,
    step: step,
    text: (v) => overrideValue == null
        ? (zh ? '跟随全局' : 'Global')
        : '${(v * 100).round()}%',
    onReset: overrideValue != null
        ? () => kitGlassSurfaces.updateTier(tier, (c) => applyValue(c, null))
        : null,
    onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
      tier,
      (c) => applyValue(c, v),
      persist: false,
    ),
    onChanged: (v) =>
        kitGlassSurfaces.updateTier(tier, (c) => applyValue(c, v)),
  );

  List<Widget> _buildTierControls(bool zh, KitTier tier) {
    final ov = kitGlassSurfaces.of(tier);
    final look = KitStyle.byId(kitStyle.chosen).look;
    final hasAnyOverride =
        ov.hasOverrides ||
        (tier == KitTier.dock && kitDockGlassRefraction.value != null) ||
        look.base != null;

    final optics = <
        (
          String,
          double?,
          double,
          double,
          double,
          double,
          KitGlassSurfaceOverride Function(KitGlassSurfaceOverride, double?),
        )>[
      (zh ? '磨砂强度 (Frost)' : 'Frost Level', ov.frost, kitEffectiveGlassFrost(tier), 0.0, 1.0, 0.02, (c, v) => c.copyWith(frost: () => v)),
      (zh ? '背景模糊倍率 (Blur)' : 'Blur Multiplier', ov.blur, kitEffectiveGlassBlur(tier), 0.5, 1.5, 0.05, (c, v) => c.copyWith(blur: () => v)),
      (zh ? '折射强度 (Refraction)' : 'Edge Refraction', ov.refraction, kitEffectiveGlassRefraction(tier), 0.0, 1.5, 0.05, (c, v) => c.copyWith(refraction: () => v)),
      (zh ? '描边亮边 (Rim Highlight)' : 'Rim Highlight', ov.rim, kitEffectiveGlassRim(tier), 0.0, 1.5, 0.05, (c, v) => c.copyWith(rim: () => v)),
      (zh ? '3D 凸面强度 (Convexity)' : '3D Convex Bevel', ov.convexity, kitEffectiveGlassConvexity(tier), 0.0, 1.5, 0.05, (c, v) => c.copyWith(convexity: () => v)),
    ];

    return <Widget>[
      KitSettingsSection(
        title: zh
            ? '光学玻璃参数 (${tier.name})'
            : 'GLASS OPTICS (${tier.name.toUpperCase()})',
        onReset: hasAnyOverride
            ? () {
                kitGlassSurfaces.clearTier(tier);
                _resetLookTokens();
              }
            : null,
        resetLabel: zh ? '重置当前材质' : 'Reset Surface',
        children: <Widget>[
          for (final o in optics)
            _tierOpticSlider(
              tier: tier,
              zh: zh,
              label: o.$1,
              overrideValue: o.$2,
              effectiveValue: o.$3,
              min: o.$4,
              max: o.$5,
              step: o.$6,
              applyValue: o.$7,
            ),
          KitSettingsSlider(
            label: zh ? '底板透明度 (Opacity)' : 'Glass Opacity',
            value: kitGlassOpacity.value,
            min: 0.10,
            max: 0.90,
            step: 0.02,
            text: (v) => '${(v * 100).round()}%',
            onPreviewChanged: kitGlassOpacity.previewValue,
            onChanged: kitGlassOpacity.commitValue,
          ),
          KitSettingsSlider(
            label: zh ? '全局圆角缩放 (Corner Scale)' : 'Corner Scale',
            value: look.cornerScale.clamp(0.0, 2.5),
            min: 0.0,
            max: 2.0,
            step: 0.05,
            text: (v) => '${(v * 100).round()}%',
            onChanged: (v) => _saveLookChange(<String, Object?>{
              'corners': <String, Object?>{'scale': v},
            }),
          ),
          KitSettingsSlider(
            label: zh ? '描边宽度 (Border Width)' : 'Border Width',
            value: look.borderWidth.clamp(0.0, 6.0),
            min: 0.0,
            max: 4.0,
            step: 0.5,
            text: (v) => '${v.toStringAsFixed(1)} px',
            onChanged: (v) => _saveLookChange(<String, Object?>{
              'border': <String, Object?>{'width': v},
            }),
          ),
          KitSettingsSlider(
            label: zh ? '阴影层级 (Shadow Elevation)' : 'Shadow Elevation',
            value: look.shadow.clamp(0.0, 1.0),
            min: 0.0,
            max: 1.0,
            step: 0.05,
            text: (v) => '${(v * 100).round()}%',
            onChanged: (v) => _saveLookChange(<String, Object?>{'shadow': v}),
          ),
          KitSettingsRow(
            label: zh ? '重置当前层级与材质' : 'Reset Current Material',
            trailing: KitSettingsButton(
              label: zh ? '重置当前材质' : 'Reset Surface',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                kitGlassSurfaces.clearTier(tier);
                _resetLookTokens();
              },
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildSurfaceInstanceControls(bool zh) {
    final instances = shellSurfaceInstances.instances;
    final activeManifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final candidates = <String, ShellSurfaceInstanceConfig>{
      for (final inst in instances) inst.surfaceId: inst,
      if (activeManifest != null)
        for (final s in activeManifest.surfaces)
          if (s.role == ShellSurfaceRole.bar ||
              s.role == ShellSurfaceRole.dock ||
              s.role == ShellSurfaceRole.island)
            if (!instances.any((i) => i.surfaceId == s.id))
              s.id: ShellSurfaceInstanceConfig.fromManifestSurface(s),
    };

    if (candidates.isEmpty) {
      return <Widget>[
        KitSettingsSection(
          title: zh ? '表面实例覆盖' : 'PER-SURFACE OVERRIDES',
          children: <Widget>[
            KitSettingsRow(
              label: zh
                  ? '暂无可调节的 Bar / Dock / Island 实例'
                  : 'No Bar / Dock / Island instances active',
              trailing: const SizedBox.shrink(),
            ),
          ],
        ),
      ];
    }

    final ids = candidates.keys.toList();
    final activeId =
        (_selectedSurfaceId != null && candidates.containsKey(_selectedSurfaceId))
        ? _selectedSurfaceId!
        : ids.first;
    final current = candidates[activeId]!;
    final hasInstance = shellSurfaceInstances.byId(activeId) != null;

    void mutate(
      ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig) fn,
    ) => shellSurfaceInstances.upsert(fn(current));

    void clearMaterial() => mutate(
      (c) => c.copyWith(
        backgroundOpacity: () => null,
        radiusTopLeft: () => null,
        radiusTopRight: () => null,
        radiusBottomLeft: () => null,
        radiusBottomRight: () => null,
      ),
    );

    final uniformCorner =
        current.radiusTopLeft ??
        current.radiusTopRight ??
        current.radiusBottomLeft ??
        current.radiusBottomRight ??
        14.0;
    final corners = <(String, double?, ValueChanged<double?>)>[
      (
        zh ? '左上角圆角' : 'Top-Left Radius',
        current.radiusTopLeft,
        (v) => mutate((c) => c.copyWith(radiusTopLeft: () => v)),
      ),
      (
        zh ? '右上角圆角' : 'Top-Right Radius',
        current.radiusTopRight,
        (v) => mutate((c) => c.copyWith(radiusTopRight: () => v)),
      ),
      (
        zh ? '左下角圆角' : 'Bottom-Left Radius',
        current.radiusBottomLeft,
        (v) => mutate((c) => c.copyWith(radiusBottomLeft: () => v)),
      ),
      (
        zh ? '右下角圆角' : 'Bottom-Right Radius',
        current.radiusBottomRight,
        (v) => mutate((c) => c.copyWith(radiusBottomRight: () => v)),
      ),
    ];

    return <Widget>[
      KitSettingsSection(
        title: zh
            ? '选择 surfaceId 实例 (${ids.length})'
            : 'SURFACE INSTANCES (${ids.length})',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final id in ids)
                  KitSettingsChip(
                    label: '$id (${candidates[id]!.kind.label(chinese: zh)})',
                    selected: id == activeId,
                    onTap: () => setState(() => _selectedSurfaceId = id),
                  ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: zh
            ? '实例底板与四角圆角 ($activeId)'
            : 'SURFACE OPACITY & RADII ($activeId)',
        onReset: hasInstance ? clearMaterial : null,
        resetLabel: zh ? '重置当前材质' : 'Reset Surface',
        children: <Widget>[
          KitSettingsSlider(
            label: zh ? '底板透明度 (Opacity)' : 'Background Opacity',
            value: current.backgroundOpacity ?? 0.55,
            min: 0.0,
            max: 1.0,
            step: 0.02,
            text: (v) => current.backgroundOpacity == null
                ? (zh ? '默认' : 'Default')
                : '${(v * 100).round()}%',
            onReset: current.backgroundOpacity != null
                ? () => mutate((c) => c.copyWith(backgroundOpacity: () => null))
                : null,
            onChanged: (v) =>
                mutate((c) => c.copyWith(backgroundOpacity: () => v)),
          ),
          KitSettingsSlider(
            label: zh ? '统一四角圆角 (Corner Radius)' : 'Uniform Corner Radius',
            value: uniformCorner.clamp(0.0, 48.0),
            min: 0.0,
            max: 48.0,
            step: 2.0,
            text: (v) => current.hasCustomCorners
                ? '${v.round()} px'
                : (zh ? '默认' : 'Default'),
            onReset: current.hasCustomCorners
                ? () => mutate(
                    (c) => c.copyWith(
                      radiusTopLeft: () => null,
                      radiusTopRight: () => null,
                      radiusBottomLeft: () => null,
                      radiusBottomRight: () => null,
                    ),
                  )
                : null,
            onChanged: (v) {
              final r = v.roundToDouble();
              mutate(
                (c) => c.copyWith(
                  radiusTopLeft: () => r,
                  radiusTopRight: () => r,
                  radiusBottomLeft: () => r,
                  radiusBottomRight: () => r,
                ),
              );
            },
          ),
          for (final item in corners)
            KitSettingsSlider(
              label: item.$1,
              value: (item.$2 ?? 14.0).clamp(0.0, 48.0),
              min: 0.0,
              max: 48.0,
              step: 2.0,
              text: (v) =>
                  item.$2 == null ? (zh ? '默认' : 'Default') : '${v.round()} px',
              onReset: item.$2 != null ? () => item.$3(null) : null,
              onChanged: (v) => item.$3(v.roundToDouble()),
            ),
          KitSettingsRow(
            label: zh ? '清除此表面材质覆盖' : 'Clear Surface Overrides',
            trailing: KitSettingsButton(
              label: zh ? '重置当前材质' : 'Reset Surface',
              icon: Icons.restart_alt_rounded,
              onTap: clearMaterial,
            ),
          ),
        ],
      ),
    ];
  }
}
