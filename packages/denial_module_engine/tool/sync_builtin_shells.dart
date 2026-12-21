/// Materializes the 8 official Denial Shell desktop styles as standard
/// single-folder packs under `repo/shells/<id>/` (`pack.json`, `look.json`,
/// `window_frame.json`, `manifest.json`) and embeds them deterministically into
/// `packages/denial_module_engine/lib/src/builtin_shell_packs.g.dart`.
///
/// Usage (from `packages/denial_module_engine/`):
///   dart run tool/sync_builtin_shells.dart            # export + embed
///   dart run tool/sync_builtin_shells.dart --embed    # embed existing repo/shells/ edits
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/desktop_pack_composer.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';

const List<String> _officialIds = <String>[
  'mac',
  'taskbar',
  'gnome',
  'plasma',
  'cosmic',
  'omarchy',
  'capsule',
  'material',
];

String _encodeCompactJsonLiteral(String content) {
  final compact = jsonEncode(jsonDecode(content));
  return jsonEncode(compact);
}

void main(List<String> args) {
  final embedOnly = args.contains('--embed') || args.contains('--sync-only');
  final pkgDir = Directory.current.absolute;
  final repoRoot = pkgDir.parent.parent;
  final shellsRoot = Directory('${repoRoot.path}/shells')
    ..createSync(recursive: true);

  registerCoreShellManifests();
  const enc = JsonEncoder.withIndent('  ');

  if (!embedOnly) {
    for (final preset in ShellPreset.all) {
      final manifest = shellManifestRegistry.resolve(preset.id);
      if (manifest == null) {
        throw StateError('Missing core ShellManifest for preset "${preset.id}"');
      }
      final look = KitLook.builtin(preset.look) ?? KitLook.mac;
      final wf =
          manifest.windowFrame ??
          look.windowFrame ??
          KitWindowFrameSpec.forArchetype(look.archetype);

      final recipe = DesktopPackSlotRecipe.fromBuiltinPreset(
        preset,
        id: preset.id,
        name: manifest.name ?? preset.label,
        zhName: manifest.zhName ?? manifest.name ?? preset.label,
      );

      final packDir = Directory('${shellsRoot.path}/${preset.id}')
        ..createSync(recursive: true);

      final defaults = <String, Object?>{
        ...manifest.defaults,
        'barMode': preset.barMode,
        'dockVisible': preset.dockVisible ?? true,
        'bar': preset.bar,
        'dock': preset.dock,
      };

      final fullManifest = manifest.copyWith(
        look: look.id,
        windowFrame: wf,
        defaults: defaults,
      );

      final packMeta = <String, Object?>{
        'id': preset.id,
        'name': manifest.name ?? preset.label,
        'zhName': manifest.zhName ?? manifest.name ?? preset.label,
        'version': '1.0.0',
        'kind': 'shell',
        'builtin': true,
        'slots': <String>[
          'windowFrame',
          for (final s in fullManifest.surfaces)
            if (s.slot.isNotEmpty) s.slot,
        ],
        'composer': recipe.toJson(),
      };

      final lookJson = <String, Object?>{
        ...look.toJson(),
        'id': look.id,
        'chrome': look.effectiveChrome.toJson(),
        'windowFrame': wf.toJson(),
      };

      File('${packDir.path}/pack.json')
          .writeAsStringSync('${enc.convert(packMeta)}\n');
      File('${packDir.path}/look.json')
          .writeAsStringSync('${enc.convert(lookJson)}\n');
      File('${packDir.path}/window_frame.json')
          .writeAsStringSync('${enc.convert(wf.toJson())}\n');
      File('${packDir.path}/manifest.json')
          .writeAsStringSync('${enc.convert(fullManifest.toJson())}\n');
    }
  }

  // Embed repo/shells/<id>/*.json deterministically into pure-Dart source.
  final buf = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT EDIT BY HAND.')
    ..writeln('// Source of truth: repo/shells/<id>/{pack,look,window_frame,manifest}.json')
    ..writeln('// Regenerate with: dart run tool/sync_builtin_shells.dart --embed')
    ..writeln('library;')
    ..writeln()
    ..writeln('/// Raw JSON files for a single embedded built-in desktop style folder.')
    ..writeln('class BuiltinShellPackFiles {')
    ..writeln('  const BuiltinShellPackFiles({')
    ..writeln('    required this.id,')
    ..writeln('    required this.packJson,')
    ..writeln('    required this.lookJson,')
    ..writeln('    required this.windowFrameJson,')
    ..writeln('    required this.manifestJson,')
    ..writeln('  });')
    ..writeln()
    ..writeln('  final String id;')
    ..writeln('  final String packJson;')
    ..writeln('  final String lookJson;')
    ..writeln('  final String windowFrameJson;')
    ..writeln('  final String manifestJson;')
    ..writeln('}')
    ..writeln()
    ..writeln('/// All 8 official single-folder desktop styles embedded for synchronous')
    ..writeln('/// pure-Dart parsing through the exact same pipeline as user directory styles.')
    ..writeln('const List<BuiltinShellPackFiles> kBuiltinShellPackFiles = <BuiltinShellPackFiles>[');

  for (final id in _officialIds) {
    final dir = Directory('${shellsRoot.path}/$id');
    if (!dir.existsSync()) {
      throw StateError('Missing official shell folder: ${dir.path}');
    }
    final packJson = File('${dir.path}/pack.json').readAsStringSync();
    final lookJson = File('${dir.path}/look.json').readAsStringSync();
    final wfJson = File('${dir.path}/window_frame.json').readAsStringSync();
    final manifestJson = File('${dir.path}/manifest.json').readAsStringSync();

    buf
      ..writeln('  BuiltinShellPackFiles(')
      ..writeln("    id: '$id',")
      ..writeln('    packJson: ${_encodeCompactJsonLiteral(packJson)},')
      ..writeln('    lookJson: ${_encodeCompactJsonLiteral(lookJson)},')
      ..writeln('    windowFrameJson: ${_encodeCompactJsonLiteral(wfJson)},')
      ..writeln('    manifestJson: ${_encodeCompactJsonLiteral(manifestJson)},')
      ..writeln('  ),');
  }
  buf.writeln('];');

  final outFile = File('${pkgDir.path}/lib/src/builtin_shell_packs.g.dart');
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(buf.toString());

  stdout.writeln(
    'Synced ${_officialIds.length} official single-folder styles -> ${shellsRoot.path} & ${outFile.path}',
  );
}
