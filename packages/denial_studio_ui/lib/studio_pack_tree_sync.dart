/// Pure-Dart bidirectional surface-tree serializer and `surfaces.js` /
/// `surfaces.json` / `studio_layout.json` patcher for Studio 2.0.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';

/// Surface option discovered inside a loaded or persisted QuickJS script pack.
class StudioPackSurfaceOption {
  const StudioPackSurfaceOption({
    required this.surfaceId,
    required this.role,
    required this.slot,
    required this.spec,
    this.subpageId,
  });

  final String surfaceId;
  final ShellSurfaceRole role;
  final String slot;
  final ShellSurfaceSpec spec;
  final String? subpageId;

  String get displayId =>
      subpageId == null ? surfaceId : '$surfaceId ($subpageId)';
}

/// Outcome of applying a visual `KitModSpec` tree back into a QuickJS pack.
class StudioPackSyncResult {
  const StudioPackSyncResult({
    required this.ok,
    required this.targetFile,
    required this.message,
    this.reloaded = false,
  });

  final bool ok;
  final String targetFile;
  final String message;
  final bool reloaded;
}

/// Builds a [KitModSpec] from a pack's live mounted surfaces or disk fallback
/// files (`surfaces.json`, `surfaces.js`, `studio_layout.json`).
KitModSpec loadPackSurfaceAsModSpec({
  required ScriptPackMeta meta,
  required List<ShellSurfaceSpec> liveSurfaces,
  required ShellManifest? shellManifest,
  required File? Function(String relativePath) resolveSafeFile,
  String? surfaceId,
  String? subpageId,
}) {
  if (liveSurfaces.isNotEmpty) {
    final target = surfaceId != null && surfaceId.isNotEmpty
        ? liveSurfaces.where((s) => s.id == surfaceId).firstOrNull ??
              liveSurfaces.first
        : liveSurfaces.first;
    final mod = target.toModSpec(
      subpageId: subpageId,
      manifestDataSources:
          shellManifest?.dataSources ?? const <KitModDataSource>[],
    );
    return mod.copyWith(
      id: 'pack.${meta.id}.${target.id}${subpageId != null ? '.$subpageId' : ''}',
      name: subpageId != null
          ? '${meta.name} / ${target.id} ($subpageId)'
          : '${meta.name} / ${target.id}',
      description: 'Live surface from pack "${meta.id}"',
    );
  }

  final fromDisk = _readFallbackSpecFromDisk(
    meta: meta,
    resolveSafeFile: resolveSafeFile,
    surfaceId: surfaceId,
    subpageId: subpageId,
  );
  if (fromDisk != null) return fromDisk;

  return KitModSpec(
    id: 'pack.${meta.id}.preview',
    name: meta.name,
    description: 'QuickJS pack "${meta.id}"',
    icon: 'terminal',
    hosts: <KitModHost>{
      meta.mode == ScriptPackMode.shell
          ? KitModHost.controlCenter
          : KitModHost.widget,
    },
    root: KitModNode(
      id: '${meta.id}_root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 12,
      radius: 16,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: '${meta.id}_title',
          kind: KitModNodeKind.text,
          text: meta.name,
          fontWeight: 'semibold',
        ),
        KitModNode(
          id: '${meta.id}_hint',
          kind: KitModNodeKind.text,
          text: 'Edit ${meta.mainFile} in Code / JS',
          colorRole: 'secondary',
          fontSize: 11.5,
        ),
      ],
    ),
  );
}

