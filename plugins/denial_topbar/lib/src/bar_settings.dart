import 'dart:io';

import 'package:denial_shell_kit/kit_store.dart';

import 'bar_zones.dart';
import 'system_menu_icon_data.dart';
import 'tray_collapse.dart';
import 'workspace_names.dart';

export 'bar_zones.dart';
export 'system_menu_icon_data.dart';
export 'tray_collapse.dart';
export 'workspace_names.dart' show WorkspaceLabelStyle, WorkspaceNames;

/// Canonical request identifiers dispatched across the top bar's surfaces,
/// panels, island, and actions.
abstract final class BarRequests {
  static const String workspaceOverview = 'workspaceOverview';
  static const String nextWorkspace = 'nextWorkspace';
  static const String prevWorkspace = 'prevWorkspace';
  static const String workspacePrefix = 'workspace';
  static const String clipboard = 'clipboard';
  static const String caffeine = 'caffeine';
  static const String dnd = 'dnd';
  static const String widgetGallery = 'widgetGallery';
  static const String toggleIsland = 'toggleIsland';
  static const String toggleBarAutoHide = 'toggleBarAutoHide';
  static const String toggleNightLight = 'toggleNightLight';
  static const String pickColor = 'pickColor';
  static const String takeScreenshot = 'takeScreenshot';
  static const String toggleTrayFold = 'toggleTrayFold';
  static const String toggleTrayAlwaysHidden = 'toggleTrayAlwaysHidden';
  static const String searchTrayItems = 'searchTrayItems';
  static const String toggleTrayAutoRehide = 'toggleTrayAutoRehide';
}

/// Where the workspace switcher lives.
///
/// macOS has no workspace switcher in its menu bar, so this is an addition.
/// The island is the default because it keeps the bar's three clusters intact;
/// the other placements are fallbacks for people who turn the island off.
enum BarWorkspacePlacement {
  island,
  leading,
  trailing,
  hidden;

  String get key => name;

  static BarWorkspacePlacement parse(
    Object? value, {
    BarWorkspacePlacement fallback = BarWorkspacePlacement.island,
  }) => switch (value) {
    'island' => BarWorkspacePlacement.island,
    'leading' => BarWorkspacePlacement.leading,
    'trailing' => BarWorkspacePlacement.trailing,
    'hidden' => BarWorkspacePlacement.hidden,
    _ => fallback,
  };
}

/// Ground behind the bar.
///
/// macOS ships the menu bar with no background and only offers an optional
/// wallpaper-tinted plate. `plate` reproduces that plate, `glass` uses the
/// compositor's backdrop blur, and `none` keeps the type straight on the
/// wallpaper.
enum BarGround {
  none,
  plate,
  glass;

  String get key => name;

  static BarGround parse(
    Object? value, {
    BarGround fallback = BarGround.none,
  }) => switch (value) {
    'none' => BarGround.none,
    'plate' => BarGround.plate,
    'glass' => BarGround.glass,
    _ => fallback,
  };
}

/// Whether the bar is attached to the edge or floats as a capsule.
enum BarLayout {
  attached,
  floating;

  String get key => name;

  static BarLayout parse(
    Object? value, {
    BarLayout fallback = BarLayout.attached,
  }) => switch (value) {
    'floating' => BarLayout.floating,
    _ => BarLayout.attached,
  };
}

/// The outline of the bar.
enum BarShape {
  /// Edge to edge along the screen.
  strip,

  /// One capsule, clear of the screen edge.
  floating,

  /// A plate of its own under every zone, with the wallpaper between them.
  islands;

  String get key => name;

  /// Null when [value] names no shape, so a file from before shapes falls
  /// back to its layout.
  static BarShape? parse(Object? value) => switch (value) {
    'strip' => BarShape.strip,
    'floating' => BarShape.floating,
    'islands' => BarShape.islands,
    _ => null,
  };
}

/// Which screen edge the top bar sits on, or `auto` to follow the host layout.
enum BarSide {
  auto,
  top,
  bottom,
  left,
  right;

  String get key => name;

  static BarSide parse(Object? value) => switch (value) {
    'top' => BarSide.top,
    'bottom' => BarSide.bottom,
    'left' => BarSide.left,
    'right' => BarSide.right,
    _ => BarSide.auto,
  };
}

/// How a plate ends.
enum BarCap {
  round,
  square,

  /// Pointed; separators inside a zone become points too.
  arrow;

  String get key => name;

  static BarCap parse(Object? value) => switch (value) {
    'square' => BarCap.square,
    'arrow' => BarCap.arrow,
    _ => BarCap.round,
  };
}

/// Foreground text & icon polarity for the top menu bar.
enum BarInkMode {
  /// Automatically samples the wallpaper strip behind the bar (macOS style).
  auto,

  /// Always white text & icons.
  light,

  /// Always black text & icons.
  dark;

  String get key => name;

  static BarInkMode parse(Object? value) => switch (value) {
    'light' => BarInkMode.light,
    'dark' => BarInkMode.dark,
    _ => BarInkMode.auto,
  };
}

/// Where the plate takes its colour from.
enum BarGroundTint {
  /// The neutral that matches the wallpaper's lightness.
  wallpaper,

  /// The theme's panel colour.
  panel,

  /// The wallpaper's neutral with the accent washed in.
  accent;

  String get key => name;

  static BarGroundTint parse(Object? value) => switch (value) {
    'panel' => BarGroundTint.panel,
    'accent' => BarGroundTint.accent,
    _ => BarGroundTint.wallpaper,
  };
}

enum BarBorderColour {
  /// A faint line in the bar's ink.
  ink,
  accent;

  String get key => name;

  static BarBorderColour parse(Object? value) =>
      value == 'accent' ? BarBorderColour.accent : BarBorderColour.ink;
}

/// How individual parts inside the bar are backed.
enum BarPartPill {
  none,
  uniform,
  tinted,
  split;

  String get key => name;

  static BarPartPill parse(Object? value) => switch (value) {
    'uniform' => BarPartPill.uniform,
    'tinted' => BarPartPill.tinted,
    'split' => BarPartPill.split,
    _ => BarPartPill.none,
  };
}

/// How percentage readouts behave on Control Centre Display & Sound sliders.
enum BarCcSliderReading {
  followLook,
  whileDragging,
  always,
  hidden;

  String get key => name;

  static BarCcSliderReading parse(Object? value) => switch (value) {
    'whileDragging' => BarCcSliderReading.whileDragging,
    'always' => BarCcSliderReading.always,
    'hidden' => BarCcSliderReading.hidden,
    _ => BarCcSliderReading.followLook,
  };
}

/// How detail pages (Wi-Fi, Bluetooth, Sound, Display) size in Control Centre.
enum BarCcDetailLayout {
  followLook,
  compactPopover,
  fullPanel;

  String get key => name;

  static BarCcDetailLayout parse(Object? value) => switch (value) {
    'compactPopover' => BarCcDetailLayout.compactPopover,
    'fullPanel' => BarCcDetailLayout.fullPanel,
    _ => BarCcDetailLayout.followLook,
  };
}

/// Glass tint & rim contrast mode for floating Control Centre modules.
enum BarCcGlassContrast {
  followPreset,
  smoked,
  clear;

  String get key => name;

  static BarCcGlassContrast parse(Object? value) => switch (value) {
    'smoked' => BarCcGlassContrast.smoked,
    'clear' => BarCcGlassContrast.clear,
    _ => BarCcGlassContrast.followPreset,
  };
}

/// Control Centre open & close transition style.
enum BarCcOpenMotion {
  dissolve,
  softBloom,
  cascade,
  spring,
  instant;

  String get key => name;

  static BarCcOpenMotion parse(Object? value) => switch (value) {
    'softBloom' => BarCcOpenMotion.softBloom,
    'cascade' => BarCcOpenMotion.cascade,
    'spring' => BarCcOpenMotion.spring,
    'instant' => BarCcOpenMotion.instant,
    _ => BarCcOpenMotion.dissolve,
  };
}

/// Transition style for status popovers opened directly from the menu bar
/// (Wi-Fi, Bluetooth, Sound, Battery, etc.).
enum BarPopoverMotion {
  subtle,
  softBloom,
  spring,
  instant;

  String get key => name;

  static BarPopoverMotion parse(Object? value) => switch (value) {
    'softBloom' => BarPopoverMotion.softBloom,
    'spring' => BarPopoverMotion.spring,
    'instant' => BarPopoverMotion.instant,
    _ => BarPopoverMotion.subtle,
  };
}

/// What hovering the workspace indicator reveals.
enum BarWorkspacePreviewMode {
  overview,
  focusedSpace,
  tooltip;

  String get key => name;

  static BarWorkspacePreviewMode parse(
    Object? value, {
    BarWorkspacePreviewMode fallback = BarWorkspacePreviewMode.overview,
  }) => switch (value) {
    'overview' => BarWorkspacePreviewMode.overview,
    'focusedSpace' => BarWorkspacePreviewMode.focusedSpace,
    'tooltip' => BarWorkspacePreviewMode.tooltip,
    _ => fallback,
  };
}

/// When window titles appear over overview thumbnails.
enum BarOverviewWindowTitles {
  hover,
  always,
  never;

  String get key => name;

  static BarOverviewWindowTitles parse(
    Object? value, {
    BarOverviewWindowTitles fallback = BarOverviewWindowTitles.hover,
  }) => switch (value) {
    'hover' => BarOverviewWindowTitles.hover,
    'always' => BarOverviewWindowTitles.always,
    'never' => BarOverviewWindowTitles.never,
    _ => fallback,
  };
}

/// Card sizing preset in the workspace overview.
enum BarOverviewCardSize {
  compact,
  standard,
  large;

  String get key => name;

  static BarOverviewCardSize parse(
    Object? value, {
    BarOverviewCardSize fallback = BarOverviewCardSize.standard,
  }) => switch (value) {
    'compact' => BarOverviewCardSize.compact,
    'standard' => BarOverviewCardSize.standard,
    'large' => BarOverviewCardSize.large,
    _ => fallback,
  };
}

/// Auto-hide strategy for the top bar.
enum BarAutoHideMode {
  never,
  always,
  dodgeActive,
  dodgeMaximized,
  dodgeAll;

  String get key => name;

  static BarAutoHideMode? tryParse(Object? value) => switch (value) {
    'never' => BarAutoHideMode.never,
    'always' => BarAutoHideMode.always,
    'dodgeActive' => BarAutoHideMode.dodgeActive,
    'dodgeMaximized' => BarAutoHideMode.dodgeMaximized,
    'dodgeAll' => BarAutoHideMode.dodgeAll,
    _ => null,
  };

  static BarAutoHideMode parse(
    Object? value, {
    BarAutoHideMode fallback = BarAutoHideMode.never,
  }) => tryParse(value) ?? fallback;
}

/// Action performed when scrolling over the collapsed Dynamic Island.
enum BarIslandScrollAction {
  volume,
  brightness,
  track,
  none;

  String get key => name;

  static BarIslandScrollAction parse(
    Object? value, {
    BarIslandScrollAction fallback = BarIslandScrollAction.volume,
  }) => switch (value) {
    'volume' => BarIslandScrollAction.volume,
    'brightness' => BarIslandScrollAction.brightness,
    'track' => BarIslandScrollAction.track,
    'none' => BarIslandScrollAction.none,
    _ => fallback,
  };
}

/// The bar's adjustable measures: the least and most each may be, and what
/// it is until changed. Every default is what the bar measured before the
/// setting existed.
abstract final class BarMetric {
  static const int islandFadeDelayMsMin = 200;
  static const int islandFadeDelayMsMax = 2000;
  static const int islandFadeDelayMs = 600;

  static const int islandLongPressMsMin = 150;
  static const int islandLongPressMsMax = 600;
  static const int islandLongPressMs = 280;

  static const int islandHoverIntentMsMin = 0;
  static const int islandHoverIntentMsMax = 800;
  static const int islandHoverIntentMs = 180;

  static const int islandLeaveGraceMsMin = 30;
  static const int islandLeaveGraceMsMax = 600;
  static const int islandLeaveGraceMs = 120;

  static const int islandHudHoldMsMin = 500;
  static const int islandHudHoldMsMax = 6000;
  static const int islandHudHoldMs = 2000;

  static const int islandStatusHoldMsMin = 500;
  static const int islandStatusHoldMsMax = 8000;
  static const int islandStatusHoldMs = 2600;

  static const double islandScrollStepMin = 0.01;
  static const double islandScrollStepMax = 0.25;
  static const double islandScrollStep = 0.05;

  /// The resting island's width, as a percentage of what the look gives it.
  static const int islandWidthMin = 60;
  static const int islandWidthMax = 220;
  static const int islandWidth = 100;

  /// The sets of timers the island's home card can offer, in minutes.
  static const List<List<int>> islandTimerSets = <List<int>>[
    <int>[1, 3, 5],
    <int>[5, 15, 25],
    <int>[10, 20, 30],
    <int>[25, 50, 90],
  ];

  static const int workspacePreviewDelayMsMin = 0;
  static const int workspacePreviewDelayMsMax = 1500;
  static const int workspacePreviewDelayMs = 320;

  static const int workspacePreviewLeaveGraceMsMin = 50;
  static const int workspacePreviewLeaveGraceMsMax = 1000;
  static const int workspacePreviewLeaveGraceMs = 220;

  static const int overviewLiveLimitMin = 0;
  static const int overviewLiveLimitMax = 8;
  static const int overviewLiveLimit = 6;

  static const int barRevealDelayMsMin = 0;
  static const int barRevealDelayMsMax = 1000;
  static const int barRevealDelayMs = 120;

  static const int barHideDelayMsMin = 100;
  static const int barHideDelayMsMax = 4000;
  static const int barHideDelayMs = 700;

  static const double windowTitleMaxWidthMin = 80;
  static const double windowTitleMaxWidthMax = 500;
  static const double windowTitleMaxWidth = 220;

  static const double statusScrollStepMin = 0.01;
  static const double statusScrollStepMax = 0.25;
  static const double statusScrollStep = 0.05;

  static const int clipboardLimitMin = 5;
  static const int clipboardLimitMax = 100;
  static const int clipboardLimit = 30;

  static const int ncWidgetColumnsMin = 1;
  static const int ncWidgetColumnsMax = 3;
  static const int ncWidgetColumns = 2;

  static const int barTooltipDelayMsMin = 0;
  static const int barTooltipDelayMsMax = 2000;
  static const int barTooltipDelayMs = 600;

  static const double aboutImageHeightMin = 64;
  static const double aboutImageHeightMax = 240;
  static const double aboutImageHeight = 128;

  static const double aboutImageRadiusMin = 0;
  static const double aboutImageRadiusMax = 48;
  static const double aboutImageRadius = 16;

  static const double textScaleMin = 0.8;
  static const double textScaleMax = 1.4;
  static const double textScale = 1;

  static const double partGapMin = 0;
  static const double partGapMax = 16;
  static const double partGap = 6;

  static const double edgeMarginMin = 0;
  static const double edgeMarginMax = 16;
  static const double edgeMargin = 6;

