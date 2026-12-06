/// Host coordinator for QuickJS-ng script packs (`shells/<id>/` and
/// `extensions/<id>/`), managing Isolate sandboxes, Zero-Idle `ShellDataBus`
/// subscriptions, permission-gated `ShellActionEnvelope` dispatch, file-watch
/// hot reload, and automatic `mac` fallback on faults.
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

import '../../shell_surface_manifest.dart';
import 'qjs_library_locator.dart';
import 'script_directory_watcher.dart';
import 'script_host_capabilities.dart';
import 'script_isolate_sandbox.dart';
import 'script_launcher_models.dart';
import 'script_module_loader.dart';
import 'script_output_guard.dart';
import 'script_pack_bridge.dart';
import 'script_pack_spec.dart';
import 'script_storage.dart';

/// Manages lifecycle, hot reload, bus bindings, and fault isolation for
/// external QuickJS-ng script packs.
class ShellScriptManager {
  ShellScriptManager({
    Directory? rootDirectory,
    ShellDataBus? bus,
    ShellActionDispatcher? actions,
    ShellManifestRegistry? registry,
    Map<String, String>? environment,
    Duration hotReloadDebounce = const Duration(milliseconds: 25),
    String defaultFallbackManifestId = 'mac',
  }) : _explicitRootDir = rootDirectory,
       _bus = bus ?? shellDataBus,
       _actions = actions ?? shellActions,
       _registry = registry ?? shellManifestRegistry,
       _environment = environment,
       _hotReloadDebounce = hotReloadDebounce,
       _defaultFallbackManifestId = defaultFallbackManifestId;

  final Directory? _explicitRootDir;
  final ShellDataBus _bus;
  final ShellActionDispatcher _actions;
  final ShellManifestRegistry _registry;
  final Map<String, String>? _environment;
  final Duration _hotReloadDebounce;
  final String _defaultFallbackManifestId;

  final Map<String, ManagedScriptPack> _packs = <String, ManagedScriptPack>{};
  late final ScriptPackStorage _storage = ScriptPackStorage(
    rootDirectory: () => rootDirectory,
  );
  late final ScriptHostCapabilities _hostCaps = ScriptHostCapabilities(
    rootDirectory: () => rootDirectory ?? Directory.systemTemp,
    permissionsForPack: (packId) =>
        _packs[packId]?.meta.permissions ?? const <String>{},
    onHostEvent: _handleHostEvent,
    environment: _environment,
    onDiagnostic: _recordPackDiagnostic,
  );
  late final ScriptDirectoryWatcher _watcher = ScriptDirectoryWatcher(
    rootDirectory: () => rootDirectory,
    debounce: _hotReloadDebounce,
    onReloadTarget: (target) {
      if (!_started) return;
      if (target == '*') {
        unawaited(reloadAll());
      } else {
        unawaited(reloadPack(target));
      }
    },
  );
  final List<void Function()> _listeners = <void Function()>[];
  final Set<Object> _owners = <Object>{};
  static final Object _defaultOwner = Object();
  Future<void> _lifecycleQueue = Future<void>.value();
  Future<void> _opQueue = Future<void>.value();

  bool _started = false;
  bool _runtimeAvailable = false;
  String? _libraryPath;
  String? _unavailableReason;
  String? _activeShellId;
  int _reloadGeneration = 0;
  int _lastGlobalReloadMs = 0;
  Map<String, Object?> _lastTrackedSettings = const <String, Object?>{};
  bool _handlerBound = false;
  ShellActionEnvelopeHandler? _invokeHandler;

  bool get isStarted => _started;
  bool get isRuntimeAvailable => _runtimeAvailable;
  String? get libraryPath => _libraryPath;
  String? get unavailableReason => _unavailableReason;
  String? get activeShellId => _activeShellId;
  int get reloadGeneration => _reloadGeneration;
  int get lastGlobalReloadMs => _lastGlobalReloadMs;

  Directory? get rootDirectory => _explicitRootDir ?? kitStore.file?.parent;
  ScriptPackStorage get storage => _storage;
  ScriptHostCapabilities get hostCapabilities => _hostCaps;

  bool get hasLauncherSources => _packs.values.any(
    (p) => p.hasLauncher && p.sandbox.isLoaded && p.status != 'error',
  );

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  bool hasShellPack(String id) =>
      _packs[id]?.meta.mode == ScriptPackMode.shell &&
      _packs[id]?.meta.enabled == true;

