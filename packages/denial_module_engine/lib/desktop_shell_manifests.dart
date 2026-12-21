/// Pure-Dart `ShellManifest` v1 definition for the curated Compact Taskbar
/// profile (`taskbar`): bottom 48px taskbar, centered Start menu, Quick
/// Settings, and split Notification Center + Calendar/Focus flyout.
library;

import 'mod_schema.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_settings_blueprint.dart';
import 'shell_surface_manifest.dart';

/// Compact bottom taskbar shell manifest (`id: 'taskbar'`).
final ShellManifest taskbarShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'taskbar',
  name: 'Compact Taskbar',
  zhName: '紧凑底部任务栏',
  look: 'windows',
  fallbackManifestId: 'mac',
  settingsBlueprint: kWindowsSettingsBlueprint,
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
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_widgets_clock',
            kind: KitModNodeKind.atom,
            atomId: 'clock.digital',
            atomOptions: <String, Object?>{'compact': true},
          ),
          KitModNode(
            id: 'win_widgets_weather',
            kind: KitModNodeKind.atom,
            atomId: 'weather.summary',
          ),
          KitModNode(
            id: 'win_widgets_agenda_card',
            kind: KitModNodeKind.card,
            radius: 8,
            padding: 12,
            glassProfile: 'blur',
            children: <KitModNode>[
              KitModNode(
                id: 'win_widgets_agenda',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.agenda_list',
                atomOptions: <String, Object?>{'maxItems': 5},
              ),
            ],
          ),
          KitModNode(
            id: 'win_widgets_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.graph',
            atomOptions: <String, Object?>{'showTemp': true, 'height': 62},
          ),
          KitModNode(
            id: 'win_widgets_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.waveform',
            atomOptions: <String, Object?>{
              'showWaveform': true,
              'showProgressRing': true,
            },
          ),
        ],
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
        children: <KitModNode>[
          KitModNode(
            id: 'win_cc_body',
            kind: KitModNodeKind.column,
            padding: 18,
            gap: 18,
            align: 'stretch',
            children: <KitModNode>[
              editableCcTileGridNode(
                id: 'win_cc_grid',
                tileSkin: 'fluent',
                layoutScope: 'windows',
                columns: 3,
                gap: 12,
                cellHeight: 74.0,
                paginated: false,
                maxGridHeight: 162.0,
                defaultControls: const <String>[
                  'wifi',
                  'bluetooth',
                  'airplane',
                  'focus',
                  'night',
                  'powermode',
                  'vpn',
                  'caffeine',
                  'screenshot',
                  'rotateLock',
                ],
                defaultTileSizes: const <String>[
                  'wifi:1x1',
                  'bluetooth:1x1',
                  'airplane:1x1',
                  'focus:1x1',
                  'night:1x1',
                  'powermode:1x1',
                  'vpn:1x1',
                  'caffeine:1x1',
                  'screenshot:1x1',
                  'rotateLock:1x1',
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