  static const double endInsetMin = 0;
  static const double endInsetMax = 48;

  static const double contentPaddingMin = 0;
  static const double contentPaddingMax = 24;
  static const double contentPadding = 0;

  static const double cornerRadiusMin = 0;
  static const double cornerRadiusMax = 20;
  static const double cornerRadius = 14;

  static const double borderWidthMin = 0;
  static const double borderWidthMax = 3;
  static const double hairline = 0.8;

  static const double barHeightMin = 24;
  static const double barHeightMax = 48;

  static const double opacityMin = 0.05;
  static const double opacityMax = 1;
  static const double opacity = 0.55;
}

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
    'popover' || 'gridFlyout' => BarTrayFold.popover,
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

List<Map<String, Object?>> _sanitizeCustomTileList(Object? raw) {
  if (raw is! List) return const <Map<String, Object?>>[];
  final items = <Map<String, Object?>>[];
  for (final entry in raw) {
    final map = sanitizeOptionMap(entry);
    if (map.isNotEmpty) items.add(map);
  }
  return List<Map<String, Object?>>.unmodifiable(items);
}

class BarSettings {
  const BarSettings({
    this.shape = BarShape.strip,
    this.barSide = BarSide.auto,
    this.cap = BarCap.round,
    this.ground = BarGround.none,
    this.groundOpacity = BarMetric.opacity,
    this.groundTint = BarGroundTint.wallpaper,
    this.inkMode = BarInkMode.auto,
    this.borderWidth = 0,
    this.borderColour = BarBorderColour.ink,
    this.textScale = BarMetric.textScale,
    this.partGap = BarMetric.partGap,
    this.edgeMargin = BarMetric.edgeMargin,
    this.endInset,
    this.contentPadding = BarMetric.contentPadding,
    this.cornerRadius = BarMetric.cornerRadius,
    this.partPill = BarPartPill.none,
    this.barHeight,
    this.concaveEdge = false,
    this.islandNotch = false,
    this.islandEnabled = true,
    this.islandHoverPeek = true,
    this.islandHoverFade = false,
    this.islandCursorAbsorb = true,
    this.islandNoticeSeconds = 5,
    this.islandFadeDelayMs = BarMetric.islandFadeDelayMs,
    this.islandLongPressMs = BarMetric.islandLongPressMs,
    this.islandHoverIntentMs = BarMetric.islandHoverIntentMs,
    this.islandLeaveGraceMs = BarMetric.islandLeaveGraceMs,
    this.islandHudHoldMs = BarMetric.islandHudHoldMs,
    this.islandStatusHoldMs = BarMetric.islandStatusHoldMs,
    this.islandScrollAction = BarIslandScrollAction.volume,
    this.islandScrollStep = BarMetric.islandScrollStep,
    this.islandLyricsEnabled = true,
    this.islandOnlineLyrics = false,
    this.islandCompactLyrics = false,
    this.islandNotchLabel,
    this.islandWidth = BarMetric.islandWidth,
    this.islandTimerSet = 1,
    this.activityMedia = true,
    this.activityCharging = true,
    this.activityNotifications = true,
    this.workspacePlacement = BarWorkspacePlacement.island,
    this.showSystemMenu = true,
    this.showAppMenu = true,
    bool clockShowDate = true,
    bool? showClockDate,
    this.showTray = true,
    this.showWifi = true,
    BarStatusVisibility? volumeVisibility,
    bool showVolume = true,
    this.mediaVisibility = BarStatusVisibility.always,
    this.showBattery = true,
    this.showBatteryPercent = false,
    this.showNotifications = true,
    this.showControlCenter = true,
    this.showSettingsButton = false,
    BarAutoHideMode? barAutoHideMode,
    bool autoHide = false,
    this.autoHideDelayMs = barAutoHideDelayDefault,
    this.barRevealDelayMs = BarMetric.barRevealDelayMs,
    this.barHideDelayMs = BarMetric.barHideDelayMs,
    this.recentsClearedAt = 0,
    this.trayColour = false,
    this.mergedNotificationCenter = true,
    this.collapseItems = false,
    this.collapseAutoSeconds = 15,
    this.trayFold = BarTrayFold.inline,
    this.trayShown = const <String>{},
    this.trayAlwaysHidden = const <String>{},
    this.trayOrder = const <String>[],
    this.trayShowDivider = false,
    this.trayHighlightHidden = false,
    this.trayInlineHoverExpand = false,
    this.trayExpandOnScroll = true,
    this.trayAutoRehideOnOutsideClick = true,
    this.trayCollapseBuiltinStatus = false,
    this.trayAutoHideByFreq = false,
    this.trayAutoHideThreshold = 3,
    this.trayEnableAlwaysHidden = true,
    this.trayDragModifier = BarTrayDragModifier.alt,
    this.trayShowAllOnDrag = true,
    this.trayModClickAlwaysHidden = true,
    this.trayDoubleClickAlwaysHidden = true,
    this.trayHoverDelayMs = 150,
    this.trayDividerStyle = BarTrayDividerStyle.chevron,
    this.trayRehideStrategy = BarTrayRehideStrategy.smart,
    this.trayTempShowSeconds = 8,
    this.trayFloatingLocation = BarTrayFloatingLocation.dynamic,
    this.trayItemSpacingOffset = 0,
    this.trayHideAppMenusWhenCrowded = false,
    this.traySurfaceAttentionItems = false,
    this.showBluetooth = true,
    this.showKeyboard = true,
    this.keyboardAlwaysShow = false,
    this.showSearch = true,
    this.showClipboard = false,
    this.clipboardLimit = BarMetric.clipboardLimit,
    this.bellShowUnreadCount = true,
    this.activityHud = true,
    this.workspaceScroll = true,
    this.workspaceScrollWrap = true,
    this.workspaceScrollReverse = false,
    this.workspaceShowEmpty = true,
    this.workspacePreview = true,
    this.workspacePreviewDelayMs = BarMetric.workspacePreviewDelayMs,
    this.workspacePreviewHoverClose = true,
    this.workspacePreviewLeaveGraceMs = BarMetric.workspacePreviewLeaveGraceMs,
    this.workspacePreviewMode = BarWorkspacePreviewMode.overview,
    this.workspaceTapActiveOpensOverview = true,
    this.workspaceShowWindowDots = true,
    this.workspaceNames = const <int, String>{},
    this.overviewShowMinimised = true,
    this.overviewMiddleClickCloses = true,
    this.overviewLiveCurrentWorkspace = true,
    this.overviewLiveOtherWorkspaces = true,
    this.overviewLiveLimit = BarMetric.overviewLiveLimit,
    this.overviewCloseOnSwitch = true,
    this.overviewShowWindowTitles = BarOverviewWindowTitles.hover,
    this.overviewCardSize = BarOverviewCardSize.standard,
    this.overviewShowWallpaper = true,
    this.overviewCardWidth = 300,
    bool clockShowWeekday = true,
    bool? clockWeekday,
    this.clockFormat24h = true,
    this.clockShowSeconds = false,
    this.clockCustomFormat,
    this.windowTitleMaxWidth = BarMetric.windowTitleMaxWidth,
    this.windowTitleShowIcon = true,
    this.vitalsMetrics = defaultVitalsMetrics,
    this.vitalsShowIcons = true,
    this.widgetPeek = false,
    this.statusScrollVolumeStep = BarMetric.statusScrollStep,
    this.statusScrollBrightnessStep = BarMetric.statusScrollStep,
    BarWorkspaceStyle? workspaceStyle,
    WorkspaceLabelStyle? workspaceIndicatorStyle,
    this.activityRecording = true,
    this.activityStatus = true,
    this.activityTimer = true,
    this.activityProgress = true,
    this.islandSplit = true,
    this.islandSwipe = true,
    this.islandHome = true,
    this.showRecording = true,
    this.showMic = true,
    bool barTooltipEnabled = true,
    bool? tooltips,
    this.barTooltipDelayMs = BarMetric.barTooltipDelayMs,
    this.barShowAppIcon = false,
    this.barCompactMode = false,
    this.barStatusScrollActions = true,
    this.systemMenuIcon = 'auto',
    this.systemMenuIconPath = '',
    this.systemMenuIconColorful = false,
    this.systemMenuShowShellSettings = true,
    this.systemMenuShowWallpaper = false,
    this.systemMenuShowCaffeine = false,
    this.systemMenuShowShortcuts = false,
    this.aboutImagePath = '',
    this.aboutImageFit = 'contain',
    this.aboutImageHeight = BarMetric.aboutImageHeight,
    this.aboutImageRadius = BarMetric.aboutImageRadius,
    this.aboutFields = defaultAboutFields,
    this.barEmptyDoubleClickAction = BarEmptyClickAction.none,
    this.barEmptyMiddleClickAction = BarEmptyClickAction.none,
    this.barEmptyScrollAction = BarEmptyScrollAction.none,
    this.recentPlaces = true,
    this.trayHidden = const <String>[],
    this.trayNever = const <String>[],
    this.tileSizes = const <String>[],
    this.controls = defaultControls,
    this.widgets = defaultWidgets,
    this.statusOrder = defaultStatusOrder,
    this.ccCustomTiles = const <Map<String, Object?>>[],
    this.customBarModules = const <Map<String, Object?>>[],
    this.quickActionsCustom = const <Map<String, Object?>>[],
    this.ncWidgetColumns = BarMetric.ncWidgetColumns,
    this.ncShowDndToggle = true,
    this.ncShowFilterBar = false,
    this.ccShowPowerRow,
    this.ccSliderReading = BarCcSliderReading.followLook,
    this.ccDetailLayout = BarCcDetailLayout.followLook,
    this.ccGlassContrast = BarCcGlassContrast.followPreset,
    this.ccOpenMotion = BarCcOpenMotion.dissolve,
    this.popoverMotion = BarPopoverMotion.subtle,
    this.popoverNetworkDetails = false,
    this.widgetOptions = const <String, Map<String, Object?>>{},
    Map<String, Map<String, Object?>>? partOptions,
    this.explicitZones,
  }) : barTooltipEnabled = tooltips ?? barTooltipEnabled,
       clockShowDate = showClockDate ?? clockShowDate,
       clockShowWeekday = clockWeekday ?? clockShowWeekday,
       volumeVisibility =
           volumeVisibility ??
           (showVolume
               ? BarStatusVisibility.always
               : BarStatusVisibility.never),
       barAutoHideMode =
           barAutoHideMode ??
           (autoHide ? BarAutoHideMode.always : BarAutoHideMode.never),
       workspaceStyle =
           workspaceStyle ??
           (workspaceIndicatorStyle != null &&
                   workspaceIndicatorStyle != WorkspaceLabelStyle.dots
               ? BarWorkspaceStyle.numbers
               : BarWorkspaceStyle.dots),
       workspaceIndicatorStyle =
           workspaceIndicatorStyle ??
           (workspaceStyle == BarWorkspaceStyle.numbers
               ? WorkspaceLabelStyle.numbers
               : WorkspaceLabelStyle.dots),
       partOptions = partOptions ?? const <String, Map<String, Object?>>{};

  static const BarSettings defaults = BarSettings();

  final BarShape shape;
  final BarSide barSide;

  /// How a plate ends; a strip has no ends to shape.
  final BarCap cap;

  /// The setting shapes replaced, for builds that know only it.
  BarLayout get layout =>
      shape == BarShape.strip ? BarLayout.attached : BarLayout.floating;

  /// Plate opacity. XMacTahoe's Golden Gate preset sits at 55; a bar may now
  /// be fully opaque.
  final BarGround ground;
  final double groundOpacity;
  final BarGroundTint groundTint;
  final BarInkMode inkMode;

  /// The line around a plate, 0 for none.
  final double borderWidth;
  final BarBorderColour borderColour;
  bool get hairline => borderWidth > 0;

  /// Scales the type in the bar.
  final double textScale;

  /// Room between two parts.
  final double partGap;

  /// Room between a floating bar and the screen edge it sits on.
  final double edgeMargin;

  /// Room between the bar's two ends and the screen's sides. Null keeps the
  /// measures each shape had before this could be set.
  final double? endInset;

  /// Room between a plate's ends and its content.
  final double contentPadding;

  /// Corner radius of a floating plate with round caps.
  final double cornerRadius;

  /// Optional per-part pill backing style.
  final BarPartPill partPill;

  /// Optional override height of the bar in logical pixels (`null` = system).
  final double? barHeight;

  /// Concave inverted corner ears along an attached top strip.
  final bool concaveEdge;

  /// Flared top-edge hardware notch presentation for the Dynamic Island.
  final bool islandNotch;

  final bool islandEnabled;
  final bool islandHoverPeek;

  /// The compact island fades away under a resting pointer, to show what
  /// it covers; a click still opens it.
  final bool islandHoverFade;

  /// While hovered collapsed, the pointer cursor is absorbed into the pill
  /// with a soft trailing sheen and restored when expanded.
  final bool islandCursorAbsorb;

  /// How long a notice or a track change keeps the island open, in seconds.
  final int islandNoticeSeconds;

  /// How long the pointer rests on the compact island before it fades away,
  /// where fading under the pointer is on.
  final int islandFadeDelayMs;

  /// How long a press is held before it opens the island.
  final int islandLongPressMs;

  /// Hover intent delay before the island expands on pointer hover (0..800 ms).
  final int islandHoverIntentMs;

  /// Leave grace delay after the pointer exits an open island (30..600 ms).
  final int islandLeaveGraceMs;

  /// How long HUD volume/brightness overlays stay active in the island (500..6000 ms).
  final int islandHudHoldMs;

  /// How long one-line status notifications remain in the island (500..8000 ms).
  final int islandStatusHoldMs;

  /// Action triggered when scrolling over the collapsed Dynamic Island.
  final BarIslandScrollAction islandScrollAction;

  /// Scroll delta step for Dynamic Island scroll actions.
  final double islandScrollStep;

  /// Whether live track lyrics are displayed inside the expanded media island.
  final bool islandLyricsEnabled;

  /// Whether online lyric lookup is allowed when local lyrics are absent.
  final bool islandOnlineLyrics;

  /// Whether the active lyric line renders inside the compact media island pill.
  final bool islandCompactLyrics;

  /// Optional resting notch label shown inside the idle island.
  final String? islandNotchLabel;

  /// The resting island's width, as a percentage of what the look's own.
  final int islandWidth;

  /// Which of [BarMetric.islandTimerSets] the home card offers.
  final int islandTimerSet;

  List<int> get islandTimers => BarMetric.islandTimerSets[islandTimerSet];

  final bool activityMedia;
  final bool activityCharging;
  final bool activityNotifications;

  final BarWorkspacePlacement workspacePlacement;

  final bool showSystemMenu;
  final bool showAppMenu;
  final bool clockShowDate;
  bool get showClockDate => clockShowDate;
  final bool showTray;
  final bool showWifi;
  final BarStatusVisibility volumeVisibility;
  bool get showVolume => volumeVisibility != BarStatusVisibility.never;
  final BarStatusVisibility mediaVisibility;
  final bool showBattery;
  final bool showBatteryPercent;
  final bool showNotifications;
  final bool showControlCenter;
  final bool showSettingsButton;

