import 'dart:io';

import 'package:denial_design/kit_chrome_spec.dart';
import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_services/kit_action_registry.dart';

import 'dock_look.dart';
import 'dock_metrics.dart';
import 'dock_visibility.dart';
import 'dock_zones.dart';

export 'dock_visibility.dart' show DockVisibility, DockVisibilityMode;
export 'dock_zones.dart';


part 'dock_settings_enums.dart';
part 'dock_settings_models.dart';
part 'dock_settings_ops.dart';
part 'dock_settings_codec.dart';

class DockSettings {
  const DockSettings({
    this.pinned = defaultPins,
    this.visibility = DockVisibilityMode.always,
    this.clickAction = DockClickAction.minimize,
    this.iconSize = defaultIconSize,
    this.magnification = true,
    this.magnificationAmount = 0.6,
    this.position = DockPosition.bottom,
    this.iconMode = DockIconMode.color,
    this.appearance = DockAppearance.macos,
    this.iconOpacity = 1.0,
    this.tintColor,
    this.revealIndicator = true,
    this.launchFeedback = DockLaunchFeedback.hop,
    this.indicatorStyle = DockIndicatorStyle.dot,
    this.multiWindowDots = false,
    this.hoverPreviews = true,
    this.previewStyle = DockPreviewStyle.cards,
    this.dimInactivePinned = false,
    this.previewHover = DockPreviewHover.highlight,
    this.showBadges = true,
    this.showSuggestions = true,
    this.scrollAction = DockScrollAction.nothing,
    this.scrollReversed = false,
    this.scrollWraps = false,
    this.launcherSide = DockSide.left,
    this.extrasSide = DockSide.right,
    this.showTrash = true,
    this.folders = const [],
    this.files = const [],
    this.accessoryOrder = const [],
    this.dismissedSuggestions = const [],
    this.recentCount = defaultRecentCount,
    this.recentsOrder = const [],
    this.parkedRecents = const [],
    this.middleClickAction = DockMiddleClickAction.newWindow,
    this.hideScope = DockHideScope.all,
    this.revealDelayMs = defaultRevealDelayMs,
    this.hideDelayMs = defaultHideDelayMs,
    this.previewDelayMs = defaultPreviewDelayMs,
    this.showProgress = true,
    this.showAttention = true,
    this.showDesktopActions = true,
    this.showActionToasts = false,
    this.showAudioIndicator = false,
    this.lockItems = false,
    this.currentWorkspaceOnly = false,
    this.previewMiddleClose = false,
    this.avoidReservedEdge = true,
    bool? allMonitors,
    DockMonitorMode? monitorMode,
    this.showMinimizedWindows = true,
    this.look = const {},
    this.lookByStyle = const {},
    this.chosen = const {},
    this.explicitZones,
    this.align = DockAlign.packed,
    this.labelDwellMs = defaultLabelDwellMs,
    this.maxScale = defaultMaxScale,
    this.magnificationRadius = defaultMagnificationRadius,
    this.liftRatio = defaultLiftRatio,
    this.hoverAnimationStyle = DockHoverAnimationStyle.magnify,
    this.showUnpinnedRunning = true,
    this.currentMonitorOnly = false,
    this.previewMaxColumns = defaultPreviewMaxColumns,
    this.previewShowCloseButton = true,
    this.shiftClickAction = DockModifierClickAction.newWindow,
    this.ctrlClickAction = DockModifierClickAction.none,
    this.altClickAction = DockModifierClickAction.none,
    this.metaClickAction = DockModifierClickAction.showInFiles,
    this.emptyClickAction = DockEmptyClickAction.none,
    this.hotkeyAction = DockHotkeyAction.activate,
    this.cornerRadiusOverride,
    this.floatingMarginOverride,
    this.distinctFocusedIndicator = true,
    this.customShortcuts = const [],
    this.appGroups = const [],
    this.previewHoverDelayMs = defaultPreviewHoverDelayMs,
    this.previewThumbSize = defaultPreviewThumbSize,
    this.indicatorPosition = DockIndicatorPosition.edge,
    this.indicatorSize = defaultIndicatorSize,
    this.attentionStyle = DockAttentionStyle.bounce,
    this.autoHideEdgeDepth = defaultAutoHideEdgeDepth,
    this.baseInset = defaultBaseInset,
    this.touchEdgeSwipeReveal = true,
    this.touchEdgeSwipeThreshold = defaultTouchEdgeSwipeThreshold,
    this.touchMagnify = true,
    this.touchLongPressMs = defaultTouchLongPressMs,
    this.touchLongPressAction = DockTouchLongPressAction.menuAndDrag,
    this.touchSwipeInwardAction = DockTouchSwipeAction.previews,
    this.touchHitSlop = defaultTouchHitSlop,
    this.folderShowHiddenFiles = false,
    this.folderMaxFanItems = defaultFolderMaxFanItems,
    this.folderGridColumns = defaultFolderGridColumns,
    this.emptyDoubleClickAction = DockEmptyClickAction.none,
    this.emptyScrollAction = DockEmptyScrollAction.none,
    this.dividerGestures,
    this.plateGestures,
  }) : monitorMode =
           monitorMode ??
           (allMonitors == false
               ? DockMonitorMode.primaryOnly
               : DockMonitorMode.all);

