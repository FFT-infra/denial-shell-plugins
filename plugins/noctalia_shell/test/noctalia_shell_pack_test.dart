import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:noctalia_shell/noctalia_manifest.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('noctalia_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('capsule');
  KitLook.unregisterBuiltin('noctalia');
  KitWindowFrameSpec.unregisterBuiltin('capsule');

  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx.registerWindowFrame(kNoctaliaWindowFrameSpec);
  ctx.registerLook(kNoctaliaLook);
  ctx.registerPreset(kNoctaliaPreset);
  ctx.manifests
    ..registerBuiltin(noctaliaShellManifest)
    ..registerAlias('noctalia', 'capsule')
    ..registerAlias('caelestia', 'capsule')
    ..registerAlias('hyprpanel', 'capsule')
    ..registerAlias('axshell', 'capsule')
    ..registerAlias('clavis', 'capsule')
    ..registerAlias('noctalia_shell', 'capsule');

  // Look: Midnight palette, wallpaper HCT accent, noctalia archetype.
  final look = KitLook.builtin('noctalia');
  _expect(
    look != null &&
        look.id == 'noctalia' &&
        look.archetype == KitShellArchetype.noctalia &&
        look.accentSource == KitAccentSource.wallpaper &&
        look.palette?.id == 'midnight' &&
        look.materials == KitMaterials.noctalia,
    'Noctalia look registers Midnight palette with wallpaper HCT accent',
  );

  // Window frame: capsule spec with accent glow and 1px border.
  final frame = KitWindowFrameSpec.byId('capsule');
  _expect(
    frame != null && frame.borderLeft == 1.0 && frame.cornerRadiusTop > 0,
    'Noctalia registers the capsule window frame',
  );

  // Preset: id capsule, look noctalia, zh label, dock hidden.
  final preset = ShellPreset.byId('capsule');
  _expect(
    preset.id == 'capsule' &&
        preset.look == 'noctalia' &&
        preset.zhLabel == '极简悬浮胶囊' &&
        preset.dockVisible == false &&
        preset.bar['concaveEdge'] == true &&
        preset.bar['barHeight'] == 38,
    'Noctalia registers preset capsule with concave 38px bar and dock hidden',
  );

  // Manifest: id, look, all surface slots and atoms.
  final manifest = shellManifestRegistry.resolve('capsule');
  _expect(
    manifest != null && manifest.id == 'capsule' && manifest.look == 'noctalia',
    'Noctalia manifest resolves with id capsule and look noctalia',
  );
  _expect(
    manifest!.surfaceBySlot('primaryBar')?.root.atomId == 'noctalia.bar' &&
        manifest.surfaceBySlot('primaryBar')?.placement.thickness == 38 &&
        manifest.surfaceBySlot('primaryBar')?.reserveWorkArea == true,
    'primaryBar wires noctalia.bar at 38px with reserveWorkArea',
  );
  _expect(
    manifest.surfaceBySlot('primaryPanel')?.root.atomId == 'noctalia.drawer' &&
        manifest.surfaceBySlot('primaryPanel')?.placement.width == 396 &&
        manifest.surfaceBySlot('primaryPanel')?.anchor ==
            ShellSurfaceAnchor.rightFullHeight &&
        manifest.surfaceBySlot('primaryPanel')?.dismissOnOutsideTap == true,
    'primaryPanel wires the 396px right full height attached drawer',
  );
  _expect(
    manifest.surfaceBySlot('notificationPanel')?.root.atomId ==
            'noctalia.notifications' &&
        manifest.surfaceBySlot('notificationPanel')?.placement.width == 380,
    'notificationPanel wires the 380px notification drawer',
  );
  _expect(
    manifest.surfaceBySlot('launcherPanel')?.root.atomId ==
            'noctalia.launcher' &&
        manifest.surfaceBySlot('launcherPanel')?.placement.width == 580 &&
        manifest.surfaceBySlot('launcherPanel')?.placement.maxHeight == 520,
    'launcherPanel wires the 580px floating capsule launcher',
  );
  _expect(
    manifest.surfaceBySlot('omniLauncher')?.id == 'noctalia.omni_launcher' &&
        manifest.surfaceBySlot('omniLauncher')?.root.atomId ==
            'noctalia.launcher',
    'omniLauncher wires noctalia.launcher natively',
  );
  _expect(
    manifest.surfaceBySlot('primaryOsd')?.root.atomId == 'noctalia.osd' &&
        manifest.surfaceBySlot('primaryOsd')?.placement.anchor ==
            ShellSurfaceAnchor.fullScreen &&
        manifest.surfaceBySlot('primaryOsd')?.layer ==
            ShellSurfaceLayerSpec.aboveWindows &&
        manifest.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true,
    'primaryOsd wires the fullScreen aboveWindows click-through OSD',
  );

  // Standard chrome surfaces (dock for the optional floating capsule dock).
  _expect(
    manifest.surfaceBySlot('primaryDock') != null &&
        manifest.surfaceBySlot('primaryDock')?.root.atomId == 'dock.surface',
    'standard chrome surfaces include a floating capsule dock',
  );

  // Aliases.
  for (final alias in const <String>[
    'noctalia',
    'caelestia',
    'hyprpanel',
    'axshell',
    'clavis',
    'noctalia_shell',
  ]) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'capsule',
      'alias $alias resolves to the capsule manifest',
    );
  }

  // JSON round trip.
  final json = manifest.toJson();
  final restored = ShellManifest.fromJson(json);
  _expect(
    restored != null &&
        restored.id == manifest.id &&
        restored.surfaces.length == manifest.surfaces.length &&
        restored.surfaceBySlot('primaryBar')?.root.atomId == 'noctalia.bar' &&
        restored.surfaceBySlot('primaryPanel')?.root.atomId ==
            'noctalia.drawer',
    'Noctalia manifest JSON round-trips with every surface intact',
  );

  // Pure-Dart manifest: no Flutter or dart:ui import.
  final manifestFile = File(
    '${Directory.current.path}/lib/noctalia_manifest.dart',
  );
  _expect(manifestFile.existsSync(), 'noctalia_manifest.dart exists');
  final source = manifestFile.readAsStringSync();
  final forbiddenImports = RegExp(
    r'''^\s*(?:import|export)\s+['"](?:package:flutter(?:/|['"])|dart:ui)''',
    multiLine: true,
  );
  _expect(
    !forbiddenImports.hasMatch(source) &&
        !source.contains("package:flutter") &&
        !source.contains("import 'dart:ui"),
    'noctalia_manifest.dart stays pure Dart (zero Flutter / dart:ui imports)',
  );

  ShellPreset.unregisterBuiltin('capsule');
  KitLook.unregisterBuiltin('noctalia');
  KitWindowFrameSpec.unregisterBuiltin('capsule');
  stdout.writeln('noctalia_shell_pack_test passed');
}