  final BarAutoHideMode barAutoHideMode;
  bool get autoHide => barAutoHideMode != BarAutoHideMode.never;
  final int autoHideDelayMs;
  final int barRevealDelayMs;
  final int barHideDelayMs;

  /// Recent Items older than this (ms since epoch) stay out of the menu.
  final int recentsClearedAt;

  /// Tray icons keep their own colours instead of the bar's single ink.
  final bool trayColour;

  /// The clock opens notifications and widgets as one column.
  final bool mergedNotificationCenter;

  /// Tray items fold behind a handle; 0 seconds keeps them open until the
  /// handle is pressed again.
  final bool collapseItems;
  final int collapseAutoSeconds;
  final BarTrayFold trayFold;

  /// Automatically folds tray icons with fewer than [trayAutoHideThreshold]
  /// recorded clicks.
  final bool trayAutoHideByFreq;
  final int trayAutoHideThreshold;

  /// The collection style the bar acts on. Icons sent to Control Centre need
  /// its button in the bar; without it they open in a grid of their own, so
  /// no choice of settings leaves them out of reach.
  BarTrayFold get trayFoldInForce =>
      trayFold == BarTrayFold.controlCenter && !showControlCenter
      ? BarTrayFold.popover
      : trayFold;
  final bool showBluetooth;
  final bool showKeyboard;
  final bool keyboardAlwaysShow;

  /// Effective 3-state macOS visibility of the keyboard layout indicator.
  BarStatusVisibility get keyboardVisibility => !showKeyboard
      ? BarStatusVisibility.never
      : (keyboardAlwaysShow
            ? BarStatusVisibility.always
            : BarStatusVisibility.whenActive);

  final bool showSearch;

  /// Keeps the texts copied this session and shows them from a bar item.
  final bool showClipboard;
  final int clipboardLimit;
  final bool bellShowUnreadCount;
  final bool activityHud;
  final bool workspaceScroll;
  final bool workspaceScrollWrap;
  final bool workspaceScrollReverse;
  final bool workspaceShowEmpty;
  final bool workspacePreview;
  final int workspacePreviewDelayMs;
  final bool workspacePreviewHoverClose;
  final int workspacePreviewLeaveGraceMs;
  final BarWorkspacePreviewMode workspacePreviewMode;
  final bool workspaceTapActiveOpensOverview;
  final bool workspaceShowWindowDots;
  final Map<int, String> workspaceNames;

  /// Overview window layout and behaviour preferences.
  final bool overviewShowMinimised;
  final bool overviewMiddleClickCloses;
  final bool overviewLiveCurrentWorkspace;
  final bool overviewLiveOtherWorkspaces;
  final int overviewLiveLimit;
  final bool overviewCloseOnSwitch;
  final BarOverviewWindowTitles overviewShowWindowTitles;
  final BarOverviewCardSize overviewCardSize;
  final bool overviewShowWallpaper;
  final double overviewCardWidth;
  final bool clockShowWeekday;
  bool get clockWeekday => clockShowWeekday;
  final bool clockFormat24h;
  final bool clockShowSeconds;
  final String? clockCustomFormat;
  final double windowTitleMaxWidth;
  final bool windowTitleShowIcon;
  final List<String> vitalsMetrics;
  final bool vitalsShowIcons;

  /// When true, readout pills (vitals, media, caffeine, clipboard) rest as
  /// compact icons and slide open their text/numbers on hover.
  final bool widgetPeek;
  final double statusScrollVolumeStep;
  final double statusScrollBrightnessStep;
  final BarWorkspaceStyle workspaceStyle;
  final WorkspaceLabelStyle workspaceIndicatorStyle;

  /// Island activities beyond playback: screen recording, one-line status
  /// changes (Bluetooth, Wi-Fi, Focus), the timer, and application progress.
  final bool activityRecording;
  final bool activityStatus;
  final bool activityTimer;
  final bool activityProgress;

  /// A second live activity rides beside the pill; a sideways swipe swaps
  /// them; the resting pill opens a home card.
  final bool islandSplit;
  final bool islandSwipe;
  final bool islandHome;

  final bool showRecording;

  /// A dot in the bar while an application records from the microphone.
  final bool showMic;
  final bool barTooltipEnabled;
  bool get tooltips => barTooltipEnabled;
  final int barTooltipDelayMs;
  final bool barShowAppIcon;
  final bool barCompactMode;
  final bool barStatusScrollActions;
  final String systemMenuIcon;
  final String systemMenuIconPath;
  final bool systemMenuIconColorful;
  final bool systemMenuShowShellSettings;
  final bool systemMenuShowWallpaper;
  final bool systemMenuShowCaffeine;
  final bool systemMenuShowShortcuts;
  final String aboutImagePath;
  final String aboutImageFit;
  final double aboutImageHeight;
  final double aboutImageRadius;
  final List<String> aboutFields;
  final BarEmptyClickAction barEmptyDoubleClickAction;
  final BarEmptyClickAction barEmptyMiddleClickAction;
  final BarEmptyScrollAction barEmptyScrollAction;
  final bool recentPlaces;

  /// Tray items kept behind the chevron, pinned shown, always hidden, custom
  /// order, and ones never shown.
  final Set<String> trayShown;
  final Set<String> trayAlwaysHidden;
  final List<String> trayOrder;
  final bool trayShowDivider;
  final bool trayHighlightHidden;
  final bool trayInlineHoverExpand;
  final bool trayExpandOnScroll;
  final bool trayAutoRehideOnOutsideClick;
  final bool trayCollapseBuiltinStatus;
  final bool trayEnableAlwaysHidden;
  final BarTrayDragModifier trayDragModifier;
  final bool trayShowAllOnDrag;
  final bool trayModClickAlwaysHidden;
  final bool trayDoubleClickAlwaysHidden;
  final int trayHoverDelayMs;
  final BarTrayDividerStyle trayDividerStyle;
  final BarTrayRehideStrategy trayRehideStrategy;
  final int trayTempShowSeconds;
  final BarTrayFloatingLocation trayFloatingLocation;
  final double trayItemSpacingOffset;
  final bool trayHideAppMenusWhenCrowded;
  final bool traySurfaceAttentionItems;
  final List<String> trayHidden;
  final List<String> trayNever;

  /// Tiles and widgets the user resized, as `id:WxH`.
  final List<String> tileSizes;

  /// Control Centre tiles, widgets and status items, each in display order.
  final List<String> controls;
  final List<String> widgets;
  final List<String> statusOrder;

  /// User-defined Control Centre custom tiles.
  final List<Map<String, Object?>> ccCustomTiles;

  /// User-defined Waybar-style custom bar modules (`custom.*`).
  final List<Map<String, Object?>> customBarModules;

  /// User-defined buttons for the Quick Actions widget.
  final List<Map<String, Object?>> quickActionsCustom;

  /// Notification Centre widget grid column count (1..3), DND toggle, and filter bar.
  final int ncWidgetColumns;
  final bool ncShowDndToggle;
  final bool ncShowFilterBar;

  /// Optional Control Centre power strip override (`null` follows the active look).
  final bool? ccShowPowerRow;

  /// Control Centre customization overrides preserving full modularity across looks.
  final BarCcSliderReading ccSliderReading;
  final BarCcDetailLayout ccDetailLayout;
  final BarCcGlassContrast ccGlassContrast;
  final BarCcOpenMotion ccOpenMotion;
  final BarPopoverMotion popoverMotion;

  /// Whether Wi-Fi & Bluetooth popovers show secondary signal/band/Connected rows.
  final bool popoverNetworkDetails;

  /// Per-widget configuration options keyed by widget id.
  final Map<String, Map<String, Object?>> widgetOptions;

  /// Per-part configuration options keyed by bar part id.
  final Map<String, Map<String, Object?>> partOptions;

  /// The zones as the user arranged them, or null while the bar still
  /// follows the older settings that placed its parts.
  final BarZones? explicitZones;

  /// Effective per-part options combining top-level [partOptions] with any
  /// options attached directly to [explicitZones].
  Map<String, Map<String, Object?>> get effectivePartOptions {
    final zoneOptions = explicitZones?.partOptions;
    if (zoneOptions == null || zoneOptions.isEmpty) return partOptions;
    if (partOptions.isEmpty) return zoneOptions;
    return <String, Map<String, Object?>>{...zoneOptions, ...partOptions};
  }

  /// What the bar draws in its start, centre and end.
  BarZones get zones {
    final opts = effectivePartOptions;
    final explicit = explicitZones;
    if (explicit != null) {
      return (opts.isEmpty
              ? explicit
              : explicit.copyWith(partOptions: opts))
          .sanitized();
    }
    return BarZones.legacy(
      systemMenu: showSystemMenu,
      appMenu: showAppMenu,
      island: islandEnabled,
      workspaces: workspacePlacement.key,
      partOptions: opts,
    );
  }

  /// Returns options configured for bar part [id].
  Map<String, Object?> partOptionsFor(String id) =>
      effectivePartOptions[id] ?? const <String, Object?>{};

  /// Returns a new [BarSettings] with [options] set for bar part [id].
  BarSettings withPartOptions(String id, Map<String, Object?> options) {
    final next = Map<String, Map<String, Object?>>.of(effectivePartOptions);
    final cleaned = sanitizeOptionMap(options);
    if (cleaned.isEmpty || !BarPart.valid(id)) {
      next.remove(id);
    } else {
      next[id] = cleaned;
    }
    final sanitized = BarZones.sanitizePartOptions(next);
    return copyWith(
      partOptions: sanitized,
      zones: explicitZones?.copyWith(partOptions: sanitized),
    );
  }

  /// Updates one option [key] for bar part [id].
  BarSettings withPartOption(String id, String key, Object? value) {
    final current = Map<String, Object?>.of(partOptionsFor(id));
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    return withPartOptions(id, current);
  }

  /// Returns options configured for Notification Centre widget [id].
  Map<String, Object?> widgetOptionsFor(String id) =>
      widgetOptions[id] ?? const <String, Object?>{};

  /// Returns a new [BarSettings] with [options] set for widget [id].
  BarSettings withWidgetOptions(String id, Map<String, Object?> options) {
    final key = id.trim();
    if (key.isEmpty) return this;
    final next = Map<String, Map<String, Object?>>.of(widgetOptions);
    final cleaned = sanitizeOptionMap(options);
    if (cleaned.isEmpty) {
      next.remove(key);
    } else {
      next[key] = cleaned;
    }
    return copyWith(widgetOptions: next);
  }

  /// Updates one option [key] for widget [id].
  BarSettings withWidgetOption(String id, String key, Object? value) {
    final current = Map<String, Object?>.of(widgetOptionsFor(id));
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    return withWidgetOptions(id, current);
  }

  /// Custom label for 1-based workspace [index], or `null` if unset.
  String? workspaceName(int index) =>
      WorkspaceNames.customName(workspaceNames, index);

  /// Updates or clears the custom label for 1-based workspace [index].
  BarSettings withWorkspaceName(int index, String? name) =>
      copyWith(workspaceNames: WorkspaceNames.withName(workspaceNames, index, name));

  /// The island needs both its switch and a place in the centre.
  bool get showsIsland =>
      islandEnabled && zones.center.contains(BarPart.island);

  /// The switcher rides inside the island unless a zone holds it.
  bool get workspacesInIsland =>
      workspacePlacement == BarWorkspacePlacement.island &&
      !zones.contains(BarPart.workspaces);

  bool hasPart(String id) =>
      id == BarPart.island ? showsIsland : zones.contains(id);

  /// Shows or hides one of the parts that has had a switch of its own since
  /// before zones: the switch is kept, and arranged zones follow it.
  BarSettings withPart(String id, bool shown) {
    final next = switch (id) {
      BarPart.system => copyWith(showSystemMenu: shown),
      BarPart.app => copyWith(showAppMenu: shown),
      BarPart.island => copyWith(islandEnabled: shown),
      _ => this,
    };
    final zones = explicitZones;
    if (zones == null) return next;
    if (!shown) {
      // The island's switch alone hides it, so it keeps its place.
      return id == BarPart.island
          ? next
          : next.copyWith(zones: zones.without(id));
    }
    if (zones.contains(id)) return next;
    return next.copyWith(
      zones: switch (id) {
        BarPart.system => zones.inserted(0, id, 0),
        BarPart.app => zones.inserted(0, id),
        BarPart.island => zones.inserted(1, id, 0),
        _ => zones.inserted(2, id),
      },
    );
  }

  /// Where the switcher shows, as the older setting names it. Null when an
  /// arranged bar holds it in the centre, which that setting cannot say.
  BarWorkspacePlacement? get workspacesShownIn {
    final zones = explicitZones;
    if (zones == null) return workspacePlacement;
    return switch (zones.sanitized().zoneOf(BarPart.workspaces)) {
      0 => BarWorkspacePlacement.leading,
      2 => BarWorkspacePlacement.trailing,
      1 => null,
      _ =>
        workspacePlacement == BarWorkspacePlacement.island
            ? BarWorkspacePlacement.island
            : BarWorkspacePlacement.hidden,
    };
  }

  BarSettings withWorkspacePlacement(BarWorkspacePlacement placement) {
    final next = copyWith(workspacePlacement: placement);
    final zones = explicitZones?.without(BarPart.workspaces);
    if (zones == null) return next;
    return next.copyWith(
      zones: switch (placement) {
        BarWorkspacePlacement.leading => zones.inserted(
          0,
          BarPart.workspaces,
          zones.start.contains(BarPart.system) ? 1 : 0,
        ),
        BarWorkspacePlacement.trailing => zones.inserted(
          2,
          BarPart.workspaces,
          0,
        ),
        _ => zones,
      },
    );
  }

  /// The settings a preset decides, under the keys they are stored by, as
  /// the bar draws them now: the zones are the ones in force whether or not
  /// they were ever arranged, and an island that is switched off is not in
  /// them.
  Map<String, Object?> layoutJson() {
    final zones = this.zones;
    return <String, Object?>{
      'shape': shape.key,
      'barSide': barSide.key,
      'cap': cap.key,
      'ground': ground.key,
      'groundOpacity': groundOpacity,
      'groundTint': groundTint.key,
      'inkMode': inkMode.key,
      'borderWidth': borderWidth,
      'borderColour': borderColour.key,
      'textScale': textScale,
      'partGap': partGap,
      'edgeMargin': edgeMargin,
      'endInset': endInset,
      'contentPadding': contentPadding,
      'cornerRadius': cornerRadius,
      'partPill': partPill.key,
      'barHeight': barHeight,
      'concaveEdge': concaveEdge,
      'islandNotch': islandNotch,
      'workspaceStyle': workspaceStyle.name,
      'workspacePlacement': workspacesShownIn?.key,
      'collapseItems': collapseItems,
      'trayFold': trayFold.key,
      'trayShowDivider': trayShowDivider,
      'trayHighlightHidden': trayHighlightHidden,
      'trayCollapseBuiltinStatus': trayCollapseBuiltinStatus,
      'volumeVisibility': volumeVisibility.key,
      'mediaVisibility': mediaVisibility.key,
      'start': zones.start,
      'center': <String>[
        for (final id in zones.center)
          if (id != BarPart.island || islandEnabled) id,
      ],
      'end': zones.end,
    };
  }

