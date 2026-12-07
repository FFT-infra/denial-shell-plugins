/// Clones any active built-in or registry [ShellManifest] into a clean,
/// hot-editable CommonJS script shell pack under `<rootDir>/shells/<packId>/`,
/// and toggles `package.json` `enabled` flags atomically.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_services/shell_action_envelope.dart';

import '../../mod_schema.dart';
import '../../shell_surface_manifest.dart';

/// Walks every surface (`root`, `subpages`, `states`) of [manifest] and
/// collects all non-default script action permissions required so cloned
/// shells retain full interactive fidelity without stripping actions.
List<String> collectRequiredManifestPermissions(ShellManifest manifest) {
  final perms = <String>{};

  void inspectAction(KitModAction? action) {
    if (action == null || !action.isActive) return;
    final env = action.toEnvelope();
    if (env == null) return;
    final canonical = env.canonicalId;
    if (canonical.isEmpty) return;
    if (!ShellActionDispatcher.isAllowedForScript(
      canonical,
      const <String>{},
    )) {
      perms.add(canonical);
    }
  }

  void walkNode(KitModNode node) {
    inspectAction(node.onTap);
    inspectAction(node.onSecondaryTap);
    inspectAction(node.onMiddleTap);
    inspectAction(node.onDoubleTap);
    inspectAction(node.onLongPress);
    inspectAction(node.onChanged);
    inspectAction(node.onScrollUp);
    inspectAction(node.onScrollDown);
    inspectAction(node.onSubmit);
    inspectAction(node.onHoverEnter);
    inspectAction(node.onHoverExit);
    inspectAction(node.onPointerDown);
    inspectAction(node.onPointerMove);
    inspectAction(node.onPointerUp);
    inspectAction(node.onHover);
    inspectAction(node.onDrop);
    if (node.dragSource != null && node.dragSource!.isNotEmpty) {
      perms.add('clipboard.write');
    }
    for (final item in node.contextMenu) {
      inspectAction(item.action);
    }
    for (final cut in node.shortcuts) {
      inspectAction(cut.action);
    }
    for (final child in node.children) {
      walkNode(child);
    }
    if (node.popoverContent != null) walkNode(node.popoverContent!);
    if (node.itemTemplate != null) walkNode(node.itemTemplate!);
  }

  for (final surface in manifest.surfaces) {
    walkNode(surface.root);
    for (final sub in surface.subpages.values) {
      walkNode(sub.root);
    }
    for (final st in surface.states.values) {
      walkNode(st);
    }
  }
  return List<String>.unmodifiable(perms.toList()..sort());
}

/// Result returned after cloning a preset/manifest to disk as a JS shell pack.
class ScriptCloneResult {
  const ScriptCloneResult({
    required this.packId,
    required this.directoryPath,
    required this.files,
  });

  final String packId;
  final String directoryPath;
  final List<String> files;
}

String _sanitizePackId(String raw, String fallbackBase) {
  final base = raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
  if (base.isEmpty) return fallbackBase;
  return base.length > 48 ? base.substring(0, 48) : base;
}

String _nextAvailableShellId(Directory shellsDir, String baseId) {
  if (!Directory('${shellsDir.path}/$baseId').existsSync()) {
    return baseId;
  }
  for (var n = 2; n < 1000; n++) {
    final candidate = '${baseId}_$n';
    if (!Directory('${shellsDir.path}/$candidate').existsSync()) {
      return candidate;
    }
  }
  return '${baseId}_${DateTime.now().millisecondsSinceEpoch}';
}

