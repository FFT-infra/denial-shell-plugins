/// Compile-time native Dart extension registry and scaffold helpers.
///
/// Allows compiled Dart sub-packages (native Flutter Widgets, `.frag` shaders,
/// custom `ShellPreset`, `KitLook`, and `ShellManifest` contributions) to
/// register cleanly via Denial's `@Plugin()` composition pipeline.
library;

import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_sdk/composition.dart';

import 'kit_tiles.dart';
import 'kit_widgets.dart';
import 'shell_preset.dart';
import 'shell_surface_manifest.dart';

/// Registration context handed to each compiled [ShellNativeExtension] during
/// shell bootstrap.
class ShellNativeExtensionContext {
  const ShellNativeExtensionContext({
    required this.manifests,
    required this.widgets,
    required this.tiles,
    required this.registerShaderAsset,
    this.registerPreset = _defaultRegisterPreset,
    this.registerLook = _defaultRegisterLook,
    this.registerWindowFrame = _defaultRegisterWindowFrame,
  });

  final ShellManifestRegistry manifests;
  final KitWidgetRegistry widgets;
  final KitTileRegistry tiles;
  final void Function(String shaderId, String assetPath) registerShaderAsset;
  final void Function(ShellPreset preset) registerPreset;
  final void Function(KitLook look) registerLook;
  final void Function(KitWindowFrameSpec spec) registerWindowFrame;

  static void _defaultRegisterPreset(ShellPreset preset) =>
      ShellPreset.registerBuiltin(preset);

  static void _defaultRegisterLook(KitLook look) =>
      KitLook.registerBuiltin(look);

  static void _defaultRegisterWindowFrame(KitWindowFrameSpec spec) =>
      KitWindowFrameSpec.registerBuiltin(spec);
}

/// Contract implemented by every compile-time native Dart desktop pack or
/// extension plugin.
///
/// Annotated with `@ExtensionPoint(cardinality: zeroOrMore)` so standalone
/// Denial plugins (`@Plugin()` + `@Provides(ShellNativeExtension)`) installed
/// via `denial-plugins add <url-or-path>` are discovered automatically by
/// Denial's composition generator and injected into `denial_shell` with zero
/// hard dependency in `denial_shell/pubspec.yaml`.
@ExtensionPoint(cardinality: ContributionCardinality.zeroOrMore)
abstract interface class ShellNativeExtension {
  /// Stable package-qualified identifier (e.g. `acme.aurora_pack`).
  String get id;

  /// Human-readable display title shown in Studio 2.0.
  String get name;

  /// Semantic version string.
  String get version;

  /// Registration order: lower priorities run first so higher priorities win
  /// intentional overrides of presets, looks, tiles, or shader slots.
  int get priority => 0;

  /// Bundled `.frag` shader asset paths (`packages/<pkg>/shaders/<name>.frag`).
  List<String> get shaderAssets => const <String>[];

  /// Registers native presets, looks, manifests, widget/tile metadata, and
  /// shader asset slots during shell startup.
  void register(ShellNativeExtensionContext context);
}

/// Global coordinator for compiled native Dart extensions and `.frag` shader
/// asset slots. Pure Dart so it runs in standalone unit tests.
class ShellNativeExtensionRegistry {
  final Map<String, ShellNativeExtension> _extensions =
      <String, ShellNativeExtension>{};
  final Map<String, String> _shaderAssets = <String, String>{};
  final List<void Function()> _listeners = <void Function()>[];
  final Set<String> _appliedIds = <String>{};

