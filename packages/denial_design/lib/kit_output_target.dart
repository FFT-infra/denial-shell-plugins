/// Pure-Dart multi-monitor output targeting helpers for output-aware toasts,
/// banners, OSD, and IPC panel toggles.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

/// Resolves the target monitor ID for an output-scoped shell overlay or IPC
/// action.
///
/// Priority order:
/// 1. [explicitMonitorId] if valid and present in [availableMonitorIds] (or when
///    [availableMonitorIds] is empty).
/// 2. [focusedMonitorId] (e.g., monitor hosting the active foreground window)
///    when present in [availableMonitorIds].
/// 3. [mainMonitorId] (primary output fallback).
/// 4. First available monitor ID, or null if none exist.
int? resolveTargetOutputMonitorId({
  int? explicitMonitorId,
  int? focusedMonitorId,
  int? mainMonitorId,
  Iterable<int> availableMonitorIds = const <int>[],
}) {
  final available = availableMonitorIds.toSet();
  bool isAvailable(int? id) =>
      id != null && (available.isEmpty || available.contains(id));

  if (isAvailable(explicitMonitorId)) return explicitMonitorId;
  if (isAvailable(focusedMonitorId)) return focusedMonitorId;
  if (isAvailable(mainMonitorId)) return mainMonitorId;
  return available.isEmpty ? null : available.first;
}

/// Returns true when [outputMonitorId] should host the single active overlay
/// (Toast, Try-On Banner, OSD) for the current multi-monitor focus state.
///
/// On single-monitor setups (or when no foreground window monitor is known),
/// this cleanly falls back to [isMainOutput], preserving single-monitor behavior.
bool isTargetOutputActive({
  required int outputMonitorId,
  required bool isMainOutput,
  int? focusedMonitorId,
  Iterable<int> availableMonitorIds = const <int>[],
}) {
  final available = availableMonitorIds.toList(growable: false);
  if (available.length <= 1) return isMainOutput;
  final target = resolveTargetOutputMonitorId(
    focusedMonitorId: focusedMonitorId,
    mainMonitorId: isMainOutput ? outputMonitorId : null,
    availableMonitorIds: available,
  );
  if (target == null) return isMainOutput;
  return target == outputMonitorId;
}

/// Tracks open panel IDs per monitor while exposing a backward-compatible global
/// active panel ID for single-monitor callers.
class KitOutputPanelTracker {
  final Map<int, String> _byMonitor = <int, String>{};
  String? _globalPanelId;
  int? _globalMonitorId;

  String? get activePanelId => _globalPanelId;
  int? get activeMonitorId => _globalMonitorId;

  String? panelForMonitor(int monitorId) => _byMonitor[monitorId];

  Map<int, String> snapshot() => Map<int, String>.unmodifiable(_byMonitor);

  void setOpen(String panelId, {int? monitorId}) {
    _globalPanelId = panelId;
    _globalMonitorId = monitorId;
    if (monitorId != null) {
      _byMonitor[monitorId] = panelId;
    }
  }

  void clear({String? panelId, int? monitorId}) {
    if (monitorId != null) {
      if (panelId == null || _byMonitor[monitorId] == panelId) {
        _byMonitor.remove(monitorId);
      }
      if (_globalMonitorId == monitorId &&
          (panelId == null || _globalPanelId == panelId)) {
        if (_byMonitor.isNotEmpty) {
          final last = _byMonitor.entries.last;
          _globalMonitorId = last.key;
          _globalPanelId = last.value;
        } else {
          _globalMonitorId = null;
          _globalPanelId = null;
        }
      }
      return;
    }
    if (panelId == null) {
      _byMonitor.clear();
      _globalMonitorId = null;
      _globalPanelId = null;
      return;
    }
    _byMonitor.removeWhere((_, v) => v == panelId);
    if (_globalPanelId == panelId) {
      if (_byMonitor.isNotEmpty) {
        final last = _byMonitor.entries.last;
        _globalMonitorId = last.key;
        _globalPanelId = last.value;
      } else {
        _globalMonitorId = null;
        _globalPanelId = null;
      }
    }
  }
}
