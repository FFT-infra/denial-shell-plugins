/// Pure-Dart state machine and 3D perspective geometry for built-in macOS
/// Stage Manager, informed by `gnome-stage-manager` (`extension.js` bell-curve
/// hover magnification, Y-axis perspective tilt, proportional multi-window
/// fan-out, workspace isolation, auto-swap single-stage focus, and overlap
/// auto-hide).
///
/// Zero Flutter imports so it can be unit-tested under standalone `dart`.
library;

import 'dart:math' as math;

/// Immutable window snapshot consumed by [StageManagerEngine].
class StageWindowSnapshot {
  const StageWindowSnapshot({
    required this.windowId,
    required this.objectId,
    required this.appId,
    required this.title,
    required this.monitorId,
    required this.minimized,
    required this.isUserApp,
    this.workspaceId = 1,
    this.active = false,
    this.left = 0,
    this.top = 0,
    this.width = 0,
    this.height = 0,
  });

  final int windowId;
  final int objectId;
  final String appId;
  final String title;
  final int monitorId;
  final int workspaceId;
  final bool minimized;
  final bool isUserApp;
  final bool active;
  final double left;
  final double top;
  final double width;
  final double height;

  bool get hasGeometry => width > 1 && height > 1;
  double get right => left + width;
  double get bottom => top + height;
}

/// One grouped Stage Manager pile (single app or custom multi-app workspace).
class StageGroupCard {
  const StageGroupCard({
    required this.groupKey,
    required this.primaryAppId,
    required this.appIds,
    required this.windows,
    required this.isCustomMultiApp,
    required this.isActiveStage,
  });

  final String groupKey;
  final String primaryAppId;
  final List<String> appIds;
  final List<StageWindowSnapshot> windows;
  final bool isCustomMultiApp;
  final bool isActiveStage;

  String localizedTitle({required bool zh}) {
    if (isCustomMultiApp) {
      return zh ? '${appIds.length} 个应用工作组' : '${appIds.length} Apps';
    }
    if (windows.isEmpty) return primaryAppId;
    final firstTitle = windows.first.title.trim();
    return firstTitle.isNotEmpty ? firstTitle : primaryAppId;
  }

  String get displayTitle => localizedTitle(zh: false);
}

/// Layout and 3D perspective metrics derived from `gnome-stage-manager`.
class StageCardMetrics {
  const StageCardMetrics({
    required this.panelWidth,
    required this.thumbWidth,
    required this.thumbHeight,
    required this.iconSize,
    required this.cardGap,
  });

  final double panelWidth;
  final double thumbWidth;
  final double thumbHeight;
  final double iconSize;
  final double cardGap;

  static const int maxStackLayers = 3;
  static const double bellSigma = 0.9;

  /// Matches `gnome-stage-manager`'s 22-degree default Y-axis perspective tilt.
  static const double baseTiltDegrees = 22.0;
  static const double _stackHRatio = 14.0 / 170.0;
  static const double _stackVRatio = 4.0 / 170.0;

  static StageCardMetrics forSizeMode(String mode) => switch (mode) {
    'compact' => const StageCardMetrics(
      panelWidth: 152,
      thumbWidth: 112,
      thumbHeight: 72,
      iconSize: 22,
      cardGap: 10,
    ),
    'large' => const StageCardMetrics(
      panelWidth: 214,
      thumbWidth: 164,
      thumbHeight: 106,
      iconSize: 28,
      cardGap: 14,
    ),
    _ => const StageCardMetrics(
      panelWidth: 182,
      thumbWidth: 138,
      thumbHeight: 88,
      iconSize: 25,
      cardGap: 12,
    ),
  };

  /// Gaussian bell-curve factor (`0..1`) centered on the hovered card index.
  static double bellCurveFactor(int cardIndex, int? hoveredIndex) {
    if (hoveredIndex == null) return 0.0;
    final d = (cardIndex - hoveredIndex).abs().toDouble();
    return math.exp(-(d * d) / (2.0 * bellSigma * bellSigma));
  }

