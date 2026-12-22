import 'dart:io';

import 'package:cosmic_shell/cosmic_manifest.dart';
import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart' show KitMaterials;
import 'package:denial_design/kit_window_frame_spec.dart'
    show KitWindowCaptionSide, KitWindowFrameSpec, KitWindowTitleAlign;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('cosmic_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('cosmic');
  KitLook.unregisterBuiltin('cosmic');
  KitWindowFrameSpec.unregisterBuiltin('cosmic');

  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx.registerWindowFrame(kCosmicWindowFrameSpec);
  ctx.registerLook(kCosmicLook);
  ctx.registerPreset(kCosmicPreset);
  ctx.manifests
    ..registerBuiltin(cosmicShellManifest)
    ..registerAlias('pop_os', 'cosmic')
    ..registerAlias('cosmic_shell', 'cosmic');

  // Look: Slate palette, palette accent, cosmic archetype, teal window frame.
  final look = KitLook.builtin('cosmic');
  _expect(
    look != null &&
        look.id == 'cosmic' &&
        look.archetype == KitShellArchetype.cosmic &&
        look.accentSource == KitAccentSource.palette &&
        look.palette?.id == 'slate' &&
        look.materials == KitMaterials.cosmic &&
        look.chrome?.cosmicSystemMenuPill == true &&
        look.chrome?.workspaceStyle == KitWorkspaceChromeStyle.cosmic,
    'COSMIC look registers Slate palette, palette accent, cosmic chrome',
  );
  _expect(
    look!.windowFrame?.id == 'cosmic' &&
        look.dock['radius'] == 16 &&
        look.dock['magnify'] == false,
    'COSMIC look carries the 16px dock with no magnification',
  );

  // Window frame: teal active outline, 8px corner radius, centered title.
  final frame = KitWindowFrameSpec.byId('cosmic');
  _expect(frame != null, 'COSMIC window frame registers');
  _expect(
    frame!.cornerRadiusTop == 8.0 &&
        frame.cornerRadiusBottom == 8.0 &&
        frame.darkActive.borderArgb == 0xFF63D0DF &&
        frame.lightActive.borderArgb == 0xFF00525A,
    'COSMIC frame uses 8px radius and teal active borders',
  );
  _expect(
    frame.titleAlign == KitWindowTitleAlign.center &&
        frame.buttonSide == KitWindowCaptionSide.right &&
        frame.buttonOrder.length == 3,
    'COSMIC frame centers the title with right compact buttons',
  );

  // Preset: id cosmic, look cosmic, dock visible, 32px flat strip bar.
  final preset = ShellPreset.byId('cosmic');
  _expect(
    preset.id == 'cosmic' &&
        preset.look == 'cosmic' &&
        preset.zhLabel == 'COSMIC 桌面' &&
        preset.dockVisible == true,
    'COSMIC preset registers with zh label and visible dock',
  );
  _expect(
    preset.bar['barHeight'] == 32 &&
        preset.bar['cornerRadius'] == 0 &&
        preset.bar['workspaceStyle'] == 'numbers' &&
        preset.bar['shape'] == 'strip',
    'COSMIC preset uses the flat 32px strip bar with number pills',
  );
  _expect(
    preset.bar['center'] is List && (preset.bar['center'] as List).contains('clock'),
    'COSMIC preset centers the clock',
  );

  // Manifest: id, look, every surface slot and atom.
  final manifest = shellManifestRegistry.resolve('cosmic');
  _expect(
    manifest != null && manifest.id == 'cosmic' && manifest.look == 'cosmic',
    'COSMIC manifest resolves with id cosmic and look cosmic',
  );
  _expect(
    manifest!.surfaceBySlot('primaryBar')?.root.atomId == 'cosmic.bar' &&
        manifest.surfaceBySlot('primaryBar')?.placement.thickness == 32 &&
        manifest.surfaceBySlot('primaryBar')?.reserveWorkArea == true,
    'primaryBar wires cosmic.bar at 32px with reserveWorkArea',
  );
  _expect(
    manifest.surfaceBySlot('primaryPanel')?.root.atomId ==
            'cosmic.applets_panel' &&
        manifest.surfaceBySlot('primaryPanel')?.placement.width == 372 &&
        manifest.surfaceBySlot('primaryPanel')?.placement.maxHeight == 660 &&
        manifest.surfaceBySlot('primaryPanel')?.anchor ==
            ShellSurfaceAnchor.topTrailing &&
        manifest.surfaceBySlot('primaryPanel')?.dismissOnOutsideTap == true,
    'primaryPanel wires the 372x660 top trailing applet panel',
  );
  _expect(
    manifest.surfaceBySlot('notificationPanel')?.root.atomId ==
            'cosmic.date_notifications' &&
        manifest.surfaceBySlot('notificationPanel')?.placement.width == 420 &&
        manifest.surfaceBySlot('notificationPanel')?.placement.maxHeight == 580,
    'notificationPanel wires the 420px date and notification popover',
  );
  _expect(
    manifest.surfaceBySlot('launcherPanel')?.root.atomId == 'cosmic.launcher' &&
        manifest.surfaceBySlot('launcherPanel')?.placement.width == 620 &&
        manifest.surfaceBySlot('launcherPanel')?.placement.maxHeight == 540,
    'launcherPanel wires the 620px application library',
  );
  _expect(
    manifest.surfaceBySlot('omniLauncher')?.id == 'cosmic.omni_launcher' &&
        manifest.surfaceBySlot('omniLauncher')?.root.atomId ==
            'cosmic.launcher' &&
        manifest.surfaceBySlot('omniLauncher')?.placement.width == 620,
    'omniLauncher wires cosmic.launcher natively',
  );
  _expect(
    manifest.surfaceBySlot('primaryOsd')?.root.atomId == 'cosmic.osd' &&
        manifest.surfaceBySlot('primaryOsd')?.placement.anchor ==
            ShellSurfaceAnchor.fullScreen &&
        manifest.surfaceBySlot('primaryOsd')?.layer ==
            ShellSurfaceLayerSpec.aboveWindows &&
        manifest.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true,
    'primaryOsd wires the fullScreen aboveWindows click-through OSD',
  );
  _expect(
    manifest.surfaceBySlot('primaryDock') != null &&
        manifest.surfaceBySlot('primaryDock')?.root.atomId == 'dock.surface',
    'standard chrome surfaces include the floating COSMIC dock',
  );
  _expect(
    manifest.surfaces
            .where((s) => s.slot == 'primaryBar')
            .length ==
        1,
    'exactly one primaryBar surface is declared',
  );

  // Aliases.
  for (final alias in const <String>['pop_os', 'cosmic_shell']) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'cosmic',
      'alias $alias resolves to the cosmic manifest',
    );
  }

  // JSON round trip.
  final json = manifest.toJson();
  final restored = ShellManifest.fromJson(json);
  _expect(
    restored != null &&
        restored.id == manifest.id &&
        restored.surfaces.length == manifest.surfaces.length &&
        restored.surfaceBySlot('primaryBar')?.root.atomId == 'cosmic.bar' &&
        restored.surfaceBySlot('primaryPanel')?.root.atomId ==
            'cosmic.applets_panel' &&
        restored.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true,
    'COSMIC manifest JSON round-trips with every surface intact',
  );

  // Pure-Dart manifest: no Flutter or dart:ui import.
  final manifestFile = File(
    '${Directory.current.path}/lib/cosmic_manifest.dart',
  );
  _expect(manifestFile.existsSync(), 'cosmic_manifest.dart exists');
  final source = manifestFile.readAsStringSync();
  final forbiddenImports = RegExp(
    r'''^\s*(?:import|export)\s+['"](?:package:flutter(?:/|['"])|dart:ui)''',
    multiLine: true,
  );
  _expect(
    !forbiddenImports.hasMatch(source) &&
        !source.contains('package:flutter') &&
        !source.contains("import 'dart:ui"),
    'cosmic_manifest.dart stays pure Dart (zero Flutter / dart:ui imports)',
  );

  ShellPreset.unregisterBuiltin('cosmic');
  KitLook.unregisterBuiltin('cosmic');
  KitWindowFrameSpec.unregisterBuiltin('cosmic');
  stdout.writeln('cosmic_shell_pack_test passed');
}