  /// Starts the script runtime, probes `libdenial_qjs.so`, loads discovered
  /// packs, and starts file watchers. Degrades gracefully if `.so` is missing.
  Future<void> start({Object? owner}) {
    final token = owner ?? _defaultOwner;
    _owners.add(token);
    return _enqueueLifecycle(() async {
      if (_started || _owners.isEmpty) return;
      _started = true;

      final probe = QjsLibraryLocator.locate(
        environment: _environment,
        pluginRootDir: rootDirectory,
      );
      if (!probe.found) {
        _runtimeAvailable = false;
        _libraryPath = null;
        _unavailableReason = probe.diagnostic ?? 'libdenial_qjs.so unavailable';
        _publishRuntimeStatus();
        stderr.writeln('[denial_script] $_unavailableReason');
        _notify();
        return;
      }

      _runtimeAvailable = true;
      _libraryPath = probe.libraryPath;
      _unavailableReason = null;
      _bindHostHooks();
      _publishRuntimeStatus();
      await _reloadAllInternal();
      _watcher.start();
      _notify();
    });
  }

  Future<void> stop({Object? owner}) {
    final token = owner ?? _defaultOwner;
    _owners.remove(token);
    return _enqueueLifecycle(() async {
      if (!_started || _owners.isNotEmpty) return;
      _started = false;
      await _watcher.stop();
      await _hostCaps.disposeAll();
      _registry.removeListener(_onRegistryChanged);
      if (_handlerBound) {
        _actions.unregisterHandler('script.invoke', _invokeHandler);
        _handlerBound = false;
      }
      final ids = _packs.keys.toList(growable: false);
      for (final id in ids) {
        await _disposeManagedPack(id);
      }
      _packs.clear();
      _activeShellId = null;
      _registry.clearAllExtensionSurfaces();
      _notify();
    });
  }

  Future<void> _enqueueLifecycle(Future<void> Function() action) {
    final next = _lifecycleQueue.then((_) => action(), onError: (_) => action());
    _lifecycleQueue = next.catchError((Object _) {});
    return next;
  }

  Future<T> _enqueueOp<T>(Future<T> Function() action) {
    final next = _opQueue.then((_) => action(), onError: (_) => action());
    _opQueue = next.then((_) {}, onError: (_) {});
    return next;
  }

  void _bindHostHooks() {
    if (!_handlerBound) {
      _invokeHandler = _handleInvokeAction;
      _actions.registerHandler('script.invoke', _invokeHandler!);
      _handlerBound = true;
    }
    _registry.addListener(_onRegistryChanged);
  }

  void _publishRuntimeStatus() {
    _bus.publish(
      'script',
      <String, Object?>{
        ..._bus.readTopic('script'),
        '_runtime': <String, Object?>{
          'available': _runtimeAvailable,
          'engine': _runtimeAvailable ? 'quickjs-ng' : 'none',
          'arch': QjsLibraryLocator.currentArchTag(),
          if (_libraryPath != null) 'libraryPath': _libraryPath,
          if (_unavailableReason != null) 'diagnostic': _unavailableReason,
          if (_activeShellId != null) 'activeShellId': _activeShellId,
        },
      },
      notify: true,
    );
  }

  /// Rescans `<root>/extensions/` and `<root>/shells/`, reconciling added,
  /// changed, or removed packs.
  Future<void> reloadAll() => _enqueueOp(_reloadAllInternal);

  Future<void> _reloadAllInternal() async {
    _watcher.cancelAllPending();
    final sw = Stopwatch()..start();
    final root = rootDirectory;
    if (!_runtimeAvailable || root == null || !root.existsSync()) {
      return;
    }

    final discovery = discoverScriptPacks(root);
    for (final err in discovery.errors) {
      _publishPackDiagnostic(err.id, error: err.message);
    }

    final discoveredById = <String, ScriptPackMeta>{
      for (final p in discovery.packs)
        if (p.enabled) p.id: p,
    };

    // Dispose removed or disabled packs.
    for (final existingId in _packs.keys.toList(growable: false)) {
      if (!discoveredById.containsKey(existingId)) {
        await _disposeManagedPack(existingId);
      }
    }

    // Load or reload discovered packs.
    String? requestedActiveShell;
    for (final meta in discoveredById.values) {
      if (meta.mode == ScriptPackMode.shell && meta.active) {
        requestedActiveShell ??= meta.id;
      }
      await _loadOrReloadMeta(meta);
    }

    if (requestedActiveShell != null && _activeShellId != requestedActiveShell) {
      await _activateShellInternal(requestedActiveShell);
    } else if (_activeShellId != null &&
        !discoveredById.containsKey(_activeShellId)) {
      deactivateShell();
    }

    _reloadGeneration++;
    _lastGlobalReloadMs = sw.elapsedMilliseconds;
    if (_started) _watcher.sync();
    _publishRuntimeStatus();
    _notify();
  }

