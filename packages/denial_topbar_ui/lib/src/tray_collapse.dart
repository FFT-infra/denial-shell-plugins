/// Pure-Dart selective collapse, tiering, ordering, and divider-shift rules
/// for menu bar system-tray and collapsible status items.
library;

/// Visibility tier of a single tray or collapsible status item.
enum TrayItemTier {
  /// Follows global `collapseItems` / frequency rules.
  auto,

  /// Explicitly pinned visible on the bar even when auto-collapse is active.
  shown,

  /// Placed in the primary collapsible overflow zone (`hidden`).
  hidden,

  /// Placed in the secondary overflow zone, revealed only on secondary action.
  alwaysHidden,

  /// Suppressed completely from both the bar and overflow surfaces.
  never;

  String get key => name;

  static TrayItemTier parse(
    Object? value, {
    TrayItemTier fallback = TrayItemTier.auto,
  }) => switch (value) {
    'auto' => TrayItemTier.auto,
    'shown' => TrayItemTier.shown,
    'hidden' => TrayItemTier.hidden,
    'alwaysHidden' => TrayItemTier.alwaysHidden,
    'never' => TrayItemTier.never,
    _ => fallback,
  };
}

/// Built-in status keys that must never be hidden or suppressed, so the user
/// can never strand overflow controls or Control Centre out of reach.
const Set<String> trayNonCollapsibleKeys = <String>{
  'status.controlcenter',
  'status.tray',
};

/// Whether [key] is protected from collapsing or hiding.
bool isTrayNonCollapsibleKey(String key) => trayNonCollapsibleKeys.contains(key);

/// Result of partitioning ordered tray and collapsible status item keys into
/// their active display buckets.
class TrayPartitionResult {
  const TrayPartitionResult({
    required this.shown,
    required this.hidden,
    required this.alwaysHidden,
    required this.never,
  });

  final List<String> shown;
  final List<String> hidden;
  final List<String> alwaysHidden;
  final List<String> never;

  bool get hasHidden => hidden.isNotEmpty;
  bool get hasAlwaysHidden => alwaysHidden.isNotEmpty;
  bool get hasCollapsed => hidden.isNotEmpty || alwaysHidden.isNotEmpty;
}

/// Immutable snapshot of updated tray ordering and tier rule sets returned by
/// mutation helpers.
class TrayRulesUpdate {
  const TrayRulesUpdate({
    required this.order,
    required this.shown,
    required this.hidden,
    required this.alwaysHidden,
    required this.never,
  });

  final List<String> order;
  final Set<String> shown;
  final Set<String> hidden;
  final Set<String> alwaysHidden;
  final Set<String> never;
}

List<String> _dedupeOrder(List<String> keys) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in keys) {
    final key = raw.trim();
    if (key.isEmpty || !seen.add(key)) continue;
    result.add(key);
  }
  return List<String>.unmodifiable(result);
}

List<String> _mergeOrder(
  List<String> itemKeys,
  List<String> customOrder,
) {
  final available = <String>[];
  final seenAvailable = <String>{};
  for (final raw in itemKeys) {
    final key = raw.trim();
    if (key.isEmpty || !seenAvailable.add(key)) continue;
    available.add(key);
  }
  final availableSet = available.toSet();
  final ordered = <String>[];
  final emitted = <String>{};
  for (final raw in customOrder) {
    final key = raw.trim();
    if (key.isEmpty || !availableSet.contains(key) || !emitted.add(key)) {
      continue;
    }
    ordered.add(key);
  }
  for (final key in available) {
    if (emitted.add(key)) ordered.add(key);
  }
  return ordered;
}

/// Returns the explicit configured tier for [key], or [TrayItemTier.auto] if
/// it follows global rules. Protected keys always return [TrayItemTier.shown].
TrayItemTier effectiveTrayItemTier(
  String key, {
  required Set<String> shownPins,
  required Set<String> hiddenSet,
  required Set<String> alwaysHiddenSet,
  required Set<String> neverSet,
}) {
  if (trayNonCollapsibleKeys.contains(key)) return TrayItemTier.shown;
  if (neverSet.contains(key)) return TrayItemTier.never;
  if (shownPins.contains(key)) return TrayItemTier.shown;
  if (alwaysHiddenSet.contains(key)) return TrayItemTier.alwaysHidden;
  if (hiddenSet.contains(key)) return TrayItemTier.hidden;
  return TrayItemTier.auto;
}

