part of 'dock_settings.dart';

/// Where a dock accessory group sits relative to the application row.
enum DockSide {
  left,
  right,
  hidden;

  String get key => switch (this) {
    DockSide.left => 'left',
    DockSide.right => 'right',
    DockSide.hidden => 'hidden',
  };

  static DockSide parse(Object? value, {DockSide fallback = DockSide.right}) =>
      switch (value) {
        'left' => DockSide.left,
        'right' => DockSide.right,
        'hidden' => DockSide.hidden,
        _ => fallback,
      };
}

/// What a click on an application whose window is already in front does.
enum DockClickAction {
  /// Clicking the front-most application minimizes its active window.
  minimize,

  /// Clicking the front-most application focuses its next window, in stable
  /// window-list order.
  cycle,

  /// An application with several windows opens its previews instead, as Dash
  /// to Dock's "show window previews" does. One window behaves as [minimize].
  previews,

  /// A click only ever brings the application forward without minimizing.
  raise,

  /// Brings all unminimized windows of the application forward together without
  /// minimizing, matching native macOS Dock click semantics.
  raiseAll;

  String get key => switch (this) {
    DockClickAction.minimize => 'minimize',
    DockClickAction.cycle => 'cycle',
    DockClickAction.previews => 'previews',
    DockClickAction.raise => 'raise',
    DockClickAction.raiseAll => 'raiseAll',
  };

  static DockClickAction parse(
    Object? value, {
    DockClickAction fallback = DockClickAction.minimize,
  }) => switch (value) {
    'minimize' => DockClickAction.minimize,
    'cycle' => DockClickAction.cycle,
    'previews' => DockClickAction.previews,
    'raise' => DockClickAction.raise,
    'raiseAll' || 'raise-all' => DockClickAction.raiseAll,
    _ => fallback,
  };
}

/// What the middle button does on an application that is already running. A
/// stopped application always starts.
enum DockMiddleClickAction {
  newWindow,

  /// Closes the application's focused window, or its first one.
  close,
  minimize,
  nothing;

  String get key => switch (this) {
    DockMiddleClickAction.newWindow => 'new-window',
    DockMiddleClickAction.close => 'close',
    DockMiddleClickAction.minimize => 'minimize',
    DockMiddleClickAction.nothing => 'nothing',
  };

  static DockMiddleClickAction parse(Object? value) => switch (value) {
    'close' => DockMiddleClickAction.close,
    'minimize' => DockMiddleClickAction.minimize,
    'nothing' => DockMiddleClickAction.nothing,
    _ => DockMiddleClickAction.newWindow,
  };
}

/// Which windows make a smart-hiding dock retract, as Plank's hide modes
/// split them.
enum DockHideScope {
  /// Any window that reaches the dock.
  all,

  /// Only the focused window.
  active,

  /// Only a maximized window.
  maximized,

  /// Any non-minimized window on the current workspace and monitor.
  workspace;

  String get key => switch (this) {
    DockHideScope.all => 'all',
    DockHideScope.active => 'active',
    DockHideScope.maximized => 'maximized',
    DockHideScope.workspace => 'workspace',
  };

  static DockHideScope parse(Object? value) => switch (value) {
    'active' => DockHideScope.active,
    'maximized' => DockHideScope.maximized,
    'workspace' || 'anyWindow' => DockHideScope.workspace,
    _ => DockHideScope.all,
  };
}

/// What a pointer wheel turn over the dock does.
enum DockScrollAction {
  nothing,

  /// Bring the next window of the application under the pointer forward.
  cycleWindows,

  /// Move to the neighbouring workspace.
  switchWorkspace,

  /// Adjust system audio output volume.
  volume;

  String get key => switch (this) {
    DockScrollAction.nothing => 'nothing',
    DockScrollAction.cycleWindows => 'cycle-windows',
    DockScrollAction.switchWorkspace => 'switch-workspace',
    DockScrollAction.volume => 'volume',
  };

  static DockScrollAction parse(
    Object? value, {
    DockScrollAction fallback = DockScrollAction.nothing,
  }) => switch (value) {
    'cycle-windows' => DockScrollAction.cycleWindows,
    'switch-workspace' || 'workspace' => DockScrollAction.switchWorkspace,
    'volume' => DockScrollAction.volume,
    'nothing' || 'none' => DockScrollAction.nothing,
    _ => fallback,
  };
}

