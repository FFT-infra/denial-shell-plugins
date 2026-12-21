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
  // 1. Core ships macOS Liquid Glass as the sole built-in default preset;
  //    additional styles register dynamically via ShellPreset.registerBuiltin.
  _expect(
    ShellPreset.all.length == 1 && ShellPreset.all.first.id == 'mac',
    'expected core preset [mac], got: ${ShellPreset.all.map((p) => p.id).toList()}',
  );
  _expect(ShellPreset.byId(null) == ShellPreset.mac, 'null falls back to mac');
  _expect(
    ShellPreset.byId('unknown_id') == ShellPreset.mac,
    'unknown falls back to mac',
  );

  // 2. Mac-family legacy preset IDs migrate cleanly to mac.
  const expectedMigrations = <String, String>{
    'denial': 'mac',
    'macos': 'mac',
    'segments': 'mac',
    'compact': 'mac',
    'unified': 'mac',
    'tablet': 'mac',
    'blank': 'mac',
    'cutefish': 'mac',
  };
  for (final entry in expectedMigrations.entries) {
    _expect(
      ShellPreset.byId(entry.key).id == entry.value,
      'legacy preset ${entry.key} should migrate to ${entry.value}',
    );
  }

  // 3. Manifest registry registers mac and mac-family aliases, plus accepts
  //    dynamically registered plugin manifests.
  registerCoreShellManifests();
  final mac = shellManifestRegistry.resolveActive('mac');
  _expect(mac != null && mac.id == 'mac', 'manifest mac resolves cleanly');
  for (final entry in expectedMigrations.entries) {
    final m = shellManifestRegistry.resolveActive(entry.key);
    _expect(
      m != null && m.id == entry.value,
      'legacy manifest alias ${entry.key} resolves to ${entry.value}',
    );
  }

  // Dynamic plugin preset & manifest registration.
  final syntheticPreset = ShellPreset(
    id: 'synthetic_pack',
    label: 'Synthetic Pack',
    look: 'mac',
    bar: ShellPreset.mac.bar,
    dock: ShellPreset.mac.dock,
  );
  final syntheticManifest = const ShellManifest(
    id: 'synthetic_pack',
    look: 'mac',
    fallbackManifestId: 'mac',
  );
  ShellPreset.registerBuiltin(syntheticPreset);
  shellManifestRegistry.registerBuiltin(syntheticManifest);
  try {
    _expect(
      ShellPreset.byId('synthetic_pack').id == 'synthetic_pack',
      'dynamically registered preset resolves via byId',
    );
    _expect(
      shellManifestRegistry.resolveActive('synthetic_pack')?.id ==
          'synthetic_pack',
      'dynamically registered manifest resolves via resolveActive',
    );
  } finally {
    ShellPreset.unregisterBuiltin('synthetic_pack');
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
