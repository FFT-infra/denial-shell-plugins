import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool cond, String msg) {
  if (!cond) {
    throw StateError('stage4f_panels_and_shortcuts_test failed: $msg');
  }
}

void _testExtensionPanelRegistryResolution() {
  const panelSurface = ShellSurfaceSpec(
    id: 'ext.panel_pack.panel.quickDrawer',
    slot: 'quickDrawer',
    role: ShellSurfaceRole.panel,
    layer: ShellSurfaceLayerSpec.aboveWindows,
    root: KitModNode(
      id: 'panel_root',
      kind: KitModNodeKind.column,
      children: <KitModNode>[
        KitModNode(id: 'lbl', kind: KitModNodeKind.text, text: 'Quick Drawer'),
      ],
    ),
  );

  final registry = ShellManifestRegistry()..registerBuiltin(macShellManifest);
  registry.setExtensionSurfaces('panel_pack', const <ShellSurfaceSpec>[
    panelSurface,
  ]);

  _expect(
    registry.resolveSurfaceForSlot('mac', 'quickDrawer')?.id ==
        'ext.panel_pack.panel.quickDrawer',
    'resolveSurfaceForSlot resolves extension panel by slot',
  );
  _expect(
    registry
            .resolveSurfaceForSlot('mac', 'ext.panel_pack.panel.quickDrawer')
            ?.slot ==
        'quickDrawer',
    'resolveSurfaceForSlot resolves extension panel by canonical id',
  );
  _expect(
    registry
            .resolveActive('mac')
            ?.surfaceById('ext.panel_pack.panel.quickDrawer') !=
        null,
    'resolveActive merges extension panel onto active manifest',
  );

  registry.setExtensionSurfaces('panel_pack', const <ShellSurfaceSpec>[]);
  _expect(
    registry.resolveSurfaceForSlot('mac', 'quickDrawer') == null &&
        registry
                .resolveActive('mac')
                ?.surfaceById('ext.panel_pack.panel.quickDrawer') ==
            null,
    'clearing extension surfaces removes mounted panel cleanly',
  );
}

void main() {
  _testExtensionPanelRegistryResolution();
  stdout.writeln('stage4f_panels_and_shortcuts_test: ALL PASSED');
}