  /// Base icon edge before magnification.
  static const double defaultIconSize = 48.0;
  static const double minIconSize = 28.0;
  static const double maxIconSize = 72.0;
  static const double iconSizeStep = 4.0;
  static const double gap = 8.0;

  /// Cross-axis inset between the capsule edge and the icons. macOS keeps this
  /// small: the capsule is only a few pixels taller than the icon.
  static const double padding = 5.0;

  /// Inset at the two ends of the row, which is looser than the cross-axis
  /// padding in every reference dock.
  static const double edgePadding = 10.0;
  static const double minMagnificationAmount = 0.0;
  static const double maxMagnificationAmount = 1.0;
  static const double magnificationAmountStep = 0.1;
  static const double defaultMaxScale = 1.6;
  static const double minMaxScale = 1.1;
  static const double maxMaxScale = 2.4;
  static const double maxScaleStep = 0.1;
  static const double defaultMagnificationRadius = 140.0;
  static const double minMagnificationRadius = 60.0;
  static const double maxMagnificationRadius = 280.0;
  static const double magnificationRadiusStep = 10.0;
  static const double defaultLiftRatio = 0.25;
  static const double minLiftRatio = 0.0;
  static const double maxLiftRatio = 0.6;
  static const double liftRatioStep = 0.05;
  static const int defaultLabelDwellMs = 250;
  static const int minLabelDwellMs = 0;
  static const int maxLabelDwellMs = 1000;
  static const int labelDwellStepMs = 25;
  static const int defaultPreviewMaxColumns = 4;
  static const int minPreviewMaxColumns = 1;
  static const int maxPreviewMaxColumns = 8;
  static const double minOverrideRadius = 0.0;
  static const double maxOverrideRadius = 40.0;
  static const double minOverrideMargin = 0.0;
  static const double maxOverrideMargin = 40.0;
  static const int defaultPreviewHoverDelayMs = 300;
  static const int minPreviewHoverDelayMs = 0;
  static const int maxPreviewHoverDelayMs = 1200;
  static const int previewHoverDelayStepMs = 25;
  static const double defaultPreviewThumbSize = 180.0;
  static const double minPreviewThumbSize = 110.0;
  static const double maxPreviewThumbSize = 320.0;
  static const double previewThumbSizeStep = 10.0;
  static const double defaultIndicatorSize = 1.0;
  static const double minIndicatorSize = 0.6;
  static const double maxIndicatorSize = 1.8;
  static const double indicatorSizeStep = 0.1;
  static const double defaultAutoHideEdgeDepth = 12.0;
  static const double minAutoHideEdgeDepth = 4.0;
  static const double maxAutoHideEdgeDepth = 32.0;
  static const double autoHideEdgeDepthStep = 2.0;
  static const double defaultBaseInset = 10.0;
  static const double minBaseInset = 0.0;
  static const double maxBaseInset = 32.0;
  static const double baseInsetStep = 2.0;
  static const double defaultTouchEdgeSwipeThreshold = 28.0;
  static const double minTouchEdgeSwipeThreshold = 12.0;
  static const double maxTouchEdgeSwipeThreshold = 80.0;
  static const double touchEdgeSwipeThresholdStep = 2.0;
  static const int defaultTouchLongPressMs = 420;
  static const int minTouchLongPressMs = 200;
  static const int maxTouchLongPressMs = 900;
  static const int touchLongPressStepMs = 20;
  static const double defaultTouchHitSlop = 6.0;
  static const double minTouchHitSlop = 0.0;
  static const double maxTouchHitSlop = 16.0;
  static const double touchHitSlopStep = 1.0;
  static const int defaultFolderMaxFanItems = 10;
  static const int minFolderMaxFanItems = 4;
  static const int maxFolderMaxFanItems = 20;
  static const int defaultFolderGridColumns = 5;
  static const int minFolderGridColumns = 3;
  static const int maxFolderGridColumns = 8;
  static const double minIconOpacity = 0.1;
  static const double iconOpacityStep = 0.1;

