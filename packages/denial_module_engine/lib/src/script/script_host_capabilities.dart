/// Permission-guarded asynchronous Host IO bridge for QuickJS script packs:
/// timers, `proc` (strictly via `detached_run.dart`), `fs`, and delegation to
/// `script_host_net_dbus.dart` for `http` and `dbus`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';

import 'script_host_http_stream.dart';
import 'script_host_net_dbus.dart';
import 'script_permissions_store.dart';

part 'script_host_capabilities_fs.dart';

const int kMinTimerIntervalMs = 100;
const int kMaxTimersPerPack = 16;
const int kMaxSpawnedProcsPerPack = 4;
const int kMaxFsWatchersPerPack = 8;
const int kMaxProcOutputBytes = 256 * 1024;
const int kMaxStreamLineChars = 4096;
const int kMaxFsFileBytes = 512 * 1024;

/// Callback delivered back to the owning script pack's Isolate sandbox.
typedef ScriptHostEventSink = FutureOr<void> Function(
  String packId,
  Map<String, Object?> event,
);

/// Manages async Host IO handles (`timers`, `proc`, `http`, `fs`, `dbus`) per
/// script pack with strict permission checks, bounds, and automatic cleanup on
/// pack reload or unload.
class ScriptHostCapabilities {
  ScriptHostCapabilities({
    required this.rootDirectory,
    required this.permissionsForPack,
    required this.onHostEvent,
    this.environment,
    this.onDiagnostic,
  });

  final Directory Function() rootDirectory;
  final Set<String> Function(String packId) permissionsForPack;
  final ScriptHostEventSink onHostEvent;
  final Map<String, String>? environment;
  final void Function(String packId, String message)? onDiagnostic;

  final Map<String, Map<String, Timer>> _timers = <String, Map<String, Timer>>{};
  final Map<String, Map<String, _TetheredProc>> _procs =
      <String, Map<String, _TetheredProc>>{};
  final Map<String, Map<String, _FsWatchHandle>> _fsWatches =
      <String, Map<String, _FsWatchHandle>>{};
  final Map<String, Map<String, TetheredDbusWatch>> _dbusWatches =
      <String, Map<String, TetheredDbusWatch>>{};
  final Map<String, Map<String, ScriptHttpStreamHandle>> _httpStreams =
      <String, Map<String, ScriptHttpStreamHandle>>{};

  bool _disposed = false;

  int activeTimerCount(String packId) => _timers[packId]?.length ?? 0;
  int activeProcCount(String packId) => _procs[packId]?.length ?? 0;
  int activeWatchCount(String packId) =>
      (_fsWatches[packId]?.length ?? 0) +
      (_dbusWatches[packId]?.length ?? 0) +
      (_httpStreams[packId]?.length ?? 0);

