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
    GenieRect? cachedMinimizedRect,
  }) {
    final normApp = appId.trim().toLowerCase();
    if (minimizeIntoAppIcon) {
      final hit = appRects[normApp];
      if (hit != null) return hit;
    } else {
      final winHit = minimizedWindowRects[windowId];
      if (winHit != null) return winHit;
      if (cachedMinimizedRect != null) return cachedMinimizedRect;
    }
    return fallbackRect;
  }

  bool geometryEquals(DockMinimizeMonitorTargets other) {
    if (monitorId != other.monitorId || edge != other.edge) return false;
    if (!_rectEq(fallbackRect, other.fallbackRect)) return false;
    if (appRects.length != other.appRects.length ||
        minimizedWindowRects.length != other.minimizedWindowRects.length) {
      return false;
    }
    for (final e in appRects.entries) {
      final o = other.appRects[e.key];
      if (o == null || !_rectEq(e.value, o)) return false;
    }
    for (final e in minimizedWindowRects.entries) {
      final o = other.minimizedWindowRects[e.key];
      if (o == null || !_rectEq(e.value, o)) return false;
    }
    return true;
  }

  static bool _rectEq(GenieRect a, GenieRect b) =>
      (a.left - b.left).abs() < 0.5 &&
      (a.top - b.top).abs() < 0.5 &&
      (a.width - b.width).abs() < 0.5 &&
      (a.height - b.height).abs() < 0.5;
}

/// Cross-package registry (Layer 2) bridging Dock slot geometry, minimize
/// preferences, and active Genie/Scale animation state between `denial_dock_ui`
/// and `denial_topbar_ui`.
class DockMinimizeBridge {
  DockMinimizeBridge._();

  static final Map<int, DockMinimizeMonitorTargets> _targetsByMonitor =
      <int, DockMinimizeMonitorTargets>{};
  static final Map<int, GenieRect> _lastMinimizedSlotByWindow =
      <int, GenieRect>{};

  static final Set<int> _animatingWindowIds = <int>{};
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changes.stream;

  static void publishTargets(DockMinimizeMonitorTargets targets) {
    final prev = _targetsByMonitor[targets.monitorId];
    if (prev != null && prev.geometryEquals(targets)) return;
    _targetsByMonitor[targets.monitorId] = targets;
    for (final e in targets.minimizedWindowRects.entries) {
      _lastMinimizedSlotByWindow[e.key] = e.value;
    }
    if (_lastMinimizedSlotByWindow.length > 64) {
      final drop = _lastMinimizedSlotByWindow.length - 64;
      for (final k in _lastMinimizedSlotByWindow.keys.take(drop).toList()) {
        _lastMinimizedSlotByWindow.remove(k);
      }
    }
  }

  static GenieRect? cachedMinimizedRectFor(int windowId) =>
      _lastMinimizedSlotByWindow[windowId];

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
