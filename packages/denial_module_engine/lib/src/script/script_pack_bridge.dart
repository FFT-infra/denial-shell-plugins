/// Shared state models and side-effect/action/launcher helpers for
/// `ShellScriptManager`, keeping `shell_script_manager.dart` compact (< 800 LOC).
library;

import 'dart:async';

import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

import '../../kit_options.dart';
import '../../mod_asset_resolver.dart';
import '../../mod_node.dart';
import '../../shell_surface_manifest.dart';
import 'qjs_library_locator.dart';
import 'script_host_capabilities.dart';
import 'script_isolate_sandbox.dart';
import 'script_launcher_models.dart';
import 'script_output_guard.dart';
import 'script_pack_spec.dart';
import 'script_permissions_store.dart';
import 'script_storage.dart';
import 'script_try_on_controller.dart';

/// Builds a filtered `ShellDataBus` snapshot matching a pack's subscribed topics.
Map<String, Object?> buildPackBusSnapshot(
  ShellDataBus bus,
  ManagedScriptPack managed,
) {
  final full = bus.snapshot();
  if (managed.subscribedTopics.isEmpty) {
    return <String, Object?>{
      if (full['script'] != null) 'script': full['script'],
    };
  }
  final out = <String, Object?>{};
  for (final topic in managed.subscribedTopics) {
    final canonical = ShellDataBus.normalizeTopic(topic);
    if (canonical == 'media.spectrum') {
      if (full['media'] != null) out['media'] = full['media'];
    } else if (full.containsKey(canonical)) {
      out[canonical] = full[canonical];
    }
  }
  if (full.containsKey('script')) {
    out['script'] = full['script'];
  }
  return out;
}

/// Validates and commits `render()` output onto `ShellManifestRegistry`.
void commitScriptPackOutput({
  required ManagedScriptPack managed,
  required Object? rawOutput,
  required Set<String> grantedPermissions,
  required ShellManifestRegistry registry,
  required String? activeShellId,
  required void Function(String packId) onShellActivated,
  required void Function(ManagedScriptPack pack, String err) onFault,
  required void Function(
    String packId, {
    String? error,
    List<String> diagnostics,
    bool clearError,
  })
  publishDiagnostic,
  bool persistActiveShell = false,
}) {
  final meta = managed.meta;
  managed.lastRawOutput = rawOutput;
  if (meta.mode == ScriptPackMode.service ||
      (meta.mode == ScriptPackMode.widget &&
          meta.contributions.service &&
          rawOutput == null)) {
    managed.status = 'running';
    managed.lastError = null;
    registry.setExtensionSurfaces(
      meta.id,
      const <ShellSurfaceSpec>[],
      settingsSchema: managed.settingsSchema,
    );
    publishDiagnostic(
      meta.id,
      diagnostics: managed.diagnostics,
      clearError: true,
    );
    return;
  }

  if (meta.mode == ScriptPackMode.widget) {
    final validated = validateScriptExtensionSurfaces(
      rawOutput: rawOutput,
      pack: meta,
      grantedPermissions: grantedPermissions,
      previous: managed.lastExtensionSurfaces,
    );
    if (validated.error != null) {
      onFault(managed, validated.error!);
      return;
    }
    final diags = List<String>.of(validated.diagnostics);
    final dashTabs = extractAndSanitizeScriptDashTabs(
      rawOutput: rawOutput,
      grantedPermissions: grantedPermissions,
      diagnostics: diags,
    );
    managed.lastExtensionSurfaces = validated.surfaces;
    managed.lastDashTabs = dashTabs;
    managed.diagnostics = List<String>.unmodifiable(diags);
    managed.status = 'running';
    managed.lastError = null;
    registry.setExtensionSurfaces(
      meta.id,
      validated.surfaces,
      settingsSchema: managed.settingsSchema,
    );
    registry.setExtensionDashTabs(meta.id, dashTabs);
    publishDiagnostic(
      meta.id,
      diagnostics: managed.diagnostics,
      clearError: true,
    );
    return;
  }

  final validated = validateScriptShellManifest(
    rawOutput: rawOutput,
    pack: meta,
    settingsSchema: managed.settingsSchema,
    resolveFallback: registry.resolve,
    grantedPermissions: grantedPermissions,
    previous: managed.lastShellManifest,
  );
  if (validated.error != null || validated.manifest == null) {
    onFault(managed, validated.error ?? 'Invalid shell manifest');
    return;
  }
  managed.lastShellManifest = validated.manifest;
  managed.diagnostics = validated.diagnostics;
  managed.status = 'ready';
  managed.lastError = null;
  registry.setOverride(validated.manifest!, persist: false);
  if (activeShellId == meta.id || meta.active) {
    onShellActivated(meta.id);
    managed.status = 'active';
    registry.setActiveOverride(
      validated.manifest!,
      persist: persistActiveShell,
    );
  }
  publishDiagnostic(
    meta.id,
    diagnostics: validated.diagnostics,
    clearError: true,
  );
}

