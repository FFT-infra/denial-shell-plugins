part of 'script_pack_bridge.dart';

/// Activates a [ScriptLauncherItem] returned by [searchLauncher].
Future<bool> activateScriptLauncherItem({
  required ManagedScriptPack? pack,
  required ScriptLauncherItem item,
  required void Function(ManagedScriptPack pack, ScriptSandboxTurnResult res)
  onSideEffects,
  required Future<void> Function(ManagedScriptPack pack) onRender,
  required Future<void> Function(
    ManagedScriptPack pack,
    ShellActionEnvelope env,
    String? actionPromiseId,
  )
  onDispatchAction,
}) async {
  if (pack == null || !pack.sandbox.isLoaded) return false;
  final res = await pack.sandbox.activateLauncher(
    itemId: item.id,
    params: item.actionParams,
  );
  var handled = false;
  if (res.ok) {
    onSideEffects(pack, res);
    handled = res.handled;
    if (res.stateChanged || res.renderNeeded) {
      await onRender(pack);
    }
  }
  if (!handled && item.actionId.isNotEmpty) {
    final env = ShellActionEnvelope(
      id: item.actionId,
      params: item.actionParams,
    );
    await onDispatchAction(pack, env, null);
    handled = true;
  }
  return handled;
}

/// Appends [message] onto a capped 20-entry diagnostic list.
List<String> appendScriptDiagnostic(List<String> existing, String message) {
  final next = <String>[...existing, message];
  return List<String>.unmodifiable(
    next.length > 20 ? next.sublist(next.length - 20) : next,
  );
}

/// Appends new `console.*` entries onto a 100-entry per-pack ring buffer.
List<String> appendScriptConsoleLogs(
  List<String> existing,
  List<String> incoming,
) {
  if (incoming.isEmpty) return existing;
  final next = <String>[...existing, ...incoming];
  return List<String>.unmodifiable(
    next.length > 100 ? next.sublist(next.length - 100) : next,
  );
}

/// Builds concise runtime status summary map for IPC/bus diagnostics.
Map<String, Object?> buildScriptStatusSummary({
  required bool runtimeAvailable,
  required int packCount,
  required String? activeShellId,
  required int reloadGeneration,
  required int lastGlobalReloadMs,
  required String? unavailableReason,
}) => <String, Object?>{
  'available': runtimeAvailable,
  'engine': runtimeAvailable ? 'quickjs-ng' : 'none',
  'arch': QjsLibraryLocator.currentArchTag(),
  'packCount': packCount,
  'activeShellId': activeShellId,
  'reloadGeneration': reloadGeneration,
  'lastReloadMs': lastGlobalReloadMs,
  if (unavailableReason != null) 'diagnostic': unavailableReason,
};

({
  List<String> granted,
  List<String> unapprovedSensitive,
  List<String> unreviewedSensitive,
})
_packPermissionsSummary(
  ScriptPackMeta meta,
  ScriptPermissionsStore? permissionsStore,
) {
  final declared = meta.permissions;
  final granted =
      (permissionsStore == null
              ? declared.where(
                  (perm) => !ScriptPermissionsStore.isSensitivePermission(perm),
                )
              : permissionsStore.effectivePermissions(meta.id, declared))
          .toList()
        ..sort();
  final unapproved =
      (permissionsStore == null
              ? declared.where(ScriptPermissionsStore.isSensitivePermission)
              : permissionsStore.unapprovedSensitivePermissions(
                  meta.id,
                  declared,
                ))
          .toList()
        ..sort();
  final unreviewed =
      (permissionsStore == null
              ? declared.where(ScriptPermissionsStore.isSensitivePermission)
              : permissionsStore.unreviewedSensitivePermissions(
                  meta.id,
                  declared,
                ))
          .toList()
        ..sort();
  return (
    granted: granted,
    unapprovedSensitive: unapproved,
    unreviewedSensitive: unreviewed,
  );
}

