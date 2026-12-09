import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import '../surface/shell_toast_host.dart';
import 'bar_settings_panel.dart'
    show ShellLiquidGlassPreviewCard, ShellLookCardTile;
import 'look_page.dart';
import 'shell_appearance_motion_tab.dart';
import 'shell_appearance_templates_tab.dart';
import 'shell_appearance_wallpaper_tab.dart';

/// Canonical Hub 2 (`shell.appearance` — "Appearance & Theme" / "外观与主题"):
/// - Tab 1 (`wallpaper`): Wallpaper picker + 26-role CAM16/HCT inspector + Dark/Light + Accent + Font
/// - Tab 2 (`material`): ONE unified source merging former `bar.appearance` + `bar.look`
/// - Tab 3 (`motion`): Global shell scale, motion speed, spring tuning, corner radius & screen corners
/// - Tab 4 (`templates`): 13-app theme templates, Copy vs Symlink, gsettings, custom templates, backup rollback
class ShellAppearanceHubPage extends ConsumerStatefulWidget {
  const ShellAppearanceHubPage({super.key});

  @override
  ConsumerState<ShellAppearanceHubPage> createState() =>
      _ShellAppearanceHubPageState();
}

class _ShellAppearanceHubPageState
    extends ConsumerState<ShellAppearanceHubPage> {
  static const List<String> _validTabs = <String>[
    'wallpaper',
    'material',
    'motion',
    'templates',
  ];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  bool _glassTuningExpanded = false;
  bool _glassSurfaceTuningExpanded = false;
  bool _lookEditorExpanded = false;
  KitTier _selectedGlassTier = KitTier.menu;

  static String _initialTab() {
    final active = kitSettingsActiveTab('appearance');
    return active != null && _validTabs.contains(active) ? active : 'material';
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'appearance' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitStyle.addListener(_changed);
    kitLooks.addListener(_changed);
    kitShellScale.addListener(_changed);
    kitSurfaceMode.addListener(_changed);
    kitSaturate.addListener(_changed);
    kitGlassFrost.addListener(_changed);
    kitGlassFollowSystem.addListener(_changed);
    kitGlassRefraction.addListener(_changed);
    kitGlassRim.addListener(_changed);
    kitGlassBlur.addListener(_changed);
    kitGlassSurfaces.addListener(_changed);
    kitGlassTint.addListener(_changed);
    kitGlassBatterySaver.addListener(_changed);
    kitSpeed.addListener(_changed);
    kitPanelStyle.addListener(_changed);
    kitWidgetStyle.addListener(_changed);
    kitUseBuiltinOmniLauncher.addListener(_changed);
    kitOmniLauncherSkin.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitStyle.removeListener(_changed);
    kitLooks.removeListener(_changed);
    kitShellScale.removeListener(_changed);
    kitSurfaceMode.removeListener(_changed);
    kitSaturate.removeListener(_changed);
    kitGlassFrost.removeListener(_changed);
    kitGlassFollowSystem.removeListener(_changed);
    kitGlassRefraction.removeListener(_changed);
    kitGlassRim.removeListener(_changed);
    kitGlassBlur.removeListener(_changed);
    kitGlassSurfaces.removeListener(_changed);
    kitGlassTint.removeListener(_changed);
    kitGlassBatterySaver.removeListener(_changed);
    kitSpeed.removeListener(_changed);
    kitPanelStyle.removeListener(_changed);
    kitWidgetStyle.removeListener(_changed);
    kitUseBuiltinOmniLauncher.removeListener(_changed);
    kitOmniLauncherSkin.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final activeSkin = kitSettingsVisualStyle.value;
    final dark = context.shellTheme.brightness == Brightness.dark;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final onAccent = KitStyle.of(context).onAccent(context.shellTheme);

    if (_lookEditorExpanded) {
      return _buildMaterialTab(context);
    }

    return KitSettingsScrollView(
      children: <Widget>[
        // Visual Settings Window Skin Preview Switcher (Self-Explanatory!)
        KitSettingsSection(
          title: zh ? '设置窗口视觉风格（所见即所得切换）' : 'Settings Window Appearance',
          note: zh
              ? '点选任意风格卡片立即重绘设置窗口自身外观，支持 Ctrl+Z 随时撤回，并随单文件配置档导出。'
              : 'Click any card to re-skin the Settings window live (Ctrl+Z undoable and exported in profiles).',
          children: <Widget>[
            Padding(
              padding: EdgeInsets.all(p.cardPadding),
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < KitSettingsVisualStyle.values.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: _buildSettingsSkinCard(
                        context,
                        skin: KitSettingsVisualStyle.values[i],
                        selected: activeSkin == KitSettingsVisualStyle.values[i],
                        zh: zh,
                        dark: dark,
                        accent: accent,
                        onAccent: onAccent,
                        hostPalette: p,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const KitSchemaSectionView(sectionId: 'appearance'),
        KitProgressiveDrawer(
          title: zh ? '壁纸选择与 HCT 动态取色' : 'Wallpaper & HCT Dynamic Color',
          subtitle: zh
              ? '挑选桌面壁纸并查看实时提取的 CAM16 / HCT 配色方案'
              : 'Pick desktop wallpapers and inspect live extracted HCT palettes',
          icon: Icons.wallpaper_rounded,
          initiallyExpanded: _tab == 'wallpaper',
          children: const <Widget>[ShellAppearanceWallpaperTab()],
        ),
        KitProgressiveDrawer(
          title: zh ? '桌面主题预设与玻璃光学微调' : 'Look Presets & Fine Optical Tuning',
          subtitle: zh
              ? '切换底层视觉主题、独立调节单表面玻璃参数或打开高级外观编辑器'
              : 'Pick underlying desktop looks, tune per-tier glass, or open look editor',
          icon: Icons.blur_on_rounded,
          children: <Widget>[_buildMaterialTab(context)],
        ),
        KitProgressiveDrawer(
          title: zh ? '动效弹簧与屏幕圆角细节' : 'Motion Springs & Corner Geometry',
          subtitle: zh
              ? '微调全局动画曲线、弹簧刚度与界面缩放细节'
              : 'Fine-tune animation curves, spring feel, and shell scale',
          icon: Icons.animation_rounded,
          initiallyExpanded: _tab == 'motion',
          children: <Widget>[
            ShellAppearanceMotionTab(
              onOpenLookEditor: () =>
                  setState(() => _lookEditorExpanded = true),
            ),
          ],
        ),
        KitProgressiveDrawer(
          title: zh ? '外部应用联动换肤（GTK / Kitty / VSCode）' : 'External App Theme Sync',
          subtitle: zh
              ? '同步配色模板到终端、GTK、编辑器与合成器配置文件'
              : 'Deploy active palette templates to terminals, GTK, and editors',
          icon: Icons.palette_outlined,
          initiallyExpanded: _tab == 'templates',
          children: const <Widget>[ShellAppearanceTemplatesTab()],
        ),
      ],
    );
  }

  Widget _buildSettingsSkinCard(
    BuildContext context, {
    required KitSettingsVisualStyle skin,
    required bool selected,
    required bool zh,
    required bool dark,
    required Color accent,
    required Color onAccent,
    required KitSettingsThemePalette hostPalette,
  }) {
    final preview = KitSettingsThemePalette.resolve(
      style: skin,
      density: kitSettingsDensity.value,
      dark: dark,
      accent: accent,
      onAccent: onAccent,
    );
    final subtitle = switch (skin) {
      KitSettingsVisualStyle.tahoeGlass => zh ? '双层液态磨砂' : 'Two-layer glass',
      KitSettingsVisualStyle.linearCraft => zh ? '4级明度 1px细线' : 'Matte hairlines',
      KitSettingsVisualStyle.raycastDark => zh ? '深黑高对比键帽' : 'Obsidian command',
    };
    return Pressable(
      onTap: () => kitSettingSchema.setValueWithUndo(
        'appearance.settings_style',
        skin.key,
        showBanner: true,
      ),
      wash: true,
      shape: BorderRadius.circular(hostPalette.cardRadius),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected
              ? hostPalette.accent.withValues(alpha: 0.12)
              : hostPalette.cardElevatedBg,
          borderRadius: BorderRadius.circular(hostPalette.cardRadius),
          border: Border.all(
            color: selected ? hostPalette.accent : hostPalette.hairline,
            width: selected ? 1.4 : 0.8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Miniature live schematic of the Settings window in this skin
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: preview.canvasBg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: preview.hairlineStrong, width: 0.75),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: <Widget>[
                  Container(
                    width: 32,
                    color: preview.sidebarBg,
                    padding: const EdgeInsets.all(5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: preview.accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: preview.textTertiary.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: preview.textTertiary.withValues(alpha: 0.30),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 0.75, color: preview.hairline),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: preview.cardBg,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: preview.hairline,
                                width: 0.7,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: preview.cardElevatedBg,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: preview.hairline,
                                width: 0.7,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text(
              skin.displayLabel(chinese: zh),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.caption(
                context,
                color: selected
                    ? hostPalette.accent
                    : hostPalette.textPrimary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.note(
                context,
                color: hostPalette.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMaterialTab(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final activeStyle = KitStyle.of(context);
    final currentPreset = ShellPreset.byId(kitPreset.value);
    final looks = <KitStyle>[...KitStyle.allBuiltins, ...KitStyle.user];
    final sysOff = theme.transparencyMode == ShellTransparencyMode.off;
    final manifestOv = kitStyle.manifestOverride;

    if (_lookEditorExpanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
            child: Row(
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '返回材质总览' : 'Back to Material Overview',
                  icon: Icons.arrow_back_rounded,
                  onTap: () => setState(() => _lookEditorExpanded = false),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    zh
                        ? '外观高级编辑器（预览仅作用于草稿，离开不清除 JS 壳包覆写）'
                        : 'Advanced Look Editor (preview is isolated from JS manifest overrides)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.note(context),
                  ),
                ),
              ],
            ),
          ),
          const Expanded(child: LookPage()),
        ],
      );
    }

    return KitSettingsScrollView(
      children: <Widget>[
        if (manifestOv != null)
          KitSettingsBanner(
            accentTone: true,
            icon: Icons.layers_outlined,
            message: zh
                ? '当前风格包已接管全局视觉外观（${manifestOv.label}），切换页面或预览草稿不会影响它的显示。'
                : 'Active style pack supplies its own appearance (${manifestOv.label}). Closing or previewing edits will not overwrite it.',
          ),
        KitSettingsSection(
          title: zh ? '视觉外观' : 'Visual Look',
          resetLabel: zh ? '打开高级外观编辑器…' : 'Advanced Look Editor…',
          onReset: () => setState(() => _lookEditorExpanded = true),
          note: context.tr(
            'A look changes colors, glass, corners, typography, and motion while keeping your layout intact. Current preset uses “{}”.',
            kitTr(context, KitStyle.byId(currentPreset.look).label),
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (final style in looks)
                    ShellLookCardTile(
                      look: style,
                      label: style.custom
                          ? style.label
                          : kitTr(context, style.label),
                      selected: style.id == activeStyle.id,
                      onTap: () => kitStyle.choose(style),
                    ),
                ],
              ),
            ),
          ],
        ),
        KitSettingsAnchor(
          anchorId: 'appearance.material',
          child: KitSettingsSection(
            title: zh ? '表面材质与液态玻璃光学' : 'Surface Material & Liquid Glass',
          children: <Widget>[
            KitSettingsSegmentedRow<KitSurfaceMode>(
              label: context.tr('Surface material'),
              note: sysOff
                  ? context.tr(
                      'Denial system transparency is off, so all surfaces stay solid.',
                    )
                  : context.tr(
                      'Follow System mirrors Denial; Liquid Glass reads Denial refraction, thickness & quality live. Turning off Denial transparency always falls back to Solid.',
                    ),
              enabled: !sysOff,
              value: activeStyle.surfaceMode,
              onReset: kitSurfaceMode.value != null
                  ? () => kitSurfaceMode.value = null
                  : null,
              options: <KitSegmentOption<KitSurfaceMode>>[
                KitSegmentOption<KitSurfaceMode>(
                  value: KitSurfaceMode.system,
                  label: context.tr('Follow system'),
                ),
                KitSegmentOption<KitSurfaceMode>(
                  value: KitSurfaceMode.liquidGlass,
                  label: context.tr('Liquid Glass'),
                ),
                KitSegmentOption<KitSurfaceMode>(
                  value: KitSurfaceMode.glass,
                  label: context.tr('Glass'),
                ),
                KitSegmentOption<KitSurfaceMode>(
                  value: KitSurfaceMode.blur,
                  label: context.tr('Blur'),
                ),
                KitSegmentOption<KitSurfaceMode>(
                  value: KitSurfaceMode.solid,
                  label: context.tr('Solid'),
                ),
              ],
              onChanged: (mode) => kitSurfaceMode.value = mode,
            ),
            if (!sysOff &&
                activeStyle.surfaceMode ==
                    KitSurfaceMode.liquidGlass) ...<Widget>[
              ShellLiquidGlassPreviewCard(
                frost: kitGlassFrost.value,
                useSystemGlass: activeStyle.usesSystemGlass,
              ),
              if (activeStyle.archetype == KitShellArchetype.denial)
                KitSettingsRow(
                  label: context.tr('Liquid Glass'),
                  note: context.tr(
                    'Denial look follows Denial system glass settings directly.',
                  ),
                  trailing: Text(
                    context.tr('Follow system'),
                    style: KitSettingsType.note(context),
                  ),
                )
              else ...<Widget>[
                KitSettingsSlider(
                  label: context.tr('Liquid Glass'),
                  value: kitGlassFrost.value,
                  min: 0.0,
                  max: 1.0,
                  step: 0.0,
                  minLabel: context.tr('Clear glass'),
                  maxLabel: context.tr('Tinted'),
                  enabled: !kitGlassFollowSystem.value,
                  text: (v) {
                    final pct = (v * 100).round();
                    if (pct <= 2) return '${context.tr('Clear glass')} (0%)';
                    if (pct >= 98) return '${context.tr('Tinted')} (100%)';
                    return '$pct%';
                  },
                  resetLabel: context.tr('Reset'),
                  onReset:
                      !kitGlassFollowSystem.value &&
                          (kitGlassFrost.value -
                                      KitGlassFrostNotifier.defaultValue)
                                  .abs() >
                              0.01
                      ? () => kitGlassFrost.value =
                          KitGlassFrostNotifier.defaultValue
                      : null,
                  onPreviewChanged: kitGlassFrost.previewValue,
                  onChanged: kitGlassFrost.commitValue,
                ),
                KitSettingsToggle(
                  label: context.tr('Follow system glass'),
                  note: context.tr(
                    'Only affects plugin panels. Turn on to match Denial system glass settings.',
                  ),
                  value: kitGlassFollowSystem.value,
                  onReset: kitGlassFollowSystem.value
                      ? () => kitGlassFollowSystem.value = false
                      : null,
                  onChanged: (v) => kitGlassFollowSystem.value = v,
                ),
                if (!kitGlassFollowSystem.value) ...<Widget>[
                  KitSettingsAdvancedSection(
                    title: zh ? '高级玻璃光学微调' : 'Advanced Glass Optics',
                    subtitle: zh
                        ? '独立微调边缘折射、高光描边、模糊强度与分表面材质'
                        : 'Fine-tune edge refraction, rim highlight, blur strength, and per-surface glass',
                    initiallyExpanded:
                        _glassTuningExpanded || _glassSurfaceTuningExpanded,
                    bottomGap: 8,
                    children: <Widget>[
                      KitSettingsActionRow(
                        icon: Icons.tune,
                        label: context.tr('Fine-tune glass optics'),
                        note: context.tr(
                          'Adjust edge refraction, specular rim highlights, and backdrop blur independently.',
                        ),
                        trailingText:
                            (kitGlassRefraction.value - 1.0).abs() > 0.01 ||
                                (kitGlassRim.value - 1.0).abs() > 0.01 ||
                                (kitGlassBlur.value - 1.0).abs() > 0.01
                            ? context.tr('Customized')
                            : context.tr('Default'),
                        onTap: () => setState(
                          () => _glassTuningExpanded = !_glassTuningExpanded,
                        ),
                      ),
                      if (_glassTuningExpanded) ...<Widget>[
                        KitSettingsSlider(
                          label: context.tr('Edge refraction'),
                          value: kitGlassRefraction.value,
                          min: 0.0,
                          max: 1.5,
                          step: 0.0,
                          text: (v) => '${(v * 100).round()}%',
                          resetLabel: context.tr('Reset'),
                          onReset: (kitGlassRefraction.value - 1.0).abs() > 0.01
                              ? () => kitGlassRefraction.value = 1.0
                              : null,
                          onPreviewChanged: kitGlassRefraction.previewValue,
                          onChanged: kitGlassRefraction.commitValue,
                        ),
                        KitSettingsSlider(
                          label: context.tr('Rim highlight'),
                          value: kitGlassRim.value,
                          min: 0.0,
                          max: 1.5,
                          step: 0.0,
                          text: (v) => '${(v * 100).round()}%',
                          resetLabel: context.tr('Reset'),
                          onReset: (kitGlassRim.value - 1.0).abs() > 0.01
                              ? () => kitGlassRim.value = 1.0
                              : null,
                          onPreviewChanged: kitGlassRim.previewValue,
                          onChanged: kitGlassRim.commitValue,
                        ),
                        KitSettingsSlider(
                          label: context.tr('Blur strength'),
                          value: kitGlassBlur.value,
                          min: 0.5,
                          max: 1.5,
                          step: 0.0,
                          text: (v) => '${(v * 100).round()}%',
                          resetLabel: context.tr('Reset'),
                          onReset: (kitGlassBlur.value - 1.0).abs() > 0.01
                              ? () => kitGlassBlur.value = 1.0
                              : null,
                          onPreviewChanged: kitGlassBlur.previewValue,
                          onChanged: kitGlassBlur.commitValue,
                        ),
                      ],
                      KitSettingsActionRow(
                        icon: Icons.layers_outlined,
                        label: context.tr('Per-surface glass'),
                        note: context.tr(
                          'Tune Dock, menus, popovers, and cards independently like macOS.',
                        ),
                        trailingText: kitGlassSurfaces.hasAnyOverrides
                            ? context.tr('Customized')
                            : context.tr('Default'),
                        onTap: () => setState(
                          () => _glassSurfaceTuningExpanded =
                              !_glassSurfaceTuningExpanded,
                        ),
                      ),
                      if (_glassSurfaceTuningExpanded)
                        _buildPerSurfaceGlass(context),
                    ],
                  ),
                ],
              ],
              KitSettingsToggle(
                label: context.tr('Accent-tinted glass'),
                note: context.tr(
                  'Neutral clear glass matches macOS 26/27; enable to wash glass panels with the active accent colour.',
                ),
                value: kitGlassTint.value,
                onReset: kitGlassTint.value
                    ? () => kitGlassTint.value = false
                    : null,
                onChanged: (v) => kitGlassTint.value = v,
              ),
            ],
            if (!sysOff &&
                (kitSurfaceMode.value ??
                        activeStyle.look.effectiveSurfaceMode) ==
                    KitSurfaceMode.liquidGlass)
              KitSettingsToggle(
                label: context.tr('Low-battery glass saver'),
                note: context.tr(
                  'Automatically switches Liquid Glass to lighter grouped blur at or below 25% battery while discharging.',
                ),
                value: kitGlassBatterySaver.value,
                onReset: kitGlassBatterySaver.value
                    ? () => kitGlassBatterySaver.value = false
                    : null,
                onChanged: (v) => kitGlassBatterySaver.value = v,
              ),
            KitSettingsToggle(
              label: context.tr('Backdrop saturation'),
              note: context.tr(
                'Boosts wallpaper colours behind frosted glass surfaces.',
              ),
              enabled: !sysOff,
              value: kitSaturate.value,
              onReset: !kitSaturate.value
                  ? () => kitSaturate.value = true
                  : null,
              onChanged: (v) => kitSaturate.value = v,
            ),
            KitSettingsSegmentedRow<KitPanelStyle>(
              label: context.tr('Control Center style'),
              note: context.tr(
                'Floating draws independent glass modules like macOS 26; Framed, Anchored and Attached match classic desktop shells.',
              ),
              value: activeStyle.panelStyle,
              onReset: kitPanelStyle.value != null
                  ? () => kitPanelStyle.value = null
                  : null,
              options: <KitSegmentOption<KitPanelStyle>>[
                KitSegmentOption<KitPanelStyle>(
                  value: KitPanelStyle.floating,
                  label: context.tr('Floating'),
                ),
                KitSegmentOption<KitPanelStyle>(
                  value: KitPanelStyle.framed,
                  label: context.tr('Framed'),
                ),
                KitSegmentOption<KitPanelStyle>(
                  value: KitPanelStyle.anchored,
                  label: context.tr('Anchored'),
                ),
                KitSegmentOption<KitPanelStyle>(
                  value: KitPanelStyle.attached,
                  label: context.tr('Attached'),
                ),
              ],
              onChanged: (p) => kitPanelStyle.value = p,
            ),
            KitSettingsSegmentedRow<KitWidgetStyle?>(
              label: context.tr('Widget cards'),
              note: context.tr(
                'Auto follows the active look (e.g. Color cards for macOS, Glass for Denial).',
              ),
              value: kitWidgetStyle.value,
              onReset: kitWidgetStyle.value != null
                  ? () => kitWidgetStyle.value = null
                  : null,
              options: <KitSegmentOption<KitWidgetStyle?>>[
                KitSegmentOption<KitWidgetStyle?>(
                  value: null,
                  label: context.tr('Follow look'),
                ),
                KitSegmentOption<KitWidgetStyle?>(
                  value: KitWidgetStyle.glass,
                  label: context.tr('Glass'),
                ),
                KitSegmentOption<KitWidgetStyle?>(
                  value: KitWidgetStyle.color,
                  label: context.tr('Color'),
                ),
              ],
              onChanged: (w) => kitWidgetStyle.value = w,
            ),
          ],
        ),
        ),
        KitSettingsAnchor(
          anchorId: 'appearance.omni',
          child: KitSettingsSection(
            title: zh ? '内置全能启动器' : 'Built-in Omni Launcher',
            note: zh
                ? '使用桌面内置启动器执行应用启动、文件搜索、剪贴板历史与数学单位换算，关闭后将回退到外部启动器。'
                : 'Use the built-in launcher for apps, files, clipboard history, and math/unit conversion; disable to fall back to the external launcher.',
            children: <Widget>[
              KitSettingsToggle(
                label: zh ? '启用内置全能启动器' : 'Use Built-in Omni Launcher',
                note: zh
                    ? '全局搜索与桌面触发快捷键优先打开内置启动器。'
                    : 'Global search and desktop triggers open the built-in launcher first.',
                value: kitUseBuiltinOmniLauncher.value,
                onReset: !kitUseBuiltinOmniLauncher.value
                    ? () => kitUseBuiltinOmniLauncher.value = true
                    : null,
                onChanged: (v) => kitUseBuiltinOmniLauncher.value = v,
              ),
              KitSettingsSegmentedRow<String>(
                label: zh ? '启动器皮肤' : 'Launcher skin',
                note: zh
                    ? 'Auto 会根据当前桌面预设自动匹配 Spotlight、Bento 或 Grid 布局。'
                    : 'Auto picks Spotlight, Bento, or Grid layout based on your active shell preset.',
                enabled: kitUseBuiltinOmniLauncher.value,
                value: kitOmniLauncherSkin.value,
                onReset: kitOmniLauncherSkin.value != 'auto'
                    ? () => kitOmniLauncherSkin.value = 'auto'
                    : null,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: 'auto',
                    label: zh ? '自动' : 'Auto',
                  ),
                  const KitSegmentOption<String>(
                    value: 'spotlight',
                    label: 'Spotlight',
                  ),
                  const KitSegmentOption<String>(
                    value: 'bento',
                    label: 'Bento',
                  ),
                  const KitSegmentOption<String>(
                    value: 'grid',
                    label: 'Grid',
                  ),
                ],
                onChanged: (skin) => kitOmniLauncherSkin.value = skin,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPerSurfaceGlass(BuildContext context) {
    final tier = _selectedGlassTier;
    final ov = kitGlassSurfaces.of(tier);
    final effFrost = ov.frost;
    final effRefr =
        ov.refraction ??
        (tier == KitTier.dock ? kitDockGlassRefraction.value : null);
    final effRim = ov.rim;
    final effBlur = ov.blur;
    final tierCustomized =
        ov.hasOverrides ||
        (tier == KitTier.dock && kitDockGlassRefraction.value != null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        KitSettingsSegmentedRow<KitTier>(
          label: context.tr('Target surface'),
          value: tier,
          onReset: tierCustomized ? () => kitGlassSurfaces.clearTier(tier) : null,
          options: <KitSegmentOption<KitTier>>[
            KitSegmentOption<KitTier>(
              value: KitTier.dock,
              label: context.tr('Dock'),
            ),
            KitSegmentOption<KitTier>(
              value: KitTier.menu,
              label: context.tr('Menus'),
            ),
            KitSegmentOption<KitTier>(
              value: KitTier.popover,
              label: context.tr('Popovers'),
            ),
            KitSegmentOption<KitTier>(
              value: KitTier.card,
              label: context.tr('Cards'),
            ),
          ],
          onChanged: (next) => setState(() => _selectedGlassTier = next),
        ),
        KitSettingsSlider(
          label: context.tr('Frost level'),
          value: effFrost ?? kitGlassFrost.value,
          min: 0.0,
          max: 1.0,
          step: 0.0,
          text: (v) =>
              effFrost == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effFrost != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(frost: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(frost: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(frost: () => v),
          ),
        ),
        KitSettingsSlider(
          label: context.tr('Edge refraction'),
          value: effRefr ?? kitGlassRefraction.value,
          min: 0.0,
          max: 1.5,
          step: 0.0,
          text: (v) =>
              effRefr == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effRefr != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(refraction: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(refraction: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(refraction: () => v),
          ),
        ),
        KitSettingsSlider(
          label: context.tr('Rim highlight'),
          value: effRim ?? kitGlassRim.value,
          min: 0.0,
          max: 1.5,
          step: 0.0,
          text: (v) =>
              effRim == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effRim != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(rim: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(rim: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(rim: () => v),
          ),
        ),
        KitSettingsSlider(
          label: context.tr('Blur strength'),
          value: effBlur ?? kitGlassBlur.value,
          min: 0.5,
          max: 1.5,
          step: 0.0,
          text: (v) =>
              effBlur == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effBlur != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(blur: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(blur: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(blur: () => v),
          ),
        ),
        if (kitGlassSurfaces.hasAnyOverrides)
          KitSettingsRow(
            label: context.tr('All surface overrides'),
            trailing: KitSettingsButton(
              label: context.tr('Reset all surfaces'),
              onTap: () {
                final prev = Map<KitTier, KitGlassSurfaceOverride>.of(
                  kitGlassSurfaces.value,
                );
                kitGlassSurfaces.clearAll();
                if (prev.isNotEmpty) {
                  shellToastStore.show(
                    title: kitTr(context, 'Reset'),
                    actionLabel: kitTr(context, 'Undo'),
                    onAction: () => kitGlassSurfaces.value = prev,
                  );
                }
              },
            ),
          ),
      ],
    );
  }
}
