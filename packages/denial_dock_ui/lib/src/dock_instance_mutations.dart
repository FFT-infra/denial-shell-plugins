import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_drag.dart';
import 'dock_merge_logic.dart';
import 'dock_preferences.dart';

typedef DockTogglePinCallback = Future<ShellActionResult> Function(
  ShellActionEnvelope env,
);

class _RegisteredPinHandler {
  const _RegisteredPinHandler({
    required this.surfaceId,
    required this.isPrimary,
    required this.handler,
  });

  final String surfaceId;
  final bool isPrimary;
  final DockTogglePinCallback handler;
}

final Map<Object, _RegisteredPinHandler> _dockPinHandlers =
    <Object, _RegisteredPinHandler>{};

Future<ShellActionResult> dispatchDockTogglePin(ShellActionEnvelope env) async {
  if (_dockPinHandlers.isEmpty) {
    return ShellActionResult.error('no active dock host');
  }
  final targetSid = env.stringParam('surfaceId')?.trim() ?? '';
  _RegisteredPinHandler? selected;
  if (targetSid.isNotEmpty) {
    for (final entry in _dockPinHandlers.values) {
      if (entry.surfaceId == targetSid) {
        selected = entry;
        break;
      }
    }
  }
  selected ??= _dockPinHandlers.values.cast<_RegisteredPinHandler?>().firstWhere(
    (entry) => entry!.isPrimary,
    orElse: () => _dockPinHandlers.values.first,
  );
  if (selected == null) {
    return ShellActionResult.error('no matching dock host');
  }
  return selected.handler(env);
}

/// Registers an entry for `dock.toggle_pin` dispatch; returns `true` when the
/// global [shellActions] handler needs to be bound (count transitioned 0 -> 1).
bool acquireDockTogglePinEntry(
  Object token, {
  required String surfaceId,
  required bool isPrimary,
  required DockTogglePinCallback handler,
}) {
  final wasEmpty = _dockPinHandlers.isEmpty;
  _dockPinHandlers[token] = _RegisteredPinHandler(
    surfaceId: surfaceId,
    isPrimary: isPrimary,
    handler: handler,
  );
  return wasEmpty;
}

/// Unregisters [token]; returns `true` when no dock hosts remain active.
bool releaseDockTogglePinEntry(Object token) {
  _dockPinHandlers.remove(token);
  return _dockPinHandlers.isEmpty;
}

/// Returns true when [surfaceId] (or [surface]) targets the primary Dock.
bool isPrimaryDockSurfaceId(String surfaceId, {ShellSurfaceSpec? surface}) {
  if (surface != null) return surface.slot == 'primaryDock';
  final clean = surfaceId.trim();
  if (clean.isEmpty ||
      clean == 'primary' ||
      clean == 'dock' ||
      clean == 'primaryDock') {
    return true;
  }
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final primarySpec = manifest?.surfaceBySlot('primaryDock');
  if (primarySpec != null) return primarySpec.id == clean;
  return false;
}

ShellSurfaceEdge edgeForDockPosition(DockPosition pos) => switch (pos) {
  DockPosition.top => ShellSurfaceEdge.top,
  DockPosition.left => ShellSurfaceEdge.left,
  DockPosition.right => ShellSurfaceEdge.right,
  DockPosition.bottom => ShellSurfaceEdge.bottom,
};

ShellAutoHideMode autoHideForDockVisibility(DockVisibilityMode mode) =>
    switch (mode) {
      DockVisibilityMode.always => ShellAutoHideMode.never,
      DockVisibilityMode.persistent => ShellAutoHideMode.always,
      DockVisibilityMode.smart => ShellAutoHideMode.smart,
    };

ShellSurfaceInstanceConfig seedDockInstanceConfig(
  String surfaceId,
  DockSettings settings, {
  ShellSurfaceSpec? surface,
}) {
  final existing = shellSurfaceInstances.byId(surfaceId);
  if (existing != null) return existing;
  if (surface != null) {
    return ShellSurfaceInstanceConfig.fromManifestSurface(surface);
  }
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  if (spec != null) {
    return ShellSurfaceInstanceConfig.fromManifestSurface(spec);
  }
  return ShellSurfaceInstanceConfig(
    surfaceId: surfaceId,
    kind: ShellSurfaceInstanceKind.dock,
    name: isPrimaryDockSurfaceId(surfaceId) ? 'Dock' : surfaceId,
    edge: edgeForDockPosition(settings.position),
    thickness: settings.iconSize + 24,
    reserveWorkArea: false,
  );
}

