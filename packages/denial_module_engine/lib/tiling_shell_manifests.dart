/// Pure-Dart `ShellManifest` v1 definitions for Linux Wayland / tiling presets:
/// `hyprpanel`, `omarchy`, `axshell`, `clavis`, and `material`.
library;

import 'mod_schema.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_surface_manifest.dart';

KitModNode _tilingGrid(String prefix, List<String> atomIds, {int cols = 2}) =>
    KitModNode(
      id: '${prefix}_grid',
      kind: KitModNodeKind.grid,
      columns: cols,
      gap: 8,
      children: <KitModNode>[
        for (var i = 0; i < atomIds.length; i++)
          KitModNode(
            id: '${prefix}_q_$i',
            kind: KitModNodeKind.atom,
            atomId: atomIds[i],
          ),
      ],
    );

/// HyprPanel dashboard Control Centre + Notification popover.
final ShellManifest hyprpanelShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'hyprpanel',
  name: 'HyprPanel',
  zhName: 'HyprPanel',
  look: 'hyprpanel',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('hyprpanel', barMaterial: ShellSurfaceMaterial.solid),
    ShellSurfaceSpec(
      id: 'hyprpanel.dashboard',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 404,
        maxHeight: 700,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 16,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('hp'),
      root: KitModNode(
        id: 'hp_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'hp_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          _tilingGrid('hp', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
          const KitModNode(
            id: 'hp_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'hp_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'hp_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.strip',
          ),
          const KitModNode(
            id: 'hp_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'hyprpanel.notifications',
      prefix: 'hp',
      anchor: ShellSurfaceAnchor.topTrailing,
      width: 384,
      cornerRadius: 16,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

/// Omarchy sharp-framed Control Centre + centered Notification / Calendar panel.
final ShellManifest omarchyShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'omarchy',
  name: 'Omarchy',
  zhName: 'Omarchy',
  look: 'omarchy',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('omarchy', barMaterial: ShellSurfaceMaterial.solid),
    ShellSurfaceSpec(
      id: 'omarchy.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 376,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 6, right: 10, bottom: 12, left: 10),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 6,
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
            atomId: 'system.header',
          ),
          _tilingGrid('omarchy', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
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
      cornerRadius: 6,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

/// Ax-Shell dashboard + Notification center.
final ShellManifest axshellShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'axshell',
  name: 'Ax-Shell',
  zhName: 'Ax-Shell',
  look: 'axshell',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'axshell',
      barMaterial: ShellSurfaceMaterial.solid,
      includeIsland: true,
    ),
    ShellSurfaceSpec(
      id: 'axshell.dashboard',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 520,
        maxHeight: 620,
        insets: ShellSurfaceInsets(top: 8, right: 16, bottom: 16, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 20,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('ax'),
      root: KitModNode(
        id: 'ax_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'ax_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          _tilingGrid('ax', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
          const KitModNode(
            id: 'ax_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'ax_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'ax_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'axshell.notifications',
      prefix: 'ax',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 440,
      cornerRadius: 20,
      material: ShellSurfaceMaterial.solid,
    ),
  ],
);

/// Clavis translucent Control Centre + edge-slide Notification drawer.
final ShellManifest clavisShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'clavis',
  name: 'Clavis',
  zhName: 'Clavis',
  look: 'clavis',
  fallbackManifestId: 'mac',
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'clavis',
      barMaterial: ShellSurfaceMaterial.wallpaperAdaptive,
    ),
    ShellSurfaceSpec(
      id: 'clavis.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 384,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.liquidGlass,
        cornerRadius: 20,
        padding: 14,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('clavis'),
      root: KitModNode(
        id: 'clavis_cc_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'clavis_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          _tilingGrid('clavis', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
          const KitModNode(
            id: 'clavis_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'clavis_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'clavis_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.strip',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'clavis.notifications',
      prefix: 'clavis',
      anchor: ShellSurfaceAnchor.rightFullHeight,
      width: 372,
      cornerRadius: 20,
      material: ShellSurfaceMaterial.liquidGlass,
      includeWeather: true,
    ),
  ],
);

/// Material You (M3) Control Centre + Notification panel with Wallpaper HCT.
final ShellManifest materialShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'material',
  name: 'Material You',
  zhName: 'Material You',
  look: 'material',
  fallbackManifestId: 'mac',
  defaults: const <String, Object?>{'paletteSource': 'wallpaperHct'},
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces('material', barMaterial: ShellSurfaceMaterial.solid),
    ShellSurfaceSpec(
      id: 'material.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 392,
        maxHeight: 700,
        insets: ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 24,
        padding: 16,
        motion: 'springPop',
      ),
      subpages: standardShellSubpages('m3'),
      root: KitModNode(
        id: 'm3_cc_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          const KitModNode(
            id: 'm3_hdr',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
          ),
          _tilingGrid('m3', const <String>[
            'wifi.toggle',
            'bluetooth.toggle',
            'focus.toggle',
            'nightlight.toggle',
            'powermode.toggle',
            'caffeine.toggle',
          ]),
          const KitModNode(
            id: 'm3_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          const KitModNode(
            id: 'm3_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          const KitModNode(
            id: 'm3_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
          const KitModNode(
            id: 'm3_cal',
            kind: KitModNodeKind.atom,
            atomId: 'calendar.month',
          ),
        ],
      ),
    ),
    buildFramedNotificationSurface(
      id: 'material.notifications',
      prefix: 'm3',
      anchor: ShellSurfaceAnchor.topCenter,
      width: 420,
      cornerRadius: 24,
      material: ShellSurfaceMaterial.solid,
      includeWeather: true,
    ),
  ],
);