/// Normalizes a pack-contributed action identifier into `script.<packId>.*`
/// when possible (supporting bare verbs and `panel.<slot>` shorthands).
String? normalizePackContributedActionId(ScriptPackMeta meta, String rawId) {
  final trimmed = rawId.trim();
  if (trimmed.isEmpty) return null;
  final expectedPrefix = 'script.${meta.id}.';
  if (trimmed.startsWith(expectedPrefix)) {
    return trimmed.length > expectedPrefix.length ? trimmed : null;
  }
  if (!trimmed.contains('.')) {
    return '$expectedPrefix$trimmed';
  }
  if (trimmed.startsWith('panel.')) {
    final slot = trimmed.substring('panel.'.length).trim();
    if (slot.isNotEmpty && meta.contributions.panelSlots.contains(slot)) {
      return '${expectedPrefix}panel.$slot';
    }
  }
  return null;
}

/// Collects active contributed shortcuts (`[{ packId, actionId, title, shortcut }]`)
/// across all healthy enabled [packs].
List<Map<String, Object?>> collectActiveScriptShortcuts(
  Iterable<ManagedScriptPack> packs,
) {
  final out = <Map<String, Object?>>[];
  final sorted = packs.toList()
    ..sort((a, b) => a.meta.id.compareTo(b.meta.id));
  for (final pack in sorted) {
    if (!pack.meta.enabled || pack.status == 'error') continue;
    final mergedById = <String, ({String title, String shortcut})>{};
    for (final slot in pack.meta.contributions.panelSlots) {
      final cleanSlot = slot.trim();
      if (cleanSlot.isEmpty) continue;
      mergedById['script.${pack.meta.id}.panel.$cleanSlot'] = (
        title: '${pack.meta.name} ($cleanSlot)',
        shortcut: '',
      );
    }
    for (final act in pack.meta.contributions.actions) {
      final fullId = normalizePackContributedActionId(pack.meta, act.id);
      if (fullId == null) continue;
      final prev = mergedById[fullId];
      final title = act.title.isNotEmpty
          ? act.title
          : (prev != null && prev.title.isNotEmpty ? prev.title : fullId);
      final shortcut = act.shortcut.isNotEmpty
          ? act.shortcut
          : (prev?.shortcut ?? '');
      mergedById[fullId] = (title: title, shortcut: shortcut);
    }
    for (final entry in mergedById.entries) {
      if (entry.value.shortcut.isEmpty) continue;
      out.add(
        Map<String, Object?>.unmodifiable(<String, Object?>{
          'packId': pack.meta.id,
          'actionId': entry.key,
          'title': entry.value.title,
          'shortcut': entry.value.shortcut,
        }),
      );
    }
  }
  return List<Map<String, Object?>>.unmodifiable(out);
}

/// Builds detailed status snapshot across all loaded script packs.
Map<String, Object?> buildScriptStatusSnapshot({
  required bool runtimeAvailable,
  required String? libraryPath,
  required String? rootDirectoryPath,
  required String? activeShellId,
  required int reloadGeneration,
  required int lastGlobalReloadMs,
  required String? unavailableReason,
  required Iterable<ManagedScriptPack> packs,
  required ScriptHostCapabilities hostCapabilities,
  ScriptPermissionsStore? permissionsStore,
}) => <String, Object?>{
  ...buildScriptStatusSummary(
    runtimeAvailable: runtimeAvailable,
    packCount: packs.length,
    activeShellId: activeShellId,
    reloadGeneration: reloadGeneration,
    lastGlobalReloadMs: lastGlobalReloadMs,
    unavailableReason: unavailableReason,
  ),
  if (libraryPath != null) 'libraryPath': libraryPath,
  'rootDirectory': rootDirectoryPath,
  'packs': <Map<String, Object?>>[
    for (final p in packs)
      () {
        final perms = _packPermissionsSummary(p.meta, permissionsStore);
        return <String, Object?>{
          'id': p.meta.id,
          'name': p.meta.name,
          'mode': p.meta.mode.name,
          'status': p.status,
          'active': p.meta.id == activeShellId,
          'surfaces': p.meta.mode == ScriptPackMode.shell
              ? (p.lastShellManifest?.surfaces.length ?? 0)
              : p.lastExtensionSurfaces.length,
          'subscriptions': p.subscribedTopics.toList()..sort(),
          'actions': p.registeredActionHandlers.keys.toList()..sort(),
          'launcherSource': p.hasLauncher,
          'activeTimers': hostCapabilities.activeTimerCount(p.meta.id),
          'activeProcs': hostCapabilities.activeProcCount(p.meta.id),
          'activeWatches': hostCapabilities.activeWatchCount(p.meta.id),
          'memoryUsageBytes': p.memoryUsageBytes,
          'lastReloadMs': p.lastReloadMs,
          'grantedPermissions': perms.granted,
          'unapprovedSensitivePermissions': perms.unapprovedSensitive,
          'unreviewedSensitivePermissions': perms.unreviewedSensitive,
          if (p.lastError != null) 'error': p.lastError,
          if (p.diagnostics.isNotEmpty) 'diagnostics': p.diagnostics,
          if (p.logs.isNotEmpty) 'logs': p.logs,
        };
      }(),
  ],
};

