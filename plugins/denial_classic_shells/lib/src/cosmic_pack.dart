/// Self-contained classic desktop pack definition for COSMIC Desktop
/// (`id: 'cosmic'`, look `'cosmic'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// COSMIC desktop blueprint (`System Panel & Desktop`, `COSMIC Dock`).
const ShellSettingsBlueprint kCosmicSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'bar': ShellSettingsHubOverride(
      title: 'System Panel & Desktop',
      zhTitle: '系统面板与桌面',
      subtitle:
          'Arrange COSMIC top system panel items, window title, and desktop tiles.',
      zhSubtitle: '编排 COSMIC 顶部系统面板模块、活动窗口标题与桌面磁贴。',
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'COSMIC Dock',
      zhTitle: 'COSMIC 坞',
      subtitle:
          'Configure sharp-edged COSMIC dock behavior, padding, and apps.',
      zhSubtitle: '配置 COSMIC 坞的边距行为、固定应用与交互反馈。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// After COSMIC's default: frosted charcoal with signature cyan-teal Active
/// Hint window borders, 10px corners, and crisp fade-in applets.
const KitLook kCosmicLook = KitLook(
  id: 'cosmic',
  label: 'COSMIC style',
  palette: KitPalette.slate,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.cosmic,
  windowFrame: KitWindowFrameSpec.cosmic,
  materials: KitMaterials.cosmic,
  shadow: 0.4,
  cornerScale: 0.55,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(680, 1),
  entry: KitPanelEntry.fade,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 40,
    'padding': 8,
    'edgeMargin': 4,
    'magnify': false,
    'defloatOnTouch': true,
  },
);

/// Curated Profile: Pop!_OS COSMIC (frosted charcoal top panel with signature
/// teal Active Hint borders, Workspaces/App pills, centered clock, and floating
/// bottom COSMIC dock).
final ShellPreset kCosmicPreset = ShellPreset(
  id: 'cosmic',
  label: 'COSMIC Desktop',
  zhLabel: 'COSMIC 桌面',
  look: 'cosmic',
  dockVisible: true,
  settingsBlueprint: kCosmicSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'strip',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 30,
    'cornerRadius': 0,
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Pop!_OS COSMIC `ShellManifest` v1: flat charcoal top panel, anchored Control
/// Centre, and Notification popover.
final ShellManifest cosmicShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'cosmic',
  name: 'COSMIC Desktop',
  zhName: 'COSMIC 桌面',
  look: 'cosmic',
  fallbackManifestId: 'mac',
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  settingsBlueprint: kCosmicSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'cosmic',
      barThickness: 30,
      barMaterial: ShellSurfaceMaterial.blur,
    ),
    ShellSurfaceSpec(
      id: 'cosmic.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 376,
        maxHeight: 660,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 16,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('cosmic'),
      root: KitModNode(
        id: 'cosmic_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'cosmic_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          editableCcTileGridNode(
            id: 'cosmic_grid',
            tileSkin: 'cosmic',
            layoutScope: 'cosmic',
            columns: 4,
            gap: 8,
            cellHeight: 58.0,
            defaultControls: const <String>[
              'wifi',
              'bluetooth',
              'focus',
              'night',
              'powermode',
              'caffeine',
            ],
            defaultTileSizes: const <String>[
              'wifi:2x1',
              'bluetooth:2x1',
              'focus:2x1',
              'night:2x1',
              'powermode:2x1',
              'caffeine:2x1',
            ],
          ),
          const KitModNode(
            id: 'cosmic_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'cosmic_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'cosmic_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'cosmic.notifications',
      prefix: 'cosmic',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 380,
      cornerRadius: 16,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

