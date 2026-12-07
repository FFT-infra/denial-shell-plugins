/// Pure-Dart `ShellManifest` v1 registry entry point covering all 15 built-in
/// shell archetypes (`mac`, `denial`, `dms`, `noctalia`, `caelestia`, `windows`,
/// `gnome`, `plasma`, `cosmic`, `cutefish`, `hyprpanel`, `omarchy`, `axshell`,
/// `clavis`, `material`) with both Control Centre (`primaryPanel`) and
/// Notification Centre (`notificationPanel`) surfaces.
library;

import 'desktop_shell_manifests.dart';
import 'mac_shell_manifest.dart';
import 'mod_schema.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_surface_manifest.dart';
import 'tiling_shell_manifests.dart';

export 'desktop_shell_manifests.dart';
export 'mac_shell_manifest.dart';
export 'shell_manifest_subpages.dart';
export 'tiling_shell_manifests.dart';

bool _coreManifestsRegistered = false;

/// Registers all 15 built-in declarative [ShellManifest] records and preset
/// aliases into [shellManifestRegistry]. Safe to call multiple times.
void registerCoreShellManifests() {
  if (_coreManifestsRegistered) return;
  _coreManifestsRegistered = true;
  shellManifestRegistry
    ..registerBuiltin(macShellManifest)
    ..registerBuiltin(denialShellManifest)
    ..registerBuiltin(dmsShellManifest)
    ..registerBuiltin(noctaliaShellManifest)
    ..registerBuiltin(caelestiaShellManifest)
    ..registerBuiltin(windowsShellManifest)
    ..registerBuiltin(gnomeShellManifest)
    ..registerBuiltin(plasmaShellManifest)
    ..registerBuiltin(cosmicShellManifest)
    ..registerBuiltin(cutefishShellManifest)
    ..registerBuiltin(hyprpanelShellManifest)
    ..registerBuiltin(omarchyShellManifest)
    ..registerBuiltin(axshellShellManifest)
    ..registerBuiltin(clavisShellManifest)
    ..registerBuiltin(materialShellManifest)
    ..registerAlias('macos', 'mac')
    ..registerAlias('segments', 'mac')
    ..registerAlias('compact', 'mac')
    ..registerAlias('unified', 'mac')
    ..registerAlias('tablet', 'mac')
    ..registerAlias('blank', 'mac')
    ..registerAlias('taskbar', 'windows')
    ..loadPersistedOverrides();
}

