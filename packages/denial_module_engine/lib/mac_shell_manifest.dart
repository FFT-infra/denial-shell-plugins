/// Pure-Dart `ShellManifest` v1 definitions for `mac` (macOS Tahoe Liquid Glass)
/// and `denial` single-core Control Centre + Notification Centre surfaces.
///
/// Both shells run 100% through [DeclarativePanelHost], [KitModNodeKind.tileGrid],
/// `tileMorph` subpage transitions, `convexInteractive` liquid glass tiles,
/// `edgeSlide` velocity-continuing drawers, and `notifications.stack` with zero
/// Dart widget-builder closures or legacy panel subclasses.
library;

import 'mod_schema.dart';
import 'preset_settings_blueprints.dart';
import 'shell_manifest_chrome.dart';
import 'shell_manifest_subpages.dart';
import 'shell_surface_manifest.dart';

KitModNode _ccTileNode(
  String tileId, {
  required int w,
  required int h,
  List<String>? supportedSizes,
}) => KitModNode(
  id: tileId,
  kind: KitModNodeKind.atom,
  atomId: 'cc.tile',
  atomOptions: <String, Object?>{
    'tileId': tileId,
    'w': w,
    'h': h,
    if (supportedSizes != null) 'supportedSizes': supportedSizes,
  },
);

ShellSurfaceSpec _buildFloatingControlCenter({
  required String id,
  required String prefix,
}) => ShellSurfaceSpec(
  id: id,
  slot: 'primaryPanel',
  role: ShellSurfaceRole.panel,
  layer: ShellSurfaceLayerSpec.overlay,
  outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
  placement: const ShellSurfacePlacementSpec.anchor(
    anchor: ShellSurfaceAnchor.topTrailing,
    width: 320,
    maxHeight: 780,
    insets: ShellSurfaceInsets(top: 6, right: 10, bottom: 16, left: 16),
  ),
  lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
  chrome: const ShellSurfaceChromeSpec(
    material: ShellSurfaceMaterial.frameless,
    cornerRadius: 24,
    padding: 6,
    motion: 'springPop',
  ),
  config: const <String, Object?>{
    'subpageTransition': 'tileMorph',
    'subpageMaterial': 'convexGlass',
    'highContrastDarkGlass': true,
    'popSubpageOnOutsideTap': false,
    'subpageOutsideEdgeBuffer': 20.0,
    'hideSubpageBackButton': true,
  },
  subpages: standardShellSubpages(prefix),
  root: KitModNode(
    id: '${prefix}_cc_root',
    kind: KitModNodeKind.column,
    gap: 12,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: '${prefix}_cc_privacy',
        kind: KitModNodeKind.atom,
        atomId: 'privacy.banner',
      ),
      KitModNode(
        id: '${prefix}_cc_grid',
        kind: KitModNodeKind.tileGrid,
        columns: 4,
        gap: 12,
        atomOptions: <String, Object?>{
          'binding': 'controls',
          'layoutScope': prefix,
          'paginated': true,
          'cellHeight': 64.0,
          'editable': true,
          'showEntrance': true,
          'tileSkin': 'liquidGlass',
          'showEditFooter': false,
        },
        children: <KitModNode>[
          _ccTileNode(
            'wifi',
            w: 2,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'bluetooth',
            w: 2,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'focus',
            w: 2,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'dark',
            w: 1,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'night',
            w: 1,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'screenshot',
            w: 1,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'power',
            w: 1,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode(
            'recording',
            w: 2,
            h: 1,
            supportedSizes: const <String>['1x1', '2x1'],
          ),
          _ccTileNode('media', w: 2, h: 2),
          _ccTileNode('display', w: 4, h: 1),
          _ccTileNode('sound', w: 4, h: 1),
        ],
      ),
      KitModNode(
        id: '${prefix}_cc_footer',
        kind: KitModNodeKind.atom,
        atomId: 'cc.edit_footer',
      ),
    ],
  ),
);

