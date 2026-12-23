import 'package:denial_design/kit_chrome_spec.dart'
    show KitChromeSpec, KitSwitcherStyle;

/// User override for the global Cmd-Tab / Alt-Tab window switcher layout.
enum WindowSwitcherStyleOverride {
  auto('auto'),
  iconBar('icon_bar'),
  thumbnailGrid('thumbnail_grid'),
  compactList('compact_list');

  const WindowSwitcherStyleOverride(this.id);
  final String id;

  static WindowSwitcherStyleOverride parse(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final item in values) {
        if (item.id == norm || item.name.toLowerCase() == norm) return item;
      }
      if (norm == 'macos' || norm == 'mac') return iconBar;
      if (norm == 'win11' || norm == 'windows' || norm == 'cards') {
        return thumbnailGrid;
      }
      if (norm == 'list' || norm == 'compact') return compactList;
    }
    return auto;
  }

  String label({required bool zh}) => switch (this) {
    auto => zh ? '跟随预设' : 'Follow Preset',
    iconBar => zh ? 'macOS 图标条' : 'macOS Icon Bar',
    thumbnailGrid => zh ? 'Win11 卡片' : 'Win11 Cards',
    compactList => zh ? '紧凑列表' : 'Compact List',
  };
}

/// User override for whether same-application windows collapse into one entry.
enum WindowSwitcherGroupOverride {
  auto('auto'),
  grouped('grouped'),
  allWindows('all');

  const WindowSwitcherGroupOverride(this.id);
  final String id;

  static WindowSwitcherGroupOverride parse(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final item in values) {
        if (item.id == norm || item.name.toLowerCase() == norm) return item;
      }
      if (norm == 'true' || norm == 'on' || norm == 'app') return grouped;
      if (norm == 'false' || norm == 'off' || norm == 'windows') {
        return allWindows;
      }
    }
    if (raw is bool) return raw ? grouped : allWindows;
    return auto;
  }

  String label({required bool zh}) => switch (this) {
    auto => zh ? '跟随预设' : 'Follow Preset',
    grouped => zh ? '按应用聚合' : 'Group by App',
    allWindows => zh ? '全部窗口' : 'All Windows',
  };
}

/// Resolved switcher presentation combining preset [KitChromeSpec] defaults
/// with explicit user overrides.
({KitSwitcherStyle style, bool groupByApp}) resolveSwitcherPresentation({
  required KitChromeSpec chrome,
  required WindowSwitcherStyleOverride styleOverride,
  required WindowSwitcherGroupOverride groupOverride,
}) {
  final style = switch (styleOverride) {
    WindowSwitcherStyleOverride.auto => chrome.switcherStyle,
    WindowSwitcherStyleOverride.iconBar => KitSwitcherStyle.iconBar,
    WindowSwitcherStyleOverride.thumbnailGrid => KitSwitcherStyle.thumbnailGrid,
    WindowSwitcherStyleOverride.compactList => KitSwitcherStyle.compactList,
  };
  final groupByApp = switch (groupOverride) {
    WindowSwitcherGroupOverride.auto =>
      styleOverride == WindowSwitcherStyleOverride.auto
          ? chrome.switcherGroupByApp
          : style == KitSwitcherStyle.iconBar,
    WindowSwitcherGroupOverride.grouped => true,
    WindowSwitcherGroupOverride.allWindows => false,
  };
  return (style: style, groupByApp: groupByApp);
}

/// Normalized application key for grouping windows in Cmd-Tab.
String normalizeSwitcherAppKey(String appId, String fallbackKey) {
  final clean = appId.trim().toLowerCase();
  if (clean.isEmpty) return fallbackKey;
  return clean;
}

/// Collapses [items] by normalized application key while preserving first-seen
/// MRU order and recording how many open windows belong to each entry.
List<({T primary, int count})> groupSwitcherEntries<T>(
  List<T> items, {
  required String Function(T item) appKeyOf,
  required bool groupByApp,
}) {
  if (!groupByApp) {
    return <({T primary, int count})>[
      for (final item in items) (primary: item, count: 1),
    ];
  }
  final order = <String>[];
  final primaries = <String, T>{};
  final counts = <String, int>{};
  for (final item in items) {
    final key = appKeyOf(item);
    if (!primaries.containsKey(key)) {
      order.add(key);
      primaries[key] = item;
      counts[key] = 1;
    } else {
      counts[key] = (counts[key] ?? 1) + 1;
    }
  }
  return <({T primary, int count})>[
    for (final key in order)
      (primary: primaries[key] as T, count: counts[key] ?? 1),
  ];
}

