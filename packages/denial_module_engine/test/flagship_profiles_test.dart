import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/mod_eval.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('flagship_profiles_test failed: $message');
  }
}

void main() {
  // 1. Exactly 5 curated flagship profiles shipped, macOS Liquid Glass first.
  _expect(
    ShellPreset.all.length == 5 &&
        ShellPreset.all.map((p) => p.id).toList().join(',') ==
            'mac,taskbar,omarchy,capsule,material',
    'expected exact 5 flagship profiles: ${ShellPreset.all.map((p) => p.id).toList()}',
  );
  _expect(ShellPreset.references.isEmpty, 'reference cosplay shelf retired');
  _expect(ShellPreset.byId(null) == ShellPreset.mac, 'null falls back to mac');
  _expect(ShellPreset.byId('unknown_id') == ShellPreset.mac, 'unknown falls back to mac');

  // 2. Every retired legacy preset migrates smoothly to one of the 5 profiles.
  const expectedMigrations = <String, String>{
    'denial': 'mac',
    'macos': 'mac',
    'segments': 'mac',
    'compact': 'mac',
    'unified': 'mac',
    'tablet': 'mac',
    'blank': 'mac',
    'cutefish': 'mac',
    'noctalia': 'capsule',
    'caelestia': 'capsule',
    'hyprpanel': 'capsule',
    'axshell': 'capsule',
    'clavis': 'capsule',
    'gnome': 'capsule',
    'cosmic': 'capsule',
    'dms': 'material',
    'windows': 'taskbar',
    'plasma': 'taskbar',
  };
  for (final entry in expectedMigrations.entries) {
    _expect(
      ShellPreset.byId(entry.key).id == entry.value,
      'legacy preset ${entry.key} should migrate to ${entry.value}',
    );
  }

  // 3. Manifest registry registers ONLY the 5 flagship manifests and resolves aliases.
  registerCoreShellManifests();
  for (final id in const <String>[
    'mac',
    'taskbar',
    'omarchy',
    'capsule',
    'material',
  ]) {
    final m = shellManifestRegistry.resolveActive(id);
    _expect(m != null && m.id == id, 'manifest $id resolves cleanly');
  }
  for (final entry in expectedMigrations.entries) {
    final m = shellManifestRegistry.resolveActive(entry.key);
    _expect(
      m != null && m.id == entry.value,
      'legacy manifest alias ${entry.key} resolves to ${entry.value}',
    );
  }

  // 4. Parenthesized boolean expressions & operator precedence in mod_eval.
  const ctx = <String, Object?>{
    'a': true,
    'b': false,
    'c': false,
    'n': 42,
  };
  _expect(
    evalKitModBool('(a || b) && !c', ctx) == true,
    '(a || b) && !c evaluates true',
  );
  _expect(
    evalKitModBool('!(a && b) && (n >= 40)', ctx) == true,
    '!(a && b) && (n >= 40) evaluates true',
  );
  _expect(
    evalKitModBool('(b || c) && a', ctx) == false,
    '(b || c) && a evaluates false',
  );

  stdout.writeln('flagship_profiles_test passed');
}
