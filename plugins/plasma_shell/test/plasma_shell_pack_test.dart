import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart' show KitMaterials;
import 'package:denial_design/kit_palette.dart' show KitPalette;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:plasma_shell/plasma_manifest.dart';
import 'package:plasma_shell/src/plasma_krunner_eval.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('plasma_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('plasma');
  KitLook.unregisterBuiltin('plasma');
  KitWindowFrameSpec.unregisterBuiltin('breeze');

  // Verify the pure-Dart manifest, look, preset, and window frame spec are
  // self-contained and register cleanly through ShellNativeExtensionContext.
  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ctx.registerWindowFrame(kPlasmaWindowFrameSpec);
  ctx.registerLook(kPlasmaLook);
  ctx.registerPreset(kPlasmaPreset);
  ctx.manifests
    ..registerBuiltin(plasmaShellManifest)
    ..registerAlias('kde', 'plasma')
    ..registerAlias('breeze', 'plasma');

  final frame = KitWindowFrameSpec.byId('breeze');
  _expect(
    frame != null &&
        frame.id == 'breeze' &&
        frame.borderTop == 1.0 &&
        frame.borderBottom == 1.0 &&
        frame.darkActive.borderArgb == 0xFF3DAEE9 &&
        frame.darkActive.useAccentBorder &&
        frame.titleBarHeight == 34.0,
    'Plasma registers a crisp 1px Breeze frame with a #3daee9 active accent line',
  );
  _expect(
    KitWindowFrameSpec.byId('plasma')?.id == 'breeze' &&
        KitWindowFrameSpec.byId('kde')?.id == 'breeze',
    'breeze window frame resolves for plasma and kde ids',
  );

  _expect(
    KitLook.builtin('plasma')?.palette?.id == 'breeze' &&
        KitLook.builtin('plasma')?.materials == KitMaterials.plasma &&
        KitLook.builtin('plasma')?.archetype == KitShellArchetype.plasma,
    'Plasma registers the Breeze palette, plasma materials, and plasma archetype',
  );
  _expect(
    KitPalette.breeze.dark.background == 0x1b1e20 &&
        KitPalette.breeze.dark.surface == 0x2a2e32 &&
        KitPalette.breeze.dark.accent == 0x3daee9 &&
        KitPalette.breeze.light.background == 0xdee0e2 &&
        KitPalette.breeze.light.surface == 0xeff0f1 &&
        KitPalette.breeze.light.accent == 0x3daee9,
    'Breeze Dark and Light tokens match the verified KDE values',
  );

  final preset = ShellPreset.byId('plasma');
  _expect(
    preset.id == 'plasma' &&
        preset.zhLabel == 'KDE Plasma Breeze' &&
        preset.look == 'plasma' &&
        preset.dockVisible == false &&
        preset.bar['barSide'] == 'bottom' &&
        preset.bar['groundOpacity'] == 0.80,
    'Plasma preset uses the bottom Breeze panel as primary bar with the dock hidden',
  );

  final manifest = shellManifestRegistry.resolve('plasma');
  _expect(manifest != null, 'plasma manifest registers');
  final resolved = manifest!;
  final bar = resolved.surfaceBySlot('primaryBar');
  _expect(
    bar?.id == 'plasma.panel' &&
        bar?.role == ShellSurfaceRole.bar &&
        bar?.root.atomId == 'plasma.panel' &&
        bar?.placement.edge == ShellSurfaceEdge.bottom &&
        bar?.placement.thickness == 54 &&
        bar?.reserveWorkArea == true &&
        bar?.config['defloatOnTouch'] == true,
    'primaryBar is the bottom 54px plasma.panel surface with work-area reservation',
  );

  final panel = resolved.surfaceBySlot('primaryPanel');
  _expect(
    panel?.id == 'plasma.control_center' &&
        panel?.root.atomId == 'plasma.system_tray' &&
        panel?.placement.anchor == ShellSurfaceAnchor.bottomTrailing &&
        panel?.placement.width == 420 &&
        panel?.placement.maxHeight == 560 &&
        panel?.dismissOnOutsideTap == true,
    'primaryPanel is the bottom-trailing 420x560 system tray flyout',
  );

  final notifications = resolved.surfaceBySlot('notificationPanel');
  _expect(
    notifications?.id == 'plasma.notifications' &&
        notifications?.root.atomId == 'plasma.notifications' &&
        notifications?.placement.anchor == ShellSurfaceAnchor.bottomTrailing &&
        notifications?.placement.width == 420 &&
        notifications?.placement.maxHeight == 540 &&
        notifications?.dismissOnOutsideTap == true,
    'notificationPanel is the bottom-trailing 420x540 notification and calendar panel',
  );

  final launcher = resolved.surfaceBySlot('launcherPanel');
  _expect(
    launcher?.id == 'plasma.launcher' &&
        launcher?.root.atomId == 'plasma.kickoff' &&
        launcher?.placement.anchor == ShellSurfaceAnchor.bottomLeading &&
        launcher?.placement.width == 620 &&
        launcher?.placement.maxHeight == 580 &&
        launcher?.dismissOnOutsideTap == true,
    'launcherPanel is the bottom-leading 620x580 Kickoff surface',
  );

  final krunner = resolved.surfaceBySlot('omniLauncher');
  _expect(
    krunner?.id == 'plasma.krunner' &&
        krunner?.root.atomId == 'plasma.krunner' &&
        krunner?.placement.anchor == ShellSurfaceAnchor.topCenter &&
        krunner?.placement.width == 580 &&
        krunner?.placement.maxHeight == 460 &&
        krunner?.dismissOnOutsideTap == true,
    'omniLauncher is the top-center 580x460 Breeze KRunner surface',
  );

  // Pure-Dart KRunner math evaluator unit tests.
  _expect(
    plasmaEvaluateMath('1024 * 8')?.formatted == '8192',
    'KRunner math evaluates multiplication cleanly as integer',
  );
  _expect(
    plasmaEvaluateMath('(15 + 5) * 3 / 4')?.formatted == '15',
    'KRunner math respects parentheses and operator precedence',
  );
  _expect(
    plasmaEvaluateMath('10 / 4')?.formatted == '2.5',
    'KRunner math trims trailing fractional zeroes',
  );
  _expect(
    plasmaEvaluateMath('= 2^10')?.formatted == '1024',
    'KRunner math handles leading = and exponentiation',
  );
  _expect(
    plasmaEvaluateMath('12 × 3 ÷ 4')?.formatted == '9',
    'KRunner math accepts unicode multiplication and division operators',
  );
  _expect(
    plasmaEvaluateMath('42') == null,
    'Plain numbers without operator or = prefix do not trigger calculator',
  );
  _expect(
    plasmaEvaluateMath('=42')?.formatted == '42',
    'Leading = forces calculator evaluation for single numbers',
  );
  _expect(
    plasmaEvaluateMath('1 / 0') == null &&
        plasmaEvaluateMath('firefox') == null &&
        plasmaEvaluateMath('(2 + 3') == null,
    'Invalid math, text queries, and division by zero return null safely',
  );

  final osd = resolved.surfaceBySlot('primaryOsd');
  _expect(
    osd?.id == 'plasma.osd' &&
        osd?.role == ShellSurfaceRole.osd &&
        osd?.root.atomId == 'plasma.osd' &&
        osd?.placement.anchor == ShellSurfaceAnchor.fullScreen &&
        osd?.layer == ShellSurfaceLayerSpec.aboveWindows &&
        osd?.lifecycle.clickThrough == true &&
        osd?.reserveWorkArea == false,
    'primaryOsd is a click-through full-screen aboveWindows plasma.osd surface',
  );
  _expect(
    resolved.surfaces.where((s) => s.slot == 'primaryDock').isEmpty,
    'Plasma mounts no separate dock surface',
  );
  _expect(
    resolved.surfaces.where((s) => s.slot == 'primaryBar').length == 1,
    'Plasma mounts exactly one primary bar surface',
  );

  _expect(
    shellManifestRegistry.resolve('kde')?.id == 'plasma',
    'kde alias resolves to plasma manifest',
  );
  _expect(
    shellManifestRegistry.resolve('breeze')?.id == 'plasma',
    'breeze alias resolves to plasma manifest',
  );

  final json = resolved.toJson();
  final roundTrip = ShellManifest.fromJson(jsonDecode(jsonEncode(json)));
  _expect(
    roundTrip != null &&
        roundTrip.id == resolved.id &&
        roundTrip.surfaces.length == resolved.surfaces.length &&
        roundTrip.surfaceBySlot('primaryBar')?.root.atomId == 'plasma.panel' &&
        roundTrip.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true,
    'plasma manifest JSON round-trips with every surface intact',
  );

  // The pure-Dart manifest layer must stay free of Flutter and dart:ui imports.
  final source = File('lib/plasma_manifest.dart').readAsStringSync();
  final forbiddenImport = RegExp(
    r'''^\s*import\s+['"](?:package:flutter|dart:ui)''',
    multiLine: true,
  );
  _expect(
    !forbiddenImport.hasMatch(source),
    'plasma_manifest.dart has zero Flutter and dart:ui imports',
  );

  ShellPreset.unregisterBuiltin('plasma');
  KitLook.unregisterBuiltin('plasma');
  KitWindowFrameSpec.unregisterBuiltin('breeze');
  stdout.writeln('plasma_shell_pack_test passed');
}