/// Converts compositor bottom-to-top stacking order into top-to-bottom MRU
/// switcher order where index `0` is always the currently focused window and
/// index `1` is the previously focused window.
List<T> orderSwitcherWindowsMru<T>(
  List<T> bottomToTop, {
  required int Function(T item) idOf,
  int? foregroundId,
  bool Function(T item)? isActiveOf,
}) {
  if (bottomToTop.length <= 1) return List<T>.of(bottomToTop);
  final reversed = bottomToTop.reversed.toList(growable: true);
  var frontIdx = -1;
  if (foregroundId != null) {
    frontIdx = reversed.indexWhere((w) => idOf(w) == foregroundId);
  }
  if (frontIdx < 0 && isActiveOf != null) {
    frontIdx = reversed.indexWhere(isActiveOf);
  }
  if (frontIdx > 0) {
    final front = reversed.removeAt(frontIdx);
    reversed.insert(0, front);
  }
  return reversed;
}

/// USB HID physical key codes (Usage Page 0x07) for Alt and Super/Meta
/// modifier keys whose release commits the active window switcher selection.
const int kSwitcherPhysicalAltLeft = 0x000700e2;
const int kSwitcherPhysicalAltRight = 0x000700e6;
const int kSwitcherPhysicalMetaLeft = 0x000700e3;
const int kSwitcherPhysicalMetaRight = 0x000700e7;

/// True when [physicalKey] is Left/Right Alt or Left/Right Super/Meta.
bool isSwitcherCommitModifierPhysicalKey(int physicalKey) =>
    physicalKey == kSwitcherPhysicalAltLeft ||
    physicalKey == kSwitcherPhysicalAltRight ||
    physicalKey == kSwitcherPhysicalMetaLeft ||
    physicalKey == kSwitcherPhysicalMetaRight;

/// Clamped natural aspect ratio (`width / height`) for a live window preview
/// tile so portrait terminals and ultrawide editors preserve real proportions.
double computeSwitcherPreviewAspectRatio(double? width, double? height) {
  if (width == null ||
      height == null ||
      !width.isFinite ||
      !height.isFinite ||
      width <= 0.0 ||
      height <= 0.0) {
    return 16.0 / 10.0;
  }
  return (width / height).clamp(0.65, 2.15).toDouble();
}

/// Computes the proportional thumbnail card width for [aspectRatio] at a
/// uniform row preview [previewHeight].
double computeSwitcherThumbnailWidth({
  required double aspectRatio,
  required double previewHeight,
  double minWidth = 112.0,
  double maxWidth = 264.0,
}) => (previewHeight * aspectRatio + 14.0).clamp(minWidth, maxWidth).toDouble();

/// Resolves a clean short application label for icon-bar switchers: prefers
/// desktop [appName], then humanizes reverse-DNS [appId], falling back to
/// [windowTitle].
String resolveSwitcherAppLabel({
  required String? appName,
  required String windowTitle,
  required String appId,
}) {
  final cleanName = appName?.trim() ?? '';
  if (cleanName.isNotEmpty) return cleanName;
  final cleanId = appId.trim();
  if (cleanId.isNotEmpty) {
    final withoutDesktop = cleanId.toLowerCase().endsWith('.desktop')
        ? cleanId.substring(0, cleanId.length - 8)
        : cleanId;
    final segment = withoutDesktop.contains('.')
        ? withoutDesktop.split('.').last.trim()
        : withoutDesktop;
    if (segment.isNotEmpty) {
      return segment[0].toUpperCase() + segment.substring(1);
    }
  }
  final cleanTitle = windowTitle.trim();
  if (cleanTitle.isNotEmpty) return cleanTitle;
  return cleanId;
}
