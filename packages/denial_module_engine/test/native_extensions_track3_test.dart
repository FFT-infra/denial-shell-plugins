import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Test failed: $message');
  }
}

final class _LowPriorityExt implements ShellNativeExtension {
  const _LowPriorityExt();

  @override
  String get id => 'test.low';

  @override
  String get name => 'Low Priority Ext';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 1;

  @override
  List<String> get shaderAssets => const <String>[
    'packages/test_low/shaders/base.frag',
  ];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerShaderAsset('shared:hero', 'packages/test_low/shaders/low.frag');
    context.registerPreset(
      const ShellPreset(
        id: 'native_aurora',
        label: 'Aurora Low',
        look: 'mac',
        bar: <String, Object?>{'barSide': 'top'},
        dock: <String, Object?>{},
      ),
    );
    context.registerLook(
      const KitLook(id: 'native_look', label: 'Native Look Low'),
    );
    context.registerWindowFrame(
      KitWindowFrameSpec.fromJson(
        <String, Object?>{'id': 'native_frame', 'titleBarHeight': 28.0},
        fallback: KitWindowFrameSpec.macos,
      )!,
    );
  }
}

final class _HighPriorityExt implements ShellNativeExtension {
  const _HighPriorityExt();

  @override
  String get id => 'test.high';

  @override
  String get name => 'High Priority Ext';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 10;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerShaderAsset('shared:hero', 'packages/test_high/shaders/high.frag');
    context.registerPreset(
      const ShellPreset(
        id: 'native_aurora',
        label: 'Aurora High',
        look: 'mac',
        bar: <String, Object?>{'barSide': 'bottom'},
        dock: <String, Object?>{},
      ),
    );
    context.registerLook(
      const KitLook(id: 'native_look', label: 'Native Look High'),
    );
    context.registerWindowFrame(
      KitWindowFrameSpec.fromJson(
        <String, Object?>{'id': 'native_frame', 'titleBarHeight': 34.0},
        fallback: KitWindowFrameSpec.windows,
      )!,
    );
  }
}

Future<void> main() async {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('native_aurora');
  KitLook.unregisterBuiltin('native_look');
  KitWindowFrameSpec.unregisterBuiltin('native_frame');

  // Register high before low to verify applyAll sorts by ascending priority so
  // higher priority runs last and deterministically wins overrides.
  shellNativeExtensions.registerAll(const <ShellNativeExtension>[
    _HighPriorityExt(),
    _LowPriorityExt(),
  ]);
  final applied = shellNativeExtensions.applyAll();
  _expect(applied == 2, 'Expected 2 native extensions applied, got $applied');

  _expect(
    shellNativeExtensions.shaderAssetFor('shared:hero') ==
        'packages/test_high/shaders/high.frag',
    'Higher priority extension must win shader slot override',
  );
  _expect(
    shellNativeExtensions.shaderAssetFor('test.low:base') ==
        'packages/test_low/shaders/base.frag',
    'Declared shaderAssets must auto-register under <extId>:<name>',
  );
  _expect(
    ShellPreset.byId('native_aurora').label == 'Aurora High',
    'Higher priority preset must resolve via ShellPreset.byId',
  );
  _expect(
    ShellPreset.everything.any((p) => p.id == 'native_aurora'),
    'Native preset must appear in ShellPreset.everything',
  );
  _expect(
    KitLook.builtin('native_look')?.label == 'Native Look High',
    'Higher priority look must resolve via KitLook.builtin',
  );
  _expect(
    KitLook.allBuiltins.any((l) => l.id == 'native_look'),
    'Native look must appear in KitLook.allBuiltins',
  );
  _expect(
    KitWindowFrameSpec.byId('native_frame')?.titleBarHeight == 34,
    'Higher priority window frame spec must resolve via KitWindowFrameSpec.byId',
  );
  _expect(
    KitWindowFrameSpec.registeredBuiltins.any((f) => f.id == 'native_frame'),
    'Native window frame must appear in KitWindowFrameSpec.registeredBuiltins',
  );

  // Verify late registration notifications fire cleanly for cold-boot lazy
  // resolution in kitStyle / kitPreset without requiring disk re-reads.
  final lookEvents = <String>[];
  final presetEvents = <String>[];
  void onLookChanged(String id) => lookEvents.add(id);
  void onPresetChanged(String id) => presetEvents.add(id);
  KitLook.addBuiltinChangedListener(onLookChanged);
  ShellPreset.addBuiltinChangedListener(onPresetChanged);
  try {
    KitLook.registerBuiltin(
      const KitLook(id: 'late_cold_boot_look', label: 'Late Look'),
    );
    ShellPreset.registerBuiltin(
      const ShellPreset(
        id: 'late_cold_boot_preset',
        label: 'Late Preset',
        look: 'late_cold_boot_look',
        bar: <String, Object?>{'shape': 'strip'},
        dock: <String, Object?>{'shape': 'floating'},
      ),
    );
    _expect(
      lookEvents.contains('late_cold_boot_look'),
      'KitLook.registerBuiltin must notify builtin-changed listeners',
    );
    _expect(
      presetEvents.contains('late_cold_boot_preset'),
      'ShellPreset.registerBuiltin must notify builtin-changed listeners',
    );
    KitLook.unregisterBuiltin('late_cold_boot_look');
    ShellPreset.unregisterBuiltin('late_cold_boot_preset');
    _expect(
      lookEvents.where((e) => e == 'late_cold_boot_look').length == 2,
      'KitLook.unregisterBuiltin must notify builtin-changed listeners',
    );
    _expect(
      presetEvents.where((e) => e == 'late_cold_boot_preset').length == 2,
      'ShellPreset.unregisterBuiltin must notify builtin-changed listeners',
    );
  } finally {
    KitLook.removeBuiltinChangedListener(onLookChanged);
    ShellPreset.removeBuiltinChangedListener(onPresetChanged);
  }

  // Verify scaffoldNativeExtensionPack creates a standard Denial @Plugin() layout.
  final tmp = await Directory.systemTemp.createTemp('denial-native-pack-');
  try {
    final packDir = await scaffoldNativeExtensionPack(
      parentDir: tmp,
      packId: 'My Cool Shader!',
      displayName: 'Cool Shader Pack',
    );
    final pubspec = File('${packDir.path}/pubspec.yaml');
    final entrypoint = File('${packDir.path}/lib/my_cool_shader.dart');
    final shader = File('${packDir.path}/shaders/ambient_glow.frag');
    _expect(
      pubspec.existsSync() &&
          entrypoint.existsSync() &&
          shader.existsSync() &&
          !File('${packDir.path}/denial_native_pack.json').existsSync(),
      'Scaffold must emit standard @Plugin() pubspec.yaml, Dart entrypoint, and .frag shader without legacy denial_native_pack.json',
    );
    final pubspecSrc = pubspec.readAsStringSync();
    final entrySrc = entrypoint.readAsStringSync();
    _expect(
      pubspecSrc.contains('denial_plugin:') &&
          pubspecSrc.contains(
            'package:denial_module_engine/shell_native_extensions.dart#ShellNativeExtension',
          ) &&
          entrySrc.contains('@Plugin()') &&
          entrySrc.contains('@Provides(ShellNativeExtension)'),
      'Scaffolded plugin must declare Denial @Plugin() and @Provides(ShellNativeExtension) contract',
    );
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }

  ShellPreset.unregisterBuiltin('native_aurora');
  KitLook.unregisterBuiltin('native_look');
  KitWindowFrameSpec.unregisterBuiltin('native_frame');
  shellNativeExtensions.resetForTest();
  stdout.writeln('native_extensions_track3_test passed');
}