/// Dispatches an outbound script action and resolves optional JS Promise.
Future<void> dispatchPackAction({
  required ManagedScriptPack managed,
  required ShellActionEnvelope envelope,
  required ShellActionDispatcher actions,
  required Set<String> grantedPermissions,
  required void Function(String packId, String message) onDiagnostic,
  required Future<void> Function(String packId, Map<String, Object?> event)
  onHostEvent,
  String? actionPromiseId,
}) async {
  final res = await actions.dispatch(
    envelope,
    caller: ShellActionCaller.script,
    grantedPermissions: grantedPermissions,
    callerPackId: managed.meta.id,
  );
  if (res.status == ShellActionStatus.denied) {
    onDiagnostic(managed.meta.id, res.message);
  }
  final pid = actionPromiseId?.trim() ?? '';
  if (pid.isNotEmpty && managed.sandbox.isLoaded) {
    await onHostEvent(managed.meta.id, <String, Object?>{
      'kind': 'promise',
      'promiseId': pid,
      'ok': true,
      'value': <String, Object?>{
        'ok': res.isOk,
        'status': res.status.name,
        if (!res.isOk) 'error': res.message,
        if (res.data != null && res.data!.isNotEmpty) 'data': res.data,
      },
    });
  }
}

/// Invokes a JS closure handler registered during the last render pass.
Future<ShellActionResult> invokePackHandlerAction({
  required ShellActionEnvelope envelope,
  required ManagedScriptPack? Function(String id) lookupPack,
  required void Function(ManagedScriptPack pack, String err) onFault,
  required void Function(ManagedScriptPack pack, ScriptSandboxTurnResult res)
  onSideEffects,
  required Future<void> Function(ManagedScriptPack pack) onRender,
}) async {
  final scriptId = envelope.stringParam('scriptId') ?? '';
  final handlerId = envelope.stringParam('handlerId') ?? '';
  if (scriptId.isEmpty || handlerId.isEmpty) {
    return ShellActionResult.error('missing scriptId or handlerId');
  }
  if (envelope.verifiedCaller == ShellActionCaller.script) {
    final owner = envelope.verifiedCallerPackId?.trim() ?? '';
    if (owner.isEmpty || scriptId != owner) {
      return ShellActionResult.denied(
        'Script "$owner" cannot invoke handler on "$scriptId"',
      );
    }
  }
  final managed = lookupPack(scriptId);
  if (managed == null || !managed.sandbox.isLoaded) {
    return ShellActionResult.error('script pack not loaded: $scriptId');
  }
  final res = await managed.sandbox.invokeHandler(
    handlerId: handlerId,
    params: envelope.params,
  );
  if (!res.ok) {
    onFault(managed, res.error ?? 'Handler execution failed');
    return ShellActionResult.error(res.error ?? 'Handler execution failed');
  }
  onSideEffects(managed, res);
  if (res.stateChanged) {
    await onRender(managed);
  }
  return ShellActionResult.okResult;
}

/// Restores the fallback built-in manifest when an active script shell faults.
bool fallbackBrokenScriptShell({
  required ManagedScriptPack managed,
  required String? activeShellId,
  required ShellManifestRegistry registry,
  required String defaultFallbackManifestId,
  required void Function() onClearActive,
}) {
  if (activeShellId != managed.meta.id &&
      registry.activeOverrideId != managed.meta.id) {
    return false;
  }
  onClearActive();
  registry.clearOverride(managed.meta.id, persist: false);
  final fallbackId = managed.meta.fallbackManifestId.isNotEmpty
      ? managed.meta.fallbackManifestId
      : defaultFallbackManifestId;
  final fallback =
      registry.resolve(fallbackId) ??
      registry.resolve(defaultFallbackManifestId);
  return fallback != null;
}