  /// Hot-reloads one pack by [id] if present, or runs a full rescan if new.
  Future<void> reloadPack(String id) => _enqueueOp(() async {
    final cleanId = id.trim();
    if (!_runtimeAvailable || cleanId.isEmpty) return;
    _watcher.cancelPending(cleanId);
    final root = rootDirectory;
    if (root == null) return;
    final discovery = discoverScriptPacks(root);
    final meta = discovery.packs
        .where((p) => p.id == cleanId && p.enabled)
        .firstOrNull;
    if (meta == null) {
      if (_packs.containsKey(cleanId)) {
        await _disposeManagedPack(cleanId);
        _reloadGeneration++;
        if (_started) _watcher.sync();
        _publishRuntimeStatus();
        _notify();
      }
      return;
    }
    final sw = Stopwatch()..start();
    await _loadOrReloadMeta(meta);
    _packs[cleanId]?.lastReloadMs = sw.elapsedMilliseconds;
    _lastGlobalReloadMs = sw.elapsedMilliseconds;
    _reloadGeneration++;
    if (_started) _watcher.sync();
    _publishRuntimeStatus();
    _notify();
  });

  /// Activates a loaded `mode: "shell"` script pack, replacing the desktop
  /// shell via `ShellManifestRegistry.setActiveOverride`.
  Future<bool> activateShell(String id) =>
      _enqueueOp(() => _activateShellInternal(id));

  Future<bool> _activateShellInternal(String id) async {
    final pack = _packs[id];
    if (pack == null || pack.meta.mode != ScriptPackMode.shell) return false;
    _activeShellId = id;
    if (!pack.sandbox.isLoaded) {
      await _loadOrReloadMeta(pack.meta);
    } else {
      await _renderPack(pack);
    }
    final manifest = pack.lastShellManifest;
    if (manifest == null || pack.status == 'error') {
      _fallbackFromBrokenShell(pack);
      return false;
    }
    _registry.setActiveOverride(manifest, persist: false);
    _lastTrackedSettings = _registry.settingsFor(id);
    _publishRuntimeStatus();
    _notify();
    return true;
  }

  /// Deactivates any script shell override and restores the fallback desktop.
  void deactivateShell() {
    final prev = _activeShellId;
    _activeShellId = null;
    if (prev != null && _registry.activeOverrideId == prev) {
      _registry.clearActiveOverride(persist: false);
    }
    _publishRuntimeStatus();
    _notify();
  }

  Future<void> _loadOrReloadMeta(ScriptPackMeta meta) async {
    final sw = Stopwatch()..start();
    final libPath = _libraryPath;
    if (libPath == null) return;

    var managed = _packs[meta.id];
    _hostCaps.disposePack(meta.id);
    final configChanged =
        managed != null &&
        (managed.meta.memoryLimitBytes != meta.memoryLimitBytes ||
            managed.meta.timeoutMs != meta.timeoutMs);

    if (managed == null || configChanged) {
      if (managed != null) {
        _unregisterPackActions(managed);
        await managed.sandbox.dispose();
        managed.busSub?.cancel();
      }
      managed = ManagedScriptPack(
        meta: meta,
        sandbox: ScriptIsolateSandbox(libraryPath: libPath, pack: meta),
      );
      _packs[meta.id] = managed;
    } else {
      managed.meta = meta;
    }

    ScriptModuleBundle bundle;
    try {
      bundle = loadScriptModuleBundle(
        packId: meta.id,
        packDirectory: Directory(meta.directoryPath),
        entryRelativePath: meta.mainFile,
      );
    } on Object catch (err) {
      _handlePackFault(managed, 'Failed loading pack bundle: $err');
      managed.lastReloadMs = sw.elapsedMilliseconds;
      return;
    }

    final initialSettings = _registry.settingsFor(meta.id);
    final initialStorage = _storage.readAll(meta.id);
    final loadRes = managed.sandbox.isRunning
        ? await managed.sandbox.reload(
            bundle: bundle,
            initialSettings: initialSettings,
            initialStorage: initialStorage,
          )
        : await managed.sandbox.load(
            bundle: bundle,
            initialSettings: initialSettings,
            initialStorage: initialStorage,
          );

    if (!loadRes.ok) {
      _handlePackFault(managed, loadRes.error ?? 'Script load failed');
      managed.lastReloadMs = sw.elapsedMilliseconds;
      return;
    }

    managed.status = 'loaded';
    managed.lastError = null;
    managed.memoryUsageBytes = loadRes.memoryUsageBytes;
    managed.settingsSchema = parseScriptSettingsSchema(loadRes.settingsSchema);
    managed.hasLauncher = loadRes.hasLauncher || meta.contributions.launcherSource;
    _syncRegisteredActions(managed, loadRes.registeredActions);
    _applySideEffects(managed, loadRes);
    _syncSubscriptions(managed, loadRes.subscriptions, loadRes.includeSeconds);

    await _renderPack(managed);
    managed.lastReloadMs = sw.elapsedMilliseconds;
  }

