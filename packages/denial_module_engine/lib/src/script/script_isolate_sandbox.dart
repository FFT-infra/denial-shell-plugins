/// Dedicated Dart `Isolate` sandbox hosting one QuickJS-ng runtime per script
/// pack with hard memory cap, C interrupt timeout, and crash isolation.
library;

import 'dart:async';
import 'dart:isolate';

import 'qjs_ffi_bindings.dart';
import 'script_module_loader.dart';
import 'script_pack_spec.dart';
import 'script_sdk_prelude.dart';
import 'script_storage.dart';

/// Structured turn output produced by a sandboxed script invocation.
class ScriptSandboxTurnResult {
  const ScriptSandboxTurnResult({
    required this.ok,
    this.status = QjsEvalStatus.ok,
    this.error,
    this.output,
    this.subscriptions = const <String>[],
    this.includeSeconds = false,
    this.settingsSchema = const <Object?>[],
    this.settingsBlueprint,
    this.publishes = const <({String key, Object? value})>[],
    this.actions = const <Map<String, Object?>>[],
    this.storageOps = const <ScriptStorageOp>[],
    this.hostRequests = const <Map<String, Object?>>[],
    this.registeredActions = const <String>[],
    this.hasLauncher = false,
    this.renderNeeded = false,
    this.logs = const <String>[],
    this.handled = false,
    this.stateChanged = false,
    this.memoryUsageBytes = 0,
  });

  final bool ok;
  final QjsEvalStatus status;
  final String? error;
  final Object? output;
  final List<String> subscriptions;
  final bool includeSeconds;
  final List<Object?> settingsSchema;
  final Map<String, Object?>? settingsBlueprint;
  final List<({String key, Object? value})> publishes;
  final List<Map<String, Object?>> actions;
  final List<ScriptStorageOp> storageOps;
  final List<Map<String, Object?>> hostRequests;
  final List<String> registeredActions;
  final bool hasLauncher;
  final bool renderNeeded;
  final List<String> logs;
  final bool handled;
  final bool stateChanged;
  final int memoryUsageBytes;

  static ScriptSandboxTurnResult failure(
    QjsEvalStatus status,
    String error, {
    int memoryUsageBytes = 0,
  }) => ScriptSandboxTurnResult(
    ok: false,
    status: status,
    error: error,
    memoryUsageBytes: memoryUsageBytes,
  );
}

class _WorkerStartup {
  const _WorkerStartup({
    required this.replyPort,
    required this.libraryPath,
    required this.memoryLimitBytes,
    required this.timeoutMs,
  });

  final SendPort replyPort;
  final String libraryPath;
  final int memoryLimitBytes;
  final int timeoutMs;
}

/// Manages one background Dart `Isolate` + `QjsNativeEngine` for a single
/// script pack. Never executes JS on the Flutter UI isolate.
class ScriptIsolateSandbox {
  ScriptIsolateSandbox({
    required this.libraryPath,
    required this.pack,
  });

  final String libraryPath;
  final ScriptPackMeta pack;

  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _replyPort;
  ReceivePort? _errorPort;
  ReceivePort? _exitPort;
  StreamSubscription<dynamic>? _replySub;
  StreamSubscription<dynamic>? _errorSub;
  StreamSubscription<dynamic>? _exitSub;
  final Map<int, Completer<Map<String, Object?>>> _pending =
      <int, Completer<Map<String, Object?>>>{};
  int _nextReqId = 1;
  bool _disposed = false;
  bool _loaded = false;

  bool get isRunning => _isolate != null && _workerPort != null && !_disposed;
  bool get isLoaded => _loaded;