  /// Release glide for a dragged icon; same 180ms ease as the reference dock's
  /// neighbour reorder.
  static const double dragSettleSeconds = 0.18;

  /// A fresh install starts with an empty dock; pin applications from their
  /// context menu. Shipping one machine's app set would render placeholders
  /// on every other machine.
  static const List<DockPin> defaultPins = [];

  static const DockSettings defaults = DockSettings();

  final List<DockPin> pinned;
  final DockVisibilityMode visibility;
  final DockClickAction clickAction;

  /// Base icon edge before magnification, clamped to the supported range.
  final double iconSize;

  final bool magnification;

  /// Extra scale at the pointer, as a fraction of [maxScale]'s headroom:
  /// 0 keeps icons at their base size, 1 is the full 1.6x peak.
  final double magnificationAmount;

  final DockPosition position;
  final DockIconMode iconMode;

  /// The icon language for the dock's own items (stack, trash, launcher).
  final DockAppearance appearance;

  /// Opacity of the filtered icon modes; colour icons always draw at full
  /// strength.
  final double iconOpacity;

  /// Tinted-mode colour as `#rrggbb`; null follows the shell accent.
  final String? tintColor;

  /// Draws a short bar on the dock's edge while it is retracted, so the hidden
  /// strip is still discoverable.
  final bool revealIndicator;

  final DockLaunchFeedback launchFeedback;
  final DockIndicatorStyle indicatorStyle;

  /// When [indicatorStyle] is [DockIndicatorStyle.dot], shows up to 3 dots
  /// reflecting the open window count; off by default so macOS shows 1 dot.
  final bool multiWindowDots;

  /// Whether hovering an application icon opens window previews automatically.
  final bool hoverPreviews;
  final DockPreviewStyle previewStyle;

  /// Fades a pinned application that has no window, so the running ones read
  /// first; off by default to preserve standard Dock click focus.
  final bool dimInactivePinned;

  /// Focuses a window as the pointer reaches its preview, in either preview
  /// style. On by default, as in Omarchy's dock; turning it off keeps the
  /// pointer from moving focus while the previews are open.
  final DockPreviewHover previewHover;

  /// Counts unread notifications on the application's icon.
  final bool showBadges;

  final bool showSuggestions;

  final DockScrollAction scrollAction;

  /// Inverts the wheel's direction, for a natural-scroll mouse.
  final bool scrollReversed;

  /// Steps from the last workspace round to the first and back.
  final bool scrollWraps;

  final DockSide launcherSide;
  final DockSide extrasSide;
  final bool showTrash;
  final List<DockFolder> folders;

  /// Single files pinned to the dock, in dock order. A file sits beside the
  /// folders and opens in whatever handles it.
  final List<DockFile> files;

  /// Mixed display order of trailing accessory items (`folder:/path`,
  /// `file:/path`, `shortcut:id`). Empty falls back to `folders -> files ->
  /// customShortcuts` for backward compatibility.
  final List<String> accessoryOrder;

  /// Normalized mixed accessory keys covering every pinned folder, file, and
  /// custom shortcut cleanly.
  List<String> get normalizedAccessoryOrder => DockAccessoryKey.normalizeOrder(
    folders: folders,
    files: files,
    customShortcuts: customShortcuts,
    accessoryOrder: accessoryOrder,
  );

