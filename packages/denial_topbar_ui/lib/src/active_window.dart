import 'bar_settings.dart';

/// Resolves which window owns the Top Bar's active application indicator.
///
/// Kept pure Dart so unit tests can run without Flutter bindings or compositor
/// handles.
class ActiveWindowCandidate {
  const ActiveWindowCandidate({
    required this.id,
    required this.appId,
    required this.title,
    required this.active,
    required this.minimized,
  });

  final int id;
  final String appId;
  final String title;
  final bool active;
  final bool minimized;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ActiveWindowCandidate &&
          other.id == id &&
          other.appId == appId &&
          other.title == title &&
          other.active == active &&
          other.minimized == minimized);

  @override
  int get hashCode => Object.hash(id, appId, title, active, minimized);
}

/// Pure-Dart rectangle bounds used by [evaluateBarAutoHide] so overlap logic
/// can be verified cleanly outside Flutter.
class BarAutoHideRect {
  const BarAutoHideRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool overlaps(BarAutoHideRect other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;
}

/// Snapshot of a window used for [evaluateBarAutoHide].
class BarAutoHideWindow {
  const BarAutoHideWindow({
    required this.id,
    required this.isUserApp,
    required this.minimized,
    required this.maximized,
    required this.fullscreen,
    required this.monitorId,
    required this.workspaceId,
    this.geometry,
  });

  final int id;
  final bool isUserApp;
  final bool minimized;
  final bool maximized;
  final bool fullscreen;
  final int monitorId;
  final int workspaceId;
  final BarAutoHideRect? geometry;

  bool overlapsBar(BarAutoHideRect barRect, {required bool onlyMaximized}) {
    if (maximized || fullscreen) return true;
    if (onlyMaximized) return false;
    final geom = geometry;
    if (geom == null) return false;
    return geom.overlaps(barRect);
  }
}

/// Single source of truth determining whether the Top Bar should auto-hide
/// under [mode] given current workspace windows.
bool evaluateBarAutoHide({
  required BarAutoHideMode mode,
  required Iterable<BarAutoHideWindow> windows,
  required int? activeWindowId,
  required int monitorId,
  required int activeWorkspace,
  required BarAutoHideRect barRect,
}) {
  switch (mode) {
    case BarAutoHideMode.never:
      return false;
    case BarAutoHideMode.always:
      return true;
    case BarAutoHideMode.dodgeActive:
      if (activeWindowId == null) return false;
      for (final w in windows) {
        if (w.id != activeWindowId) continue;
        if (w.minimized ||
            !w.isUserApp ||
            w.monitorId != monitorId ||
            w.workspaceId != activeWorkspace) {
          return false;
        }
        return w.overlapsBar(barRect, onlyMaximized: false);
      }
      return false;
    case BarAutoHideMode.dodgeMaximized:
    case BarAutoHideMode.dodgeAll:
      final onlyMax = mode == BarAutoHideMode.dodgeMaximized;
      for (final w in windows) {
        if (w.minimized ||
            !w.isUserApp ||
            w.monitorId != monitorId ||
            w.workspaceId != activeWorkspace) {
          continue;
        }
        if (w.overlapsBar(barRect, onlyMaximized: onlyMax)) return true;
      }
      return false;
  }
}

/// Returns the currently focused visible window for a monitor, or `null` when
/// no application is selected (all windows minimized, empty workspace, or
/// desktop revealed via show-desktop).
ActiveWindowCandidate? resolveActiveBarWindow({
  required Iterable<ActiveWindowCandidate> monitorWindows,
  required bool desktopVisible,
}) {
  if (desktopVisible) return null;
  for (final window in monitorWindows) {
    if (window.active && !window.minimized) return window;
  }
  return null;
}
