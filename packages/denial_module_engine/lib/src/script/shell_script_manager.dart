/// Host coordinator for QuickJS-ng script packs (`shells/<id>/` and
/// `extensions/<id>/`), managing Isolate sandboxes, Zero-Idle `ShellDataBus`
/// subscriptions, permission-gated `ShellActionEnvelope` dispatch, file-watch
/// hot reload, and automatic `mac` fallback on faults.
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

import '../../desktop_pack_loader.dart';
import '../../kit_options.dart';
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
import 'script_permissions_store.dart';
import 'script_preset_cloner.dart';
import 'script_storage.dart';
import 'script_try_on_controller.dart';

part 'shell_script_manager_ops.dart';

/// Manages lifecycle, hot reload, bus bindings, and fault isolation for
/// external QuickJS-ng script packs.
class ShellScriptManager {
  ShellScriptManager({
    Directory? rootDirectory,
    ShellDataBus? bus,
    ShellActionDispatcher? actions,
    KitActionRegistry? actionRegistry,
    ShellManifestRegistry? registry,
    Map<String, String>? environment,
    Duration hotReloadDebounce = const Duration(milliseconds: 25),
    String defaultFallbackManifestId = 'mac',
  }) : _explicitRootDir = rootDirectory,
       _bus = bus ?? shellDataBus,
       _actions = actions ?? shellActions,
       _actionRegistry = actionRegistry ?? kitActions,
       _registry = registry ?? shellManifestRegistry,
       _environment = environment,
       _hotReloadDebounce = hotReloadDebounce,
       _defaultFallbackManifestId = defaultFallbackManifestId;

  final Directory? _explicitRootDir;
  final ShellDataBus _bus;
  final ShellActionDispatcher _actions;
  final KitActionRegistry _actionRegistry;
  final ShellManifestRegistry _registry;
  final Map<String, String>? _environment;
  final Duration _hotReloadDebounce;
  final String _defaultFallbackManifestId;