  /// Normalized application ids the user dragged out of the suggestions. The
  /// launcher still records them as recent, so the dock filters them here
  /// rather than asking the host to forget the launch.
  final List<String> dismissedSuggestions;

  /// How many suggestions the dock shows. macOS keeps three closed apps in its
  /// recent section and exposes the number as `show-recent-count`; the range
  /// here is wider because a dock this large can hold more.
  final int recentCount;

  /// The unpinned section itself, oldest first. An id keeps its position after
  /// its app quits, which is what stops one launch from shifting every
  /// neighbour.
  final List<String> recentsOrder;

  /// Ids the section dropped, oldest first, so a smaller count or a hidden
  /// section does not throw the history away.
  final List<String> parkedRecents;

  final DockMiddleClickAction middleClickAction;

  /// Which windows retract a smart-hiding dock.
  final DockHideScope hideScope;

  /// How long the pointer rests on the screen edge before a hidden dock
  /// comes out, and how long it stays after the pointer leaves.
  final int revealDelayMs;

  final int hideDelayMs;

  /// How long the pointer rests on an icon before its previews open.
  final int previewDelayMs;

  /// What the user changed about the capsule's look, as overrides on the
  /// preset of the shell look in force; see [DockLook.resolve]. Kept as the
  /// map the file holds, so a key a newer build wrote is carried through.
  final Map<String, Object?> look;

  /// Per-look cosmetic overrides keyed by shell style id, so tweaks made
  /// while previewing or using one look do not leak onto another look.
  final Map<String, Map<String, Object?>> lookByStyle;

  static Map<String, Map<String, Object?>> _cleanedLookByStyle(Object? stored) {
    if (stored is! Map) return const {};
    final next = <String, Map<String, Object?>>{};
    for (final entry in stored.entries) {
      if (entry.key is! String || (entry.key as String).isEmpty) continue;
      final cleaned = DockLook.cleaned(entry.value);
      if (cleaned.isNotEmpty) next[entry.key as String] = cleaned;
    }
    return Map.unmodifiable(next);
  }

  /// The capsule's look under the shell look called [styleId]. [preset] is
  /// that look's preset when the caller has worked it out from the look's
  /// own values; without it the preset is found by name.
  DockLook lookFor(String? styleId, {DockLook? preset}) {
    final scoped = styleId == null ? null : lookByStyle[styleId];
    final combined = scoped == null || scoped.isEmpty
        ? look
        : <String, Object?>{...look, ...scoped};
    return DockLook.resolve(preset ?? DockLook.preset(styleId), combined);
  }

  /// Which of [iconSize], [magnification], [magnificationAmount] and
  /// [indicatorStyle] the user set, by the key [DockMetrics] knows each
  /// under. The others follow the look of the shell in force, whatever
  /// value this object holds for them.
  final Set<String> chosen;

  /// The dock's metrics under the shell look called [styleId], for a dock
  /// of [shape], or of the shape these settings give when none is named.
  /// What the user set lies over the look's own values, see
  /// [DockMetrics.resolve].
  DockMetrics metricsFor(
    String? styleId, {
    DockShape? shape,
    DockMetrics? preset,
  }) =>
      DockMetrics.resolve(
        (preset ?? DockMetrics.preset(styleId)).shaped(
          shape ?? lookFor(styleId).shape,
        ),
        <String, Object?>{
          ...look,
          ...?lookByStyle[styleId],
          if (chosen.contains(DockMetrics.iconSizeKey))
            DockMetrics.iconSizeKey: iconSize,
          if (chosen.contains(DockMetrics.magnifyKey))
            DockMetrics.magnifyKey: magnification,
          if (chosen.contains(DockMetrics.magnifyAmountKey))
            DockMetrics.magnifyAmountKey: magnificationAmount,
          if (chosen.contains(DockMetrics.indicatorKey))
            DockMetrics.indicatorKey: indicatorStyle.key,
        },
      );

  /// These settings with the value stored under [key] following the look
  /// again; see [chosen].
  DockSettings following(String key) =>
      copyWith(chosen: <String>{...chosen}..remove(key));

  /// Draws the progress an application publishes through the Unity launcher
  /// API along the bottom of its icon.
  final bool showProgress;

  /// Shakes an icon whose application asks for attention the same way.
  final bool showAttention;