/// Publishes overall script engine status onto `script._runtime` and `scripts`.
void publishScriptRuntimeStatus(
  ShellDataBus bus, {
  required bool runtimeAvailable,
  required String? libraryPath,
  required String? unavailableReason,
  required String? activeShellId,
  Iterable<ManagedScriptPack> packs = const <ManagedScriptPack>[],
  ScriptPermissionsStore? permissionsStore,
}) {
  bus.publish(
    'script',
    <String, Object?>{
      ...bus.readTopic('script'),
      '_runtime': <String, Object?>{
        'available': runtimeAvailable,
        'engine': runtimeAvailable ? 'quickjs-ng' : 'none',
        'arch': QjsLibraryLocator.currentArchTag(),
        if (libraryPath != null) 'libraryPath': libraryPath,
        if (unavailableReason != null) 'diagnostic': unavailableReason,
        if (activeShellId != null) 'activeShellId': activeShellId,
      },
    },
    notify: true,
  );
  final packInfos = <Map<String, Object?>>[
    for (final p in packs)
      () {
        final perms = _packPermissionsSummary(p.meta, permissionsStore);
        return <String, Object?>{
          'id': p.meta.id,
          'name': p.meta.name,
          'mode': p.meta.mode.name,
          'status': p.status,
          'active': p.meta.id == activeShellId,
          'grantedPermissions': perms.granted,
          'unapprovedSensitivePermissions': perms.unapprovedSensitive,
          'unreviewedSensitivePermissions': perms.unreviewedSensitive,
        };
      }(),
  ];
  bus.publish(
    'scripts',
    <String, Object?>{
      'available': runtimeAvailable,
      'engine': runtimeAvailable ? 'quickjs-ng' : 'none',
      'arch': QjsLibraryLocator.currentArchTag(),
      if (activeShellId != null) 'activeShellId': activeShellId,
      'packs': packInfos,
      'shortcuts': collectActiveScriptShortcuts(packs),
    },
    notify: true,
  );
}

/// Publishes per-pack error & diagnostic lines onto `script.<packId>.*`.
void publishScriptPackDiagnostic(
  ShellDataBus bus,
  String packId, {
  String? error,
  List<String> diagnostics = const <String>[],
  bool clearError = false,
}) {
  if (clearError) {
    bus.publishScript(packId, '_error', null);
  } else if (error != null && error.isNotEmpty) {
    bus.publishScript(packId, '_error', error);
  }
  if (diagnostics.isNotEmpty) {
    bus.publishScript(packId, '_diagnostics', diagnostics);
  }
}

/// Coordinates a non-destructive 15-second Try-On activation + rollback for a
/// `mode: "shell"` script pack, persisting only when [ScriptTryOnController.confirmKeep]
/// is called and cleanly persisting rollback on timeout or revert.
Future<bool> activatePackWithTryOn({
  required String id,
  required String? prevShell,
  required ScriptPackMeta? packMeta,
  required Future<bool> Function(String id, {bool persist}) activateShell,
  required bool Function(String id) hasShellPack,
  required void Function({bool persist}) deactivateShell,
  required void Function(String id) persistActiveShell,
  required ScriptTryOnController tryOn,
  required String previousPresetId,
  Duration? duration,
}) async {
  final ok = await activateShell(id, persist: false);
  if (!ok) return false;
  tryOn.start(
    packId: id,
    packName: packMeta?.name ?? id,
    previousScriptShellId: prevShell != id ? prevShell : null,
    previousPresetId: previousPresetId,
    duration: duration,
    onConfirmKeep: () => persistActiveShell(id),
    onRollback: () async {
      if (prevShell != null && prevShell != id && hasShellPack(prevShell)) {
        await activateShell(prevShell, persist: true);
      } else {
        deactivateShell(persist: true);
      }
    },
  );
  return true;
}
