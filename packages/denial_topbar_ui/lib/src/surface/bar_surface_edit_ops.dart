import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/kit_tiles.dart' show kitTileRegistry;
import 'package:denial_services/kit_action_registry.dart' show KitPartGestures;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';

/// Maps a zone index (`0`, `1`, `2`) to canonical zone string name.
String barZoneNameFromIndex(int index) => switch (index) {
  0 => 'start',
  1 => 'center',
  _ => 'end',
};

/// Parses a zone name or numeric index (`'start'`, `'center'`, `'end'`) to `0..2`.
int? barZoneIndexFromName(String? name) => switch (name?.trim().toLowerCase()) {
  'start' || 'left' || '0' => 0,
  'center' || 'centre' || '1' => 1,
  'end' || 'right' || '2' => 2,
  _ => null,
};

/// Resolves whether [surfaceId] identifies the primary menu bar surface.
bool isPrimaryBarSurfaceId(String surfaceId) {
  if (surfaceId == 'primary') return true;
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  return spec != null && spec.slot == 'primaryBar';
}

/// Maps a Control Centre tile ID to a Bar part ID when droppable onto a Bar
/// zone or Dock embedded widgets.
String? barPartIdForCcTile(String tileId) {
  final clean = tileId.trim();
  if (clean.isEmpty) return null;
  if (clean == 'media' ||
      clean == 'caffeine' ||
      clean == 'clipboard') {
    return clean;
  }
  if (clean == 'recording') return BarPart.privacy;
  if (clean == 'sound') return BarPart.statusItem('volume');
  if (barStatusItems.contains(clean)) {
    return BarPart.statusItem(clean);
  }
  if (kitParts[clean] != null) return clean;
  return null;
}

/// Maps a Bar part ID (e.g. `status.wifi`, `media`, `privacy`) back to its
/// Control Center tile ID for `Bar -> CC` drag drops.
String? ccTileIdForBarPart(String partId) {
  final clean = partId.trim();
  if (clean.isEmpty) return null;
  final statusItem = BarPart.statusItemOf(clean);
  if (statusItem != null) {
    return switch (statusItem) {
      'wifi' => 'wifi',
      'bluetooth' => 'bluetooth',
      'volume' => 'sound',
      'display' => 'display',
      'battery' => 'battery',
      'focus' => 'focus',
      'tray' => 'tray',
      _ => kitTileRegistry.byId(statusItem)?.id,
    };
  }
  return switch (clean) {
    BarPart.privacy => 'recording',
    BarPart.media => 'media',
    BarPart.caffeine => 'caffeine',
    BarPart.clipboard => 'clipboard',
    _ => kitTileRegistry.byId(clean)?.id,
  };
}

/// Registers [partId] with [BarPart] if it is supplied dynamically via
/// `kitParts` or modules so zone sanitization preserves it.
void ensureRegisteredBarPartId(String partId) {
  final reg = kitParts[partId];
  if (reg != null && !BarPart.known(partId)) {
    BarPart.registerPart(partId, repeatable: !reg.single);
  }
}

/// Reads the live [BarZones] and [BarCapsuleGroupSpec] list for [surfaceId].
({BarZones zones, List<BarCapsuleGroupSpec> capsuleGroups}) readBarSurfaceLayout(
  WidgetRef ref,
  String surfaceId,
) {
  final settings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final inst = shellSurfaceInstances.byId(surfaceId);
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  final isPrimary = isPrimaryBarSurfaceId(surfaceId);

  final effectiveInst =
      inst ??
      (spec != null ? ShellSurfaceInstanceConfig.fromManifestSurface(spec) : null);

  BarZones zones;
  if (effectiveInst != null &&
      (effectiveInst.leftItems != null ||
          effectiveInst.centerItems != null ||
          effectiveInst.rightItems != null)) {
    zones = BarZones(
      start: effectiveInst.leftItems ?? (isPrimary ? settings.zones.start : const <String>[]),
      center: effectiveInst.centerItems ?? (isPrimary ? settings.zones.center : const <String>[]),
      end: effectiveInst.rightItems ?? (isPrimary ? settings.zones.end : const <String>[]),
      partOptions: settings.zones.partOptions,
    ).sanitized();
  } else {
    zones = settings.zones;
  }

  return (
    zones: zones,
    capsuleGroups: effectiveInst?.capsuleGroups ?? const <BarCapsuleGroupSpec>[],
  );
}

