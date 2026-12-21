/// Self-contained classic desktop pack definition for Dynamic Material
/// (`id: 'material'`, look `'dms'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// DankMaterialShell blueprint highlighting Wallpaper HCT & Material You theming.
const ShellSettingsBlueprint kDmsSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'Material You & Wallpaper',
      zhTitle: '动态配色与壁纸质感',
      subtitle:
          'Tune wallpaper HCT palette extraction, surface tint, and subtle motion.',
      zhSubtitle: '调整壁纸 HCT 取色、Material You 表面质感与轻盈动效。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'DankBar & Desktop',
      zhTitle: 'DankBar 与桌面',
      subtitle:
          'Arrange DankBar modules, Bento dashboard layout, and desktop widgets.',
      zhSubtitle: '管理 DankBar 状态模块、Bento 仪表盘分区与桌面小组件。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dock',
      zhTitle: '程序坞',
      subtitle:
          'Adjust floating dock placement, icon scale, and visibility rules.',
      zhSubtitle: '调整悬浮坞位置、图标缩放与显示触发规则。',
      preferredTab: 'behavior',
    ),
  },
);

/// DankMaterialShell + Materia-wal look: warm translucent frosted pods with
/// dense telemetry pills and bottom capsule dock.
const KitLook kDmsLook = KitLook(
  id: 'dms',
  label: 'DMS style',
  palette: KitPalette.dms,
  accentSource: KitAccentSource.wallpaper,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.dms,
  windowFrame: KitWindowFrameSpec.materialTonal,
  materials: KitMaterials.dms,
  shadow: 0.6,
  cornerScale: 0.95,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(540, 0.86),
  panelShrink: KitSpringTuning(760, 1),
  pressTuning: KitSpringTuning(580, 0.78),
  switchTuning: KitSpringTuning(600, 0.85),
  entry: KitPanelEntry.zoom,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 42,
    'magnify': false,
    'opacity': 0.80,
  },
);

/// Curated Profile 3: Dynamic Material (live Wallpaper HCT Material 3 palette,
/// pill bar segments, floating dock, wide Bento dashboard).
final ShellPreset kMaterialPreset = ShellPreset(
  id: 'material',
  label: 'Dynamic Material',
  zhLabel: '壁纸动态配色',
  look: 'dms',
  dockVisible: true,
  settingsBlueprint: kDmsSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'floating',
    'ground': 'plate',
    'groundOpacity': 0.82,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 10,
    'contentPadding': 8,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 16,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'grid',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock', 'media'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Dynamic Material `ShellManifest` v1 (`id: 'material'`): live Wallpaper HCT
/// M3 theming, floating pill top bar, and wide 3-column Bento dashboard.
final ShellManifest materialShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'material',
  name: 'Dynamic Material',
  zhName: '壁纸动态配色',
  look: 'dms',
  fallbackManifestId: 'mac',
  settingsBlueprint: kDmsSettingsBlueprint,
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('material', barMaterial: ShellSurfaceMaterial.solid),
    ShellSurfaceSpec(
      id: 'dms.dankdash',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 780,
        maxHeight: 620,
        insets: ShellSurfaceInsets(top: 8, left: 16, right: 16, bottom: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 20,
        padding: 14,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'subpageTransition': 'slide',
      },
      subpages: standardShellSubpages('dms'),
      root: KitModNode(
        id: 'dms_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'dms_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'dms_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.dms_tab',
            atomOptions: const <String, Object?>{'acceptExtensionDashTabs': true},
            children: <KitModNode>[
              KitModNode(
                id: 'dms_tab_overview',
                kind: KitModNodeKind.row,
                text: 'Overview',
                zhText: '概览',
                gap: 10,
                align: 'start',
                children: <KitModNode>[
                  const KitModNode(
                    id: 'dms_col_left',
                    kind: KitModNodeKind.column,
                    flex: 3,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'dms_clock_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 12,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_clock',
                            kind: KitModNodeKind.atom,
                            atomId: 'clock.digital',
                          ),
                        ],
                      ),
                      KitModNode(
                        id: 'dms_weather',
                        kind: KitModNodeKind.atom,
                        atomId: 'weather.summary',
                      ),
                      KitModNode(
                        id: 'dms_vitals',
                        kind: KitModNodeKind.atom,
                        atomId: 'vitals.strip',
                      ),
                    ],
                  ),
                  KitModNode(
                    id: 'dms_col_center',
                    kind: KitModNodeKind.column,
                    flex: 4,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      editableCcTileGridNode(
                        id: 'dms_toggles',
                        tileSkin: 'bento',
                        layoutScope: 'dms',
                        columns: 4,
                        gap: 8,
                        cellHeight: 56.0,
                        paginated: true,
                        maxItemsPerPage: 6,
                        defaultControls: const <String>[
                          'wifi',
                          'bluetooth',
                          'airplane',
                          'focus',
                          'night',
                          'powermode',
                          'caffeine',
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
                          'powermode:2x1',
                          'caffeine:2x1',
                          'dark:1x1',
                          'screenshot:1x1',
                          'clipboard:2x1',
                          'weather:2x1',
                        ],
                      ),
                      const KitModNode(
                        id: 'dms_sliders_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        gap: 8,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_vol',
                            kind: KitModNodeKind.atom,
                            atomId: 'audio.slider',
                          ),
                          KitModNode(
                            id: 'dms_bright',
                            kind: KitModNodeKind.atom,
                            atomId: 'display.slider',
                          ),
                        ],
                      ),
                      const KitModNode(
                        id: 'dms_calendar_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_calendar',
                            kind: KitModNodeKind.atom,
                            atomId: 'calendar.month',
                          ),
                        ],
                      ),
                    ],
                  ),
                  const KitModNode(
                    id: 'dms_col_right',
                    kind: KitModNodeKind.column,
                    flex: 3,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'dms_media_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        gap: 8,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_media',
                            kind: KitModNodeKind.atom,
                            atomId: 'media.player',
                          ),
                          KitModNode(
                            id: 'dms_waveform',
                            kind: KitModNodeKind.atom,
                            atomId: 'media.waveform',
                          ),
                          KitModNode(
                            id: 'dms_spectrum',
                            kind: KitModNodeKind.atom,
                            atomId: 'audio.spectrum',
                          ),
                        ],
                      ),
                      KitModNode(
                        id: 'dms_powermode',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'dms_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                ],
              ),
              const KitModNode(
                id: 'dms_tab_monitor',
                kind: KitModNodeKind.column,
                text: 'Monitor',
                zhText: '系统监测',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_vitals_rings',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.rings',
                  ),
                  KitModNode(
                    id: 'dms_vitals_graph',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.graph',
                    atomOptions: <String, Object?>{'showTemp': true, 'height': 60},
                  ),
                  KitModNode(
                    id: 'dms_vitals_full',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                ],
              ),
              const KitModNode(
                id: 'dms_tab_clipboard',
                kind: KitModNodeKind.column,
                text: 'Clipboard',
                zhText: '剪贴板',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_clip_feed',
                    kind: KitModNodeKind.atom,
                    atomId: 'clipboard.feed',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'dms.notifications',
      prefix: 'dms',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 440,
      cornerRadius: 20,
      material: ShellSurfaceMaterial.solid,
      includeWeather: true,
    ),
  ],
);