/// Partitions [itemKeys] (SNI tray keys and/or `'status.<id>'` built-in keys)
/// into `shown`, `hidden`, `alwaysHidden`, and `never` buckets.
///
/// Ordering applies [customOrder] first and appends any remaining items from
/// [itemKeys] stably. Items in [trayNonCollapsibleKeys] always remain in
/// `shown`. Explicit [shownPins] stay in `shown` even when [collapseItems] or
/// [autoHideByFreq] is enabled.
TrayPartitionResult partitionCollapsibleItems({
  required List<String> itemKeys,
  required bool collapseItems,
  required Set<String> shownPins,
  required Set<String> hiddenSet,
  required Set<String> alwaysHiddenSet,
  required Set<String> neverSet,
  required List<String> customOrder,
  bool enableAlwaysHidden = true,
  bool autoHideByFreq = false,
  Map<String, int> usageCounts = const <String, int>{},
  int freqThreshold = 3,
}) {
  final ordered = _mergeOrder(itemKeys, customOrder);
  final shown = <String>[];
  final hidden = <String>[];
  final alwaysHidden = <String>[];
  final never = <String>[];

  for (final key in ordered) {
    if (trayNonCollapsibleKeys.contains(key)) {
      shown.add(key);
      continue;
    }
    if (neverSet.contains(key)) {
      never.add(key);
      continue;
    }
    if (shownPins.contains(key)) {
      shown.add(key);
      continue;
    }
    if (alwaysHiddenSet.contains(key)) {
      if (enableAlwaysHidden) {
        alwaysHidden.add(key);
      } else {
        hidden.add(key);
      }
      continue;
    }
    if (hiddenSet.contains(key)) {
      hidden.add(key);
      continue;
    }
    final isBuiltinStatus = key.startsWith('status.');
    final lowUsage = autoHideByFreq && (usageCounts[key] ?? 0) < freqThreshold;
    if (!isBuiltinStatus && (collapseItems || lowUsage)) {
      hidden.add(key);
    } else {
      shown.add(key);
    }
  }

  return TrayPartitionResult(
    shown: List<String>.unmodifiable(shown),
    hidden: List<String>.unmodifiable(hidden),
    alwaysHidden: List<String>.unmodifiable(alwaysHidden),
    never: List<String>.unmodifiable(never),
  );
}

