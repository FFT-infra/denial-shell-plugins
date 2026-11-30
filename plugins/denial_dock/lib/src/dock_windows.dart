/// Rules about which windows and sounds belong to a dock icon, free of
/// Flutter so they run as plain Dart tests.
abstract final class DockWindows {
  /// The windows on [workspace]. A window the compositor reports no workspace
  /// for is kept: hiding it would leave no way back to it.
  static List<T> onWorkspace<T>(
    List<T> windows, {
    required int Function(T window) idOf,
    required Map<int, int> workspaceById,
    required int workspace,
  }) => [
    for (final window in windows)
      if ((workspaceById[idOf(window)] ?? workspace) == workspace) window,
  ];

  /// The windows on [monitorId]. A window the compositor reports no monitor
  /// for is kept so it never becomes unreachable.
  static List<T> onMonitor<T>(
    List<T> windows, {
    required int Function(T window) idOf,
    required Map<int, int> monitorById,
    required int monitorId,
  }) => [
    for (final window in windows)
      if ((monitorById[idOf(window)] ?? monitorId) == monitorId) window,
  ];

  /// Whether an audio stream called [stream] belongs to this application.
  /// The mixer only names a stream, so the name is compared with the
  /// application's name and with its id, whole and by its last segment.
  static bool ownsStream(
    String stream, {
    required String appId,
    required String name,
  }) {
    final wanted = _plain(stream);
    if (wanted.isEmpty) return false;
    final id = appId.trim().replaceFirst(RegExp(r'\.desktop$'), '');
    return wanted == _plain(name) ||
        wanted == _plain(id) ||
        wanted == _plain(id.substring(id.lastIndexOf('.') + 1));
  }

  static String _plain(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[\s._-]+'), '');

  /// Keeps custom minimized-window order while removing restored/closed IDs
  /// and appending newly minimized window IDs at the end.
  static List<int> syncMinimizedWindowOrder(
    List<int> currentOrder,
    List<int> activeIds,
  ) {
    final activeSet = activeIds.toSet();
    final seen = <int>{};
    final result = <int>[];
    for (final id in currentOrder) {
      if (activeSet.contains(id) && seen.add(id)) {
        result.add(id);
      }
    }
    for (final id in activeIds) {
      if (seen.add(id)) {
        result.add(id);
      }
    }
    return result;
  }

  /// Moves [id] by [delta] slots (`-1` earlier, `+1` later) inside [order].
  static List<int> moveMinimizedWindowId(List<int> order, int id, int delta) {
    final idx = order.indexOf(id);
    if (idx < 0 || delta == 0) return List<int>.of(order);
    final nextIdx = (idx + delta).clamp(0, order.length - 1);
    if (nextIdx == idx) return List<int>.of(order);
    final next = List<int>.of(order);
    final moved = next.removeAt(idx);
    next.insert(nextIdx, moved);
    return next;
  }

  /// Fits a minimized window thumbnail inside a square [slotSize] × [slotSize]
  /// slot while preserving the window's natural aspect ratio (fallback 16:10
  /// when the host has not reported dimensions yet).
  static ({double width, double height}) minimizedThumbnailSize(
    double slotSize, {
    double previewWidth = 0,
    double previewHeight = 0,
  }) {
    final aspect = (previewWidth > 0 && previewHeight > 0)
        ? (previewWidth / previewHeight).clamp(0.45, 2.4).toDouble()
        : 1.6;
    if (aspect >= 1.0) {
      return (width: slotSize, height: slotSize / aspect);
    }
    return (width: slotSize * aspect, height: slotSize);
  }
}