  Future<void> _renderPack(ManagedScriptPack managed) async {
    if (managed.rendering) {
      managed.renderAgain = true;
      return;
    }
    managed.rendering = true;
    try {
      do {
        managed.renderAgain = false;
        if (!managed.sandbox.isLoaded) break;
        final snap = _buildBusSnapshotFor(managed);
        final settings = _registry.settingsFor(managed.meta.id);
        final res = await managed.sandbox.render(
          busSnapshot: snap,
          settings: settings,
        );
        if (!res.ok) {
          _handlePackFault(managed, res.error ?? 'Script render failed');
          break;
        }
        managed.memoryUsageBytes = res.memoryUsageBytes;
        final schema = parseScriptSettingsSchema(res.settingsSchema);
        if (schema.isNotEmpty) managed.settingsSchema = schema;
        managed.hasLauncher = res.hasLauncher || managed.meta.contributions.launcherSource;
        _syncRegisteredActions(managed, res.registeredActions);
        _syncSubscriptions(managed, res.subscriptions, res.includeSeconds);
        _applySideEffects(managed, res);
        _commitOutput(managed, res.output);
      } while (managed.renderAgain);
    } finally {
      managed.rendering = false;
    }
  }

  Map<String, Object?> _buildBusSnapshotFor(ManagedScriptPack managed) =>
      buildPackBusSnapshot(_bus, managed);

  void _commitOutput(ManagedScriptPack managed, Object? rawOutput) {
    commitScriptPackOutput(
      managed: managed,
      rawOutput: rawOutput,
      registry: _registry,
      activeShellId: _activeShellId,
      onShellActivated: (id) => _activeShellId = id,
      onFault: _handlePackFault,
      publishDiagnostic: _publishPackDiagnostic,
    );
  }

  void _syncSubscriptions(
    ManagedScriptPack managed,
    List<String> topics,
    bool includeSeconds,
  ) {
    final nextSet = <String>{
      for (final t in topics)
        if (t.trim().isNotEmpty && t.trim() != '*') t.trim(),
    };
    if (nextSet.length == managed.subscribedTopics.length &&
        nextSet.containsAll(managed.subscribedTopics) &&
        includeSeconds == managed.includeSeconds &&
        (nextSet.isEmpty || managed.busSub != null)) {
      return;
    }
    managed.busSub?.cancel();
    managed.busSub = null;
    managed.subscribedTopics = Set<String>.unmodifiable(nextSet);
    managed.includeSeconds = includeSeconds;
    if (nextSet.isEmpty && !includeSeconds) return;

    final topicsToSub = nextSet.isEmpty ? const <String>['time'] : nextSet;
    managed.busSub = _bus.subscribe(
      topicsToSub,
      () => _scheduleRender(managed),
      includeSeconds: includeSeconds,
    );
  }

  void _scheduleRender(ManagedScriptPack managed) {
    if (managed.renderQueued || !managed.sandbox.isLoaded) return;
    managed.renderQueued = true;
    scheduleMicrotask(() {
      managed.renderQueued = false;
      unawaited(_renderPack(managed));
    });
  }

