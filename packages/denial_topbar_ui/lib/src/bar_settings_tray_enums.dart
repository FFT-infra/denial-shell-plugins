part of 'bar_settings.dart';

enum BarWorkspaceStyle { dots, numbers }

/// How collected system-tray icons are presented.
enum BarTrayFold {
  /// Slides folded icons out behind a chevron button in the bar.
  inline,

  /// Reveals folded icons inline when the pointer rests over the handle.
  hover,

  /// Opens folded icons inside a compact grid popover under a tray button.
  popover,

  /// Opens folded icons in one horizontal floating capsule row (Ice-bar style).
  floatingBar,

  /// Opens folded icons in a KDE Plasma-style two-column labeled drawer.
  labeledDrawer,

  /// Moves folded icons out of the bar and into Control Centre.
  controlCenter;

  String get key => name;

  static BarTrayFold parse(
    Object? value, {
    BarTrayFold fallback = BarTrayFold.inline,
  }) => switch (value) {
    'hover' || 'hoverPill' => BarTrayFold.hover,
    'popover' || 'gridPopover' || 'gridFlyout' => BarTrayFold.popover,
    'floatingBar' || 'shelf' => BarTrayFold.floatingBar,
    'labeledDrawer' => BarTrayFold.labeledDrawer,
    'controlCenter' => BarTrayFold.controlCenter,
    'inline' => BarTrayFold.inline,
    _ => fallback,
  };
}

/// Modifier key required to drag-reorder or move icons directly on the bar.
enum BarTrayDragModifier {
  alt,
  shift,
  superKey,
  ctrl,
  none;

  String get key => name;

  static BarTrayDragModifier parse(
    Object? value, {
    BarTrayDragModifier fallback = BarTrayDragModifier.alt,
  }) => switch (value) {
    'alt' => BarTrayDragModifier.alt,
    'shift' => BarTrayDragModifier.shift,
    'superKey' || 'super' || 'meta' => BarTrayDragModifier.superKey,
    'ctrl' || 'control' => BarTrayDragModifier.ctrl,
    'none' => BarTrayDragModifier.none,
    _ => fallback,
  };
}

/// Visual glyph shown between collapsed/visible tray sections.
enum BarTrayDividerStyle {
  chevron,
  dot,
  none;

  String get key => name;

  static BarTrayDividerStyle parse(
    Object? value, {
    BarTrayDividerStyle fallback = BarTrayDividerStyle.chevron,
  }) => switch (value) {
    'chevron' => BarTrayDividerStyle.chevron,
    'dot' => BarTrayDividerStyle.dot,
    'none' => BarTrayDividerStyle.none,
    _ => fallback,
  };
}

/// Strategy used to automatically re-hide expanded tray sections.
enum BarTrayRehideStrategy {
  smart,
  timed,
  focusedApp;

  String get key => name;

  static BarTrayRehideStrategy parse(
    Object? value, {
    BarTrayRehideStrategy fallback = BarTrayRehideStrategy.smart,
  }) => switch (value) {
    'smart' => BarTrayRehideStrategy.smart,
    'timed' => BarTrayRehideStrategy.timed,
    'focusedApp' || 'focus' => BarTrayRehideStrategy.focusedApp,
    _ => fallback,
  };
}

/// Anchoring mode for the floating tray shelf below the menu bar.
enum BarTrayFloatingLocation {
  dynamic,
  mousePointer,
  triggerIcon;

  String get key => name;

  static BarTrayFloatingLocation parse(
    Object? value, {
    BarTrayFloatingLocation fallback = BarTrayFloatingLocation.dynamic,
  }) => switch (value) {
    'dynamic' => BarTrayFloatingLocation.dynamic,
    'mousePointer' || 'pointer' => BarTrayFloatingLocation.mousePointer,
    'triggerIcon' || 'icon' => BarTrayFloatingLocation.triggerIcon,
    _ => fallback,
  };
}

/// Splits [trayIds] into icons that stay directly on the bar (`visible`)
/// and icons gathered into the collection target (`folded`).
///
/// When [BarSettings.trayAutoHideByFreq] is enabled, items whose recorded
/// click count in [usageCounts] is below [BarSettings.trayAutoHideThreshold]
/// are folded automatically (unless excluded via [BarSettings.trayNever] or
/// pinned via [BarSettings.trayShown]).
({List<String> visible, List<String> folded}) partitionTrayIds(
  List<String> trayIds, {
  required BarSettings settings,
  required String Function(String id) resolveKey,
  Map<String, int> usageCounts = const <String, int>{},
}) {
  bool listed(Iterable<String> keys, String id) {
    final resolved = resolveKey(id);
    for (final entry in keys) {
      if (entry == resolved || entry == id) return true;
    }
    return false;
  }

  bool lowUsage(String id) {
    if (!settings.trayAutoHideByFreq) return false;
    final key = resolveKey(id);
    final hits = usageCounts[key] ?? usageCounts[id] ?? 0;
    return hits < settings.trayAutoHideThreshold;
  }

  final tucked = <String>[];
  final shown = <String>[];
  for (final id in trayIds) {
    if (listed(settings.trayNever, id)) continue;
    if (listed(settings.trayShown, id)) {
      shown.add(id);
      continue;
    }
    if (listed(settings.trayAlwaysHidden, id)) continue;
    if (settings.collapseItems || listed(settings.trayHidden, id) || lowUsage(id)) {
      tucked.add(id);
    } else {
      shown.add(id);
    }
  }
  if (tucked.isNotEmpty) {
    return (visible: shown, folded: tucked);
  }
  return (visible: shown, folded: const <String>[]);
}