/// DMS (DankMaterialShell) `ShellManifest` v1: top-center wide 3-column Bento
/// dashboard (`780px`) with single header, zero duplicate footer, and live
/// Wallpaper HCT M3 theming.
final ShellManifest dmsShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'dms',
  name: 'DMS',
  zhName: 'DMS 仪表盘',
  look: 'dms',
  fallbackManifestId: 'mac',
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('dms', barMaterial: ShellSurfaceMaterial.solid),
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
      root: const KitModNode(
        id: 'dms_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'dms_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'dms_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.dms_tab',
            atomOptions: <String, Object?>{'acceptExtensionDashTabs': true},
            children: <KitModNode>[
              KitModNode(
                id: 'dms_tab_overview',
                kind: KitModNodeKind.row,
                text: 'Overview',
                zhText: '概览',
                gap: 10,
                align: 'start',
                children: <KitModNode>[
                  KitModNode(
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
                      KitModNode(
                        id: 'dms_toggles',
                        kind: KitModNodeKind.grid,
                        columns: 2,
                        gap: 8,
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_wifi',
                            kind: KitModNodeKind.atom,
                            atomId: 'wifi.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_bt',
                            kind: KitModNodeKind.atom,
                            atomId: 'bluetooth.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_focus',
                            kind: KitModNodeKind.atom,
                            atomId: 'focus.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_night',
                            kind: KitModNodeKind.atom,
                            atomId: 'nightlight.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                        ],
                      ),
                      KitModNode(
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
                      KitModNode(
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
                  KitModNode(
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
              KitModNode(
                id: 'dms_tab_monitor',
                kind: KitModNodeKind.column,
                text: 'Monitor',
                zhText: '系统监测',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_vitals_full',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                ],
              ),
              KitModNode(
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

/// Noctalia `ShellManifest` v1: 4-corner `ScreenCorners` bezel + trailing
/// full-height edge-attached drawer (`396px`) with live Wallpaper HCT palette.
final ShellManifest noctaliaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'noctalia',
  name: 'Noctalia',
  zhName: 'Noctalia',
  look: 'noctalia',
  fallbackManifestId: 'mac',
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(
    enabled: true,
    radius: 18,
    colorArgb: 0xff000000,
    opacity: 1.0,
    outputs: ShellOutputSelector(scope: ShellOutputScope.all),
  ),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('noctalia', barMaterial: ShellSurfaceMaterial.solid),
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
        material: ShellSurfaceMaterial.solid,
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
      root: const KitModNode(
        id: 'noctalia_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'noctalia_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'noctalia_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.noctalia_tab',
            atomOptions: <String, Object?>{'acceptExtensionDashTabs': true},
            children: <KitModNode>[
              KitModNode(
                id: 'noctalia_tab_control',
                kind: KitModNodeKind.column,
                text: 'Controls',
                zhText: '控制',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_toggles',
                    kind: KitModNodeKind.grid,
                    columns: 2,
                    gap: 8,
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_wifi',
                        kind: KitModNodeKind.atom,
                        atomId: 'wifi.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_bt',
                        kind: KitModNodeKind.atom,
                        atomId: 'bluetooth.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_focus',
                        kind: KitModNodeKind.atom,
                        atomId: 'focus.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_night',
                        kind: KitModNodeKind.atom,
                        atomId: 'nightlight.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_power',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                  KitModNode(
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
                  KitModNode(
                    id: 'noctalia_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                  KitModNode(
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
              KitModNode(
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
                    id: 'noctalia_spectrum',
                    kind: KitModNodeKind.atom,
                    atomId: 'audio.spectrum',
                  ),
                ],
              ),
              KitModNode(
                id: 'noctalia_tab_system',
                kind: KitModNodeKind.column,
                text: 'System',
                zhText: '系统',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_vitals',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                  KitModNode(
                    id: 'noctalia_notifs',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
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

/// Caelestia `ShellManifest` v1: 4-corner `ScreenCorners` bezel + leading
/// full-height edge-attached drawer (`404px`) beside the left rail.
final ShellManifest caelestiaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'caelestia',
  name: 'Caelestia',
  zhName: 'Caelestia',
  look: 'caelestia',
  fallbackManifestId: 'mac',
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  screenCorners: const ShellScreenCornersSpec(
    enabled: true,
    radius: 20,
    colorArgb: 0xff000000,
    opacity: 1.0,
    outputs: ShellOutputSelector(scope: ShellOutputScope.all),
  ),
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'caelestia',
      barEdge: ShellSurfaceEdge.left,
      barThickness: 42,
      barMaterial: ShellSurfaceMaterial.solid,
    ),
    ShellSurfaceSpec(
      id: 'caelestia.drawer',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.drawer,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.leftFullHeight,
        width: 404,
        insets: ShellSurfaceInsets(top: 0, right: 16, bottom: 0, left: 0),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 20,
        padding: 16,
        edgeAttachment: ShellEdgeAttachment.leftEdge,
        motion: 'edgeSlide',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'subpageTransition': 'slide',
      },
      subpages: standardShellSubpages('caelestia'),
      root: const KitModNode(
        id: 'caelestia_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'caelestia_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'caelestia_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.caelestia_tab',
            atomOptions: <String, Object?>{'acceptExtensionDashTabs': true},
            children: <KitModNode>[
              KitModNode(
                id: 'caelestia_tab_dash',
                kind: KitModNodeKind.column,
                text: 'Dashboard',
                zhText: '仪表盘',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_toggles',
                    kind: KitModNodeKind.grid,
                    columns: 2,
                    gap: 8,
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_wifi',
                        kind: KitModNodeKind.atom,
                        atomId: 'wifi.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_bt',
                        kind: KitModNodeKind.atom,
                        atomId: 'bluetooth.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_focus',
                        kind: KitModNodeKind.atom,
                        atomId: 'focus.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_night',
                        kind: KitModNodeKind.atom,
                        atomId: 'nightlight.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_power',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                  KitModNode(
                    id: 'caelestia_sliders',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    gap: 8,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_vol',
                        kind: KitModNodeKind.atom,
                        atomId: 'audio.slider',
                      ),
                      KitModNode(
                        id: 'caelestia_bright',
                        kind: KitModNodeKind.atom,
                        atomId: 'display.slider',
                      ),
                    ],
                  ),
                  KitModNode(
                    id: 'caelestia_vitals',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.strip',
                  ),
                  KitModNode(
                    id: 'caelestia_calendar_card',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_calendar',
                        kind: KitModNodeKind.atom,
                        atomId: 'calendar.month',
                      ),
                    ],
                  ),
                ],
              ),
              KitModNode(
                id: 'caelestia_tab_media',
                kind: KitModNodeKind.column,
                text: 'Media',
                zhText: '媒体',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_media',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.player',
                  ),
                  KitModNode(
                    id: 'caelestia_spectrum',
                    kind: KitModNodeKind.atom,
                    atomId: 'audio.spectrum',
                  ),
                  KitModNode(
                    id: 'caelestia_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                ],
              ),
              KitModNode(
                id: 'caelestia_tab_sys',
                kind: KitModNodeKind.column,
                text: 'System',
                zhText: '系统',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_vitals_full',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                  KitModNode(
                    id: 'caelestia_clip',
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
      id: 'caelestia.notifications',
      prefix: 'caelestia',
      anchor: ShellSurfaceAnchor.rightFullHeight,
      width: 392,
      cornerRadius: 20,
      material: ShellSurfaceMaterial.solid,
      includeWeather: true,
    ),
  ],
);
