/// Pure-Dart partial tree & surface patching utilities (`manifest.patch` and
/// `surface.patch`) enabling QuickJS / Luau scripts and IPC callers to mutate
/// individual properties or node subtrees without rewriting full manifests.
library;

import 'package:denial_design/kit_settings_blueprint.dart';

import 'kit_options.dart';
import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

Map<String, Object?> _asStringMap(Object? raw) {
  if (raw is! Map) return const <String, Object?>{};
  return <String, Object?>{
    for (final e in raw.entries)
      if (e.key is String) e.key as String: e.value,
  };
}

/// Recursively applies node property patches keyed by node `id` inside [node].
KitModNode patchModNodeTree(
  KitModNode node,
  Map<String, Map<String, Object?>> patchesById,
) {
  var next = node;
  final selfPatch = patchesById[node.id];
  if (selfPatch != null && selfPatch.isNotEmpty) {
    final nextOpts = selfPatch['atomOptions'] is Map
        ? <String, Object?>{
            ...node.atomOptions,
            ..._asStringMap(selfPatch['atomOptions']),
          }
        : null;
    next = next.copyWith(
      text: selfPatch['text'] is String ? selfPatch['text'] as String : null,
      zhText: selfPatch['zhText'] is String
          ? selfPatch['zhText'] as String
          : null,
      visibleWhen: selfPatch['visibleWhen'] is String
          ? selfPatch['visibleWhen'] as String
          : null,
      icon: selfPatch['icon'] is String ? selfPatch['icon'] as String : null,
      colorRole: selfPatch['colorRole'] is String
          ? selfPatch['colorRole'] as String
          : null,
      bgRole: selfPatch['bgRole'] is String
          ? selfPatch['bgRole'] as String
          : null,
      borderColorRole: selfPatch['borderColorRole'] is String
          ? selfPatch['borderColorRole'] as String
          : null,
      borderWidth: selfPatch['borderWidth'] is num
          ? (selfPatch['borderWidth'] as num).toDouble()
          : null,
      width: selfPatch['width'] is num
          ? (selfPatch['width'] as num).toDouble()
          : null,
      height: selfPatch['height'] is num
          ? (selfPatch['height'] as num).toDouble()
          : null,
      padding: selfPatch['padding'] is num
          ? (selfPatch['padding'] as num).toDouble()
          : null,
      gap: selfPatch['gap'] is num ? (selfPatch['gap'] as num).toDouble() : null,
      atomOptions: nextOpts == null
          ? null
          : Map<String, Object?>.unmodifiable(nextOpts),
    );
  }
  if (next.children.isNotEmpty) {
    var childChanged = false;
    final updatedChildren = <KitModNode>[];
    for (final child in next.children) {
      final patchedChild = patchModNodeTree(child, patchesById);
      if (!identical(patchedChild, child)) childChanged = true;
      updatedChildren.add(patchedChild);
    }
    if (childChanged) {
      next = next.copyWith(
        children: List<KitModNode>.unmodifiable(updatedChildren),
      );
    }
  }
  if (next.popoverContent != null) {
    final patchedPop = patchModNodeTree(next.popoverContent!, patchesById);
    if (!identical(patchedPop, next.popoverContent)) {
      next = next.copyWith(popoverContent: patchedPop);
    }
  }
  if (next.itemTemplate != null) {
    final patchedTpl = patchModNodeTree(next.itemTemplate!, patchesById);
    if (!identical(patchedTpl, next.itemTemplate)) {
      next = next.copyWith(itemTemplate: patchedTpl);
    }
  }
  return next;
}

/// Applies [patch] to surface [surfaceId] inside [base], supporting `enabled`,
/// `placement`, `lifecycle`, `chrome`, `config`, full `root` replacement, and
/// partial `patchNodes` keyed by node ID.
({ShellManifest? manifest, String? error}) patchShellSurface(
  ShellManifest base,
  String surfaceId,
  Map<String, Object?> patch,
) {
  final targetId = surfaceId.trim();
  if (targetId.isEmpty) {
    return (manifest: null, error: 'missing surfaceId');
  }
  final index = base.surfaces.indexWhere((s) => s.id == targetId);
  if (index < 0) {
    return (manifest: null, error: 'surface not found: $targetId');
  }
  var updated = base.surfaces[index].applyPatch(patch);
  if (patch['root'] is Map) {
    updated = updated.copyWith(
      root: KitModNode.fromJson(
        patch['root'],
        fallbackId: '${targetId}_root',
      ),
    );
  }
  if (patch['patchNodes'] is Map) {
    final rawNodePatches = patch['patchNodes'] as Map;
    final nodePatches = <String, Map<String, Object?>>{
      for (final e in rawNodePatches.entries)
        if (e.key is String && e.value is Map)
          e.key as String: _asStringMap(e.value),
    };
    if (nodePatches.isNotEmpty) {
      updated = updated.copyWith(
        root: patchModNodeTree(updated.root, nodePatches),
      );
    }
  }
  final nextSurfaces = List<ShellSurfaceSpec>.of(base.surfaces);
  nextSurfaces[index] = updated;
  return (
    manifest: base.copyWith(
      surfaces: List<ShellSurfaceSpec>.unmodifiable(nextSurfaces),
    ),
    error: null,
  );
}