const List<String> _legacyDefaultControls = <String>[
  'wifi',
  'media',
  'bluetooth',
  'focus',
  'dark',
  'night',
  'screenshot',
  'power',
  'recording',
  'display',
  'sound',
];

const List<String> defaultControls = <String>[
  ..._legacyDefaultControls,
  'session',
];

const List<String> defaultWidgets = <String>['calendar', 'worldclock'];

const List<String> defaultStatusOrder = barStatusItems;

const List<String> defaultVitalsMetrics = <String>['cpu', 'ram', 'temp'];

const List<String> defaultAboutFields = <String>[
  'chip',
  'memory',
  'disk',
  'display',
  'os',
];

const Set<String> _knownAboutFields = <String>{
  'chip',
  'gpu',
  'memory',
  'disk',
  'display',
  'os',
  'kernel',
  'host',
  'uptime',
  'shell',
};

/// Action triggered when double-clicking or middle-clicking empty bar space.
enum BarEmptyClickAction {
  none,
  overview,
  controlCentre,
  notifications,
  toggleAutoHide,
  toggleDnd,
  toggleCaffeine,
  toggleTrayFold,
  toggleTrayAlwaysHidden,
  searchTrayItems,
  lockScreen;

  String get key => name;

  static BarEmptyClickAction parse(Object? value) => switch (value) {
    'overview' => BarEmptyClickAction.overview,
    'controlCentre' => BarEmptyClickAction.controlCentre,
    'notifications' => BarEmptyClickAction.notifications,
    'toggleAutoHide' => BarEmptyClickAction.toggleAutoHide,
    'toggleDnd' => BarEmptyClickAction.toggleDnd,
    'toggleCaffeine' => BarEmptyClickAction.toggleCaffeine,
    'toggleTrayFold' => BarEmptyClickAction.toggleTrayFold,
    'toggleTrayAlwaysHidden' => BarEmptyClickAction.toggleTrayAlwaysHidden,
    'searchTrayItems' => BarEmptyClickAction.searchTrayItems,
    'lockScreen' => BarEmptyClickAction.lockScreen,
    _ => BarEmptyClickAction.none,
  };
}

/// Native macOS-style visibility mode for dynamic built-in menu bar items
/// (Sound, Keyboard layout, Now Playing).
enum BarStatusVisibility {
  always,
  whenActive,
  never;

  String get key => name;

  static BarStatusVisibility parse(
    Object? value, {
    BarStatusVisibility fallback = BarStatusVisibility.always,
  }) => switch (value) {
    'always' => BarStatusVisibility.always,
    'whenActive' => BarStatusVisibility.whenActive,
    'never' => BarStatusVisibility.never,
    _ => fallback,
  };
}

/// Pure-Dart routing rule for live system HUDs (volume, brightness, charging,
/// connectivity): when the Dynamic Island is present in the bar, HUDs route
/// exclusively to the Island; when the Island is off, they fall back to the
/// macOS Tahoe top-right floating HUD capsule unless an open panel already
/// displays the same control.
bool barHudShouldRouteToTopRight({
  required bool islandInBar,
  required bool activityEnabled,
  bool panelCoversHud = false,
}) => !islandInBar && activityEnabled && !panelCoversHud;

/// Action triggered when scrolling over empty bar space.
enum BarEmptyScrollAction {
  none,
  switchWorkspace,
  volume,
  brightness;

  String get key => name;

  static BarEmptyScrollAction parse(Object? value) => switch (value) {
    'switchWorkspace' => BarEmptyScrollAction.switchWorkspace,
    'volume' => BarEmptyScrollAction.volume,
    'brightness' => BarEmptyScrollAction.brightness,
    _ => BarEmptyScrollAction.none,
  };
}

List<String> _sanitizeAboutFields(Object? raw) {
  if (raw is! List) return defaultAboutFields;
  final out = <String>[];
  for (final item in raw) {
    if (item is String &&
        _knownAboutFields.contains(item) &&
        !out.contains(item)) {
      out.add(item);
    }
  }
  return List<String>.unmodifiable(out);
}

String _sanitizeAboutImageFit(Object? raw) =>
    raw == 'cover' ? 'cover' : 'contain';

const Object _keep = Object();

const int barAutoHideDelayMin = 0;
const int barAutoHideDelayMax = 600;
const int barAutoHideDelayDefault = 120;

int clampAutoHideDelay(Object? value) => value is num
    ? value.round().clamp(barAutoHideDelayMin, barAutoHideDelayMax)
    : barAutoHideDelayDefault;

String? _normalizeOptionalText(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