ShellSurfaceSpec _buildFloatingNotificationCenter({
  required String id,
  required String prefix,
}) => ShellSurfaceSpec(
  id: id,
  slot: 'notificationPanel',
  role: ShellSurfaceRole.drawer,
  layer: ShellSurfaceLayerSpec.overlay,
  outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
  placement: const ShellSurfacePlacementSpec.anchor(
    anchor: ShellSurfaceAnchor.rightFullHeight,
    width: 344,
    insets: ShellSurfaceInsets(top: 10, right: 16, bottom: 16, left: 12),
  ),
  lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
  chrome: const ShellSurfaceChromeSpec(
    material: ShellSurfaceMaterial.frameless,
    cornerRadius: 22,
    padding: 0,
    edgeAttachment: ShellEdgeAttachment.rightEdge,
    scrimOpacity: 0.36,
    motion: 'edgeSlide',
  ),
  config: const <String, Object?>{
    'edgeScrim': true,
    'deferHeavyChildren': true,
  },
  root: KitModNode(
    id: '${prefix}_nc_root',
    kind: KitModNodeKind.column,
    gap: 12,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: '${prefix}_nc_header',
        kind: KitModNodeKind.atom,
        atomId: 'nc.header',
        atomOptions: const <String, Object?>{'framed': false},
      ),
      KitModNode(
        id: '${prefix}_nc_stack',
        kind: KitModNodeKind.atom,
        atomId: 'notifications.stack',
        atomOptions: const <String, Object?>{
          'showHeader': false,
          'groupByApp': true,
          'framed': false,
        },
      ),
      KitModNode(
        id: '${prefix}_nc_widgets',
        kind: KitModNodeKind.tileGrid,
        columns: 2,
        gap: 12,
        atomOptions: const <String, Object?>{
          'binding': 'widgets',
          'editable': true,
          'showEntrance': false,
        },
        children: const <KitModNode>[
          KitModNode(
            id: 'calendar',
            kind: KitModNodeKind.atom,
            atomId: 'nc.widget_card',
            atomOptions: <String, Object?>{'widgetId': 'calendar', 'w': 2, 'h': 1},
          ),
          KitModNode(
            id: 'worldclock',
            kind: KitModNodeKind.atom,
            atomId: 'nc.widget_card',
            atomOptions: <String, Object?>{
              'widgetId': 'worldclock',
              'w': 2,
              'h': 1,
            },
          ),
        ],
      ),
      KitModNode(
        id: '${prefix}_nc_footer',
        kind: KitModNodeKind.atom,
        atomId: 'nc.footer',
        atomOptions: const <String, Object?>{'framed': false},
      ),
    ],
  ),
);

/// Canonical macOS Tahoe Liquid Glass `ShellManifest` v1 (`id: 'mac'`, aliased
/// as `'macos'`, `'segments'`, `'compact'`, `'unified'`, `'tablet'`, `'blank'`).
final ShellManifest macShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'mac',
  name: 'macOS',
  zhName: 'macOS 液态玻璃',
  look: 'mac',
  fallbackManifestId: 'mac',
  settingsBlueprint: kMacSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'mac',
      barEdge: ShellSurfaceEdge.top,
      barThickness: 28,
      barMaterial: ShellSurfaceMaterial.wallpaperAdaptive,
      includeIsland: true,
    ),
    _buildFloatingControlCenter(id: 'mac.control_center', prefix: 'mac'),
    _buildFloatingNotificationCenter(
      id: 'mac.notification_center',
      prefix: 'mac',
    ),
  ],
);

/// Native Denial shell manifest (`id: 'denial'`) sharing the floating Liquid
/// Glass Control Centre and edge-slide Notification Centre single-core engine.
final ShellManifest denialShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'denial',
  name: 'Denial',
  zhName: 'Denial 桌面',
  look: 'denial',
  fallbackManifestId: 'mac',
  settingsBlueprint: kDenialSettingsBlueprint,
  surfaces: <ShellSurfaceSpec>[
    ...standardChromeSurfaces(
      'denial',
      barEdge: ShellSurfaceEdge.top,
      barThickness: 28,
      barMaterial: ShellSurfaceMaterial.wallpaperAdaptive,
      includeIsland: true,
    ),
    _buildFloatingControlCenter(id: 'denial.control_center', prefix: 'denial'),
    _buildFloatingNotificationCenter(
      id: 'denial.notification_center',
      prefix: 'denial',
    ),
  ],
);
