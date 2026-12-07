part of 'script_host_capabilities.dart';

extension _ScriptHostCapabilitiesFs on ScriptHostCapabilities {
  void _handleProcKill(String packId, Map<String, Object?> req) {
    final handleId = req['id']?.toString() ?? '';
    _procs[packId]?.remove(handleId)?.dispose();
  }

  Future<void> _handleFsAsync(String packId, Map<String, Object?> req) async {
    final promiseId = req['promiseId']?.toString() ?? '';
    final op = req['op']?.toString() ?? '';
    final res = executeFsSync(packId, req);
    if (_disposed || promiseId.isEmpty) return;
    if (res['ok'] == true) {
      await onHostEvent(packId, <String, Object?>{
        'kind': 'promise',
        'promiseId': promiseId,
        'ok': true,
        'value': op == 'fs.readText'
            ? res['text']
            : (op == 'fs.exists'
                  ? res['exists']
                  : (op == 'fs.listDir' ? res['entries'] : res)),
      });
    } else {
      await _rejectOrEmit(
        packId,
        promiseId,
        res['error']?.toString() ?? 'fs operation failed',
      );
    }
  }

  void _handleFsWatch(String packId, Map<String, Object?> req) {
    final watchId = req['id']?.toString() ?? '';
    final rawPath = req['path']?.toString() ?? '';
    final callbackId = req['callbackId']?.toString() ?? '';
    if (watchId.isEmpty || callbackId.isEmpty) return;

    final map = _fsWatches.putIfAbsent(
      packId,
      () => <String, _FsWatchHandle>{},
    );
    map.remove(watchId)?.dispose();
    if (map.length >= kMaxFsWatchersPerPack) {
      _diag(packId, 'Rejected fs.watch: max $kMaxFsWatchersPerPack watchers');
      return;
    }
    try {
      final trimmedPath = rawPath.trim();
      final isExternal =
          trimmedPath.startsWith('/') || trimmedPath.startsWith('~/');
      final resolved = resolvePackFsPath(
        packId: packId,
        rawPath: rawPath,
        write: false,
        permissions: permissionsForPack(packId),
      );
      final isDir = Directory(resolved).existsSync();
      final watchDir = isDir ? Directory(resolved) : File(resolved).parent;
      if (!watchDir.existsSync()) return;
      final sub = watchDir.watch(recursive: false).listen((event) {
        if (_disposed || (!isDir && event.path != resolved)) return;
        final evType = switch (event.type) {
          FileSystemEvent.create => 'create',
          FileSystemEvent.modify => 'modify',
          FileSystemEvent.delete => 'delete',
          FileSystemEvent.move => 'move',
          _ => 'change',
        };
        _emitEvent(packId, <String, Object?>{
          'kind': 'callback',
          'callbackId': callbackId,
          'args': <Object?>[
            <String, Object?>{'path': event.path, 'type': evType},
          ],
        });
      }, onError: (_) {});
      map[watchId] = _FsWatchHandle(sub, isExternal: isExternal);
    } on Object catch (err) {
      _diag(packId, 'fs.watch denied/failed ($rawPath): $err');
    }
  }

  void _handleFsUnwatch(String packId, Map<String, Object?> req) {
    final watchId = req['id']?.toString() ?? '';
    _fsWatches[packId]?.remove(watchId)?.dispose();
  }

  Future<void> _rejectOrEmit(
    String packId,
    String promiseId,
    String error,
  ) async {
    if (_disposed || promiseId.isEmpty) return;
    await onHostEvent(packId, <String, Object?>{
      'kind': 'promise',
      'promiseId': promiseId,
      'ok': false,
      'error': error,
    });
  }

  void _emitEvent(String packId, Map<String, Object?> event) {
    unawaited(Future<void>.value(onHostEvent(packId, event)));
  }

  void _diag(String packId, String message) => onDiagnostic?.call(packId, message);
}

class _FsWatchHandle {
  _FsWatchHandle(this.subscription, {required this.isExternal});

  final StreamSubscription<FileSystemEvent> subscription;
  final bool isExternal;

  void dispose() => unawaited(subscription.cancel());
}

class _TetheredProc {
  _TetheredProc(this.process, {this.exitCodePath});

  final Process process;
  final String? exitCodePath;
  StreamSubscription<String>? stdoutSub;
  StreamSubscription<String>? stderrSub;

  void dispose() {
    unawaited(stdoutSub?.cancel());
    stdoutSub = null;
    unawaited(stderrSub?.cancel());
    stderrSub = null;
    stopTethered(process);
    if (exitCodePath != null) {
      try {
        final f = File(exitCodePath!);
        if (f.existsSync()) f.deleteSync();
      } on FileSystemException {
        // Ignore cleanup races.
      }
    }
  }
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return <String>[
    for (final item in raw)
      if (item != null && !item.toString().contains('\x00')) item.toString(),
  ];
}
