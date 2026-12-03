/// Cross-workspace activation decision for [DockWindows.planActivation].
typedef DockWindowActivationPlan = ({
  int windowId,
  bool needsWorkspaceSwitch,
  int switchMonitorId,
  int switchWorkspaceId,
});

/// Structural snapshot mapping each open window ID to its monitor and workspace.
///
/// Used by Riverpod `.select(...)` so 1px window drags or resizes (which only
/// mutate window geometry) compare equal and avoid full-Dock rebuilds.
class DockWindowPlacementSnapshot {
  const DockWindowPlacementSnapshot({
    required this.monitorById,
    required this.workspaceById,
  });

  factory DockWindowPlacementSnapshot.fromEntries(
    Iterable<({int id, int monitorId, int workspaceId})> entries,
  ) {
    final monitors = <int, int>{};
    final workspaces = <int, int>{};
    for (final entry in entries) {
      monitors[entry.id] = entry.monitorId;
      workspaces[entry.id] = entry.workspaceId;
    }
    return DockWindowPlacementSnapshot(
      monitorById: monitors,
      workspaceById: workspaces,
    );
  }

  final Map<int, int> monitorById;
  final Map<int, int> workspaceById;

  static bool _mapsEqual(Map<int, int> a, Map<int, int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static int _mapHash(Map<int, int> map) {
    var acc = map.length * 0x9e3779b1;
    for (final entry in map.entries) {
      acc ^= Object.hash(entry.key, entry.value);
    }
    return acc;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DockWindowPlacementSnapshot &&
          _mapsEqual(monitorById, other.monitorById) &&
          _mapsEqual(workspaceById, other.workspaceById));

  @override
  int get hashCode => Object.hash(_mapHash(monitorById), _mapHash(workspaceById));
}

  /// Rules about which windows and sounds belong to a dock icon, free of
/// Flutter so they run as plain Dart tests.
abstract final class DockWindows {
  static const Set<String> _knownFileManagerTokens = <String>{
    'luciole',
    'nautilus',
    'dolphin',
    'thunar',
    'nemo',
    'pcmanfm',
    'pcmanfm-qt',
    'caja',
    'cosmic-files',
    'cosmicfiles',
    'io.elementary.files',
    'files',
  };

  static const Set<String> _trashTitleNames = <String>{
    'trash',
    'trash:///',
    'wastebasket',
    'rubbish bin',
    '回收站',
    '废纸篓',
    '垃圾桶',
    'ゴミ箱',
    '휴지통',
    'papierkorb',
    'corbeille',
    'papelera',
    'cestino',
  };

  static String _normalizeAppToken(String raw) {
    var token = raw.trim().toLowerCase();
    final colon = token.indexOf(':');
    if (colon >= 0) token = token.substring(colon + 1);
    if (token.endsWith('.desktop')) {
      token = token.substring(0, token.length - 8);
    }
    return token;
  }

  static bool _isFileManagerAppId(
    String appId, {
    String? defaultFileManagerId,
  }) {
    final normalized = _normalizeAppToken(appId);
    if (normalized.isEmpty) return false;
    if (defaultFileManagerId != null && defaultFileManagerId.trim().isNotEmpty) {
      final defNorm = _normalizeAppToken(defaultFileManagerId);
      if (defNorm.isNotEmpty &&
          (normalized == defNorm ||
              normalized.endsWith('.$defNorm') ||
              defNorm.endsWith('.$normalized'))) {
        return true;
      }
    }
    if (_knownFileManagerTokens.contains(normalized)) return true;
    final lastDot = normalized.lastIndexOf('.');
    if (lastDot >= 0) {
      final tail = normalized.substring(lastDot + 1);
      if (_knownFileManagerTokens.contains(tail)) return true;
    }
    return false;
  }

  static bool _isTrashWindowTitle(String title) {
    final normalized = title.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final stripped = normalized
        .replaceFirst(RegExp(r'\s*[\(\[]\d+[\)\]]\s*$'), '')
        .trim();
    if (_trashTitleNames.contains(normalized) ||
        _trashTitleNames.contains(stripped)) {
      return true;
    }
    if (normalized.endsWith('/trash/files') || normalized == 'trash/files') {
      return true;
    }
    for (final segment in normalized.split(RegExp(r'\s+(?:[-—–|·•])\s+'))) {
      final part = segment
          .trim()
          .replaceFirst(RegExp(r'\s*[\(\[]\d+[\)\]]\s*$'), '')
          .trim();
      if (_trashTitleNames.contains(part)) return true;
    }
    return false;
  }

