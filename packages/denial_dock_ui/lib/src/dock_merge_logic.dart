/// Pure-Dart 450ms dwell-to-merge state machine and DockAppGroup persistence
/// helpers, kept free of Flutter imports for standalone unit tests.
library;

import 'dart:async';

import 'package:denial_module_engine/kit_module_schema.dart';

import 'dock_settings.dart';

/// Tracks continuous pointer dwell within the center 48% of a Dock app icon or
/// existing [DockAppGroup] before activating drag-to-group merge (`450ms`).
class DockAppMergeDwellController {
  DockAppMergeDwellController({
    this.dwellDuration = defaultDwellDuration,
    DateTime Function()? clock,
    this.onChanged,
  }) : _clock = clock ?? DateTime.now;

  static const Duration defaultDwellDuration = Duration(milliseconds: 450);

  final Duration dwellDuration;
  final DateTime Function() _clock;
  final void Function()? onChanged;

  Timer? _timer;
  String? _candidateTargetId;
  String? _activeMergeTargetId;
  bool _targetIsGroup = false;
  DateTime? _candidateEnteredAt;

  String? get candidateTargetId => _candidateTargetId;
  String? get activeMergeTargetId => _activeMergeTargetId;
  bool get activeTargetIsGroup => _targetIsGroup;
  bool get isMergeActive => _activeMergeTargetId != null;

  /// Hit-tests [pointerMain] against [targets] keeping only targets whose
  /// center [centerFraction] (default 48% of `2 * half`) contains [pointerMain].
  static ({String id, bool isGroup})? hitTestCenterZone({
    required double pointerMain,
    required List<({String id, double center, double half, bool isGroup})>
    targets,
    String? excludeId,
    double centerFraction = 0.48,
  }) {
    if (!pointerMain.isFinite || targets.isEmpty) return null;
    final cleanFraction = centerFraction.clamp(0.1, 0.9);
    for (final target in targets) {
      if (target.id == excludeId || target.half <= 0) continue;
      final reach = target.half * cleanFraction;
      if ((pointerMain - target.center).abs() <= reach) {
        return (id: target.id, isGroup: target.isGroup);
      }
    }
    return null;
  }

  /// Updates the hovered center target (`null` cancels pending dwell/merge).
  /// Staying on the same [targetId] preserves the running 450ms timer.
  void updateHoverTarget({
    required String? targetId,
    required bool isGroup,
  }) {
    if (targetId == null || targetId.trim().isEmpty) {
      if (_candidateTargetId == null &&
          _activeMergeTargetId == null &&
          _timer == null) {
        return;
      }
      _timer?.cancel();
      _timer = null;
      _candidateTargetId = null;
      _activeMergeTargetId = null;
      _targetIsGroup = false;
      _candidateEnteredAt = null;
      onChanged?.call();
      return;
    }

    if (targetId == _candidateTargetId && _targetIsGroup == isGroup) {
      evaluateAtCurrentClock();
      return;
    }

    _timer?.cancel();
    _timer = null;
    _candidateTargetId = targetId;
    _activeMergeTargetId = null;
    _targetIsGroup = isGroup;
    _candidateEnteredAt = _clock();
    if (dwellDuration <= Duration.zero) {
      _activeMergeTargetId = targetId;
      onChanged?.call();
      return;
    }
    _timer = Timer(dwellDuration, _onDwellElapsed);
    onChanged?.call();
  }

  void _onDwellElapsed() {
    _timer = null;
    if (_candidateTargetId != null &&
        _activeMergeTargetId != _candidateTargetId) {
      _activeMergeTargetId = _candidateTargetId;
      onChanged?.call();
    }
  }

  /// Evaluates elapsed dwell against the injected clock (used both at drop time
  /// and in deterministic unit tests).
  bool evaluateAtCurrentClock() {
    if (_candidateTargetId == null || _candidateEnteredAt == null) {
      return false;
    }
    if (_activeMergeTargetId == _candidateTargetId) {
      return true;
    }
    if (_clock().difference(_candidateEnteredAt!) >= dwellDuration) {
      _timer?.cancel();
      _timer = null;
      _activeMergeTargetId = _candidateTargetId;
      onChanged?.call();
      return true;
    }
    return false;
  }

  void reset() => updateHoverTarget(targetId: null, isGroup: false);

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _candidateTargetId = null;
    _activeMergeTargetId = null;
    _candidateEnteredAt = null;
  }
}

