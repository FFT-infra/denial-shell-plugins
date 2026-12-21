import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:dux_shell/dux_manifest.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('dux_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('dux');
  KitLook.unregisterBuiltin('dux');
  KitWindowFrameSpec.unregisterBuiltin('niri');

  // Verify the pure-Dart manifest, look, preset, and window frame spec are
  // self-contained and register cleanly through ShellNativeExtensionContext.
  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx.registerWindowFrame(kDuxWindowFrameSpec);
  ctx.registerLook(kDuxLook);
  ctx.registerPreset(kDuxPreset);
  ctx.manifests
    ..registerBuiltin(duxShellManifest)
    ..registerAlias('dux_shell', 'dux');

  _expect(
    KitWindowFrameSpec.byId('niri')?.darkActive.borderGradient?.colors.length ==
        3,
    'Dux registers 3-stop Niri gradient focus border',
  );
  _expect(
    KitLook.builtin('dux')?.chrome?.settingsSkin == KitSettingsSkin.tonalPill,
    'Dux registers look with KitSettingsSkin.tonalPill',
  );
  _expect(
    ShellPreset.byId('dux').id == 'dux' &&
        ShellPreset.byId('dux').bar['shape'] == 'islands' &&
        ShellPreset.byId('dux').dockVisible == false,
    'Dux registers preset with islands pill bar and dock hidden by default',
  );
  final manifest = shellManifestRegistry.resolve('dux');
  _expect(
    manifest != null &&
        manifest.surfaceBySlot('primaryBar')?.root.atomId == 'bar.pills' &&
        manifest.surfaceBySlot('primaryPanel')?.root.atomId ==
            'panel.tile_grid_2d' &&
        manifest.surfaceBySlot('notificationPanel')?.root.atomId ==
            'panel.notifications_grouped' &&
        manifest.surfaceBySlot('primaryOsd')?.root.atomId == 'osd.capsule' &&
        manifest.surfaceBySlot('primaryOsd')?.placement.anchor ==
            ShellSurfaceAnchor.fullScreen,
    'Dux manifest wires bar.pills, panel.tile_grid_2d, panel.notifications_grouped, and fullScreen osd.capsule',
  );
  _expect(
    shellManifestRegistry.resolve('dux_shell')?.id == 'dux',
    'dux_shell alias resolves to dux manifest',
  );

  ShellPreset.unregisterBuiltin('dux');
  KitLook.unregisterBuiltin('dux');
  KitWindowFrameSpec.unregisterBuiltin('niri');
  stdout.writeln('dux_shell_pack_test passed');
}