/// Exports [manifest] into `<rootDirectory>/shells/<packId>/` with modular
/// `package.json`, `index.js`, `surfaces.js`, and `settings.js`.
ScriptCloneResult cloneManifestToScriptPack({
  required Directory rootDirectory,
  required ShellManifest manifest,
  String? targetId,
  String? targetName,
  String? targetZhName,
}) {
  final shellsDir = Directory('${rootDirectory.path}/shells')
    ..createSync(recursive: true);
  final rawDesired = (targetId != null && targetId.trim().isNotEmpty)
      ? targetId
      : 'custom_${manifest.id}';
  final sanitized = _sanitizePackId(rawDesired, 'custom_shell');
  final packId = _nextAvailableShellId(shellsDir, sanitized);
  final packDir = Directory('${shellsDir.path}/$packId')
    ..createSync(recursive: true);

  final displayName = (targetName != null && targetName.trim().isNotEmpty)
      ? targetName.trim()
      : '${manifest.name ?? manifest.id} JS';
  final displayZh = (targetZhName != null && targetZhName.trim().isNotEmpty)
      ? targetZhName.trim()
      : '${manifest.zhName ?? manifest.name ?? manifest.id} JS 脚本版';

  const encoder = JsonEncoder.withIndent('  ');
  final manifestMap = manifest.toJson();

  final requiredPerms = collectRequiredManifestPermissions(manifest);
  final packageJson = <String, Object?>{
    'id': packId,
    'name': displayName,
    'zhName': displayZh,
    'mode': 'shell',
    'main': 'index.js',
    'enabled': true,
    'active': false,
    'fallbackManifestId': manifest.fallbackManifestId.isNotEmpty
        ? manifest.fallbackManifestId
        : 'mac',
    'permissions': requiredPerms,
    'contributes': const <String, Object?>{
      'modes': <String>['shell'],
    },
  };

  final rawSchema = manifestMap['settingsSchema'] is List
      ? manifestMap['settingsSchema'] as List
      : const <Object?>[
          <String, Object?>{
            'key': 'accentBadge',
            'kind': 'toggle',
            'label': 'Show cloned shell indicator',
            'description': 'Custom toggle rendered by ManifestSettingsForm',
            'defaultValue': true,
          },
        ];

  final surfacesJs =
      '// Auto-cloned surfaces & layout tokens from "${manifest.id}".\n'
      '// Edit any surface below and save for instant hot reload.\n'
      'exports.LOOK = ${encoder.convert(manifestMap['look'])};\n'
      'exports.APPEARANCE = ${encoder.convert(manifestMap['appearance'] ?? const <String, Object?>{})};\n'
      'exports.SCREEN_CORNERS = ${encoder.convert(manifestMap['screenCorners'])};\n'
      'exports.SCREEN_FRAME = ${encoder.convert(manifestMap['screenFrame'])};\n'
      'exports.DEFAULTS = ${encoder.convert(manifestMap['defaults'] ?? const <String, Object?>{})};\n'
      'exports.DATA_SOURCES = ${encoder.convert(manifestMap['dataSources'] ?? const <Object?>[])};\n'
      'exports.SURFACES = ${encoder.convert(manifestMap['surfaces'] ?? const <Object?>[])};\n';

  final settingsJs =
      '// Declarative configuration schema rendered inside Settings -> Shell Packs.\n'
      'exports.SETTINGS_SCHEMA = ${encoder.convert(rawSchema)};\n';

  final indexJs = '''
// Modular QuickJS-ng Shell Pack cloned from "${manifest.id}".
var surfaces = require('./surfaces.js');
var schema = require('./settings.js');

settings.define(schema.SETTINGS_SCHEMA);
bus.subscribe(['time', 'palette']);

module.exports = function (ctx) {
  return ui.manifest({
    name: ${jsonEncode(displayName)},
    zhName: ${jsonEncode(displayZh)},
    look: surfaces.LOOK,
    appearance: surfaces.APPEARANCE,
    screenCorners: surfaces.SCREEN_CORNERS,
    screenFrame: surfaces.SCREEN_FRAME,
    defaults: surfaces.DEFAULTS,
    dataSources: surfaces.DATA_SOURCES,
    surfaces: surfaces.SURFACES
  });
};
''';

  final pkgPath = '${packDir.path}/package.json';
  final surfPath = '${packDir.path}/surfaces.js';
  final setPath = '${packDir.path}/settings.js';
  final idxPath = '${packDir.path}/index.js';

  File(pkgPath).writeAsStringSync('${encoder.convert(packageJson)}\n');
  File(surfPath).writeAsStringSync(surfacesJs);
  File(setPath).writeAsStringSync(settingsJs);
  File(idxPath).writeAsStringSync(indexJs);

  return ScriptCloneResult(
    packId: packId,
    directoryPath: packDir.path,
    files: const <String>['package.json', 'index.js', 'surfaces.js', 'settings.js'],
  );
}