/// Drops groups whose members no longer share a contiguous run or single zone.
List<BarCapsuleGroupSpec> pruneCapsuleGroupsForZones(
  BarZones zones,
  List<BarCapsuleGroupSpec> groups,
) {
  if (groups.isEmpty) return const <BarCapsuleGroupSpec>[];
  final kept = <BarCapsuleGroupSpec>[];
  for (final group in groups) {
    final zoneSets = <int, Set<String>>{
      0: zones.start.toSet(),
      1: zones.center.toSet(),
      2: zones.end.toSet(),
    };
    int? ownerZone;
    for (final z in const <int>[0, 1, 2]) {
      final matches = group.members.where(zoneSets[z]!.contains).toList();
      if (matches.length >= 2) {
        ownerZone = z;
        break;
      }
    }
    if (ownerZone == null) continue;
    final zoneSet = zoneSets[ownerZone]!;
    final validMembers = <String>[
      for (final m in group.members)
        if (zoneSet.contains(m) && isBarPartGroupable(m)) m,
    ];
    if (validMembers.length < 2) continue;
    kept.add(group.copyWith(members: validMembers));
  }
  return List<BarCapsuleGroupSpec>.unmodifiable(kept);
}

ShellSurfaceInstanceConfig _seedBarInstanceConfig(
  String surfaceId,
  BarSettings settings,
) {
  final existing = shellSurfaceInstances.byId(surfaceId);
  if (existing != null) return existing;
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  if (spec != null) {
    return ShellSurfaceInstanceConfig.fromManifestSurface(spec);
  }
  final edge = switch (settings.barSide) {
    BarSide.bottom => ShellSurfaceEdge.bottom,
    BarSide.left => ShellSurfaceEdge.left,
    BarSide.right => ShellSurfaceEdge.right,
    _ => ShellSurfaceEdge.top,
  };
  return ShellSurfaceInstanceConfig(
    surfaceId: surfaceId,
    kind: ShellSurfaceInstanceKind.bar,
    name: isPrimaryBarSurfaceId(surfaceId) ? 'Top Bar' : surfaceId,
    edge: edge,
    thickness: settings.barHeight ?? 32.0,
    shape: settings.shape.key,
  );
}

/// Persists updated [zones] and [capsuleGroups] for [surfaceId], updating
/// [barSettingsProvider] for primary bars and [shellSurfaceInstances] as needed.
void commitBarSurfaceLayout(
  WidgetRef ref,
  String surfaceId, {
  required BarZones zones,
  required List<BarCapsuleGroupSpec> capsuleGroups,
}) {
  final cleanZones = zones.sanitized();
  final cleanGroups = pruneCapsuleGroupsForZones(cleanZones, capsuleGroups);
  final curSettings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final isPrimary = isPrimaryBarSurfaceId(surfaceId);
  final existingInst = shellSurfaceInstances.byId(surfaceId);

  if (isPrimary) {
    final hadIsland = curSettings.zones.contains(BarPart.island);
    final hasIsland = cleanZones.contains(BarPart.island);
    ref.read(barSettingsProvider.notifier).save(
      (s) => s.copyWith(
        zones: cleanZones,
        islandEnabled: hasIsland
            ? true
            : (hadIsland && !hasIsland ? false : null),
      ),
    );
    if (existingInst != null) {
      final overridesZones =
          existingInst.leftItems != null ||
          existingInst.centerItems != null ||
          existingInst.rightItems != null;
      shellSurfaceInstances.upsert(
        existingInst.copyWith(
          leftItems: overridesZones ? () => cleanZones.start : null,
          centerItems: overridesZones ? () => cleanZones.center : null,
          rightItems: overridesZones ? () => cleanZones.end : null,
          capsuleGroups: cleanGroups,
        ),
      );
    } else if (cleanGroups.isNotEmpty) {
      final seeded = _seedBarInstanceConfig(surfaceId, curSettings);
      shellSurfaceInstances.upsert(
        seeded.copyWith(
          leftItems: () => null,
          centerItems: () => null,
          rightItems: () => null,
          capsuleGroups: cleanGroups,
        ),
      );
    }
    return;
  }

  final seeded = _seedBarInstanceConfig(surfaceId, curSettings);
  shellSurfaceInstances.upsert(
    seeded.copyWith(
      leftItems: () => cleanZones.start,
      centerItems: () => cleanZones.center,
      rightItems: () => cleanZones.end,
      capsuleGroups: cleanGroups,
    ),
  );
}

