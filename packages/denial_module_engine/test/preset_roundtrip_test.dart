import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_preset_catalog.dart';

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
    for (final tier in KitTier.values) {
      final pair = look.materials.tier(tier);
      _expect(pair.dark.solid > 0 && pair.light.solid > 0, '${look.id} $tier solid');
    }
  }

  // 2. Full preset round-trip: cycle across mac + dynamically registered plugin
  //    presets and back to mac without leaving stale keys or diff bloat.
  final pluginMaterial = ShellPreset(
    id: 'plugin_material',
    label: 'Plugin Material',
    look: 'mac',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
      'shape': 'floating',
      'barHeight': 34,
      'trayFold': 'hover',
    }),
    dock: const <String, Object?>{
      'leading': <String>['dock.launcher'],
      'trailing': <String>['dock.stacks', 'dock.trash'],
      'shape': 'floating',
      'align': 'packed',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );
  final pluginTaskbar = ShellPreset(
    id: 'plugin_taskbar',
    label: 'Plugin Taskbar',
    look: 'mac',
    barMode: 'hidden',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
      'collapseItems': true,
      'trayFold': 'popover',
    }),
    dock: const <String, Object?>{
      'leading': <String>['taskbar.widgets_button', 'dock.launcher'],
      'trailing': <String>['status.tray', 'taskbar.clock_stacked'],
      'shape': 'bar',
      'align': 'center',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );
  final pluginCapsule = ShellPreset(
    id: 'plugin_capsule',
    label: 'Plugin Capsule',
    look: 'mac',
    dockVisible: false,
    bar: shellPresetBarWith(const <String, Object?>{
      'shape': 'floating',
      'barHeight': 34,
      'partPill': 'uniform',
    }),
    dock: const <String, Object?>{
      'leading': <String>[],
      'trailing': <String>['dock.stacks', 'dock.trash'],
      'shape': 'floating',
      'align': 'packed',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );

  ShellPreset.registerBuiltin(pluginMaterial);
  ShellPreset.registerBuiltin(pluginTaskbar);
  ShellPreset.registerBuiltin(pluginCapsule);
  try {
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

    for (final preset in ShellPreset.everything) {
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
    switchTo(pluginMaterial);
    _expect(uDockVis == true, 'switching to pluginMaterial turns dock on');
    switchTo(pluginTaskbar);
    _expect(
      uDock['showMinimizedWindows'] == false,
      'pluginTaskbar defaults showMinimizedWindows to false',
    );
    uDock['showMinimizedWindows'] = true;
    switchTo(pluginCapsule);
    _expect(uDockVis == false, 'switching to pluginCapsule turns dock off');
    switchTo(pluginTaskbar);
    _expect(
      uDock['showMinimizedWindows'] == true,
      'user override of showMinimizedWindows survives preset switch round-trip',
    );
    switchTo(ShellPreset.mac);
    _expect(
      uDockVis == false && uBar['groundOpacity'] == 0.77,
      'A->B->C->A ring preserves custom dockVisible and bar edits on Mac',
    );
  } finally {
    ShellPreset.unregisterBuiltin('plugin_material');
    ShellPreset.unregisterBuiltin('plugin_taskbar');
    ShellPreset.unregisterBuiltin('plugin_capsule');
  }

  // 3. KitGlassPreset serialization & macOS default look check.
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
  final customMac = KitLook.mac.change(<String, Object?>{'id': 'user-mac-clone'});
  _expect(
    customMac.archetype == KitShellArchetype.macos,
    'custom look cloned from mac retains macos archetype via data field',
  );

  // 4. Portable preset bundle round-trip with arbitrary extension payloads.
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
    stdout.writeln('All preset round-trip & light/dark tests passed.');
  }
}
