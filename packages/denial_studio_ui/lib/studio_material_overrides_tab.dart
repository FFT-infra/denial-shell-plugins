import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart'
    show KitGlassSurfaceOverride, KitTier;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'studio_material_targets.dart';

enum _MaterialTargetMode { surfaceInstance, tier }

/// Optical Material Token Tuner tab (`Material / 材质`) in `KitModStudioPage`,
/// splitting Bar / Dock / Island / Panel / Card per-`surfaceId` overrides
/// independently on top of global [KitTier] fallbacks.
class StudioMaterialOverridesTab extends StatefulWidget {
  const StudioMaterialOverridesTab({super.key});

  @override
  State<StudioMaterialOverridesTab> createState() =>
      _StudioMaterialOverridesTabState();
}

class _StudioMaterialOverridesTabState
    extends State<StudioMaterialOverridesTab> {
  _MaterialTargetMode _mode = _MaterialTargetMode.surfaceInstance;
  StudioMaterialCategory _selectedCategory = StudioMaterialCategory.bar;
  String? _selectedSurfaceId;
  KitTier _selectedTier = KitTier.popover;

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
              ? '按具体 surfaceId 独立调节 Bar / Dock / Island / Panel / Card，或在 KitTier 调节全局回退默认值。'
              : 'Tune individual surfaceId optics across Bar, Dock, Island, Panel, and Card, or edit KitTier fallbacks.',
          children: <Widget>[
            KitSettingsSegmentedRow<_MaterialTargetMode>(
              label: zh ? '目标类型' : 'Target Scope',
              value: _mode,
              options: <KitSegmentOption<_MaterialTargetMode>>[
                KitSegmentOption<_MaterialTargetMode>(
                  value: _MaterialTargetMode.surfaceInstance,
                  label: zh ? '表面实例 (surfaceId)' : 'Per surfaceId',
                ),
                KitSegmentOption<_MaterialTargetMode>(
                  value: _MaterialTargetMode.tier,
                  label: zh ? '全局层级 (KitTier)' : 'KitTier Global',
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
                      zh ? 'KitTier 层级:' : 'KitTier:',
                      style: KitSettingsType.note(context),
                    ),
                    for (final tier in const <KitTier>[
                      KitTier.dock,
                      KitTier.popover,
                      KitTier.card,
                      KitTier.menu,
                    ])
                      KitSettingsChip(
                        label: '${_tierLabel(tier, zh)} (${tier.name})',
                        selected: _selectedTier == tier,
                        onTap: () => setState(() => _selectedTier = tier),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (_mode == _MaterialTargetMode.surfaceInstance)
          ..._buildPerSurfaceControls(zh)
        else
          ..._buildTierControls(zh, _selectedTier),
      ],
    );
  }

  String _tierLabel(KitTier tier, bool zh) => switch (tier) {
    KitTier.dock => zh ? '顶栏与程序坞' : 'Bar & Dock',
    KitTier.popover => zh ? '面板与灵动岛' : 'Panels & Island',
    KitTier.card => zh ? '桌面卡片' : 'Cards',
    KitTier.menu => zh ? '菜单与状态浮层' : 'Menus & OSD',
  };

  Widget _opticSlider({
    required bool zh,
    required String label,
    required double? overrideValue,
    required double effectiveValue,
    required double min,
    required double max,
    required double step,
    required String unsetText,
    required VoidCallback? onReset,
    required ValueChanged<double> onPreviewChanged,
    required ValueChanged<double> onChanged,
  }) => KitSettingsSlider(
    label: label,
    value: effectiveValue,
    min: min,
    max: max,
    step: step,
    text: (v) => overrideValue == null ? unsetText : '${(v * 100).round()}%',
    onReset: overrideValue != null ? onReset : null,
    onPreviewChanged: onPreviewChanged,
    onChanged: onChanged,
  );

  List<Widget> _buildTierControls(bool zh, KitTier tier) {
    final ov = kitGlassSurfaces.of(tier);
    final look = KitStyle.byId(kitStyle.chosen).look;
    final hasAnyOverride =
        ov.hasOverrides ||
        (tier == KitTier.dock && kitDockGlassRefraction.value != null) ||
        look.base != null;

    final optics = _opticSpecs(
      zh: zh,
      ov: ov,
      frost: kitEffectiveGlassFrost(tier),
      blur: kitEffectiveGlassBlur(tier),
      refraction: kitEffectiveGlassRefraction(tier),
      rim: kitEffectiveGlassRim(tier),
      convexity: kitEffectiveGlassConvexity(tier),
    );

    return <Widget>[
      KitSettingsSection(
        title: zh
            ? '全局层级光学参数 (${tier.name})'
            : 'KITTIER GLOBAL OPTICS (${tier.name.toUpperCase()})',
        onReset: hasAnyOverride
            ? () {
                kitGlassSurfaces.clearTier(tier);
                _resetLookTokens();
              }
            : null,
        resetLabel: zh ? '重置当前层级' : 'Reset Tier',
        children: <Widget>[
          for (final o in optics)
            _opticSlider(
              zh: zh,
              label: o.$1,
              overrideValue: o.$2,
              effectiveValue: o.$3,
              min: o.$4,
              max: o.$5,
              step: o.$6,
              unsetText: zh ? '跟随全局' : 'Global',
              onReset: () => kitGlassSurfaces.updateTier(tier, (c) => o.$7(c, null)),
              onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
                tier,
                (c) => o.$7(c, v),
                persist: false,
              ),
              onChanged: (v) => kitGlassSurfaces.updateTier(tier, (c) => o.$7(c, v)),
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
        ],
      ),
    ];
  }

  List<Widget> _buildPerSurfaceControls(bool zh) {
    final activeManifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final desktopIds = extractDesktopWidgetIdsFromStore(kitStore.read());
    final allTargets = collectStudioMaterialTargets(
      manifest: activeManifest,
      instances: shellSurfaceInstances.instances,
      desktopWidgetIds: desktopIds,
      overriddenSurfaceIds: kitGlassSurfaces.overriddenSurfaceIds,
    );

    final byCategory = <StudioMaterialCategory, List<StudioMaterialSurfaceTarget>>{
      for (final cat in StudioMaterialCategory.values)
        cat: allTargets.where((t) => t.category == cat).toList(growable: false),
    };
    final activeCategory =
        byCategory[_selectedCategory]!.isNotEmpty
            ? _selectedCategory
            : StudioMaterialCategory.values.firstWhere(
                (c) => byCategory[c]!.isNotEmpty,
                orElse: () => StudioMaterialCategory.bar,
              );
    final categoryTargets = byCategory[activeCategory]!;

    if (categoryTargets.isEmpty) {
      return <Widget>[
        _buildCategoryPicker(zh, byCategory, activeCategory),
        KitSettingsSection(
          title: zh ? '暂无表面实例' : 'PER-SURFACE OVERRIDES',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '当前类别下暂无可调节表面' : 'No surfaces active in this category',
              trailing: const SizedBox.shrink(),
            ),
          ],
        ),
      ];
    }

    final activeTarget = categoryTargets
        .where((t) => t.surfaceId == _selectedSurfaceId)
        .firstOrNull ??
        categoryTargets.first;
    final activeId = activeTarget.surfaceId;
    final tier = activeTarget.category.fallbackTier;
    final rawOptics = kitGlassSurfaces.rawOfSurface(activeId);

    final optics = _opticSpecs(
      zh: zh,
      ov: rawOptics,
      frost: kitEffectiveGlassFrost(tier, surfaceId: activeId),
      blur: kitEffectiveGlassBlur(tier, surfaceId: activeId),
      refraction: kitEffectiveGlassRefraction(tier, surfaceId: activeId),
      rim: kitEffectiveGlassRim(tier, surfaceId: activeId),
      convexity: kitEffectiveGlassConvexity(tier, surfaceId: activeId),
    );

    final cfg = activeTarget.instanceConfig;
    final hasAnyReset =
        rawOptics.hasOverrides ||
        (cfg != null &&
            (cfg.material != ShellSurfaceMaterial.inherit ||
                cfg.backgroundOpacity != null ||
                cfg.hasCustomCorners));

    void clearAllForSurface() {
      kitGlassSurfaces.clearSurface(activeId);
      if (cfg != null) {
        shellSurfaceInstances.upsert(
          cfg.copyWith(
            material: () => ShellSurfaceMaterial.inherit,
            backgroundOpacity: () => null,
            radiusTopLeft: () => null,
            radiusTopRight: () => null,
            radiusBottomLeft: () => null,
            radiusBottomRight: () => null,
          ),
        );
      }
    }

    return <Widget>[
      _buildCategoryPicker(zh, byCategory, activeCategory),
      KitSettingsSection(
        title: zh
            ? '选择表面 (${activeCategory.label(chinese: true)} / ${categoryTargets.length})'
            : 'SURFACE TARGETS (${activeCategory.labelEn} / ${categoryTargets.length})',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final t in categoryTargets)
                  KitSettingsChip(
                    label: kitGlassSurfaces.rawOfSurface(t.surfaceId).hasOverrides
                        ? '${t.label} *'
                        : t.label,
                    selected: t.surfaceId == activeId,
                    onTap: () => setState(() => _selectedSurfaceId = t.surfaceId),
                  ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: zh
            ? '表面独立光学玻璃 ($activeId)'
            : 'SURFACE OPTICAL OVERRIDES ($activeId)',
        note: zh
            ? '回退层级: ${tier.name} (仅作用于 $activeId，不影响其他表面)'
            : 'Fallback tier: ${tier.name} (scoped strictly to $activeId)',
        onReset: hasAnyReset ? clearAllForSurface : null,
        resetLabel: zh ? '重置此表面' : 'Reset Surface',
        children: <Widget>[
          for (final o in optics)
            _opticSlider(
              zh: zh,
              label: o.$1,
              overrideValue: o.$2,
              effectiveValue: o.$3,
              min: o.$4,
              max: o.$5,
              step: o.$6,
              unsetText: zh ? '跟随层级' : 'Follow Tier',
              onReset: () => kitGlassSurfaces.updateSurface(
                activeId,
                (c) => o.$7(c, null),
              ),
              onPreviewChanged: (v) => kitGlassSurfaces.updateSurface(
                activeId,
                (c) => o.$7(c, v),
                persist: false,
              ),
              onChanged: (v) => kitGlassSurfaces.updateSurface(
                activeId,
                (c) => o.$7(c, v),
              ),
            ),
          KitSettingsRow(
            label: zh ? '恢复此表面默认光学与外观' : 'Reset Surface Material & Geometry',
            trailing: KitSettingsButton(
              label: zh ? '重置此表面' : 'Reset Surface',
              icon: Icons.restart_alt_rounded,
              onTap: clearAllForSurface,
            ),
          ),
        ],
      ),
      if (cfg != null) ..._buildInstanceChromeSection(zh, cfg),
    ];
  }

  Widget _buildCategoryPicker(
    bool zh,
    Map<StudioMaterialCategory, List<StudioMaterialSurfaceTarget>> byCategory,
    StudioMaterialCategory activeCategory,
  ) => KitSettingsSection(
    title: zh ? '按表面类型筛选' : 'SURFACE CATEGORY',
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final cat in StudioMaterialCategory.values)
              KitSettingsChip(
                label:
                    '${cat.label(chinese: zh)} (${byCategory[cat]?.length ?? 0})',
                selected: cat == activeCategory,
                onTap: () => setState(() {
                  _selectedCategory = cat;
                  final first = byCategory[cat]?.firstOrNull;
                  if (first != null) _selectedSurfaceId = first.surfaceId;
                }),
              ),
          ],
        ),
      ),
    ],
  );

  List<Widget> _buildInstanceChromeSection(
    bool zh,
    ShellSurfaceInstanceConfig current,
  ) {
    void mutate(
      ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig) fn,
    ) => shellSurfaceInstances.upsert(fn(current));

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
            ? '材质模式、透明度与四角圆角 (${current.surfaceId})'
            : 'MATERIAL MODE, OPACITY & RADII (${current.surfaceId})',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  zh ? '材质类型:' : 'Material:',
                  style: KitSettingsType.note(context),
                ),
                for (final mat in ShellSurfaceMaterial.values)
                  KitSettingsChip(
                    label: mat.name,
                    selected: current.material == mat,
                    onTap: () => mutate((c) => c.copyWith(material: () => mat)),
                  ),
              ],
            ),
          ),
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
        ],
      ),
    ];
  }

  List<
    (
      String,
      double?,
      double,
      double,
      double,
      double,
      KitGlassSurfaceOverride Function(KitGlassSurfaceOverride, double?),
    )
  >
  _opticSpecs({
    required bool zh,
    required KitGlassSurfaceOverride ov,
    required double frost,
    required double blur,
    required double refraction,
    required double rim,
    required double convexity,
  }) => <
    (
      String,
      double?,
      double,
      double,
      double,
      double,
      KitGlassSurfaceOverride Function(KitGlassSurfaceOverride, double?),
    )
  >[
    (
      zh ? '磨砂强度 (Frost)' : 'Frost Level',
      ov.frost,
      frost,
      0.0,
      1.0,
      0.02,
      (c, v) => c.copyWith(frost: () => v),
    ),
    (
      zh ? '背景模糊倍率 (Blur)' : 'Blur Multiplier',
      ov.blur,
      blur,
      0.5,
      1.5,
      0.05,
      (c, v) => c.copyWith(blur: () => v),
    ),
    (
      zh ? '折射强度 (Refraction)' : 'Edge Refraction',
      ov.refraction,
      refraction,
      0.0,
      1.5,
      0.05,
      (c, v) => c.copyWith(refraction: () => v),
    ),
    (
      zh ? '描边亮边 (Rim Highlight)' : 'Rim Highlight',
      ov.rim,
      rim,
      0.0,
      1.5,
      0.05,
      (c, v) => c.copyWith(rim: () => v),
    ),
    (
      zh ? '3D 凸面强度 (Convexity)' : '3D Convex Bevel',
      ov.convexity,
      convexity,
      0.0,
      1.5,
      0.05,
      (c, v) => c.copyWith(convexity: () => v),
    ),
  ];
}
