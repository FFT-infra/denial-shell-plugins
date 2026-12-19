import 'dart:async';
import 'dart:io';

/// Returns standard per-user media mount directories where removable-drive
/// trash folders (`.Trash-$uid`) appear on Linux desktops.
List<String> defaultTrashMountWatchDirs(Map<String, String> env) {
  final user = env['USER']?.trim();
  if (user == null || user.isEmpty) return const <String>[];
  return <String>['/run/media/$user', '/media/$user'];
}

/// Resolves the primary user's freedesktop Trash root directory
/// (`$XDG_DATA_HOME/Trash`, defaulting to `$HOME/.local/share/Trash`).
String resolvePrimaryTrashRoot({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final xdgData = e['XDG_DATA_HOME']?.trim();
  if (xdgData != null && xdgData.startsWith('/')) {
    final clean = xdgData.endsWith('/') && xdgData.length > 1
        ? xdgData.substring(0, xdgData.length - 1)
        : xdgData;
    return '$clean/Trash';
  }
  final home = e['HOME']?.trim() ?? '';
  if (home.startsWith('/')) {
    final clean = home.endsWith('/') && home.length > 1
        ? home.substring(0, home.length - 1)
        : home;
    return '$clean/.local/share/Trash';
  }
  return '/tmp/.Trash';
}

/// Resolves all active freedesktop Trash roots: the primary user Trash plus any
/// removable-drive `.Trash-*` directories mounted under `/run/media/$USER` or
/// `/media/$USER`.
Future<List<String>> resolveAllTrashRoots({Map<String, String>? env}) async {
  final e = env ?? Platform.environment;
  final roots = <String>[resolvePrimaryTrashRoot(env: e)];
  for (final mountBase in defaultTrashMountWatchDirs(e)) {
    final baseDir = Directory(mountBase);
    try {
      if (!await baseDir.exists()) continue;
      await for (final mount in baseDir.list(followLinks: false)) {
        if (mount is! Directory) continue;
        try {
          await for (final entry in mount.list(followLinks: false)) {
            final name = entry.path.split('/').last;
            if (entry is Directory && name.startsWith('.Trash-')) {
              roots.add(entry.path);
            }
          }
        } on FileSystemException {
          continue;
        }
      }
    } on FileSystemException {
      continue;
    }
  }
  return roots;
}

/// Counts entries across all freedesktop Trash `files/` directories without
/// blocking the UI thread.
Future<int> countTrashItems(List<String> roots) async {
  var total = 0;
  for (final rawRoot in roots) {
    final root = rawRoot.endsWith('/') && rawRoot.length > 1
        ? rawRoot.substring(0, rawRoot.length - 1)
        : rawRoot;
    final dir = Directory('$root/files');
    try {
      if (!await dir.exists()) continue;
      await for (final _ in dir.list(followLinks: false)) {
        total++;
        if (total >= 999) return total;
      }
    } on FileSystemException {
      continue;
    }
  }
  return total;
}

/// Self-healing event-driven trash watcher modeled after macOS Dock's FSEvents
/// trash monitoring (zero polling timers).
///
/// Watches each root's `files/` directory plus its parent/ancestor directories so
/// that external delete-and-recreate of `files/`, delayed first-time creation
/// of `Trash/files`, and removable-media mounts re-attach automatically and
/// fire [onChange] with [debounce].
class DockTrashWatcher {
  DockTrashWatcher({
    required this.resolveRoots,
    required this.onChange,
    this.mountWatchDirs = const <String>[],
    this.debounce = const Duration(milliseconds: 200),
  });

  final Future<List<String>> Function() resolveRoots;
  final void Function() onChange;
  final List<String> mountWatchDirs;
  final Duration debounce;

  final Map<String, StreamSubscription<FileSystemEvent>> _filesWatchers =
      <String, StreamSubscription<FileSystemEvent>>{};
  final Map<String, StreamSubscription<FileSystemEvent>> _parentWatchers =
      <String, StreamSubscription<FileSystemEvent>>{};
  final Map<String, StreamSubscription<FileSystemEvent>> _ancestorWatchers =
      <String, StreamSubscription<FileSystemEvent>>{};
  final Map<String, StreamSubscription<FileSystemEvent>> _mountWatchers =
      <String, StreamSubscription<FileSystemEvent>>{};

  /// Paths whose `inotify` watch failed (e.g. root-only or virtual mounts) so
  /// they are never retried in a tight loop.
  final Set<String> _unwatchable = <String>{};

  static const Set<String> _skippedSystemAncestors = <String>{
    '/',
    '/run',
    '/run/credentials',
    '/run/netns',
    '/var',
    '/var/lib',
    '/mnt',
    '/tmp',
    '/dev',
    '/proc',
    '/sys',
  };

  List<String> _roots = const <String>[];
  Timer? _debounceTimer;
  Timer? _resyncTimer;
  bool _disposed = false;
  Future<void>? _syncInFlight;
  bool _resyncRequested = false;

  /// Number of active filesystem subscriptions across all watched levels.
  int get activeWatcherCount =>
      _filesWatchers.length +
      _parentWatchers.length +
      _ancestorWatchers.length +
      _mountWatchers.length;

  /// Resolves roots and attaches watchers cleanly.
  Future<void> start() => rescan();

  /// Re-resolves trash roots (e.g. after mount changes or explicit open/empty)
  /// and synchronizes all watchers.
  Future<void> rescan() async {
    if (_disposed) return;
    _roots = await resolveRoots();
    if (_disposed) return;
    await _syncAll();
  }

  Future<void> _syncAll() async {
    if (_disposed) return;
    if (_syncInFlight != null) {
      _resyncRequested = true;
      await _syncInFlight;
      return;
    }
    do {
      _resyncRequested = false;
      final run = _performSync();
      _syncInFlight = run;
      try {
        await run;
      } finally {
        if (identical(_syncInFlight, run)) _syncInFlight = null;
      }
    } while (_resyncRequested && !_disposed);
  }

  static String _basename(String path) {
    final trimmed = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    final slash = trimmed.lastIndexOf('/');
    return slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
  }

  static String? _parentDir(String path) {
    final trimmed = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    final slash = trimmed.lastIndexOf('/');
    if (slash <= 0) return slash == 0 ? '/' : null;
    return trimmed.substring(0, slash);
  }

  Future<void> _dropWatcher(
    Map<String, StreamSubscription<FileSystemEvent>> map,
    String key,
  ) async {
    final sub = map.remove(key);
    if (sub != null) {
      try {
        await sub.cancel();
      } catch (_) {}
    }
  }

  void _scheduleResync() {
    if (_disposed) return;
    _resyncTimer?.cancel();
    _resyncTimer = Timer(const Duration(milliseconds: 500), () {
      _resyncTimer = null;
      if (!_disposed) unawaited(_syncAll());
    });
  }

  Future<void> _attachWatcher({
    required Map<String, StreamSubscription<FileSystemEvent>> map,
    required String dirPath,
    required void Function(FileSystemEvent event) onEvent,
  }) async {
    if (_disposed ||
        map.containsKey(dirPath) ||
        _unwatchable.contains(dirPath)) {
      return;
    }
    try {
      final type = await FileSystemEntity.type(dirPath, followLinks: false);
      if (type != FileSystemEntityType.directory || _disposed) return;
      final dir = Directory(dirPath);
      final attachedAt = DateTime.now();
      late final StreamSubscription<FileSystemEvent> sub;
      sub = dir.watch().listen(
        onEvent,
        onError: (_) {
          _unwatchable.add(dirPath);
          if (identical(map[dirPath], sub)) map.remove(dirPath);
          unawaited(sub.cancel().catchError((Object _) {}));
        },
        onDone: () {
          if (identical(map[dirPath], sub)) map.remove(dirPath);
          if (_disposed) return;
          if (DateTime.now().difference(attachedAt) <
              const Duration(milliseconds: 150)) {
            _unwatchable.add(dirPath);
            return;
          }
          _scheduleResync();
        },
      );
      if (_disposed ||
          map.containsKey(dirPath) ||
          _unwatchable.contains(dirPath)) {
        await sub.cancel();
        return;
      }
      map[dirPath] = sub;
    } on FileSystemException {
      _unwatchable.add(dirPath);
      return;
    } on UnsupportedError {
      _unwatchable.add(dirPath);
      return;
    }
  }

  Future<void> _performSync() async {
    if (_disposed) return;
    final desiredFiles = <String>{};
    final desiredParents = <String, Set<String>>{};
    final desiredAncestors = <String, Set<String>>{};

    for (final rawRoot in _roots) {
      final root = rawRoot.endsWith('/') && rawRoot.length > 1
          ? rawRoot.substring(0, rawRoot.length - 1)
          : rawRoot;
      desiredFiles.add('$root/files');
      desiredParents.putIfAbsent(root, () => <String>{}).add('files');

      final rootParent = _parentDir(root);
      if (rootParent != null && !_skippedSystemAncestors.contains(rootParent)) {
        desiredAncestors
            .putIfAbsent(rootParent, () => <String>{})
            .add(_basename(root));
        final grandParent = _parentDir(rootParent);
        if (grandParent != null &&
            !_skippedSystemAncestors.contains(grandParent)) {
          desiredAncestors
              .putIfAbsent(grandParent, () => <String>{})
              .add(_basename(rootParent));
        }
      }
    }

    for (final existing in _filesWatchers.keys.toList()) {
      if (!desiredFiles.contains(existing)) {
        await _dropWatcher(_filesWatchers, existing);
      }
    }
    for (final existing in _parentWatchers.keys.toList()) {
      if (!desiredParents.containsKey(existing)) {
        await _dropWatcher(_parentWatchers, existing);
      }
    }
    for (final existing in _ancestorWatchers.keys.toList()) {
      if (!desiredAncestors.containsKey(existing)) {
        await _dropWatcher(_ancestorWatchers, existing);
      }
    }

    for (final filesDir in desiredFiles) {
      if (_disposed) return;
      await _attachWatcher(
        map: _filesWatchers,
        dirPath: filesDir,
        onEvent: (event) async {
          if (_disposed) return;
          if (event is FileSystemDeleteEvent &&
              _basename(event.path) == 'files' &&
              event.path == filesDir) {
            await _dropWatcher(_filesWatchers, filesDir);
            unawaited(_syncAll());
          }
          _scheduleOnChange();
        },
      );
    }

    for (final entry in desiredParents.entries) {
      if (_disposed) return;
      final root = entry.key;
      final filesDir = '$root/files';
      await _attachWatcher(
        map: _parentWatchers,
        dirPath: root,
        onEvent: (event) async {
          if (_disposed) return;
          if (_basename(event.path) != 'files') return;
          _unwatchable.remove(filesDir);
          await _dropWatcher(_filesWatchers, filesDir);
          await _syncAll();
          _scheduleOnChange();
        },
      );
    }

    for (final entry in desiredAncestors.entries) {
      if (_disposed) return;
      final ancestor = entry.key;
      final interestingNames = entry.value;
      await _attachWatcher(
        map: _ancestorWatchers,
        dirPath: ancestor,
        onEvent: (event) async {
          if (_disposed) return;
          final name = _basename(event.path);
          if (!interestingNames.contains(name)) return;
          _unwatchable.removeWhere(
            (p) => p == '$ancestor/$name' || p.startsWith('$ancestor/$name/'),
          );
          for (final filesDir in _filesWatchers.keys.toList()) {
            if (filesDir.startsWith('$ancestor/')) {
              await _dropWatcher(_filesWatchers, filesDir);
            }
          }
          for (final parentDir in _parentWatchers.keys.toList()) {
            if (parentDir.startsWith('$ancestor/')) {
              await _dropWatcher(_parentWatchers, parentDir);
            }
          }
          await _syncAll();
          _scheduleOnChange();
        },
      );
    }

    for (final mountDir in mountWatchDirs) {
      if (_disposed) return;
      await _attachWatcher(
        map: _mountWatchers,
        dirPath: mountDir,
        onEvent: (_) {
          if (_disposed) return;
          unawaited(
            rescan().whenComplete(() {
              if (!_disposed) _scheduleOnChange();
            }),
          );
        },
      );
    }
  }

  void _scheduleOnChange() {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!_disposed) onChange();
    });
  }

  /// Stops all watchers and pending timers cleanly.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _resyncTimer?.cancel();
    _resyncTimer = null;
    final subs = <StreamSubscription<FileSystemEvent>>[
      ..._filesWatchers.values,
      ..._parentWatchers.values,
      ..._ancestorWatchers.values,
      ..._mountWatchers.values,
    ];
    _filesWatchers.clear();
    _parentWatchers.clear();
    _ancestorWatchers.clear();
    _mountWatchers.clear();
    for (final sub in subs) {
      try {
        await sub.cancel();
      } catch (_) {}
    }
  }
}