/// Moves an existing part or inserts a new part into [targetSurfaceId] at
/// `(targetZoneIndex, targetInsertIndex)`.
void moveOrInsertBarPart(
  WidgetRef ref, {
  required String targetSurfaceId,
  required int targetZoneIndex,
  required int targetInsertIndex,
  required String partId,
  String? sourceSurfaceId,
  int? sourceZoneIndex,
  int? sourcePartIndex,
  bool breakCapsuleMembership = true,
}) {
  final cleanPart = partId.trim();
  if (cleanPart.isEmpty) return;
  ensureRegisteredBarPartId(cleanPart);
  if (!BarPart.valid(cleanPart)) return;
  if (cleanPart == BarPart.island && targetZoneIndex != 1) return;

  final srcSid =
      (sourceSurfaceId != null && sourceSurfaceId.trim().isNotEmpty)
      ? sourceSurfaceId.trim()
      : null;

  if (srcSid != null && srcSid != targetSurfaceId && srcSid != 'palette') {
    final srcLayout = readBarSurfaceLayout(ref, srcSid);
    BarZones srcZones = srcLayout.zones;
    if (sourceZoneIndex != null &&
        sourcePartIndex != null &&
        sourceZoneIndex >= 0 &&
        sourceZoneIndex < BarZones.count &&
        sourcePartIndex >= 0 &&
        sourcePartIndex < srcZones.zone(sourceZoneIndex).length &&
        srcZones.zone(sourceZoneIndex)[sourcePartIndex] == cleanPart) {
      srcZones = srcZones.removedAt(sourceZoneIndex, sourcePartIndex);
    } else {
      srcZones = srcZones.without(cleanPart);
    }
    commitBarSurfaceLayout(
      ref,
      srcSid,
      zones: srcZones,
      capsuleGroups: removeBarPartFromCapsuleGroups(
        srcLayout.capsuleGroups,
        cleanPart,
      ),
    );
  }

  final tgtLayout = readBarSurfaceLayout(ref, targetSurfaceId);
  var nextZones = tgtLayout.zones;
  var nextGroups = tgtLayout.capsuleGroups;
  var adjustedInsert = targetInsertIndex;

  final sameSurface = srcSid == targetSurfaceId;
  if (sameSurface &&
      sourceZoneIndex != null &&
      sourcePartIndex != null &&
      sourceZoneIndex >= 0 &&
      sourceZoneIndex < BarZones.count &&
      sourcePartIndex >= 0 &&
      sourcePartIndex < nextZones.zone(sourceZoneIndex).length &&
      nextZones.zone(sourceZoneIndex)[sourcePartIndex] == cleanPart) {
    if (sourceZoneIndex == targetZoneIndex && sourcePartIndex < adjustedInsert) {
      adjustedInsert--;
    }
    nextZones = nextZones.removedAt(sourceZoneIndex, sourcePartIndex);
    if (breakCapsuleMembership) {
      nextGroups = removeBarPartFromCapsuleGroups(nextGroups, cleanPart);
    }
  } else if (!BarPart.repeats(cleanPart) && nextZones.contains(cleanPart)) {
    final existingZone = nextZones.zoneOf(cleanPart);
    final existingIdx =
        existingZone != null ? nextZones.zone(existingZone).indexOf(cleanPart) : -1;
    if (existingZone == targetZoneIndex &&
        existingIdx >= 0 &&
        existingIdx < adjustedInsert) {
      adjustedInsert--;
    }
    nextZones = nextZones.without(cleanPart);
    if (breakCapsuleMembership) {
      nextGroups = removeBarPartFromCapsuleGroups(nextGroups, cleanPart);
    }
  }

  final clampedInsert = adjustedInsert.clamp(
    0,
    nextZones.zone(targetZoneIndex).length,
  );
  nextZones = nextZones.inserted(targetZoneIndex, cleanPart, clampedInsert);
  commitBarSurfaceLayout(
    ref,
    targetSurfaceId,
    zones: nextZones,
    capsuleGroups: nextGroups,
  );
}