KitModSpec? _readFallbackSpecFromDisk({
  required ScriptPackMeta meta,
  required File? Function(String relativePath) resolveSafeFile,
  String? surfaceId,
  String? subpageId,
}) {
  final surfJsonFile = resolveSafeFile('surfaces.json');
  if (surfJsonFile != null && surfJsonFile.existsSync()) {
    try {
      final decoded = jsonDecode(surfJsonFile.readAsStringSync());
      final list = decoded is List ? decoded : <Object?>[decoded];
      for (final item in list) {
        final spec = ShellSurfaceSpec.fromJson(item);
        if (spec != null && (surfaceId == null || spec.id == surfaceId)) {
          return spec.toModSpec(subpageId: subpageId).copyWith(
            id: 'pack.${meta.id}.${spec.id}${subpageId != null ? '.$subpageId' : ''}',
            name: subpageId != null
                ? '${meta.name} / ${spec.id} ($subpageId)'
                : '${meta.name} / ${spec.id}',
          );
        }
      }
    } on Object {
      // Ignore malformed JSON disk fallback.
    }
  }
  final surfJsFile = resolveSafeFile('surfaces.js');
  if (surfJsFile != null && surfJsFile.existsSync()) {
    final parsed = extractSurfacesArrayFromJs(surfJsFile.readAsStringSync());
    if (parsed != null) {
      for (final item in parsed) {
        final spec = ShellSurfaceSpec.fromJson(item);
        if (spec != null && (surfaceId == null || spec.id == surfaceId)) {
          return spec.toModSpec(subpageId: subpageId).copyWith(
            id: 'pack.${meta.id}.${spec.id}${subpageId != null ? '.$subpageId' : ''}',
            name: subpageId != null
                ? '${meta.name} / ${spec.id} ($subpageId)'
                : '${meta.name} / ${spec.id}',
          );
        }
      }
    }
  }
  final layoutFile = resolveSafeFile('studio_layout.json');
  if (layoutFile != null && layoutFile.existsSync()) {
    try {
      final decoded = jsonDecode(layoutFile.readAsStringSync());
      if (decoded is Map && decoded['spec'] is Map) {
        return KitModSpec.fromJson(decoded['spec']);
      }
    } on Object {
      // Ignore malformed layout fallback.
    }
  }
  return null;
}

/// Applies [mod]'s visual node tree for [host] back onto `surfaces.js`,
/// `surfaces.json`, or `studio_layout.json`, saving via [saveFile].
Future<StudioPackSyncResult> applyVisualTreeToPackStorage({
  required KitModSpec mod,
  required KitModHost host,
  required File? Function(String relativePath) resolveSafeFile,
  required Future<bool> Function(
    String relativePath, {
    String? content,
    bool reload,
  })
  saveFile,
  String? surfaceId,
  String? subpageId,
  bool reload = true,
}) async {
  final rootNode = mod.rootFor(host);
  final surfJsFile = resolveSafeFile('surfaces.js');
  if (surfJsFile != null && surfJsFile.existsSync()) {
    final patched = patchSurfacesJs(
      surfJsFile.readAsStringSync(),
      surfaceId: surfaceId,
      subpageId: subpageId,
      nextRoot: rootNode,
    );
    if (patched != null) {
      await saveFile('surfaces.js', content: patched, reload: reload);
      return StudioPackSyncResult(
        ok: true,
        targetFile: 'surfaces.js',
        message: 'Synced visual tree to surfaces.js',
        reloaded: reload,
      );
    }
  }

  final surfJsonFile = resolveSafeFile('surfaces.json');
  if (surfJsonFile != null && surfJsonFile.existsSync()) {
    final patched = patchSurfacesJson(
      surfJsonFile.readAsStringSync(),
      surfaceId: surfaceId,
      subpageId: subpageId,
      nextRoot: rootNode,
      mod: mod,
    );
    if (patched != null) {
      await saveFile('surfaces.json', content: patched, reload: reload);
      return StudioPackSyncResult(
        ok: true,
        targetFile: 'surfaces.json',
        message: 'Synced visual tree to surfaces.json',
        reloaded: reload,
      );
    }
  }

  final payload = <String, Object?>{
    if (surfaceId != null && surfaceId.isNotEmpty) 'surfaceId': surfaceId,
    if (subpageId != null && subpageId.isNotEmpty) 'subpageId': subpageId,
    'updatedAt': DateTime.now().toIso8601String(),
    'root': rootNode.toJson(),
    'spec': mod.toJson(),
  };
  const encoder = JsonEncoder.withIndent('  ');
  await saveFile(
    'studio_layout.json',
    content: '${encoder.convert(payload)}\n',
    reload: reload,
  );
  return StudioPackSyncResult(
    ok: true,
    targetFile: 'studio_layout.json',
    message: 'Saved visual layout to studio_layout.json',
    reloaded: reload,
  );
}