  /// Finds an already-open file-manager Trash window so clicking Dock Trash
  /// raises/focuses it instead of spawning duplicate windows (matching macOS).
  ///
  /// Tier 1 matches by file-manager `appId` + Trash window title (works for
  /// Trash windows opened anywhere). Tier 2 falls back to [trackedWindowId]
  /// when still present (covers file managers like Luciole with
  /// `show_folder_in_title = false` whose toplevel title stays `"Luciole"`).
  static int? findTrashWindowId<T>(
    Iterable<T> windows, {
    required int Function(T window) idOf,
    required String Function(T window) appIdOf,
    required String Function(T window) titleOf,
    int Function(T window)? workspaceOf,
    int? preferredWorkspace,
    String? defaultFileManagerId,
    int? trackedWindowId,
  }) {
    int? fallbackId;
    var trackedStillOpen = false;
    for (final window in windows) {
      final id = idOf(window);
      if (trackedWindowId != null && id == trackedWindowId) {
        trackedStillOpen = true;
      }
      if (!_isFileManagerAppId(
        appIdOf(window),
        defaultFileManagerId: defaultFileManagerId,
      )) {
        continue;
      }
      if (!_isTrashWindowTitle(titleOf(window))) continue;
      if (preferredWorkspace != null &&
          workspaceOf != null &&
          workspaceOf(window) == preferredWorkspace) {
        return id;
      }
      fallbackId ??= id;
    }
    if (fallbackId != null) return fallbackId;
    return trackedStillOpen ? trackedWindowId : null;
  }

  /// Detects a newly spawned file-manager window after Dock Trash launched
  /// `openTrash()`, given the window IDs [beforeIds] that existed prior to
  /// launch. Prefers a Trash-titled new window when multiple appear.
  static int? detectNewlySpawnedTrashWindowId<T>(
    Iterable<T> windows, {
    required Set<int> beforeIds,
    required int Function(T window) idOf,
    required String Function(T window) appIdOf,
    required String Function(T window) titleOf,
    String? defaultFileManagerId,
  }) {
    int? fallbackNewFmId;
    for (final window in windows) {
      final id = idOf(window);
      if (beforeIds.contains(id)) continue;
      if (!_isFileManagerAppId(
        appIdOf(window),
        defaultFileManagerId: defaultFileManagerId,
      )) {
        continue;
      }
      if (_isTrashWindowTitle(titleOf(window))) return id;
      fallbackNewFmId ??= id;
    }
    return fallbackNewFmId;
  }

  /// Plans whether activating [windowId] must switch workspaces first.
  ///
  /// Matches the compositor rule: minimized windows restore directly onto the
  /// active workspace, whereas unminimized windows on another workspace (or on
  /// another output) switch to that workspace/output before activation.
  static DockWindowActivationPlan planActivation({
    required int windowId,
    required bool minimized,
    required int? targetWorkspace,
    required int? targetMonitor,
    required int currentMonitor,
    required int currentWorkspace,
  }) {
    if (minimized || targetWorkspace == null || targetWorkspace <= 0) {
      return (
        windowId: windowId,
        needsWorkspaceSwitch: false,
        switchMonitorId: currentMonitor,
        switchWorkspaceId: currentWorkspace,
      );
    }
    final monitorDiffers =
        targetMonitor != null && targetMonitor != currentMonitor;
    final workspaceDiffers = targetWorkspace != currentWorkspace;
    if (!monitorDiffers && !workspaceDiffers) {
      return (
        windowId: windowId,
        needsWorkspaceSwitch: false,
        switchMonitorId: currentMonitor,
        switchWorkspaceId: currentWorkspace,
      );
    }
    return (
      windowId: windowId,
      needsWorkspaceSwitch: true,
      switchMonitorId: targetMonitor ?? currentMonitor,
      switchWorkspaceId: targetWorkspace,
    );
  }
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
