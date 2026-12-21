import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_look_refs.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. Every shipped preset resolves to a built-in look with valid dark & light
  //    tones and a dedicated material table.
  for (final preset in ShellPreset.all) {
    final look = KitLook.builtin(preset.look);
    _expect(look != null, 'preset ${preset.id} look ${preset.look} exists');
    if (look == null) continue;
    final palette = look.palette;
    if (palette != null) {
      _expect(
        palette.dark.background != palette.light.background,
        '${look.id} has distinct dark and light backgrounds',
      );
      _expect(
        palette.dark.text != palette.light.text,
        '${look.id} has distinct dark and light text colours',
      );
    }
    // Every material table produces valid dark & light tiers.
    for (final tier in KitTier.values) {
      final pair = look.materials.tier(tier);
      _expect(pair.dark.solid > 0 && pair.light.solid > 0, '${look.id} $tier solid');
    }
  }

  // 2. Full preset round-trip: cycle from Mac through every shipped profile
  //    and back to Mac without leaving stale keys or diff bloat.
  final start = ShellPreset.mac;
  var curLook = start.look;
  var curBarMode = start.barMode;
  var curBar = Map<String, Object?>.of(start.bar);
  var curDock = Map<String, Object?>.of(start.dock);
  var curDockVis = start.dockVisible ?? true;

  void apply(ShellPreset p) {
    curLook = p.look;
    curBarMode = p.barMode;
    curBar = Map<String, Object?>.of(p.bar);
    curDock = Map<String, Object?>.of(p.dock);
    if (p.dockVisible != null) curDockVis = p.dockVisible!;
  }

  for (final preset in ShellPreset.all) {
    apply(preset);
    _expect(
      preset.matches(
        look: curLook,
        bar: curBar,
        dock: curDock,
        barMode: curBarMode,
        dockVisible: curDockVis,
      ),
      'preset ${preset.id} matches after apply',
    );
    final mem = preset.remember(
      look: curLook,
      barMode: curBarMode,
      bar: curBar,
      dock: curDock,
      dockVisible: curDockVis,
    );
    _expect(mem.isEmpty, 'preset ${preset.id} produces empty diff when unmodified');
  }
  apply(start);
  _expect(
    start.matches(
      look: curLook,
      bar: curBar,
      dock: curDock,
      barMode: curBarMode,
      dockVisible: curDockVis,
    ) && curDockVis == true,
    'round-trip back to Mac restores dockVisible and matches cleanly',
  );

  // 2b. Real user edit A -> B -> C -> A ring (including dock switch + bar key):
  final memory = <String, Object?>{};
  var active = ShellPreset.mac;
  var uLook = active.look;
  var uBarMode = active.barMode;
  var uBar = Map<String, Object?>.of(active.bar);
  var uDock = Map<String, Object?>.of(active.dock);
  var uDockVis = active.dockVisible ?? true;

  void switchTo(ShellPreset next) {
    final diff = active.remember(
      look: uLook,
      barMode: uBarMode,
      bar: uBar,
      dock: uDock,
      dockVisible: uDockVis,
      before: memory[active.id],
    );
    if (diff.isEmpty) {
      memory.remove(active.id);
    } else {
      memory[active.id] = diff;
    }
    final recalled = next.recall(memory[next.id]);
    active = next;
    uLook = recalled.look;
    uBarMode = recalled.barMode;
    uBar = Map<String, Object?>.of(recalled.bar);
    uDock = Map<String, Object?>.of(recalled.dock);
    if (recalled.dockVisible != null) uDockVis = recalled.dockVisible!;
  }

  // Edit Mac: turn dock OFF and change groundOpacity.
  uDockVis = false;
  uBar['groundOpacity'] = 0.77;
  switchTo(ShellPreset.material);
  _expect(uDockVis == false, 'switching to material keeps dock off');
  switchTo(ShellPreset.taskbar);
  _expect(uDockVis == true, 'switching to taskbar turns dock on');
  _expect(
    uDock['showMinimizedWindows'] == false,
    'taskbar profile defaults showMinimizedWindows to false',
  );
  uDock['showMinimizedWindows'] = true;
  switchTo(ShellPreset.capsule);
  _expect(uDockVis == false, 'switching to capsule turns dock off');
  switchTo(ShellPreset.taskbar);
  _expect(
    uDock['showMinimizedWindows'] == true,
    'user override of showMinimizedWindows survives preset switch round-trip',
  );
  switchTo(ShellPreset.mac);
  _expect(
    uDockVis == false && uBar['groundOpacity'] == 0.77,
    'A->B->C->A ring preserves custom dockVisible and bar edits on Mac',
  );

  // 3. Legacy alias migration resolves cleanly to curated profiles.
  _expect(ShellPreset.byId('caelestia').id == 'capsule', 'caelestia migrates to capsule');
  _expect(ShellPreset.byId('windows').id == 'taskbar', 'windows migrates to taskbar');
  _expect(ShellPreset.byId('dms').id == 'material', 'dms migrates to material');

  // 4. KitGlassPreset serialization & macOS default look check.
  for (final gp in KitGlassPreset.values) {
    _expect(KitGlassPreset.tryParse(gp.name) == gp, 'glass preset ${gp.name} round-trips');
  }
  _expect(
    KitLook.mac.accentSource == KitAccentSource.fixed &&
        KitLook.mac.accentRgb == 0x007aff &&
        KitLook.mac.accentMenuRows &&
        !KitLook.mac.ccShowPowerRow,
    'KitLook.mac preserves authentic Apple Blue controls and menu row pills',
  );

  // 5. All reference looks carry non-default per-family material tables and
  // explicit data-driven archetypes that round-trip through JSON.
  for (final look in kitReferenceLooks) {
    _expect(
      !identical(look.materials, KitMaterials.shell),
      'reference look ${look.id} uses its own dedicated KitMaterials table',
    );
    final roundTripped = KitLook.fromJson(look.toJson());
    _expect(
      roundTripped.archetype == look.archetype &&
          look.archetype != KitShellArchetype.denial,
      'reference look ${look.id} preserves explicit archetype ${look.archetype}',
    );
  }
  final customMac = KitLook.mac.change(<String, Object?>{'id': 'user-mac-clone'});
  _expect(
    customMac.archetype == KitShellArchetype.macos,
    'custom look cloned from mac retains macos archetype via data field',
  );

  // 6. Portable preset bundle round-trip with arbitrary extension payloads.
  final bundledExtras = <String, Object?>{
    'customBarModules': <Object?>[
      <String, Object?>{'id': 'custom.ip', 'label': 'IP', 'command': 'ip -br a'},
    ],
    'ccCustomTiles': <Object?>[
      <String, Object?>{'id': 'custom.vpn', 'title': 'VPN'},
    ],
    'customWidgets': <Object?>[
      <String, Object?>{'id': 'custom.note', 'title': 'Note', 'kind': 'note'},
    ],
    'declarativeModules': <Object?>[
      <String, Object?>{'id': 'mod.demo', 'name': 'Demo'},
    ],
    'declarativeModuleState': <String, Object?>{
      'mod.demo': <String, Object?>{'active': true},
    },
    'partOptions': <String, Object?>{
      'clock': <String, Object?>{'showSeconds': true},
    },
    'widgetOptions': <String, Object?>{
      'weather': <String, Object?>{'unit': 'f'},
    },
    'workspaceNames': <String, Object?>{'1': 'Code', '2': 'Web'},
    'controls': <String>['wifi', 'bluetooth', 'caffeine'],
    'widgets': <String>['calendar', 'updates'],
    'tileSizes': <String>['wifi:2x1'],
    'dockCustomShortcuts': <Object?>[
      <String, Object?>{'id': 'sc1', 'label': 'Docs', 'command': 'https://example.com'},
    ],
    'thirdPartyPlugin': <String, Object?>{'enabled': true},
  };
  final bundleText = ShellPresetFile(
    ShellPreset.mac.renamed(id: 'bundle-1', label: 'Full Bundle'),
    extras: bundledExtras,
  ).encode();
  final decodedBundle = ShellPresetFile.decode(bundleText);
  for (final key in kitPresetExtensionKeys) {
    _expect(
      decodedBundle.extras.containsKey(key),
      'bundle round-trip preserves $key',
    );
  }
  _expect(
    (decodedBundle.extras['thirdPartyPlugin'] as Map)['enabled'] == true &&
        (decodedBundle.extras['workspaceNames'] as Map)['1'] == 'Code' &&
        (decodedBundle.extras['controls'] as List).length == 3,
    'bundle round-trip preserves values and arbitrary extra keys',
  );

  if (exitCode == 0) {
    stdout.writeln('All Batch 6 preset round-trip & light/dark tests passed.');
  }
}