/// Queries all active launcher-contributing packs.
Future<List<ScriptLauncherItem>> queryScriptLauncherPacks({
  required Iterable<ManagedScriptPack> packs,
  required String query,
  required void Function(ManagedScriptPack pack, ScriptSandboxTurnResult res)
  onSideEffects,
  required void Function(String packId, String err) onDiagnostic,
}) async {
  final items = <ScriptLauncherItem>[];
  for (final pack in packs.toList(growable: false)) {
    if (!pack.hasLauncher || !pack.sandbox.isLoaded || pack.status == 'error') {
      continue;
    }
    final prefix = pack.meta.contributions.launcherPrefix.trim();
    var effectiveQuery = query;
    if (prefix.isNotEmpty) {
      if (!query.startsWith(prefix)) continue;
      effectiveQuery = query.substring(prefix.length).trimLeft();
    }
    final res = await pack.sandbox.searchLauncher(effectiveQuery);
    if (!res.ok) {
      onDiagnostic(pack.meta.id, res.error ?? 'Launcher search failed');
      continue;
    }
    onSideEffects(pack, res);
    items.addAll(
      parseScriptLauncherResults(packId: pack.meta.id, rawOutput: res.output),
    );
  }
  return items;
}

/// Mutable per-pack coordinator record owned by `ShellScriptManager`.
class ManagedScriptPack {
  ManagedScriptPack({required this.meta, required this.sandbox});

  ScriptPackMeta meta;
  ScriptIsolateSandbox sandbox;
  ShellBusSubscription? busSub;
  Set<String> subscribedTopics = const <String>{};
  bool includeSeconds = false;
  List<KitPartOption> settingsSchema = const <KitPartOption>[];
  ShellManifest? lastShellManifest;
  List<ShellSurfaceSpec> lastExtensionSurfaces = const <ShellSurfaceSpec>[];
  List<KitModNode> lastDashTabs = const <KitModNode>[];
  Object? lastRawOutput;
  Map<String, ShellActionEnvelopeHandler> registeredActionHandlers =
      <String, ShellActionEnvelopeHandler>{};
  bool hasLauncher = false;
  String status = 'idle';
  String? lastError;
  List<String> diagnostics = const <String>[];
  List<String> logs = const <String>[];
  int memoryUsageBytes = 0;
  int lastReloadMs = 0;
  Map<String, Object?> lastSettings = const <String, Object?>{};
  bool renderQueued = false;
  bool rendering = false;
  bool renderAgain = false;
}

/// Applies turn side effects (storage ops, host IO, bus publishes, actions).
void applyScriptTurnSideEffects({
  required ManagedScriptPack managed,
  required ScriptSandboxTurnResult result,
  required ScriptPackStorage storage,
  required ScriptHostCapabilities hostCaps,
  required ShellDataBus bus,
  required void Function(
    ManagedScriptPack pack,
    ShellActionEnvelope env,
    String? actionPromiseId,
  )
  dispatchAction,
}) {
  final packId = managed.meta.id;
  var diags = managed.diagnostics;
  if (result.logs.isNotEmpty) {
    managed.logs = appendScriptConsoleLogs(managed.logs, result.logs);
  }
  if (result.storageOps.isNotEmpty) {
    try {
      storage.applyOps(packId, result.storageOps);
    } on Object catch (err) {
      diags = appendScriptDiagnostic(diags, 'storage flush failed: $err');
    }
  }
  if (result.hostRequests.isNotEmpty) {
    hostCaps.dispatchRequests(packId, result.hostRequests);
  }
  for (final pub in result.publishes) {
    final subTopic = normalizeScriptPublishSubTopic(packId, pub.key);
    if (subTopic == null) {
      diags = appendScriptDiagnostic(
        diags,
        'Blocked out-of-scope bus.publish("${pub.key}")',
      );
      continue;
    }
    bus.publishScript(packId, subTopic, pub.value);
  }
  for (final rawAction in result.actions) {
    final env = ShellActionEnvelope.fromJson(rawAction);
    if (env == null) {
      diags = appendScriptDiagnostic(
        diags,
        'Ignored malformed script action envelope',
      );
      continue;
    }
    dispatchAction(
      managed,
      env,
      rawAction['actionPromiseId']?.toString(),
    );
  }
  managed.diagnostics = diags;
}

