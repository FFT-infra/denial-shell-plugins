/// Pure-Dart QuickJS script pack editing session and bidirectional visual sync
/// bridge for Studio 2.0 (`KitModStudioPage`).
///
/// Kept free of Flutter imports so file-containment validation and dirty
/// buffer tracking can be tested directly under standalone `dart`.
library;

import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';

import 'studio_pack_tree_sync.dart';

export 'studio_pack_tree_sync.dart'
    show StudioPackSurfaceOption, StudioPackSyncMode, StudioPackSyncResult;

/// Safe file editing session and bidirectional visual sync bridge for one
/// QuickJS script pack (`shells/<id>/` or `extensions/<id>/`).
class StudioScriptPackSession {
  StudioScriptPackSession(
    this.meta, {
    ShellScriptManager? scriptManager,
    ShellManifestRegistry? registry,
  }) : _scriptManager = scriptManager ?? shellScriptManager,
       _registry = registry ?? shellManifestRegistry;

  ScriptPackMeta meta;
  final ShellScriptManager _scriptManager;
  final ShellManifestRegistry _registry;

  final Map<String, String> _savedBuffers = <String, String>{};
  final Map<String, String> _draftBuffers = <String, String>{};

  static const int _maxWalkDepth = 3;
  static const int _maxFiles = 64;
  static const int _maxFileBytes = 512 * 1024;
  static const List<String> _priorityFiles = <String>[
    'index.js',
    'surfaces.json',
    'surfaces.js',
    'settings.js',
    'package.json',
  ];

  Directory get packDirectory => Directory(meta.directoryPath);

  String? get canonicalRootPath {
    final dir = packDirectory;
    if (!dir.existsSync()) return null;
    try {
      final resolved = dir.resolveSymbolicLinksSync();
      return resolved.endsWith('/') && resolved.length > 1
          ? resolved.substring(0, resolved.length - 1)
          : resolved;
    } on FileSystemException {
      return null;
    }
  }

  /// Validates and normalizes [rawPath] as a pack-relative POSIX path,
  /// rejecting empty strings, NUL bytes, absolute paths, `..` traversal,
  /// hidden dotfiles, or unsupported extensions.
  static String? sanitizeRelativePath(
    String rawPath, {
    bool requireAllowedExtension = true,
  }) {
    var clean = rawPath.trim().replaceAll('\\', '/');
    while (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    if (clean.isEmpty ||
        clean.contains('\x00') ||
        clean.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(clean)) {
      return null;
    }
    final normalized = <String>[];
    for (final seg in clean.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..' || seg.startsWith('.')) return null;
      normalized.add(seg);
    }
    if (normalized.isEmpty) return null;
    final joined = normalized.join('/');
    if (requireAllowedExtension) {
      final lower = joined.toLowerCase();
      if (!lower.endsWith('.js') && !lower.endsWith('.json')) {
        return null;
      }
    }
    return joined;
  }

  static bool _isInsideRoot(String candidate, String canonicalRoot) {
    if (candidate == canonicalRoot) return true;
    final prefix = canonicalRoot.endsWith('/')
        ? canonicalRoot
        : '$canonicalRoot/';
    return candidate.startsWith(prefix);
  }

  /// Resolves [relativePath] strictly inside [meta.directoryPath], returning
  /// `null` on traversal attempts or symlink escapes.
  File? resolveSafeFile(
    String relativePath, {
    bool requireAllowedExtension = true,
  }) {
    final norm = sanitizeRelativePath(
      relativePath,
      requireAllowedExtension: requireAllowedExtension,
    );
    if (norm == null) return null;
    final root = canonicalRootPath;
    if (root == null) return null;
    final target = File('$root/$norm');
    final linkType = FileSystemEntity.typeSync(target.path, followLinks: false);
    if (linkType == FileSystemEntityType.link || target.existsSync()) {
      try {
        final resolved = target.resolveSymbolicLinksSync();
        if (!_isInsideRoot(resolved, root)) return null;
      } on Object {
        return null;
      }
    } else {
      var probe = target.parent;
      while (!probe.existsSync()) {
        final parent = probe.parent;
        if (parent.path == probe.path) break;
        probe = parent;
      }
      if (probe.existsSync()) {
        try {
          if (!_isInsideRoot(probe.resolveSymbolicLinksSync(), root)) {
            return null;
          }
        } on Object {
          return null;
        }
      }
    }
    return target;
  }

  /// Resolves [relativePath] strictly inside the pack root, throwing
  /// [ArgumentError] if the path escapes or is invalid.
  File resolveSafeFileOrThrow(
    String relativePath, {
    bool requireAllowedExtension = true,
  }) {
    final file = resolveSafeFile(
      relativePath,
      requireAllowedExtension: requireAllowedExtension,
    );
    if (file == null) {
      throw ArgumentError.value(
        relativePath,
        'relativePath',
        'Path must stay inside pack directory "${meta.directoryPath}"',
      );
    }
    return file;
  }

  /// Lists editable `.js` / `.json` files in root and `src/` (or subdirs up
  /// to depth 3) ordered with primary entry files first.
  List<String> listEditableFiles() {
    final root = canonicalRootPath;
    if (root == null) return const <String>[];
    final found = <String>[];
    final visitedDirs = <String>{root};

    void walk(Directory dir, String prefix, int depth) {
      if (depth > _maxWalkDepth || found.length >= _maxFiles) return;
      final List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } on Object {
        return;
      }
      entries.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in entries) {
        if (found.length >= _maxFiles) break;
        final segs = entity.uri.pathSegments.where((s) => s.isNotEmpty);
        if (segs.isEmpty) continue;
        final base = segs.last;
        if (base.isEmpty || base.startsWith('.') || base == 'node_modules') {
          continue;
        }
        final rel = prefix.isEmpty ? base : '$prefix/$base';
        final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
        if (type == FileSystemEntityType.link) continue;
        if (type == FileSystemEntityType.directory) {
          try {
            final resolved = Directory(entity.path).resolveSymbolicLinksSync();
            if (_isInsideRoot(resolved, root) && visitedDirs.add(resolved)) {
              walk(Directory(resolved), rel, depth + 1);
            }
          } on Object {
            // Skip unreadable directory.
          }
        } else if (type == FileSystemEntityType.file) {
          final norm = sanitizeRelativePath(rel);
          if (norm == null) continue;
          try {
            if (File(entity.path).lengthSync() <= _maxFileBytes) {
              found.add(norm);
            }
          } on Object {
            // Ignore transient file stat error.
          }
        }
      }
    }

