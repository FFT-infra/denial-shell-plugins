part of 'shell_script_manager.dart';

extension _ShellScriptManagerOps on ShellScriptManager {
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
      dispatchAction: (pack, env, promiseId) =>
          unawaited(_dispatchScriptAction(pack, env, actionPromiseId: promiseId)),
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
      onDiagnostic: _recordPackDiagnostic,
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

  Future<void> _dispatchScriptAction(
    ManagedScriptPack managed,
    ShellActionEnvelope envelope, {
    String? actionPromiseId,
  }) => dispatchPackAction(
    managed: managed,
    envelope: envelope,
    actions: _actions,
    grantedPermissions: effectivePermissionsForPack(managed.meta.id),
    onDiagnostic: _recordPackDiagnostic,
    onHostEvent: _handleHostEvent,
    actionPromiseId: actionPromiseId,
  );

  Future<ShellActionResult> _handleInvokeAction(
    ShellActionEnvelope envelope,
  ) => invokePackHandlerAction(
    envelope: envelope,
    lookupPack: (id) => _packs[id],
    onFault: _handlePackFault,
    onSideEffects: _applySideEffects,
    onRender: _renderPack,
  );

  void _handlePackFault(ManagedScriptPack managed, String message) {
    _hostCaps.disposePack(managed.meta.id);
    _unregisterPackActions(managed);
    unregisterPackContributions(
      managed.meta,
      actionRegistry: _actionRegistry,
      actions: _actions,
      managed: managed,
    );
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
    _publishRuntimeStatus();
    stderr.writeln('[denial_script:${managed.meta.id}] $message');
    _notify();
  }

  void _fallbackFromBrokenShell(ManagedScriptPack managed) {
    if (fallbackBrokenScriptShell(
      managed: managed,
      activeShellId: _activeShellId,
      registry: _registry,
      defaultFallbackManifestId: _defaultFallbackManifestId,
      onClearActive: () => _activeShellId = null,
    )) {
      _publishRuntimeStatus();
    }
  }

  void _publishPackDiagnostic(
    String packId, {
    String? error,
    List<String> diagnostics = const <String>[],
    bool clearError = false,
  }) => publishScriptPackDiagnostic(
    _bus,
    packId,
    error: error,
    diagnostics: diagnostics,
    clearError: clearError,
  );

  Future<void> _disposeManagedPack(String id) async {
    final managed = _packs.remove(id);
    if (managed == null) return;
    _hostCaps.disposePack(id);
    _unregisterPackActions(managed);
    unregisterPackContributions(
      managed.meta,
      actionRegistry: _actionRegistry,
      actions: _actions,
      managed: managed,
    );
    managed.busSub?.cancel();
    managed.busSub = null;
    await managed.sandbox.unloadLifecycle();
    await managed.sandbox.dispose();
    _registry.removeExtensionSurfaces(id);
    if (_activeShellId == id) _activeShellId = null;
    _registry.clearOverride(id, persist: false);
    _bus.clearScriptPlugin(id);
  }

  void _onRegistryChanged() {
    for (final pack in findPacksWithChangedSettings(
      packs: _packs.values,
      registry: _registry,
      activeShellId: _activeShellId,
    )) {
      _scheduleRender(pack);
    }
  }
}