List<String> _materializePinnedAppIds(
  ShellSurfaceInstanceConfig inst,
  DockSettings settings,
  List<DockPin>? currentPins,
) {
  if (inst.pinnedApps != null) return List<String>.of(inst.pinnedApps!);
  final source = currentPins ?? settings.pinned;
  return <String>[for (final pin in source) pin.appId];
}

List<DockOrderItem>? _syncOrderAfterAppListChange(
  List<DockOrderItem>? existingOrder,
  List<String> nextAppIds, {
  DockOrderItem? insertedApp,
  String? removedAppId,
}) {
  if (existingOrder == null) return null;
  var working = List<DockOrderItem>.of(existingOrder);
  if (removedAppId != null) {
    working = List<DockOrderItem>.of(
      removeDockOrderByRef(working, DockOrderItemKind.app, removedAppId),
    );
  }
  if (insertedApp != null) {
    final targetKey = appIdentity(insertedApp.refId);
    final already = working.any(
      (i) => i.kind == DockOrderItemKind.app && appIdentity(i.refId) == targetKey,
    );
    if (!already) {
      final lastAppIdx = working.lastIndexWhere(
        (i) => i.kind == DockOrderItemKind.app,
      );
      working = List<DockOrderItem>.of(
        insertDockOrderItem(
          working,
          insertedApp,
          lastAppIdx >= 0 ? lastAppIdx + 1 : 0,
        ),
      );
    }
  }
  final appIndices = <int>[];
  final itemByKey = <String, DockOrderItem>{};
  for (var i = 0; i < working.length; i++) {
    final item = working[i];
    if (item.kind == DockOrderItemKind.app) {
      appIndices.add(i);
      itemByKey[appIdentity(item.refId)] = item;
    }
  }
  final reorderedApps = <DockOrderItem>[
    for (final appId in nextAppIds)
      itemByKey[appIdentity(appId)] ??
          DockOrderItem(
            id: 'app:${appIdentity(appId)}',
            kind: DockOrderItemKind.app,
            refId: appId,
          ),
  ];
  if (reorderedApps.length == appIndices.length) {
    for (var j = 0; j < appIndices.length; j++) {
      working[appIndices[j]] = reorderedApps[j];
    }
  } else {
    final cleaned = <DockOrderItem>[];
    var inserted = false;
    final firstIdx = appIndices.isNotEmpty ? appIndices.first : working.length;
    for (var i = 0; i < working.length; i++) {
      if (i == firstIdx && !inserted) {
        cleaned.addAll(reorderedApps);
        inserted = true;
      }
      if (working[i].kind != DockOrderItemKind.app) {
        cleaned.add(working[i]);
      }
    }
    if (!inserted) cleaned.addAll(reorderedApps);
    working = cleaned;
  }
  return sanitizeDockOrder(working);
}

void _upsertIfPrimaryTrackedOrSecondary(
  String surfaceId,
  DockSettings settings,
  ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig cur) update, {
  required bool isPrimary,
  ShellSurfaceSpec? surface,
}) {
  final existing = shellSurfaceInstances.byId(surfaceId);
  if (isPrimary && existing == null) return;
  final seeded = existing ?? seedDockInstanceConfig(surfaceId, settings, surface: surface);
  shellSurfaceInstances.upsert(update(seeded));
}

/// Pins or unpins [pin] on [surfaceId] without polluting global settings
/// when [surfaceId] is a secondary dock.
Future<void> togglePinOnDockInstance(
  WidgetRef ref,
  String surfaceId,
  DockPin pin, {
  required bool pinned,
  ShellSurfaceSpec? surface,
  List<DockPin>? currentPins,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final targetKey = appIdentity(pin.appId);

  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).togglePin(pin, pinned: pinned);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) {
        final baseIds = _materializePinnedAppIds(inst, base, currentPins);
        final without = <String>[
          for (final id in baseIds)
            if (appIdentity(id) != targetKey) id,
        ];
        final nextIds = pinned ? <String>[...without, pin.appId] : without;
        return inst.copyWith(
          pinnedApps: inst.pinnedApps != null ? () => nextIds : null,
          dockOrder: () => _syncOrderAfterAppListChange(
            inst.dockOrder,
            nextIds,
            insertedApp: pinned
                ? DockOrderItem(
                    id: 'app:$targetKey',
                    kind: DockOrderItemKind.app,
                    refId: pin.appId,
                  )
                : null,
            removedAppId: pinned ? null : pin.appId,
          ),
        );
      },
      isPrimary: true,
      surface: surface,
    );
    return;
  }

  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  final baseIds = _materializePinnedAppIds(inst, base, currentPins);
  final without = <String>[
    for (final id in baseIds)
      if (appIdentity(id) != targetKey) id,
  ];
  final nextIds = pinned ? <String>[...without, pin.appId] : without;
  shellSurfaceInstances.upsert(
    inst.copyWith(
      pinnedApps: () => nextIds,
      dockOrder: () => _syncOrderAfterAppListChange(
        inst.dockOrder,
        nextIds,
        insertedApp: pinned
            ? DockOrderItem(
                id: 'app:$targetKey',
                kind: DockOrderItemKind.app,
                refId: pin.appId,
              )
            : null,
        removedAppId: pinned ? null : pin.appId,
      ),
    ),
  );
}