  /// Lists the desktop file's own actions in the icon's menu.
  final bool showDesktopActions;

  /// Shows floating confirmation toasts when unpinning items or dropping files
  /// onto the Dock (defaults to `false` to match silent macOS behavior).
  final bool showActionToasts;

  /// Marks an application that is playing sound.
  final bool showAudioIndicator;

  /// Keeps icons from being dragged and the dock from being resized.
  final bool lockItems;

  /// Counts only the windows on the workspace in view.
  final bool currentWorkspaceOnly;

  /// Lets the middle button close a window from its preview.
  final bool previewMiddleClose;

  /// Moves the dock inward when something else, such as a bar, reserves the
  /// edge it sits on.
  final bool avoidReservedEdge;

  /// Which monitor(s) show the Dock surface.
  final DockMonitorMode monitorMode;

  /// Legacy compatibility view of [monitorMode].
  bool get allMonitors => monitorMode == DockMonitorMode.all;

  /// Lists minimized windows as live thumbnail tiles on the accessory side of
  /// the dock.
  final bool showMinimizedWindows;

  /// What sits before and after the applications, once it has been set as
  /// such. Null while the file holds none, and then [launcherSide],
  /// [extrasSide] and [showTrash] decide as they always did.
  final DockZones? explicitZones;

  /// Where the applications sit along a dock that lies on its whole edge.
  final DockAlign align;

  /// Delay before the hover name tooltip appears.
  final int labelDwellMs;

  /// Peak magnification multiplier at full magnification amount.
  final double maxScale;

  /// Spatial reach of the magnification wave along the Dock axis.
  final double magnificationRadius;

  /// Share of growth lifted away from the screen edge when magnified.
  final double liftRatio;

  /// Animation style applied when hovering an icon.
  final DockHoverAnimationStyle hoverAnimationStyle;

  /// Whether unpinned running applications appear on the Dock.
  final bool showUnpinnedRunning;

  /// Whether running apps/windows are filtered to the Dock's own monitor.
  final bool currentMonitorOnly;

  /// Maximum preview cards per row in card preview mode.
  final int previewMaxColumns;

  /// Whether window preview cards/rows show a close button.
  final bool previewShowCloseButton;

  /// Action taken on Shift+Click of an application icon.
  final DockModifierClickAction shiftClickAction;

  /// Action taken on Ctrl+Click of an application icon.
  final DockModifierClickAction ctrlClickAction;

  /// Action taken on Alt+Click of an application icon.
  final DockModifierClickAction altClickAction;

  /// Action taken on Super/Cmd+Click of an application icon.
  final DockModifierClickAction metaClickAction;

  /// Action taken when clicking empty capsule space.
  final DockEmptyClickAction emptyClickAction;

  /// Action taken when invoking `activate_1..9` shortcuts.
  final DockHotkeyAction hotkeyAction;

  /// Optional corner radius override; null follows the active look.
  final double? cornerRadiusOverride;

  /// Optional floating edge margin override; null follows the active look.
  final double? floatingMarginOverride;

  /// Whether the focused application's running indicator is visually distinct.
  final bool distinctFocusedIndicator;

  /// User-defined command, script, or URL shortcuts pinned on the Dock.
  final List<DockCustomShortcut> customShortcuts;

  /// User-created application folders (2x2 mini-grid tiles) pinned on the Dock.
  final List<DockAppGroup> appGroups;

  /// Hover dwell inside an open preview panel before switching focus / emphasizing.
  final int previewHoverDelayMs;

  /// Target card/thumbnail width in window preview popups.
  final double previewThumbSize;

  /// Where the running indicator is positioned relative to the icon.
  final DockIndicatorPosition indicatorPosition;

  /// Scale multiplier applied to running indicators.
  final double indicatorSize;

  /// Visual style for urgent application attention requests.
  final DockAttentionStyle attentionStyle;

  /// How far a window must overlap the dock edge to trigger auto-hide.
  final double autoHideEdgeDepth;

  /// Base screen-edge inset used when floating or as initial layout margin.
  final double baseInset;

  /// Swipe inward from edge to reveal auto-hidden Dock, outward to dismiss.
  final bool touchEdgeSwipeReveal;

  /// Pixel threshold for edge and inward-icon touch swipes.
  final double touchEdgeSwipeThreshold;

