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

/// Normalizes desktop/Wayland application identifiers so pinned entries
/// (`desktop:org.denialwm.Settings.desktop` or `org.denialwm.Settings.desktop`)
/// cleanly match running Wayland windows (`org.denialwm.Settings`).
String normalizeFluentTaskbarAppKey(String raw) {
  var s = raw.trim().toLowerCase();
  if (s.startsWith('desktop:')) {
    s = s.substring('desktop:'.length).trim();
  }
  if (s.endsWith('.desktop')) {
    s = s.substring(0, s.length - '.desktop'.length);
  }
  return s;
}

/// Merges [pinnedAppIds] (preserving pinned order) with [openWindows] grouped
/// by normalized `appId`, appending unpinned running apps in stable order.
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
    final key = normalizeFluentTaskbarAppKey(cleanId);
    if (key.isEmpty) continue;
    keyToRawId.putIfAbsent(key, () => cleanId);
    byKey.putIfAbsent(key, () => <FluentTaskbarWindowRef>[]).add(win);
  }

  final normalizedLabels = <String, String>{
    for (final e in appLabels.entries)
      normalizeFluentTaskbarAppKey(e.key): e.value,
  };

  final out = <FluentTaskbarAppItem>[];
  final seen = <String>{};

  for (final rawPin in pinnedAppIds) {
    var clean = rawPin.trim();
    if (clean.toLowerCase().startsWith('desktop:')) {
      clean = clean.substring('desktop:'.length).trim();
    }
    if (clean.isEmpty) continue;
    final key = normalizeFluentTaskbarAppKey(clean);
    if (key.isEmpty || !seen.add(key)) continue;
    final wins = byKey[key] ?? const <FluentTaskbarWindowRef>[];
    final label =
        normalizedLabels[key] ??
        appLabels[clean.toLowerCase()] ??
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
        normalizedLabels[entry.key] ??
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

/// Returns a new pinned-app list with [appId] removed (normalized) if
/// currently pinned, or appended if not yet pinned.
List<String> toggleFluentTaskbarPin(List<String> currentPins, String appId) {
  final clean = appId.trim();
  if (clean.isEmpty) return List<String>.of(currentPins);
  final key = normalizeFluentTaskbarAppKey(clean);
  final existingIdx = currentPins.indexWhere(
    (id) => normalizeFluentTaskbarAppKey(id) == key,
  );
  final next = List<String>.of(currentPins);
  if (existingIdx >= 0) {
    next.removeAt(existingIdx);
  } else {
    next.add(clean);
  }
  return next;
}

/// Ensures [appId] is present in the pinned list (preserving order if already
/// pinned, otherwise appending at the end).
List<String> pinFluentTaskbarApp(List<String> currentPins, String appId) {
  final clean = appId.trim();
  if (clean.isEmpty) return List<String>.of(currentPins);
  final key = normalizeFluentTaskbarAppKey(clean);
  final exists = currentPins.any(
    (id) => normalizeFluentTaskbarAppKey(id) == key,
  );
  if (exists) return List<String>.of(currentPins);
  return <String>[...currentPins, clean];
}

/// Moves [sourceAppId] to [targetAppId]'s position within [currentPins].
///
/// If [sourceAppId] was a running unpinned app, it is pinned and inserted at
/// [targetAppId]'s slot. If [targetAppId] is not pinned, [sourceAppId] is
/// placed at the end of the pinned list.
List<String> reorderFluentTaskbarPins(
  List<String> currentPins,
  String sourceAppId,
  String targetAppId,
) {
  final cleanSrc = sourceAppId.trim();
  final cleanDst = targetAppId.trim();
  if (cleanSrc.isEmpty || cleanDst.isEmpty) {
    return List<String>.of(currentPins);
  }
  final srcKey = normalizeFluentTaskbarAppKey(cleanSrc);
  final dstKey = normalizeFluentTaskbarAppKey(cleanDst);
  if (srcKey == dstKey) return List<String>.of(currentPins);

  final next = <String>[
    for (final raw in currentPins)
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  final oldSrcIdx = next.indexWhere(
    (id) => normalizeFluentTaskbarAppKey(id) == srcKey,
  );
  final oldDstIdx = next.indexWhere(
    (id) => normalizeFluentTaskbarAppKey(id) == dstKey,
  );

  final preservedSrc = oldSrcIdx >= 0 ? next.removeAt(oldSrcIdx) : cleanSrc;
  if (oldDstIdx < 0) {
    next.add(preservedSrc);
    return next;
  }
  final insertAt = oldSrcIdx >= 0 && oldSrcIdx < oldDstIdx
      ? oldDstIdx
      : next.indexWhere((id) => normalizeFluentTaskbarAppKey(id) == dstKey);
  if (insertAt < 0 || insertAt >= next.length) {
    next.add(preservedSrc);
  } else {
    next.insert(insertAt, preservedSrc);
  }
  return next;
}

/// Extracts a launchable app ID from dropped `file://.../*.desktop` URIs.
///
/// Matches exact desktop-file path keys in [desktopPathToAppId] first, then
/// falls back to the `.desktop` filename stem.
String? resolveFluentTaskbarDesktopDropAppId(
  Iterable<Uri> uris, {
  Map<String, String> desktopPathToAppId = const <String, String>{},
}) {
  for (final uri in uris) {
    if (uri.scheme != 'file' && uri.scheme.isNotEmpty) continue;
    final path = uri.scheme == 'file' ? uri.toFilePath() : uri.path;
    final normalized = path.trim();
    if (!normalized.toLowerCase().endsWith('.desktop')) continue;
    final exact = desktopPathToAppId[normalized];
    if (exact != null && exact.trim().isNotEmpty) return exact.trim();
    final slash = normalized.lastIndexOf('/');
    final fileName = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    final stem = fileName.substring(0, fileName.length - '.desktop'.length);
    if (stem.trim().isNotEmpty) return stem.trim();
  }
  return null;
}

/// Formats the stacked taskbar clock exactly as Windows 11 does: 24-hour
/// `HH:mm` on the first line, and the regional short date below it
/// (`M/d/yyyy` in en-US, `yyyy/M/d` in zh-CN).
({String time, String date}) formatFluentTaskbarClock(
  DateTime now, {
  required bool zh,
}) {
  final hh = now.hour.toString().padLeft(2, '0');
  final mm = now.minute.toString().padLeft(2, '0');
  final date = zh
      ? '${now.year}/${now.month}/${now.day}'
      : '${now.month}/${now.day}/${now.year}';
  return (time: '$hh:$mm', date: date);
}

/// Formats a raw keyboard/IME badge (e.g. `US`, `WE`, `PINYIN`, `ZH`) into the
/// authentic Windows 11 system-tray IME indicator (`中` / `英` in Chinese,
/// `CHN` / `ENG` in English).
String formatFluentImeBadge(String rawBadge, {required bool zh}) {
  final upper = rawBadge.trim().toUpperCase();
  if (upper.isEmpty ||
      upper == 'US' ||
      upper == 'EN' ||
      upper == 'ENG' ||
      upper.startsWith('EN-') ||
      upper.startsWith('EN_')) {
    return zh ? '英' : 'ENG';
  }
  if (upper == 'ZH' ||
      upper == 'CN' ||
      upper == 'CHN' ||
      upper == 'WE' ||
      upper.contains('WETYPE') ||
      upper.contains('PINYIN') ||
      upper.contains('RIME') ||
      upper.contains('WUBI') ||
      upper.contains('SHUANGPIN') ||
      upper.contains('CHINESE') ||
      upper == '中' ||
      upper == '拼') {
    return zh ? '中' : 'CHN';
  }
  return upper.length > 3 ? upper.substring(0, 3) : upper;
}
