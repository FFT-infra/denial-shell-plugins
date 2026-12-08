#!/usr/bin/env dart
/// Scans compiled native Dart extension packs (`native_packs/<packId>/` or
/// `--dir <path>`) and regenerates
/// `plugins/denial_shell/lib/generated_native_extensions.g.dart`.
///
/// Usage:
///   dart tools/sync_native_packs.dart [--dir <packsDir>] [--dry-run]
///   dart tools/sync_native_packs.dart --scaffold <packId> [--dir <packsDir>] [--name "<Title>"]
library;

import 'dart:convert';
import 'dart:io';

class _NativePackRecord {
  const _NativePackRecord({
    required this.id,
    required this.packageName,
    required this.entrypoint,
    required this.extensionClass,
    required this.directoryPath,
  });

  final String id;
  final String packageName;
  final String entrypoint;
  final String extensionClass;
  final String directoryPath;
}

String _sanitizePackId(String raw) {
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

Future<void> _scaffold(Directory packsDir, String rawId, String? name) async {
  final id = _sanitizePackId(rawId);
  final className = '${_pascalCase(id)}NativeExtension';
  final title = (name != null && name.trim().isNotEmpty)
      ? name.trim()
      : _pascalCase(id);
  final packDir = Directory('${packsDir.path}/$id');
  final libDir = Directory('${packDir.path}/lib');
  final shaderDir = Directory('${packDir.path}/shaders');
  await libDir.create(recursive: true);
  await shaderDir.create(recursive: true);

  await File('${packDir.path}/pubspec.yaml').writeAsString('''
name: $id
description: Compile-time native Denial Shell extension ($title).
publish_to: none
version: 0.1.0

environment:
  sdk: ^3.13.0
  flutter: 3.47.5

dependencies:
  denial_design:
    path: ../../packages/denial_design
  denial_module_engine:
    path: ../../packages/denial_module_engine
  flutter:
    sdk: flutter

flutter:
  shaders:
    - shaders/ambient_glow.frag
''');

  await File('${packDir.path}/denial_native_pack.json').writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'id': id,
      'name': title,
      'version': '0.1.0',
      'packageName': id,
      'entrypoint': 'package:$id/$id.dart',
      'extensionClass': className,
      'enabled': true,
      'shaders': <String>['packages/$id/shaders/ambient_glow.frag'],
    })}\n',
  );

  await File('${libDir.path}/$id.dart').writeAsString('''
import 'package:denial_module_engine/kit_module_schema.dart';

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

  stdout.writeln('Scaffolded native extension pack at: ${packDir.path}');
}

List<_NativePackRecord> _discoverPacks(Directory packsDir) {
  if (!packsDir.existsSync()) return const <_NativePackRecord>[];
  final out = <_NativePackRecord>[];
  final entries = packsDir.listSync(followLinks: false)
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final ent in entries) {
    if (ent is! Directory) continue;
    final metaFile = File('${ent.path}/denial_native_pack.json');
    final pubspecFile = File('${ent.path}/pubspec.yaml');
    if (!metaFile.existsSync() || !pubspecFile.existsSync()) continue;
    try {
      final decoded = jsonDecode(metaFile.readAsStringSync());
      if (decoded is! Map) continue;
      if (decoded['enabled'] == false) continue;
      final id = (decoded['id'] ?? '').toString().trim();
      final pkg = (decoded['packageName'] ?? id).toString().trim();
      final entry = (decoded['entrypoint'] ?? 'package:$pkg/$pkg.dart')
          .toString()
          .trim();
      final cls = (decoded['extensionClass'] ?? '').toString().trim();
      if (id.isEmpty || pkg.isEmpty || entry.isEmpty || cls.isEmpty) continue;
      out.add(
        _NativePackRecord(
          id: id,
          packageName: pkg,
          entrypoint: entry,
          extensionClass: cls,
          directoryPath: ent.absolute.path,
        ),
      );
    } on Object catch (err) {
      stderr.writeln('Skipping malformed native pack at ${ent.path}: $err');
    }
  }
  return out;
}

String _renderGeneratedDart(List<_NativePackRecord> packs) {
  final buf = StringBuffer()
    ..writeln('// GENERATED FILE - managed by `dart tools/sync_native_packs.dart`.')
    ..writeln('// Do not edit manually when using compiled native extension packs.')
    ..writeln()
    ..writeln("import 'package:denial_module_engine/shell_native_extensions.dart';");
  for (var i = 0; i < packs.length; i++) {
    buf.writeln("import '${packs[i].entrypoint}' as _ext$i;");
  }
  buf
    ..writeln()
    ..writeln('/// Compiled native Dart extensions registered into `shellNativeExtensions`')
    ..writeln('/// during `_ensureShellStudioReady`.')
    ..writeln('const List<ShellNativeExtension> kCompiledNativeExtensions =');
  if (packs.isEmpty) {
    buf.writeln('    <ShellNativeExtension>[];');
  } else {
    buf.writeln('    <ShellNativeExtension>[');
    for (var i = 0; i < packs.length; i++) {
      buf.writeln('      _ext$i.${packs[i].extensionClass}(),');
    }
    buf.writeln('    ];');
  }
  return buf.toString();
}

Future<void> main(List<String> args) async {
  final repoRoot = Directory.current;
  String? customDir;
  String? scaffoldId;
  String? scaffoldName;
  var dryRun = false;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--dir':
        if (i + 1 < args.length) customDir = args[++i];
      case '--scaffold':
        if (i + 1 < args.length) scaffoldId = args[++i];
      case '--name':
        if (i + 1 < args.length) scaffoldName = args[++i];
      case '--dry-run':
        dryRun = true;
    }
  }

  final packsDir = Directory(
    customDir ?? '${repoRoot.path}/native_packs',
  );

  if (scaffoldId != null && scaffoldId.isNotEmpty) {
    await _scaffold(packsDir, scaffoldId, scaffoldName);
    return;
  }

  final packs = _discoverPacks(packsDir);
  final generated = _renderGeneratedDart(packs);
  final outFile = File(
    '${repoRoot.path}/plugins/denial_shell/lib/generated_native_extensions.g.dart',
  );

  if (dryRun) {
    stdout.writeln('Discovered ${packs.length} native pack(s):');
    for (final p in packs) {
      stdout.writeln('  - ${p.id} (${p.packageName} -> ${p.extensionClass})');
    }
    stdout.writeln('--- generated_native_extensions.g.dart ---');
    stdout.write(generated);
    return;
  }

  await outFile.writeAsString(generated);
  stdout.writeln(
    'Updated ${outFile.path} with ${packs.length} compiled native extension(s).',
  );
}