  /// Processes a batch of `_hostRequests` emitted during a QuickJS turn.
  void dispatchRequests(String packId, List<Map<String, Object?>> requests) {
    if (_disposed || requests.isEmpty) return;
    for (final req in requests) {
      final op = req['op']?.toString() ?? '';
      switch (op) {
        case 'timer.setTimeout':
        case 'timer.setInterval':
          _handleTimerStart(packId, req, repeat: op == 'timer.setInterval');
        case 'timer.clear':
          _handleTimerClear(packId, req);
        case 'proc.exec':
          unawaited(_handleProcExec(packId, req));
        case 'proc.spawn':
          unawaited(_handleProcSpawn(packId, req));
        case 'proc.kill':
          _handleProcKill(packId, req);
        case 'http.fetch':
          unawaited(
            executeScriptHttpFetch(
              packId: packId,
              req: req,
              permissions: permissionsForPack(packId),
              isDisposed: () => _disposed,
              onHostEvent: onHostEvent,
              onDiagnostic: _diag,
            ),
          );
        case 'http.stream':
          unawaited(
            startScriptHttpStream(
              packId: packId,
              req: req,
              permissions: permissionsForPack(packId),
              registry: _httpStreams,
              isDisposed: () => _disposed,
              onHostEvent: onHostEvent,
              onDiagnostic: _diag,
            ),
          );
        case 'http.unstream':
          final sid = req['id']?.toString() ?? '';
          _httpStreams[packId]?.remove(sid)?.dispose();
        case 'fs.readText':
        case 'fs.writeText':
        case 'fs.exists':
        case 'fs.stat':
        case 'fs.listDir':
        case 'fs.mkdir':
        case 'fs.remove':
          unawaited(_handleFsAsync(packId, req));
        case 'fs.watch':
          _handleFsWatch(packId, req);
        case 'fs.unwatch':
          _handleFsUnwatch(packId, req);
        case 'dbus.call':
          unawaited(
            executeScriptDbusCall(
              packId: packId,
              req: req,
              permissions: permissionsForPack(packId),
              isDisposed: () => _disposed,
              onHostEvent: onHostEvent,
              onDiagnostic: _diag,
            ),
          );
        case 'dbus.watchSignal':
          unawaited(
            startScriptDbusWatch(
              packId: packId,
              req: req,
              permissions: permissionsForPack(packId),
              registry: _dbusWatches,
              isDisposed: () => _disposed,
              onHostEvent: onHostEvent,
              onDiagnostic: _diag,
            ),
          );
        case 'dbus.unwatch':
          final wid = req['id']?.toString() ?? '';
          _dbusWatches[packId]?.remove(wid)?.dispose();
      }
    }
  }

  /// Synchronously executes safe `fs.readText` / `fs.writeText` with sandboxing.
  Map<String, Object?> executeFsSync(String packId, Map<String, Object?> req) {
    final op = req['op']?.toString() ?? '';
    final rawPath = req['path']?.toString() ?? '';
    final perms = permissionsForPack(packId);
    final isWriteOp =
        op == 'fs.writeText' || op == 'fs.mkdir' || op == 'fs.remove';
    final allowRoot = op == 'fs.exists' || op == 'fs.stat' || op == 'fs.listDir';
    try {
      final target = resolvePackFsPath(
        packId: packId,
        rawPath: rawPath,
        write: isWriteOp,
        permissions: perms,
        allowRoot: allowRoot,
      );
      if (op == 'fs.exists') {
        final type = FileSystemEntity.typeSync(target, followLinks: false);
        return <String, Object?>{
          'ok': true,
          'exists': type != FileSystemEntityType.notFound,
        };
      }
      if (op == 'fs.stat') {
        final type = FileSystemEntity.typeSync(target, followLinks: false);
        if (type == FileSystemEntityType.notFound) {
          return <String, Object?>{'ok': true, 'exists': false, 'type': 'missing'};
        }
        final st = FileStat.statSync(target);
        return <String, Object?>{
          'ok': true,
          'exists': true,
          'type': type == FileSystemEntityType.directory ? 'dir' : 'file',
          'size': st.size,
          'modifiedMs': st.modified.millisecondsSinceEpoch,
        };
      }
      if (op == 'fs.listDir') {
        final dir = Directory(target);
        if (!dir.existsSync()) {
          return <String, Object?>{'ok': false, 'error': 'Directory not found: $rawPath'};
        }
        final names = <String>[
          for (final e in dir.listSync(followLinks: false))
            e.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '',
        ]..removeWhere((s) => s.isEmpty)..sort();
        return <String, Object?>{'ok': true, 'entries': names};
      }
      if (op == 'fs.mkdir') {
        Directory(target).createSync(recursive: true);
        return <String, Object?>{'ok': true};
      }
      if (op == 'fs.remove') {
        final type = FileSystemEntity.typeSync(target, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          Directory(target).deleteSync(recursive: true);
        } else if (type != FileSystemEntityType.notFound) {
          File(target).deleteSync();
        }
        return <String, Object?>{'ok': true};
      }
      if (op == 'fs.readText') {
        final file = File(target);
        if (!file.existsSync()) {
          return <String, Object?>{'ok': false, 'error': 'File not found: $rawPath'};
        }
        if (file.statSync().size > kMaxFsFileBytes) {
          return <String, Object?>{
            'ok': false,
            'error': 'File exceeds ${kMaxFsFileBytes ~/ 1024} KiB limit',
          };
        }
        return <String, Object?>{'ok': true, 'text': file.readAsStringSync()};
      }
      if (op == 'fs.writeText') {
        final content = req['text']?.toString() ?? '';
        final bytes = utf8.encode(content);
        if (bytes.length > kMaxFsFileBytes) {
          return <String, Object?>{
            'ok': false,
            'error': 'Content exceeds ${kMaxFsFileBytes ~/ 1024} KiB limit',
          };
        }
        final file = File(target);
        file.parent.createSync(recursive: true);
        final tmp = File(
          '${file.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
        );
        tmp.writeAsBytesSync(bytes, flush: true);
        tmp.renameSync(file.path);
        return <String, Object?>{'ok': true, 'bytes': bytes.length};
      }
      return <String, Object?>{'ok': false, 'error': 'Unknown fs op: $op'};
    } on Object catch (err) {
      _diag(packId, 'fs denied/failed ($op $rawPath): $err');
      return <String, Object?>{'ok': false, 'error': '$err'};
    }
  }