/// Reorders a pinned app on [surfaceId].
Future<void> moveDockInstancePin(
  WidgetRef ref,
  String surfaceId,
  int from,
  int to, {
  ShellSurfaceSpec? surface,
  List<DockPin>? currentPins,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;

  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).movePin(from, to);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) {
        final baseIds = _materializePinnedAppIds(inst, base, currentPins);
        final nextIds = DockDrag.moved(baseIds, from, to);
        return inst.copyWith(
          pinnedApps: inst.pinnedApps != null ? () => nextIds : null,
          dockOrder: () => _syncOrderAfterAppListChange(inst.dockOrder, nextIds),
        );
      },
      isPrimary: true,
      surface: surface,
    );
    return;
  }

  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  final baseIds = _materializePinnedAppIds(inst, base, currentPins);
  if (from < 0 || from >= baseIds.length) return;
  final nextIds = DockDrag.moved(baseIds, from, to);
  shellSurfaceInstances.upsert(
    inst.copyWith(
      pinnedApps: () => nextIds,
      dockOrder: () => _syncOrderAfterAppListChange(inst.dockOrder, nextIds),
    ),
  );
}

/// Inserts a running app [pin] at index [to] on [surfaceId].
Future<void> insertDockInstancePin(
  WidgetRef ref,
  String surfaceId,
  DockPin pin,
  int to, {
  ShellSurfaceSpec? surface,
  List<DockPin>? currentPins,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final targetKey = appIdentity(pin.appId);

  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).insertPin(pin, to);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) {
        final baseIds = _materializePinnedAppIds(inst, base, currentPins);
        final nextIds = <String>[
          for (final id in baseIds)
            if (appIdentity(id) != targetKey) id,
        ];
        nextIds.insert(to.clamp(0, nextIds.length), pin.appId);
        return inst.copyWith(
          pinnedApps: inst.pinnedApps != null ? () => nextIds : null,
          dockOrder: () => _syncOrderAfterAppListChange(
            inst.dockOrder,
            nextIds,
            insertedApp: DockOrderItem(
              id: 'app:$targetKey',
              kind: DockOrderItemKind.app,
              refId: pin.appId,
            ),
          ),
        );
      },
      isPrimary: true,
      surface: surface,
    );
    return;
  }

  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  final baseIds = _materializePinnedAppIds(inst, base, currentPins);
  final nextIds = <String>[
    for (final id in baseIds)
      if (appIdentity(id) != targetKey) id,
  ];
  nextIds.insert(to.clamp(0, nextIds.length), pin.appId);
  shellSurfaceInstances.upsert(
    inst.copyWith(
      pinnedApps: () => nextIds,
      dockOrder: () => _syncOrderAfterAppListChange(
        inst.dockOrder,
        nextIds,
        insertedApp: DockOrderItem(
          id: 'app:$targetKey',
          kind: DockOrderItemKind.app,
          refId: pin.appId,
        ),
      ),
    ),
  );
}

/// Applies app-group merge on primary dock, or updates local pin removal when
/// invoked on a secondary dock without mutating primary dock settings.
Future<void> mergeDockInstanceAppGroup(
  WidgetRef ref,
  String surfaceId, {
  required DockPin dragged,
  required String targetId,
  required bool targetIsGroup,
  ShellSurfaceSpec? surface,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).replaceSettings(
      (cur) => applyDockAppMergeToSettings(
        cur,
        dragged: dragged,
        targetId: targetId,
        targetIsGroup: targetIsGroup,
      ),
    );
  }
}