/// Merges [sourceId] onto [targetId] inside [targetSurfaceId] to form or extend a
/// [BarCapsuleGroupSpec], removing from [sourceSurfaceId] if dragged cross-bar.
void mergeBarPartOnSurface(
  WidgetRef ref, {
  required String targetSurfaceId,
  required String sourceId,
  required String targetId,
  String? sourceSurfaceId,
  int? sourceZoneIndex,
  int? sourcePartIndex,
}) {
  final cleanSrc = sourceId.trim();
  ensureRegisteredBarPartId(cleanSrc);
  if (!isBarPartGroupable(cleanSrc)) return;

  final srcSid =
      (sourceSurfaceId != null && sourceSurfaceId.trim().isNotEmpty)
      ? sourceSurfaceId.trim()
      : null;

  if (srcSid != null && srcSid != targetSurfaceId && srcSid != 'palette') {
    final srcLayout = readBarSurfaceLayout(ref, srcSid);
    final nextSrcZones =
        (sourceZoneIndex != null &&
                sourcePartIndex != null &&
                sourceZoneIndex >= 0 &&
                sourceZoneIndex < BarZones.count &&
                sourcePartIndex >= 0 &&
                sourcePartIndex < srcLayout.zones.zone(sourceZoneIndex).length &&
                srcLayout.zones.zone(sourceZoneIndex)[sourcePartIndex] == cleanSrc)
            ? srcLayout.zones.removedAt(sourceZoneIndex, sourcePartIndex)
            : srcLayout.zones.without(cleanSrc);
    commitBarSurfaceLayout(
      ref,
      srcSid,
      zones: nextSrcZones,
      capsuleGroups: removeBarPartFromCapsuleGroups(
        srcLayout.capsuleGroups,
        cleanSrc,
      ),
    );
  }

  final tgtLayout = readBarSurfaceLayout(ref, targetSurfaceId);
  final merged = mergeBarPartsIntoCapsuleGroup(
    start: tgtLayout.zones.start,
    center: tgtLayout.zones.center,
    end: tgtLayout.zones.end,
    capsuleGroups: tgtLayout.capsuleGroups,
    sourceId: cleanSrc,
    targetId: targetId,
    sourceZoneIndex: srcSid == targetSurfaceId ? sourceZoneIndex : null,
    sourcePartIndex: srcSid == targetSurfaceId ? sourcePartIndex : null,
  );
  if (merged.group == null) return;

  final nextZones = BarZones(
    start: merged.start,
    center: merged.center,
    end: merged.end,
    partOptions: tgtLayout.zones.partOptions,
  );
  commitBarSurfaceLayout(
    ref,
    targetSurfaceId,
    zones: nextZones,
    capsuleGroups: merged.capsuleGroups,
  );
}

/// Removes the bar part at `(zoneIndex, itemIndex)` from [surfaceId].
void removeBarPartAt(
  WidgetRef ref,
  String surfaceId, {
  required int zoneIndex,
  required int itemIndex,
  required String partId,
}) {
  final layout = readBarSurfaceLayout(ref, surfaceId);
  final nextZones = layout.zones.removedAt(zoneIndex, itemIndex);
  final stillExists = nextZones.contains(partId);
  final nextGroups = stillExists
      ? layout.capsuleGroups
      : removeBarPartFromCapsuleGroups(layout.capsuleGroups, partId);
  commitBarSurfaceLayout(
    ref,
    surfaceId,
    zones: nextZones,
    capsuleGroups: nextGroups,
  );
}

/// Upserts [group] on [surfaceId].
void upsertBarCapsuleGroupOnSurface(
  WidgetRef ref,
  String surfaceId,
  BarCapsuleGroupSpec group,
) {
  final curSettings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final inst = _seedBarInstanceConfig(surfaceId, curSettings);
  final nextGroups = upsertBarCapsuleGroup(inst.capsuleGroups, group);
  shellSurfaceInstances.upsert(inst.copyWith(capsuleGroups: nextGroups));
}