  /// Scale factor for card [cardIndex] given optional [hoveredIndex].
  static double cardScale(
    int cardIndex,
    int? hoveredIndex, {
    double baseScale = 0.89,
  }) {
    final f = bellCurveFactor(cardIndex, hoveredIndex);
    return baseScale + (1.0 - baseScale) * f;
  }

  /// Y-axis rotation in radians leaning toward screen center; flattens on hover.
  static double tiltRadians({
    required String side,
    required bool perspective3d,
    required bool hovered,
  }) {
    if (!perspective3d) return 0.0;
    final deg = hovered ? 3.5 : baseTiltDegrees;
    final sign = side == 'right' ? 1.0 : -1.0;
    return sign * deg * math.pi / 180.0;
  }

  /// Proportional horizontal/vertical fan-out step for stacked windows in a
  /// multi-window pile (`layerIndex` `0` = frontmost window).
  ({double dx, double dy}) stackOffset(int layerIndex) {
    final clamped = layerIndex.clamp(0, maxStackLayers - 1);
    return (
      dx: clamped * thumbWidth * _stackHRatio,
      dy: -clamped * thumbWidth * _stackVRatio,
    );
  }
}

/// Swap plan returned when switching to, merging, or auto-swapping a stage.
class StageSwapPlan {
  const StageSwapPlan({
    this.activateObjectIds = const <int>[],
    this.minimizeWindowIds = const <int>[],
  });

  final List<int> activateObjectIds;
  final List<int> minimizeWindowIds;

  bool get isEmpty => activateObjectIds.isEmpty && minimizeWindowIds.isEmpty;
}

/// Core pure-Dart Stage Manager grouping, MRU recency, multi-app merge,
/// workspace isolation, auto-swap focus enforcement, and overlap avoidance.
class StageManagerEngine {
  StageManagerEngine({Map<String, String>? initialCustomGroups})
    : _customGroups = <String, String>{...?initialCustomGroups} {
    _syncNextSeq();
  }

  final Map<String, String> _customGroups;
  final List<String> _recency = <String>[];
  int _nextCustomGroupSeq = 1;

  Map<String, String> get customGroups =>
      Map<String, String>.unmodifiable(_customGroups);

  List<String> get recency => List<String>.unmodifiable(_recency);

  static String normalizeAppId(String appId) => appId.trim().toLowerCase();

  void _syncNextSeq() {
    var maxSeq = _nextCustomGroupSeq - 1;
    final re = RegExp(r'^group:(\d+)_');
    for (final v in _customGroups.values) {
      final m = re.firstMatch(v);
      if (m != null) {
        final n = int.tryParse(m.group(1) ?? '');
        if (n != null && n > maxSeq) maxSeq = n;
      }
    }
    _nextCustomGroupSeq = maxSeq + 1;
  }

  void replaceCustomGroups(Map<String, String> next) {
    _customGroups
      ..clear()
      ..addAll(next);
    _syncNextSeq();
  }

  /// Resolves the canonical group key for [appId].
  String groupKeyForApp(String appId) {
    final norm = normalizeAppId(appId);
    final merged = _customGroups[norm];
    if (merged != null && merged.isNotEmpty) return merged;
    return 'app:$norm';
  }

  void touchRecency(String groupKey) {
    _recency.remove(groupKey);
    _recency.insert(0, groupKey);
    if (_recency.length > 48) {
      _recency.removeRange(48, _recency.length);
    }
  }

  static bool _matchesScope(
    StageWindowSnapshot w,
    int monitorId,
    int? workspaceId,
  ) =>
      w.isUserApp &&
      w.monitorId == monitorId &&
      (workspaceId == null ||
          w.workspaceId == workspaceId ||
          (w.minimized && w.workspaceId <= 0));

