/// Shared pure-Dart builder for standard chrome surfaces (`bar`, `island`,
/// `dock`, `osd`) included across all 15 built-in [ShellManifest] records.
library;

import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

/// Builds the canonical `bar` (`slot: 'primaryBar'`), optional `island`
/// (`role: island`, `placement: 'barEmbedded'`), `dock` (`slot: 'primaryDock'`),
/// and `osd` (`role: osd`) surfaces for a built-in shell manifest.
List<ShellSurfaceSpec> standardChromeSurfaces(
  String prefix, {
  bool barEnabled = true,
  ShellSurfaceEdge barEdge = ShellSurfaceEdge.top,
  double barThickness = 32,
  ShellSurfaceMaterial barMaterial = ShellSurfaceMaterial.blur,
  double barRadius = 0,
  bool includeIsland = false,
  bool dockEnabled = true,
  ShellSurfaceEdge dockEdge = ShellSurfaceEdge.bottom,
  double dockThickness = 68,
  String dockAtomId = 'dock.surface',
  ShellSurfaceLengthMode dockLengthMode = ShellSurfaceLengthMode.content,
  bool dockReserveWorkArea = false,
  ShellAutoHideMode dockAutoHide = ShellAutoHideMode.smart,
  ShellSurfaceMaterial dockMaterial = ShellSurfaceMaterial.liquidGlass,
  double dockCornerRadius = 22,
  double dockPadding = 4,
  ShellEdgeAttachment dockEdgeAttachment = ShellEdgeAttachment.none,
}) {
  final barId = '$prefix.topbar';
  final edgeAttach = switch (barEdge) {
    ShellSurfaceEdge.top => ShellEdgeAttachment.topEdge,
    ShellSurfaceEdge.bottom => ShellEdgeAttachment.bottomEdge,
    ShellSurfaceEdge.left => ShellEdgeAttachment.leftEdge,
    ShellSurfaceEdge.right => ShellEdgeAttachment.rightEdge,
  };
  return <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: barId,
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: barEnabled,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: ShellSurfacePlacementSpec.edge(
        edge: barEdge,
        order: 0,
        thickness: barThickness,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: true,
        autoHide: ShellAutoHideMode.never,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: ShellSurfaceChromeSpec(
        material: barMaterial,
        cornerRadius: barRadius,
        padding: 0,
        edgeAttachment: edgeAttach,
        motion: 'subtle',
      ),
      root: KitModNode(
        id: '${prefix}_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'bar.strip',
      ),
    ),
    if (includeIsland)
      ShellSurfaceSpec(
        id: '$prefix.island',
        slot: 'primaryIsland',
        role: ShellSurfaceRole.island,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
        placement: const ShellSurfacePlacementSpec.relative(
          xNorm: 0.5,
          yNorm: 0.0,
          pivotX: 0.5,
          pivotY: 0.0,
          coordSpace: ShellCoordSpace.output,
        ),
        lifecycle: const ShellSurfaceLifecycleSpec(
          reserveWorkArea: false,
          hideOnFullscreen: true,
          showInOverview: true,
          showOnDesktop: true,
        ),
        chrome: const ShellSurfaceChromeSpec(
          material: ShellSurfaceMaterial.frameless,
          cornerRadius: 20,
          padding: 0,
          motion: 'springPop',
        ),
        config: <String, Object?>{
          'placement': 'barEmbedded',
          'hostBarId': barId,
          'skin': 'auto',
          'maxBubbles': 2,
        },
        root: KitModNode(
          id: '${prefix}_island_root',
          kind: KitModNodeKind.atom,
          atomId: 'island.host',
        ),
      ),
    ShellSurfaceSpec(
      id: '$prefix.dock',
      slot: 'primaryDock',
      role: ShellSurfaceRole.dock,
      enabled: dockEnabled,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: ShellSurfacePlacementSpec.edge(
        edge: dockEdge,
        order: 0,
        thickness: dockThickness,
        lengthMode: dockLengthMode,
      ),
      lifecycle: ShellSurfaceLifecycleSpec(
        reserveWorkArea: dockReserveWorkArea,
        autoHide: dockAutoHide,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: ShellSurfaceChromeSpec(
        material: dockMaterial,
        cornerRadius: dockCornerRadius,
        padding: dockPadding,
        edgeAttachment: dockEdgeAttachment,
        motion: 'springPop',
      ),
      root: KitModNode(
        id: '${prefix}_dock_root',
        kind: KitModNodeKind.atom,
        atomId: dockAtomId,
      ),
    ),
    ShellSurfaceSpec(
      id: '$prefix.osd',
      slot: 'primaryOsd',
      role: ShellSurfaceRole.osd,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 240,
        maxHeight: 80,
        insets: ShellSurfaceInsets(top: 10, right: 12, bottom: 10, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        clickThrough: false,
        dismissOnOutsideTap: false,
        hideOnFullscreen: false,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.liquidGlass,
        cornerRadius: 20,
        padding: 6,
        motion: 'springPop',
      ),
      root: KitModNode(
        id: '${prefix}_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'osd.watcher',
      ),
    ),
    ShellSurfaceSpec(
      id: '$prefix.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 1280,
        insets: ShellSurfaceInsets(top: 16, right: 16, bottom: 16, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 28,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
        'motionStyle': 'spotlight',
        'topFraction': 203 / 982,
        'draggable': true,
        'resizable': true,
        'rememberGeometry': true,
        'minWidth': 520.0,
        'maxWidth': 1240.0,
        'minHeight': 220.0,
        'maxHeight': 920.0,
      },
      root: KitModNode(
        id: '${prefix}_omni_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'omni.launcher',
      ),
    ),
    ShellSurfaceSpec(
      id: '$prefix.launchpad',
      slot: 'launchpad',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.fullScreen,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 0),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'edgeToEdge': true,
        'disableEditContextMenu': true,
        'motionStyle': 'launchpad',
      },
      root: KitModNode(
        id: '${prefix}_launchpad_root',
        kind: KitModNodeKind.atom,
        atomId: 'omni.launchpad',
      ),
    ),
  ];
}
