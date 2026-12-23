import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart' show KitMaterials;
import 'package:denial_design/kit_window_frame_spec.dart'
    show KitWindowCaptionSide;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:gnome_shell/gnome_manifest.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('gnome_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('gnome');
  KitLook.unregisterBuiltin('gnome');
  KitWindowFrameSpec.unregisterBuiltin('gnome');

  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx
    ..registerWindowFrame(kGnomeWindowFrameSpec)
    ..registerLook(kGnomeLook)
    ..registerPreset(kGnomePreset);
  ctx.manifests
    ..registerBuiltin(gnomeShellManifest)
    ..registerAlias('adwaita', 'gnome')
    ..registerAlias('gnome_shell', 'gnome');

  final look = KitLook.builtin('gnome');
  _expect(
    look != null &&
        look.id == 'gnome' &&
        look.archetype == KitShellArchetype.gnome &&
        look.materials == KitMaterials.gnome &&
        look.windowFrame?.id == 'gnome',
    'registers GNOME Adwaita look with gnome materials and window frame',
  );

  final preset = ShellPreset.byId('gnome');
  _expect(
    preset.id == 'gnome' &&
        preset.look == 'gnome' &&
        preset.zhLabel == 'GNOME Adwaita 桌面' &&
        preset.dockVisible == true &&
        preset.settingsBlueprint != null,
    'registers gnome preset with zhLabel, dockVisible, and settingsBlueprint',
  );

  final frame = KitWindowFrameSpec.byId('gnome');
  _expect(
    frame != null &&
        frame.titleBarHeight == 38.0 &&
        frame.cornerRadiusTop == 12.0 &&
        frame.buttonSide == KitWindowCaptionSide.right,
    'registers Adwaita HeaderBar window frame spec',
  );

  final resolved = shellManifestRegistry.resolve('gnome');
  _expect(resolved != null && resolved.id == 'gnome', 'resolves gnome manifest');
  _expect(
    shellManifestRegistry.resolve('adwaita')?.id == 'gnome',
    'alias adwaita resolves to gnome',
  );
  _expect(
    shellManifestRegistry.resolve('gnome_shell')?.id == 'gnome',
    'alias gnome_shell resolves to gnome',
  );

  final bar = resolved!.surfaceBySlot('primaryBar');
  final panel = resolved.surfaceBySlot('primaryPanel');
  final notif = resolved.surfaceBySlot('notificationPanel');
  final launcher = resolved.surfaceBySlot('launcherPanel');
  final osd = resolved.surfaceBySlot('primaryOsd');

  _expect(
    bar != null && bar.id == 'gnome.topbar' && bar.root.atomId == 'gnome.bar',
    'declares gnome.topbar primaryBar',
  );
  _expect(
    panel != null &&
        panel.id == 'gnome.quick_settings' &&
        panel.root.atomId == 'gnome.quick_settings',
    'declares gnome.quick_settings primaryPanel',
  );
  _expect(
    notif != null &&
        notif.id == 'gnome.notifications' &&
        notif.anchor == ShellSurfaceAnchor.topCenter &&
        notif.width == 640 &&
        notif.root.atomId == 'gnome.date_menu',
    'declares centered 640px dual-pane gnome.notifications DateMenu',
  );
  _expect(
    launcher != null &&
        launcher.id == 'gnome.launcher' &&
        launcher.root.atomId == 'gnome.overview',
    'declares gnome.launcher Activities Overview',
  );
  final omni = resolved.surfaceBySlot('omniLauncher');
  _expect(
    omni != null &&
        omni.id == 'gnome.omni_launcher' &&
        omni.root.atomId == 'gnome.overview',
    'declares gnome.omni_launcher Activities Overview for Super+Space',
  );
  _expect(
    osd != null &&
        osd.id == 'gnome.osd' &&
        osd.layer == ShellSurfaceLayerSpec.aboveWindows &&
        osd.anchor == ShellSurfaceAnchor.fullScreen &&
        osd.lifecycle.clickThrough &&
        osd.root.atomId == 'gnome.osd',
    'declares leak-free clickThrough gnome.osd in aboveWindows',
  );

  final json = resolved.toJson();
  final roundTrip = ShellManifest.fromJson(jsonDecode(jsonEncode(json)));
  _expect(
    roundTrip != null &&
        roundTrip.id == resolved.id &&
        roundTrip.surfaces.length == resolved.surfaces.length &&
        roundTrip.surfaceBySlot('primaryBar')?.root.atomId == 'gnome.bar',
    'gnome manifest JSON round-trips cleanly',
  );

  final source = File('lib/gnome_manifest.dart').readAsStringSync();
  final forbidden = RegExp(
    r'''^\s*import\s+['"](?:package:flutter|dart:ui)''',
    multiLine: true,
  );
  _expect(
    !forbidden.hasMatch(source),
    'gnome_manifest.dart has zero Flutter or dart:ui imports',
  );

  ShellPreset.unregisterBuiltin('gnome');
  KitLook.unregisterBuiltin('gnome');
  KitWindowFrameSpec.unregisterBuiltin('gnome');
  stdout.writeln('gnome_shell_pack_test passed');
}