/// Synchronizes custom `script.<id>.<verb>` handlers onto [actions].
void syncRegisteredScriptActions({
  required ManagedScriptPack managed,
  required List<String> actionIds,
  required ShellActionDispatcher actions,
  required ManagedScriptPack? Function(String packId) lookupPack,
  required void Function(ManagedScriptPack pack, ScriptSandboxTurnResult res)
  onSideEffects,
  required Future<void> Function(ManagedScriptPack pack) onRender,
  required void Function(ManagedScriptPack pack, String err) onFault,
}) {
  final desired = actionIds.toSet();
  for (final oldId in managed.registeredActionHandlers.keys.toList()) {
    if (!desired.contains(oldId)) {
      actions.unregisterHandler(
        oldId,
        managed.registeredActionHandlers.remove(oldId),
      );
    }
  }
  final packId = managed.meta.id;
  for (final actionId in desired) {
    if (managed.registeredActionHandlers.containsKey(actionId)) continue;
    Future<ShellActionResult> handler(ShellActionEnvelope env) async {
      final target = lookupPack(packId);
      if (target == null || !target.sandbox.isLoaded) {
        return ShellActionResult.error('script pack not loaded: $packId');
      }
      final res = await target.sandbox.invokeAction(
        actionId: actionId,
        params: env.params,
      );
      if (!res.ok) {
        onFault(target, res.error ?? 'Script action failed');
        return ShellActionResult.error(res.error ?? 'Script action failed');
      }
      onSideEffects(target, res);
      if (res.stateChanged || res.renderNeeded) {
        await onRender(target);
      }
      return ShellActionResult.okResult;
    }

    managed.registeredActionHandlers[actionId] = handler;
    actions.registerHandler(actionId, handler);
  }
}

/// Unregisters all custom action handlers contributed by [managed].
void unregisterPackActions(
  ManagedScriptPack managed,
  ShellActionDispatcher actions,
) {
  for (final entry in managed.registeredActionHandlers.entries) {
    actions.unregisterHandler(entry.key, entry.value);
  }
  managed.registeredActionHandlers.clear();
}

/// Parses raw launcher results returned by `__denial_search_launcher`.
List<ScriptLauncherItem> parseScriptLauncherResults({
  required String packId,
  required Object? rawOutput,
}) {
  if (rawOutput is! List) return const <ScriptLauncherItem>[];
  final out = <ScriptLauncherItem>[];
  for (final raw in rawOutput) {
    final item = ScriptLauncherItem.fromJson(packId: packId, raw: raw);
    if (item != null) out.add(item);
    if (out.length >= 24) break;
  }
  return out;
}