  void _applySideEffects(
    ManagedScriptPack managed,
    ScriptSandboxTurnResult result,
  ) {
    applyScriptTurnSideEffects(
      managed: managed,
      result: result,
      storage: _storage,
      hostCaps: _hostCaps,
      bus: _bus,
      dispatchAction: (pack, env) => unawaited(_dispatchScriptAction(pack, env)),
    );
  }

  void _syncRegisteredActions(
    ManagedScriptPack managed,
    List<String> actionIds,
  ) {
    syncRegisteredScriptActions(
      managed: managed,
      actionIds: actionIds,
      actions: _actions,
      lookupPack: (id) => _packs[id],
      onSideEffects: _applySideEffects,
      onRender: _renderPack,
      onFault: _handlePackFault,
    );
  }

  void _unregisterPackActions(ManagedScriptPack managed) {
    unregisterPackActions(managed, _actions);
  }

  Future<void> _handleHostEvent(
    String packId,
    Map<String, Object?> event,
  ) async {
    final managed = _packs[packId];
    if (managed == null || !managed.sandbox.isLoaded || !_started) return;
    final res = await managed.sandbox.deliverHostEvent(event);
    if (!res.ok) {
      _recordPackDiagnostic(packId, res.error ?? 'Async script callback failed');
      return;
    }
    _applySideEffects(managed, res);
    if (res.stateChanged || res.renderNeeded) {
      _scheduleRender(managed);
    }
  }

  void _recordPackDiagnostic(String packId, String message) {
    final managed = _packs[packId];
    if (managed != null) {
      managed.diagnostics = appendScriptDiagnostic(managed.diagnostics, message);
      _publishPackDiagnostic(
        packId,
        error: managed.lastError,
        diagnostics: managed.diagnostics,
      );
      _notify();
    } else {
      _publishPackDiagnostic(packId, diagnostics: <String>[message]);
    }
  }

  /// Queries all loaded packs registering a `launcherSource`.
  Future<List<ScriptLauncherItem>> searchLauncher(String query) async {
    if (!hasLauncherSources) return const <ScriptLauncherItem>[];
    return queryScriptLauncherPacks(
      packs: _packs.values,
      query: query,
      onSideEffects: _applySideEffects,
      onDiagnostic: _recordPackDiagnostic,
    );
  }

  /// Activates a [ScriptLauncherItem] returned by [searchLauncher].
  Future<bool> activateLauncherItem(ScriptLauncherItem item) async {
    final pack = _packs[item.packId];
    if (pack == null || !pack.sandbox.isLoaded) return false;
    final res = await pack.sandbox.activateLauncher(
      itemId: item.id,
      params: item.actionParams,
    );
    var handled = false;
    if (res.ok) {
      _applySideEffects(pack, res);
      handled = res.handled;
      if (res.stateChanged || res.renderNeeded) {
        await _renderPack(pack);
      }
    }
    if (!handled && item.actionId.isNotEmpty) {
      final env = ShellActionEnvelope(
        id: item.actionId,
        params: item.actionParams,
      );
      await _dispatchScriptAction(pack, env);
      handled = true;
    }
    return handled;
  }

  Future<void> _dispatchScriptAction(
    ManagedScriptPack managed,
    ShellActionEnvelope envelope,
  ) async {
    final res = await _actions.dispatch(
      envelope,
      caller: ShellActionCaller.script,
      grantedPermissions: managed.meta.permissions,
    );
    if (res.status == ShellActionStatus.denied) {
      final next = <String>[...managed.diagnostics, res.message];
      managed.diagnostics = List<String>.unmodifiable(
        next.length > 20 ? next.sublist(next.length - 20) : next,
      );
      _publishPackDiagnostic(
        managed.meta.id,
        error: managed.lastError,
        diagnostics: managed.diagnostics,
      );
      _notify();
    }
  }

  Future<ShellActionResult> _handleInvokeAction(
    ShellActionEnvelope envelope,
  ) async {
    final scriptId = envelope.stringParam('scriptId') ?? '';
    final handlerId = envelope.stringParam('handlerId') ?? '';
    if (scriptId.isEmpty || handlerId.isEmpty) {
      return ShellActionResult.error('missing scriptId or handlerId');
    }
    final managed = _packs[scriptId];
    if (managed == null || !managed.sandbox.isLoaded) {
      return ShellActionResult.error('script pack not loaded: $scriptId');
    }
    final res = await managed.sandbox.invokeHandler(
      handlerId: handlerId,
      params: envelope.params,
    );
    if (!res.ok) {
      _handlePackFault(managed, res.error ?? 'Handler execution failed');
      return ShellActionResult.error(res.error ?? 'Handler execution failed');
    }
    _applySideEffects(managed, res);
    if (res.stateChanged) {
      await _renderPack(managed);
    }
    return ShellActionResult.okResult;
  }