/// How the running marker under an icon is drawn.
enum DockIndicatorStyle {
  /// One dot per window, up to three, as macOS does.
  dot,

  /// A single bar the width of the icon.
  line,

  /// One short dash per window, up to four.
  dashes,

  /// The bar, cut into one segment per window, up to four.
  segments,

  /// One short capsule, longer under the application in front.
  pill,

  none;

  String get key => switch (this) {
    DockIndicatorStyle.dot => 'dot',
    DockIndicatorStyle.line => 'line',
    DockIndicatorStyle.dashes => 'dashes',
    DockIndicatorStyle.segments => 'segments',
    DockIndicatorStyle.pill => 'pill',
    DockIndicatorStyle.none => 'none',
  };

  static DockIndicatorStyle parse(
    Object? value, {
    DockIndicatorStyle fallback = DockIndicatorStyle.dot,
  }) => switch (value) {
    'dot' => DockIndicatorStyle.dot,
    'line' => DockIndicatorStyle.line,
    'dashes' => DockIndicatorStyle.dashes,
    'segments' => DockIndicatorStyle.segments,
    'pill' => DockIndicatorStyle.pill,
    'none' => DockIndicatorStyle.none,
    _ => fallback,
  };
}

/// How an application icon answers a launch.
enum DockLaunchFeedback {
  /// The macOS hop.
  hop,

  /// A slow opacity pulse, as Omarchy's dock does while an app starts.
  pulse,

  none;

  String get key => switch (this) {
    DockLaunchFeedback.hop => 'hop',
    DockLaunchFeedback.pulse => 'pulse',
    DockLaunchFeedback.none => 'none',
  };

  static DockLaunchFeedback parse(
    Object? value, {
    DockLaunchFeedback fallback = DockLaunchFeedback.hop,
  }) => switch (value) {
    'hop' => DockLaunchFeedback.hop,
    'pulse' => DockLaunchFeedback.pulse,
    'none' => DockLaunchFeedback.none,
    _ => fallback,
  };
}

/// Geometry of the window-preview popup. Named for the layout rather than the
/// desktop that popularised it.
enum DockPreviewStyle {
  /// A horizontal tray of cards above the dock.
  cards,

  /// A vertical stack of rows that follows the pointer along the dock.
  stack;

  String get key => this == DockPreviewStyle.stack ? 'stack' : 'cards';

  static DockPreviewStyle parse(
    Object? value, {
    DockPreviewStyle fallback = DockPreviewStyle.cards,
  }) => value == 'stack' ? DockPreviewStyle.stack : fallback;
}

enum DockPosition {
  left,
  bottom,
  right,
  top;

  String get key => switch (this) {
    DockPosition.left => 'left',
    DockPosition.bottom => 'bottom',
    DockPosition.right => 'right',
    DockPosition.top => 'top',
  };

  bool get isVertical => this == DockPosition.left || this == DockPosition.right;

  static DockPosition parse(
    Object? value, {
    DockPosition fallback = DockPosition.bottom,
  }) => switch (value) {
    'left' => DockPosition.left,
    'right' => DockPosition.right,
    'top' => DockPosition.top,
    _ => fallback,
  };
}

/// What resting the pointer on a window preview does. A click always
/// switches to the window.
enum DockPreviewHover {
  /// Fades the other windows so this one can be seen, and changes nothing:
  /// the peek Windows and Plasma give a taskbar thumbnail.
  highlight,

  /// Switches to the window without a click.
  focus,

  /// Only marks the preview under the pointer.
  nothing;

  String get key => switch (this) {
    DockPreviewHover.highlight => 'highlight',
    DockPreviewHover.focus => 'focus',
    DockPreviewHover.nothing => 'nothing',
  };

  /// [legacy] is the older `hoverFocusPreview` boolean. Its `true` was only
  /// ever the default, so it reads as the new default; `false` was a choice.
  static DockPreviewHover parse(Object? value, {Object? legacy}) =>
      switch (value) {
        'highlight' => DockPreviewHover.highlight,
        'focus' => DockPreviewHover.focus,
        'nothing' => DockPreviewHover.nothing,
        _ =>
          legacy == false
              ? DockPreviewHover.nothing
              : DockPreviewHover.highlight,
      };
}

