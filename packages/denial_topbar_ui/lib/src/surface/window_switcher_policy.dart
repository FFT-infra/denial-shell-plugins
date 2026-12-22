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