  /// Wave magnification and thumb-cleared label while scrubbing with touch.
  final bool touchMagnify;

  /// Hold duration (ms) before touch long-press triggers.
  final int touchLongPressMs;

  /// Action taken on touch long-press of a Dock app icon.
  final DockTouchLongPressAction touchLongPressAction;

  /// Action taken when swiping inward from a Dock app icon.
  final DockTouchSwipeAction touchSwipeInwardAction;

  /// Extra touch hit padding for small targets (close X, resize divider, stacks).
  final double touchHitSlop;

  /// Whether hidden dotfiles appear inside Dock folder stacks and submenus.
  final bool folderShowHiddenFiles;

  /// Maximum entries fanned out from a folder stack before switching to Grid.
  final int folderMaxFanItems;

  /// Maximum columns used when displaying a folder stack in Grid view.
  final int folderGridColumns;

  /// Action triggered when double-clicking empty Dock capsule background.
  final DockEmptyClickAction emptyDoubleClickAction;

  /// Action triggered when scrolling over empty Dock capsule background.
  final DockEmptyScrollAction emptyScrollAction;

  /// Optional per-part gesture bindings on the Dock resize divider (`dock.divider`).
  /// Null uses [defaultDividerGestures] (right-click opens the Dock menu).
  final KitPartGestures? dividerGestures;

  /// Optional per-part gesture bindings on empty Dock capsule surface (`dock.plate`).
  /// Null follows preset archetype defaults (`none` on macOS, Dock menu on taskbar styles).
  final KitPartGestures? plateGestures;

  /// Default divider gesture: secondary click opens the declarative Dock menu.
  static const KitPartGestures defaultDividerGestures = KitPartGestures(
    onRightClick: KitActionBinding(actionId: 'dock.open_menu'),
  );

  /// Effective gestures for the Dock divider, falling back to [defaultDividerGestures].
  KitPartGestures effectiveDividerGestures() =>
      dividerGestures ?? defaultDividerGestures;

  /// Effective gestures for the empty Dock plate background tailored by [chrome].
  KitPartGestures effectivePlateGesturesForChrome(KitChromeSpec chrome) =>
      plateGestures ??
      (chrome.dockPlateMacGestures
          ? KitPartGestures.empty
          : defaultDividerGestures);

  /// Legacy compatibility helper delegating to [effectivePlateGesturesForChrome].
  KitPartGestures effectivePlateGestures(KitShellArchetype arch) =>
      effectivePlateGesturesForChrome(KitChromeSpec.forArchetype(arch));

  static bool? _leads(DockSide side) => switch (side) {
    DockSide.left => true,
    DockSide.right => false,
    DockSide.hidden => null,
  };

  static DockSide _sideOf(bool? leads) => switch (leads) {
    true => DockSide.left,
    false => DockSide.right,
    null => DockSide.hidden,
  };

  /// The zones the dock draws.
  DockZones get zones =>
      explicitZones ??
      DockZones.legacy(
        launcherLeading: _leads(launcherSide),
        extrasLeading: _leads(extrasSide),
        trash: showTrash,
      );


  static const int defaultRevealDelayMs = 90;
  static const int defaultHideDelayMs = 200;
  static const int maxRevealDelayMs = 1000;
  static const int maxHideDelayMs = 2000;
  static const int delayStepMs = 10;

  /// How long the pointer rests on an icon before its window previews open.
  ///
  /// The name label appears after 250 ms. Previews at 400 ms came only 150 ms
  /// behind it, so on the way to a click the label flashed and was replaced
  /// at once, and a pointer that merely slowed over an icon opened a panel.
  /// 600 ms keeps the two apart, and the wait is a setting for anyone who
  /// wants the 400 ms Windows uses for its taskbar thumbnails back.
  static const int defaultPreviewDelayMs = 600;
  static const int maxPreviewDelayMs = 1500;
  static const int previewDelayStepMs = 50;

  static int clampDelay(int value, int max) => value.clamp(0, max);

  static const int defaultRecentCount = 3;
  static const int minRecentCount = 0;
  static const int maxRecentCount = 8;

  static int clampRecentCount(int value) =>
      value.clamp(minRecentCount, maxRecentCount);

