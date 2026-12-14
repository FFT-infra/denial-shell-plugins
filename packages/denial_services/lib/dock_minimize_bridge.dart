import 'dart:async';

import 'genie_mesh_math.dart';

/// Supported macOS-style Dock minimize animation styles.
abstract final class DockMinimizeEffectMode {
  static const String genie = 'genie';
  static const String scale = 'scale';
  static const String off = 'off';

  static String normalize(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return switch (s) {
      scale => scale,
      off => off,
      genie => genie,
      _ => genie,
    };
  }
}

/// Snapshot of Dock icon and minimized-slot screen coordinates for one monitor,
/// published by `denial_dock_ui` and read by `denial_topbar_ui`'s full-screen
/// Genie / Scale minimize overlay (decoupled via Layer 2).
class DockMinimizeMonitorTargets {
  const DockMinimizeMonitorTargets({
    required this.monitorId,
    required this.edge,
    required this.fallbackRect,
    this.appRects = const <String, GenieRect>{},
    this.minimizedWindowRects = const <int, GenieRect>{},
  });

  final int monitorId;
  final GenieDockEdge edge;
  final GenieRect fallbackRect;
  final Map<String, GenieRect> appRects;
  final Map<int, GenieRect> minimizedWindowRects;

  /// Resolves the best Dock destination rectangle for [windowId] / [appId].
  GenieRect resolveTarget({
    required int windowId,
    required String appId,
    required bool minimizeIntoAppIcon,
  }) {
    final normApp = appId.trim().toLowerCase();
    if (minimizeIntoAppIcon) {
      final hit = appRects[normApp];
      if (hit != null) return hit;
    } else {
      final winHit = minimizedWindowRects[windowId];
      if (winHit != null) return winHit;
    }
    return fallbackRect;
  }
}

/// Cross-package registry (Layer 2) bridging Dock slot geometry, minimize
/// preferences, and active Genie/Scale animation state between `denial_dock_ui`
/// and `denial_topbar_ui`.
class DockMinimizeBridge {
  DockMinimizeBridge._();

  static final Map<int, DockMinimizeMonitorTargets> _targetsByMonitor =
      <int, DockMinimizeMonitorTargets>{};

  static final Set<int> _animatingWindowIds = <int>{};
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changes.stream;

  static void publishTargets(DockMinimizeMonitorTargets targets) {
    _targetsByMonitor[targets.monitorId] = targets;
  }

  static void removeMonitor(int monitorId) {
    _targetsByMonitor.remove(monitorId);
  }

  static DockMinimizeMonitorTargets? targetsFor(int monitorId) =>
      _targetsByMonitor[monitorId];

  /// Marks [windowId] as currently flying into/out of the Dock so the Dock
  /// slot can reveal smoothly as the Genie funnel finishes landing.
  static void setAnimating(int windowId, bool active) {
    final changed = active
        ? _animatingWindowIds.add(windowId)
        : _animatingWindowIds.remove(windowId);
    if (changed && !_changes.isClosed) {
      _changes.add(null);
    }
  }

  static bool isAnimating(int windowId) =>
      _animatingWindowIds.contains(windowId);
}