  /// Alias for [withLayout] that applies layout/preset JSON over these settings.
  BarSettings applyLayoutJson(Map<String, Object?> layout) =>
      withLayout(layout);

  /// These settings with a preset's layout keys laid over them. Everything
  /// the preset does not name stays, and an island the preset places is
  /// switched on.
  BarSettings withLayout(Map<String, Object?> layout) {
    final json = <String, dynamic>{};
    writeJson(json);
    final merged = <String, dynamic>{...json, ...layout};
    if (layout.containsKey('workspaceStyle') &&
        !layout.containsKey('workspaceIndicatorStyle')) {
      merged['workspaceIndicatorStyle'] = layout['workspaceStyle'];
    }
    final next = BarSettings.fromJson(merged);
    return next.zones.center.contains(BarPart.island)
        ? next.copyWith(islandEnabled: true)
        : next;
  }

  /// Toggles visibility of a built-in right-side status item by its canonical
  /// [id] (`wifi`, `bluetooth`, `volume`, `battery`, `search`, `clipboard`,
  /// `notifications`, `keyboard`, `settings`, `controlcenter`).
  BarSettings withStatusItemVisible(String id, bool visible) => switch (id) {
    'wifi' => copyWith(showWifi: visible),
    'bluetooth' => copyWith(showBluetooth: visible),
    'volume' => copyWith(showVolume: visible),
    'battery' => copyWith(showBattery: visible),
    'search' => copyWith(showSearch: visible),
    'clipboard' => copyWith(showClipboard: visible),
    'notifications' => copyWith(showNotifications: visible),
    'keyboard' => copyWith(showKeyboard: visible),
    'settings' => copyWith(showSettingsButton: visible),
    'controlcenter' => copyWith(showControlCenter: visible),
    _ => this,
  };

  /// Sets the macOS 3-state visibility of the built-in Sound indicator.
  BarSettings withVolumeVisibility(BarStatusVisibility mode) =>
      copyWith(volumeVisibility: mode);

  /// Sets the macOS 3-state visibility of the built-in Keyboard layout indicator.
  BarSettings withKeyboardVisibility(BarStatusVisibility mode) =>
      switch (mode) {
        BarStatusVisibility.always => copyWith(
          showKeyboard: true,
          keyboardAlwaysShow: true,
        ),
        BarStatusVisibility.whenActive => copyWith(
          showKeyboard: true,
          keyboardAlwaysShow: false,
        ),
        BarStatusVisibility.never => copyWith(showKeyboard: false),
      };

  /// Sets the macOS 3-state visibility of the built-in Now Playing indicator.
  BarSettings withMediaVisibility(BarStatusVisibility mode) =>
      copyWith(mediaVisibility: mode);

  /// Returns a complete, immutable JSON representation of these settings.
  Map<String, Object?> toJson() {
    final json = <String, dynamic>{};
    writeJson(json);
    return Map<String, Object?>.unmodifiable(json);
  }