/// Atomically toggles `"enabled"` inside a script pack's `package.json`.
bool setScriptPackEnabled({
  required Directory rootDirectory,
  required String packId,
  required bool enabled,
}) {
  final cleanId = packId.trim();
  if (cleanId.isEmpty || cleanId.contains('/') || cleanId.contains('..')) {
    return false;
  }
  Directory? targetDir;
  for (final group in const <String>['shells', 'extensions']) {
    final d = Directory('${rootDirectory.path}/$group/$cleanId');
    if (d.existsSync()) {
      targetDir = d;
      break;
    }
  }
  if (targetDir == null) return false;
  final pkgFile = File('${targetDir.path}/package.json');
  Map<String, Object?> pkg = <String, Object?>{'id': cleanId};
  if (pkgFile.existsSync()) {
    try {
      final decoded = jsonDecode(pkgFile.readAsStringSync());
      if (decoded is Map) {
        pkg = decoded.map<String, Object?>(
          (k, v) => MapEntry(k.toString(), v),
        );
      }
    } on Object {
      return false;
    }
  }
  pkg['enabled'] = enabled;
  const encoder = JsonEncoder.withIndent('  ');
  final tmp = File(
    '${pkgFile.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
  );
  tmp.writeAsStringSync('${encoder.convert(pkg)}\n', flush: true);
  tmp.renameSync(pkgFile.path);
  return true;
}

/// Atomically persists `"active": true` on [activePackId] (and `"active": false`
/// on every other shell pack under `<rootDirectory>/shells/`) so confirmed
/// Try-On shells survive restarts and rollbacks clear persistence cleanly.
bool setActiveScriptShellPack({
  required Directory rootDirectory,
  required String? activePackId,
}) {
  final shellsDir = Directory('${rootDirectory.path}/shells');
  if (!shellsDir.existsSync()) return activePackId == null;
  final target = activePackId?.trim();
  var foundTarget = target == null || target.isEmpty;
  const encoder = JsonEncoder.withIndent('  ');

  for (final entity in shellsDir.listSync(followLinks: false)) {
    if (entity is! Directory) continue;
    final dirName = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (dirName.startsWith('.')) continue;
    final pkgFile = File('${entity.path}/package.json');
    Map<String, Object?> pkg = <String, Object?>{'id': dirName};
    if (pkgFile.existsSync()) {
      try {
        final decoded = jsonDecode(pkgFile.readAsStringSync());
        if (decoded is Map) {
          pkg = decoded.map<String, Object?>(
            (k, v) => MapEntry(k.toString(), v),
          );
        }
      } on Object {
        continue;
      }
    }
    final id = (pkg['id'] is String ? pkg['id'] as String : dirName)
        .trim()
        .toLowerCase();
    final shouldBeActive = target != null && target.isNotEmpty && id == target;
    if (shouldBeActive) foundTarget = true;
    final currentlyActive = pkg['active'] == true;
    if (currentlyActive == shouldBeActive && pkgFile.existsSync()) continue;
    pkg['active'] = shouldBeActive;
    try {
      final tmp = File(
        '${pkgFile.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
      );
      tmp.writeAsStringSync('${encoder.convert(pkg)}\n', flush: true);
      tmp.renameSync(pkgFile.path);
    } on FileSystemException {
      return false;
    }
  }
  return foundTarget;
}