  /// Resolves [rawPath] inside `<rootDir>/script_data/<packId>/` for relative
  /// paths, or enforces `fs.read` / `fs.write`, home containment (`~/`), symlink
  /// resolution, and sensitive path blocklists for external paths.
  String resolvePackFsPath({
    required String packId,
    required String rawPath,
    required bool write,
    required Set<String> permissions,
    bool allowRoot = false,
  }) {
    if (rawPath.contains('\x00')) {
      throw FileSystemException('Path contains null byte', rawPath);
    }
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Invalid file path');
    }
    final isExternal = trimmed.startsWith('/') || trimmed.startsWith('~/');
    if (!isExternal) {
      return _resolveInternalPackPath(
        packId: packId,
        trimmed: trimmed,
        allowRoot: allowRoot,
      );
    }

    final requiredPerm = write ? 'fs.write' : 'fs.read';
    if (!permissions.contains(requiredPerm)) {
      throw StateError(
        'Permission "$requiredPerm" required for external path "$rawPath"',
      );
    }

    final env = environment ?? Platform.environment;
    final rawHome = (env['HOME'] ?? '').trim();
    final canonicalHome = rawHome.isEmpty
        ? ''
        : _resolveRealPathWithAncestors(_normalizeAbsolutePosixPath(rawHome));
    final normalizedHome = rawHome.isEmpty
        ? ''
        : _normalizeAbsolutePosixPath(rawHome);

    late final String normalizedTarget;
    late final String resolvedTarget;
    if (trimmed.startsWith('~/')) {
      if (normalizedHome.isEmpty || !rawHome.startsWith('/')) {
        throw StateError('HOME is not set to an absolute path for ~/ resolution');
      }
      final suffix = trimmed.substring(2);
      final normalizedViaRawHome = _normalizeAbsolutePosixPath(
        '$normalizedHome/$suffix',
      );
      normalizedTarget = _normalizeAbsolutePosixPath(
        '$canonicalHome/$suffix',
      );
      if (!_isWithinDirectory(normalizedViaRawHome, normalizedHome) ||
          !_isWithinDirectory(normalizedTarget, canonicalHome)) {
        throw FileSystemException('Path escapes home directory', rawPath);
      }
      resolvedTarget = _resolveRealPathWithAncestors(normalizedTarget);
      if (!_isWithinDirectory(resolvedTarget, canonicalHome)) {
        throw FileSystemException('Symlink escapes home directory', rawPath);
      }
    } else {
      normalizedTarget = _normalizeAbsolutePosixPath(trimmed);
      resolvedTarget = _resolveRealPathWithAncestors(normalizedTarget);
    }

