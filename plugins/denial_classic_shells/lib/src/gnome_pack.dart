/// Self-contained classic desktop pack definition for GNOME Adwaita
/// (`id: 'gnome'`, look `'gnome'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// GNOME Shell blueprint (`Top Bar & Overview`, `Dash Dock`).
const ShellSettingsBlueprint kGnomeSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'bar': ShellSettingsHubOverride(
      title: 'Top Bar & Overview',
      zhTitle: '顶栏与概览',
      subtitle:
          'Customize Activities pill, centered clock, and Quick Settings layout.',
      zhSubtitle: '配置活动工作区按钮、居中时钟与 Adwaita 快捷设置布局。',
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dash Dock',
      zhTitle: 'Dash 扩展坞',
      subtitle: 'Adjust Dash floating dock sizing, auto-hide, and launcher trigger.',
      zhSubtitle: '调整 Dash 扩展坞尺寸、智能隐藏与概览应用按钮。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// After GNOME Shell's default (`gnome-shell`): always-dark Adwaita shell
/// chrome (pure black top bar, dark rounded popovers and dash) even when
/// desktop apps run in light mode.
const KitLook kGnomeLook = KitLook(
  id: 'gnome',
  label: 'GNOME style',
  palette: KitPalette.adwaita,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.gnome,
  windowFrame: KitWindowFrameSpec.adwaita,
  materials: KitMaterials.gnome,
  shadow: 0.6,
  cornerScale: 0.95,
  borderWidth: 0,
  accentMenuRows: false,
  panelGrow: KitSpringTuning(600, 1),
  beadWidth: 0.9,
  beadHeight: 0.9,
  entry: KitPanelEntry.zoom,
  switchTuning: KitSpringTuning(620, 1),
  dockKin: 'soft',
  dock: <String, Object?>{'radius': 22, 'indicator': 'dot', 'magnify': false},
);

/// Curated Profile: GNOME Shell Adwaita (pure black top bar, pill Activities
/// workspace indicator, centered clock with dual-pane notifications/calendar,
/// clean floating bottom Dash).
final ShellPreset kGnomePreset = ShellPreset(
  id: 'gnome',
  label: 'GNOME Adwaita',
  zhLabel: 'GNOME Adwaita 桌面',
  look: 'gnome',
  dockVisible: true,
  settingsBlueprint: kGnomeSettingsBlueprint,
  bar: shellPresetBarWith(<String, Object?>{
    ...kShellPresetSolidStrip,
    'barHeight': 32,
    'cornerRadius': 0,
    'workspaceStyle': 'dots',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.divider', 'dock.launcher'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// GNOME Shell Adwaita `ShellManifest` v1: Quick Settings popover + centered
/// dual-pane Notification / Calendar popover.
final ShellManifest gnomeShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'gnome',
  name: 'GNOME Adwaita',
  zhName: 'GNOME 风格',
  look: 'gnome',
  fallbackManifestId: 'mac',
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  settingsBlueprint: kGnomeSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('gnome', barMaterial: ShellSurfaceMaterial.solid),
    ShellSurfaceSpec(
      id: 'gnome.quick_settings',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 388,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 22,
        padding: 16,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('gnome'),
      root: KitModNode(
        id: 'gnome_cc_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'gnome_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          const KitModNode(
            id: 'gnome_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'gnome_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          editableCcTileGridNode(
            id: 'gnome_grid',
            tileSkin: 'gnome',
            layoutScope: 'gnome',
            columns: 2,
            gap: 8,
            cellHeight: 54.0,
            defaultControls: const <String>[
              'wifi',
              'bluetooth',
              'powermode',
              'night',
              'focus',
              'caffeine',
            ],
            defaultTileSizes: const <String>[
              'wifi:1x1',
              'bluetooth:1x1',
              'powermode:1x1',
              'night:1x1',
              'focus:1x1',
              'caffeine:1x1',
            ],
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'gnome.notifications',
      prefix: 'gnome',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 640,
      cornerRadius: 22,
      material: ShellSurfaceMaterial.solid,
      dualPane: true,
      includeWeather: true,
      includeMedia: true,
    ),
  ],
);

