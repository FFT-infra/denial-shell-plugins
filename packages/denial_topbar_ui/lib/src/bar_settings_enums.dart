part of 'bar_settings.dart';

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