  /// Spawns the worker Isolate if needed, evaluates the pack source or bundle,
  /// and returns initial subscriptions, settings schema, and side effects.
  Future<ScriptSandboxTurnResult> load({
    String? source,
    ScriptModuleBundle? bundle,
    Map<String, Object?> initialSettings = const <String, Object?>{},
    Map<String, Object?> initialStorage = const <String, Object?>{},
    Map<String, Object?> restoredState = const <String, Object?>{},
  }) async {
    if (_disposed) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Sandbox disposed',
      );
    }
    try {
      await _ensureStarted();
    } on Object catch (err) {
      await _killWorker('Sandbox startup failed: $err');
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        '$err',
      );
    }
    final res = await _request(<String, Object?>{
      'op': 'load',
      'source': source,
      'files': bundle?.files,
      'entryFile': bundle?.entryRelativePath ?? pack.mainFile,
      'filename': pack.entryFilePath,
      'meta': <String, Object?>{
        'id': pack.id,
        'name': pack.name,
        'mode': pack.mode.name,
        'dir': pack.directoryPath,
        'fallbackManifestId': pack.fallbackManifestId,
        'entryFile': bundle?.entryRelativePath ?? pack.mainFile,
        'files': bundle?.files,
        'settings': initialSettings,
        'storage': initialStorage,
        if (restoredState.isNotEmpty) 'restoredState': restoredState,
      },
    });
    _loaded = res.ok;
    return res;
  }

  /// Invokes `onBeforeReload()` inside the sandbox and captures `_localState`
  /// so transient UI state survives hot reload.
  Future<Map<String, Object?>> captureStateBeforeReload() async {
    if (_disposed || !_loaded || !isRunning) return const <String, Object?>{};
    final port = _workerPort;
    if (port == null) return const <String, Object?>{};
    final reqId = _nextReqId++;
    final completer = Completer<Map<String, Object?>>();
    _pending[reqId] = completer;
    port.send(<String, Object?>{'op': 'beforeReload', 'reqId': reqId});
    try {
      final raw = await completer.future.timeout(
        Duration(milliseconds: pack.timeoutMs + 250),
      );
      final data = raw['data'];
      if (raw['ok'] == true && data is Map && data['state'] is Map) {
        return <String, Object?>{
          for (final e in (data['state'] as Map).entries)
            if (e.key is String) e.key as String: e.value,
        };
      }
    } on Object {
      _pending.remove(reqId);
    }
    return const <String, Object?>{};
  }

  /// Invokes `onUnload()` hooks cleanly before pack disable or disposal.
  Future<void> unloadLifecycle() async {
    if (_disposed || !_loaded || !isRunning) return;
    final port = _workerPort;
    if (port == null) return;
    final reqId = _nextReqId++;
    final completer = Completer<Map<String, Object?>>();
    _pending[reqId] = completer;
    port.send(<String, Object?>{'op': 'unload', 'reqId': reqId});
    try {
      await completer.future.timeout(const Duration(milliseconds: 400));
    } on Object {
      _pending.remove(reqId);
    }
  }

  /// Hot-reloads [source] or [bundle] by resetting the QuickJS-ng context
  /// inside the existing warm Isolate when healthy (sub-10ms reload), or
  /// respawning the Isolate if it was killed/unstarted.
  Future<ScriptSandboxTurnResult> reload({
    String? source,
    ScriptModuleBundle? bundle,
    Map<String, Object?> initialSettings = const <String, Object?>{},
    Map<String, Object?> initialStorage = const <String, Object?>{},
    Map<String, Object?> restoredState = const <String, Object?>{},
  }) async {
    if (_disposed) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Sandbox disposed',
      );
    }
    if (!isRunning) {
      return load(
        source: source,
        bundle: bundle,
        initialSettings: initialSettings,
        initialStorage: initialStorage,
        restoredState: restoredState,
      );
    }
    final res = await _request(<String, Object?>{
      'op': 'reload',
      'source': source,
      'files': bundle?.files,
      'entryFile': bundle?.entryRelativePath ?? pack.mainFile,
      'filename': pack.entryFilePath,
      'meta': <String, Object?>{
        'id': pack.id,
        'name': pack.name,
        'mode': pack.mode.name,
        'dir': pack.directoryPath,
        'fallbackManifestId': pack.fallbackManifestId,
        'entryFile': bundle?.entryRelativePath ?? pack.mainFile,
        'files': bundle?.files,
        'settings': initialSettings,
        'storage': initialStorage,
        if (restoredState.isNotEmpty) 'restoredState': restoredState,
      },
    });
    _loaded = res.ok;
    return res;
  }

  /// Evaluates `render(ctx)` inside the worker Isolate with the current bus
  /// snapshot and settings.
  Future<ScriptSandboxTurnResult> render({
    required Map<String, Object?> busSnapshot,
    required Map<String, Object?> settings,
    Map<String, Object?>? output,
    Map<String, Object?>? outputs,
  }) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{
      'op': 'render',
      'bus': busSnapshot,
      'settings': settings,
      if (output != null) 'output': output,
      if (outputs != null) 'outputs': outputs,
    });
  }

  /// Invokes a JS closure handler registered during the last `render(ctx)` turn.
  Future<ScriptSandboxTurnResult> invokeHandler({
    required String handlerId,
    Map<String, Object?> params = const <String, Object?>{},
  }) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{
      'op': 'invoke',
      'handlerId': handlerId,
      'params': params,
    });
  }

  /// Delivers an async host callback or promise resolution into the sandbox.
  Future<ScriptSandboxTurnResult> deliverHostEvent(
    Map<String, Object?> event,
  ) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{'op': 'hostEvent', 'event': event});
  }

  /// Invokes a custom pack action registered via `actions.register` or `exports.actions`.
  Future<ScriptSandboxTurnResult> invokeAction({
    required String actionId,
    Map<String, Object?> params = const <String, Object?>{},
  }) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{
      'op': 'invokeAction',
      'actionId': actionId,
      'params': params,
    });
  }

  /// Queries a script pack's `launcher.register` source.
  Future<ScriptSandboxTurnResult> searchLauncher(String query) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{'op': 'searchLauncher', 'query': query});
  }

  /// Activates a launcher search item returned by `searchLauncher`.
  Future<ScriptSandboxTurnResult> activateLauncher({
    required String itemId,
    Map<String, Object?> params = const <String, Object?>{},
  }) async {
    if (_disposed || !_loaded || !isRunning) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Script sandbox not loaded',
      );
    }
    return _request(<String, Object?>{
      'op': 'activateLauncher',
      'itemId': itemId,
      'params': params,
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    _loaded = false;
    await _killWorker('Sandbox disposed', graceful: true);
  }

  Future<void> _ensureStarted() async {
    if (isRunning) return;
    await _killWorker('Restarting worker');

    final replyPort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();
    final ready = Completer<SendPort>();

    _replyPort = replyPort;
    _errorPort = errorPort;
    _exitPort = exitPort;

    _replySub = replyPort.listen((dynamic message) {
      if (message is SendPort) {
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      if (message is Map) {
        final id = message['reqId'];
        if (id == -1 && !ready.isCompleted) {
          final err =
              message['error']?.toString() ??
              'Failed starting QuickJS-ng worker';
          ready.completeError(StateError(err));
          return;
        }
        if (id is int) {
          final completer = _pending.remove(id);
          if (completer != null && !completer.isCompleted) {
            completer.complete(<String, Object?>{
              for (final e in message.entries)
                if (e.key is String) e.key as String: e.value,
            });
          }
        }
      }
    });

    _errorSub = errorPort.listen((dynamic err) {
      final msg = 'Worker isolate error: $err';
      if (!ready.isCompleted) ready.completeError(StateError(msg));
      _failAllPending(QjsEvalStatus.jsError, msg);
    });

    _exitSub = exitPort.listen((_) {
      if (!ready.isCompleted) {
        ready.completeError(StateError('Worker isolate exited before ready'));
      }
      _failAllPending(
        QjsEvalStatus.runtimeUnavailable,
        'Worker isolate exited unexpectedly',
      );
    });

    _isolate = await Isolate.spawn<_WorkerStartup>(
      _qjsWorkerMain,
      _WorkerStartup(
        replyPort: replyPort.sendPort,
        libraryPath: libraryPath,
        memoryLimitBytes: pack.memoryLimitBytes,
        timeoutMs: pack.timeoutMs,
      ),
      errorsAreFatal: true,
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
      debugName: 'denial_qjs_${pack.id}',
    );

    _workerPort = await ready.future.timeout(
      const Duration(seconds: 3),
      onTimeout: () => throw TimeoutException('QuickJS worker handshake timed out'),
    );
  }

  Future<ScriptSandboxTurnResult> _request(Map<String, Object?> payload) async {
    final port = _workerPort;
    if (port == null || _disposed) {
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.runtimeUnavailable,
        'Worker unavailable',
      );
    }
    final reqId = _nextReqId++;
    final completer = Completer<Map<String, Object?>>();
    _pending[reqId] = completer;
    port.send(<String, Object?>{...payload, 'reqId': reqId});

    // Hard host watchdog slightly above C interrupt deadline so even native
    // stalls cannot hang the shell host.
    final watchdogMs = pack.timeoutMs + 350;
    try {
      final raw = await completer.future.timeout(
        Duration(milliseconds: watchdogMs),
      );
      return _parseWorkerResponse(raw);
    } on TimeoutException {
      _pending.remove(reqId);
      _loaded = false;
      await _killWorker('Sandbox watchdog timeout after ${pack.timeoutMs}ms');
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.timeout,
        'Script execution timed out after ${pack.timeoutMs} ms',
      );
    } on Object catch (err) {
      _pending.remove(reqId);
      _loaded = false;
      await _killWorker('Sandbox request error: $err');
      return ScriptSandboxTurnResult.failure(
        QjsEvalStatus.jsError,
        '$err',
      );
    }
  }

  ScriptSandboxTurnResult _parseWorkerResponse(Map<String, Object?> raw) {
    final statusCode = raw['status'] is int ? raw['status'] as int : 1;
    final status = QjsEvalStatus.fromCode(statusCode);
    final mem = raw['memoryUsageBytes'] is int
        ? raw['memoryUsageBytes'] as int
        : 0;
    if (raw['ok'] != true) {
      return ScriptSandboxTurnResult.failure(
        status,
        raw['error']?.toString() ?? 'Unknown script error',
        memoryUsageBytes: mem,
      );
    }
    final data = raw['data'] is Map ? raw['data'] as Map : const <Object?, Object?>{};
    final subs = <String>[
      if (data['subscriptions'] is List)
        for (final item in data['subscriptions'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final pubs = <({String key, Object? value})>[
      if (data['publishes'] is List)
        for (final item in data['publishes'] as List)
          if (item is Map && item['key'] is String)
            (key: item['key'] as String, value: item['value']),
    ];
    final acts = <Map<String, Object?>>[
      if (data['actions'] is List)
        for (final item in data['actions'] as List)
          if (item is Map)
            <String, Object?>{
              for (final e in item.entries)
                if (e.key is String) e.key as String: e.value,
            },
    ];
    final logs = <String>[
      if (data['logs'] is List)
        for (final item in data['logs'] as List)
          if (item is String) item,
    ];
    final storageOps = <ScriptStorageOp>[];
    if (data['storageOps'] is List) {
      for (final item in data['storageOps'] as List) {
        if (item is Map) {
          final op = ScriptStorageOp.fromJson(<String, Object?>{
            for (final e in item.entries)
              if (e.key is String) e.key as String: e.value,
          });
          if (op != null) storageOps.add(op);
        }
      }
    }
    final hostRequests = <Map<String, Object?>>[
      if (data['hostRequests'] is List)
        for (final item in data['hostRequests'] as List)
          if (item is Map)
            <String, Object?>{
              for (final e in item.entries)
                if (e.key is String) e.key as String: e.value,
            },
    ];
    final regActions = <String>[
      if (data['registeredActions'] is List)
        for (final item in data['registeredActions'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final schema = data['settingsSchema'] is List
        ? List<Object?>.unmodifiable(data['settingsSchema'] as List)
        : const <Object?>[];
    final blueprint = data['settingsBlueprint'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in (data['settingsBlueprint'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : null;
    return ScriptSandboxTurnResult(
      ok: true,
      status: QjsEvalStatus.ok,
      output: data['output'],
      subscriptions: List<String>.unmodifiable(subs),
      includeSeconds: data['includeSeconds'] == true,
      settingsSchema: schema,
      settingsBlueprint: blueprint,
      publishes: List<({String key, Object? value})>.unmodifiable(pubs),
      actions: List<Map<String, Object?>>.unmodifiable(acts),
      storageOps: List<ScriptStorageOp>.unmodifiable(storageOps),
      hostRequests: List<Map<String, Object?>>.unmodifiable(hostRequests),
      registeredActions: List<String>.unmodifiable(regActions),
      hasLauncher: data['hasLauncher'] == true,
      renderNeeded: data['renderNeeded'] == true,
      logs: List<String>.unmodifiable(logs),
      handled: data['handled'] == true,
      stateChanged: data['stateChanged'] == true,
      memoryUsageBytes: mem,
    );
  }

  void _failAllPending(QjsEvalStatus status, String message) {
    if (_pending.isEmpty) return;
    final entries = _pending.values.toList(growable: false);
    _pending.clear();
    for (final c in entries) {
      if (!c.isCompleted) {
        c.complete(<String, Object?>{
          'ok': false,
          'status': status.code,
          'error': message,
        });
      }
    }
  }

  Future<void> _killWorker(String reason, {bool graceful = false}) async {
    _loaded = false;
    final port = _workerPort;
    _workerPort = null;
    _failAllPending(QjsEvalStatus.runtimeUnavailable, reason);

    final iso = _isolate;
    _isolate = null;

    // Attempt graceful native QuickJS runtime destruction before force-killing
    // the isolate so JSRuntime/JSContext memory is freed instead of leaked.
    if (iso != null && port != null) {
      final exitDone = Completer<void>();
      final exitWaitPort = ReceivePort();
      exitWaitPort.listen((_) {
        if (!exitDone.isCompleted) exitDone.complete();
      });
      try {
        iso.addOnExitListener(exitWaitPort.sendPort);
        port.send(<String, Object?>{'op': 'dispose'});
        await exitDone.future.timeout(
          Duration(milliseconds: graceful ? 120 : 50),
          onTimeout: () {},
        );
      } on Object {
        // Fall through to hard kill.
      } finally {
        try {
          iso.removeOnExitListener(exitWaitPort.sendPort);
        } on Object {
          // Ignore if isolate already exited.
        }
        exitWaitPort.close();
      }
      if (!exitDone.isCompleted) {
        iso.kill(priority: Isolate.immediate);
      }
    } else if (iso != null) {
      iso.kill(priority: Isolate.immediate);
    }

    await _replySub?.cancel();
    await _errorSub?.cancel();
    await _exitSub?.cancel();
    _replySub = null;
    _errorSub = null;
    _exitSub = null;
    _replyPort?.close();
    _errorPort?.close();
    _exitPort?.close();
    _replyPort = null;
    _errorPort = null;
    _exitPort = null;
  }
}

void _qjsWorkerMain(_WorkerStartup startup) {
  final inbox = ReceivePort();
  QjsNativeEngine? engine;
  try {
    engine = QjsNativeEngine.open(
      libraryPath: startup.libraryPath,
      memoryLimitBytes: startup.memoryLimitBytes,
      timeoutMs: startup.timeoutMs,
    );
    if (engine == null) {
      startup.replyPort.send(<String, Object?>{
        'reqId': -1,
        'ok': false,
        'status': QjsEvalStatus.runtimeUnavailable.code,
        'error': 'Failed creating QuickJS-ng engine',
      });
      inbox.close();
      return;
    }
    final preludeRes = _evalAllPreludes(engine);
    if (!preludeRes.isOk) {
      engine.dispose();
      inbox.close();
      return;
    }
  } on Object {
    engine?.dispose();
    inbox.close();
    return;
  }

  startup.replyPort.send(inbox.sendPort);

  inbox.listen((dynamic rawMsg) {
    if (rawMsg is! Map) return;
    final op = rawMsg['op']?.toString() ?? '';
    final reqId = rawMsg['reqId'] is int ? rawMsg['reqId'] as int : 0;

    if (op == 'dispose') {
      engine?.dispose();
      engine = null;
      inbox.close();
      return;
    }

    final eng = engine;
    if (eng == null || eng.isDisposed) {
      startup.replyPort.send(<String, Object?>{
        'reqId': reqId,
        'ok': false,
        'status': QjsEvalStatus.runtimeUnavailable.code,
        'error': 'QuickJS-ng engine disposed',
      });
      return;
    }

    QjsEvalResult evalRes;
    if (op == 'reload') {
      engine?.dispose();
      engine = null;
      try {
        final next = QjsNativeEngine.open(
          libraryPath: startup.libraryPath,
          memoryLimitBytes: startup.memoryLimitBytes,
          timeoutMs: startup.timeoutMs,
        );
        if (next == null) {
          evalRes = const QjsEvalResult(
            status: QjsEvalStatus.runtimeUnavailable,
            error: 'Failed recreating QuickJS-ng engine',
          );
        } else {
          final pre = _evalAllPreludes(next);
          if (!pre.isOk) {
            next.dispose();
            evalRes = pre;
          } else {
            engine = next;
            evalRes = _loadBundleOrSource(next, rawMsg);
          }
        }
      } on Object catch (err) {
        evalRes = QjsEvalResult(
          status: QjsEvalStatus.runtimeUnavailable,
          error: '$err',
        );
      }
    } else if (op == 'load') {
      evalRes = _loadBundleOrSource(eng, rawMsg);
    } else if (op == 'beforeReload') {
      evalRes = eng.callJson('__denial_before_reload', null);
    } else if (op == 'unload') {
      evalRes = eng.callJson('__denial_unload', null);
    } else if (op == 'render') {
      evalRes = eng.callJson('__denial_render', <String, Object?>{
        'bus': rawMsg['bus'],
        'settings': rawMsg['settings'],
        if (rawMsg['output'] != null) 'output': rawMsg['output'],
        if (rawMsg['outputs'] != null) 'outputs': rawMsg['outputs'],
      });
    } else if (op == 'invoke') {
      evalRes = eng.callJson('__denial_invoke', <String, Object?>{
        'handlerId': rawMsg['handlerId'],
        'params': rawMsg['params'],
      });
    } else if (op == 'hostEvent') {
      evalRes = eng.callJson('__denial_host_event', rawMsg['event']);
    } else if (op == 'invokeAction') {
      evalRes = eng.callJson('__denial_invoke_action', <String, Object?>{
        'actionId': rawMsg['actionId'],
        'params': rawMsg['params'],
      });
    } else if (op == 'searchLauncher') {
      evalRes = eng.callJson('__denial_search_launcher', <String, Object?>{
        'query': rawMsg['query'],
      });
    } else if (op == 'activateLauncher') {
      evalRes = eng.callJson('__denial_activate_launcher', <String, Object?>{
        'itemId': rawMsg['itemId'],
        'params': rawMsg['params'],
      });
    } else {
      evalRes = const QjsEvalResult(
        status: QjsEvalStatus.invalidArg,
        error: 'Unknown worker op',
      );
    }

    startup.replyPort.send(<String, Object?>{
      'reqId': reqId,
      'ok': evalRes.isOk,
      'status': evalRes.status.code,
      'error': evalRes.error,
      'data': evalRes.value,
      'memoryUsageBytes': evalRes.memoryUsageBytes,
    });
  });
}

QjsEvalResult _evalAllPreludes(QjsNativeEngine engine) {
  final coreRes = engine.evalJson(
    kDenialScriptSdkPrelude,
    filename: '<denial_sdk_prelude>',
  );
  if (!coreRes.isOk) return coreRes;
  final hostRes = engine.evalJson(
    kDenialScriptHostPrelude,
    filename: '<denial_sdk_host_prelude>',
  );
  if (!hostRes.isOk) return hostRes;
  return engine.evalJson(
    kDenialScriptUiPrelude,
    filename: '<denial_sdk_ui_prelude>',
  );
}

QjsEvalResult _loadBundleOrSource(
  QjsNativeEngine engine,
  Map<Object?, Object?> msg,
) {
  final metaRes = engine.callJson('__denial_init_meta', msg['meta']);
  if (!metaRes.isOk) return metaRes;
  final files = msg['files'];
  if (files is Map && files.isNotEmpty) {
    return engine.callJson('__denial_run_bundle', null);
  }
  final code = msg['source']?.toString() ?? '';
  final filename = msg['filename']?.toString() ?? 'index.js';
  final scriptRes = engine.evalJson(code, filename: filename);
  return scriptRes.isOk
      ? engine.callJson('__denial_run_bundle', null)
      : scriptRes;
}
