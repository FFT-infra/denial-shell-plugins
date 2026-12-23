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
    ..registerAlias('dux_shell', 'dux')
    ..registerAlias('material', 'dux')
    ..registerAlias('dms', 'dux');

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
            ShellSurfaceAnchor.fullScreen &&
        manifest.surfaceBySlot('notificationBanner')?.root.atomId ==
            'dux.notification_banner' &&
        manifest.surfaceBySlot('notificationBanner')?.placement.anchor ==
            ShellSurfaceAnchor.fullScreen &&
        manifest.surfaceBySlot('notificationBanner')?.lifecycle.hideOnFullscreen ==
            false,
    'Dux manifest wires bar.pills, panel.tile_grid_2d, panel.notifications_grouped, fullScreen osd.capsule, and fullScreen notificationBanner',
  );
  final dockSurface = manifest?.surfaceById('dux.dock');
  _expect(
    dockSurface != null &&
        dockSurface.slot == 'primaryDock' &&
        dockSurface.root.atomId == 'dux.dock' &&
        !dockSurface.enabled,
    'Dux manifest wires the native dux.dock atom on primaryDock (disabled by default)',
  );
  _expect(
    manifest?.surfaceBySlot('launcherPanel')?.root.atomId == 'dux.launcher' &&
        manifest?.surfaceById('dux.launcher')?.placement.width == 540,
    'Dux manifest wires the 540px dux.launcher app drawer on launcherPanel',
  );
  _expect(
    manifest?.surfaceById('dux.dash')?.root.atomId == 'dux.dash' &&
        manifest?.surfaceById('dux.dash')?.placement.anchor ==
            ShellSurfaceAnchor.topCenter,
    'Dux manifest exposes dux.dash as a top-center panel',
  );
  _expect(
    manifest?.surfaceBySlot('primaryPanel')?.placement.width == 520 &&
        manifest?.surfaceBySlot('primaryPanel')?.cornerRadius == 24,
    'Dux Control Center keeps the 520px seven-column sheet at radius 24',
  );
  _expect(
    manifest?.surfaceBySlot('omniLauncher')?.id == 'dux.omni_launcher' &&
        manifest?.surfaceBySlot('omniLauncher')?.root.atomId == 'dux.launcher',
    'Dux omniLauncher wires dux.launcher natively',
  );
  _expect(
    dockSurface?.placement.thickness == 68 &&
        dockSurface?.placement.lengthMode == ShellSurfaceLengthMode.content,
    'Dux dock is a 68px centered content-length capsule',
  );
  _expect(
    shellManifestRegistry.resolve('dux_shell')?.id == 'dux',
    'dux_shell alias resolves to dux manifest',
  );
  _expect(
    shellManifestRegistry.resolve('material')?.id == 'dux',
    'material alias resolves to dux manifest',
  );
  _expect(
    shellManifestRegistry.resolve('dms')?.id == 'dux',
    'dms alias resolves to dux manifest',
  );

  ShellPreset.unregisterBuiltin('dux');
  KitLook.unregisterBuiltin('dux');
  KitWindowFrameSpec.unregisterBuiltin('niri');
  stdout.writeln('dux_shell_pack_test passed');
}
