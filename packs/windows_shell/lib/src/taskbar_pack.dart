/// Self-contained classic desktop pack definition for Compact Taskbar
/// (`id: 'taskbar'`, look `'windows'`).
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Authentic Windows 11 settings layout blueprint:
/// - `shell.bar` adapts to "Top Bar (Hidden)" and hides `island` by default.
/// - `shell.dock` adapts to "Taskbar & Start Menu" and folds `waveMagnification`.
const ShellSettingsBlueprint kTaskbarSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'bar': ShellSettingsHubOverride(
      title: 'Top Bar (Hidden)',
      zhTitle: '顶部栏（已隐藏）',
      subtitle:
          'Optional extra top bar; Windows 11 uses the bottom Taskbar by default.',
      zhSubtitle: '可选扩展顶栏，Windows 11 默认仅使用底部任务栏。',
      hidden: true,
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Taskbar & Start Menu',
      zhTitle: '任务栏与开始菜单',
      subtitle:
          'Configure taskbar edge and behavior, icon style, Start menu, and pinned apps.',
      zhSubtitle: '调整任务栏停靠位置、交互方式、图标样式与固定应用分区。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
    'desktop': ShellSettingsHubOverride(
      hiddenSections: <String>['stageManager', 'hotCorners', 'desktopReveal'],
    ),
    'launcher': ShellSettingsHubOverride(
      hiddenSections: <String>['launchpad'],
    ),
  },
);

/// After the Windows 11 taskbar: Fluent greys and blue, translucent and
/// blurred, 8 px corners, a hairline, flyouts that slide up, a short
/// underline under a running application.
const KitLook kTaskbarLook = KitLook(
  id: 'windows',
  label: 'Windows 11 style',
  palette: KitPalette.fluent,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.windows,
  windowFrame: KitWindowFrameSpec.windows,
  materials: KitMaterials.windows,
  shadow: 0.8,
  cornerScale: 0.55,
  panelGrow: KitSpringTuning(600, 1),
  entry: KitPanelEntry.slide,
  pace: 0.85,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 0,
    'indicator': 'line',
    'iconSize': 30,
    'padding': 9,
    'gap': 4,
    'magnify': false,
    'opacity': 0.85,
    'highlight': true,
  },
);

