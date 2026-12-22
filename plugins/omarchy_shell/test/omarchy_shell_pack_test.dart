import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart' show KitMaterials;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:omarchy_shell/omarchy_manifest.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('omarchy_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('omarchy');
  KitLook.unregisterBuiltin('omarchy');
  KitWindowFrameSpec.unregisterBuiltin('omarchy');

  // The manifest library must stay pure Dart so `dart test` can run it with no
  // Flutter host.
  final flutterPrefix = 'package:' 'flutter/';
  final manifestSource = File('lib/omarchy_manifest.dart').readAsStringSync();
  _expect(
    !manifestSource.contains(flutterPrefix) &&
        !manifestSource.contains("import 'dart:ui'"),
    'omarchy_manifest.dart imports no Flutter or dart:ui',
  );

  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx.registerWindowFrame(kOmarchyWindowFrameSpec);
  ctx.registerLook(kOmarchyLook);
  ctx.registerPreset(kOmarchyPreset);
  ctx.manifests
    ..registerBuiltin(omarchyShellManifest)
    ..registerAlias('waybar', 'omarchy')
    ..registerAlias('hyprland', 'omarchy')
    ..registerAlias('omarchy_shell', 'omarchy');

  final frame = KitWindowFrameSpec.byId('omarchy');
  _expect(
    frame != null &&
        frame.borderLeft == 2 &&
        frame.borderTop == 2 &&
        frame.cornerRadiusTop == 0 &&
        frame.cornerRadiusBottom == 0 &&
        frame.activeAccentStripWidth == 3,
    'Omarchy frame is a sharp 2px tiling border with a 3px accent strip',
  );

  final look = KitLook.builtin('omarchy');
  _expect(
    look != null &&
        look.opaque &&
        look.cornerScale == 0 &&
        look.borderWidth == 2 &&
        look.palette?.id == 'tokyo-night' &&
        look.materials == KitMaterials.omarchy &&
        look.fontFamily == 'JetBrainsMono',
    'Omarchy look is opaque, square, 2px hairline, Tokyo Night, JetBrains Mono',
  );

  final preset = ShellPreset.byId('omarchy');
  _expect(
    preset.id == 'omarchy' &&
        preset.look == 'omarchy' &&
        preset.dockVisible == false &&
        preset.zhLabel == 'Omarchy 极简平铺' &&
        preset.bar['barHeight'] == 26 &&
        preset.bar['cornerRadius'] == 0 &&
        preset.bar['clockCustomFormat'] == 'EEEE HH:mm' &&
        preset.bar['workspaceStyle'] == 'numbers',
    'Omarchy preset wires the 26px square strip, numbered workspaces, and EEEE HH:mm clock',
  );

  final manifest = shellManifestRegistry.resolve('omarchy');
  _expect(manifest != null, 'omarchy manifest registers');
  final bar = manifest!.surfaceBySlot('primaryBar');
  final panel = manifest.surfaceBySlot('primaryPanel');
  final notifications = manifest.surfaceBySlot('notificationPanel');
  final launcher = manifest.surfaceBySlot('launcherPanel');
  final osd = manifest.surfaceBySlot('primaryOsd');
  _expect(
    bar?.id == 'omarchy.topbar' &&
        bar?.root.atomId == 'omarchy.bar' &&
        bar?.placement.thickness == 28 &&
        bar?.placement.edge == ShellSurfaceEdge.top &&
        bar?.reserveWorkArea == true &&
        bar?.cornerRadius == 0 &&
        bar?.root.atomOptions['stripHeight'] == 26.0,
    'Omarchy topbar is a 28px reserved top edge running the 26px omarchy.bar atom',
  );
  _expect(
    panel?.id == 'omarchy.control_center' &&
        panel?.root.atomId == 'omarchy.control_center' &&
        panel?.placement.anchor == ShellSurfaceAnchor.topTrailing &&
        panel?.placement.width == 360 &&
        panel?.placement.maxHeight == 680 &&
        panel?.dismissOnOutsideTap == true,
    'Omarchy control center is a 360x680 top-trailing panel',
  );
  _expect(
    notifications?.root.atomId == 'omarchy.notifications' &&
        notifications?.placement.anchor == ShellSurfaceAnchor.topCenter &&
        notifications?.placement.width == 380 &&
        notifications?.placement.maxHeight == 560,
    'Omarchy notifications is a 380x560 top-center panel',
  );
  _expect(
    launcher?.root.atomId == 'omarchy.menu' &&
        launcher?.placement.anchor == ShellSurfaceAnchor.center &&
        launcher?.placement.width == 560 &&
        launcher?.placement.maxHeight == 520,
    'Omarchy launcher is the 560x520 centered Walker menu',
  );
  _expect(
    manifest.surfaceBySlot('omniLauncher')?.id == 'omarchy.omni_launcher' &&
        manifest.surfaceBySlot('omniLauncher')?.root.atomId == 'omarchy.menu',
    'Omarchy omniLauncher wires omarchy.menu natively',
  );
  _expect(
    osd?.root.atomId == 'omarchy.osd' &&
        osd?.placement.anchor == ShellSurfaceAnchor.fullScreen &&
        osd?.lifecycle.clickThrough == true &&
        osd?.role == ShellSurfaceRole.osd,
    'Omarchy OSD is a full-screen click-through osd surface',
  );
  _expect(
    manifest.surfaceBySlot('primaryDock')?.root.atomId == 'dock.surface',
    'Omarchy keeps the standard dock surface while the preset hides it',
  );

  final roundTrip = ShellManifest.fromJson(manifest.toJson());
  _expect(
    roundTrip != null &&
        roundTrip.id == 'omarchy' &&
        roundTrip.surfaces.length == manifest.surfaces.length &&
        roundTrip.surfaceBySlot('primaryBar')?.root.atomId == 'omarchy.bar' &&
        roundTrip.surfaceBySlot('primaryPanel')?.placement.width == 360 &&
        roundTrip.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true,
    'Omarchy manifest survives a JSON round trip',
  );

  for (final alias in <String>['waybar', 'hyprland', 'omarchy_shell']) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'omarchy',
      '$alias alias resolves to the omarchy manifest',
    );
  }

  ShellPreset.unregisterBuiltin('omarchy');
  KitLook.unregisterBuiltin('omarchy');
  KitWindowFrameSpec.unregisterBuiltin('omarchy');
  stdout.writeln('omarchy_shell_pack_test passed');
}