({int start, int end})? _findExportedArraySpan(String source) {
  final m = RegExp(r'exports\.SURFACES\s*=\s*\[').firstMatch(source);
  if (m == null) return null;
  final openIdx = source.indexOf('[', m.start);
  if (openIdx < 0) return null;
  var depth = 0;
  var inStr = false;
  var quote = '';
  var esc = false;
  for (var i = openIdx; i < source.length; i++) {
    final ch = source[i];
    if (inStr) {
      if (esc) {
        esc = false;
      } else if (ch == r'\') {
        esc = true;
      } else if (ch == quote) {
        inStr = false;
      }
    } else if (ch == '"' || ch == "'") {
      inStr = true;
      quote = ch;
    } else if (ch == '[') {
      depth++;
    } else if (ch == ']') {
      depth--;
      if (depth == 0) return (start: openIdx, end: i + 1);
    }
  }
  return null;
}

List<Object?>? extractSurfacesArrayFromJs(String source) {
  final span = _findExportedArraySpan(source);
  if (span == null) return null;
  try {
    final decoded = jsonDecode(source.substring(span.start, span.end));
    return decoded is List ? decoded : null;
  } on Object {
    return null;
  }
}

String? patchSurfacesJs(
  String source, {
  required String? surfaceId,
  required String? subpageId,
  required KitModNode nextRoot,
}) {
  final span = _findExportedArraySpan(source);
  if (span == null) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(source.substring(span.start, span.end));
  } on Object {
    return null;
  }
  if (decoded is! List || decoded.isEmpty) return null;
  final updatedList = _updateSurfaceList(
    decoded,
    surfaceId: surfaceId,
    subpageId: subpageId,
    nextRoot: nextRoot,
  );
  if (updatedList == null) return null;
  const encoder = JsonEncoder.withIndent('  ');
  return '${source.substring(0, span.start)}'
      '${encoder.convert(updatedList)}'
      '${source.substring(span.end)}';
}

String? patchSurfacesJson(
  String raw, {
  required String? surfaceId,
  required String? subpageId,
  required KitModNode nextRoot,
  required KitModSpec mod,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on Object {
    return null;
  }
  const encoder = JsonEncoder.withIndent('  ');
  if (decoded is Map) {
    final map = Map<String, Object?>.from(decoded);
    _applyRootToSurfaceMap(
      map,
      subpageId: subpageId,
      nextRoot: nextRoot,
      dataSources: mod.dataSources,
    );
    return '${encoder.convert(map)}\n';
  }
  if (decoded is List && decoded.isNotEmpty) {
    final updated = _updateSurfaceList(
      decoded,
      surfaceId: surfaceId,
      subpageId: subpageId,
      nextRoot: nextRoot,
    );
    if (updated == null) return null;
    return '${encoder.convert(updated)}\n';
  }
  return null;
}

List<Object?>? _updateSurfaceList(
  List<Object?> list, {
  required String? surfaceId,
  required String? subpageId,
  required KitModNode nextRoot,
}) {
  var targetIdx = 0;
  if (surfaceId != null && surfaceId.isNotEmpty) {
    final idx = list.indexWhere((e) => e is Map && e['id'] == surfaceId);
    if (idx >= 0) targetIdx = idx;
  }
  final rawTarget = list[targetIdx];
  if (rawTarget is! Map) return null;
  final updatedSurf = Map<String, Object?>.from(rawTarget);
  _applyRootToSurfaceMap(updatedSurf, subpageId: subpageId, nextRoot: nextRoot);
  final nextList = List<Object?>.of(list);
  nextList[targetIdx] = updatedSurf;
  return nextList;
}

void _applyRootToSurfaceMap(
  Map<String, Object?> map, {
  required String? subpageId,
  required KitModNode nextRoot,
  List<KitModDataSource> dataSources = const <KitModDataSource>[],
}) {
  if (subpageId != null &&
      map['subpages'] is Map &&
      (map['subpages'] as Map)[subpageId] is Map) {
    final subs = Map<String, Object?>.from(map['subpages'] as Map);
    final sub = Map<String, Object?>.from(subs[subpageId] as Map);
    sub['root'] = nextRoot.toJson();
    subs[subpageId] = sub;
    map['subpages'] = subs;
    return;
  }
  map['root'] = nextRoot.toJson();
  if (dataSources.isNotEmpty) {
    map['dataSources'] = <Object?>[for (final d in dataSources) d.toJson()];
  }
}
