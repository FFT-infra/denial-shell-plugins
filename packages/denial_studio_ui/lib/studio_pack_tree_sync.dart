/// Pure-Dart bidirectional surface-tree serializer and `surfaces.json` /
/// legacy `surfaces.js` patcher for Studio 2.0.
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

/// Sync storage mode detected for a loaded QuickJS script pack.
enum StudioPackSyncMode { declarativeJson, legacyJs, codeOwned }

/// Outcome of applying a visual `KitModSpec` tree back into a QuickJS pack.
class StudioPackSyncResult {
  const StudioPackSyncResult({
    required this.ok,
    required this.targetFile,
    required this.message,
    this.syncMode = StudioPackSyncMode.declarativeJson,
    this.reloaded = false,
  });

  final bool ok;
  final String targetFile;
  final String message;
  final StudioPackSyncMode syncMode;
  final bool reloaded;

  bool get isCodeOwned => syncMode == StudioPackSyncMode.codeOwned;
}

/// Extracts the raw surface spec JSON list from a decoded `surfaces.json`
/// value, supporting array format, full cloned manifest objects (`{surfaces:[]}`),
/// and single-surface extension exports (`{id, root, ...}`).
List<Object?>? extractSurfacesFromJson(Object? decoded) {
  if (decoded is List) return decoded;
  if (decoded is Map) {
    if (decoded['surfaces'] is List) {
      return decoded['surfaces'] as List<Object?>;
    }
    if (decoded['id'] is String && decoded['root'] is Map) {
      return <Object?>[decoded];
    }
  }
  return null;
}

/// Determines whether a script pack has a declarative `surfaces.json`, legacy
/// `surfaces.js`, or is dynamically managed in JS code (`codeOwned`).
StudioPackSyncMode detectPackSyncMode(
  File? Function(String relativePath) resolveSafeFile,
) {
  final surfJsonFile = resolveSafeFile('surfaces.json');
  if (surfJsonFile != null && surfJsonFile.existsSync()) {
    try {
      final decoded = jsonDecode(surfJsonFile.readAsStringSync());
      final list = extractSurfacesFromJson(decoded);
      if (list != null &&
          list.any((item) => ShellSurfaceSpec.fromJson(item) != null)) {
        return StudioPackSyncMode.declarativeJson;
      }
    } on Object {
      // Fall through to legacy JS / codeOwned detection.
    }
  }
  final surfJsFile = resolveSafeFile('surfaces.js');
  if (surfJsFile != null && surfJsFile.existsSync()) {
    final parsed = extractSurfacesArrayFromJs(surfJsFile.readAsStringSync());
    if (parsed != null &&
        parsed.any((item) => ShellSurfaceSpec.fromJson(item) != null)) {
      return StudioPackSyncMode.legacyJs;
    }
  }
  return StudioPackSyncMode.codeOwned;
}

/// Builds a [KitModSpec] from a pack's live mounted surfaces or disk fallback
/// files (`surfaces.json`, legacy `surfaces.js`).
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
      final list = extractSurfacesFromJson(decoded);
      final manifestDataSources = <KitModDataSource>[
        if (decoded is Map && decoded['dataSources'] is List)
          for (final raw in decoded['dataSources'] as List)
            if (KitModDataSource.fromJson(raw) case final ds?) ds,
      ];
      if (list != null) {
        for (final item in list) {
          final spec = ShellSurfaceSpec.fromJson(item);
          if (spec != null && (surfaceId == null || spec.id == surfaceId)) {
            return spec
                .toModSpec(
                  subpageId: subpageId,
                  manifestDataSources: manifestDataSources,
                )
                .copyWith(
                  id: 'pack.${meta.id}.${spec.id}${subpageId != null ? '.$subpageId' : ''}',
                  name: subpageId != null
                      ? '${meta.name} / ${spec.id} ($subpageId)'
                      : '${meta.name} / ${spec.id}',
                );
          }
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
  return null;
}

/// Applies [mod]'s visual node tree for [host] back onto `surfaces.json` or
/// legacy `surfaces.js` saving via [saveFile], or returns an explicit
/// [StudioPackSyncMode.codeOwned] result when the pack has no declarative tree.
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
        syncMode: StudioPackSyncMode.declarativeJson,
        message: 'Synced visual tree to surfaces.json',
        reloaded: reload,
      );
    }
  }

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
        syncMode: StudioPackSyncMode.legacyJs,
        message: 'Synced visual tree to legacy surfaces.js',
        reloaded: reload,
      );
    }
  }

  return const StudioPackSyncResult(
    ok: false,
    targetFile: '',
    syncMode: StudioPackSyncMode.codeOwned,
    message:
        'Code-owned JS pack: edit dynamically in Code / JS tab (no declarative surfaces.json)',
    reloaded: false,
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
  if (decoded is Map && decoded['surfaces'] is List) {
    final map = <String, Object?>{
      for (final e in decoded.entries)
        if (e.key is String) e.key as String: e.value,
    };
    final updated = _updateSurfaceList(
      decoded['surfaces'] as List<Object?>,
      surfaceId: surfaceId,
      subpageId: subpageId,
      nextRoot: nextRoot,
    );
    if (updated == null) return null;
    map['surfaces'] = updated;
    return '${encoder.convert(map)}\n';
  }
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
