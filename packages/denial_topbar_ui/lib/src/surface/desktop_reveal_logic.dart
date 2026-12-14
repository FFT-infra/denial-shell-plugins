/// Pure-Dart state machine for macOS-style "Click Wallpaper to Reveal Desktop".
///
/// Tracks which windows were hidden by a desktop-reveal click per monitor so
/// clicking empty wallpaper a second time restores that exact window set.
class DesktopRevealWindow {
  const DesktopRevealWindow({
    required this.windowId,
    required this.objectId,
    required this.monitorId,
    required this.minimized,
    required this.isUserApp,
  });

  final int windowId;
  final int objectId;
  final int monitorId;
  final bool minimized;
  final bool isUserApp;
}

enum DesktopRevealActionKind { none, hide, restore }

class DesktopRevealPlan {
  const DesktopRevealPlan({
    required this.kind,
    this.windowIds = const <int>[],
    this.objectIds = const <int>[],
  });

  static const DesktopRevealPlan none = DesktopRevealPlan(
    kind: DesktopRevealActionKind.none,
  );

  final DesktopRevealActionKind kind;
  final List<int> windowIds;
  final List<int> objectIds;
}

/// Click-wallpaper reveal mode values persisted in `kitStore`.
abstract final class DesktopRevealMode {
  static const String off = 'off';
  static const String singleClick = 'single';
  static const String doubleClick = 'double';

  static String normalize(Object? raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    return switch (value) {
      off => off,
      doubleClick => doubleClick,
      singleClick => singleClick,
      _ => singleClick,
    };
  }
}

/// Stateful per-monitor tracker for desktop reveal toggle.
class DesktopRevealTracker {
  final Map<int, List<int>> _hiddenObjectIdsByMonitor = <int, List<int>>{};

  /// Returns whether [monitorId] currently holds a remembered revealed set.
  bool isRevealed(int monitorId) =>
      (_hiddenObjectIdsByMonitor[monitorId]?.isNotEmpty ?? false);

  /// Clears stored reveal memory for [monitorId], or all monitors when null.
  void clear([int? monitorId]) {
    if (monitorId == null) {
      _hiddenObjectIdsByMonitor.clear();
    } else {
      _hiddenObjectIdsByMonitor.remove(monitorId);
    }
  }

  /// Computes the next action (hide visible windows, restore previously hidden
  /// windows, or do nothing) for [monitorId].
  DesktopRevealPlan toggle({
    required int monitorId,
    required List<DesktopRevealWindow> windows,
  }) {
    final onMonitor = <DesktopRevealWindow>[
      for (final w in windows)
        if (w.isUserApp && w.monitorId == monitorId) w,
    ];
    final visible = <DesktopRevealWindow>[
      for (final w in onMonitor)
        if (!w.minimized) w,
    ];

    // If any user windows are currently visible on this monitor, hide them all
    // and remember their object IDs for the next toggle click.
    if (visible.isNotEmpty) {
      _hiddenObjectIdsByMonitor[monitorId] = <int>[
        for (final w in visible) w.objectId,
      ];
      return DesktopRevealPlan(
        kind: DesktopRevealActionKind.hide,
        windowIds: <int>[for (final w in visible) w.windowId],
        objectIds: <int>[for (final w in visible) w.objectId],
      );
    }

    // Otherwise restore whichever remembered windows are still open and minimized.
    final remembered = _hiddenObjectIdsByMonitor.remove(monitorId);
    if (remembered == null || remembered.isEmpty) {
      return DesktopRevealPlan.none;
    }
    final byObjectId = <int, DesktopRevealWindow>{
      for (final w in onMonitor) w.objectId: w,
    };
    final toRestoreWin = <int>[];
    final toRestoreObj = <int>[];
    for (final objId in remembered) {
      final w = byObjectId[objId];
      if (w != null && w.minimized) {
        toRestoreWin.add(w.windowId);
        toRestoreObj.add(w.objectId);
      }
    }
    if (toRestoreObj.isEmpty) return DesktopRevealPlan.none;
    return DesktopRevealPlan(
      kind: DesktopRevealActionKind.restore,
      windowIds: toRestoreWin,
      objectIds: toRestoreObj,
    );
  }
}
