import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart' show kitModules;
import 'package:denial_design/kit_store.dart';

import 'bar_zones.dart';
import 'system_menu_icon_data.dart';
import 'tray_collapse.dart';
import 'tray_fold_policy.dart';
import 'package:denial_services/workspace_names.dart';

export 'bar_zones.dart';
export 'system_menu_icon_data.dart';
export 'tray_collapse.dart';
export 'tray_fold_policy.dart';
export 'package:denial_services/workspace_names.dart' show WorkspaceLabelStyle, WorkspaceNames;

part 'bar_settings_enums.dart';
part 'bar_settings_tray_enums.dart';
part 'bar_settings_ops.dart';
part 'bar_settings_copy.dart';
part 'bar_settings_codec.dart';
part 'bar_settings_store.dart';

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
  static const String forceQuit = 'forceQuit';
  static const String stageManagerToggle = 'stageManagerToggle';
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
    this.islandHoverPeek = false,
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
    this.focusVisibility = BarStatusVisibility.whenActive,
    this.displayVisibility = BarStatusVisibility.never,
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
    this.trayChevronStyle,
    this.trayRehideStrategy = BarTrayRehideStrategy.smart,
    this.trayTempShowSeconds = 8,
    this.trayFloatingLocation = BarTrayFloatingLocation.dynamic,
    this.trayItemSpacingOffset = 0,
    this.trayHideAppMenusWhenCrowded = false,
    this.traySurfaceAttentionItems = false,
    this.trayPopoutOnAttention = false,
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
  final BarStatusVisibility focusVisibility;
  bool get showFocus => focusVisibility != BarStatusVisibility.never;
  final BarStatusVisibility displayVisibility;
  bool get showDisplay => displayVisibility != BarStatusVisibility.never;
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
  /// Optional trigger chevron style override (`null` follows the active preset
  /// and fold mode defaults).
  final BarTrayChevronStyle? trayChevronStyle;
  final BarTrayRehideStrategy trayRehideStrategy;
  final int trayTempShowSeconds;
  final BarTrayFloatingLocation trayFloatingLocation;
  final double trayItemSpacingOffset;
  final bool trayHideAppMenusWhenCrowded;
  final bool traySurfaceAttentionItems;
  /// When enabled, folded tray icons reporting `SystemTrayStatus.needsAttention`
  /// temporarily surface onto the visible bar until attention clears.
  final bool trayPopoutOnAttention;
  final List<String> trayHidden;
  final List<String> trayNever;

  /// Tiles and widgets the user resized, as `id:WxH`.
  final List<String> tileSizes;

  /// Control Centre tiles, widgets and status items, each in display order.
  final List<String> controls;
  final List<String> widgets;
  final List<String> statusOrder;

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

  /// Parses an exported bundle over [base].
  static BarSettings fromBundle(
    Map<String, Object?> bundle, {
    BarSettings base = BarSettings.defaults,
  }) => base.applyBundle(bundle);


  factory BarSettings.fromJson(Map<String, dynamic> json) =>
      _barSettingsFromJson(json);
}