/// How application icons are painted.
enum DockIconMode {
  color,
  grayscale,
  tinted,
  glass;

  String get key => switch (this) {
    DockIconMode.color => 'color',
    DockIconMode.grayscale => 'grayscale',
    DockIconMode.tinted => 'tinted',
    DockIconMode.glass => 'glass',
  };

  static DockIconMode parse(
    Object? value, {
    DockIconMode fallback = DockIconMode.color,
  }) => switch (value) {
    'grayscale' => DockIconMode.grayscale,
    'tinted' => DockIconMode.tinted,
    'glass' => DockIconMode.glass,
    _ => fallback,
  };
}

/// Which icon language the dock's own items speak.
///
/// [macos] draws a stacked folder, a wire trash can and a Launchpad grid, the
/// silhouettes. [denial] keeps the accent-tinted
/// rounded tile the dock shipped with, so the old look stays one setting away.
enum DockAppearance {
  macos,
  denial;

  String get key => this == DockAppearance.denial ? 'denial' : 'macos';

  static DockAppearance parse(
    Object? value, {
    DockAppearance fallback = DockAppearance.macos,
  }) => value == 'denial' ? DockAppearance.denial : fallback;
}

/// How an icon responds visually when the pointer hovers over it.
enum DockHoverAnimationStyle {
  magnify,
  hop,
  pulse,
  none;

  String get key => name;

  static DockHoverAnimationStyle parse(
    Object? value, {
    DockHoverAnimationStyle fallback = DockHoverAnimationStyle.magnify,
  }) => switch (value) {
    'magnify' => DockHoverAnimationStyle.magnify,
    'hop' => DockHoverAnimationStyle.hop,
    'pulse' => DockHoverAnimationStyle.pulse,
    'none' => DockHoverAnimationStyle.none,
    _ => fallback,
  };
}

/// Where the running indicator sits relative to its icon.
enum DockIndicatorPosition {
  edge,
  opposite,
  underIcon;

  String get key => name;

  static DockIndicatorPosition parse(
    Object? value, {
    DockIndicatorPosition fallback = DockIndicatorPosition.edge,
  }) => switch (value) {
    'edge' => DockIndicatorPosition.edge,
    'opposite' => DockIndicatorPosition.opposite,
    'underIcon' || 'under-icon' => DockIndicatorPosition.underIcon,
    _ => fallback,
  };
}

/// Visual cue when an application requests urgent attention.
enum DockAttentionStyle {
  bounce,
  glow,
  badge,
  none;

  String get key => name;

  static DockAttentionStyle parse(
    Object? value, {
    DockAttentionStyle fallback = DockAttentionStyle.bounce,
  }) => switch (value) {
    'bounce' => DockAttentionStyle.bounce,
    'glow' => DockAttentionStyle.glow,
    'badge' => DockAttentionStyle.badge,
    'none' => DockAttentionStyle.none,
    _ => fallback,
  };
}

/// What a touch long-press on a Dock app icon does.
enum DockTouchLongPressAction {
  menuAndDrag,
  dragOnly,
  menuOnly,
  previews;

  String get key => name;

  static DockTouchLongPressAction parse(
    Object? value, {
    DockTouchLongPressAction fallback = DockTouchLongPressAction.menuAndDrag,
  }) => switch (value) {
    'menuAndDrag' => DockTouchLongPressAction.menuAndDrag,
    'dragOnly' => DockTouchLongPressAction.dragOnly,
    'menuOnly' => DockTouchLongPressAction.menuOnly,
    'previews' => DockTouchLongPressAction.previews,
    _ => fallback,
  };
}

/// What swiping inward from a Dock app icon triggers.
enum DockTouchSwipeAction {
  previews,
  newWindow,
  menu,
  none;

  String get key => name;

  static DockTouchSwipeAction parse(
    Object? value, {
    DockTouchSwipeAction fallback = DockTouchSwipeAction.previews,
  }) => switch (value) {
    'previews' => DockTouchSwipeAction.previews,
    'newWindow' => DockTouchSwipeAction.newWindow,
    'menu' => DockTouchSwipeAction.menu,
    'none' => DockTouchSwipeAction.none,
    _ => fallback,
  };
}

/// What clicking an application with a modifier key (Shift, Ctrl, Alt, or Super/Cmd) does.
enum DockModifierClickAction {
  newWindow,
  minimize,
  cycle,
  raise,
  close,
  previews,
  showInFiles,
  hideOthers,
  none;