/// Ungroups [groupId] on [surfaceId] while keeping member widgets in place.
void ungroupBarCapsuleGroupOnSurface(
  WidgetRef ref,
  String surfaceId,
  String groupId,
) {
  final inst = shellSurfaceInstances.byId(surfaceId);
  if (inst == null) return;
  final nextGroups = ungroupBarCapsuleGroup(inst.capsuleGroups, groupId);
  shellSurfaceInstances.upsert(inst.copyWith(capsuleGroups: nextGroups));
}

/// Live-adjusts `lengthPercent` (`20..100`) on [surfaceId].
void updateBarLengthPercent(
  WidgetRef ref,
  String surfaceId,
  double lengthPercent,
) {
  final curSettings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final inst = _seedBarInstanceConfig(surfaceId, curSettings);
  final clamped = lengthPercent.clamp(20.0, 100.0).toDouble();
  shellSurfaceInstances.upsert(
    inst.copyWith(lengthPercent: () => clamped),
  );
}

Map<String, Object?> _cleanOptionOverrides(
  String partId,
  Map<String, Object?> nextValues,
) {
  final reg = kitParts[partId];
  final defaults = reg?.resolveOptions() ?? const <String, Object?>{};
  final overrides = <String, Object?>{};
  for (final entry in nextValues.entries) {
    if (!_optionMatch(entry.value, defaults[entry.key])) {
      overrides[entry.key] = entry.value;
    }
  }
  return overrides;
}

/// Persists compact option overrides for [partId]. Secondary Bar surfaces
/// (`surfaceId != null && !isPrimaryBarSurfaceId(surfaceId)`) write strictly
/// to [shellSurfaceInstances] without mutating global [barSettingsProvider].
void saveBarPartOptions(
  WidgetRef ref,
  String partId,
  Map<String, Object?> nextValues, {
  String? surfaceId,
}) {
  final overrides = _cleanOptionOverrides(partId, nextValues);
  final sid = surfaceId?.trim();
  if (sid != null && sid.isNotEmpty && !isPrimaryBarSurfaceId(sid)) {
    final curSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final inst = _seedBarInstanceConfig(sid, curSettings);
    final nextPartOpts = Map<String, Map<String, Object?>>.of(inst.partOptions);
    if (overrides.isEmpty) {
      nextPartOpts.remove(partId);
    } else {
      nextPartOpts[partId] = Map<String, Object?>.unmodifiable(overrides);
    }
    shellSurfaceInstances.upsert(inst.copyWith(partOptions: nextPartOpts));
    return;
  }

  ref.read(barSettingsProvider.notifier).save((cur) {
    final existingGestures = cur.partOptionsFor(partId)['gestures'];
    final nextMap = <String, Object?>{
      ...overrides,
      if (existingGestures != null && !overrides.containsKey('gestures'))
        'gestures': existingGestures,
    };
    return cur.withPartOptions(partId, nextMap);
  });
  if (sid != null && sid.isNotEmpty) {
    final existing = shellSurfaceInstances.byId(sid);
    if (existing != null && existing.partOptions.containsKey(partId)) {
      final nextPartOpts =
          Map<String, Map<String, Object?>>.of(existing.partOptions);
      if (overrides.isEmpty) {
        nextPartOpts.remove(partId);
      } else {
        nextPartOpts[partId] = Map<String, Object?>.unmodifiable(overrides);
      }
      shellSurfaceInstances.upsert(
        existing.copyWith(partOptions: nextPartOpts),
      );
    }
  }
}