/// Applies a completed dwell-merge drop of [dragged] onto [targetId] (either an
/// existing [DockAppGroup.id] or another pinned app's identity), deduplicating by
/// [appIdentity] and removing merged standalone pins cleanly.
DockSettings applyDockAppMergeToSettings(
  DockSettings cur, {
  required DockPin dragged,
  required String targetId,
  bool targetIsGroup = false,
  String? customGroupName,
}) {
  final draggedAppKey = appIdentity(dragged.appId);
  final draggedIdKey = appIdentity(dragged.id);
  final draggedCanonical = dragged.appId.trim().isNotEmpty
      ? dragged.appId.trim()
      : dragged.id.trim();
  if (draggedCanonical.isEmpty) return cur;

  DockAppGroup? existingGroup;
  for (final g in cur.appGroups) {
    if (g.id == targetId) {
      existingGroup = g;
      break;
    }
  }

  final List<DockPin> nextPinned = <DockPin>[
    for (final pin in cur.pinned)
      if (appIdentity(pin.appId) != draggedAppKey &&
          appIdentity(pin.id) != draggedAppKey &&
          appIdentity(pin.appId) != draggedIdKey)
        pin,
  ];

  if (targetIsGroup || existingGroup != null) {
    if (existingGroup == null) return cur;
    final alreadyInGroup = existingGroup.appIds.any(
      (id) => appIdentity(id) == draggedAppKey || appIdentity(id) == draggedIdKey,
    );
    final nextMembers = <String>[
      ...existingGroup.appIds,
      if (!alreadyInGroup) draggedCanonical,
    ];
    final updatedGroup = existingGroup.copyWith(
      appIds: List<String>.unmodifiable(nextMembers),
    );
    final cleanedGroups = <DockAppGroup>[
      for (final g in cur.appGroups)
        if (g.id == updatedGroup.id)
          updatedGroup
        else
          _groupWithoutApp(g, draggedAppKey, draggedIdKey),
    ];
    return cur.copyWith(
      pinned: List<DockPin>.unmodifiable(nextPinned),
      appGroups: List<DockAppGroup>.unmodifiable(cleanedGroups),
    );
  }

  final targetKey = appIdentity(targetId);
  if (targetKey == draggedAppKey || targetKey == draggedIdKey) {
    return cur;
  }

  DockPin? targetPin;
  for (final pin in cur.pinned) {
    if (appIdentity(pin.appId) == targetKey || appIdentity(pin.id) == targetKey) {
      targetPin = pin;
      break;
    }
  }
  final resolvedTarget = targetPin ??
      DockPin(id: targetId, appId: targetId, name: targetId.split('.').last);
  final targetCanonical = resolvedTarget.appId.trim().isNotEmpty
      ? resolvedTarget.appId.trim()
      : resolvedTarget.id.trim();

  final filteredPinned = <DockPin>[
    for (final pin in nextPinned)
      if (appIdentity(pin.appId) != appIdentity(resolvedTarget.appId) &&
          appIdentity(pin.id) != appIdentity(resolvedTarget.id))
        pin,
  ];

  final cleanedGroups = <DockAppGroup>[
    for (final g in cur.appGroups)
      _groupWithoutApps(g, <String>{
        draggedAppKey,
        draggedIdKey,
        appIdentity(resolvedTarget.appId),
        appIdentity(resolvedTarget.id),
      }),
  ].where((g) => g.appIds.isNotEmpty).toList();

  final takenIds = <String>{for (final g in cleanedGroups) g.id};
  final baseGroupId =
      'group_${appIdentity(resolvedTarget.appId)}_${draggedAppKey}';
  var candidateId = baseGroupId;
  var suffix = 2;
  while (takenIds.contains(candidateId)) {
    candidateId = '${baseGroupId}_$suffix';
    suffix++;
  }

  final rawName = (customGroupName != null && customGroupName.trim().isNotEmpty)
      ? customGroupName.trim()
      : '${resolvedTarget.name} / ${dragged.name}';
  final dedupedMembers = <String>[targetCanonical];
  if (!dedupedMembers.any((id) => appIdentity(id) == draggedAppKey)) {
    dedupedMembers.add(draggedCanonical);
  }

  cleanedGroups.add(
    DockAppGroup(
      id: candidateId,
      name: rawName,
      appIds: List<String>.unmodifiable(dedupedMembers),
    ),
  );

  return cur.copyWith(
    pinned: List<DockPin>.unmodifiable(filteredPinned),
    appGroups: List<DockAppGroup>.unmodifiable(cleanedGroups),
  );
}

