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

part 'script_pack_bridge_runtime.dart';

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
      ownerPackId: meta.id,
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
    settingsBlueprint: managed.settingsBlueprint,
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
  Map<String, Object?>? settingsBlueprint;
  ShellManifest? lastShellManifest;
  List<ShellSurfaceSpec> lastExtensionSurfaces = const <ShellSurfaceSpec>[];
  List<KitModNode> lastDashTabs = const <KitModNode>[];
  Object? lastRawOutput;
  Map<String, ShellActionEnvelopeHandler> registeredActionHandlers =
      <String, ShellActionEnvelopeHandler>{};
  Map<String, ShellActionEnvelopeHandler> contributedPanelHandlers =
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

/// Synchronizes custom `script.<id>.<verb>` handlers onto [actions], strictly
/// rejecting any action ID outside the pack's own `script.<packId>.*` namespace.
void syncRegisteredScriptActions({
  required ManagedScriptPack managed,
  required List<String> actionIds,
  required ShellActionDispatcher actions,
  required ManagedScriptPack? Function(String packId) lookupPack,
  required void Function(ManagedScriptPack pack, ScriptSandboxTurnResult res)
  onSideEffects,
  required Future<void> Function(ManagedScriptPack pack) onRender,
  required void Function(ManagedScriptPack pack, String err) onFault,
  void Function(String packId, String message)? onDiagnostic,
}) {
  final packId = managed.meta.id;
  final expectedPrefix = 'script.$packId.';
  final desired = <String>{};
  for (final rawId in actionIds) {
    final id = rawId.trim();
    if (!id.startsWith(expectedPrefix) ||
        id.length <= expectedPrefix.length ||
        !RegExp(r'^script\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_.-]+$').hasMatch(id)) {
      final msg =
          'Rejected out-of-namespace registered action "$rawId" (must start with "$expectedPrefix")';
      managed.diagnostics = appendScriptDiagnostic(managed.diagnostics, msg);
      onDiagnostic?.call(packId, msg);
      continue;
    }
    desired.add(id);
  }
  for (final oldId in managed.registeredActionHandlers.keys.toList()) {
    if (!desired.contains(oldId)) {
      actions.unregisterHandler(
        oldId,
        managed.registeredActionHandlers.remove(oldId),
      );
    }
  }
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

/// Registers static pack assets, panel toggle handlers, action specs, and
/// contributed shortcuts on load.
void registerPackContributions(
  ScriptPackMeta meta, {
  KitActionRegistry? actionRegistry,
  ShellActionDispatcher? actions,
  ManagedScriptPack? managed,
}) {
  if (meta.directoryPath.isNotEmpty) {
    KitModAssetResolver.registerPackRoot(meta.id, meta.directoryPath);
  }
  final registry = actionRegistry ?? kitActions;
  final dispatcher = actions ?? shellActions;
  if (managed != null) {
    for (final entry in managed.contributedPanelHandlers.entries) {
      dispatcher.unregisterHandler(entry.key, entry.value);
    }
    managed.contributedPanelHandlers.clear();
  }

  final merged = <String, ({
    KitActionCategory category,
    String labelEn,
    String labelZh,
    String shortcut,
  })>{};
  final displayEn = meta.name.trim().isNotEmpty ? meta.name.trim() : meta.id;
  final displayZh = meta.zhName.trim().isNotEmpty ? meta.zhName.trim() : displayEn;

  for (final rawSlot in meta.contributions.panelSlots) {
    final cleanSlot = rawSlot.trim();
    if (cleanSlot.isEmpty) continue;
    final panelActionId = 'script.${meta.id}.panel.$cleanSlot';
    merged[panelActionId] = (
      category: KitActionCategory.panel,
      labelEn: '$displayEn ($cleanSlot)',
      labelZh: '$displayZh ($cleanSlot)',
      shortcut: '',
    );
    Future<ShellActionResult> panelToggleHandler(ShellActionEnvelope env) {
      final surfaceId = managed?.lastExtensionSurfaces
              .where(
                (s) =>
                    s.enabled &&
                    (s.slot == cleanSlot || s.id == panelActionId),
              )
              .map((s) => s.id)
              .firstOrNull ??
          cleanSlot;
      return dispatcher.dispatch(
        ShellActionEnvelope(
          id: 'surface.toggle',
          params: <String, Object?>{
            ...env.params,
            'surfaceId': surfaceId,
          },
          target: env.target,
        ),
      );
    }

    if (managed != null) {
      managed.contributedPanelHandlers[panelActionId] = panelToggleHandler;
    }
    dispatcher.registerHandler(panelActionId, panelToggleHandler);
  }

  for (final act in meta.contributions.actions) {
    final fullId = normalizePackContributedActionId(meta, act.id);
    if (fullId == null) continue;
    final existing = merged[fullId];
    final label = act.title.trim().isNotEmpty
        ? act.title.trim()
        : (existing?.labelEn ?? fullId);
    final labelZh = act.title.trim().isNotEmpty
        ? act.title.trim()
        : (existing?.labelZh ?? fullId);
    final shortcut = act.shortcut.trim().isNotEmpty
        ? act.shortcut.trim()
        : (existing?.shortcut ?? '');
    merged[fullId] = (
      category: existing?.category ?? KitActionCategory.custom,
      labelEn: label,
      labelZh: labelZh,
      shortcut: shortcut,
    );
  }

  for (final entry in merged.entries) {
    final v = entry.value;
    registry.registerSpec(
      KitActionSpec(
        id: entry.key,
        category: v.category,
        labelEn: v.labelEn,
        labelZh: v.labelZh,
        defaultShortcut: v.shortcut.isNotEmpty ? v.shortcut : null,
      ),
    );
  }
}

/// Unregisters pack asset roots, contributed panel handlers, action specs, and
/// shortcuts on unload.
void unregisterPackContributions(
  ScriptPackMeta meta, {
  KitActionRegistry? actionRegistry,
  ShellActionDispatcher? actions,
  ManagedScriptPack? managed,
}) {
  KitModAssetResolver.unregisterPackRoot(meta.id);
  final registry = actionRegistry ?? kitActions;
  final dispatcher = actions ?? shellActions;
  if (managed != null) {
    for (final entry in managed.contributedPanelHandlers.entries) {
      dispatcher.unregisterHandler(entry.key, entry.value);
    }
    managed.contributedPanelHandlers.clear();
  }
  for (final rawSlot in meta.contributions.panelSlots) {
    final cleanSlot = rawSlot.trim();
    if (cleanSlot.isEmpty) continue;
    final panelActionId = 'script.${meta.id}.panel.$cleanSlot';
    registry.unregisterSpec(panelActionId);
    if (managed == null) {
      dispatcher.unregisterHandler(panelActionId);
    }
  }
  for (final act in meta.contributions.actions) {
    final fullId = normalizePackContributedActionId(meta, act.id);
    if (fullId == null) continue;
    registry.unregisterSpec(fullId);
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
  final packId = managed.meta.id;
  if (managed.meta.mode == ScriptPackMode.shell &&
      managed.lastShellManifest != null) {
    final prev = managed.lastShellManifest!;
    final nextSources = sanitizeScriptDataSources(
      prev.dataSources,
      grantedPermissions,
      diags,
      ownerId: packId,
    );
    final nextSurfaces = <ShellSurfaceSpec>[
      for (final s in prev.surfaces)
        sanitizeScriptSurfaceActions(
          s,
          grantedPermissions,
          diags,
          ownerPackId: packId,
        ),
    ];
    final nextManifest = prev.copyWith(
      dataSources: nextSources,
      surfaces: List<ShellSurfaceSpec>.unmodifiable(nextSurfaces),
    );
    managed.lastShellManifest = nextManifest;
    managed.diagnostics = List<String>.unmodifiable(diags);
    registry.setOverride(nextManifest, persist: false);
    if (activeShellId == packId) {
      registry.setActiveOverride(nextManifest, persist: false);
    }
    publishDiagnostic(packId, diagnostics: diags, clearError: true);
  } else if (managed.meta.mode == ScriptPackMode.widget) {
    final nextSurfaces = <ShellSurfaceSpec>[
      for (final s in managed.lastExtensionSurfaces)
        sanitizeScriptSurfaceActions(
          s,
          grantedPermissions,
          diags,
          ownerPackId: packId,
        ),
    ];
    final nextTabs = <KitModNode>[
      for (final t in managed.lastDashTabs)
        sanitizeScriptModNode(
          t,
          grantedPermissions,
          diags,
          ownerPackId: packId,
        ),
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
