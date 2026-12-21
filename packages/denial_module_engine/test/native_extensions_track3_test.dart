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

  // Verify scaffoldNativeExtensionPack creates a complete pack layout.
  final tmp = await Directory.systemTemp.createTemp('denial-native-pack-');
  try {
    final packDir = await scaffoldNativeExtensionPack(
      parentDir: tmp,
      packId: 'My Cool Shader!',
      displayName: 'Cool Shader Pack',
    );
    _expect(
      File('${packDir.path}/pubspec.yaml').existsSync() &&
          File('${packDir.path}/denial_native_pack.json').existsSync() &&
          File('${packDir.path}/lib/my_cool_shader.dart').existsSync() &&
          File('${packDir.path}/shaders/ambient_glow.frag').existsSync(),
      'Scaffold must emit pubspec.yaml, manifest JSON, Dart entrypoint, and .frag shader',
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