  String get key => name;

  static DockModifierClickAction parse(
    Object? value, {
    DockModifierClickAction fallback = DockModifierClickAction.none,
  }) => switch (value) {
    'newWindow' || 'new-window' => DockModifierClickAction.newWindow,
    'minimize' => DockModifierClickAction.minimize,
    'cycle' => DockModifierClickAction.cycle,
    'raise' => DockModifierClickAction.raise,
    'close' => DockModifierClickAction.close,
    'previews' => DockModifierClickAction.previews,
    'showInFiles' || 'show-in-files' => DockModifierClickAction.showInFiles,
    'hideOthers' || 'hide-others' => DockModifierClickAction.hideOthers,
    'none' || 'nothing' => DockModifierClickAction.none,
    _ => fallback,
  };
}

/// What clicking empty background space on the Dock capsule does.
enum DockEmptyClickAction {
  none,
  launcher,
  overview;

  String get key => name;

  static DockEmptyClickAction parse(
    Object? value, {
    DockEmptyClickAction fallback = DockEmptyClickAction.none,
  }) => switch (value) {
    'none' => DockEmptyClickAction.none,
    'launcher' => DockEmptyClickAction.launcher,
    'overview' => DockEmptyClickAction.overview,
    _ => fallback,
  };
}

/// What scrolling over empty background space on the Dock capsule does.
enum DockEmptyScrollAction {
  none,
  switchWorkspace,
  volume;

  String get key => name;

  static DockEmptyScrollAction parse(
    Object? value, {
    DockEmptyScrollAction fallback = DockEmptyScrollAction.none,
  }) => switch (value) {
    'none' => DockEmptyScrollAction.none,
    'switchWorkspace' => DockEmptyScrollAction.switchWorkspace,
    'volume' => DockEmptyScrollAction.volume,
    _ => fallback,
  };
}

/// Which monitor(s) display the Dock surface.
enum DockMonitorMode {
  all,
  primaryOnly,
  followCursor;

  String get key => name;

  static DockMonitorMode parse(
    Object? value, {
    DockMonitorMode fallback = DockMonitorMode.all,
  }) => switch (value) {
    'all' => DockMonitorMode.all,
    'primaryOnly' => DockMonitorMode.primaryOnly,
    'followCursor' => DockMonitorMode.followCursor,
    _ => fallback,
  };
}

/// What pressing `activate_1..9` shortcuts does on the target application slot.
enum DockHotkeyAction {
  activate,
  previews,
  newWindow;

  String get key => name;

  static DockHotkeyAction parse(
    Object? value, {
    DockHotkeyAction fallback = DockHotkeyAction.activate,
  }) => switch (value) {
    'activate' => DockHotkeyAction.activate,
    'previews' => DockHotkeyAction.previews,
    'newWindow' || 'new-window' => DockHotkeyAction.newWindow,
    _ => fallback,
  };
}

/// Tinted-mode colours are stored as lowercase `#rrggbb`; anything else means
/// the shell accent.
String? normalizeTintColor(Object? value) {
  if (value is! String) return null;
  final text = value.trim().toLowerCase();
  return RegExp(r'^#[0-9a-f]{6}$').hasMatch(text) ? text : null;
}

/// Icons and their identity are matched without the `.desktop` suffix and case.
String normalizeAppId(String id) =>
    id.trim().toLowerCase().replaceFirst(RegExp(r'\.desktop$'), '');

/// A launcher recent entry as `desktop:org.example.App.desktop`, and a pin's
/// launch identity the same way. Both reduce to the icon identity, which is
/// what the dock keys everything by: leaving the prefix on would make the same
/// application two slots, one for its window and one for its launch record.
String appIdentity(String id) {
  final text = id.trim();
  final colon = text.indexOf(':');
  return normalizeAppId(colon >= 0 ? text.substring(colon + 1) : text);
}

/// A stored list of app ids, normalised and de-duplicated, in stored order.
List<String> _identityList(Object? value) {
  final ids = <String>[];
  if (value is! List) return ids;
  for (final entry in value) {
    if (entry is! String || entry.trim().isEmpty) continue;
    final key = appIdentity(entry);
    if (ids.contains(key)) continue;
    ids.add(key);
  }
  return ids;
}
