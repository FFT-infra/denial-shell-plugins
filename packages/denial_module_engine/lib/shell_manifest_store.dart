/// Pure-Dart atomic disk persistence + anti-brick quarantine loader for user
/// `ShellManifest` overrides (`manifests/<id>.json`) and per-manifest settings.
library;

import 'dart:io';

import 'package:denial_design/kit_store.dart' show kitStore;

import 'shell_manifest_guard.dart';
import 'shell_surface_manifest.dart';

const String _kActiveOverrideStoreKey = 'activeShellManifestOverride';
const String _kManifestSettingsStoreKey = 'manifestSettings';

String _safeManifestFilename(String id) {
  final clean = id.trim().replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
  return clean.isEmpty ? 'override' : clean;
}

/// Resolves the `manifests/` directory adjacent to [kitStore.file].
Directory? shellManifestOverridesDirectory() {
  final base = kitStore.file;
  if (base == null) return null;
  return Directory('${base.parent.path}/manifests');
}

/// Writes [manifest] atomically to `manifests/<id>.json` so Route 2 scripts,
/// IPC overrides, and Module Studio edits survive shell restarts.
bool savePersistedManifestOverride(ShellManifest manifest) {
  final dir = shellManifestOverridesDirectory();
  if (dir == null || !kitStore.mayWrite) return false;
  try {
    dir.createSync(recursive: true);
    final name = _safeManifestFilename(manifest.id);
    final target = File('${dir.path}/$name.json');
    final temp = File('${dir.path}/$name.json.tmp.$pid');
    temp.writeAsStringSync(manifest.toJsonString());
    temp.renameSync(target.path);
    return true;
  } catch (_) {
    return false;
  }
}

/// Removes persisted JSON file for manifest [id] if present.
void deletePersistedManifestOverride(String id) {
  final dir = shellManifestOverridesDirectory();
  if (dir == null || !dir.existsSync()) return;
  try {
    final file = File('${dir.path}/${_safeManifestFilename(id)}.json');
    if (file.existsSync()) file.deleteSync();
  } catch (_) {}
}

/// Deletes all persisted manifest override JSON files and active override key.
void clearPersistedManifestOverrides() {
  setPersistedActiveManifestId(null);
  final dir = shellManifestOverridesDirectory();
  if (dir == null || !dir.existsSync()) return;
  try {
    for (final entity in dir.listSync()) {
      if (entity is File && entity.path.endsWith('.json')) {
        entity.deleteSync();
      }
    }
  } catch (_) {}
}

/// Reads/writes the persisted active manifest override ID in `kitStore`.
String? readPersistedActiveManifestId() {
  try {
    final raw = kitStore.read()[_kActiveOverrideStoreKey];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  } catch (_) {}
  return null;
}

void setPersistedActiveManifestId(String? id) {
  try {
    if (!kitStore.mayWrite) return;
    kitStore.put(
      _kActiveOverrideStoreKey,
      id != null && id.trim().isNotEmpty ? id.trim() : null,
    );
  } catch (_) {}
}

/// Reads all valid persisted manifest overrides from disk, quarantining any
/// corrupt or incompatible `.json` files via [ShellManifestGuard].
({List<ShellManifest> manifests, String? activeId, List<String> diagnostics})
loadPersistedManifestOverrides({ShellManifest? Function(String id)? resolve}) {
  final manifests = <ShellManifest>[];
  final diagnostics = <String>[];
  final dir = shellManifestOverridesDirectory();
  if (dir != null && dir.existsSync()) {
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      for (final entity in dir.listSync()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        try {
          final rawJson = entity.readAsStringSync();
          final parsed = ShellManifestGuard.parseJsonString(
            rawJson,
            resolveFallback: (id) => resolve?.call(id),
          );
          if (parsed.manifest != null && !parsed.usedFallback) {
            manifests.add(parsed.manifest!);
          } else {
            final qPath = ShellManifestGuard.quarantinePath(entity.path, nowMs);
            entity.renameSync(qPath);
            diagnostics.add(
              'Quarantined invalid manifest ${entity.path}: ${parsed.diagnostics.join('; ')}',
            );
          }
        } catch (err) {
          diagnostics.add('Failed loading ${entity.path}: $err');
        }
      }
    } catch (_) {}
  }
  return (
    manifests: manifests,
    activeId: readPersistedActiveManifestId(),
    diagnostics: diagnostics,
  );
}

/// Reads per-manifest settings map from `kitStore`.
Map<String, Object?> readPersistedManifestSettings(String manifestId) {
  try {
    final all = kitStore.read()[_kManifestSettingsStoreKey];
    if (all is Map && all[manifestId] is Map) {
      final m = all[manifestId] as Map;
      return <String, Object?>{
        for (final e in m.entries)
          if (e.key is String) e.key as String: e.value,
      };
    }
  } catch (_) {}
  return const <String, Object?>{};
}

/// Persists [settings] for [manifestId] into `kitStore`.
void savePersistedManifestSettings(
  String manifestId,
  Map<String, Object?> settings,
) {
  try {
    if (!kitStore.mayWrite) return;
    final raw = kitStore.read()[_kManifestSettingsStoreKey];
    final nextAll = <String, Object?>{
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String) e.key as String: e.value,
    };
    if (settings.isEmpty) {
      nextAll.remove(manifestId);
    } else {
      nextAll[manifestId] = Map<String, Object?>.of(settings);
    }
    kitStore.put(_kManifestSettingsStoreKey, nextAll);
  } catch (_) {}
}
