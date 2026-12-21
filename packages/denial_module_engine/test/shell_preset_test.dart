import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError(what);
}

Directory _scratchRoot() => Directory.systemTemp;

void main() {
  // Presets: unique ids, a fallback, and every one names the same keys, so
  // going from any preset to any other leaves nothing of the first behind.
  final ids = ShellPreset.all.map((preset) => preset.id).toSet();
  _expect(ids.length == ShellPreset.all.length, 'preset ids are unique');
  _expect(ShellPreset.byId('nope') == ShellPreset.mac, 'unknown falls back to mac');
  _expect(ShellPreset.byId(null) == ShellPreset.mac, 'missing falls back to mac');
  _expect(ShellPreset.byId('capsule') == ShellPreset.capsule, 'found by id');
  final keys = ShellPreset.mac.bar.keys.toSet();
  for (final preset in ShellPreset.all) {
    _expect(
      preset.bar.keys.toSet().containsAll(keys) &&
          keys.containsAll(preset.bar.keys),
      '${preset.id} names every layout key',
    );
  }

  final dockKeys = ShellPreset.mac.dock.keys.toSet();
  for (final preset in ShellPreset.all) {
    _expect(
      preset.dock.keys.toSet().containsAll(dockKeys) &&
          dockKeys.containsAll(preset.dock.keys),
      '${preset.id} names every dock key',
    );
    _expect(
      const <String>{'shown', 'islandOnly', 'hidden'}.contains(preset.barMode),
      '${preset.id} names a bar mode',
    );
  }
  final macDock = ShellPreset.mac.dock;
  _expect(
    (macDock['leading']! as List).single == 'dock.launcher' &&
        (macDock['trailing']! as List).join(',') ==
            'dock.stacks,dock.trash' &&
        macDock['shape'] == 'floating' &&
        macDock['align'] == 'packed',
    'the default macOS dock is floating and packed',
  );
  _expect(ShellPreset.taskbar.barMode == 'hidden', 'a taskbar has no bar');
  _expect(
    ShellPreset.taskbar.dock['shape'] == 'bar' &&
        ShellPreset.taskbar.dock['visibility'] == 'always',
    'a taskbar lies on its edge and stays',
  );

  // Authentic default tray collapse style per curated profile.
  const expectedTrayFolds = <String, String>{
    'mac': 'inline',
    'taskbar': 'popover',
    'gnome': 'labeledDrawer',
    'plasma': 'labeledDrawer',
    'cosmic': 'labeledDrawer',
    'omarchy': 'hover',
    'capsule': 'hover',
    'material': 'hover',
  };
  for (final preset in ShellPreset.all) {
    _expect(
      preset.bar['trayFold'] == expectedTrayFolds[preset.id],
      '${preset.id} defaults trayFold to ${expectedTrayFolds[preset.id]}',
    );
  }
  final parsedFold = ShellPreset.fromJson(<String, Object?>{
    'id': 'fold-check',
    'label': 'Fold Check',
    'look': 'mac',
    'bar': <String, Object?>{'trayFold': 'labeledDrawer'},
  })!;
  _expect(
    parsedFold.bar['trayFold'] == 'labeledDrawer',
    'fromJson preserves valid trayFold',
  );
  final bogusFold = ShellPreset.fromJson(<String, Object?>{
    'id': 'fold-bogus',
    'label': 'Fold Bogus',
    'look': 'mac',
    'bar': <String, Object?>{'trayFold': 'not_a_mode'},
  })!;
  _expect(
    bogusFold.bar['trayFold'] == 'inline',
    'fromJson rejects invalid trayFold back to inline',
  );

  // The dock and the bar mode count only when they are given.
  final task = ShellPreset.taskbar;
  final taskBar = Map<String, Object?>.of(task.bar);
  _expect(task.matches(look: task.look, bar: taskBar), 'no dock, no bar mode');
  _expect(
    task.matches(
      look: task.look,
      bar: taskBar,
      dock: <String, Object?>{...task.dock, 'iconSize': 40},
      barMode: 'hidden',
    ),
    'own dock and bar mode match, other keys do not count',
  );
  _expect(
    !task.matches(look: task.look, bar: taskBar, barMode: 'shown'),
    'another bar mode differs',
  );
  _expect(
    !task.matches(
      look: task.look,
      bar: taskBar,
      dock: <String, Object?>{...task.dock, 'align': 'start'},
    ),
    'a changed dock key differs',
  );
  _expect(
    !task.matches(
      look: task.look,
      bar: taskBar,
      dock: <String, Object?>{
        ...task.dock,
        'trailing': <String>['clock', 'status'],
      },
    ),
    'a reordered dock zone differs',
  );

  // Matching: the look and the preset's own keys decide, by value.
  final preset = ShellPreset.capsule;
  final bar = Map<String, Object?>.of(preset.bar);
  _expect(preset.matches(look: preset.look, bar: bar), 'own data matches');
  _expect(!preset.matches(look: 'denial', bar: bar), 'another look differs');
  _expect(
    preset.matches(
      look: preset.look,
      bar: <String, Object?>{...bar, 'showWifi': false, 'groundOpacity': 1.0},
    ),
    'other keys do not count, and 1 is 1.0',
  );
  _expect(
    preset.matches(
      look: preset.look,
      bar: <String, Object?>{
        ...bar,
        'start': List<Object?>.of(bar['start']! as List),
      },
    ),
    'lists compare by content',
  );
  _expect(
    !preset.matches(
      look: preset.look,
      bar: <String, Object?>{
        ...bar,
        'end': <String>['status', 'clock'],
      },
    ),
    'a moved part differs',
  );
  _expect(
    !preset.matches(
      look: preset.look,
      bar: <String, Object?>{...bar, 'contentPadding': 9},
    ),
    'a changed measure differs',
  );
  _expect(
    !preset.matches(look: preset.look, bar: bar..remove('shape')),
    'a missing key differs',
  );
  _expect(
    ShellPreset.mac.matches(
      look: 'mac',
      bar: Map<String, Object?>.of(ShellPreset.mac.bar)..remove('endInset'),
    ),
    'an unset key is the same as a missing one',
  );

  // The store: versions and unknown keys.
  final directory = Directory(
    '${_scratchRoot().path}/kit-store-${DateTime.now().microsecondsSinceEpoch}',
  )..createSync(recursive: true);
  try {
    final file = File('${directory.path}/denial_shell_kit.json');
    Map<String, dynamic> onDisk() =>
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

    _expect(KitStore(file).read().isEmpty, 'no file reads as empty');
    _expect(KitStore.dockOf(KitStore(file).read()), 'the dock shows by default');

    // A version 1 file holds only the look.
    file.writeAsStringSync(jsonEncode({'style': 'mac', 'later': [1, 2]}));
    final store = KitStore(file);
    _expect(store.mayWrite, 'an unversioned file may be written');
    store.put('dock', false);
    _expect(onDisk()['version'] == KitStore.version, 'a write stamps the version');
    _expect(onDisk()['style'] == 'mac', 'a write keeps the look');
    _expect((onDisk()['later'] as List).length == 2, 'and keys it does not know');
    _expect(!KitStore.dockOf(store.read()), 'the dock switch is read back');
    store.put('preset', 'omarchy');
    _expect(
      KitStore.textOf(store.read(), 'preset') == 'omarchy' &&
          onDisk()['dock'] == false,
      'keys are written one at a time',
    );
    _expect(KitStore.textOf(store.read(), 'dock') == null, 'not text');
    _expect(KitStore.dockOf({'dock': 'no'}), 'only false hides the dock');

    // A newer file is read and left alone.
    file.writeAsStringSync(
      jsonEncode({'version': KitStore.version + 1, 'dock': false}),
    );
    final newer = KitStore(file);
    _expect(!newer.mayWrite, 'a newer file is read only');
    newer.put('dock', true);
    _expect(onDisk()['dock'] == false, 'and is not written');
    _expect(!KitStore.dockOf(newer.read()), 'but still read');

    // A broken file reads as empty and is replaced on the next write.
    file.writeAsStringSync('{ not json');
    final broken = KitStore(file);
    _expect(broken.read().isEmpty, 'a broken file reads as empty');
    broken.put('speed', 2);
    _expect(onDisk()['speed'] == 2, 'and can be written over');

    KitStore(null).put('dock', false);
    _expect(KitStore(null).read().isEmpty, 'no file, nothing kept');
    // Every preset comes back whole from no memory, from junk, and from its
    // own memory; and one preset's memory never leaks into another.
    for (final preset in ShellPreset.all) {
      for (final junk in <Object?>[null, 3, 'x', <String, Object?>{'bar': 4}]) {
        final plain = preset.recall(junk);
        _expect(
          preset.matches(
            look: plain.look,
            bar: plain.bar,
            dock: plain.dock,
            barMode: plain.barMode,
          ),
          '${preset.id} as shipped from $junk',
        );
      }
      final changed = <String, Object?>{...preset.bar, 'partGap': 11};
      final memory = preset.remember(
        look: 'terminal',
        barMode: 'shown',
        bar: <String, Object?>{...changed, 'showWifi': false},
        dock: <String, Object?>{...preset.dock, 'align': 'center', 'extra': 1},
      );
      final back = preset.recall(memory);
      _expect(back.look == 'terminal', '${preset.id} keeps its look');
      _expect(back.bar['partGap'] == 11, '${preset.id} keeps a change');
      _expect(!back.bar.containsKey('showWifi'), 'only layout keys are kept');
      _expect(back.dock['align'] == 'center', '${preset.id} keeps the dock');
      _expect(!back.dock.containsKey('extra'), 'only the dock layout keys');
      _expect(
        back.bar.length == preset.bar.length &&
            back.dock.length == preset.dock.length,
        '${preset.id} comes back whole',
      );
      // No dock running: the dock's earlier memory stays.
      final later = preset.remember(
        look: 'mac',
        barMode: 'shown',
        bar: changed,
        before: memory,
      );
      _expect(
        preset.recall(later).dock['align'] == 'center',
        '${preset.id} keeps the dock while none runs',
      );
      // A value of the wrong kind falls back to what ships.
      final wrong = preset.recall(<String, Object?>{
        'diff': true,
        'bar': <String, Object?>{'shape': 5, 'start': 'x', 'partGap': 'wide'},
        'dock': <String, Object?>{'leading': <Object?>[1, 2]},
      });
      _expect(
        wrong.bar['shape'] == preset.bar['shape'] &&
            wrong.bar['partGap'] == preset.bar['partGap'] &&
            wrong.dock['leading'] == preset.dock['leading'],
        '${preset.id} ignores values of the wrong kind',
      );
      // Unmodified preset remembers an empty map (no clutter stored).
      final clean = preset.remember(
        look: preset.look,
        barMode: preset.barMode,
        bar: preset.bar,
        dock: preset.dock,
        dockVisible: preset.dockVisible,
      );
      _expect(clean.isEmpty, '${preset.id} stores nothing when unchanged');
    }

    // Legacy snapshot migration (pre-diff): keeps user's real edits and drops
    // keys that merely matched old (668cd0d) or current shipped defaults.
    final legacyCapsule = <String, Object?>{
      'barMode': 'shown',
      'bar': <String, Object?>{
        'shape': 'strip', // old default -> should migrate to floating
        'barHeight': null, // old default -> should migrate to 34
        'partGap': 14, // real user edit -> MUST survive!
      },
      'dock': <String, Object?>{'align': 'center'}, // real user edit -> MUST survive!
    };
    final migrated = ShellPreset.capsule.recall(legacyCapsule);
    _expect(
      migrated.look == ShellPreset.capsule.look &&
          migrated.bar['shape'] == ShellPreset.capsule.bar['shape'] &&
          migrated.bar['barHeight'] == ShellPreset.capsule.bar['barHeight'] &&
          migrated.bar['partGap'] == 14 &&
          migrated.dock['align'] == 'center',
      'legacy snapshot drops obsolete defaults while preserving genuine user edits',
    );
    // Diff memory only stores changed keys, so future shipped default updates
    // flow automatically to untouched keys.
    final diffMemory = ShellPreset.capsule.remember(
      look: ShellPreset.capsule.look,
      barMode: ShellPreset.capsule.barMode,
      bar: <String, Object?>{...ShellPreset.capsule.bar, 'partGap': 12},
      dock: ShellPreset.capsule.dock,
      dockVisible: ShellPreset.capsule.dockVisible,
    );
    _expect(
      diffMemory['diff'] == true &&
          !diffMemory.containsKey('look') &&
          !diffMemory.containsKey('dock') &&
          (diffMemory['bar']! as Map).length == 1 &&
          (diffMemory['bar']! as Map)['partGap'] == 12,
      'diff memory stores only keys differing from shipped defaults',
    );
    final userPreset = ShellPreset.fromJson(<String, Object?>{
      'id': 'custom-user',
      'label': 'User',
      'look': 'mac',
      'bar': ShellPreset.mac.bar,
      'dock': ShellPreset.mac.dock,
    })!;
    final keptUser = userPreset.recall(legacyCapsule);
    _expect(
      keptUser.bar['partGap'] == 14 && keptUser.dock['align'] == 'center',
      'user preset legacy memory is preserved',
    );
    _expect(
      ShellPreset.mac.dock['showMinimizedWindows'] == true &&
          ShellPreset.taskbar.dock['showMinimizedWindows'] == false &&
          ShellPreset.capsule.dock['showMinimizedWindows'] == false &&
          ShellPreset.material.dock['showMinimizedWindows'] == false,
      'showMinimizedWindows defaults true for mac and false for non-mac profiles',
    );

    // Proof that starting from a clean blank/minimal preset and editing only
    // public user-configurable fields (look, barMode, dockVisible, bar, dock)
    // reproduces every shipped built-in preset with zero hidden magic.
    final blank = ShellPreset.fromJson(<String, Object?>{
      'id': 'blank',
      'label': 'Blank',
      'look': 'denial',
      'barMode': 'shown',
      'dockVisible': false,
      'bar': <String, Object?>{},
      'dock': <String, Object?>{},
    })!;
    for (final target in ShellPreset.all) {
      final memory = blank.remember(
        look: target.look,
        barMode: target.barMode,
        dockVisible: target.dockVisible,
        bar: target.bar,
        dock: target.dock,
      );
      final rebuilt = blank.recall(memory);
      _expect(
        rebuilt.look == target.look &&
            rebuilt.barMode == target.barMode &&
            rebuilt.dockVisible == target.dockVisible &&
            jsonEncode(rebuilt.bar) == jsonEncode(target.bar) &&
            jsonEncode(rebuilt.dock) == jsonEncode(target.dock),
        'blank preset manually reproduces ${target.id} with zero hidden switches',
      );
    }

    // ShellPresetFile bundles V2 declarativeModules cleanly.
    final bundled = ShellPresetFile(
      ShellPreset.mac,
      extras: const <String, Object?>{
        'declarativeModules': <Map<String, Object?>>[
          <String, Object?>{'id': 'mod.demo', 'name': 'Demo'},
        ],
      },
    );
    final decodedBundled = ShellPresetFile.decode(bundled.encode());
    _expect(
      decodedBundled.extras['declarativeModules'] is List &&
          (decodedBundled.extras['declarativeModules']! as List).length == 1,
      'ShellPresetFile preserves V2 declarativeModules across encode/decode',
    );

    // ShellPackSnapshot round-trips pre-import state for one-click rollback.
    final snap = ShellPackSnapshot(
      preset: ShellPreset.mac,
      barLayout: ShellPreset.mac.bar,
      declarativeModules: const <Map<String, Object?>>[
        <String, Object?>{'id': 'panel.cc.macos', 'name': 'Saved Mac CC'},
      ],
      extras: const <String, Object?>{'workspaceNames': <String, Object?>{'1': 'Code'}},
    );
    final decodedSnap = ShellPackSnapshot.decode(snap.encode());
    _expect(
      decodedSnap != null &&
          decodedSnap.preset.id == 'mac' &&
          decodedSnap.declarativeModules.length == 1 &&
          decodedSnap.extras['workspaceNames'] is Map,
      'ShellPackSnapshot round-trips rollback payload cleanly',
    );

    // Preset lineup, legacy aliases, and macOS flagship invariant.
    final builtin = ShellPreset.inGroup(ShellPresetGroup.builtin).toList();
    _expect(
      builtin.length == 8 &&
          builtin.first == ShellPreset.mac &&
          ShellPreset.references.isEmpty,
      '8 curated flagship profiles ship with macOS Liquid Glass first',
    );
    for (final entry in ShellPreset.legacyAliases.entries) {
      _expect(
        ShellPreset.byId(entry.key).id == entry.value,
        'Legacy preset ${entry.key} redirects to ${entry.value}',
      );
    }
    _expect(
      ShellPreset.mac.look == 'mac' &&
          ShellPreset.mac.barMode == 'shown' &&
          ShellPreset.mac.dockVisible == true,
      'macOS preset properties remain strictly unchanged',
    );

    // Cross-preset taskbar dock pollution must never poison non-taskbar presets
    // (either during remember() or when migrating an already-poisoned diff).
    final poisonedRemember = ShellPreset.mac.remember(
      look: 'mac',
      barMode: 'shown',
      dockVisible: true,
      bar: ShellPreset.mac.bar,
      dock: ShellPreset.taskbar.dock,
    );
    _expect(
      !poisonedRemember.containsKey('dock'),
      'macOS remember() drops cross-preset taskbar.* dock layout pollution',
    );
    final persistedPoison = <String, Object?>{
      'diff': true,
      'bar': <String, Object?>{'volumeVisibility': 'always'},
      'dock': <String, Object?>{
        'leading': <String>['taskbar.widgets_button', 'dock.launcher'],
        'trailing': <String>['taskbar.clock_stacked', 'taskbar.show_desktop'],
        'shape': 'bar',
      },
    };
    final cleanedMac = ShellPreset.mac.migrateMemory(persistedPoison);
    _expect(
      !cleanedMac.containsKey('dock') && cleanedMac['bar'] is Map,
      'migrateMemory strips poisoned taskbar.* dock diff while keeping valid bar diff',
    );
    final recalledMac = ShellPreset.mac.recall(persistedPoison);
    _expect(
      recalledMac.dock['shape'] == 'floating' &&
          !(recalledMac.dock['leading'] as List).any(
            (e) => e.toString().startsWith('taskbar.'),
          ),
      'macOS recall restores clean floating Dock after stripping taskbar pollution',
    );
    stdout.writeln('All shell preset and store tests passed.');
  } finally {
    directory.deleteSync(recursive: true);
  }
}
