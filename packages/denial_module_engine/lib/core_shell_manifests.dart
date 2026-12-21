/// Pure-Dart `ShellManifest` v1 registry entry point covering the 4 curated
/// flagship shell profiles (`mac`, `capsule`, `material`, `taskbar`) built on a
/// single parameterized declarative engine, with transparent migration aliases
/// for all retired legacy preset IDs.
library;

import 'desktop_shell_manifests.dart';
import 'mac_shell_manifest.dart';
import 'mod_schema.dart';
import 'preset_settings_blueprints.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_surface_manifest.dart';

export 'desktop_shell_manifests.dart';
export 'mac_shell_manifest.dart';
export 'shell_manifest_subpages.dart';

bool _coreManifestsRegistered = false;

/// Registers the 5 curated flagship [ShellManifest] profiles (`mac`, `taskbar`,
/// `omarchy`, `capsule`, `material`) and legacy migration aliases into
/// [shellManifestRegistry]. Safe to call multiple times.
void registerCoreShellManifests() {
  if (_coreManifestsRegistered) return;
  _coreManifestsRegistered = true;
  shellManifestRegistry
    ..registerBuiltin(macShellManifest)
    ..registerBuiltin(taskbarShellManifest)
    ..registerBuiltin(gnomeShellManifest)
    ..registerBuiltin(plasmaShellManifest)
    ..registerBuiltin(cosmicShellManifest)
    ..registerBuiltin(omarchyShellManifest)
    ..registerBuiltin(capsuleShellManifest)
    ..registerBuiltin(materialShellManifest)
    // Legacy migration aliases -> 8 flagship profiles
    ..registerAlias('dux', 'material')
    ..registerAlias('macos', 'mac')
    ..registerAlias('denial', 'mac')
    ..registerAlias('segments', 'mac')
    ..registerAlias('compact', 'mac')
    ..registerAlias('unified', 'mac')
    ..registerAlias('tablet', 'mac')
    ..registerAlias('blank', 'mac')
    ..registerAlias('cutefish', 'mac')
    ..registerAlias('noctalia', 'capsule')
    ..registerAlias('caelestia', 'capsule')
    ..registerAlias('hyprpanel', 'capsule')
    ..registerAlias('axshell', 'capsule')
    ..registerAlias('clavis', 'capsule')
    ..registerAlias('dms', 'material')
    ..registerAlias('windows', 'taskbar')
    ..loadPersistedOverrides();
}

/// Dux Shell `ShellManifest` v1 (`id: 'material'`, aliases `'dms'`, `'dux'`):
/// 1:1 source translation of `dux-shell` (`DBar` independent dark frosted pill
/// widgets, `ControlCenter`, `DDash`, `PowerMenu`, `Notepad`, `ProcessList`,
/// and `KitWindowFrameSpec.niri` yellow-to-cyan gradient focus border).
final ShellManifest materialShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'material',
  name: 'Dux Shell',
  zhName: 'Dux Shell',
  look: 'dms',
  fallbackManifestId: 'mac',
  settingsBlueprint: kDmsSettingsBlueprint,
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'material.topbar',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.top,
        order: 0,
        thickness: 40,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: true,
        autoHide: ShellAutoHideMode.never,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.topEdge,
        motion: 'subtle',
      ),
      root: const KitModNode(
        id: 'dux_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'bar.pills',
        atomOptions: <String, Object?>{
          'style': 'pills',
          'pillHeight': 28.0,
          'topMargin': 8.0,
          'horizontalMargin': 10.0,
          'pillGap': 8.0,
          'borderless': true,
          'frostOpacity': 0.78,
          'blurSigma': 12.0,
          'launcherIcon': 'distro',
          'workspaceStyle': 'pills',
          'focusedShowIcon': true,
          'focusedShowChevron': false,
          'clockShowSeconds': true,
          'clockShowDate': true,
          'leftWidgets': <String>['launcher', 'workspaces', 'focusedWindow'],
          'centerWidgets': <String>['clock', 'notepad'],
          'rightWidgets': <String>[
            'tray',
            'clipboard',
            'systemMonitor',
            'notifications',
            'battery',
            'controlCenter',
            'power',
          ],
        },
      ),
    ),
    ...standardChromeSurfaces(
      'material',
      barEnabled: false,
      barThickness: 40,
      barMaterial: ShellSurfaceMaterial.blur,
      barRadius: 18,
    ).where((s) => s.slot != 'primaryBar' && s.slot != 'primaryOsd'),
    ShellSurfaceSpec(
      id: 'dux.osd',
      slot: 'primaryOsd',
      role: ShellSurfaceRole.osd,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 1,
        maxHeight: 1,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        clickThrough: true,
        dismissOnOutsideTap: false,
        hideOnFullscreen: false,
        reserveWorkArea: false,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
      ),
      root: const KitModNode(
        id: 'dux_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'osd.capsule',
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 454,
        maxHeight: 760,
        insets: ShellSurfaceInsets(top: 6, left: 12, right: 8, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 22,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
      },
      subpages: standardShellSubpages('dms'),
      root: const KitModNode(
        id: 'dux_cc_root',
        kind: KitModNodeKind.atom,
        atomId: 'panel.tile_grid_2d',
        atomOptions: <String, Object?>{
          'columns': 7,
          'tiles': <String>[
            'wifi',
            'bluetooth',
            'audioOutput',
            'audioInput',
            'airplaneMode',
            'diskUsage',
            'doNotDisturb',
            'idleInhibitor',
            'nightMode',
            'darkMode',
          ],
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 400,
        maxHeight: 620,
        insets: ShellSurfaceInsets(top: 6, left: 12, right: 8, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 22,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
      },
      root: const KitModNode(
        id: 'dux_nc_root',
        kind: KitModNodeKind.atom,
        atomId: 'panel.notifications_grouped',
      ),
    ),
  ],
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