  /// Pure query building the active main-stage group and up to
  /// [maxSidebarGroups] MRU-ordered sidebar piles for [monitorId] (and optional
  /// [workspaceId]). Does not mutate engine state.
  ({StageGroupCard? activeStage, List<StageGroupCard> sidebarGroups})
  buildGroups({
    required int monitorId,
    required List<StageWindowSnapshot> windows,
    int? workspaceId,
    int maxSidebarGroups = 6,
  }) {
    final grouped = <String, List<StageWindowSnapshot>>{};
    String? activeKey;

    for (final w in windows) {
      if (!_matchesScope(w, monitorId, workspaceId)) continue;
      final key = groupKeyForApp(w.appId);
      grouped.putIfAbsent(key, () => <StageWindowSnapshot>[]).add(w);
      if (!w.minimized && w.active) {
        activeKey = key;
      }
    }

    if (activeKey == null) {
      for (final entry in grouped.entries) {
        if (entry.value.any((w) => !w.minimized)) {
          activeKey = entry.key;
          break;
        }
      }
    }

    StageGroupCard makeCard(String key, List<StageWindowSnapshot> list) {
      final seenApps = <String>[];
      final seenNorm = <String>{};
      for (final w in list) {
        final norm = normalizeAppId(w.appId);
        if (seenNorm.add(norm)) seenApps.add(w.appId);
      }
      final sorted = List<StageWindowSnapshot>.of(list)
        ..sort((a, b) {
          if (a.active != b.active) return a.active ? -1 : 1;
          if (a.minimized != b.minimized) return a.minimized ? 1 : -1;
          return a.windowId.compareTo(b.windowId);
        });
      return StageGroupCard(
        groupKey: key,
        primaryAppId: seenApps.isNotEmpty ? seenApps.first : '',
        appIds: seenApps,
        windows: sorted,
        isCustomMultiApp: key.startsWith('group:') && seenApps.length > 1,
        isActiveStage: key == activeKey,
      );
    }

    StageGroupCard? activeCard;
    final sidebar = <StageGroupCard>[];
    for (final entry in grouped.entries) {
      final card = makeCard(entry.key, entry.value);
      if (card.isActiveStage) {
        activeCard = card;
      } else {
        sidebar.add(card);
      }
    }

    int recencyRank(String key) {
      final idx = _recency.indexOf(key);
      return idx < 0 ? 10000 : idx;
    }

    sidebar.sort((a, b) {
      final ra = recencyRank(a.groupKey);
      final rb = recencyRank(b.groupKey);
      if (ra != rb) return ra.compareTo(rb);
      return a.primaryAppId.compareTo(b.primaryAppId);
    });

    final capped = sidebar.length > maxSidebarGroups
        ? sidebar.sublist(0, maxSidebarGroups)
        : sidebar;

    return (activeStage: activeCard, sidebarGroups: capped);
  }

  /// Plans automatic single-stage enforcement when focus moves externally
  /// (e.g. via Dock, Spotlight, Launchpad, or Alt+Tab) to [focusedObjectId].
  /// Parks all other visible windows on the same monitor & workspace that do
  /// not belong to the focused window's group.
  StageSwapPlan planAutoSwapForFocus({
    required int monitorId,
    required int focusedObjectId,
    required List<StageWindowSnapshot> windows,
    int? workspaceId,
  }) {
    StageWindowSnapshot? focused;
    for (final w in windows) {
      if (w.objectId == focusedObjectId &&
          _matchesScope(w, monitorId, workspaceId) &&
          !w.minimized) {
        focused = w;
        break;
      }
    }
    if (focused == null) return const StageSwapPlan();

    final focusedKey = groupKeyForApp(focused.appId);
    touchRecency(focusedKey);
    final minimize = <int>[];
    for (final w in windows) {
      if (!_matchesScope(w, monitorId, workspaceId) || w.minimized) continue;
      if (groupKeyForApp(w.appId) != focusedKey) {
        minimize.add(w.windowId);
      }
    }
    return StageSwapPlan(minimizeWindowIds: minimize);
  }

  /// Plans switching the main stage on [monitorId] to [targetGroupKey]:
  /// activates every window in [targetGroupKey] and minimizes all other visible
  /// user windows on [monitorId] (within [workspaceId] when specified).
  StageSwapPlan planSwitchToGroup({
    required int monitorId,
    required String targetGroupKey,
    required List<StageWindowSnapshot> windows,
    int? workspaceId,
  }) {
    final activate = <int>[];
    final minimize = <int>[];
    for (final w in windows) {
      if (!_matchesScope(w, monitorId, workspaceId)) continue;
      final key = groupKeyForApp(w.appId);
      if (key == targetGroupKey) {
        activate.add(w.objectId);
      } else if (!w.minimized) {
        minimize.add(w.windowId);
      }
    }
    if (activate.isNotEmpty) {
      touchRecency(targetGroupKey);
    }
    return StageSwapPlan(
      activateObjectIds: activate,
      minimizeWindowIds: minimize,
    );
  }