/// Removes an unpinned recent app on primary dock; no-ops on global recents
/// for secondary docks.
Future<void> removeRecentFromDockInstance(
  WidgetRef ref,
  String surfaceId,
  String appId, {
  ShellSurfaceSpec? surface,
}) async {
  if (!isPrimaryDockSurfaceId(surfaceId, surface: surface)) return;
  await ref.read(dockSettingsProvider.notifier).removeRecent(appId);
}

/// Sets auto-hide visibility mode per Dock [surfaceId].
Future<void> setDockInstanceAutoHide(
  WidgetRef ref,
  String surfaceId,
  DockVisibilityMode visibility, {
  ShellSurfaceSpec? surface,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final mapped = autoHideForDockVisibility(visibility);
  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).setVisibility(visibility);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) => inst.copyWith(autoHide: mapped),
      isPrimary: true,
      surface: surface,
    );
    return;
  }
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(inst.copyWith(autoHide: mapped));
}

/// Sets screen edge placement per Dock [surfaceId].
Future<void> setDockInstancePosition(
  WidgetRef ref,
  String surfaceId,
  DockPosition position, {
  ShellSurfaceSpec? surface,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final edge = edgeForDockPosition(position);
  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).setPosition(position);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) => inst.copyWith(edge: edge),
      isPrimary: true,
      surface: surface,
    );
    return;
  }
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(inst.copyWith(edge: edge));
}

/// Sets icon size per Dock [surfaceId].
Future<void> setDockInstanceIconSize(
  WidgetRef ref,
  String surfaceId,
  double size, {
  ShellSurfaceSpec? surface,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  if (isPrimary) {
    await ref.read(dockSettingsProvider.notifier).setIconSize(size);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) => inst.copyWith(iconSize: () => size),
      isPrimary: true,
      surface: surface,
    );
    return;
  }
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(inst.copyWith(iconSize: () => size));
}

/// Sets hover magnification per Dock [surfaceId].
Future<void> setDockInstanceMagnification(
  WidgetRef ref,
  String surfaceId, {
  required bool magnification,
  ShellSurfaceSpec? surface,
}) async {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  if (isPrimary) {
    await ref
        .read(dockSettingsProvider.notifier)
        .setMagnification(magnification: magnification);
    _upsertIfPrimaryTrackedOrSecondary(
      surfaceId,
      base,
      (inst) => inst.copyWith(magnification: () => magnification),
      isPrimary: true,
      surface: surface,
    );
    return;
  }
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(
    inst.copyWith(magnification: () => magnification),
  );
}

/// Sets surface backdrop material override on [surfaceId].
void setDockInstanceMaterial(
  WidgetRef ref,
  String surfaceId,
  ShellSurfaceMaterial? material, {
  ShellSurfaceSpec? surface,
}) {
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(inst.copyWith(material: () => material));
}

/// Updates the unified mixed `dockOrder` for [surfaceId].
void updateDockInstanceMixedOrder(
  WidgetRef ref,
  String surfaceId,
  List<DockOrderItem>? Function(List<DockOrderItem>? current) transform, {
  ShellSurfaceSpec? surface,
}) {
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(
    inst.copyWith(dockOrder: () => transform(inst.dockOrder)),
  );
}

/// Toggles Dock visibility per [surfaceId] (primary toggles global toggle,
/// secondary toggles its own `enabled` bit).
void setDockInstanceVisibilityEnabled(
  WidgetRef ref,
  String surfaceId,
  bool enabled, {
  ShellSurfaceSpec? surface,
}) {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  if (isPrimary) {
    kitDockEnabled.value = enabled;
    return;
  }
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  shellSurfaceInstances.upsert(inst.copyWith(enabled: enabled));
}

/// Updates `monitorOverrides[outputName]` inside [ShellSurfaceInstanceConfig]
/// for any Dock [surfaceId].
void setDockInstanceMonitorOverride(
  WidgetRef ref,
  String surfaceId,
  String outputName,
  Map<String, Object?>? patch, {
  ShellSurfaceSpec? surface,
}) {
  final base = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = seedDockInstanceConfig(surfaceId, base, surface: surface);
  final nextMap = Map<String, Map<String, Object?>>.of(inst.monitorOverrides);
  if (patch == null || patch.isEmpty) {
    nextMap.remove(outputName);
  } else {
    nextMap[outputName] = Map<String, Object?>.unmodifiable(patch);
  }
  shellSurfaceInstances.upsert(inst.copyWith(monitorOverrides: nextMap));
}
