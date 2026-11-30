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
