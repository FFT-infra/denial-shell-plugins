/// Self-contained classic desktop pack definition for Omarchy
/// (`id: 'omarchy'`, look `'omarchy'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Omarchy high-contrast tiling blueprint (`Tiling Bar & Desktop`,
/// `Minimal Dock`).
const ShellSettingsBlueprint kOmarchySettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'bar': ShellSettingsHubOverride(
      title: 'Tiling Bar & Desktop',
      zhTitle: '平铺状态栏',
      subtitle:
          'Tune crisp sharp-bordered bar modules, tiling telemetry, and tile grid.',
      zhSubtitle: '调整高对比度状态栏模块、平铺遥测指示与硬朗磁贴网格。',
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Minimal Dock',
      zhTitle: '极简扩展坞',
      subtitle: 'Configure compact sharp dock visibility and app slots.',
      zhSubtitle: '配置极简扩展坞的显示规则与应用槽位。',
      hidden: true,
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// Omarchy: flagship Tokyo Night tiling palette, fixed-width JetBrainsMono,
/// 0-radius geometry, crisp 2px border, subtle 0.97 zoom+fade, zero shadow.
const KitLook kOmarchyLook = KitLook(
  id: 'omarchy',
  label: 'Omarchy style',
  palette: KitPalette.tokyoNight,
  accentSource: KitAccentSource.palette,
  fontFamily: 'JetBrainsMono',
  fontPackage: 'denial_flutter_sdk',
  fontScale: 0.93,
  scaleCorners: false,
  cornerScale: 0,
  borderWidth: 2,
  borderTone: KitBorderTone.hairline,
  opaque: true,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.omarchy,
  windowFrame: KitWindowFrameSpec.omarchy,
  materials: KitMaterials.omarchy,
  shadow: 0,
  accentMenuRows: false,
  entry: KitPanelEntry.zoom,
  beadWidth: 0.97,
  beadHeight: 0.97,
  panelGrow: KitSpringTuning(760, 1),
  panelShrink: KitSpringTuning(1100, 1),
  pressTuning: KitSpringTuning(900, 1),
  switchTuning: KitSpringTuning(900, 1),
  pace: 1.25,
  dockKin: 'terminal',
  dock: <String, Object?>{
    'radius': 0,
    'indicator': 'none',
    'iconSize': 36,
    'gap': 3,
    'magnify': true,
    'magnifyAmount': 0.15,
    'opacity': 0,
    'border': false,
  },
);

/// Curated Profile 5: Omarchy (sharp 26px monochrome tiling bar with centered
/// clock + indicators, CPU/RAM + status modules, zero-radius Control Centre,
/// and Dock off).
final ShellPreset kOmarchyPreset = ShellPreset(
  id: 'omarchy',
  label: 'Omarchy',
  zhLabel: 'Omarchy 极简平铺',
  look: 'omarchy',
  dockVisible: false,
  settingsBlueprint: kOmarchySettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'endInset': 8,
    'contentPadding': 8,
    'barHeight': 26,
    'cornerRadius': 0,
    'clockCustomFormat': 'EEEE HH:mm',
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'terminal',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock', 'indicators'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Omarchy `ShellManifest` v1 (`id: 'omarchy'`): sharp 26px monochrome tiling
/// bar, zero-radius terminal Control Centre PopupCard, and centered
/// Notification / Calendar surface.
final ShellManifest omarchyShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'omarchy',
  name: 'Omarchy',
  zhName: 'Omarchy 极简平铺',
  look: 'omarchy',
  fallbackManifestId: 'mac',
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  settingsBlueprint: kOmarchySettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'omarchy',
      barMaterial: ShellSurfaceMaterial.solid,
      barThickness: 26,
    ),
    ShellSurfaceSpec(
      id: 'omarchy.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 382,
        maxHeight: 700,
        insets: ShellSurfaceInsets(top: 5, right: 5, bottom: 5, left: 5),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 0,
        padding: 12,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('omarchy'),
      root: KitModNode(
        id: 'omarchy_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'omarchy_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'omarchy.header',
          ),
          editableCcTileGridNode(
            id: 'omarchy_grid',
            tileSkin: 'terminal',
            layoutScope: 'omarchy',
            columns: 4,
            gap: 8,
            cellHeight: 56.0,
            paginated: true,
            maxItemsPerPage: 8,
            defaultControls: const <String>[
              'wifi',
              'bluetooth',
              'airplane',
              'focus',
              'night',
              'powermode',
              'caffeine',
              'screenshot',
            ],
            defaultTileSizes: const <String>[
              'wifi:2x1',
              'bluetooth:2x1',
              'airplane:2x1',
              'focus:2x1',
              'night:2x1',
              'powermode:2x1',
              'caffeine:2x1',
              'screenshot:2x1',
            ],
          ),
          const KitModNode(
            id: 'omarchy_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'omarchy_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'omarchy_themes',
            kind: KitModNodeKind.atom,
            atomId: 'omarchy.theme_strip',
          ),
          const KitModNode(
            id: 'omarchy_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.strip',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'omarchy.notifications',
      prefix: 'omarchy',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 420,
      cornerRadius: 0,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

