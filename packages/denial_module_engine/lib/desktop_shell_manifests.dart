/// Pure-Dart `ShellManifest` v1 definitions for mainstream desktop presets:
/// `windows`, `gnome`, `plasma`, `cosmic`, and `cutefish`.
library;

import 'mod_schema.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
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

/// Windows 11 Fluent Quick Settings + Notification/Calendar flyout.
final ShellManifest windowsShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'windows',
  name: 'Windows 11',
  zhName: 'Windows 11',
  look: 'windows',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'windows',
      barEdge: ShellSurfaceEdge.bottom,
      barThickness: 44,
      barMaterial: ShellSurfaceMaterial.translucent,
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
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 10, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.translucent,
        cornerRadius: 12,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('win'),
      root: KitModNode(
        id: 'win_cc_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          _quickGrid(
            'win',
            const <String>[
              'wifi.toggle',
              'bluetooth.toggle',
              'focus.toggle',
              'nightlight.toggle',
              'powermode.toggle',
              'caffeine.toggle',
            ],
            columns: 3,
            tileStyle: 'tile',
          ),
          const KitModNode(
            id: 'win_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'win_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'win_footer',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'windows.notifications',
      prefix: 'win',
      anchor: ShellSurfaceAnchor.bottomTrailing,
      width: 368,
      cornerRadius: 12,
      material: ShellSurfaceMaterial.translucent,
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
