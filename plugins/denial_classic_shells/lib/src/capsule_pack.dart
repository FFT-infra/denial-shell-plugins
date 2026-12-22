/// Self-contained classic desktop pack definition for Floating Capsule
/// (`id: 'capsule'`, look `'noctalia'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Noctalia blueprint highlighting capsule groups, sidebar tray, and bottom dock.
const ShellSettingsBlueprint kNoctaliaSettingsBlueprint =
    ShellSettingsBlueprint(
      hubOverrides: <String, ShellSettingsHubOverride>{
        'bar': ShellSettingsHubOverride(
          title: 'Pill Bar & Desktop',
          zhTitle: '顶部胶囊栏与桌面',
          subtitle:
              'Manage capsule groups, screen-corner bezel, status cluster, and widgets.',
          zhSubtitle: '配置顶部胶囊分组、屏幕圆角边框、状态图标组与桌面小组件。',
          hiddenTabs: <String>['island'],
          preferredTab: 'items',
        ),
        'dock': ShellSettingsHubOverride(
          title: 'Bottom Dock',
          zhTitle: '底坞',
          subtitle: 'Control Noctalia bottom dock appearance and visibility.',
          zhSubtitle: '设置 Noctalia 底坞的外观圆角与停靠显示方式。',
          hidden: true,
          hiddenSections: <String>['waveMagnification'],
          preferredTab: 'behavior',
        ),
      },
    );

/// Noctalia frosted floating-capsule look: deep midnight translucent glass
/// with wallpaper-extracted accents, smooth rounded pods, and crisp focus rings.
const KitLook kNoctaliaLook = KitLook(
  id: 'noctalia',
  label: 'Noctalia style',
  palette: KitPalette.midnight,
  accentSource: KitAccentSource.wallpaper,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.floating,
  archetype: KitShellArchetype.noctalia,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.noctalia,
  shadow: 0.55,
  cornerScale: 0.9,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(560, 0.92),
  beadWidth: 0.9,
  beadHeight: 0.9,
  entry: KitPanelEntry.zoom,
  switchTuning: KitSpringTuning(620, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 48,
    'opacity': 0.80,
    'magnify': false,
  },
);

/// Curated Profile 2: Floating Capsule (Noctalia frosted floating pill bar
/// with app title, telemetry vitals, subtle rounded corners, and Dock off).
final ShellPreset kCapsulePreset = ShellPreset(
  id: 'capsule',
  label: 'Floating Capsule',
  zhLabel: '极简悬浮胶囊',
  look: 'noctalia',
  dockVisible: false,
  settingsBlueprint: kNoctaliaSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'floating',
    'ground': 'glass',
    'groundOpacity': 0.72,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 24,
    'contentPadding': 10,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 16,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'spark',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock'],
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

/// Floating Capsule `ShellManifest` v1 (`id: 'capsule'`): clean rounded
/// floating pill top bar, subtle screen corners, and trailing full-height
/// edge-attached drawer (`396px`) with live Wallpaper HCT accents.
final ShellManifest capsuleShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'capsule',
  name: 'Floating Capsule',
  zhName: '极简悬浮胶囊',
  look: 'noctalia',
  fallbackManifestId: 'mac',
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  settingsBlueprint: kNoctaliaSettingsBlueprint,
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(
    enabled: true,
    radius: 18,
    colorArgb: 0xff000000,
    opacity: 1.0,
    outputs: ShellOutputSelector(scope: ShellOutputScope.all),
  ),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'capsule',
      barThickness: 34,
      barMaterial: ShellSurfaceMaterial.blur,
      barRadius: 16,
    ),
    ShellSurfaceSpec(
      id: 'noctalia.drawer',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.drawer,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.rightFullHeight,
        width: 396,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 18,
        padding: 16,
        edgeAttachment: ShellEdgeAttachment.rightEdge,
        motion: 'edgeSlide',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'subpageTransition': 'slide',
      },
      subpages: standardShellSubpages('noctalia'),
      root: KitModNode(
        id: 'noctalia_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'noctalia_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'noctalia_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.noctalia_tab',
            atomOptions: const <String, Object?>{'acceptExtensionDashTabs': true},
            children: <KitModNode>[
              KitModNode(
                id: 'noctalia_tab_control',
                kind: KitModNodeKind.column,
                text: 'Controls',
                zhText: '控制',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  editableCcTileGridNode(
                    id: 'noctalia_toggles',
                    tileSkin: 'noctalia',
                    layoutScope: 'noctalia',
                    columns: 4,
                    gap: 8,
                    cellHeight: 58.0,
                    paginated: true,
                    maxItemsPerPage: 6,
                    defaultControls: const <String>[
                      'wifi',
                      'bluetooth',
                      'airplane',
                      'focus',
                      'night',
                      'caffeine',
                      'powermode',
                      'dark',
                      'screenshot',
                      'clipboard',
                      'weather',
                    ],
                    defaultTileSizes: const <String>[
                      'wifi:2x1',
                      'bluetooth:2x1',
                      'airplane:2x1',
                      'focus:2x1',
                      'night:2x1',
                      'caffeine:2x1',
                      'powermode:2x1',
                      'dark:1x1',
                      'screenshot:1x1',
                      'clipboard:2x1',
                      'weather:2x1',
                    ],
                  ),
                  const KitModNode(
                    id: 'noctalia_sliders',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 14,
                    padding: 10,
                    gap: 8,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_vol',
                        kind: KitModNodeKind.atom,
                        atomId: 'audio.slider',
                      ),
                      KitModNode(
                        id: 'noctalia_bright',
                        kind: KitModNodeKind.atom,
                        atomId: 'display.slider',
                      ),
                    ],
                  ),
                  const KitModNode(
                    id: 'noctalia_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                  const KitModNode(
                    id: 'noctalia_calendar_card',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 14,
                    padding: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_calendar',
                        kind: KitModNodeKind.atom,
                        atomId: 'calendar.month',
                      ),
                    ],
                  ),
                ],
              ),
              const KitModNode(
                id: 'noctalia_tab_media',
                kind: KitModNodeKind.column,
                text: 'Media',
                zhText: '媒体',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_media',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.player',
                  ),
                  KitModNode(
                    id: 'noctalia_waveform',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.waveform',
                  ),
                  KitModNode(
                    id: 'noctalia_spectrum',
                    kind: KitModNodeKind.atom,
                    atomId: 'audio.spectrum',
                  ),
                ],
              ),
              const KitModNode(
                id: 'noctalia_tab_system',
                kind: KitModNodeKind.column,
                text: 'System',
                zhText: '系统',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_vitals_rings',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.rings',
                  ),
                  KitModNode(
                    id: 'noctalia_vitals_graph',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.graph',
                    atomOptions: <String, Object?>{'showTemp': true, 'height': 56},
                  ),
                  KitModNode(
                    id: 'noctalia_vitals',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                  KitModNode(
                    id: 'noctalia_notifs',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
                    atomOptions: <String, Object?>{'maxItems': 5},
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'noctalia.notifications',
      prefix: 'noctalia',
      anchor: ShellSurfaceAnchor.rightFullHeight,
      width: 384,
      cornerRadius: 18,
      material: ShellSurfaceMaterial.solid,
      includeWeather: true,
    ),
  ],
);