  void _handlePackFault(ManagedScriptPack managed, String message) {
    _hostCaps.disposePack(managed.meta.id);
    _unregisterPackActions(managed);
    managed.status = 'error';
    managed.lastError = message;
    managed.busSub?.cancel();
    managed.busSub = null;
    _publishPackDiagnostic(
      managed.meta.id,
      error: message,
      diagnostics: managed.diagnostics,
    );
    if (managed.meta.mode == ScriptPackMode.widget) {
      _registry.removeExtensionSurfaces(managed.meta.id);
      managed.lastExtensionSurfaces = const <ShellSurfaceSpec>[];
    } else if (managed.meta.mode == ScriptPackMode.shell) {
      _fallbackFromBrokenShell(managed);
    }
    stderr.writeln('[denial_script:${managed.meta.id}] $message');
    _notify();
  }

  void _fallbackFromBrokenShell(ManagedScriptPack managed) {
    if (_activeShellId == managed.meta.id ||
        _registry.activeOverrideId == managed.meta.id) {
      _activeShellId = null;
      _registry.clearOverride(managed.meta.id, persist: false);
      final fallbackId = managed.meta.fallbackManifestId.isNotEmpty
          ? managed.meta.fallbackManifestId
          : _defaultFallbackManifestId;
      final fallback =
          _registry.resolve(fallbackId) ??
          _registry.resolve(_defaultFallbackManifestId);
      if (fallback != null) {
        _publishRuntimeStatus();
      }
    }
  }

  void _publishPackDiagnostic(
    String packId, {
    String? error,
    List<String> diagnostics = const <String>[],
    bool clearError = false,
  }) {
    if (clearError) {
      _bus.publishScript(packId, '_error', null);
    } else if (error != null && error.isNotEmpty) {
      _bus.publishScript(packId, '_error', error);
    }
    if (diagnostics.isNotEmpty) {
      _bus.publishScript(packId, '_diagnostics', diagnostics);
    }
  }

  Future<void> _disposeManagedPack(String id) async {
    final managed = _packs.remove(id);
    if (managed == null) return;
    _hostCaps.disposePack(id);
    _unregisterPackActions(managed);
    managed.busSub?.cancel();
    managed.busSub = null;
    await managed.sandbox.dispose();
    _registry.removeExtensionSurfaces(id);
    if (_activeShellId == id) {
      _activeShellId = null;
      _registry.clearOverride(id, persist: false);
    } else {
      _registry.clearOverride(id, persist: false);
    }
    _bus.clearScriptPlugin(id);
  }

  void _onRegistryChanged() {
    final targetId = _activeShellId ?? _registry.activeOverrideId ?? 'mac';
    final nextSettings = _registry.settingsFor(targetId);
    if (_mapsShallowEqual(nextSettings, _lastTrackedSettings)) return;
    _lastTrackedSettings = nextSettings;
    for (final pack in _packs.values) {
      if (pack.meta.mode == ScriptPackMode.widget ||
          (pack.meta.mode == ScriptPackMode.shell &&
              pack.meta.id == _activeShellId)) {
        _scheduleRender(pack);
      }
    }
  }

  static bool _mapsShallowEqual(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || b[e.key] != e.value) return false;
    }
    return true;
  }

  Map<String, Object?> statusSummary() => buildScriptStatusSummary(
    runtimeAvailable: _runtimeAvailable,
    packCount: _packs.length,
    activeShellId: _activeShellId,
    reloadGeneration: _reloadGeneration,
    lastGlobalReloadMs: _lastGlobalReloadMs,
    unavailableReason: _unavailableReason,
  );

  Map<String, Object?> statusSnapshot() => buildScriptStatusSnapshot(
    runtimeAvailable: _runtimeAvailable,
    libraryPath: _libraryPath,
    rootDirectoryPath: rootDirectory?.path,
    activeShellId: _activeShellId,
    reloadGeneration: _reloadGeneration,
    lastGlobalReloadMs: _lastGlobalReloadMs,
    unavailableReason: _unavailableReason,
    packs: _packs.values,
    hostCapabilities: _hostCaps,
  );
}