/// Moves [key] cleanly into [tier], ensuring tier sets remain mutually
/// exclusive and protected [trayNonCollapsibleKeys] are never hidden/removed.
TrayRulesUpdate setTrayItemTier({
  required String key,
  required TrayItemTier tier,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) {
  final trimmed = key.trim();
  final nextShown = Set<String>.of(shown)..remove(trimmed);
  final nextHidden = Set<String>.of(hidden)..remove(trimmed);
  final nextAlwaysHidden = Set<String>.of(alwaysHidden)..remove(trimmed);
  final nextNever = Set<String>.of(never)..remove(trimmed);

  if (trimmed.isNotEmpty) {
    final effectiveTier =
        trayNonCollapsibleKeys.contains(trimmed) &&
            tier != TrayItemTier.auto &&
            tier != TrayItemTier.shown
        ? TrayItemTier.shown
        : tier;
    switch (effectiveTier) {
      case TrayItemTier.auto:
        break;
      case TrayItemTier.shown:
        nextShown.add(trimmed);
      case TrayItemTier.hidden:
        nextHidden.add(trimmed);
      case TrayItemTier.alwaysHidden:
        nextAlwaysHidden.add(trimmed);
      case TrayItemTier.never:
        nextNever.add(trimmed);
    }
  }

  return TrayRulesUpdate(
    order: _dedupeOrder(order),
    shown: Set<String>.unmodifiable(nextShown),
    hidden: Set<String>.unmodifiable(nextHidden),
    alwaysHidden: Set<String>.unmodifiable(nextAlwaysHidden),
    never: Set<String>.unmodifiable(nextNever),
  );
}

/// Reorders [key] to [targetIndex] within the combined item sequence (using
/// [order] merged with optional [currentKeys]) and optionally moves it to
/// [targetTier].
TrayRulesUpdate reorderTrayItem({
  required String key,
  required int targetIndex,
  TrayItemTier? targetTier,
  List<String> currentKeys = const <String>[],
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) {
  final trimmed = key.trim();
  final baseOrder = currentKeys.isEmpty
      ? _dedupeOrder(order)
      : _mergeOrder(<String>[...order, ...currentKeys], order);
  final mutableOrder = List<String>.of(baseOrder);
  if (trimmed.isNotEmpty) {
    mutableOrder.remove(trimmed);
    final clampedIndex = targetIndex.clamp(0, mutableOrder.length);
    mutableOrder.insert(clampedIndex, trimmed);
  }

  if (targetTier == null || trimmed.isEmpty) {
    return TrayRulesUpdate(
      order: List<String>.unmodifiable(mutableOrder),
      shown: Set<String>.unmodifiable(shown),
      hidden: Set<String>.unmodifiable(hidden),
      alwaysHidden: Set<String>.unmodifiable(alwaysHidden),
      never: Set<String>.unmodifiable(never),
    );
  }

  return setTrayItemTier(
    key: trimmed,
    tier: targetTier,
    order: mutableOrder,
    shown: shown,
    hidden: hidden,
    alwaysHidden: alwaysHidden,
    never: never,
  );
}

/// Shifts a boundary between two adjacent ordered buckets ([leftKeys] |
/// [rightKeys]) by [delta] item slots:
/// - `delta > 0` moves leading items of [rightKeys] leftwards into [leftTier].
/// - `delta < 0` moves trailing items of [leftKeys] rightwards into [rightTier].
TrayRulesUpdate _shiftSectionBoundary({
  required int delta,
  required List<String> leftKeys,
  required List<String> rightKeys,
  required TrayItemTier leftTier,
  required TrayItemTier rightTier,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) {
  var nextShown = Set<String>.of(shown);
  var nextHidden = Set<String>.of(hidden);
  var nextAlwaysHidden = Set<String>.of(alwaysHidden);
  var nextNever = Set<String>.of(never);
  final workingLeft = List<String>.of(leftKeys);
  final workingRight = List<String>.of(rightKeys);

  var workingOrder = _mergeOrder(
    <String>[...workingLeft, ...workingRight, ...order],
    order,
  );

  void applyMove(String key, TrayItemTier target) {
    final updated = setTrayItemTier(
      key: key,
      tier: target,
      order: workingOrder,
      shown: nextShown,
      hidden: nextHidden,
      alwaysHidden: nextAlwaysHidden,
      never: nextNever,
    );
    nextShown = Set<String>.of(updated.shown);
    nextHidden = Set<String>.of(updated.hidden);
    nextAlwaysHidden = Set<String>.of(updated.alwaysHidden);
    nextNever = Set<String>.of(updated.never);
  }

  if (delta > 0) {
    for (var step = 0; step < delta; step++) {
      final idx = workingRight.indexWhere(
        (key) => !trayNonCollapsibleKeys.contains(key),
      );
      if (idx < 0) break;
      final moved = workingRight.removeAt(idx);
      workingLeft.add(moved);
      applyMove(moved, leftTier);
    }
  } else if (delta < 0) {
    for (var step = 0; step < -delta; step++) {
      final idx = workingLeft.lastIndexWhere(
        (key) => !trayNonCollapsibleKeys.contains(key),
      );
      if (idx < 0) break;
      final moved = workingLeft.removeAt(idx);
      workingRight.insert(0, moved);
      applyMove(moved, rightTier);
    }
  }

  workingOrder = _mergeOrder(
    <String>[...workingLeft, ...workingRight, ...workingOrder],
    <String>[...workingLeft, ...workingRight, ...workingOrder],
  );

  return TrayRulesUpdate(
    order: List<String>.unmodifiable(workingOrder),
    shown: Set<String>.unmodifiable(nextShown),
    hidden: Set<String>.unmodifiable(nextHidden),
    alwaysHidden: Set<String>.unmodifiable(nextAlwaysHidden),
    never: Set<String>.unmodifiable(nextNever),
  );
}

/// Shifts the `[hidden] | [shown]` divider by [delta] item slots:
/// - `delta > 0` moves boundary items from the start of [shownKeys] into
///   `hidden` (skipping [trayNonCollapsibleKeys]).
/// - `delta < 0` moves boundary items from the end of [hiddenKeys] into
///   `shown` (pinned so they remain visible even under auto-collapse).
TrayRulesUpdate shiftTrayDivider({
  required int delta,
  required List<String> shownKeys,
  required List<String> hiddenKeys,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) => _shiftSectionBoundary(
  delta: delta,
  leftKeys: hiddenKeys,
  rightKeys: shownKeys,
  leftTier: TrayItemTier.hidden,
  rightTier: TrayItemTier.shown,
  order: order,
  shown: shown,
  hidden: hidden,
  alwaysHidden: alwaysHidden,
  never: never,
);

/// Shifts the `[alwaysHidden] | [hidden]` divider by [delta] item slots:
/// - `delta > 0` moves leading items from [hiddenKeys] into `alwaysHidden`.
/// - `delta < 0` moves trailing items from [alwaysHiddenKeys] into `hidden`.
TrayRulesUpdate shiftTrayAlwaysHiddenDivider({
  required int delta,
  required List<String> alwaysHiddenKeys,
  required List<String> hiddenKeys,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) => _shiftSectionBoundary(
  delta: delta,
  leftKeys: alwaysHiddenKeys,
  rightKeys: hiddenKeys,
  leftTier: TrayItemTier.alwaysHidden,
  rightTier: TrayItemTier.hidden,
  order: order,
  shown: shown,
  hidden: hidden,
  alwaysHidden: alwaysHidden,
  never: never,
);

/// Sorts the items currently in [sectionKeys] alphabetically using
/// [labelForKey] while leaving all other keys in [order] untouched at their
/// relative slots.
List<String> sortTraySectionAlphabetically({
  required List<String> sectionKeys,
  required List<String> order,
  required List<String> allKnownKeys,
  required String Function(String key) labelForKey,
}) {
  final merged = _mergeOrder(<String>[...order, ...allKnownKeys], order);
  final targetSet = sectionKeys.toSet();
  if (targetSet.length < 2) return merged;
  final sorted = List<String>.of(sectionKeys)
    ..sort((a, b) => labelForKey(a).toLowerCase().compareTo(labelForKey(b).toLowerCase()));
  var cursor = 0;
  return List<String>.unmodifiable(<String>[
    for (final key in merged)
      if (targetSet.contains(key) && cursor < sorted.length)
        sorted[cursor++]
      else
        key,
  ]);
}