    walk(Directory(root), '', 0);
    found.sort((a, b) {
      final ia = _priorityFiles.indexOf(a);
      final ib = _priorityFiles.indexOf(b);
      if (ia >= 0 && ib >= 0) return ia.compareTo(ib);
      if (ia >= 0) return -1;
      if (ib >= 0) return 1;
      if (a.startsWith('src/') && !b.startsWith('src/')) return -1;
      if (!a.startsWith('src/') && b.startsWith('src/')) return 1;
      return a.compareTo(b);
    });
    return List<String>.unmodifiable(found);
  }

  /// Reads [relativePath] safely inside the pack directory and updates cache.
  String readFile(String relativePath, {bool forceDisk = false}) {
    final norm = _requireNormalizedPath(relativePath);
    if (!forceDisk && _draftBuffers.containsKey(norm)) {
      return _draftBuffers[norm]!;
    }
    final file = resolveSafeFileOrThrow(norm);
    if (!file.existsSync()) {
      throw FileSystemException('Pack file not found', file.path);
    }
    final content = file.readAsStringSync();
    _savedBuffers[norm] = content;
    if (forceDisk || !_draftBuffers.containsKey(norm)) {
      _draftBuffers[norm] = content;
    }
    return _draftBuffers[norm]!;
  }

  /// Updates the in-memory draft buffer for [relativePath].
  void updateDraft(String relativePath, String content) {
    final norm = _requireNormalizedPath(relativePath);
    if (!_savedBuffers.containsKey(norm)) {
      final file = resolveSafeFile(norm);
      _savedBuffers[norm] = file != null && file.existsSync()
          ? file.readAsStringSync()
          : '';
    }
    _draftBuffers[norm] = content;
  }

  bool isFileDirty(String relativePath) {
    final norm = sanitizeRelativePath(relativePath);
    if (norm == null) return false;
    final draft = _draftBuffers[norm];
    if (draft == null) return false;
    return draft != (_savedBuffers[norm] ?? '');
  }

  Set<String> get dirtyFiles => Set<String>.unmodifiable(<String>{
    for (final key in _draftBuffers.keys)
      if (isFileDirty(key)) key,
  });

  bool get isDirty => _draftBuffers.keys.any(isFileDirty);

  /// Refreshes clean buffers from disk after external watcher reloads.
  void syncCleanBuffersFromDisk() {
    for (final key in _savedBuffers.keys.toList(growable: false)) {
      final file = resolveSafeFile(key);
      if (file == null || !file.existsSync()) continue;
      final disk = file.readAsStringSync();
      final wasDirty = isFileDirty(key);
      _savedBuffers[key] = disk;
      if (!wasDirty) {
        _draftBuffers[key] = disk;
      }
    }
  }

  /// Discards unsaved edits for [relativePath] and reloads from disk.
  String revertFile(String relativePath) {
    final norm = _requireNormalizedPath(relativePath);
    _draftBuffers.remove(norm);
    return readFile(norm, forceDisk: true);
  }

  /// Atomically writes [content] (or draft buffer) to [relativePath] strictly
  /// inside the pack directory and optionally triggers a runtime reload.
  Future<bool> saveFile(
    String relativePath, {
    String? content,
    bool reload = true,
  }) async {
    final norm = _requireNormalizedPath(relativePath);
    final target = resolveSafeFileOrThrow(norm);
    final text = content ?? _draftBuffers[norm] ?? '';
    target.parent.createSync(recursive: true);
    final tmp = File(
      '${target.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      tmp.writeAsStringSync(text, flush: true);
      tmp.renameSync(target.path);
    } catch (_) {
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
      target.writeAsStringSync(text, flush: true);
    }
    _savedBuffers[norm] = text;
    _draftBuffers[norm] = text;
    if (reload) {
      await _scriptManager.reloadPack(meta.id);
    }
    return true;
  }

  /// Saves every dirty buffer and triggers one pack reload.
  Future<void> saveAllDirty({bool reload = true}) async {
    final dirty = dirtyFiles.toList(growable: false);
    if (dirty.isEmpty) return;
    for (final file in dirty) {
      await saveFile(file, reload: false);
    }
    if (reload) {
      await _scriptManager.reloadPack(meta.id);
    }
  }

  String _requireNormalizedPath(String rawPath) {
    final norm = sanitizeRelativePath(rawPath);
    if (norm == null) {
      throw ArgumentError.value(
        rawPath,
        'relativePath',
        'Invalid or escaping pack file path',
      );
    }
    return norm;
  }

  Map<String, Object?>? runtimePackInfo() {
    final packs = _scriptManager.statusSnapshot()['packs'];
    if (packs is! List) return null;
    for (final raw in packs) {
      if (raw is Map && raw['id'] == meta.id) {
        return <String, Object?>{
          for (final e in raw.entries)
            if (e.key is String) e.key as String: e.value,
        };
      }
    }
    return null;
  }

  String get status =>
      runtimePackInfo()?['status']?.toString() ??
      (meta.enabled ? 'idle' : 'disabled');

  String? get lastError => runtimePackInfo()?['error']?.toString();

  List<String> get diagnostics {
    final raw = runtimePackInfo()?['diagnostics'];
    if (raw is! List) return const <String>[];
    return List<String>.unmodifiable(<String>[for (final d in raw) '$d']);
  }

  List<String> get logs => _scriptManager.packLogs(meta.id);

  int get lastReloadMs {
    final raw = runtimePackInfo()?['lastReloadMs'];
    return raw is num ? raw.round() : 0;
  }

  int get memoryUsageBytes {
    final raw = runtimePackInfo()?['memoryUsageBytes'];
    return raw is num ? raw.toInt() : 0;
  }

  /// Detects whether visual tree edits sync into `surfaces.json`, legacy
  /// `surfaces.js`, or whether this pack is dynamically owned by JS code.
  StudioPackSyncMode get syncMode => detectPackSyncMode(resolveSafeFile);

  /// Whether this pack has no declarative surface storage and must be edited
  /// directly in `Code / JS`.
  bool get isCodeOwned => syncMode == StudioPackSyncMode.codeOwned;

  /// Returns live `ShellSurfaceSpec` entries mounted by this pack.
  List<ShellSurfaceSpec> liveSurfaces() {
    if (meta.mode == ScriptPackMode.shell) {
      return _registry.resolve(meta.id)?.surfaces ??
          const <ShellSurfaceSpec>[];
    }
    return _registry.extensionSurfaces[meta.id] ?? const <ShellSurfaceSpec>[];
  }

  /// Returns all selectable surfaces and subpages for Studio visual editing.
  List<StudioPackSurfaceOption> surfaceOptions() {
    final out = <StudioPackSurfaceOption>[];
    for (final s in liveSurfaces()) {
      out.add(
        StudioPackSurfaceOption(
          surfaceId: s.id,
          role: s.role,
          slot: s.slot,
          spec: s,
        ),
      );
      for (final subEntry in s.subpages.entries) {
        out.add(
          StudioPackSurfaceOption(
            surfaceId: s.id,
            role: s.role,
            slot: s.slot,
            spec: s,
            subpageId: subEntry.key,
          ),
        );
      }
    }
    return List<StudioPackSurfaceOption>.unmodifiable(out);
  }

  /// Loads a live surface (or fallback disk spec) into an editable [KitModSpec].
  KitModSpec? loadLiveSurfaceAsModSpec({
    String? surfaceId,
    String? subpageId,
  }) => loadPackSurfaceAsModSpec(
    meta: meta,
    liveSurfaces: liveSurfaces(),
    shellManifest: meta.mode == ScriptPackMode.shell
        ? _registry.resolve(meta.id)
        : null,
    resolveSafeFile: resolveSafeFile,
    surfaceId: surfaceId,
    subpageId: subpageId,
  );

  /// Syncs a visually edited [mod] back into the pack on disk and reloads it.
  Future<StudioPackSyncResult> applyVisualTreeToPack(
    KitModSpec mod, {
    required KitModHost host,
    String? surfaceId,
    String? subpageId,
    bool reload = true,
  }) => applyVisualTreeToPackStorage(
    mod: mod,
    host: host,
    resolveSafeFile: resolveSafeFile,
    saveFile: saveFile,
    surfaceId: surfaceId,
    subpageId: subpageId,
    reload: reload,
  );
}
