import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show desktopPackRuntime;
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/manifest_settings_form.dart'
    show ManifestSettingsForm, ShellBlueprintCustomSections;
import 'package:denial_module_engine/shell_native_ui_extensions.dart'
    show ShellNativeSettingsSections;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import '../surface/shell_toast_host.dart';
import 'bar_settings_panel.dart'
    show ShellLiquidGlassPreviewCard, ShellLookCardTile;
import 'look_page.dart';
import 'omarchy_atoms.dart' show ShellPaletteQuickPickerCard;
import 'shell_appearance_motion_tab.dart';
import 'shell_appearance_templates_tab.dart';
import 'shell_appearance_wallpaper_tab.dart';
import 'shell_persona_switcher_card.dart';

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
    'presets',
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
    if (active == 'templates') return 'motion';
    return active != null && _validTabs.contains(active) ? active : 'presets';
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
    // Deep links into the fine optics sliders live inside a collapsed
    // sub-section, so reveal it before the anchor tries to scroll.
    final revealOptics = const <String>{
      'appearance.glass_blur',
      'appearance.glass_rim',
      'appearance.glass_refraction',
      'appearance.glass_dispersion',
      'appearance.glass_saturation',
      'appearance.glass_convexity',
    }.contains(route.focusId);
    if (mounted) {
      setState(() {
        if (route.tabId != null && _validTabs.contains(route.tabId)) {
          _tab = route.tabId == 'templates' ? 'motion' : route.tabId!;
        } else if (revealOptics ||
            (route.focusId != null &&
                route.focusId!.startsWith('appearance.glass'))) {
          _tab = 'material';
        }
        if (revealOptics) _glassTuningExpanded = true;
      });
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
    kitGlassConvexity.addListener(_changed);
    kitGlassDispersion.addListener(_changed);
    kitGlassSaturation.addListener(_changed);
    kitGlassSurfaces.addListener(_changed);
    kitGlassTint.addListener(_changed);
    kitGlassBatterySaver.addListener(_changed);
    kitSpeed.addListener(_changed);
    kitPanelStyle.addListener(_changed);
    kitWidgetStyle.addListener(_changed);
    kitSettingsDensity.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
    desktopPackRuntime.addListener(_changed);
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
    kitGlassConvexity.removeListener(_changed);
    kitGlassDispersion.removeListener(_changed);
    kitGlassSaturation.removeListener(_changed);
    kitGlassSurfaces.removeListener(_changed);
    kitGlassTint.removeListener(_changed);
    kitGlassBatterySaver.removeListener(_changed);
    kitSpeed.removeListener(_changed);
    kitPanelStyle.removeListener(_changed);
    kitWidgetStyle.removeListener(_changed);
    kitSettingsDensity.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    desktopPackRuntime.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);

    if (_lookEditorExpanded) {
      return _buildMaterialTab(context);
    }

    final activeTab = _tab == 'templates' ? 'motion' : _tab;
    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsPageTabs(
          activeId: activeTab,
          onSelected: (next) => setState(() => _tab = next),
          tabs: <KitSettingsPageTab>[
            KitSettingsPageTab(
              id: 'presets',
              label: zh ? '风格' : 'Styles',
              icon: Icons.dashboard_customize_outlined,
            ),
            KitSettingsPageTab(
              id: 'wallpaper',
              label: zh ? '壁纸与配色' : 'Wallpaper',
              icon: Icons.wallpaper_rounded,
            ),
            KitSettingsPageTab(
              id: 'material',
              label: zh ? '材质与界面' : 'Material',
              icon: Icons.blur_on_rounded,
            ),
            KitSettingsPageTab(
              id: 'motion',
              label: zh ? '动效与联动' : 'Motion & Sync',
              icon: Icons.animation_rounded,
            ),
          ],
        ),
        if (activeTab == 'presets') ...<Widget>[
          const ShellPersonaSwitcherCard(),
          const ManifestSettingsForm(),
          const ShellBlueprintCustomSections(
            hubId: 'appearance',
            tabId: 'presets',
          ),
          const ShellNativeSettingsSections(hubId: 'appearance'),
          const ShellPaletteQuickPickerCard(),
        ] else if (activeTab == 'wallpaper') ...<Widget>[
          const ShellAppearanceWallpaperTab(),
          const ShellBlueprintCustomSections(
            hubId: 'appearance',
            tabId: 'wallpaper',
          ),
        ] else if (activeTab == 'material') ...<Widget>[
          KitSettingsSection(
            title: zh ? '设置界面' : 'Settings Window',
            children: <Widget>[
              KitSettingsSegmentedRow<String>(
                label: zh ? '界面密度' : 'Interface Density',
                note: zh
                    ? '默认跟随当前预设风格，也可手动指定间距密度。'
                    : 'Follows the active preset by default, or override spacing density.',
                value: kitSettingsDensity.value,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: 'auto',
                    label: zh ? '跟随预设' : 'Auto',
                  ),
                  KitSegmentOption<String>(
                    value: 'spacious',
                    label: zh ? '宽松' : 'Spacious',
                  ),
                  KitSegmentOption<String>(
                    value: 'standard',
                    label: zh ? '标准' : 'Standard',
                  ),
                  KitSegmentOption<String>(
                    value: 'compact',
                    label: zh ? '紧凑' : 'Compact',
                  ),
                ],
                onChanged: kitSettingsDensity.set,
              ),
            ],
          ),
          _buildMaterialTab(context),
          const ShellBlueprintCustomSections(
            hubId: 'appearance',
            tabId: 'material',
          ),
          const KitSchemaSectionView(sectionId: 'appearance'),
        ] else ...<Widget>[
          ShellAppearanceMotionTab(
            onOpenLookEditor: () =>
                setState(() => _lookEditorExpanded = true),
          ),
          const ShellAppearanceTemplatesTab(),
          const ShellBlueprintCustomSections(
            hubId: 'appearance',
            tabId: 'motion',
          ),
        ],
      ],
    );
  }

  Widget _buildMaterialTab(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final activeStyle = KitStyle.of(context);
    final activePackName = desktopPackRuntime.activeDisplayName(zh: zh);
    final currentPreset = ShellPreset.byId(kitPreset.value);
    final looks = <KitStyle>[...KitStyle.allBuiltins, ...KitStyle.user];
    final sysOff = theme.transparencyMode == ShellTransparencyMode.off;
    final manifestOv = kitStyle.manifestOverride;
    final activeLookLabel = activePackName != null
        ? (manifestOv?.label ?? activePackName)
        : kitTr(context, KitStyle.byId(currentPreset.look).label);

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
          headerActionLabel: zh ? '打开高级外观编辑器…' : 'Advanced Look Editor…',
          onHeaderAction: () => setState(() => _lookEditorExpanded = true),
          note: context.tr(
            'A look changes colors, glass, corners, typography, and motion while keeping your layout intact. Current preset uses “{}”.',
            activeLookLabel,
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
            KitSettingsAnchor(
              anchorId: 'appearance.surface_mode',
              child: KitSettingsSegmentedRow<KitSurfaceMode>(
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
            ),
            if (!sysOff &&
                activeStyle.surfaceMode ==
                    KitSurfaceMode.liquidGlass) ...<Widget>[
              ShellLiquidGlassPreviewCard(
                frost: kitGlassFrost.value,
                useSystemGlass: activeStyle.usesSystemGlass,
              ),
              if (activeStyle.chrome.usesSystemGlassByDefault)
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
                KitSettingsAnchor(
                  anchorId: 'appearance.glass_frost',
                  child: KitSettingsSlider(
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
                                (kitGlassBlur.value - 1.0).abs() > 0.01 ||
                                kitGlassDispersion.value > 0.01 ||
                                (kitGlassSaturation.value - 1.0).abs() > 0.01 ||
                                (kitGlassConvexity.value - 1.0).abs() > 0.01
                            ? context.tr('Customized')
                            : context.tr('Default'),
                        onTap: () => setState(
                          () => _glassTuningExpanded = !_glassTuningExpanded,
                        ),
                      ),
                      if (_glassTuningExpanded) ...<Widget>[
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_refraction',
                          child: KitSettingsSlider(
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
                        ),
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_rim',
                          child: KitSettingsSlider(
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
                        ),
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_blur',
                          child: KitSettingsSlider(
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
                        ),
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_dispersion',
                          child: KitSettingsSlider(
                            label: context.tr('Edge dispersion'),
                            value: kitGlassDispersion.value,
                            min: 0.0,
                            max: 1.0,
                            step: 0.0,
                            text: (v) => '${(v * 100).round()}%',
                            resetLabel: context.tr('Reset'),
                            onReset: kitGlassDispersion.value > 0.01
                                ? () => kitGlassDispersion.value = 0.0
                                : null,
                            onPreviewChanged: kitGlassDispersion.previewValue,
                            onChanged: kitGlassDispersion.commitValue,
                          ),
                        ),
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_saturation',
                          child: KitSettingsSlider(
                            label: context.tr('Backdrop vibrancy'),
                            value: kitGlassSaturation.value,
                            min: 0.6,
                            max: 2.0,
                            step: 0.0,
                            enabled: kitSaturate.value,
                            text: (v) => '${(v * 100).round()}%',
                            resetLabel: context.tr('Reset'),
                            onReset:
                                kitSaturate.value &&
                                    (kitGlassSaturation.value - 1.0).abs() >
                                        0.01
                                ? () => kitGlassSaturation.value = 1.0
                                : null,
                            onPreviewChanged: kitGlassSaturation.previewValue,
                            onChanged: kitGlassSaturation.commitValue,
                          ),
                        ),
                        KitSettingsAnchor(
                          anchorId: 'appearance.glass_convexity',
                          child: KitSettingsSlider(
                            label: context.tr('Lens convexity'),
                            value: kitGlassConvexity.value,
                            min: 0.0,
                            max: 1.5,
                            step: 0.0,
                            text: (v) => '${(v * 100).round()}%',
                            resetLabel: context.tr('Reset'),
                            onReset:
                                (kitGlassConvexity.value - 1.0).abs() > 0.01
                                ? () => kitGlassConvexity.value = 1.0
                                : null,
                            onPreviewChanged: kitGlassConvexity.previewValue,
                            onChanged: kitGlassConvexity.commitValue,
                          ),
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
              KitSettingsAnchor(
                anchorId: 'appearance.glass_battery_saver',
                child: KitSettingsToggle(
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
    final effDisp = ov.dispersion;
    final effSat = ov.saturation;
    final effConv = ov.convexity;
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
        KitSettingsSlider(
          label: context.tr('Edge dispersion'),
          value: effDisp ?? kitGlassDispersion.value,
          min: 0.0,
          max: 1.0,
          step: 0.0,
          text: (v) =>
              effDisp == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effDisp != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(dispersion: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(dispersion: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(dispersion: () => v),
          ),
        ),
        KitSettingsSlider(
          label: context.tr('Backdrop vibrancy'),
          value: effSat ?? kitGlassSaturation.value,
          min: 0.6,
          max: 2.0,
          step: 0.0,
          enabled: kitSaturate.value,
          text: (v) =>
              effSat == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effSat != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(saturation: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(saturation: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(saturation: () => v),
          ),
        ),
        KitSettingsSlider(
          label: context.tr('Lens convexity'),
          value: effConv ?? kitGlassConvexity.value,
          min: 0.0,
          max: 1.5,
          step: 0.0,
          text: (v) =>
              effConv == null ? context.tr('Follow global') : '${(v * 100).round()}%',
          resetLabel: context.tr('Follow global'),
          onReset: effConv != null
              ? () => kitGlassSurfaces.updateTier(
                    tier,
                    (cur) => cur.copyWith(convexity: () => null),
                  )
              : null,
          onPreviewChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(convexity: () => v),
            persist: false,
          ),
          onChanged: (v) => kitGlassSurfaces.updateTier(
            tier,
            (cur) => cur.copyWith(convexity: () => v),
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