  List<ShellNativeExtension> get extensions {
    final list = _extensions.values.toList(growable: false)
      ..sort((a, b) {
        final cmp = a.priority.compareTo(b.priority);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    return List<ShellNativeExtension>.unmodifiable(list);
  }

  Map<String, String> get shaderAssets =>
      Map<String, String>.unmodifiable(_shaderAssets);

  String? shaderAssetFor(String shaderId) => _shaderAssets[shaderId];

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  void registerExtension(ShellNativeExtension extension) {
    _extensions[extension.id] = extension;
    _notify();
  }

  void registerAll(Iterable<ShellNativeExtension> extensions) {
    var changed = false;
    for (final ext in extensions) {
      if (identical(_extensions[ext.id], ext)) continue;
      _extensions[ext.id] = ext;
      changed = true;
    }
    if (changed) _notify();
  }

  void registerShaderAsset(String shaderId, String assetPath) {
    final cleanId = shaderId.trim();
    final cleanAsset = assetPath.trim();
    if (cleanId.isEmpty || cleanAsset.isEmpty) return;
    _shaderAssets[cleanId] = cleanAsset;
    _notify();
  }

  /// Applies all unapplied extensions in ascending [ShellNativeExtension.priority]
  /// order so higher-priority extensions deterministically win overrides.
  int applyAll({
    ShellManifestRegistry? manifests,
    KitWidgetRegistry? widgets,
    KitTileRegistry? tiles,
    bool force = false,
  }) {
    final ctx = ShellNativeExtensionContext(
      manifests: manifests ?? shellManifestRegistry,
      widgets: widgets ?? kitWidgetRegistry,
      tiles: tiles ?? kitTileRegistry,
      registerShaderAsset: registerShaderAsset,
    );
    var applied = 0;
    for (final ext in extensions) {
      if (!force && _appliedIds.contains(ext.id)) continue;
      for (final asset in ext.shaderAssets) {
        final name = asset.split('/').last.replaceAll('.frag', '');
        if (name.isNotEmpty) {
          _shaderAssets['${ext.id}:$name'] = asset;
        }
      }
      ext.register(ctx);
      _appliedIds.add(ext.id);
      applied++;
    }
    if (applied > 0) _notify();
    return applied;
  }

  void resetForTest() {
    _extensions.clear();
    _shaderAssets.clear();
    _appliedIds.clear();
    _notify();
  }
}

final ShellNativeExtensionRegistry shellNativeExtensions =
    ShellNativeExtensionRegistry();

/// Sanitizes a user-provided pack id into a valid Dart package identifier.
String sanitizeNativePackId(String raw) {
  final lower = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
  final collapsed = lower.replaceAll(RegExp(r'_+'), '_');
  final trimmed = collapsed.replaceAll(RegExp(r'^_+|_+$'), '');
  if (trimmed.isEmpty) return 'custom_native_pack';
  if (RegExp(r'^[0-9]').hasMatch(trimmed)) return 'pack_$trimmed';
  return trimmed;
}

String _pascalCase(String snake) => snake
    .split('_')
    .where((p) => p.isNotEmpty)
    .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
    .join();

/// Scaffolds a ready-to-install standalone Denial `@Plugin()` package providing
/// `@Provides(ShellNativeExtension)` with a sample `.frag` shader inside
/// `<parentDir>/<packId>/`.
Future<Directory> scaffoldNativeExtensionPack({
  required Directory parentDir,
  required String packId,
  String? displayName,
  Directory? packagesBaseDir,
}) async {
  final id = sanitizeNativePackId(packId);
  final className = '${_pascalCase(id)}NativeExtension';
  final title = (displayName?.trim().isNotEmpty == true)
      ? displayName!.trim()
      : _pascalCase(id);
  final packDir = Directory('${parentDir.path}/$id');
  final libDir = Directory('${packDir.path}/lib');
  final shaderDir = Directory('${packDir.path}/shaders');
  await libDir.create(recursive: true);
  await shaderDir.create(recursive: true);

  final useRelative =
      packagesBaseDir == null ||
      packagesBaseDir.absolute.path ==
          Directory('${parentDir.parent.path}/packages').absolute.path;
  final designPath = useRelative
      ? '../../packages/denial_design'
      : '${packagesBaseDir.absolute.path}/denial_design';
  final servicesPath = useRelative
      ? '../../packages/denial_services'
      : '${packagesBaseDir.absolute.path}/denial_services';
  final enginePath = useRelative
      ? '../../packages/denial_module_engine'
      : '${packagesBaseDir.absolute.path}/denial_module_engine';

  await File('${packDir.path}/pubspec.yaml').writeAsString('''
name: $id
description: Standalone Denial Shell @Plugin() desktop extension ($title).
publish_to: none
version: 0.0.0

environment:
  sdk: ^3.13.0
  flutter: '>=3.47.5 <3.51.0'

dependencies:
  denial_design:
    path: $designPath
  denial_module_engine:
    path: $enginePath
  denial_sdk: '0.0.0'
  denial_services:
    path: $servicesPath
  flutter:
    sdk: flutter

flutter:
  shaders:
    - shaders/ambient_glow.frag

denial_plugin:
  schema: 1
  name: $title
  provides:
    - contract: package:denial_module_engine/shell_native_extensions.dart#ShellNativeExtension
''');

  await File('${libDir.path}/$id.dart').writeAsString('''
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';
import 'package:denial_sdk/composition.dart';

@Provides(ShellNativeExtension)
final class $className implements ShellNativeExtension {
  const $className();

  @override
  String get id => '$id';

  @override
  String get name => '$title';

  @override
  String get version => '0.1.0';

  @override
  int get priority => 10;

  @override
  List<String> get shaderAssets => const <String>[
    'packages/$id/shaders/ambient_glow.frag',
  ];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerShaderAsset(
      '$id:ambient_glow',
      'packages/$id/shaders/ambient_glow.frag',
    );
  }
}
''');

  await File('${shaderDir.path}/ambient_glow.frag').writeAsString('''
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uSize, vec2(1.0));
  float wave = 0.5 + 0.5 * sin(uTime + uv.x * 6.2831);
  fragColor = vec4(0.18 + 0.25 * wave, 0.42, 0.85, 0.35);
}
''');

  return packDir;
}