  /// Capsule height with no magnification.
  double get capsuleHeight => iconSize + padding * 2;

  bool get hasExtras =>
      showTrash ||
      folders.isNotEmpty ||
      files.isNotEmpty ||
      customShortcuts.isNotEmpty;


  static double clampIconSize(double value) {
    if (!value.isFinite) return defaultIconSize;
    return value.clamp(minIconSize, maxIconSize).toDouble();
  }

  static double clampIconOpacity(double value) {
    if (!value.isFinite) return 1.0;
    return value.clamp(minIconOpacity, 1.0).toDouble();
  }

  static double clampMagnification(double value) {
    if (!value.isFinite) return 0.6;
    return value
        .clamp(minMagnificationAmount, maxMagnificationAmount)
        .toDouble();
  }

  static int clampLabelDwellMs(int value) =>
      value.clamp(minLabelDwellMs, maxLabelDwellMs);

  static double clampMaxScale(double value) {
    if (!value.isFinite) return defaultMaxScale;
    return value.clamp(minMaxScale, maxMaxScale).toDouble();
  }

  static double clampMagnificationRadius(double value) {
    if (!value.isFinite) return defaultMagnificationRadius;
    return value
        .clamp(minMagnificationRadius, maxMagnificationRadius)
        .toDouble();
  }

  static double clampLiftRatio(double value) {
    if (!value.isFinite) return defaultLiftRatio;
    return value.clamp(minLiftRatio, maxLiftRatio).toDouble();
  }

  static int clampPreviewMaxColumns(int value) =>
      value.clamp(minPreviewMaxColumns, maxPreviewMaxColumns);

  static double? clampOptionalRadius(double? value) {
    if (value == null || !value.isFinite) return null;
    return value.clamp(minOverrideRadius, maxOverrideRadius).toDouble();
  }

  static double? clampOptionalMargin(double? value) {
    if (value == null || !value.isFinite) return null;
    return value.clamp(minOverrideMargin, maxOverrideMargin).toDouble();
  }

  static int clampPreviewHoverDelayMs(int value) =>
      value.clamp(minPreviewHoverDelayMs, maxPreviewHoverDelayMs);

  static double clampPreviewThumbSize(double value) {
    if (!value.isFinite) return defaultPreviewThumbSize;
    return value.clamp(minPreviewThumbSize, maxPreviewThumbSize).toDouble();
  }

  static double clampIndicatorSize(double value) {
    if (!value.isFinite) return defaultIndicatorSize;
    return value.clamp(minIndicatorSize, maxIndicatorSize).toDouble();
  }

  static double clampAutoHideEdgeDepth(double value) {
    if (!value.isFinite) return defaultAutoHideEdgeDepth;
    return value.clamp(minAutoHideEdgeDepth, maxAutoHideEdgeDepth).toDouble();
  }

  static double clampBaseInset(double value) {
    if (!value.isFinite) return defaultBaseInset;
    return value.clamp(minBaseInset, maxBaseInset).toDouble();
  }

  static double clampTouchEdgeSwipeThreshold(double value) {
    if (!value.isFinite) return defaultTouchEdgeSwipeThreshold;
    return value
        .clamp(minTouchEdgeSwipeThreshold, maxTouchEdgeSwipeThreshold)
        .toDouble();
  }

  static int clampTouchLongPressMs(int value) =>
      value.clamp(minTouchLongPressMs, maxTouchLongPressMs);

  static double clampTouchHitSlop(double value) {
    if (!value.isFinite) return defaultTouchHitSlop;
    return value.clamp(minTouchHitSlop, maxTouchHitSlop).toDouble();
  }

  static int clampFolderMaxFanItems(int value) =>
      value.clamp(minFolderMaxFanItems, maxFolderMaxFanItems);

  static int clampFolderGridColumns(int value) =>
      value.clamp(minFolderGridColumns, maxFolderGridColumns);

  double get effectiveMaxScale =>
      magnification && hoverAnimationStyle == DockHoverAnimationStyle.magnify
      ? 1.0 + (maxScale - 1.0) * magnificationAmount
      : 1.0;


  factory DockSettings.fromJson(Map<String, dynamic> json) =>
      _dockSettingsFromJson(json);
}