DockAppGroup _groupWithoutApp(
  DockAppGroup group,
  String keyA,
  String keyB,
) => _groupWithoutApps(group, <String>{keyA, keyB});

DockAppGroup _groupWithoutApps(DockAppGroup group, Set<String> keys) =>
    group.copyWith(
      appIds: List<String>.unmodifiable(<String>[
        for (final id in group.appIds)
          if (!keys.contains(appIdentity(id))) id,
      ]),
    );

const Set<String> _dockEmbeddableBarParts = <String>{
  'system',
  'workspaces',
  'clock',
  'privacy',
  'caffeine',
  'vitals',
  'media',
  'spectrum',
  'clipboard',
  'status',
};

const Set<String> _dockStatusTiles = <String>{
  'tray',
  'wifi',
  'bluetooth',
  'volume',
  'display',
  'battery',
  'keyboard',
  'focus',
  'search',
  'clipboard',
  'notifications',
  'controlcenter',
  'settings',
};

/// Maps a [ShellDragPayload] (`barPart`, `ccTile`, or `dockWidget`) to an
/// embeddable Dock widget ID, or `null` if incompatible with Dock embedding.
String? mapDragPayloadToDockWidgetId(ShellDragPayload payload) {
  final raw = payload.id.trim();
  if (raw.isEmpty) return null;
  switch (payload.kind) {
    case ShellDragPayloadKind.barPart:
    case ShellDragPayloadKind.dockWidget:
      if (_dockEmbeddableBarParts.contains(raw) || raw.startsWith('status.')) {
        return raw;
      }
      if (!raw.startsWith('dock.') &&
          raw != 'spacer' &&
          raw != 'spacer.fixed' &&
          raw != 'separator' &&
          raw != 'gap' &&
          raw != 'island' &&
          raw != 'app' &&
          raw != 'windowTitle') {
        return raw;
      }
      return null;
    case ShellDragPayloadKind.ccTile:
      if (raw == 'media' || raw == 'caffeine' || raw == 'clipboard') {
        return raw;
      }
      if (raw == 'recording') return 'privacy';
      if (raw == 'sound') return 'status.volume';
      if (_dockStatusTiles.contains(raw)) return 'status.$raw';
      return null;
    default:
      return null;
  }
}

/// Converts a `launcherApp` drag payload into a pin-ready [DockPin].
DockPin dockPinFromLauncherPayload(ShellDragPayload payload) {
  final appId = (payload.extra['appId'] as String?)?.trim();
  final cleanAppId = (appId != null && appId.isNotEmpty) ? appId : payload.id.trim();
  return DockPin(
    id: payload.id.trim(),
    appId: cleanAppId,
    name: payload.label.trim().isNotEmpty
        ? payload.label.trim()
        : cleanAppId.split('.').last,
  );
}

/// Dissolves [groupId], restoring its member apps as standalone [DockPin]s.
DockSettings dissolveDockAppGroupToPins(
  DockSettings cur,
  String groupId, {
  Map<String, String> namesByAppId = const <String, String>{},
}) {
  final idx = cur.appGroups.indexWhere((g) => g.id == groupId);
  if (idx < 0) return cur;
  final group = cur.appGroups[idx];
  final nextPinned = <DockPin>[...cur.pinned];
  final existingKeys = <String>{
    for (final pin in nextPinned) appIdentity(pin.appId),
  };
  for (final raw in group.appIds) {
    final key = appIdentity(raw);
    if (!existingKeys.add(key)) continue;
    nextPinned.add(
      DockPin(
        id: raw,
        appId: raw,
        name: namesByAppId[raw] ?? namesByAppId[key] ?? raw.split('.').last,
      ),
    );
  }
  final nextGroups = <DockAppGroup>[
    for (final g in cur.appGroups)
      if (g.id != groupId) g,
  ];
  return cur.copyWith(
    pinned: List<DockPin>.unmodifiable(nextPinned),
    appGroups: List<DockAppGroup>.unmodifiable(nextGroups),
  );
}