/// Persists mouse & scroll gesture bindings for [partId]. Secondary Bar surfaces
/// write strictly to [shellSurfaceInstances.partGestures].
void saveBarPartGestures(
  WidgetRef ref,
  String partId,
  KitPartGestures gestures, {
  String? surfaceId,
}) {
  final sid = surfaceId?.trim();
  if (sid != null && sid.isNotEmpty && !isPrimaryBarSurfaceId(sid)) {
    final curSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final inst = _seedBarInstanceConfig(sid, curSettings);
    final nextPartGestures =
        Map<String, Map<String, Object?>>.of(inst.partGestures);
    if (gestures.hasAny) {
      nextPartGestures[partId] = Map<String, Object?>.unmodifiable(
        gestures.toJson(),
      );
    } else {
      nextPartGestures.remove(partId);
    }
    shellSurfaceInstances.upsert(
      inst.copyWith(partGestures: nextPartGestures),
    );
    return;
  }

  ref.read(barSettingsProvider.notifier).save((cur) {
    final nextMap = Map<String, Object?>.of(cur.partOptionsFor(partId));
    if (gestures.hasAny) {
      nextMap['gestures'] = gestures.toJson();
    } else {
      nextMap.remove('gestures');
    }
    return cur.withPartOptions(partId, nextMap);
  });
  if (sid != null && sid.isNotEmpty) {
    final existing = shellSurfaceInstances.byId(sid);
    if (existing != null && existing.partGestures.containsKey(partId)) {
      final nextPartGestures =
          Map<String, Map<String, Object?>>.of(existing.partGestures);
      if (gestures.hasAny) {
        nextPartGestures[partId] = Map<String, Object?>.unmodifiable(
          gestures.toJson(),
        );
      } else {
        nextPartGestures.remove(partId);
      }
      shellSurfaceInstances.upsert(
        existing.copyWith(partGestures: nextPartGestures),
      );
    }
  }
}

bool _optionMatch(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
  return a == b;
}

/// Human-readable display title for a Bar part ID.
String barPartDisplayLabel(String id, {required bool chinese}) {
  final statusItem = BarPart.statusItemOf(id);
  if (statusItem != null) {
    return switch (statusItem) {
      'tray' => chinese ? '系统托盘' : 'System Tray',
      'wifi' => 'Wi-Fi',
      'bluetooth' => chinese ? '蓝牙' : 'Bluetooth',
      'volume' => chinese ? '声音' : 'Sound',
      'display' => chinese ? '显示器' : 'Display',
      'battery' => chinese ? '电池' : 'Battery',
      'keyboard' => chinese ? '输入法' : 'Input Source',
      'focus' => chinese ? '专注模式' : 'Focus',
      'search' => chinese ? '搜索' : 'Search',
      'clipboard' => chinese ? '剪贴板(状态)' : 'Clipboard (Status)',
      'notifications' => chinese ? '通知' : 'Notifications',
      'controlcenter' => chinese ? '控制中心' : 'Control Centre',
      'settings' => chinese ? '设置按钮' : 'Settings',
      _ => statusItem,
    };
  }
  switch (id) {
    case BarPart.system:
      return chinese ? '系统菜单' : 'System Menu';
    case BarPart.workspaces:
      return chinese ? '工作区' : 'Workspaces';
    case BarPart.app:
      return chinese ? '应用名称' : 'Application Name';
    case BarPart.windowTitle:
      return chinese ? '窗口标题' : 'Window Title';
    case BarPart.taskbar:
      return chinese ? '任务栏' : 'Taskbar';
    case BarPart.island:
      return chinese ? '灵动岛' : 'Dynamic Island';
    case BarPart.clock:
      return chinese ? '时钟' : 'Clock';
    case BarPart.privacy:
      return chinese ? '隐私指示' : 'Privacy';
    case BarPart.caffeine:
      return chinese ? '防休眠' : 'Caffeine';
    case BarPart.vitals:
      return chinese ? '系统状态' : 'System Vitals';
    case BarPart.media:
      return chinese ? '正在播放' : 'Now Playing';
    case BarPart.spectrum:
      return chinese ? '音频频谱' : 'Audio Spectrum';
    case BarPart.clipboard:
      return chinese ? '剪贴板' : 'Clipboard';
    case BarPart.status:
      return chinese ? '状态图标组' : 'Status Items';
    case BarPart.spacer:
      return chinese ? '弹性空白' : 'Flex Spacer';
    case BarPart.fixedSpacer:
      return chinese ? '固定空白' : 'Fixed Spacer';
    case BarPart.separator:
      return chinese ? '分隔线' : 'Divider';
    case BarPart.gap:
      return chinese ? '间隔' : 'Gap';
  }
  final appShortcutId = BarPart.appShortcutOf(id);
  if (appShortcutId != null) {
    final seg = appShortcutId.replaceAll('.desktop', '').split('.').last;
    return seg.isEmpty ? appShortcutId : seg;
  }
  final reg = kitParts[id];
  if (reg?.label != null && reg!.label!.trim().isNotEmpty) {
    return reg.label!.trim();
  }
  return id;
}
