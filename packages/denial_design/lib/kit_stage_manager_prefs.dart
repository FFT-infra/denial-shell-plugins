import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'kit_store.dart';

const String _stageEnabledKey = 'stageManagerEnabled';
const String _stageSourceKey = 'stageManagerSource';
const String _stageAutoHideKey = 'stageManagerAutoHide';
const String _stageSideKey = 'stageManagerSide';
const String _stagePerspectiveKey = 'stageManagerPerspective3d';
const String _stageCardSizeKey = 'stageManagerCardSize';
const String _stageWallpaperLinkKey = 'stageManagerWallpaperRevealLink';
const String _stageAutoSwapKey = 'stageManagerAutoSwap';
const String _stageCustomGroupsKey = 'stageManagerCustomGroups';

abstract final class StageManagerSourceMode {
  static const String builtin = 'builtin';
  static const String external = 'external';
  static const String off = 'off';

  static String normalize(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return switch (s) {
      external => external,
      off => off,
      builtin => builtin,
      _ => builtin,
    };
  }
}

abstract final class StageManagerSide {
  static const String left = 'left';
  static const String right = 'right';

  static String normalize(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return s == right ? right : left;
  }
}

abstract final class StageManagerCardSizeMode {
  static const String compact = 'compact';
  static const String standard = 'standard';
  static const String large = 'large';

  static String normalize(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return switch (s) {
      compact => compact,
      large => large,
      standard => standard,
      _ => standard,
    };
  }
}

Map<String, String> _readCustomGroups(Object? raw) {
  final out = <String, String>{};
  if (raw is Map) {
    for (final entry in raw.entries) {
      final k = entry.key.toString().trim().toLowerCase();
      final v = entry.value?.toString().trim() ?? '';
      if (k.isNotEmpty && v.isNotEmpty) out[k] = v;
    }
    return out;
  }
  if (raw is String && raw.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return _readCustomGroups(decoded);
    } on Object {
      // Ignore malformed stored merge map.
    }
  }
  return out;
}

/// Master toggle for Stage Manager (default: `false` / off).
final ValueNotifier<bool> kitStageManagerEnabled = ValueNotifier<bool>(
  kitStore.read()[_stageEnabledKey] == true,
);

void setKitStageManagerEnabled(bool enabled) {
  if (kitStageManagerEnabled.value == enabled) return;
  kitStageManagerEnabled.value = enabled;
  kitStore.put(_stageEnabledKey, enabled);
}

/// Implementation source: `'builtin'` (default), `'external'`, or `'off'`.
final ValueNotifier<String> kitStageManagerSource = ValueNotifier<String>(
  StageManagerSourceMode.normalize(kitStore.read()[_stageSourceKey]),
);

void setKitStageManagerSource(String source) {
  final next = StageManagerSourceMode.normalize(source);
  if (kitStageManagerSource.value == next) return;
  kitStageManagerSource.value = next;
  kitStore.put(_stageSourceKey, next);
  if (next == StageManagerSourceMode.off && kitStageManagerEnabled.value) {
    setKitStageManagerEnabled(false);
  }
}

/// Whether the built-in macOS Stage Manager is currently active and rendering.
bool get kitStageManagerBuiltinActive =>
    kitStageManagerEnabled.value &&
    kitStageManagerSource.value == StageManagerSourceMode.builtin;

/// Auto-hide sidebar when an active window overlaps the strip (default `true`).
final ValueNotifier<bool> kitStageManagerAutoHide = ValueNotifier<bool>(
  kitStore.read()[_stageAutoHideKey] != false,
);

void setKitStageManagerAutoHide(bool autoHide) {
  if (kitStageManagerAutoHide.value == autoHide) return;
  kitStageManagerAutoHide.value = autoHide;
  kitStore.put(_stageAutoHideKey, autoHide);
}

/// Screen edge for the Stage Manager strip (`'left'` or `'right'`).
final ValueNotifier<String> kitStageManagerSide = ValueNotifier<String>(
  StageManagerSide.normalize(kitStore.read()[_stageSideKey]),
);

void setKitStageManagerSide(String side) {
  final next = StageManagerSide.normalize(side);
  if (kitStageManagerSide.value == next) return;
  kitStageManagerSide.value = next;
  kitStore.put(_stageSideKey, next);
}

/// Whether sidebar cards render with 3D Y-axis perspective tilt (default `true`).
final ValueNotifier<bool> kitStageManagerPerspective3d = ValueNotifier<bool>(
  kitStore.read()[_stagePerspectiveKey] != false,
);

void setKitStageManagerPerspective3d(bool enabled) {
  if (kitStageManagerPerspective3d.value == enabled) return;
  kitStageManagerPerspective3d.value = enabled;
  kitStore.put(_stagePerspectiveKey, enabled);
}

/// Card size preset (`'compact'`, `'standard'`, `'large'`).
final ValueNotifier<String> kitStageManagerCardSize = ValueNotifier<String>(
  StageManagerCardSizeMode.normalize(kitStore.read()[_stageCardSizeKey]),
);

void setKitStageManagerCardSize(String mode) {
  final next = StageManagerCardSizeMode.normalize(mode);
  if (kitStageManagerCardSize.value == next) return;
  kitStageManagerCardSize.value = next;
  kitStore.put(_stageCardSizeKey, next);
}

/// Whether clicking empty wallpaper parks the active stage group cleanly while
/// keeping Stage Manager strip accessible (default `true`).
final ValueNotifier<bool> kitStageManagerWallpaperRevealLink =
    ValueNotifier<bool>(kitStore.read()[_stageWallpaperLinkKey] != false);

void setKitStageManagerWallpaperRevealLink(bool linked) {
  if (kitStageManagerWallpaperRevealLink.value == linked) return;
  kitStageManagerWallpaperRevealLink.value = linked;
  kitStore.put(_stageWallpaperLinkKey, linked);
}

/// Whether focusing another app via Dock, Spotlight, or Alt+Tab automatically
/// parks the previous stage into the sidebar (authentic macOS Stage Manager
/// single-stage focus behavior; default `true`).
final ValueNotifier<bool> kitStageManagerAutoSwap = ValueNotifier<bool>(
  kitStore.read()[_stageAutoSwapKey] != false,
);

void setKitStageManagerAutoSwap(bool autoSwap) {
  if (kitStageManagerAutoSwap.value == autoSwap) return;
  kitStageManagerAutoSwap.value = autoSwap;
  kitStore.put(_stageAutoSwapKey, autoSwap);
}

/// Persisted multi-app workspace merge map (`normalizedAppId -> groupKey`).
final ValueNotifier<Map<String, String>> kitStageManagerCustomGroups =
    ValueNotifier<Map<String, String>>(
      Map<String, String>.unmodifiable(
        _readCustomGroups(kitStore.read()[_stageCustomGroupsKey]),
      ),
    );

void setKitStageManagerCustomGroups(Map<String, String> groups) {
  final cleaned = <String, String>{};
  for (final entry in groups.entries) {
    final k = entry.key.trim().toLowerCase();
    final v = entry.value.trim();
    if (k.isNotEmpty && v.isNotEmpty) cleaned[k] = v;
  }
  final frozen = Map<String, String>.unmodifiable(cleaned);
  kitStageManagerCustomGroups.value = frozen;
  kitStore.put(_stageCustomGroupsKey, cleaned);
}