/// Compact 48px bottom taskbar preset with centered Start, Search pill,
/// Task View, apps, overflow tray chevron, quick settings pill, and 2-line
/// stacked clock.
final ShellPreset kTaskbarPreset = ShellPreset(
  id: 'taskbar',
  label: 'Compact Taskbar',
  zhLabel: 'Windows 11 任务栏',
  look: 'windows',
  barMode: 'hidden',
  dockVisible: true,
  settingsBlueprint: kTaskbarSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'collapseItems': true,
    'trayFold': 'popover',
    'trayChevronStyle': 'autoEdge',
    'trayPopoutOnAttention': true,
  }),
  dock: const <String, Object?>{
    'leading': <String>[
      'taskbar.widgets_button',
      'dock.flex',
      'dock.launcher',
      'taskbar.search_pill',
      'taskbar.task_view',
    ],
    'trailing': <String>[
      'status.tray',
      'taskbar.ime',
      'taskbar.quick_pill',
      'taskbar.clock_stacked',
      'taskbar.show_desktop',
    ],
    'shape': 'bar',
    'align': 'center',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Compact bottom taskbar shell manifest (`id: 'taskbar'`).
final ShellManifest taskbarShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'taskbar',
  name: 'Compact Taskbar',
  zhName: '紧凑底部任务栏',
  look: 'windows',
  fallbackManifestId: 'mac',
  settingsBlueprint: kTaskbarSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: kTaskbarDesktopIconsPolicy,
  defaults: const <String, Object?>{
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'taskbar',
      barEnabled: false,
      barEdge: ShellSurfaceEdge.top,
      barThickness: 32,
      barMaterial: ShellSurfaceMaterial.blur,
      dockEdge: ShellSurfaceEdge.bottom,
      dockThickness: 48,
      dockAtomId: 'taskbar.surface',
      dockLengthMode: ShellSurfaceLengthMode.full,
      dockReserveWorkArea: true,
      dockAutoHide: ShellAutoHideMode.never,
      dockMaterial: ShellSurfaceMaterial.blur,
      dockCornerRadius: 0,
      dockPadding: 0,
      dockEdgeAttachment: ShellEdgeAttachment.bottomEdge,
    ).where(
      (s) =>
          s.slot != 'primaryOsd' &&
          s.slot != 'launchpad' &&
          s.slot != 'omniLauncher',
    ),
    const ShellSurfaceSpec(
      id: 'windows.osd',
      slot: 'primaryOsd',
      role: ShellSurfaceRole.osd,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: ShellOutputSelector(scope: ShellOutputScope.active),
      placement: ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.fullScreen,
      ),
      lifecycle: ShellSurfaceLifecycleSpec(
        clickThrough: true,
        hideOnFullscreen: false,
      ),
      chrome: ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
      ),
      root: KitModNode(
        id: 'win_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'fluent.osd',
      ),
    ),
    ShellSurfaceSpec(
      id: 'windows.start_menu',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomCenter,
        width: 640,
        maxHeight: 688,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 8,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{'fixedAnchor': true},
      root: const KitModNode(
        id: 'win_start_root',
        kind: KitModNodeKind.atom,
        atomId: 'start.menu',
        atomOptions: <String, Object?>{
          'columns': 6,
          'pinnedRows': 3,
          'recommendedLimit': 6,
          'showSearch': true,
          'showRecommended': true,
          'showPowerFooter': true,
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'windows.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomCenter,
        width: 640,
        maxHeight: 688,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 8,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'win_omni_root',
        kind: KitModNodeKind.atom,
        atomId: 'start.menu',
        atomOptions: <String, Object?>{
          'columns': 6,
          'pinnedRows': 3,
          'recommendedLimit': 6,
          'showSearch': true,
          'showRecommended': true,
          'showPowerFooter': true,
          'autoFocusSearch': true,
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'windows.winx_menu',
      slot: 'launcherContextMenu',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomCenter,
        width: 242,
        maxHeight: 540,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 10, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 8,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'anchorToTrigger': true,
      },
      root: const KitModNode(
        id: 'win_winx_root',
        kind: KitModNodeKind.atom,
        atomId: 'start.winx_menu',
      ),
    ),
    ShellSurfaceSpec(
      id: 'windows.widgets_board',
      slot: 'widgetsPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.leftFullHeight,
        width: 440,
        maxHeight: 740,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 8,
        padding: 16,
        motion: 'edgeSlide',
        edgeAttachment: ShellEdgeAttachment.leftEdge,
      ),
      config: const <String, Object?>{'fixedAnchor': true},
      root: const KitModNode(
        id: 'win_widgets_root',
        kind: KitModNodeKind.atom,
        atomId: 'fluent.widgets_board',
      ),
    ),
    ShellSurfaceSpec(
      id: 'windows.quick_settings',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomTrailing,
        width: 360,
        maxHeight: 620,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 8,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'fullBleedSubpages': true,
        'showSubpageHeader': false,
        'subpageTransition': 'slide',
      },
      subpages: _windowsQuickSettingsSubpages(),
      root: KitModNode(
        id: 'win_cc_root',
        kind: KitModNodeKind.column,
        gap: 0,
        align: 'stretch',
        // Authentic Windows 11 23H2/24H2 Quick Settings compact height:
        // 3x2 action tiles + brightness & volume sliders + 48px battery footer.
        height: 368,
        children: <KitModNode>[
          KitModNode(
            id: 'win_cc_body',
            kind: KitModNodeKind.scroll,
            padding: 18,
            gap: 18,
            align: 'stretch',
            flex: 1,
            children: <KitModNode>[
              editableCcTileGridNode(
                id: 'win_cc_grid',
                tileSkin: 'fluent',
                layoutScope: 'windows',
                columns: 3,
                gap: 12,
                cellHeight: 68.0,
                paginated: true,
                maxItemsPerPage: 6,
                // Authentic Windows 11 23H2/24H2 default: one 3x2 page of six
                // quick actions. Extra actions are added from Edit mode, which
                // paginates six per page.
                defaultControls: const <String>[
                  'wifi',
                  'bluetooth',
                  'airplane',
                  'night',
                  'focus',
                  'powermode',
                ],
                defaultTileSizes: const <String>[
                  'wifi:1x1',
                  'bluetooth:1x1',
                  'airplane:1x1',
                  'night:1x1',
                  'focus:1x1',
                  'powermode:1x1',
                ],
              ),
              const KitModNode(
                id: 'win_cc_sliders',
                kind: KitModNodeKind.atom,
                atomId: 'qs.fluent_sliders',
                atomOptions: <String, Object?>{
                  'showBrightness': true,
                  'showVolume': true,
                },
              ),
              const KitModNode(
                id: 'win_cc_media',
                kind: KitModNodeKind.atom,
                atomId: 'media.player',
                visibleWhen: 'media.playing == true',
              ),
            ],
          ),
          const KitModNode(
            id: 'win_cc_footer',
            kind: KitModNodeKind.atom,
            atomId: 'qs.battery_footer',
          ),
        ],
      ),
    ),
    const ShellSurfaceSpec(
      id: 'windows.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: ShellOutputSelector(scope: ShellOutputScope.active),
      placement: ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomTrailing,
        width: 368,
        maxHeight: 740,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 8,
        padding: 0,
        motion: 'springPop',
      ),
      config: <String, Object?>{
        'preserveFrameless': true,
        'fixedAnchor': true,
      },
      root: KitModNode(
        id: 'win_nc_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_nc_feed_card',
            kind: KitModNodeKind.card,
            radius: 8,
            padding: 16,
            glassProfile: 'blur',
            atomOptions: <String, Object?>{
              'tier': 'popover',
              'exactRadius': true,
            },
            children: <KitModNode>[
              KitModNode(
                id: 'win_nc_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': true,
                  'maxHeight': 220,
                },
              ),
            ],
          ),
          KitModNode(
            id: 'win_nc_calendar_card',
            kind: KitModNodeKind.card,
            radius: 8,
            padding: 0,
            glassProfile: 'blur',
            atomOptions: <String, Object?>{
              'tier': 'popover',
              'exactRadius': true,
              'bleed': true,
            },
            children: <KitModNode>[
              KitModNode(
                id: 'win_nc_calendar_focus',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.focus_card',
                atomOptions: <String, Object?>{
                  'showAgenda': true,
                  'showFocusBar': true,
                },
              ),
            ],
          ),
        ],
      ),
    ),
  ],
);