  /// Merges [sourceGroupKey] into the currently active stage on [monitorId],
  /// forming a persistent multi-app workspace group, and returns windows to
  /// bring onto the stage without minimizing the current stage.
  StageSwapPlan planMergeIntoActiveStage({
    required int monitorId,
    required String sourceGroupKey,
    required List<StageWindowSnapshot> windows,
    int? workspaceId,
  }) {
    final snapshot = buildGroups(
      monitorId: monitorId,
      workspaceId: workspaceId,
      windows: windows,
    );
    final active = snapshot.activeStage;
    if (active == null || active.groupKey == sourceGroupKey) {
      return planSwitchToGroup(
        monitorId: monitorId,
        workspaceId: workspaceId,
        targetGroupKey: sourceGroupKey,
        windows: windows,
      );
    }
    StageGroupCard? source;
    for (final card in snapshot.sidebarGroups) {
      if (card.groupKey == sourceGroupKey) {
        source = card;
        break;
      }
    }
    if (source == null) return const StageSwapPlan();

    final mergedKey = active.groupKey.startsWith('group:')
        ? active.groupKey
        : 'group:${_nextCustomGroupSeq++}_${normalizeAppId(active.primaryAppId)}';

    for (final appId in <String>[...active.appIds, ...source.appIds]) {
      _customGroups[normalizeAppId(appId)] = mergedKey;
    }
    touchRecency(mergedKey);
    return StageSwapPlan(
      activateObjectIds: <int>[for (final w in source.windows) w.objectId],
    );
  }

  /// Splits a custom multi-app group back into independent per-app groups.
  bool splitGroup(String groupKey) {
    final keysToRemove = <String>[
      for (final e in _customGroups.entries)
        if (e.value == groupKey) e.key,
    ];
    if (keysToRemove.isEmpty) return false;
    for (final k in keysToRemove) {
      _customGroups.remove(k);
    }
    return true;
  }

  /// Removes one [appId] from any custom multi-app workspace group. If only one
  /// app remains in that custom group, dissolves the group cleanly.
  bool removeAppFromCustomGroup(String appId) {
    final norm = normalizeAppId(appId);
    final groupKey = _customGroups.remove(norm);
    if (groupKey == null) return false;
    final remaining = _customGroups.entries
        .where((e) => e.value == groupKey)
        .map((e) => e.key)
        .toList();
    if (remaining.length <= 1) {
      for (final r in remaining) {
        _customGroups.remove(r);
      }
    }
    return true;
  }

  /// Minimizes all visible windows in the active stage on [monitorId] (scoped
  /// to [workspaceId] when provided).
  StageSwapPlan planParkActiveStage({
    required int monitorId,
    required List<StageWindowSnapshot> windows,
    int? workspaceId,
  }) {
    final minimize = <int>[
      for (final w in windows)
        if (_matchesScope(w, monitorId, workspaceId) && !w.minimized)
          w.windowId,
    ];
    return StageSwapPlan(minimizeWindowIds: minimize);
  }

  /// Returns `true` when any visible user window on [monitorId] (and optional
  /// [workspaceId]) overlaps the Stage Manager sidebar bounding rectangle.
  static bool isSidebarCovered({
    required int monitorId,
    required List<StageWindowSnapshot> windows,
    required double sidebarLeft,
    required double sidebarTop,
    required double sidebarWidth,
    required double sidebarHeight,
    int? workspaceId,
  }) {
    final sRight = sidebarLeft + sidebarWidth;
    final sBottom = sidebarTop + sidebarHeight;
    for (final w in windows) {
      if (!_matchesScope(w, monitorId, workspaceId) ||
          w.minimized ||
          !w.hasGeometry) {
        continue;
      }
      final overlapsX = w.left < sRight && w.right > sidebarLeft;
      final overlapsY = w.top < sBottom && w.bottom > sidebarTop;
      if (overlapsX && overlapsY) return true;
    }
    return false;
  }
}