    _assertExternalPathNotBlocked(
      rawPath: rawPath,
      normalizedTarget: normalizedTarget,
      resolvedTarget: resolvedTarget,
      normalizedHome: normalizedHome,
      canonicalHome: canonicalHome,
      write: write,
    );
    return resolvedTarget;
  }

  String _resolveInternalPackPath({
    required String packId,
    required String trimmed,
    required bool allowRoot,
  }) {
    final cleanId = packId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final dataDir = Directory('${rootDirectory().path}/script_data/$cleanId');
    dataDir.createSync(recursive: true);
    final canonicalDataRoot = _resolveRealPathWithAncestors(
      _normalizeAbsolutePosixPath(dataDir.resolveSymbolicLinksSync()),
    );
    final stack = <String>[];
    for (final seg in trimmed.replaceAll('\\', '/').split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isEmpty) {
          throw const FormatException(
            'Relative fs path cannot traverse above pack data dir',
          );
        }
        stack.removeLast();
        continue;
      }
      stack.add(seg);
    }
    if (stack.isEmpty) {
      if (allowRoot) return canonicalDataRoot;
      throw const FormatException('Relative fs path resolves to directory');
    }
    final candidatePath = '$canonicalDataRoot/${stack.join('/')}';
    final resolved = _resolveRealPathWithAncestors(candidatePath);
    if (!_isWithinDirectory(resolved, canonicalDataRoot)) {
      throw const FileSystemException('Symlink escapes pack data directory');
    }
    return resolved;
  }

  void _assertExternalPathNotBlocked({
    required String rawPath,
    required String normalizedTarget,
    required String resolvedTarget,
    required String normalizedHome,
    required String canonicalHome,
    required bool write,
  }) {
    const alwaysBlockedGlobal = <String>[
      '/etc/shadow',
      '/etc/gshadow',
      '/etc/sudoers',
      '/etc/sudoers.d',
      '/proc/self/mem',
      '/proc/self/environ',
    ];
    for (final entry in alwaysBlockedGlobal) {
      if (_matchesProtectedPrefix(normalizedTarget, resolvedTarget, entry)) {
        throw FileSystemException(
          'Access to sensitive path is blocked',
          rawPath,
        );
      }
    }

    const alwaysBlockedHomeSubpaths = <String>[
      '/.ssh',
      '/.gnupg',
      '/.aws',
      '/.kube',
      '/.docker/config.json',
      '/.netrc',
      '/.config/gh/hosts.yml',
      '/.local/share/keyrings',
    ];
    for (final sub in alwaysBlockedHomeSubpaths) {
      if (normalizedHome.isNotEmpty &&
          _matchesProtectedPrefix(
            normalizedTarget,
            resolvedTarget,
            '$normalizedHome$sub',
          )) {
        throw FileSystemException(
          'Access to sensitive credential path is blocked',
          rawPath,
        );
      }
      if (canonicalHome.isNotEmpty &&
          _matchesProtectedPrefix(
            normalizedTarget,
            resolvedTarget,
            '$canonicalHome$sub',
          )) {
        throw FileSystemException(
          'Access to sensitive credential path is blocked',
          rawPath,
        );
      }
    }

    if (!write) return;

    final rootPath = rootDirectory().path;
    const protectedRootEntries = <String>[
      'script_permissions.json',
      'denial_shell_kit.json',
      'denial_topbar.json',
      'denial_dock.json',
      'denial_shell.ipc',
      'calendar_subscriptions.json',
      'denial_window_rules.json',
      'libs',
      'packs',
      'shells',
      'extensions',
    ];
    for (final entry in protectedRootEntries) {
      final target = _normalizeAbsolutePosixPath('$rootPath/$entry');
      if (_matchesProtectedPrefix(normalizedTarget, resolvedTarget, target)) {
        throw FileSystemException(
          'Write access to protected shell path ($entry) is blocked',
          rawPath,
        );
      }
    }

    final env = environment ?? Platform.environment;
    final xdgConfig = (env['XDG_CONFIG_HOME'] ?? '').trim();
    final configBases = <String>[
      if (xdgConfig.startsWith('/')) _normalizeAbsolutePosixPath(xdgConfig),
      if (normalizedHome.isNotEmpty) '$normalizedHome/.config',
      if (canonicalHome.isNotEmpty && canonicalHome != normalizedHome)
        '$canonicalHome/.config',
    ];
    for (final cfgBase in configBases) {
      for (final sub in const <String>['/denial', '/autostart']) {
        if (_matchesProtectedPrefix(
          normalizedTarget,
          resolvedTarget,
          '$cfgBase$sub',
        )) {
          throw FileSystemException(
            'Write access to protected shell config or autostart path is blocked',
            rawPath,
          );
        }
      }
    }

    final xdgData = (env['XDG_DATA_HOME'] ?? '').trim();
    final dataBases = <String>[
      if (xdgData.startsWith('/')) _normalizeAbsolutePosixPath(xdgData),
      if (normalizedHome.isNotEmpty) '$normalizedHome/.local/share',
      if (canonicalHome.isNotEmpty && canonicalHome != normalizedHome)
        '$canonicalHome/.local/share',
    ];
    for (final dataBase in dataBases) {
      if (_matchesProtectedPrefix(
        normalizedTarget,
        resolvedTarget,
        '$dataBase/denial/libs',
      )) {
        throw FileSystemException(
          'Write access to protected native library directory is blocked',
          rawPath,
        );
      }
    }

    const writeBlockedRoots = <String>[
      '/etc',
      '/usr',
      '/bin',
      '/sbin',
      '/lib',
      '/lib64',
      '/boot',
      '/sys',
      '/proc',
      '/dev',
    ];
    for (final rootPrefix in writeBlockedRoots) {
      if (_matchesProtectedPrefix(normalizedTarget, resolvedTarget, rootPrefix)) {
        throw FileSystemException(
          'Write access to protected system path is blocked',
          rawPath,
        );
      }
    }
  }

  bool _matchesProtectedPrefix(
    String normalizedTarget,
    String resolvedTarget,
    String prefix,
  ) {
    final normPrefix = _normalizeAbsolutePosixPath(prefix);
    if (_isWithinDirectory(normalizedTarget, normPrefix) ||
        _isWithinDirectory(resolvedTarget, normPrefix)) {
      return true;
    }
    final realPrefix = _resolveRealPathWithAncestors(normPrefix);
    return _isWithinDirectory(normalizedTarget, realPrefix) ||
        _isWithinDirectory(resolvedTarget, realPrefix);
  }

  static bool _isWithinDirectory(String path, String dir) {
    if (dir == '/') return path.startsWith('/');
    return path == dir || path.startsWith('$dir/');
  }

  static String _normalizeAbsolutePosixPath(String rawAbs) {
    final stack = <String>[];
    for (final seg in rawAbs.replaceAll('\\', '/').split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isNotEmpty) stack.removeLast();
        continue;
      }
      stack.add(seg);
    }
    return stack.isEmpty ? '/' : '/${stack.join('/')}';
  }

  static String _resolveRealPathWithAncestors(String normalizedAbsPath) {
    final clean = _normalizeAbsolutePosixPath(normalizedAbsPath);
    if (clean == '/') return '/';
    final queue = <String>[
      for (final seg in clean.substring(1).split('/'))
        if (seg.isNotEmpty) seg,
    ];
    final resolvedParts = <String>[];
    var symlinkHops = 0;
    while (queue.isNotEmpty) {
      final seg = queue.removeAt(0);
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (resolvedParts.isNotEmpty) resolvedParts.removeLast();
        continue;
      }
      final candidate = resolvedParts.isEmpty
          ? '/$seg'
          : '/${resolvedParts.join('/')}/$seg';
      final entityType = FileSystemEntity.typeSync(
        candidate,
        followLinks: false,
      );
      if (entityType == FileSystemEntityType.link) {
        symlinkHops++;
        if (symlinkHops > 32) {
          throw FileSystemException(
            'Too many levels of symbolic links',
            normalizedAbsPath,
          );
        }
        final target = Link(candidate).targetSync().replaceAll('\\', '/');
        final targetParts = <String>[
          for (final part in target.split('/'))
            if (part.isNotEmpty) part,
        ];
        if (target.startsWith('/')) {
          resolvedParts.clear();
        }
        queue.insertAll(0, targetParts);
        continue;
      }
      resolvedParts.add(seg);
    }
    return resolvedParts.isEmpty ? '/' : '/${resolvedParts.join('/')}';
  }

  /// Releases all timers, tethered processes, file watches, and dbus watches for [packId].
  void disposePack(String packId) {
    _timers.remove(packId)?.values.forEach((t) => t.cancel());
    _procs.remove(packId)?.values.forEach((p) => p.dispose());
    _fsWatches.remove(packId)?.values.forEach((w) => w.dispose());
    _dbusWatches.remove(packId)?.values.forEach((d) => d.dispose());
    _httpStreams.remove(packId)?.values.forEach((h) => h.dispose());
  }

  /// Immediately terminates any active streams, spawned processes, DBus
  /// watches, external FS watches, or timers for [packId] that depend on
  /// [revokedPermission].
  void revokePermission(String packId, String revokedPermission) {
    final perm = revokedPermission.trim();
    if (perm.isEmpty) return;
    final revokeAll = perm == '*';
    if (revokeAll ||
        perm == 'network.http' ||
        perm == 'network' ||
        perm == 'network.*') {
      _httpStreams.remove(packId)?.values.forEach((h) => h.dispose());
    } else if (perm == ScriptPermissionsStore.permNetworkLocalhost) {
      final streams = _httpStreams[packId];
      if (streams != null) {
        final drop = <String>[
          for (final e in streams.entries)
            if (e.value.targetsLoopback) e.key,
        ];
        for (final id in drop) {
          streams.remove(id)?.dispose();
        }
        if (streams.isEmpty) _httpStreams.remove(packId);
      }
    }
    if (revokeAll ||
        perm == 'system.exec' ||
        perm == 'exec' ||
        perm == 'system' ||
        perm == 'system.*') {
      _procs.remove(packId)?.values.forEach((p) => p.dispose());
    }
    if (revokeAll ||
        perm == 'system.dbus' ||
        perm == 'dbus' ||
        perm == 'system' ||
        perm == 'system.*') {
      _dbusWatches.remove(packId)?.values.forEach((d) => d.dispose());
    }
    if (revokeAll ||
        perm == 'fs.read' ||
        perm == 'fs' ||
        perm == 'fs.*') {
      final watches = _fsWatches[packId];
      if (watches != null) {
        final drop = <String>[
          for (final e in watches.entries)
            if (revokeAll || e.value.isExternal) e.key,
        ];
        for (final id in drop) {
          watches.remove(id)?.dispose();
        }
        if (watches.isEmpty) _fsWatches.remove(packId);
      }
    }
    if (revokeAll || perm == 'timers' || perm == 'timer') {
      _timers.remove(packId)?.values.forEach((t) => t.cancel());
    }
  }

  Future<void> disposeAll() async {
    _disposed = true;
    for (final packId in <String>{
      ..._timers.keys,
      ..._procs.keys,
      ..._fsWatches.keys,
      ..._dbusWatches.keys,
      ..._httpStreams.keys,
    }) {
      disposePack(packId);
    }
  }

  void _handleTimerStart(
    String packId,
    Map<String, Object?> req, {
    required bool repeat,
  }) {
    final timerId = req['id']?.toString() ?? '';
    final callbackId = req['callbackId']?.toString() ?? '';
    if (timerId.isEmpty || callbackId.isEmpty) return;

    final map = _timers.putIfAbsent(packId, () => <String, Timer>{});
    map.remove(timerId)?.cancel();
    if (map.length >= kMaxTimersPerPack) {
      _diag(
        packId,
        'Rejected timer "$timerId": max $kMaxTimersPerPack active timers reached',
      );
      return;
    }

    final rawMs = req['delayMs'] is num
        ? (req['delayMs'] as num).round()
        : kMinTimerIntervalMs;
    final duration = Duration(milliseconds: rawMs.clamp(kMinTimerIntervalMs, 86400000));
    if (repeat) {
      map[timerId] = Timer.periodic(duration, (_) {
        if (_disposed || !(_timers[packId]?.containsKey(timerId) ?? false)) return;
        _emitEvent(packId, <String, Object?>{
          'kind': 'callback',
          'callbackId': callbackId,
          'args': <Object?>[timerId],
        });
      });
    } else {
      map[timerId] = Timer(duration, () {
        _timers[packId]?.remove(timerId);
        if (_disposed) return;
        _emitEvent(packId, <String, Object?>{
          'kind': 'callback',
          'callbackId': callbackId,
          'releaseCallback': true,
          'args': <Object?>[timerId],
        });
      });
    }
  }

  void _handleTimerClear(String packId, Map<String, Object?> req) {
    final timerId = req['id']?.toString() ?? '';
    if (timerId.isEmpty) return;
    _timers[packId]?.remove(timerId)?.cancel();
  }

  Future<void> _handleProcExec(String packId, Map<String, Object?> req) async {
    final promiseId = req['promiseId']?.toString() ?? '';
    if (!permissionsForPack(packId).contains('system.exec')) {
      const msg = 'Permission "system.exec" required for proc.exec';
      _diag(packId, msg);
      await _rejectOrEmit(packId, promiseId, msg);
      return;
    }
    final command = req['command']?.toString().trim() ?? '';
    if (command.isEmpty || command.contains('\x00')) {
      await _rejectOrEmit(packId, promiseId, 'Invalid proc.exec command');
      return;
    }
    final args = _stringList(req['args']);
    final rawTimeout = req['timeoutMs'] is num ? (req['timeoutMs'] as num).round() : 5000;
    try {
      final res = await runDetached(
        command,
        args,
        input: req['stdin']?.toString(),
        timeout: Duration(milliseconds: rawTimeout.clamp(100, 30000)),
        maxOutputBytes: kMaxProcOutputBytes,
      );
      if (_disposed) return;
      await onHostEvent(packId, <String, Object?>{
        'kind': 'promise',
        'promiseId': promiseId,
        'ok': true,
        'value': <String, Object?>{
          'ok': res.exitCode == 0,
          'exitCode': res.exitCode,
          'stdout': res.stdout,
        },
      });
    } on Object catch (err) {
      await _rejectOrEmit(packId, promiseId, 'proc.exec failed: $err');
    }
  }

  Future<void> _handleProcSpawn(String packId, Map<String, Object?> req) async {
    final handleId = req['id']?.toString() ?? '';
    final onLineCb = req['onLineCallbackId']?.toString() ?? '';
    final onStderrCb = req['onStderrCallbackId']?.toString() ?? '';
    final onExitCb = req['onExitCallbackId']?.toString() ?? '';
    if (handleId.isEmpty) return;

    if (!permissionsForPack(packId).contains('system.exec')) {
      _diag(packId, 'Permission "system.exec" required for proc.spawn');
      if (onExitCb.isNotEmpty) {
        await onHostEvent(packId, <String, Object?>{
          'kind': 'callback',
          'callbackId': onExitCb,
          'releaseCallback': true,
          'args': <Object?>[
            <String, Object?>{'exitCode': -1, 'error': 'Missing system.exec permission'},
          ],
        });
      }
      return;
    }

    final command = req['command']?.toString().trim() ?? '';
    if (command.isEmpty || command.contains('\x00')) return;
    final packProcs = _procs.putIfAbsent(packId, () => <String, _TetheredProc>{});
    packProcs.remove(handleId)?.dispose();
    if (packProcs.length >= kMaxSpawnedProcsPerPack) {
      _diag(packId, 'Rejected proc.spawn: max $kMaxSpawnedProcsPerPack processes');
      return;
    }

    final exitFilePath =
        '${Directory.systemTemp.path}/denial_proc_rc_${pid}_${DateTime.now().microsecondsSinceEpoch}.txt';
    try {
      final proc = await startTethered(
        <String>[command, ..._stringList(req['args'])],
        exitCodePath: exitFilePath,
      );
      if (_disposed || _procs[packId] == null) {
        stopTethered(proc);
        return;
      }
      var closed = false;
      var stdoutDone = false;
      var stderrDone = false;
      final handle = _TetheredProc(proc, exitCodePath: exitFilePath);
      packProcs[handleId] = handle;
      var outWindowStartMs = DateTime.now().millisecondsSinceEpoch;
      var outLinesInWindow = 0;
      var errWindowStartMs = DateTime.now().millisecondsSinceEpoch;
      var errLinesInWindow = 0;

      Future<void> maybeComplete() async {
        if (closed || !stdoutDone || !stderrDone) return;
        closed = true;
        var exitCode = 0;
        final rcFile = File(exitFilePath);
        for (var attempt = 0; attempt < 20; attempt++) {
          if (rcFile.existsSync()) {
            final parsed = int.tryParse(rcFile.readAsStringSync().trim());
            if (parsed != null) {
              exitCode = parsed;
              break;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        _procs[packId]?.remove(handleId)?.dispose();
        if (!_disposed && onExitCb.isNotEmpty) {
          _emitEvent(packId, <String, Object?>{
            'kind': 'callback',
            'callbackId': onExitCb,
            'releaseCallback': true,
            'args': <Object?>[
              <String, Object?>{'exitCode': exitCode},
            ],
          });
        }
      }

      handle.stdoutSub = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (_disposed || closed) return;
              final now = DateTime.now().millisecondsSinceEpoch;
              if (now - outWindowStartMs >= 1000) {
                outWindowStartMs = now;
                outLinesInWindow = 0;
              }
              if (outLinesInWindow >= 64) return;
              outLinesInWindow++;
              final capped = line.length > kMaxStreamLineChars
                  ? line.substring(0, kMaxStreamLineChars)
                  : line;
              if (onLineCb.isNotEmpty) {
                _emitEvent(packId, <String, Object?>{
                  'kind': 'callback',
                  'callbackId': onLineCb,
                  'args': <Object?>[capped],
                });
              }
            },
            onDone: () {
              stdoutDone = true;
              unawaited(maybeComplete());
            },
            onError: (_) {
              stdoutDone = true;
              unawaited(maybeComplete());
            },
          );

      handle.stderrSub = proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (_disposed || closed) return;
              final now = DateTime.now().millisecondsSinceEpoch;
              if (now - errWindowStartMs >= 1000) {
                errWindowStartMs = now;
                errLinesInWindow = 0;
              }
              if (errLinesInWindow >= 64) return;
              errLinesInWindow++;
              final capped = line.length > kMaxStreamLineChars
                  ? line.substring(0, kMaxStreamLineChars)
                  : line;
              if (onStderrCb.isNotEmpty) {
                _emitEvent(packId, <String, Object?>{
                  'kind': 'callback',
                  'callbackId': onStderrCb,
                  'args': <Object?>[capped],
                });
              }
            },
            onDone: () {
              stderrDone = true;
              unawaited(maybeComplete());
            },
            onError: (_) {
              stderrDone = true;
              unawaited(maybeComplete());
            },
          );
    } on Object catch (err) {
      _diag(packId, 'proc.spawn failed: $err');
    }
  }
}