Map<String, ShellPanelSubpageSpec> _windowsQuickSettingsSubpages() {
  final base = Map<String, ShellPanelSubpageSpec>.of(
    standardShellSubpages('win'),
  );
  const soundSpec = ShellPanelSubpageSpec(
    id: 'sound',
    title: 'Select a sound output',
    zhTitle: '选择声音输出',
    root: KitModNode(
      id: 'win_sub_audio_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.sound_subpage',
    ),
  );
  const powerSpec = ShellPanelSubpageSpec(
    id: 'powermode',
    title: 'Power mode',
    zhTitle: '电源模式',
    root: KitModNode(
      id: 'win_sub_power_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.power_subpage',
    ),
  );
  base['wifi'] = const ShellPanelSubpageSpec(
    id: 'wifi',
    title: 'Wi-Fi',
    zhTitle: 'Wi-Fi',
    root: KitModNode(
      id: 'win_sub_wifi_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.wifi_subpage',
    ),
  );
  base['bluetooth'] = const ShellPanelSubpageSpec(
    id: 'bluetooth',
    title: 'Bluetooth',
    zhTitle: '蓝牙',
    root: KitModNode(
      id: 'win_sub_bt_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.bluetooth_subpage',
    ),
  );
  base['sound'] = soundSpec;
  base['audio'] = soundSpec;
  base['powermode'] = powerSpec;
  base['power'] = powerSpec;
  base['battery'] = powerSpec;
  base['display'] = const ShellPanelSubpageSpec(
    id: 'display',
    title: 'Display & Night light',
    zhTitle: '显示与夜览',
    root: KitModNode(
      id: 'win_sub_display_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.display_subpage',
    ),
  );
  base['focus'] = const ShellPanelSubpageSpec(
    id: 'focus',
    title: 'Focus & Do not disturb',
    zhTitle: '专注与勿扰',
    root: KitModNode(
      id: 'win_sub_focus_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.focus_subpage',
    ),
  );
  base['media'] = const ShellPanelSubpageSpec(
    id: 'media',
    title: 'Now Playing',
    zhTitle: '正在播放',
    root: KitModNode(
      id: 'win_sub_media_fluent',
      kind: KitModNodeKind.atom,
      atomId: 'fluent.media_subpage',
    ),
  );
  return base;
}

