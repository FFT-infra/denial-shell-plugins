/// Pure-Dart `ShellManifest` v1 definitions for mainstream desktop presets:
/// `windows`, `gnome`, `plasma`, `cosmic`, and `cutefish`.
library;

import 'mod_schema.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_settings_blueprint.dart';
import 'shell_surface_manifest.dart';

KitModNode _quickGrid(
  String prefix,
  List<String> atomIds, {
  int columns = 2,
  String? tileStyle,
}) => KitModNode(
  id: '${prefix}_grid',
  kind: KitModNodeKind.grid,
  columns: columns,
  gap: 8,
  children: <KitModNode>[
    for (var i = 0; i < atomIds.length; i++)
      KitModNode(
        id: '${prefix}_q_$i',
        kind: KitModNodeKind.atom,
        atomId: atomIds[i],
        atomOptions: tileStyle == null
            ? const <String, Object?>{}
            : <String, Object?>{'style': tileStyle},
      ),
  ],
);

/// Windows 11 Fluent Start Menu, Widgets Board, Quick Settings, and split
/// 2-card Notification Center + Calendar/Focus flyout.
final ShellManifest windowsShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'windows',
  name: 'Windows 11',
  zhName: 'Windows 11',
  look: 'windows',
  fallbackManifestId: 'mac',
  settingsBlueprint: kWindowsSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'windows',
      barEdge: ShellSurfaceEdge.bottom,
      barThickness: 48,
      barMaterial: ShellSurfaceMaterial.blur,
    ),
    ShellSurfaceSpec(
      id: 'windows.start_menu',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomCenter,
        width: 616,
        maxHeight: 650,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 10,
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
        anchor: ShellSurfaceAnchor.bottomLeading,
        width: 420,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 10,
        padding: 14,
        motion: 'springPop',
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
            atomId: 'vitals.strip',
            atomOptions: <String, Object?>{'detailed': true},
          ),
          KitModNode(
            id: 'win_widgets_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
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
        cornerRadius: 10,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{'fixedAnchor': true},
      subpages: standardShellSubpages('win'),
      root: const KitModNode(
        id: 'win_cc_root',
        kind: KitModNodeKind.column,
        gap: 0,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_cc_body',
            kind: KitModNodeKind.column,
            padding: 16,
            gap: 18,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'win_cc_media',
                kind: KitModNodeKind.atom,
                atomId: 'media.player',
                visibleWhen: 'media.playing == true',
              ),
              KitModNode(
                id: 'win_cc_grid',
                kind: KitModNodeKind.atom,
                atomId: 'qs.fluent_grid',
                atomOptions: <String, Object?>{
                  'columns': 3,
                  'items': <String>[
                    'wifi',
                    'bluetooth',
                    'focus',
                    'nightlight',
                    'powermode',
                    'vpn',
                  ],
                },
              ),
              KitModNode(
                id: 'win_cc_sliders',
                kind: KitModNodeKind.atom,
                atomId: 'qs.fluent_sliders',
                atomOptions: <String, Object?>{
                  'showBrightness': true,
                  'showVolume': true,
                },
              ),
            ],
          ),
          KitModNode(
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
        cornerRadius: 10,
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
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_nc_feed_card',
            kind: KitModNodeKind.card,
            radius: 10,
            padding: 14,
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
            radius: 10,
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

/// GNOME Quick Settings + centered dual-pane Notification / Calendar popover.
final ShellManifest gnomeShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'gnome',
  name: 'GNOME',
  zhName: 'GNOME',
  look: 'gnome',
  fallbackManifestId: 'mac',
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
          _quickGrid('gnome', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'powermode.toggle',
            'nightlight.toggle',
            'focus.toggle',
            'caffeine.toggle',
          ]),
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

/// KDE Plasma Control Centre + Notification / Calendar panel.
final ShellManifest plasmaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'plasma',
  name: 'KDE Plasma',
  zhName: 'KDE Plasma',
  look: 'plasma',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'plasma',
      barEdge: ShellSurfaceEdge.bottom,
      barThickness: 44,
      barMaterial: ShellSurfaceMaterial.translucent,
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
          _quickGrid('plasma', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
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

/// COSMIC desktop Control Centre + Notification popover.
final ShellManifest cosmicShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'cosmic',
  name: 'COSMIC',
  zhName: 'COSMIC',
  look: 'cosmic',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('cosmic', barMaterial: ShellSurfaceMaterial.solid),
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
        material: ShellSurfaceMaterial.solid,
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
          _quickGrid('cosmic', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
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
      width: 400,
      cornerRadius: 16,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

/// Cutefish desktop Control Centre + Notification drawer.
final ShellManifest cutefishShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'cutefish',
  name: 'Cutefish',
  zhName: 'Cutefish',
  look: 'cutefish',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'cutefish',
      barMaterial: ShellSurfaceMaterial.liquidGlass,
    ),
    ShellSurfaceSpec(
      id: 'cutefish.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 368,
        maxHeight: 660,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.liquidGlass,
        cornerRadius: 18,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('cute'),
      root: KitModNode(
        id: 'cute_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'cute_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          _quickGrid('cute', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
          const KitModNode(
            id: 'cute_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'cute_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'cute_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'cutefish.notifications',
      prefix: 'cute',
      anchor: ShellSurfaceAnchor.topTrailing,
      width: 368,
      cornerRadius: 18,
      material: ShellSurfaceMaterial.liquidGlass,
    ),
  ],
);
