/// Self-contained classic desktop pack definition for KDE Plasma Breeze
/// (`id: 'plasma'`, look `'plasma'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// KDE Plasma 6 blueprint (`Top Panel (Hidden)`, `Panel & Task Manager`).
const ShellSettingsBlueprint kPlasmaSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'bar': ShellSettingsHubOverride(
      title: 'Top Panel (Hidden)',
      zhTitle: '顶部面板（已隐藏）',
      subtitle:
          'Optional top strip; Plasma Breeze uses the bottom panel by default.',
      zhSubtitle: '可选顶部面板条，Plasma Breeze 默认仅使用底部任务面板。',
      hidden: true,
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Panel & Task Manager',
      zhTitle: '面板与任务管理器',
      subtitle:
          'Configure bottom panel launcher, workspace switcher, and system tray.',
      zhSubtitle: '配置底部任务管理器的启动器、工作区切换与系统托盘区。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// Plasma style look: Breeze palette, blurred framed panels, 14px dock radius,
/// slide entry, and Breeze circular-button window frame.
const KitLook kPlasmaLook = KitLook(
  id: 'plasma',
  label: 'Plasma style',
  palette: KitPalette.breeze,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.plasma,
  windowFrame: KitWindowFrameSpec.breeze,
  materials: KitMaterials.plasma,
  shadow: 0.7,
  cornerScale: 0.55,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(640, 1),
  entry: KitPanelEntry.slide,
  pace: 0.85,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 14,
    'indicator': 'line',
    'iconSize': 38,
    'magnify': false,
    'opacity': 0.82,
    'edgeMargin': 8,
    'defloatOnTouch': true,
  },
);

/// Curated Profile: KDE Plasma 6 Breeze (authentic 48px floating bottom Breeze
/// panel with left-aligned launcher, workspaces, task icons, tray chevron, and
/// clock, paired with Breeze circular-button window frame).
final ShellPreset kPlasmaPreset = ShellPreset(
  id: 'plasma',
  label: 'KDE Plasma Breeze',
  zhLabel: 'KDE Plasma Breeze',
  look: 'plasma',
  barMode: 'hidden',
  dockVisible: true,
  settingsBlueprint: kPlasmaSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'collapseItems': true,
    'trayFold': 'labeledDrawer',
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher', 'workspaces'],
    'trailing': <String>['status.tray', 'status', 'clock'],
    'shape': 'floating',
    'align': 'start',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// KDE Plasma 6 Breeze `ShellManifest` v1: bottom Breeze panel, Control Centre,
/// and Notification / Calendar panel.
final ShellManifest plasmaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'plasma',
  name: 'KDE Plasma Breeze',
  zhName: 'KDE Plasma 风格',
  look: 'plasma',
  fallbackManifestId: 'mac',
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  settingsBlueprint: kPlasmaSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'plasma',
      barEnabled: false,
      barEdge: ShellSurfaceEdge.top,
      barThickness: 32,
      barMaterial: ShellSurfaceMaterial.translucent,
      dockEdge: ShellSurfaceEdge.bottom,
      dockThickness: 48,
      dockLengthMode: ShellSurfaceLengthMode.full,
      dockReserveWorkArea: true,
      dockAutoHide: ShellAutoHideMode.never,
      dockMaterial: ShellSurfaceMaterial.blur,
      dockCornerRadius: 14,
      dockPadding: 4,
      dockEdgeAttachment: ShellEdgeAttachment.none,
    ),
    ShellSurfaceSpec(
      id: 'plasma.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomTrailing,
        width: 396,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 10, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.translucent,
        cornerRadius: 14,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('plasma'),
      root: KitModNode(
        id: 'plasma_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'plasma_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          editableCcTileGridNode(
            id: 'plasma_grid',
            tileSkin: 'plasma',
            layoutScope: 'plasma',
            columns: 4,
            gap: 8,
            cellHeight: 60.0,
            defaultControls: const <String>[
              'wifi',
              'bluetooth',
              'focus',
              'night',
              'powermode',
              'caffeine',
              'clipboard',
              'screenshot',
            ],
            defaultTileSizes: const <String>[
              'wifi:2x1',
              'bluetooth:2x1',
              'focus:2x1',
              'night:2x1',
              'powermode:2x1',
              'caffeine:2x1',
              'clipboard:2x1',
              'screenshot:2x1',
            ],
          ),
          const KitModNode(
            id: 'plasma_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'plasma_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'plasma_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'plasma.notifications',
      prefix: 'plasma',
      anchor: ShellSurfaceAnchor.bottomTrailing,
      width: 380,
      cornerRadius: 14,
      material: ShellSurfaceMaterial.translucent,
    ),
  ],
);