/// Extracts `output` and `outputs` metadata passed into JS `render(ctx)`.
({Map<String, Object?>? output, Map<String, Object?>? outputs})
resolvePackOutputContext(ShellDataBus bus) {
  final full = bus.snapshot();
  Map<String, Object?>? outputMap;
  final display = full['display'];
  if (display is Map && display['output'] is Map) {
    outputMap = <String, Object?>{
      for (final e in (display['output'] as Map).entries)
        if (e.key is String) e.key as String: e.value,
    };
  }
  Map<String, Object?>? outputsMap;
  final outputs = full['outputs'];
  if (outputs is Map && outputs.isNotEmpty) {
    outputsMap = <String, Object?>{
      for (final e in outputs.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }
  return (output: outputMap, outputs: outputsMap);
}

/// Registers static pack assets & contributed action metadata on load.
void registerPackContributions(ScriptPackMeta meta) {
  if (meta.directoryPath.isNotEmpty) {
    KitModAssetResolver.registerPackRoot(meta.id, meta.directoryPath);
  }
  for (final act in meta.contributions.actions) {
    final fullId = act.id.contains('.')
        ? act.id
        : 'script.${meta.id}.${act.id}';
    final label = act.title.isNotEmpty ? act.title : fullId;
    kitActions.registerSpec(
      KitActionSpec(
        id: fullId,
        category: KitActionCategory.custom,
        labelEn: label,
        labelZh: label,
      ),
    );
  }
}

/// Unregisters pack asset roots and static contributed action specs on unload.
void unregisterPackContributions(ScriptPackMeta meta) {
  KitModAssetResolver.unregisterPackRoot(meta.id);
  for (final act in meta.contributions.actions) {
    final fullId = act.id.contains('.')
        ? act.id
        : 'script.${meta.id}.${act.id}';
    kitActions.unregisterSpec(fullId);
  }
}

/// Re-sanitizes a pack's live UI output immediately after a runtime permission
/// toggle without waiting for the next timer or bus event.
void resanitizePackLiveOutput({
  required ManagedScriptPack managed,
  required Set<String> grantedPermissions,
  required ShellManifestRegistry registry,
  required String? activeShellId,
  required void Function(String packId) onShellActivated,
  required void Function(ManagedScriptPack pack, String err) onFault,
  required void Function(
    String packId, {
    String? error,
    List<String> diagnostics,
    bool clearError,
  })
  publishDiagnostic,
}) {
  if (managed.lastRawOutput != null) {
    commitScriptPackOutput(
      managed: managed,
      rawOutput: managed.lastRawOutput,
      grantedPermissions: grantedPermissions,
      registry: registry,
      activeShellId: activeShellId,
      onShellActivated: onShellActivated,
      onFault: onFault,
      publishDiagnostic: publishDiagnostic,
    );
    return;
  }
  final diags = <String>[];
  if (managed.meta.mode == ScriptPackMode.shell &&
      managed.lastShellManifest != null) {
    final prev = managed.lastShellManifest!;
    final nextSurfaces = <ShellSurfaceSpec>[
      for (final s in prev.surfaces)
        sanitizeScriptSurfaceActions(s, grantedPermissions, diags),
    ];
    final nextManifest = prev.copyWith(
      surfaces: List<ShellSurfaceSpec>.unmodifiable(nextSurfaces),
    );
    managed.lastShellManifest = nextManifest;
    managed.diagnostics = List<String>.unmodifiable(diags);
    registry.setOverride(nextManifest, persist: false);
    if (activeShellId == managed.meta.id) {
      registry.setActiveOverride(nextManifest, persist: false);
    }
    publishDiagnostic(managed.meta.id, diagnostics: diags, clearError: true);
  } else if (managed.meta.mode == ScriptPackMode.widget) {
    final nextSurfaces = <ShellSurfaceSpec>[
      for (final s in managed.lastExtensionSurfaces)
        sanitizeScriptSurfaceActions(s, grantedPermissions, diags),
    ];
    final nextTabs = <KitModNode>[
      for (final t in managed.lastDashTabs)
        sanitizeScriptModNode(t, grantedPermissions, diags),
    ];
    managed.lastExtensionSurfaces = List<ShellSurfaceSpec>.unmodifiable(
      nextSurfaces,
    );
    managed.lastDashTabs = List<KitModNode>.unmodifiable(nextTabs);
    managed.diagnostics = List<String>.unmodifiable(diags);
    registry.setExtensionSurfaces(
      managed.meta.id,
      managed.lastExtensionSurfaces,
      settingsSchema: managed.settingsSchema,
    );
    registry.setExtensionDashTabs(managed.meta.id, managed.lastDashTabs);
    publishDiagnostic(managed.meta.id, diagnostics: diags, clearError: true);
  }
}

/// Shallow equality helper for per-pack settings maps.
bool mapsShallowEqual(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (!b.containsKey(e.key) || b[e.key] != e.value) return false;
  }
  return true;
}

/// Returns packs whose own settings (or active shell settings) changed since last render.
List<ManagedScriptPack> findPacksWithChangedSettings({
  required Iterable<ManagedScriptPack> packs,
  required ShellManifestRegistry registry,
  required String? activeShellId,
}) {
  final changed = <ManagedScriptPack>[];
  for (final pack in packs) {
    final next = registry.settingsFor(pack.meta.id);
    if (!mapsShallowEqual(next, pack.lastSettings)) {
      pack.lastSettings = next;
      if (pack.meta.mode != ScriptPackMode.shell ||
          pack.meta.id == activeShellId) {
        changed.add(pack);
      }
    }
  }
  return changed;
}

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
      <String, Object?>{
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
        'grantedPermissions': (permissionsStore == null
                ? p.meta.permissions
                : permissionsStore.effectivePermissions(
                    p.meta.id,
                    p.meta.permissions,
                  ))
            .toList()
          ..sort(),
        if (p.lastError != null) 'error': p.lastError,
        if (p.diagnostics.isNotEmpty) 'diagnostics': p.diagnostics,
        if (p.logs.isNotEmpty) 'logs': p.logs,
      },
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

/// Publishes overall script engine status onto `script._runtime`.
void publishScriptRuntimeStatus(
  ShellDataBus bus, {
  required bool runtimeAvailable,
  required String? libraryPath,
  required String? unavailableReason,
  required String? activeShellId,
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