  final Map<String, ManagedScriptPack> _packs = <String, ManagedScriptPack>{};
  late final ScriptPermissionsStore permissionsStore = ScriptPermissionsStore(
    rootDirectory: () => rootDirectory,
  );
  late final ScriptPackStorage _storage = ScriptPackStorage(
    rootDirectory: () => rootDirectory,
  );
  late final ScriptHostCapabilities _hostCaps = ScriptHostCapabilities(
    rootDirectory: () => rootDirectory ?? Directory.systemTemp,
    permissionsForPack: effectivePermissionsForPack,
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
  bool _handlerBound = false;
  ShellActionEnvelopeHandler? _invokeHandler;
  final ScriptTryOnController tryOn = ScriptTryOnController();

  bool get isStarted => _started;
  bool get isRuntimeAvailable => _runtimeAvailable;
  String? get libraryPath => _libraryPath;
  String? get unavailableReason => _unavailableReason;
  String? get activeShellId => _activeShellId;
  int get reloadGeneration => _reloadGeneration;
  int get lastGlobalReloadMs => _lastGlobalReloadMs;

  Directory? get rootDirectory => _explicitRootDir ?? kitStore.file?.parent;
  KitActionRegistry get actionRegistry => _actionRegistry;
  ScriptPackStorage get storage => _storage;
  ScriptHostCapabilities get hostCapabilities => _hostCaps;

  /// Returns all packs currently on disk (both enabled and disabled).
  List<ScriptPackMeta> discoveredPacks() {
    final root = rootDirectory;
    if (root == null || !root.existsSync()) return const <ScriptPackMeta>[];
    return discoverScriptPacks(root).packs;
  }

  /// Returns the parsed `settings.define(schema)` entries for [packId].
  List<KitPartOption> settingsSchemaForPack(String packId) =>
      _packs[packId]?.settingsSchema ?? const <KitPartOption>[];

  /// Enables or disables a script pack on disk and reloads immediately.
  Future<bool> setPackEnabled(String packId, bool enabled) async {
    final root = rootDirectory;
    if (root == null) return false;
    final ok = setScriptPackEnabled(
      rootDirectory: root,
      packId: packId,
      enabled: enabled,
    );
    if (ok) await reloadAll();
    return ok;
  }

  /// Activates a `mode: "shell"` pack inside a non-destructive Try-On window.
  Future<bool> activateShellWithTryOn(
    String id, {
    String previousPresetId = 'mac',
    Duration? duration,
  }) => activatePackWithTryOn(
    id: id,
    prevShell: _activeShellId,
    packMeta: _packs[id]?.meta,
    activateShell: activateShell,
    hasShellPack: hasShellPack,
    deactivateShell: deactivateShell,
    persistActiveShell: persistActiveShell,
    tryOn: tryOn,
    previousPresetId: previousPresetId,
    duration: duration,
  );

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
      tryOn.dispose();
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
      _publishRuntimeStatus();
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

  void _publishRuntimeStatus() => publishScriptRuntimeStatus(
    _bus,
    runtimeAvailable: _runtimeAvailable,
    libraryPath: _libraryPath,
    unavailableReason: _unavailableReason,
    activeShellId: _activeShellId,
    packs: _packs.values,
    permissionsStore: permissionsStore,
  );

  /// Rescans `<root>/extensions/` and `<root>/shells/`, reconciling added,
  /// changed, or removed packs.
  Future<void> reloadAll() => _enqueueOp(_reloadAllInternal);

  Future<void> _reloadAllInternal() async {
    _watcher.cancelAllPending();
    final sw = Stopwatch()..start();
    final root = rootDirectory;
    if (root != null && root.existsSync()) {
      desktopPackRuntime.onRegisterManifest ??= (m) =>
          _registry.setOverride(m, persist: false);
      final packScan = desktopPackRuntime.scanAndRegister(
        root,
        restoreActive: true,
      );
      for (final diag in packScan.diagnostics) {
        _publishPackDiagnostic(diag.packId, error: diag.toString());
      }
    }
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

    // Determine which shell pack (if any) should be active before spawning
    // Isolates so inactive `mode: "shell"` packs stay in zero-Isolate standby.
    String? requestedActiveShell;
    for (final meta in discoveredById.values) {
      if (meta.mode == ScriptPackMode.shell && meta.active) {
        requestedActiveShell ??= meta.id;
      }
    }
    if (requestedActiveShell == null &&
        desktopPackRuntime.activePackId != null &&
        discoveredById[desktopPackRuntime.activePackId]?.mode ==
            ScriptPackMode.shell) {
      requestedActiveShell = desktopPackRuntime.activePackId;
    }
    if (requestedActiveShell == null &&
        _registry.activeOverrideId != null &&
        discoveredById[_registry.activeOverrideId]?.mode ==
            ScriptPackMode.shell) {
      requestedActiveShell = _registry.activeOverrideId;
    }
    if (requestedActiveShell == null &&
        _activeShellId != null &&
        discoveredById[_activeShellId]?.mode == ScriptPackMode.shell) {
      requestedActiveShell = _activeShellId;
    }

    // Load active/non-shell packs; register inactive shell packs lazily.
    for (final meta in discoveredById.values) {
      if (meta.mode == ScriptPackMode.shell && meta.id != requestedActiveShell) {
        await _registerStandbyShellPack(meta);
        continue;
      }
      await _loadOrReloadMeta(meta);
    }

    if (requestedActiveShell != null && _activeShellId != requestedActiveShell) {
      await _activateShellInternal(requestedActiveShell, persist: false);
    } else if (_activeShellId != null &&
        !discoveredById.containsKey(_activeShellId)) {
      deactivateShell(persist: false);
    }

    _reloadGeneration++;
    _lastGlobalReloadMs = sw.elapsedMilliseconds;
    if (_started) _watcher.sync();
    _publishRuntimeStatus();
    _notify();
  }

  /// Registers metadata for an inactive `mode: "shell"` pack without spawning
  /// a QuickJS Isolate, reclaiming any previously running Isolate if it became
  /// inactive.
  Future<void> _registerStandbyShellPack(ScriptPackMeta meta) async {
    final libPath = _libraryPath;
    if (libPath == null) return;
    final existing = _packs[meta.id];
    if (existing != null) {
      if (existing.sandbox.isRunning || existing.sandbox.isLoaded) {
        _hostCaps.disposePack(meta.id);
        _unregisterPackActions(existing);
        unregisterPackContributions(
          existing.meta,
          actionRegistry: _actionRegistry,
          actions: _actions,
          managed: existing,
        );
        existing.busSub?.cancel();
        existing.busSub = null;
        await existing.sandbox.dispose();
        existing.sandbox = ScriptIsolateSandbox(libraryPath: libPath, pack: meta);
      }
      existing.meta = meta;
      existing.status = 'standby';
      return;
    }
    final managed = ManagedScriptPack(
      meta: meta,
      sandbox: ScriptIsolateSandbox(libraryPath: libPath, pack: meta),
    )..status = 'standby';
    _packs[meta.id] = managed;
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
    final existing = _packs[cleanId];
    if (meta.mode == ScriptPackMode.shell &&
        cleanId != _activeShellId &&
        !meta.active &&
        existing?.sandbox.isLoaded != true) {
      await _registerStandbyShellPack(meta);
      _reloadGeneration++;
      if (_started) _watcher.sync();
      _publishRuntimeStatus();
      _notify();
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
  Future<bool> activateShell(String id, {bool persist = false}) =>
      _enqueueOp(() => _activateShellInternal(id, persist: persist));

  Future<bool> _activateShellInternal(String id, {required bool persist}) async {
    final pack = _packs[id];
    if (pack == null || pack.meta.mode != ScriptPackMode.shell) return false;
    final prevShellId = _activeShellId;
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
    if (prevShellId != null && prevShellId != id) {
      final prevPack = _packs[prevShellId];
      if (prevPack != null && prevPack.meta.mode == ScriptPackMode.shell) {
        await _registerStandbyShellPack(prevPack.meta);
      }
    }
    _registry.setActiveOverride(manifest, persist: persist);
    if (persist) _persistShellSelection(id);
    pack.lastSettings = _registry.settingsFor(id);
    _publishRuntimeStatus();
    _notify();
    return true;
  }

  /// Persists the currently active script shell [id] to disk so it survives
  /// restarts (invoked by Try-On `confirmKeep`).
  void persistActiveShell(String id) {
    final pack = _packs[id];
    final manifest = pack?.lastShellManifest;
    if (pack == null || manifest == null) return;
    _activeShellId = id;
    pack.status = 'active';
    _registry.setActiveOverride(manifest, persist: true);
    _persistShellSelection(id);
    _publishRuntimeStatus();
    _notify();
  }

  void _persistShellSelection(String? activeId) {
    final root = rootDirectory;
    if (root == null) return;
    setActiveScriptShellPack(rootDirectory: root, activePackId: activeId);
  }

  /// Deactivates any script shell override and restores the fallback desktop.
  void deactivateShell({bool persist = true}) {
    final prev = _activeShellId;
    _activeShellId = null;
    if (prev != null) {
      final pack = _packs[prev];
      if (pack != null && pack.status == 'active') pack.status = 'standby';
      if (_registry.activeOverrideId == prev) {
        _registry.clearActiveOverride(persist: persist);
      }
      if (pack != null &&
          pack.meta.mode == ScriptPackMode.shell &&
          (pack.sandbox.isRunning || pack.sandbox.isLoaded)) {
        final meta = pack.meta;
        unawaited(
          _enqueueOp(() async {
            if (_activeShellId == prev) return;
            if (_packs[prev] == null) return;
            await _registerStandbyShellPack(meta);
            _publishRuntimeStatus();
            _notify();
          }),
        );
      }
    } else if (persist) {
      _registry.clearActiveOverride(persist: true);
    }
    if (persist) _persistShellSelection(null);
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
        unregisterPackContributions(
          managed.meta,
          actionRegistry: _actionRegistry,
          actions: _actions,
          managed: managed,
        );
        await managed.sandbox.dispose();
        managed.busSub?.cancel();
      }
      managed = ManagedScriptPack(
        meta: meta,
        sandbox: ScriptIsolateSandbox(libraryPath: libPath, pack: meta),
      );
      _packs[meta.id] = managed;
    } else {
      unregisterPackContributions(
        managed.meta,
        actionRegistry: _actionRegistry,
        actions: _actions,
        managed: managed,
      );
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
    final restoredState =
        managed.sandbox.isRunning && managed.sandbox.isLoaded
        ? await managed.sandbox.captureStateBeforeReload()
        : const <String, Object?>{};
    registerPackContributions(
      meta,
      actionRegistry: _actionRegistry,
      actions: _actions,
      managed: managed,
    );
    final loadRes = managed.sandbox.isRunning
        ? await managed.sandbox.reload(
            bundle: bundle,
            initialSettings: initialSettings,
            initialStorage: initialStorage,
            restoredState: restoredState,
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
    managed.settingsBlueprint = loadRes.settingsBlueprint;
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
        final outCtx = resolvePackOutputContext(_bus);
        final settings = _registry.settingsFor(managed.meta.id);
        final res = await managed.sandbox.render(
          busSnapshot: snap,
          settings: settings,
          output: outCtx.output,
          outputs: outCtx.outputs,
        );
        if (!res.ok) {
          _handlePackFault(managed, res.error ?? 'Script render failed');
          break;
        }
        managed.memoryUsageBytes = res.memoryUsageBytes;
        final schema = parseScriptSettingsSchema(res.settingsSchema);
        if (schema.isNotEmpty) managed.settingsSchema = schema;
        if (res.settingsBlueprint != null) {
          managed.settingsBlueprint = res.settingsBlueprint;
        }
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
      grantedPermissions: effectivePermissionsForPack(managed.meta.id),
      registry: _registry,
      activeShellId: _activeShellId,
      onShellActivated: (id) => _activeShellId = id,
      onFault: _handlePackFault,
      publishDiagnostic: _publishPackDiagnostic,
    );
  }

  /// Queries all loaded packs registering a `launcherSource`.
  Future<List<ScriptLauncherItem>> queryLauncherSources(String query) async {
    if (!hasLauncherSources) return const <ScriptLauncherItem>[];
    return queryScriptLauncherPacks(
      packs: _packs.values,
      query: query,
      onSideEffects: _applySideEffects,
      onDiagnostic: _recordPackDiagnostic,
    );
  }

  /// Backwards-compatible alias for [queryLauncherSources].
  Future<List<ScriptLauncherItem>> searchLauncher(String query) =>
      queryLauncherSources(query);

  /// Activates a [ScriptLauncherItem] returned by [searchLauncher].
  Future<bool> activateLauncherItem(ScriptLauncherItem item) =>
      activateScriptLauncherItem(
        pack: _packs[item.packId],
        item: item,
        onSideEffects: _applySideEffects,
        onRender: _renderPack,
        onDispatchAction: (pack, env, promiseId) =>
            _dispatchScriptAction(pack, env, actionPromiseId: promiseId),
      );

  Set<String> _declaredPermissionsForPack(String packId) {
    final loaded = _packs[packId]?.meta.permissions;
    if (loaded != null) return loaded;
    for (final p in discoveredPacks()) {
      if (p.id == packId) return p.permissions;
    }
    return const <String>{};
  }

  /// Effective runtime permissions after applying user revoke/grant toggles.
  Set<String> effectivePermissionsForPack(String packId) =>
      permissionsStore.effectivePermissions(
        packId,
        _declaredPermissionsForPack(packId),
      );

  /// Whether [permission] is currently enabled for [packId].
  bool isPermissionGranted(String packId, String permission) =>
      permissionsStore.isGranted(
        packId,
        permission,
        declaredPermissions: _declaredPermissionsForPack(packId),
      );

  /// Declared sensitive permissions for [packId] that are not currently approved.
  Set<String> unapprovedSensitivePermissionsForPack(String packId) =>
      permissionsStore.unapprovedSensitivePermissions(
        packId,
        _declaredPermissionsForPack(packId),
      );

  /// Declared sensitive permissions for [packId] that have never been reviewed.
  Set<String> unreviewedSensitivePermissionsForPack(String packId) =>
      permissionsStore.unreviewedSensitivePermissions(
        packId,
        _declaredPermissionsForPack(packId),
      );

  /// Approves all [permissions] for [packId], re-sanitizes live output, and
  /// schedules a re-render.
  void approvePermissionsForPack(String packId, Iterable<String> permissions) {
    permissionsStore.approvePermissions(packId, permissions);
    _refreshAfterPermissionChange(packId);
  }

  /// Denies all [permissions] for [packId], immediately revokes matching active
  /// host capabilities, re-sanitizes live output, and schedules a re-render.
  void denyPermissionsForPack(String packId, Iterable<String> permissions) {
    final denied = permissions.toList(growable: false);
    permissionsStore.denyPermissions(packId, denied);
    for (final perm in denied) {
      _hostCaps.revokePermission(packId, perm);
    }
    _refreshAfterPermissionChange(packId);
  }

  /// Grants or revokes [permission] at runtime, immediately killing dependent
  /// active handles, re-sanitizing live UI output, and forcing a re-render.
  void setPermissionGranted(String packId, String permission, bool granted) {
    permissionsStore.setGranted(packId, permission, granted);
    if (!granted) _hostCaps.revokePermission(packId, permission);
    _refreshAfterPermissionChange(packId);
  }

  void _refreshAfterPermissionChange(String packId) {
    final pack = _packs[packId];
    if (pack != null) {
      resanitizePackLiveOutput(
        managed: pack,
        grantedPermissions: effectivePermissionsForPack(packId),
        registry: _registry,
        activeShellId: _activeShellId,
        onShellActivated: (id) => _activeShellId = id,
        onFault: _handlePackFault,
        publishDiagnostic: _publishPackDiagnostic,
      );
      if (pack.sandbox.isLoaded) _scheduleRender(pack);
    }
    _publishRuntimeStatus();
    _notify();
  }

  List<String> packLogs(String packId) =>
      _packs[packId]?.logs ?? const <String>[];

  void clearPackLogs(String packId) {
    final pack = _packs[packId];
    if (pack == null || pack.logs.isEmpty) return;
    pack.logs = const <String>[];
    _publishRuntimeStatus();
    _notify();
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
    permissionsStore: permissionsStore,
  );
}
