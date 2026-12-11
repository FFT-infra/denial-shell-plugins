/// Pure-Dart state model and Windows 11 click semantics for the independent
/// `FluentTaskbarSurface` (`taskbar.surface`).
///
/// Kept strictly free of Flutter imports so unit tests execute under `dart`.
library;

/// Minimal immutable window snapshot consumed by the Windows 11 taskbar model.
class FluentTaskbarWindowRef {
  const FluentTaskbarWindowRef({
    required this.objectId,
    required this.appId,
    required this.title,
    this.isActive = false,
    this.isMinimized = false,
    this.wantsAttention = false,
  });

  final int objectId;
  final String appId;
  final String title;
  final bool isActive;
  final bool isMinimized;
  final bool wantsAttention;
}

/// One grouped app icon slot on the Windows 11 taskbar (either pinned,
/// running, or both).
class FluentTaskbarAppItem {
  const FluentTaskbarAppItem({
    required this.appId,
    required this.title,
    required this.isPinned,
    required this.windows,
  });

  final String appId;
  final String title;
  final bool isPinned;
  final List<FluentTaskbarWindowRef> windows;

  bool get isRunning => windows.isNotEmpty;
  int get windowCount => windows.length;
  bool get isActive => windows.any((w) => w.isActive && !w.isMinimized);
  bool get wantsAttention => windows.any((w) => w.wantsAttention);
  bool get allMinimized =>
      windows.isNotEmpty && windows.every((w) => w.isMinimized);
}

/// Canonical Windows 11 left-click action for a taskbar app icon.
enum FluentTaskbarClickKind {
  /// App has no running windows: launch a new instance.
  launch,

  /// Single window is currently focused: minimize it.
  minimize,

  /// App is inactive/minimized or has multiple windows: activate [targetWindowId].
  activate,
}

class FluentTaskbarClickDecision {
  const FluentTaskbarClickDecision({
    required this.kind,
    this.targetWindowId,
  });

  final FluentTaskbarClickKind kind;
  final int? targetWindowId;
}

/// Merges [pinnedAppIds] (preserving pinned order) with [openWindows] grouped
/// by case-insensitive `appId`, appending unpinned running apps in stable order.
List<FluentTaskbarAppItem> buildFluentTaskbarItems({
  required List<String> pinnedAppIds,
  required List<FluentTaskbarWindowRef> openWindows,
  Map<String, String> appLabels = const <String, String>{},
}) {
  final byKey = <String, List<FluentTaskbarWindowRef>>{};
  final keyToRawId = <String, String>{};
  for (final win in openWindows) {
    final cleanId = win.appId.trim();
    if (cleanId.isEmpty) continue;
    final key = cleanId.toLowerCase();
    keyToRawId.putIfAbsent(key, () => cleanId);
    byKey.putIfAbsent(key, () => <FluentTaskbarWindowRef>[]).add(win);
  }

  final out = <FluentTaskbarAppItem>[];
  final seen = <String>{};

  for (final rawPin in pinnedAppIds) {
    final clean = rawPin.trim();
    if (clean.isEmpty) continue;
    final key = clean.toLowerCase();
    if (!seen.add(key)) continue;
    final wins = byKey[key] ?? const <FluentTaskbarWindowRef>[];
    final label =
        appLabels[key] ??
        (wins.isNotEmpty && wins.first.title.trim().isNotEmpty
            ? wins.first.title.trim()
            : clean);
    out.add(
      FluentTaskbarAppItem(
        appId: keyToRawId[key] ?? clean,
        title: label,
        isPinned: true,
        windows: List<FluentTaskbarWindowRef>.unmodifiable(wins),
      ),
    );
  }

  for (final entry in byKey.entries) {
    if (!seen.add(entry.key)) continue;
    final wins = entry.value;
    final rawId = keyToRawId[entry.key] ?? entry.key;
    final label =
        appLabels[entry.key] ??
        (wins.first.title.trim().isNotEmpty ? wins.first.title.trim() : rawId);
    out.add(
      FluentTaskbarAppItem(
        appId: rawId,
        title: label,
        isPinned: false,
        windows: List<FluentTaskbarWindowRef>.unmodifiable(wins),
      ),
    );
  }

  return out;
}

/// Resolves Windows 11 left-click behavior for [item]:
/// - Not running -> launch
/// - Single active window -> minimize
/// - Single inactive/minimized window -> activate
/// - Multiple windows -> cycle to the next window after the active one (or first)
FluentTaskbarClickDecision resolveFluentTaskbarClick(
  FluentTaskbarAppItem item,
) {
  if (item.windows.isEmpty) {
    return const FluentTaskbarClickDecision(
      kind: FluentTaskbarClickKind.launch,
    );
  }
  if (item.windows.length == 1) {
    final only = item.windows.first;
    if (only.isActive && !only.isMinimized) {
      return FluentTaskbarClickDecision(
        kind: FluentTaskbarClickKind.minimize,
        targetWindowId: only.objectId,
      );
    }
    return FluentTaskbarClickDecision(
      kind: FluentTaskbarClickKind.activate,
      targetWindowId: only.objectId,
    );
  }
  final activeIdx = item.windows.indexWhere((w) => w.isActive && !w.isMinimized);
  final nextIdx = activeIdx >= 0 ? (activeIdx + 1) % item.windows.length : 0;
  return FluentTaskbarClickDecision(
    kind: FluentTaskbarClickKind.activate,
    targetWindowId: item.windows[nextIdx].objectId,
  );
}