  /// Exports a full portable user setup bundle including layout, controls,
  /// widgets, tile sizes, custom tiles/modules/actions, per-part & per-widget
  /// options, workspace names, and optional [customWidgets].
  Map<String, Object?> exportBundle({
    List<Map<String, Object?>> customWidgets = const <Map<String, Object?>>[],
  }) {
    final json = <String, dynamic>{};
    writeJson(json);
    final layout = layoutJson();
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      ...json,
      ...layout,
      'controls': List<String>.of(controls),
      'widgets': List<String>.of(widgets),
      'tileSizes': List<String>.of(tileSizes),
      'customWidgets': _sanitizeCustomTileList(customWidgets),
      'ccCustomTiles': _sanitizeCustomTileList(ccCustomTiles),
      'customBarModules': _sanitizeCustomTileList(customBarModules),
      'partOptions': BarZones.partOptionsToJson(effectivePartOptions),
      'widgetOptions': <String, Map<String, Object?>>{
        for (final entry in widgetOptions.entries)
          entry.key: Map<String, Object?>.of(entry.value),
      },
      'workspaceNames': WorkspaceNames.toJson(workspaceNames),
      'quickActionsCustom': _sanitizeCustomTileList(quickActionsCustom),
    });
  }

  /// Applies an exported bundle over these settings, restoring layout and all
  /// extension/customization payloads losslessly.
  BarSettings applyBundle(Map<String, Object?> bundle) {
    final json = <String, dynamic>{};
    writeJson(json);
    final merged = <String, dynamic>{...json, ...bundle};
    if (bundle.containsKey('workspaceStyle') &&
        !bundle.containsKey('workspaceIndicatorStyle')) {
      merged['workspaceIndicatorStyle'] = bundle['workspaceStyle'];
    }
    if (bundle.containsKey('tooltips') &&
        !bundle.containsKey('barTooltipEnabled')) {
      merged['barTooltipEnabled'] = bundle['tooltips'];
    }
    if (bundle.containsKey('showClockDate') &&
        !bundle.containsKey('clockShowDate')) {
      merged['clockShowDate'] = bundle['showClockDate'];
    }
    if (bundle.containsKey('clockWeekday') &&
        !bundle.containsKey('clockShowWeekday')) {
      merged['clockShowWeekday'] = bundle['clockWeekday'];
    }
    return BarSettings.fromJson(merged);
  }

  /// Parses an exported bundle over [base].
  static BarSettings fromBundle(
    Map<String, Object?> bundle, {
    BarSettings base = BarSettings.defaults,
  }) => base.applyBundle(bundle);

  /// Extracts sanitized custom widget definitions carried in an exported
  /// [bundle].
  static List<Map<String, Object?>> bundleCustomWidgets(
    Map<String, Object?> bundle,
  ) => _sanitizeCustomTileList(bundle['customWidgets']);

  /// Looks up a serialized custom bar module definition by [id].
  Map<String, Object?>? customBarModule(String id) {
    final normalized = id.startsWith('custom.') ? id : 'custom.$id';
    for (final module in customBarModules) {
      if (module['id'] == id || module['id'] == normalized) return module;
    }
    return null;
  }

  /// Inserts or replaces a custom bar module entry (keyed by `'id'`).
  BarSettings withCustomBarModule(Map<String, Object?> module) {
    final cleaned = sanitizeOptionMap(module);
    final rawId = cleaned['id'];
    if (rawId is! String || rawId.trim().isEmpty) return this;
    final trimmedId = rawId.trim();
    final id = trimmedId.startsWith('custom.')
        ? trimmedId
        : 'custom.$trimmedId';
    final normalized = Map<String, Object?>.unmodifiable(<String, Object?>{
      ...cleaned,
      'id': id,
    });
    final next = <Map<String, Object?>>[];
    var replaced = false;
    for (final existing in customBarModules) {
      if (existing['id'] == id || existing['id'] == trimmedId) {
        next.add(normalized);
        replaced = true;
      } else {
        next.add(existing);
      }
    }
    if (!replaced) next.add(normalized);
    return copyWith(customBarModules: next);
  }

  /// Removes any custom bar module matching [id].
  BarSettings withoutCustomBarModule(String id) {
    final normalized = id.startsWith('custom.') ? id : 'custom.$id';
    final next = <Map<String, Object?>>[
      for (final existing in customBarModules)
        if (existing['id'] != id && existing['id'] != normalized) existing,
    ];
    if (next.length == customBarModules.length) return this;
    return copyWith(customBarModules: next);
  }

  /// Inserts or replaces a custom Quick Actions button entry (keyed by `'id'`).
  BarSettings withQuickActionCustom(Map<String, Object?> action) {
    final cleaned = sanitizeOptionMap(action);
    final rawId = cleaned['id'];
    if (rawId is! String || rawId.trim().isEmpty) return this;
    final id = rawId.trim();
    final normalized = Map<String, Object?>.unmodifiable(<String, Object?>{
      ...cleaned,
      'id': id,
    });
    final next = <Map<String, Object?>>[];
    var replaced = false;
    for (final existing in quickActionsCustom) {
      if (existing['id'] == id) {
        next.add(normalized);
        replaced = true;
      } else {
        next.add(existing);
      }
    }
    if (!replaced) next.add(normalized);
    return copyWith(quickActionsCustom: next);
  }

  /// Removes any custom Quick Actions button matching [id].
  BarSettings withoutQuickActionCustom(String id) {
    final next = <Map<String, Object?>>[
      for (final existing in quickActionsCustom)
        if (existing['id'] != id) existing,
    ];
    if (next.length == quickActionsCustom.length) return this;
    return copyWith(quickActionsCustom: next);
  }

  /// Partitions [itemKeys] (SNI tray keys and/or `'status.<id>'` built-in
  /// keys) according to the current selective collapse rules.
  TrayPartitionResult partitionTrayItems(
    List<String> itemKeys, {
    Map<String, int> usageCounts = const <String, int>{},
  }) => partitionCollapsibleItems(
    itemKeys: itemKeys,
    collapseItems: collapseItems,
    shownPins: trayShown,
    hiddenSet: trayHidden.toSet(),
    alwaysHiddenSet: trayAlwaysHidden,
    neverSet: trayNever.toSet(),
    customOrder: trayOrder,
    enableAlwaysHidden: trayEnableAlwaysHidden,
    autoHideByFreq: trayAutoHideByFreq,
    usageCounts: usageCounts,
    freqThreshold: trayAutoHideThreshold,
  );

  /// Applies a [TrayRulesUpdate] returned by [setTrayItemTier],
  /// [reorderTrayItem], or [shiftTrayDivider].
  BarSettings withTrayRulesUpdate(TrayRulesUpdate update) => copyWith(
    trayOrder: update.order,
    trayShown: update.shown,
    trayHidden: update.hidden.toList(growable: false),
    trayAlwaysHidden: update.alwaysHidden,
    trayNever: update.never.toList(growable: false),
  );

  /// Moves [key] to [tier], keeping tier sets mutually exclusive and honoring
  /// [trayNonCollapsibleKeys].
  BarSettings withTrayItemTier(String key, TrayItemTier tier) =>
      withTrayRulesUpdate(
        setTrayItemTier(
          key: key,
          tier: tier,
          order: trayOrder,
          shown: trayShown,
          hidden: trayHidden.toSet(),
          alwaysHidden: trayAlwaysHidden,
          never: trayNever.toSet(),
        ),
      );

  /// Updates the custom item order for tray and collapsible status items.
  BarSettings withTrayOrder(List<String> order) {
    final seen = <String>{};
    final cleaned = <String>[];
    for (final raw in order) {
      final key = raw.trim();
      if (key.isEmpty || !seen.add(key)) continue;
      cleaned.add(key);
    }
    return copyWith(trayOrder: List<String>.unmodifiable(cleaned));
  }

  Duration get islandNoticeHold => Duration(seconds: islandNoticeSeconds);

  Duration get islandFadeDwell => Duration(milliseconds: islandFadeDelayMs);

  Duration get islandLongPress => Duration(milliseconds: islandLongPressMs);

  Duration get islandHoverIntent =>
      Duration(milliseconds: islandHoverIntentMs);

  Duration get islandLeaveGrace => Duration(milliseconds: islandLeaveGraceMs);

  Duration get islandHudHold => Duration(milliseconds: islandHudHoldMs);

  Duration get islandStatusHold => Duration(milliseconds: islandStatusHoldMs);

  Duration get workspacePreviewDelay =>
      Duration(milliseconds: workspacePreviewDelayMs);

  Duration get workspacePreviewLeaveGrace =>
      Duration(milliseconds: workspacePreviewLeaveGraceMs);

  Duration get barRevealDelay => Duration(milliseconds: barRevealDelayMs);

  Duration get barHideDelay => Duration(milliseconds: barHideDelayMs);

  BarSettings copyWith({
    BarShape? shape,
    BarSide? barSide,
    BarCap? cap,
    BarGround? ground,
    double? groundOpacity,
    BarGroundTint? groundTint,
    BarInkMode? inkMode,
    double? borderWidth,
    BarBorderColour? borderColour,
    double? textScale,
    double? partGap,
    double? edgeMargin,
    Object? endInset = _keep,
    double? contentPadding,
    double? cornerRadius,
    BarPartPill? partPill,
    Object? barHeight = _keep,
    bool? concaveEdge,
    bool? islandNotch,
    bool? islandEnabled,
    bool? islandHoverPeek,
    bool? islandHoverFade,
    bool? islandCursorAbsorb,
    int? islandNoticeSeconds,
    int? islandFadeDelayMs,
    int? islandLongPressMs,
    int? islandHoverIntentMs,
    int? islandLeaveGraceMs,
    int? islandHudHoldMs,
    int? islandStatusHoldMs,
    BarIslandScrollAction? islandScrollAction,
    double? islandScrollStep,
    bool? islandLyricsEnabled,
    bool? islandOnlineLyrics,
    bool? islandCompactLyrics,
    Object? islandNotchLabel = _keep,
    int? islandWidth,
    int? islandTimerSet,
    bool? activityMedia,
    bool? activityCharging,
    bool? activityNotifications,
    BarWorkspacePlacement? workspacePlacement,
    bool? showSystemMenu,
    bool? showAppMenu,
    bool? clockShowDate,
    bool? showClockDate,
    bool? showTray,
    bool? showWifi,
    BarStatusVisibility? volumeVisibility,
    bool? showVolume,
    BarStatusVisibility? mediaVisibility,
    bool? showBattery,
    bool? showBatteryPercent,
    bool? showNotifications,
    bool? showControlCenter,
    bool? showSettingsButton,
    BarAutoHideMode? barAutoHideMode,
    bool? autoHide,
    int? autoHideDelayMs,
    int? barRevealDelayMs,
    int? barHideDelayMs,
    int? recentsClearedAt,
    bool? trayColour,
    bool? mergedNotificationCenter,
    bool? collapseItems,
    int? collapseAutoSeconds,
    BarTrayFold? trayFold,
    Set<String>? trayShown,
    Set<String>? trayAlwaysHidden,
    List<String>? trayOrder,
    bool? trayShowDivider,
    bool? trayHighlightHidden,
    bool? trayInlineHoverExpand,
    bool? trayExpandOnScroll,
    bool? trayAutoRehideOnOutsideClick,
    bool? trayCollapseBuiltinStatus,
    bool? trayAutoHideByFreq,
    int? trayAutoHideThreshold,
    bool? trayEnableAlwaysHidden,
    BarTrayDragModifier? trayDragModifier,
    bool? trayShowAllOnDrag,
    bool? trayModClickAlwaysHidden,
    bool? trayDoubleClickAlwaysHidden,
    int? trayHoverDelayMs,
    BarTrayDividerStyle? trayDividerStyle,
    BarTrayRehideStrategy? trayRehideStrategy,
    int? trayTempShowSeconds,
    BarTrayFloatingLocation? trayFloatingLocation,
    double? trayItemSpacingOffset,
    bool? trayHideAppMenusWhenCrowded,
    bool? traySurfaceAttentionItems,
    bool? showBluetooth,
    bool? showKeyboard,
    bool? keyboardAlwaysShow,
    bool? showSearch,
    bool? showClipboard,
    int? clipboardLimit,
    bool? bellShowUnreadCount,
    bool? activityHud,
    bool? workspaceScroll,
    bool? workspaceScrollWrap,
    bool? workspaceScrollReverse,
    bool? workspaceShowEmpty,
    bool? workspacePreview,
    int? workspacePreviewDelayMs,
    bool? workspacePreviewHoverClose,
    int? workspacePreviewLeaveGraceMs,
    BarWorkspacePreviewMode? workspacePreviewMode,
    bool? workspaceTapActiveOpensOverview,
    bool? workspaceShowWindowDots,
    Map<int, String>? workspaceNames,
    bool? overviewShowMinimised,
    bool? overviewMiddleClickCloses,
    bool? overviewLiveCurrentWorkspace,
    bool? overviewLiveOtherWorkspaces,
    int? overviewLiveLimit,
    bool? overviewCloseOnSwitch,
    BarOverviewWindowTitles? overviewShowWindowTitles,
    BarOverviewCardSize? overviewCardSize,
    bool? overviewShowWallpaper,
    double? overviewCardWidth,
    bool? clockShowWeekday,
    bool? clockWeekday,
    bool? clockFormat24h,
    bool? clockShowSeconds,
    Object? clockCustomFormat = _keep,
    double? windowTitleMaxWidth,
    bool? windowTitleShowIcon,
    List<String>? vitalsMetrics,
    bool? vitalsShowIcons,
    bool? widgetPeek,
    double? statusScrollVolumeStep,
    double? statusScrollBrightnessStep,
    BarWorkspaceStyle? workspaceStyle,
    WorkspaceLabelStyle? workspaceIndicatorStyle,
    bool? activityRecording,
    bool? activityStatus,
    bool? activityTimer,
    bool? activityProgress,
    bool? islandSplit,
    bool? islandSwipe,
    bool? islandHome,
    bool? showRecording,
    bool? showMic,
    bool? barTooltipEnabled,
    bool? tooltips,
    int? barTooltipDelayMs,
    bool? barShowAppIcon,
    bool? barCompactMode,
    bool? barStatusScrollActions,
    String? systemMenuIcon,
    String? systemMenuIconPath,
    bool? systemMenuIconColorful,
    bool? systemMenuShowShellSettings,
    bool? systemMenuShowWallpaper,
    bool? systemMenuShowCaffeine,
    bool? systemMenuShowShortcuts,
    String? aboutImagePath,
    String? aboutImageFit,
    double? aboutImageHeight,
    double? aboutImageRadius,
    List<String>? aboutFields,
    BarEmptyClickAction? barEmptyDoubleClickAction,
    BarEmptyClickAction? barEmptyMiddleClickAction,
    BarEmptyScrollAction? barEmptyScrollAction,
    bool? recentPlaces,
    List<String>? trayHidden,
    List<String>? trayNever,
    List<String>? tileSizes,
    List<String>? controls,
    List<String>? widgets,
    List<String>? statusOrder,
    List<Map<String, Object?>>? ccCustomTiles,
    List<Map<String, Object?>>? customBarModules,
    List<Map<String, Object?>>? quickActionsCustom,
    int? ncWidgetColumns,
    bool? ncShowDndToggle,
    bool? ncShowFilterBar,
    Object? ccShowPowerRow = _keep,
    BarCcSliderReading? ccSliderReading,
    BarCcDetailLayout? ccDetailLayout,
    BarCcGlassContrast? ccGlassContrast,
    BarCcOpenMotion? ccOpenMotion,
    BarPopoverMotion? popoverMotion,
    bool? popoverNetworkDetails,
    Map<String, Map<String, Object?>>? widgetOptions,
    Map<String, Map<String, Object?>>? partOptions,
    Object? zones = _keep,
  }) {
    final nextAutoHideMode =
        barAutoHideMode ??
        (autoHide == null
            ? this.barAutoHideMode
            : (autoHide
                  ? (this.barAutoHideMode == BarAutoHideMode.never
                        ? BarAutoHideMode.always
                        : this.barAutoHideMode)
                  : BarAutoHideMode.never));

    final nextWorkspaceStyle =
        workspaceStyle ??
        (workspaceIndicatorStyle != null
            ? (workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                  ? BarWorkspaceStyle.dots
                  : BarWorkspaceStyle.numbers)
            : this.workspaceStyle);

    final nextIndicatorStyle =
        workspaceIndicatorStyle ??
        (workspaceStyle != null
            ? (workspaceStyle == BarWorkspaceStyle.numbers
                  ? (this.workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                        ? WorkspaceLabelStyle.numbers
                        : this.workspaceIndicatorStyle)
                  : WorkspaceLabelStyle.dots)
            : this.workspaceIndicatorStyle);

    final nextZones = identical(zones, _keep)
        ? explicitZones
        : zones as BarZones?;
    final nextPartOptions = partOptions != null
        ? BarZones.sanitizePartOptions(partOptions)
        : (nextZones != null &&
                  !identical(zones, _keep) &&
                  nextZones.partOptions.isNotEmpty
              ? nextZones.partOptions
              : this.partOptions);

    return BarSettings(
      shape: shape ?? this.shape,
      barSide: barSide ?? this.barSide,
      cap: cap ?? this.cap,
      ground: ground ?? this.ground,
      groundOpacity: groundOpacity ?? this.groundOpacity,
      groundTint: groundTint ?? this.groundTint,
      inkMode: inkMode ?? this.inkMode,
      borderWidth: borderWidth ?? this.borderWidth,
      borderColour: borderColour ?? this.borderColour,
      textScale: textScale ?? this.textScale,
      partGap: partGap ?? this.partGap,
      edgeMargin: edgeMargin ?? this.edgeMargin,
      endInset: identical(endInset, _keep) ? this.endInset : endInset as double?,
      contentPadding: contentPadding ?? this.contentPadding,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      partPill: partPill ?? this.partPill,
      barHeight: identical(barHeight, _keep)
          ? this.barHeight
          : (barHeight as double?)
                ?.clamp(BarMetric.barHeightMin, BarMetric.barHeightMax)
                .toDouble(),
      concaveEdge: concaveEdge ?? this.concaveEdge,
      islandNotch: islandNotch ?? this.islandNotch,
      islandEnabled: islandEnabled ?? this.islandEnabled,
      islandHoverPeek: islandHoverPeek ?? this.islandHoverPeek,
      islandHoverFade: islandHoverFade ?? this.islandHoverFade,
      islandCursorAbsorb: islandCursorAbsorb ?? this.islandCursorAbsorb,
      islandNoticeSeconds: islandNoticeSeconds ?? this.islandNoticeSeconds,
      islandFadeDelayMs: islandFadeDelayMs ?? this.islandFadeDelayMs,
      islandLongPressMs: islandLongPressMs ?? this.islandLongPressMs,
      islandHoverIntentMs: (islandHoverIntentMs ?? this.islandHoverIntentMs)
          .clamp(
            BarMetric.islandHoverIntentMsMin,
            BarMetric.islandHoverIntentMsMax,
          ),
      islandLeaveGraceMs: (islandLeaveGraceMs ?? this.islandLeaveGraceMs).clamp(
        BarMetric.islandLeaveGraceMsMin,
        BarMetric.islandLeaveGraceMsMax,
      ),
      islandHudHoldMs: (islandHudHoldMs ?? this.islandHudHoldMs).clamp(
        BarMetric.islandHudHoldMsMin,
        BarMetric.islandHudHoldMsMax,
      ),
      islandStatusHoldMs: (islandStatusHoldMs ?? this.islandStatusHoldMs).clamp(
        BarMetric.islandStatusHoldMsMin,
        BarMetric.islandStatusHoldMsMax,
      ),
      islandScrollAction: islandScrollAction ?? this.islandScrollAction,
      islandScrollStep: (islandScrollStep ?? this.islandScrollStep)
          .clamp(BarMetric.islandScrollStepMin, BarMetric.islandScrollStepMax)
          .toDouble(),
      islandLyricsEnabled: islandLyricsEnabled ?? this.islandLyricsEnabled,
      islandOnlineLyrics: islandOnlineLyrics ?? this.islandOnlineLyrics,
      islandCompactLyrics: islandCompactLyrics ?? this.islandCompactLyrics,
      islandNotchLabel: identical(islandNotchLabel, _keep)
          ? this.islandNotchLabel
          : _normalizeOptionalText(islandNotchLabel as String?),
      islandWidth: islandWidth ?? this.islandWidth,
      islandTimerSet: islandTimerSet ?? this.islandTimerSet,
      activityMedia: activityMedia ?? this.activityMedia,
      activityCharging: activityCharging ?? this.activityCharging,
      activityNotifications:
          activityNotifications ?? this.activityNotifications,
      workspacePlacement: workspacePlacement ?? this.workspacePlacement,
      showSystemMenu: showSystemMenu ?? this.showSystemMenu,
      showAppMenu: showAppMenu ?? this.showAppMenu,
      clockShowDate: showClockDate ?? clockShowDate ?? this.clockShowDate,
      showTray: showTray ?? this.showTray,
      showWifi: showWifi ?? this.showWifi,
      volumeVisibility:
          volumeVisibility ??
          (showVolume == null
              ? this.volumeVisibility
              : (showVolume
                    ? (this.volumeVisibility == BarStatusVisibility.never
                          ? BarStatusVisibility.always
                          : this.volumeVisibility)
                    : BarStatusVisibility.never)),
      mediaVisibility: mediaVisibility ?? this.mediaVisibility,
      showBattery: showBattery ?? this.showBattery,
      showBatteryPercent: showBatteryPercent ?? this.showBatteryPercent,
      showNotifications: showNotifications ?? this.showNotifications,
      showControlCenter: showControlCenter ?? this.showControlCenter,
      showSettingsButton: showSettingsButton ?? this.showSettingsButton,
      barAutoHideMode: nextAutoHideMode,
      autoHideDelayMs: autoHideDelayMs ?? this.autoHideDelayMs,
      barRevealDelayMs: (barRevealDelayMs ?? this.barRevealDelayMs).clamp(
        BarMetric.barRevealDelayMsMin,
        BarMetric.barRevealDelayMsMax,
      ),
      barHideDelayMs: (barHideDelayMs ?? this.barHideDelayMs).clamp(
        BarMetric.barHideDelayMsMin,
        BarMetric.barHideDelayMsMax,
      ),
      recentsClearedAt: recentsClearedAt ?? this.recentsClearedAt,
      trayColour: trayColour ?? this.trayColour,
      mergedNotificationCenter:
          mergedNotificationCenter ?? this.mergedNotificationCenter,
      collapseItems: collapseItems ?? this.collapseItems,
      collapseAutoSeconds: collapseAutoSeconds ?? this.collapseAutoSeconds,
      trayFold: trayFold ?? this.trayFold,
      trayShown: trayShown == null
          ? this.trayShown
          : Set<String>.unmodifiable(
              trayShown
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty),
            ),
      trayAlwaysHidden: trayAlwaysHidden == null
          ? this.trayAlwaysHidden
          : Set<String>.unmodifiable(
              trayAlwaysHidden
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty),
            ),
      trayOrder: trayOrder == null
          ? this.trayOrder
          : List<String>.unmodifiable(<String>{
              for (final s in trayOrder)
                if (s.trim().isNotEmpty) s.trim(),
            }),
      trayShowDivider: trayShowDivider ?? this.trayShowDivider,
      trayHighlightHidden: trayHighlightHidden ?? this.trayHighlightHidden,
      trayInlineHoverExpand:
          trayInlineHoverExpand ?? this.trayInlineHoverExpand,
      trayExpandOnScroll: trayExpandOnScroll ?? this.trayExpandOnScroll,
      trayAutoRehideOnOutsideClick:
          trayAutoRehideOnOutsideClick ?? this.trayAutoRehideOnOutsideClick,
      trayCollapseBuiltinStatus:
          trayCollapseBuiltinStatus ?? this.trayCollapseBuiltinStatus,
      trayAutoHideByFreq: trayAutoHideByFreq ?? this.trayAutoHideByFreq,
      trayAutoHideThreshold: (trayAutoHideThreshold ?? this.trayAutoHideThreshold)
          .clamp(1, 20),
      trayEnableAlwaysHidden:
          trayEnableAlwaysHidden ?? this.trayEnableAlwaysHidden,
      trayDragModifier: trayDragModifier ?? this.trayDragModifier,
      trayShowAllOnDrag: trayShowAllOnDrag ?? this.trayShowAllOnDrag,
      trayModClickAlwaysHidden:
          trayModClickAlwaysHidden ?? this.trayModClickAlwaysHidden,
      trayDoubleClickAlwaysHidden:
          trayDoubleClickAlwaysHidden ?? this.trayDoubleClickAlwaysHidden,
      trayHoverDelayMs: (trayHoverDelayMs ?? this.trayHoverDelayMs).clamp(
        0,
        1000,
      ),
      trayDividerStyle: trayDividerStyle ?? this.trayDividerStyle,
      trayRehideStrategy: trayRehideStrategy ?? this.trayRehideStrategy,
      trayTempShowSeconds: (trayTempShowSeconds ?? this.trayTempShowSeconds)
          .clamp(0, 30),
      trayFloatingLocation: trayFloatingLocation ?? this.trayFloatingLocation,
      trayItemSpacingOffset:
          (trayItemSpacingOffset ?? this.trayItemSpacingOffset)
              .clamp(-2.0, 8.0)
              .toDouble(),
      trayHideAppMenusWhenCrowded:
          trayHideAppMenusWhenCrowded ?? this.trayHideAppMenusWhenCrowded,
      traySurfaceAttentionItems:
          traySurfaceAttentionItems ?? this.traySurfaceAttentionItems,
      showBluetooth: showBluetooth ?? this.showBluetooth,
      showKeyboard: showKeyboard ?? this.showKeyboard,
      keyboardAlwaysShow: keyboardAlwaysShow ?? this.keyboardAlwaysShow,
      showSearch: showSearch ?? this.showSearch,
      showClipboard: showClipboard ?? this.showClipboard,
      clipboardLimit: (clipboardLimit ?? this.clipboardLimit).clamp(
        BarMetric.clipboardLimitMin,
        BarMetric.clipboardLimitMax,
      ),
      bellShowUnreadCount: bellShowUnreadCount ?? this.bellShowUnreadCount,
      activityHud: activityHud ?? this.activityHud,
      workspaceScroll: workspaceScroll ?? this.workspaceScroll,
      workspaceScrollWrap: workspaceScrollWrap ?? this.workspaceScrollWrap,
      workspaceScrollReverse:
          workspaceScrollReverse ?? this.workspaceScrollReverse,
      workspaceShowEmpty: workspaceShowEmpty ?? this.workspaceShowEmpty,
      workspacePreview: workspacePreview ?? this.workspacePreview,
      workspacePreviewDelayMs:
          (workspacePreviewDelayMs ?? this.workspacePreviewDelayMs).clamp(
            BarMetric.workspacePreviewDelayMsMin,
            BarMetric.workspacePreviewDelayMsMax,
          ),
      workspacePreviewHoverClose:
          workspacePreviewHoverClose ?? this.workspacePreviewHoverClose,
      workspacePreviewLeaveGraceMs:
          (workspacePreviewLeaveGraceMs ?? this.workspacePreviewLeaveGraceMs)
              .clamp(
                BarMetric.workspacePreviewLeaveGraceMsMin,
                BarMetric.workspacePreviewLeaveGraceMsMax,
              ),
      workspacePreviewMode: workspacePreviewMode ?? this.workspacePreviewMode,
      workspaceTapActiveOpensOverview:
          workspaceTapActiveOpensOverview ??
          this.workspaceTapActiveOpensOverview,
      workspaceShowWindowDots:
          workspaceShowWindowDots ?? this.workspaceShowWindowDots,
      workspaceNames: workspaceNames == null
          ? this.workspaceNames
          : WorkspaceNames.sanitize(workspaceNames),
      overviewShowMinimised:
          overviewShowMinimised ?? this.overviewShowMinimised,
      overviewMiddleClickCloses:
          overviewMiddleClickCloses ?? this.overviewMiddleClickCloses,
      overviewLiveCurrentWorkspace:
          overviewLiveCurrentWorkspace ?? this.overviewLiveCurrentWorkspace,
      overviewLiveOtherWorkspaces:
          overviewLiveOtherWorkspaces ?? this.overviewLiveOtherWorkspaces,
      overviewLiveLimit: (overviewLiveLimit ?? this.overviewLiveLimit).clamp(
        BarMetric.overviewLiveLimitMin,
        BarMetric.overviewLiveLimitMax,
      ),
      overviewCloseOnSwitch:
          overviewCloseOnSwitch ?? this.overviewCloseOnSwitch,
      overviewShowWindowTitles:
          overviewShowWindowTitles ?? this.overviewShowWindowTitles,
      overviewCardSize: overviewCardSize ?? this.overviewCardSize,
      overviewShowWallpaper:
          overviewShowWallpaper ?? this.overviewShowWallpaper,
      overviewCardWidth: (overviewCardWidth ?? this.overviewCardWidth)
          .clamp(200.0, 420.0)
          .toDouble(),
      clockShowWeekday:
          clockWeekday ?? clockShowWeekday ?? this.clockShowWeekday,
      clockFormat24h: clockFormat24h ?? this.clockFormat24h,
      clockShowSeconds: clockShowSeconds ?? this.clockShowSeconds,
      clockCustomFormat: identical(clockCustomFormat, _keep)
          ? this.clockCustomFormat
          : _normalizeOptionalText(clockCustomFormat as String?),
      windowTitleMaxWidth: (windowTitleMaxWidth ?? this.windowTitleMaxWidth)
          .clamp(
            BarMetric.windowTitleMaxWidthMin,
            BarMetric.windowTitleMaxWidthMax,
          )
          .toDouble(),
      windowTitleShowIcon: windowTitleShowIcon ?? this.windowTitleShowIcon,
      vitalsMetrics: vitalsMetrics == null
          ? this.vitalsMetrics
          : List<String>.unmodifiable(<String>{
              for (final metric in vitalsMetrics)
                if (metric.trim().isNotEmpty) metric.trim(),
            }),
      vitalsShowIcons: vitalsShowIcons ?? this.vitalsShowIcons,
      widgetPeek: widgetPeek ?? this.widgetPeek,
      statusScrollVolumeStep:
          (statusScrollVolumeStep ?? this.statusScrollVolumeStep)
              .clamp(BarMetric.statusScrollStepMin, BarMetric.statusScrollStepMax)
              .toDouble(),
      statusScrollBrightnessStep:
          (statusScrollBrightnessStep ?? this.statusScrollBrightnessStep)
              .clamp(BarMetric.statusScrollStepMin, BarMetric.statusScrollStepMax)
              .toDouble(),
      workspaceStyle: nextWorkspaceStyle,
      workspaceIndicatorStyle: nextIndicatorStyle,
      activityRecording: activityRecording ?? this.activityRecording,
      activityStatus: activityStatus ?? this.activityStatus,
      activityTimer: activityTimer ?? this.activityTimer,
      activityProgress: activityProgress ?? this.activityProgress,
      islandSplit: islandSplit ?? this.islandSplit,
      islandSwipe: islandSwipe ?? this.islandSwipe,
      islandHome: islandHome ?? this.islandHome,
      showRecording: showRecording ?? this.showRecording,
      showMic: showMic ?? this.showMic,
      barTooltipEnabled:
          tooltips ?? barTooltipEnabled ?? this.barTooltipEnabled,
      barTooltipDelayMs: (barTooltipDelayMs ?? this.barTooltipDelayMs).clamp(
        BarMetric.barTooltipDelayMsMin,
        BarMetric.barTooltipDelayMsMax,
      ),
      barShowAppIcon: barShowAppIcon ?? this.barShowAppIcon,
      barCompactMode: barCompactMode ?? this.barCompactMode,
      barStatusScrollActions:
          barStatusScrollActions ?? this.barStatusScrollActions,
      systemMenuIcon: systemMenuIcon == null
          ? this.systemMenuIcon
          : sanitizeSystemMenuIcon(systemMenuIcon),
      systemMenuIconPath: (systemMenuIconPath ?? this.systemMenuIconPath).trim(),
      systemMenuIconColorful:
          systemMenuIconColorful ?? this.systemMenuIconColorful,
      systemMenuShowShellSettings:
          systemMenuShowShellSettings ?? this.systemMenuShowShellSettings,
      systemMenuShowWallpaper:
          systemMenuShowWallpaper ?? this.systemMenuShowWallpaper,
      systemMenuShowCaffeine:
          systemMenuShowCaffeine ?? this.systemMenuShowCaffeine,
      systemMenuShowShortcuts:
          systemMenuShowShortcuts ?? this.systemMenuShowShortcuts,
      aboutImagePath: (aboutImagePath ?? this.aboutImagePath).trim(),
      aboutImageFit: aboutImageFit == null
          ? this.aboutImageFit
          : _sanitizeAboutImageFit(aboutImageFit),
      aboutImageHeight: (aboutImageHeight ?? this.aboutImageHeight).clamp(
        BarMetric.aboutImageHeightMin,
        BarMetric.aboutImageHeightMax,
      ),
      aboutImageRadius: (aboutImageRadius ?? this.aboutImageRadius).clamp(
        BarMetric.aboutImageRadiusMin,
        BarMetric.aboutImageRadiusMax,
      ),
      aboutFields: aboutFields == null
          ? this.aboutFields
          : _sanitizeAboutFields(aboutFields),
      barEmptyDoubleClickAction:
          barEmptyDoubleClickAction ?? this.barEmptyDoubleClickAction,
      barEmptyMiddleClickAction:
          barEmptyMiddleClickAction ?? this.barEmptyMiddleClickAction,
      barEmptyScrollAction: barEmptyScrollAction ?? this.barEmptyScrollAction,
      recentPlaces: recentPlaces ?? this.recentPlaces,
      trayHidden: trayHidden ?? this.trayHidden,
      trayNever: trayNever ?? this.trayNever,
      tileSizes: tileSizes ?? this.tileSizes,
      controls: controls ?? this.controls,
      widgets: widgets ?? this.widgets,
      statusOrder: statusOrder ?? this.statusOrder,
      ccCustomTiles: ccCustomTiles == null
          ? this.ccCustomTiles
          : _sanitizeCustomTileList(ccCustomTiles),
      customBarModules: customBarModules == null
          ? this.customBarModules
          : _sanitizeCustomTileList(customBarModules),
      quickActionsCustom: quickActionsCustom == null
          ? this.quickActionsCustom
          : _sanitizeCustomTileList(quickActionsCustom),
      ncWidgetColumns: (ncWidgetColumns ?? this.ncWidgetColumns).clamp(
        BarMetric.ncWidgetColumnsMin,
        BarMetric.ncWidgetColumnsMax,
      ),
      ncShowDndToggle: ncShowDndToggle ?? this.ncShowDndToggle,
      ncShowFilterBar: ncShowFilterBar ?? this.ncShowFilterBar,
      ccShowPowerRow: ccShowPowerRow == _keep
          ? this.ccShowPowerRow
          : ccShowPowerRow as bool?,
      ccSliderReading: ccSliderReading ?? this.ccSliderReading,
      ccDetailLayout: ccDetailLayout ?? this.ccDetailLayout,
      ccGlassContrast: ccGlassContrast ?? this.ccGlassContrast,
      ccOpenMotion: ccOpenMotion ?? this.ccOpenMotion,
      popoverMotion: popoverMotion ?? this.popoverMotion,
      popoverNetworkDetails:
          popoverNetworkDetails ?? this.popoverNetworkDetails,
      widgetOptions: widgetOptions == null
          ? this.widgetOptions
          : parseScopedOptionMaps(widgetOptions),
      partOptions: nextPartOptions,
      explicitZones: nextZones,
    );
  }

  factory BarSettings.fromJson(Map<String, dynamic> json) {
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    double within(String key, double min, double max, double fallback) {
      final value = json[key];
      if (value is! num || value.isNaN) return fallback;
      return value.toDouble().clamp(min, max);
    }

    int whole(String key, int min, int max, int fallback) {
      final value = json[key];
      if (value is! num || !value.isFinite) return fallback;
      return value.round().clamp(min, max);
    }

    String? optionalText(String key) {
      final value = json[key];
      return value is String ? _normalizeOptionalText(value) : null;
    }

    List<String> ids(String key, List<String> fallback) {
      final value = json[key];
      if (value is! List) return fallback;
      return <String>{
        for (final id in value)
          if (id is String) id,
      }.toList();
    }

    List<String> parts(String key) => <String>[
      if (json[key] case final List<dynamic> list)
        for (final id in list)
          if (id is String) id,
    ];

    final parsedPartOptions = BarZones.parsePartOptions(json['partOptions']);
    final hasZones =
        json['start'] is List || json['center'] is List || json['end'] is List;
    final parsedZones = hasZones
        ? BarZones(
            start: parts('start'),
            center: parts('center'),
            end: parts('end'),
            partOptions: parsedPartOptions,
          ).sanitized()
        : null;

    final parsedWorkspaceStyle = json['workspaceStyle'] == 'numbers'
        ? BarWorkspaceStyle.numbers
        : BarWorkspaceStyle.dots;
    final parsedIndicatorStyle = json.containsKey('workspaceIndicatorStyle')
        ? WorkspaceLabelStyle.parse(
            json['workspaceIndicatorStyle'],
            fallback: parsedWorkspaceStyle == BarWorkspaceStyle.numbers
                ? WorkspaceLabelStyle.numbers
                : WorkspaceLabelStyle.dots,
          )
        : (parsedWorkspaceStyle == BarWorkspaceStyle.numbers
              ? WorkspaceLabelStyle.numbers
              : WorkspaceLabelStyle.dots);

    final parsedAutoHideMode =
        BarAutoHideMode.tryParse(json['barAutoHideMode']) ??
        (flag('autoHide', false)
            ? BarAutoHideMode.always
            : BarAutoHideMode.never);

    final revealFallback = json['autoHideDelayMs'] is num &&
            (json['autoHideDelayMs'] as num).isFinite
        ? (json['autoHideDelayMs'] as num)
              .round()
              .clamp(BarMetric.barRevealDelayMsMin, BarMetric.barRevealDelayMsMax)
        : BarMetric.barRevealDelayMs;

    final rawVitals = json['vitalsMetrics'];
    final parsedVitals = rawVitals is List
        ? List<String>.unmodifiable(<String>{
            for (final item in rawVitals)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          })
        : defaultVitalsMetrics;

    return BarSettings(
      explicitZones: parsedZones,
      partOptions: parsedPartOptions,
      // A file from before shapes says attached or floating.
      shape:
          BarShape.parse(json['shape']) ??
          (BarLayout.parse(json['layout']) == BarLayout.floating
              ? BarShape.floating
              : BarShape.strip),
      barSide: BarSide.parse(json['barSide']),
      cap: BarCap.parse(json['cap']),
      ground: BarGround.parse(json['ground']),
      groundOpacity: within(
        'groundOpacity',
        BarMetric.opacityMin,
        BarMetric.opacityMax,
        BarMetric.opacity,
      ),
      groundTint: BarGroundTint.parse(json['groundTint']),
      inkMode: BarInkMode.parse(json['inkMode']),
      // A file from before widths says only whether there is a hairline.
      borderWidth: within(
        'borderWidth',
        BarMetric.borderWidthMin,
        BarMetric.borderWidthMax,
        flag('hairline', false) ? BarMetric.hairline : 0,
      ),
      borderColour: BarBorderColour.parse(json['borderColour']),
      textScale: within(
        'textScale',
        BarMetric.textScaleMin,
        BarMetric.textScaleMax,
        BarMetric.textScale,
      ),
      partGap: within(
        'partGap',
        BarMetric.partGapMin,
        BarMetric.partGapMax,
        BarMetric.partGap,
      ),
      edgeMargin: within(
        'edgeMargin',
        BarMetric.edgeMarginMin,
        BarMetric.edgeMarginMax,
        BarMetric.edgeMargin,
      ),
      endInset: json['endInset'] is num
          ? within('endInset', BarMetric.endInsetMin, BarMetric.endInsetMax, 0)
          : null,
      contentPadding: within(
        'contentPadding',
        BarMetric.contentPaddingMin,
        BarMetric.contentPaddingMax,
        BarMetric.contentPadding,
      ),
      cornerRadius: within(
        'cornerRadius',
        BarMetric.cornerRadiusMin,
        BarMetric.cornerRadiusMax,
        BarMetric.cornerRadius,
      ),
      partPill: BarPartPill.parse(json['partPill']),
      barHeight: json['barHeight'] is num
          ? within(
              'barHeight',
              BarMetric.barHeightMin,
              BarMetric.barHeightMax,
              BarMetric.barHeightMin,
            )
          : null,
      concaveEdge: flag('concaveEdge', false),
      islandNotch: flag('islandNotch', false),
      islandEnabled: flag('islandEnabled', true),
      islandHoverPeek: flag('islandHoverPeek', true),
      islandHoverFade: flag('islandHoverFade', false),
      islandCursorAbsorb: flag('islandCursorAbsorb', true),
      islandNoticeSeconds: (json['islandNoticeSeconds'] is num)
          ? (json['islandNoticeSeconds'] as num).round().clamp(2, 12)
          : 5,
      islandFadeDelayMs: whole(
        'islandFadeDelayMs',
        BarMetric.islandFadeDelayMsMin,
        BarMetric.islandFadeDelayMsMax,
        BarMetric.islandFadeDelayMs,
      ),
      islandLongPressMs: whole(
        'islandLongPressMs',
        BarMetric.islandLongPressMsMin,
        BarMetric.islandLongPressMsMax,
        BarMetric.islandLongPressMs,
      ),
      islandHoverIntentMs: whole(
        'islandHoverIntentMs',
        BarMetric.islandHoverIntentMsMin,
        BarMetric.islandHoverIntentMsMax,
        BarMetric.islandHoverIntentMs,
      ),
      islandLeaveGraceMs: whole(
        'islandLeaveGraceMs',
        BarMetric.islandLeaveGraceMsMin,
        BarMetric.islandLeaveGraceMsMax,
        BarMetric.islandLeaveGraceMs,
      ),
      islandHudHoldMs: whole(
        'islandHudHoldMs',
        BarMetric.islandHudHoldMsMin,
        BarMetric.islandHudHoldMsMax,
        BarMetric.islandHudHoldMs,
      ),
      islandStatusHoldMs: whole(
        'islandStatusHoldMs',
        BarMetric.islandStatusHoldMsMin,
        BarMetric.islandStatusHoldMsMax,
        BarMetric.islandStatusHoldMs,
      ),
      islandScrollAction: BarIslandScrollAction.parse(
        json['islandScrollAction'],
      ),
      islandScrollStep: within(
        'islandScrollStep',
        BarMetric.islandScrollStepMin,
        BarMetric.islandScrollStepMax,
        BarMetric.islandScrollStep,
      ),
      islandLyricsEnabled: flag('islandLyricsEnabled', true),
      islandOnlineLyrics: flag('islandOnlineLyrics', false),
      islandCompactLyrics: flag('islandCompactLyrics', false),
      islandNotchLabel: optionalText('islandNotchLabel'),
      islandWidth: whole(
        'islandWidth',
        BarMetric.islandWidthMin,
        BarMetric.islandWidthMax,
        BarMetric.islandWidth,
      ),
      islandTimerSet: whole(
        'islandTimerSet',
        0,
        BarMetric.islandTimerSets.length - 1,
        1,
      ),
      activityMedia: flag('activityMedia', true),
      activityCharging: flag('activityCharging', true),
      activityNotifications: flag('activityNotifications', true),
      workspacePlacement: BarWorkspacePlacement.parse(
        json['workspacePlacement'],
      ),
      showSystemMenu: flag('showSystemMenu', true),
      showAppMenu: flag('showAppMenu', true),
      clockShowDate: json['clockShowDate'] is bool
          ? json['clockShowDate'] as bool
          : flag('showClockDate', true),
      showTray: flag('showTray', true),
      showWifi: flag('showWifi', true),
      volumeVisibility: json.containsKey('volumeVisibility')
          ? BarStatusVisibility.parse(json['volumeVisibility'])
          : (flag('showVolume', true)
                ? BarStatusVisibility.always
                : BarStatusVisibility.never),
      mediaVisibility: BarStatusVisibility.parse(json['mediaVisibility']),
      showBattery: flag('showBattery', true),
      showBatteryPercent: flag('showBatteryPercent', false),
      showNotifications: flag('showNotifications', true),
      showControlCenter: flag('showControlCenter', true),
      showSettingsButton: flag('showSettingsButton', false),
      barAutoHideMode: parsedAutoHideMode,
      autoHideDelayMs: clampAutoHideDelay(json['autoHideDelayMs']),
      barRevealDelayMs: whole(
        'barRevealDelayMs',
        BarMetric.barRevealDelayMsMin,
        BarMetric.barRevealDelayMsMax,
        revealFallback,
      ),
      barHideDelayMs: whole(
        'barHideDelayMs',
        BarMetric.barHideDelayMsMin,
        BarMetric.barHideDelayMsMax,
        BarMetric.barHideDelayMs,
      ),
      recentsClearedAt: json['recentsClearedAt'] is int
          ? json['recentsClearedAt'] as int
          : 0,
      trayColour: flag('trayColour', false),
      mergedNotificationCenter: flag('mergedNotificationCenter', true),
      collapseItems: flag('collapseItems', false),
      collapseAutoSeconds: json['collapseAutoSeconds'] is num
          ? (json['collapseAutoSeconds'] as num).round().clamp(0, 120)
          : 15,
      trayFold: BarTrayFold.parse(json['trayFold']),
      trayShown: Set<String>.unmodifiable(ids('trayShown', const <String>[])),
      trayAlwaysHidden: Set<String>.unmodifiable(
        ids('trayAlwaysHidden', const <String>[]),
      ),
      trayOrder: List<String>.unmodifiable(ids('trayOrder', const <String>[])),
      trayShowDivider:
          json.containsKey('trayDividerStyle') && flag('trayShowDivider', false),
      trayHighlightHidden:
          json.containsKey('trayDividerStyle') &&
          flag('trayHighlightHidden', false),
      trayInlineHoverExpand: flag('trayInlineHoverExpand', false),
      trayExpandOnScroll: flag('trayExpandOnScroll', true),
      trayAutoRehideOnOutsideClick: flag('trayAutoRehideOnOutsideClick', true),
      trayCollapseBuiltinStatus: flag('trayCollapseBuiltinStatus', false),
      trayAutoHideByFreq: flag('trayAutoHideByFreq', false),
      trayAutoHideThreshold: whole('trayAutoHideThreshold', 1, 20, 3),
      trayEnableAlwaysHidden: flag('trayEnableAlwaysHidden', true),
      trayDragModifier: BarTrayDragModifier.parse(json['trayDragModifier']),
      trayShowAllOnDrag: flag('trayShowAllOnDrag', true),
      trayModClickAlwaysHidden: flag('trayModClickAlwaysHidden', true),
      trayDoubleClickAlwaysHidden: flag('trayDoubleClickAlwaysHidden', true),
      trayHoverDelayMs: whole('trayHoverDelayMs', 0, 1000, 150),
      trayDividerStyle: BarTrayDividerStyle.parse(json['trayDividerStyle']),
      trayRehideStrategy: BarTrayRehideStrategy.parse(
        json['trayRehideStrategy'],
      ),
      trayTempShowSeconds: whole('trayTempShowSeconds', 0, 30, 8),
      trayFloatingLocation: BarTrayFloatingLocation.parse(
        json['trayFloatingLocation'],
      ),
      trayItemSpacingOffset: json['trayItemSpacingOffset'] is num
          ? (json['trayItemSpacingOffset'] as num)
                .toDouble()
                .clamp(-2.0, 8.0)
                .toDouble()
          : 0.0,
      trayHideAppMenusWhenCrowded: flag('trayHideAppMenusWhenCrowded', false),
      traySurfaceAttentionItems: flag('traySurfaceAttentionItems', false),
      showBluetooth: flag('showBluetooth', true),
      showKeyboard: flag('showKeyboard', true),
      keyboardAlwaysShow: flag('keyboardAlwaysShow', false),
      showSearch: flag('showSearch', true),
      showClipboard: flag('showClipboard', false),
      clipboardLimit: whole(
        'clipboardLimit',
        BarMetric.clipboardLimitMin,
        BarMetric.clipboardLimitMax,
        BarMetric.clipboardLimit,
      ),
      bellShowUnreadCount: flag('bellShowUnreadCount', true),
      activityHud: flag('activityHud', true),
      workspaceScroll: flag('workspaceScroll', true),
      workspaceScrollWrap: flag('workspaceScrollWrap', true),
      workspaceScrollReverse: flag('workspaceScrollReverse', false),
      workspaceShowEmpty: flag('workspaceShowEmpty', true),
      workspacePreview: flag('workspacePreview', true),
      workspacePreviewDelayMs: whole(
        'workspacePreviewDelayMs',
        BarMetric.workspacePreviewDelayMsMin,
        BarMetric.workspacePreviewDelayMsMax,
        BarMetric.workspacePreviewDelayMs,
      ),
      workspacePreviewHoverClose: flag('workspacePreviewHoverClose', true),
      workspacePreviewLeaveGraceMs: whole(
        'workspacePreviewLeaveGraceMs',
        BarMetric.workspacePreviewLeaveGraceMsMin,
        BarMetric.workspacePreviewLeaveGraceMsMax,
        BarMetric.workspacePreviewLeaveGraceMs,
      ),
      workspacePreviewMode: BarWorkspacePreviewMode.parse(
        json['workspacePreviewMode'],
      ),
      workspaceTapActiveOpensOverview: flag(
        'workspaceTapActiveOpensOverview',
        true,
      ),
      workspaceShowWindowDots: flag('workspaceShowWindowDots', true),
      workspaceNames: WorkspaceNames.fromJson(json['workspaceNames']),
      overviewShowMinimised: flag('overviewShowMinimised', true),
      overviewMiddleClickCloses: flag('overviewMiddleClickCloses', true),
      overviewLiveCurrentWorkspace: flag('overviewLiveCurrentWorkspace', true),
      overviewLiveOtherWorkspaces: flag('overviewLiveOtherWorkspaces', true),
      overviewLiveLimit: whole(
        'overviewLiveLimit',
        BarMetric.overviewLiveLimitMin,
        BarMetric.overviewLiveLimitMax,
        BarMetric.overviewLiveLimit,
      ),
      overviewCloseOnSwitch: flag('overviewCloseOnSwitch', true),
      overviewShowWindowTitles: BarOverviewWindowTitles.parse(
        json['overviewShowWindowTitles'],
      ),
      overviewCardSize: BarOverviewCardSize.parse(json['overviewCardSize']),
      overviewShowWallpaper: flag('overviewShowWallpaper', true),
      overviewCardWidth: within('overviewCardWidth', 200, 420, 300),
      clockShowWeekday: json['clockShowWeekday'] is bool
          ? json['clockShowWeekday'] as bool
          : flag('clockWeekday', true),
      clockFormat24h: flag('clockFormat24h', true),
      clockShowSeconds: flag('clockShowSeconds', false),
      clockCustomFormat: optionalText('clockCustomFormat'),
      windowTitleMaxWidth: within(
        'windowTitleMaxWidth',
        BarMetric.windowTitleMaxWidthMin,
        BarMetric.windowTitleMaxWidthMax,
        BarMetric.windowTitleMaxWidth,
      ),
      windowTitleShowIcon: flag('windowTitleShowIcon', true),
      vitalsMetrics: parsedVitals,
      vitalsShowIcons: flag('vitalsShowIcons', true),
      widgetPeek: flag('widgetPeek', false),
      statusScrollVolumeStep: within(
        'statusScrollVolumeStep',
        BarMetric.statusScrollStepMin,
        BarMetric.statusScrollStepMax,
        BarMetric.statusScrollStep,
      ),
      statusScrollBrightnessStep: within(
        'statusScrollBrightnessStep',
        BarMetric.statusScrollStepMin,
        BarMetric.statusScrollStepMax,
        BarMetric.statusScrollStep,
      ),
      workspaceStyle: parsedWorkspaceStyle,
      workspaceIndicatorStyle: parsedIndicatorStyle,
      activityRecording: flag('activityRecording', true),
      activityStatus: flag('activityStatus', true),
      activityTimer: flag('activityTimer', true),
      activityProgress: flag('activityProgress', true),
      islandSplit: flag('islandSplit', true),
      islandSwipe: flag('islandSwipe', true),
      islandHome: flag('islandHome', true),
      showRecording: flag('showRecording', true),
      showMic: flag('showMic', true),
      barTooltipEnabled: json['barTooltipEnabled'] is bool
          ? json['barTooltipEnabled'] as bool
          : flag('tooltips', true),
      barTooltipDelayMs: whole(
        'barTooltipDelayMs',
        BarMetric.barTooltipDelayMsMin,
        BarMetric.barTooltipDelayMsMax,
        BarMetric.barTooltipDelayMs,
      ),
      barShowAppIcon: flag('barShowAppIcon', false),
      barCompactMode: flag('barCompactMode', false),
      barStatusScrollActions: flag('barStatusScrollActions', true),
      systemMenuIcon: sanitizeSystemMenuIcon(json['systemMenuIcon']),
      systemMenuIconPath: json['systemMenuIconPath'] is String
          ? (json['systemMenuIconPath'] as String).trim()
          : '',
      systemMenuIconColorful: flag('systemMenuIconColorful', false),
      systemMenuShowShellSettings: flag('systemMenuShowShellSettings', true),
      systemMenuShowWallpaper: flag('systemMenuShowWallpaper', false),
      systemMenuShowCaffeine: flag('systemMenuShowCaffeine', false),
      systemMenuShowShortcuts: flag('systemMenuShowShortcuts', false),
      aboutImagePath: json['aboutImagePath'] is String
          ? (json['aboutImagePath'] as String).trim()
          : '',
      aboutImageFit: _sanitizeAboutImageFit(json['aboutImageFit']),
      aboutImageHeight: within(
        'aboutImageHeight',
        BarMetric.aboutImageHeightMin,
        BarMetric.aboutImageHeightMax,
        BarMetric.aboutImageHeight,
      ),
      aboutImageRadius: within(
        'aboutImageRadius',
        BarMetric.aboutImageRadiusMin,
        BarMetric.aboutImageRadiusMax,
        BarMetric.aboutImageRadius,
      ),
      aboutFields: _sanitizeAboutFields(json['aboutFields']),
      barEmptyDoubleClickAction: BarEmptyClickAction.parse(
        json['barEmptyDoubleClickAction'],
      ),
      barEmptyMiddleClickAction: BarEmptyClickAction.parse(
        json['barEmptyMiddleClickAction'],
      ),
      barEmptyScrollAction: BarEmptyScrollAction.parse(
        json['barEmptyScrollAction'],
      ),
      recentPlaces: flag('recentPlaces', true),
      trayHidden: ids('trayHidden', const <String>[]),
      trayNever: ids('trayNever', const <String>[]),
      tileSizes: ids('tileSizes', const <String>[]),
      controls: () {
        final raw = ids('controls', defaultControls);
        if (raw.length == _legacyDefaultControls.length &&
            [
              for (var i = 0; i < raw.length; i++)
                raw[i] == _legacyDefaultControls[i],
            ].every((ok) => ok)) {
          return defaultControls;
        }
        return raw;
      }(),
      widgets: ids('widgets', defaultWidgets),
      statusOrder: ids('statusOrder', defaultStatusOrder),
      ccCustomTiles: _sanitizeCustomTileList(json['ccCustomTiles']),
      customBarModules: _sanitizeCustomTileList(json['customBarModules']),
      quickActionsCustom: _sanitizeCustomTileList(json['quickActionsCustom']),
      ncWidgetColumns: whole(
        'ncWidgetColumns',
        BarMetric.ncWidgetColumnsMin,
        BarMetric.ncWidgetColumnsMax,
        BarMetric.ncWidgetColumns,
      ),
      ncShowDndToggle: flag('ncShowDndToggle', true),
      ncShowFilterBar: flag('ncShowFilterBar', false),
      ccShowPowerRow: json['ccShowPowerRow'] is bool
          ? json['ccShowPowerRow'] as bool
          : null,
      ccSliderReading: BarCcSliderReading.parse(json['ccSliderReading']),
      ccDetailLayout: BarCcDetailLayout.parse(json['ccDetailLayout']),
      ccGlassContrast: BarCcGlassContrast.parse(json['ccGlassContrast']),
      ccOpenMotion: BarCcOpenMotion.parse(json['ccOpenMotion']),
      popoverMotion: BarPopoverMotion.parse(json['popoverMotion']),
      popoverNetworkDetails: flag('popoverNetworkDetails', false),
      widgetOptions: parseScopedOptionMaps(json['widgetOptions']),
    );
  }

  void writeJson(Map<String, dynamic> json) {
    json['shape'] = shape.key;
    json['barSide'] = barSide.key;
    json['layout'] = layout.key;
    json['cap'] = cap.key;
    json['ground'] = ground.key;
    json['groundOpacity'] = groundOpacity;
    json['groundTint'] = groundTint.key;
    json['inkMode'] = inkMode.key;
    json['borderWidth'] = borderWidth;
    json['hairline'] = hairline;
    json['borderColour'] = borderColour.key;
    json['textScale'] = textScale;
    json['partGap'] = partGap;
    json['edgeMargin'] = edgeMargin;
    if (endInset == null) {
      json.remove('endInset');
    } else {
      json['endInset'] = endInset;
    }
    json['contentPadding'] = contentPadding;
    json['cornerRadius'] = cornerRadius;
    json['partPill'] = partPill.key;
    if (barHeight == null) {
      json.remove('barHeight');
    } else {
      json['barHeight'] = barHeight;
    }
    json['concaveEdge'] = concaveEdge;
    json['islandNotch'] = islandNotch;
    json['islandEnabled'] = islandEnabled;
    json['islandHoverPeek'] = islandHoverPeek;
    json['islandHoverFade'] = islandHoverFade;
    json['islandCursorAbsorb'] = islandCursorAbsorb;
    json['islandNoticeSeconds'] = islandNoticeSeconds;
    json['islandFadeDelayMs'] = islandFadeDelayMs;
    json['islandLongPressMs'] = islandLongPressMs;
    json['islandHoverIntentMs'] = islandHoverIntentMs;
    json['islandLeaveGraceMs'] = islandLeaveGraceMs;
    json['islandHudHoldMs'] = islandHudHoldMs;
    json['islandStatusHoldMs'] = islandStatusHoldMs;
    json['islandScrollAction'] = islandScrollAction.key;
    json['islandScrollStep'] = islandScrollStep;
    json['islandLyricsEnabled'] = islandLyricsEnabled;
    json['islandOnlineLyrics'] = islandOnlineLyrics;
    json['islandCompactLyrics'] = islandCompactLyrics;
    if (islandNotchLabel == null) {
      json.remove('islandNotchLabel');
    } else {
      json['islandNotchLabel'] = islandNotchLabel;
    }
    json['islandWidth'] = islandWidth;
    json['islandTimerSet'] = islandTimerSet;
    json['activityMedia'] = activityMedia;
    json['activityCharging'] = activityCharging;
    json['activityNotifications'] = activityNotifications;
    json['workspacePlacement'] = workspacePlacement.key;
    json['showSystemMenu'] = showSystemMenu;
    json['showAppMenu'] = showAppMenu;
    json['showClockDate'] = showClockDate;
    json['clockShowDate'] = clockShowDate;
    json['showTray'] = showTray;
    json['showWifi'] = showWifi;
    json['showVolume'] = showVolume;
    json['volumeVisibility'] = volumeVisibility.key;
    if (mediaVisibility == BarStatusVisibility.always) {
      json.remove('mediaVisibility');
    } else {
      json['mediaVisibility'] = mediaVisibility.key;
    }
    json['showBattery'] = showBattery;
    json['showBatteryPercent'] = showBatteryPercent;
    json['showNotifications'] = showNotifications;
    json['showControlCenter'] = showControlCenter;
    json['showSettingsButton'] = showSettingsButton;
    json['barAutoHideMode'] = barAutoHideMode.key;
    json['autoHide'] = autoHide;
    json['autoHideDelayMs'] = autoHideDelayMs;
    json['barRevealDelayMs'] = barRevealDelayMs;
    json['barHideDelayMs'] = barHideDelayMs;
    json['recentsClearedAt'] = recentsClearedAt;
    json['trayColour'] = trayColour;
    json['mergedNotificationCenter'] = mergedNotificationCenter;
    json['collapseItems'] = collapseItems;
    json['collapseAutoSeconds'] = collapseAutoSeconds;
    json['trayFold'] = trayFold.key;
    json['trayShown'] = List<String>.of(trayShown);
    json['trayAlwaysHidden'] = List<String>.of(trayAlwaysHidden);
    json['trayOrder'] = List<String>.of(trayOrder);
    json['trayShowDivider'] = trayShowDivider;
    json['trayHighlightHidden'] = trayHighlightHidden;
    json['trayInlineHoverExpand'] = trayInlineHoverExpand;
    json['trayExpandOnScroll'] = trayExpandOnScroll;
    json['trayAutoRehideOnOutsideClick'] = trayAutoRehideOnOutsideClick;
    json['trayCollapseBuiltinStatus'] = trayCollapseBuiltinStatus;
    json['trayAutoHideByFreq'] = trayAutoHideByFreq;
    json['trayAutoHideThreshold'] = trayAutoHideThreshold;
    json['trayEnableAlwaysHidden'] = trayEnableAlwaysHidden;
    json['trayDragModifier'] = trayDragModifier.key;
    json['trayShowAllOnDrag'] = trayShowAllOnDrag;
    json['trayModClickAlwaysHidden'] = trayModClickAlwaysHidden;
    json['trayDoubleClickAlwaysHidden'] = trayDoubleClickAlwaysHidden;
    json['trayHoverDelayMs'] = trayHoverDelayMs;
    json['trayDividerStyle'] = trayDividerStyle.key;
    json['trayRehideStrategy'] = trayRehideStrategy.key;
    json['trayTempShowSeconds'] = trayTempShowSeconds;
    json['trayFloatingLocation'] = trayFloatingLocation.key;
    json['trayItemSpacingOffset'] = trayItemSpacingOffset;
    json['trayHideAppMenusWhenCrowded'] = trayHideAppMenusWhenCrowded;
    json['traySurfaceAttentionItems'] = traySurfaceAttentionItems;
    json['showBluetooth'] = showBluetooth;
    json['showKeyboard'] = showKeyboard;
    json['keyboardAlwaysShow'] = keyboardAlwaysShow;
    json['showSearch'] = showSearch;
    json['showClipboard'] = showClipboard;
    json['clipboardLimit'] = clipboardLimit;
    json['bellShowUnreadCount'] = bellShowUnreadCount;
    json['activityHud'] = activityHud;
    json['workspaceScroll'] = workspaceScroll;
    json['workspaceScrollWrap'] = workspaceScrollWrap;
    json['workspaceScrollReverse'] = workspaceScrollReverse;
    json['workspaceShowEmpty'] = workspaceShowEmpty;
    json['workspacePreview'] = workspacePreview;
    json['workspacePreviewDelayMs'] = workspacePreviewDelayMs;
    json['workspacePreviewHoverClose'] = workspacePreviewHoverClose;
    json['workspacePreviewLeaveGraceMs'] = workspacePreviewLeaveGraceMs;
    json['workspacePreviewMode'] = workspacePreviewMode.key;
    json['workspaceTapActiveOpensOverview'] = workspaceTapActiveOpensOverview;
    json['workspaceShowWindowDots'] = workspaceShowWindowDots;
    if (workspaceNames.isEmpty) {
      json.remove('workspaceNames');
    } else {
      json['workspaceNames'] = WorkspaceNames.toJson(workspaceNames);
    }
    json['overviewShowMinimised'] = overviewShowMinimised;
    json['overviewMiddleClickCloses'] = overviewMiddleClickCloses;
    json['overviewLiveCurrentWorkspace'] = overviewLiveCurrentWorkspace;
    json['overviewLiveOtherWorkspaces'] = overviewLiveOtherWorkspaces;
    json['overviewLiveLimit'] = overviewLiveLimit;
    json['overviewCloseOnSwitch'] = overviewCloseOnSwitch;
    json['overviewShowWindowTitles'] = overviewShowWindowTitles.key;
    json['overviewCardSize'] = overviewCardSize.key;
    json['overviewShowWallpaper'] = overviewShowWallpaper;
    json['overviewCardWidth'] = overviewCardWidth;
    json['clockWeekday'] = clockWeekday;
    json['clockShowWeekday'] = clockShowWeekday;
    json['clockFormat24h'] = clockFormat24h;
    json['clockShowSeconds'] = clockShowSeconds;
    if (clockCustomFormat == null) {
      json.remove('clockCustomFormat');
    } else {
      json['clockCustomFormat'] = clockCustomFormat;
    }
    json['windowTitleMaxWidth'] = windowTitleMaxWidth;
    json['windowTitleShowIcon'] = windowTitleShowIcon;
    json['vitalsMetrics'] = List<String>.of(vitalsMetrics);
    json['vitalsShowIcons'] = vitalsShowIcons;
    if (!widgetPeek) {
      json.remove('widgetPeek');
    } else {
      json['widgetPeek'] = true;
    }
    json['statusScrollVolumeStep'] = statusScrollVolumeStep;
    json['statusScrollBrightnessStep'] = statusScrollBrightnessStep;
    json['activityRecording'] = activityRecording;
    json['activityStatus'] = activityStatus;
    json['activityTimer'] = activityTimer;
    json['activityProgress'] = activityProgress;
    json['islandSplit'] = islandSplit;
    json['islandSwipe'] = islandSwipe;
    json['islandHome'] = islandHome;
    json['showRecording'] = showRecording;
    json['showMic'] = showMic;
    json['barTooltipEnabled'] = barTooltipEnabled;
    json['tooltips'] = tooltips;
    json['barTooltipDelayMs'] = barTooltipDelayMs;
    json['barShowAppIcon'] = barShowAppIcon;
    json['barCompactMode'] = barCompactMode;
    json['barStatusScrollActions'] = barStatusScrollActions;
    json['systemMenuIcon'] = systemMenuIcon;
    if (systemMenuIconPath.isEmpty) {
      json.remove('systemMenuIconPath');
    } else {
      json['systemMenuIconPath'] = systemMenuIconPath;
    }
    json['systemMenuIconColorful'] = systemMenuIconColorful;
    json['systemMenuShowShellSettings'] = systemMenuShowShellSettings;
    json['systemMenuShowWallpaper'] = systemMenuShowWallpaper;
    json['systemMenuShowCaffeine'] = systemMenuShowCaffeine;
    json['systemMenuShowShortcuts'] = systemMenuShowShortcuts;
    if (aboutImagePath.isEmpty) {
      json.remove('aboutImagePath');
    } else {
      json['aboutImagePath'] = aboutImagePath;
    }
    json['aboutImageFit'] = aboutImageFit;
    json['aboutImageHeight'] = aboutImageHeight;
    json['aboutImageRadius'] = aboutImageRadius;
    json['aboutFields'] = List<String>.of(aboutFields);
    json['barEmptyDoubleClickAction'] = barEmptyDoubleClickAction.key;
    json['barEmptyMiddleClickAction'] = barEmptyMiddleClickAction.key;
    json['barEmptyScrollAction'] = barEmptyScrollAction.key;
    json['recentPlaces'] = recentPlaces;
    json['trayHidden'] = trayHidden;
    json['trayNever'] = trayNever;
    json['tileSizes'] = tileSizes;
    json['controls'] = controls;
    json['widgets'] = widgets;
    json['statusOrder'] = statusOrder;
    json['workspaceStyle'] = workspaceStyle.name;
    json['workspaceIndicatorStyle'] = workspaceIndicatorStyle.key;
    if (ccCustomTiles.isEmpty) {
      json.remove('ccCustomTiles');
    } else {
      json['ccCustomTiles'] = <Map<String, Object?>>[
        for (final tile in ccCustomTiles) Map<String, Object?>.of(tile),
      ];
    }
    if (customBarModules.isEmpty) {
      json.remove('customBarModules');
    } else {
      json['customBarModules'] = <Map<String, Object?>>[
        for (final module in customBarModules) Map<String, Object?>.of(module),
      ];
    }
    if (quickActionsCustom.isEmpty) {
      json.remove('quickActionsCustom');
    } else {
      json['quickActionsCustom'] = <Map<String, Object?>>[
        for (final action in quickActionsCustom) Map<String, Object?>.of(action),
      ];
    }
    json['ncWidgetColumns'] = ncWidgetColumns;
    json['ncShowDndToggle'] = ncShowDndToggle;
    json['ncShowFilterBar'] = ncShowFilterBar;
    if (ccShowPowerRow == null) {
      json.remove('ccShowPowerRow');
    } else {
      json['ccShowPowerRow'] = ccShowPowerRow;
    }
    json['ccSliderReading'] = ccSliderReading.key;
    json['ccDetailLayout'] = ccDetailLayout.key;
    json['ccGlassContrast'] = ccGlassContrast.key;
    if (ccOpenMotion == BarCcOpenMotion.dissolve) {
      json.remove('ccOpenMotion');
    } else {
      json['ccOpenMotion'] = ccOpenMotion.key;
    }
    if (popoverMotion == BarPopoverMotion.subtle) {
      json.remove('popoverMotion');
    } else {
      json['popoverMotion'] = popoverMotion.key;
    }
    json['popoverNetworkDetails'] = popoverNetworkDetails;
    if (widgetOptions.isEmpty) {
      json.remove('widgetOptions');
    } else {
      json['widgetOptions'] = <String, Map<String, Object?>>{
        for (final entry in widgetOptions.entries)
          entry.key: Map<String, Object?>.of(entry.value),
      };
    }
    final effPartOptions = effectivePartOptions;
    if (effPartOptions.isEmpty) {
      json.remove('partOptions');
    } else {
      json['partOptions'] = BarZones.partOptionsToJson(effPartOptions);
    }
    // A bar that was never arranged keeps no zones, so it goes on following
    // the settings above.
    final zones = explicitZones;
    if (zones == null) {
      json
        ..remove('start')
        ..remove('center')
        ..remove('end');
    } else {
      json['start'] = zones.start;
      json['center'] = zones.center;
      json['end'] = zones.end;
    }
  }
}

/// JSON file beside the dock's preferences. Unknown keys survive a write so an
/// older build cannot erase a newer setting.
class BarPreferencesStore {
  BarPreferencesStore(this.file) : _io = KitJsonFileStore(file);

  final File file;
  final KitJsonFileStore _io;

  static File defaultFile() {
    final resolved = KitJsonFileStore.pluginFile('denial_topbar.json');
    if (resolved == null) {
      throw const FileSystemException('No configuration directory');
    }
    return resolved;
  }

  Future<BarSettings> read() async =>
      BarSettings.fromJson(await _io.readAsync(strict: true));

  Future<void> write(BarSettings settings) async {
    final json = await _io.readAsync(strict: true);
    settings.writeJson(json);
    await _io.writeAsync(json);
  }
}
