/// Non-recursive per-directory `inotify` watcher for `<root>/extensions/`
/// and `<root>/shells/`, triggering debounced pack reloads on edits.
library;

import 'dart:async';
import 'dart:io';

/// Watches `<root>/`, `<root>/extensions/`, `<root>/shells/`, and each pack
/// subdirectory with non-recursive watchers so Linux directory edits fire
/// immediately without `recursive: true` gaps.
class ScriptDirectoryWatcher {
  ScriptDirectoryWatcher({
    required this.rootDirectory,
    required this.debounce,
    required this.onReloadTarget,
  });

  final Directory? Function() rootDirectory;
  final Duration debounce;
  final void Function(String targetId) onReloadTarget;

  final Map<String, StreamSubscription<FileSystemEvent>> _watchedDirs =
      <String, StreamSubscription<FileSystemEvent>>{};
  final Map<String, Timer> _reloadTimers = <String, Timer>{};
  bool _active = false;

  void start() {
    _active = true;
    sync();
  }

  Future<void> stop() async {
    _active = false;
    for (final t in _reloadTimers.values) {
      t.cancel();
    }
    _reloadTimers.clear();
    for (final w in _watchedDirs.values) {
      await w.cancel();
    }
    _watchedDirs.clear();
  }

  void cancelPending(String targetId) {
    _reloadTimers.remove(targetId)?.cancel();
  }

  void cancelAllPending() {
    for (final t in _reloadTimers.values) {
      t.cancel();
    }
    _reloadTimers.clear();
  }

  /// Reconciles active directory watches with current `extensions/` and
  /// `shells/` subdirectories.
  void sync() {
    if (!_active) return;
    final root = rootDirectory();
    if (root == null) return;
    if (!root.existsSync()) {
      try {
        root.createSync(recursive: true);
      } on Object {
        return;
      }
    }
    final desired = <String>{root.path};
    for (final sub in const <String>['extensions', 'shells']) {
      final group = Directory('${root.path}/$sub');
      if (!group.existsSync()) continue;
      desired.add(group.path);
      _collectSubdirectories(group, desired, depth: 0, maxDepth: 5);
    }

    for (final stale in _watchedDirs.keys.toList(growable: false)) {
      if (!desired.contains(stale)) {
        unawaited(_watchedDirs.remove(stale)?.cancel());
      }
    }
    for (final path in desired) {
      if (_watchedDirs.containsKey(path)) continue;
      _watchDirectory(Directory(path));
    }
  }

  void _collectSubdirectories(
    Directory dir,
    Set<String> desired, {
    required int depth,
    required int maxDepth,
  }) {
    if (depth > maxDepth) return;
    try {
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! Directory) continue;
        final segs = entity.uri.pathSegments.where((s) => s.isNotEmpty);
        if (segs.isEmpty) continue;
        final name = segs.last;
        if (name.startsWith('.')) continue;
        desired.add(entity.path);
        _collectSubdirectories(
          entity,
          desired,
          depth: depth + 1,
          maxDepth: maxDepth,
        );
      }
    } on Object {
      // Ignore transient directory listing failures.
    }
  }

  void _watchDirectory(Directory dir) {
    try {
      final sub = dir.watch(recursive: false).listen((event) {
        _handleFsEvent(event.path);
      }, onError: (_) {});
      _watchedDirs[dir.path] = sub;
    } on Object {
      // Directory watching is best-effort on platforms without inotify.
    }
  }

  void _handleFsEvent(String path) {
    final root = rootDirectory();
    if (root == null || !_active) return;
    final name = path.split('/').last;
    if (name.isEmpty ||
        name.startsWith('.') ||
        name.contains('.tmp') ||
        name.endsWith('~')) {
      return;
    }
    final rel = path.startsWith('${root.path}/')
        ? path.substring(root.path.length + 1)
        : path;
    final parts = rel.split('/');
    if (parts.isEmpty) return;
    final top = parts.first;
    if (top != 'extensions' && top != 'shells') return;

    if (parts.length == 1) {
      sync();
      _schedule('*');
      return;
    }
    if (parts.length >= 2) {
      sync();
    }
    _schedule(parts[1]);
  }

  void _schedule(String key) {
    _reloadTimers[key]?.cancel();
    _reloadTimers[key] = Timer(debounce, () {
      _reloadTimers.remove(key);
      if (_active) onReloadTarget(key);
    });
  }
}