/// Applies top-level manifest [patch] (`screenCorners`, `screenFrame`,
/// `defaults`, `addSurfaces`, `removeSurfaceIds`, `surfaces`, `dataSources`) onto
/// [base].
({ShellManifest manifest, List<String> errors}) patchShellManifest(
  ShellManifest base,
  Map<String, Object?> patch,
) {
  final errors = <String>[];
  var next = base;

  if (patch['screenCorners'] is Map) {
    next = next.copyWith(
      screenCorners: ShellScreenCornersSpec.fromJson(<String, Object?>{
        ...next.screenCorners.toJson(),
        ..._asStringMap(patch['screenCorners']),
      }),
    );
  }
  if (patch['screenFrame'] is Map) {
    next = next.copyWith(
      screenFrame: ShellScreenFrameSpec.fromJson(<String, Object?>{
        ...next.screenFrame.toJson(),
        ..._asStringMap(patch['screenFrame']),
      }),
    );
  }
  if (patch['name'] is String) {
    next = next.copyWith(name: patch['name'] as String);
  }
  if (patch['zhName'] is String) {
    next = next.copyWith(zhName: patch['zhName'] as String);
  }
  if (patch['look'] is String) {
    next = next.copyWith(look: patch['look'] as String);
  }
  if (patch['appearance'] is Map) {
    next = next.copyWith(
      appearance: Map<String, Object?>.unmodifiable(<String, Object?>{
        ...next.appearance,
        ..._asStringMap(patch['appearance']),
      }),
    );
  }
  if (patch['defaults'] is Map) {
    next = next.copyWith(
      defaults: Map<String, Object?>.unmodifiable(<String, Object?>{
        ...next.defaults,
        ..._asStringMap(patch['defaults']),
      }),
    );
  }
  if (patch['settingsSchema'] is List) {
    final schema = <KitPartOption>[];
    for (final item in patch['settingsSchema'] as List) {
      final parsed = KitPartOption.fromJson(item);
      if (parsed != null) schema.add(parsed);
    }
    next = next.copyWith(
      settingsSchema: List<KitPartOption>.unmodifiable(schema),
    );
  }
  if (patch.containsKey('settingsBlueprint')) {
    final parsedBp = ShellSettingsBlueprint.fromJson(
      patch['settingsBlueprint'],
    );
    if (parsedBp != null) {
      next = next.copyWith(settingsBlueprint: parsedBp);
    }
  }
  if (patch['extensions'] is Map) {
    next = next.copyWith(
      extensions: Map<String, Object?>.unmodifiable(<String, Object?>{
        ...next.extensions,
        ..._asStringMap(patch['extensions']),
      }),
    );
  }
  if (patch['dataSources'] is List) {
    final sources = <KitModDataSource>[];
    for (final raw in patch['dataSources'] as List) {
      final parsed = KitModDataSource.fromJson(raw);
      if (parsed != null) sources.add(parsed);
    }
    next = next.copyWith(
      dataSources: List<KitModDataSource>.unmodifiable(sources),
    );
  }

  final surfaces = List<ShellSurfaceSpec>.of(next.surfaces);
  if (patch['removeSurfaceIds'] is List) {
    final drop = <String>{
      for (final id in patch['removeSurfaceIds'] as List)
        if (id is String && id.trim().isNotEmpty) id.trim(),
    };
    surfaces.removeWhere((s) => drop.contains(s.id));
  }
  if (patch['addSurfaces'] is List) {
    for (final item in patch['addSurfaces'] as List) {
      final parsed = ShellSurfaceSpec.fromJson(item);
      if (parsed == null) {
        errors.add('invalid addSurfaces entry');
        continue;
      }
      final idx = surfaces.indexWhere((s) => s.id == parsed.id);
      if (idx >= 0) {
        surfaces[idx] = parsed;
      } else {
        surfaces.add(parsed);
      }
    }
  }
  next = next.copyWith(
    surfaces: List<ShellSurfaceSpec>.unmodifiable(surfaces),
  );

  if (patch['surfaces'] is Map) {
    for (final entry in (patch['surfaces'] as Map).entries) {
      if (entry.key is! String || entry.value is! Map) continue;
      final res = patchShellSurface(
        next,
        entry.key as String,
        _asStringMap(entry.value),
      );
      if (res.manifest != null) {
        next = res.manifest!;
      } else if (res.error != null) {
        errors.add(res.error!);
      }
    }
  }
  return (manifest: next, errors: errors);
}
