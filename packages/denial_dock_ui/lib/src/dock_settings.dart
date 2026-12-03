import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_services/kit_action_registry.dart';

import 'dock_look.dart';
import 'dock_metrics.dart';
import 'dock_visibility.dart';
import 'dock_zones.dart';

export 'dock_visibility.dart' show DockVisibility, DockVisibilityMode;
export 'dock_zones.dart';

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

  /// A click only ever brings the application forward without minimizing, matching
  /// macOS Dock click behaviour.
  raise;

  String get key => switch (this) {
    DockClickAction.minimize => 'minimize',
    DockClickAction.cycle => 'cycle',
    DockClickAction.previews => 'previews',
    DockClickAction.raise => 'raise',
  };

  static DockClickAction parse(
    Object? value, {
    DockClickAction fallback = DockClickAction.minimize,
  }) => switch (value) {
    'minimize' => DockClickAction.minimize,
    'cycle' => DockClickAction.cycle,
    'previews' => DockClickAction.previews,
    'raise' => DockClickAction.raise,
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

/// What clicking an application with a modifier key (Shift, Ctrl, or Alt) does.
enum DockModifierClickAction {
  newWindow,
  minimize,
  cycle,
  raise,
  close,
  previews,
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

class DockPin {
  const DockPin({required this.id, required this.appId, required this.name});

  /// Opaque launch identity. [appId] is only the icon identity.
  final String id;
  final String appId;
  final String name;

  Map<String, String> toJson() => {'id': id, 'appId': appId, 'name': name};
}

/// How a folder stack opens. `auto` follows Finder: a fan while the folder fits
/// one column, a grid once it would run off the screen.
enum DockStackMode { auto, fan, grid, list }

extension DockStackModeKey on DockStackMode {
  String get key => switch (this) {
    DockStackMode.auto => 'auto',
    DockStackMode.fan => 'fan',
    DockStackMode.grid => 'grid',
    DockStackMode.list => 'list',
  };

  static DockStackMode parse(Object? value) => switch (value) {
    'fan' => DockStackMode.fan,
    'grid' => DockStackMode.grid,
    'list' => DockStackMode.list,
    _ => DockStackMode.auto,
  };
}

/// The order a folder stack lists its files in, matching Finder's Stack menu.
/// `manual` is the order the user dragged into place.
enum DockStackSortMode { added, modified, name, kind, manual }

extension DockStackSortModeKey on DockStackSortMode {
  String get key => switch (this) {
    DockStackSortMode.added => 'added',
    DockStackSortMode.modified => 'modified',
    DockStackSortMode.name => 'name',
    DockStackSortMode.kind => 'kind',
    DockStackSortMode.manual => 'manual',
  };

  static DockStackSortMode parse(Object? value) => switch (value) {
    'modified' => DockStackSortMode.modified,
    'name' => DockStackSortMode.name,
    'kind' => DockStackSortMode.kind,
    'manual' => DockStackSortMode.manual,
    _ => DockStackSortMode.added,
  };
}

/// A user-created folder on the Dock grouping multiple application IDs into a
/// single 2x2 mini-grid tile that expands into a popover app grid on tap.
class DockAppGroup {
  const DockAppGroup({
    required this.id,
    required this.name,
    required this.appIds,
  });

  final String id;
  final String name;
  final List<String> appIds;

  DockAppGroup copyWith({
    String? id,
    String? name,
    List<String>? appIds,
  }) => DockAppGroup(
    id: id ?? this.id,
    name: name ?? this.name,
    appIds: appIds ?? this.appIds,
  );

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'name': name,
    'appIds': appIds,
  };

  static DockAppGroup? fromJson(Object? value) {
    if (value is! Map) return null;
    final rawName = value['name'];
    if (rawName is! String || rawName.trim().isEmpty) return null;
    final name = rawName.trim();
    final rawId = value['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : 'group_${name.hashCode.toUnsigned(32)}';
    final rawApps = value['appIds'];
    final appIds = <String>[];
    final seen = <String>{};
    if (rawApps is List) {
      for (final item in rawApps) {
        if (item is String && item.trim().isNotEmpty) {
          final cleaned = item.trim();
          if (seen.add(cleaned)) appIds.add(cleaned);
        }
      }
    }
    return DockAppGroup(
      id: id,
      name: name,
      appIds: List<String>.unmodifiable(appIds),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DockAppGroup &&
      other.id == id &&
      other.name == name &&
      other.appIds.length == appIds.length &&
      Iterable<int>.generate(
        appIds.length,
      ).every((i) => other.appIds[i] == appIds[i]);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(appIds));
}

/// A user-defined command, script, or URL shortcut pinned on the Dock.
class DockCustomShortcut {
  const DockCustomShortcut({
    required this.id,
    required this.label,
    required this.command,
    this.iconName = 'terminal',
    this.isUrl = false,
  });

  final String id;
  final String label;
  final String command;
  final String iconName;
  final bool isUrl;

  DockCustomShortcut copyWith({
    String? id,
    String? label,
    String? command,
    String? iconName,
    bool? isUrl,
  }) => DockCustomShortcut(
    id: id ?? this.id,
    label: label ?? this.label,
    command: command ?? this.command,
    iconName: iconName ?? this.iconName,
    isUrl: isUrl ?? this.isUrl,
  );

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'label': label,
    'command': command,
    'iconName': iconName,
    if (isUrl) 'isUrl': true,
  };

  static DockCustomShortcut? fromJson(Object? value) {
    if (value is! Map) return null;
    final rawCommand = value['command'];
    if (rawCommand is! String || rawCommand.trim().isEmpty) return null;
    final command = rawCommand.trim();
    final rawLabel = value['label'];
    final label = rawLabel is String && rawLabel.trim().isNotEmpty
        ? rawLabel.trim()
        : command;
    final rawId = value['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : 'shortcut_${command.hashCode.toUnsigned(32)}';
    final rawIcon = value['iconName'];
    final iconName = rawIcon is String && rawIcon.trim().isNotEmpty
        ? rawIcon.trim()
        : 'terminal';
    return DockCustomShortcut(
      id: id,
      label: label,
      command: command,
      iconName: iconName,
      isUrl: value['isUrl'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DockCustomShortcut &&
      other.id == id &&
      other.label == label &&
      other.command == command &&
      other.iconName == iconName &&
      other.isUrl == isUrl;

  @override
  int get hashCode => Object.hash(id, label, command, iconName, isUrl);
}

/// A single file pinned to the accessory end of the dock, the way macOS lets
/// you drag one file out of a stack and keep it there.
class DockFile {
  const DockFile({required this.path, required this.label});

  final String path;
  final String label;

  Map<String, Object> toJson() => {'path': path, 'label': label};

  static DockFile? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['path'];
    if (path is! String || !path.startsWith('/')) return null;
    final label = value['label'];
    return DockFile(
      path: path,
      label: label is String && label.trim().isNotEmpty
          ? label.trim()
          : folderLabel(path),
    );
  }
}

/// A folder shortcut pinned to the accessory end of the dock.
class DockFolder {
  const DockFolder({
    required this.path,
    required this.label,
    this.view = DockStackMode.auto,
    this.sort = DockStackSortMode.added,
    this.order = const [],
    this.stacked = true,
  });

  final String path;
  final String label;
  final DockStackMode view;
  final DockStackSortMode sort;

  /// File names in the order the user dragged them, used by [sort] `manual`.
  /// Names rather than paths so a folder that moves on disk keeps its order.
  final List<String> order;

  /// Whether the icon shows a pile of the newest files or a plain folder.
  final bool stacked;

  Map<String, Object> toJson() => {
    'path': path,
    'label': label,
    'view': view.key,
    'sort': sort.key,
    if (order.isNotEmpty) 'order': order,
    if (!stacked) 'stacked': false,
  };

  static DockFolder? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['path'];
    if (path is! String || !path.startsWith('/')) return null;
    final label = value['label'];
    final order = value['order'];
    return DockFolder(
      path: normalizeFolderPath(path),
      label: label is String && label.trim().isNotEmpty
          ? label.trim()
          : folderLabel(path),
      view: DockStackModeKey.parse(value['view']),
      sort: DockStackSortModeKey.parse(value['sort']),
      order: order is List
          ? List.unmodifiable(order.whereType<String>())
          : const [],
      stacked: value['stacked'] != false,
    );
  }
}

/// Shortens `/home/me/Documents` style paths the way a file manager labels a
/// shortcut: the last segment, or the home directory itself.
String folderLabel(String path, {String homeLabel = 'Home', String? home}) {
  final normalized = normalizeFolderPath(path);
  final resolvedHome = home ?? Platform.environment['HOME'];
  if (resolvedHome != null && normalized == normalizeFolderPath(resolvedHome)) {
    return homeLabel;
  }
  final segments = normalized.split('/').where((part) => part.isNotEmpty);
  return segments.isEmpty ? normalized : segments.last;
}

/// Drops duplicate separators and a trailing slash so two spellings of the
/// same directory compare equal.
String normalizeFolderPath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return trimmed;
  final collapsed = trimmed.replaceAll(RegExp('/+'), '/');
  final withoutTrailing = collapsed.length > 1 && collapsed.endsWith('/')
      ? collapsed.substring(0, collapsed.length - 1)
      : collapsed;
  return withoutTrailing;
}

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
  static const double minIconSize = 32.0;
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

  /// Effective gestures for the empty Dock plate background tailored by [arch].
  KitPartGestures effectivePlateGestures(KitShellArchetype arch) =>
      plateGestures ??
      (arch == KitShellArchetype.macos
          ? KitPartGestures.empty
          : defaultDividerGestures);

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

  /// The dock's arrangement under the keys a shell preset names: what the
  /// two ends hold, the shape, how the applications are aligned, and the two
  /// switches a taskbar turns. [styleId] is the look of the shell in force,
  /// which decides the shape the user has not set.
  Map<String, Object?> layoutJson(String? styleId) => <String, Object?>{
    'leading': zones.leading,
    'trailing': zones.trailing,
    'shape': lookFor(styleId).shape.name,
    'align': align.key,
    'magnification': metricsFor(styleId).magnify,
    'visibility': visibility.key,
    'showMinimizedWindows': showMinimizedWindows,
  };

  /// These settings with the layout keys [changes] names laid over them.
  /// Keys it leaves out, and values of the wrong kind, change nothing. The
  /// older side settings follow the zones, so the two never disagree.
  DockSettings withLayout(Map<String, Object?> changes) {
    var next = this;
    if (changes['leading'] is List || changes['trailing'] is List) {
      final placed = DockZones.stored(
        changes['leading'],
        changes['trailing'],
        fallback: zones,
      );
      final extras = placed.leads(DockPart.stacks) ?? placed.leads(DockPart.trash);
      next = next.copyWith(
        zones: placed,
        launcherSide: _sideOf(placed.leads(DockPart.launcher)),
        extrasSide: _sideOf(extras),
        showTrash: extras == null ? null : placed.contains(DockPart.trash),
      );
    }
    final shape = changes['shape'];
    if (shape == DockShape.bar.name || shape == DockShape.floating.name) {
      final look = Map<String, Object?>.of(next.look);
      // Floating is what every preset of the look is, so it needs no
      // override; a stored one would only pin the shape against the look.
      if (shape == DockShape.bar.name) {
        look[DockLook.shapeKey] = shape;
      } else {
        look.remove(DockLook.shapeKey);
      }
      next = next.copyWith(look: look);
    }
    final magnify = changes['magnification'];
    final visible = changes['visibility'];
    final showMin = changes['showMinimizedWindows'];
    final pos = changes['position'];
    final iconSizeRaw = changes['iconSize'];
    final magAmtRaw = changes['magnificationAmount'];
    return next.copyWith(
      align: changes.containsKey('align')
          ? DockAlign.parse(changes['align'])
          : null,
      position: pos is String ? DockPosition.parse(pos) : null,
      iconSize: iconSizeRaw is num && iconSizeRaw.isFinite
          ? iconSizeRaw
              .toDouble()
              .clamp(DockSettings.minIconSize, DockSettings.maxIconSize)
              .toDouble()
          : null,
      magnificationAmount: magAmtRaw is num && magAmtRaw.isFinite
          ? magAmtRaw
              .toDouble()
              .clamp(
                DockSettings.minMagnificationAmount,
                DockSettings.maxMagnificationAmount,
              )
              .toDouble()
          : null,
      magnification: magnify is bool ? magnify : null,
      visibility: visible is String ? DockVisibilityMode.parse(visible) : null,
      showMinimizedWindows: showMin is bool ? showMin : null,
    );
  }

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

  DockSettings copyWith({
    List<DockPin>? pinned,
    DockVisibilityMode? visibility,
    DockClickAction? clickAction,
    double? iconSize,
    bool? magnification,
    double? magnificationAmount,
    DockPosition? position,
    DockIconMode? iconMode,
    DockAppearance? appearance,
    double? iconOpacity,
    String? tintColor,
    bool clearTint = false,
    bool? revealIndicator,
    DockLaunchFeedback? launchFeedback,
    DockIndicatorStyle? indicatorStyle,
    Set<String>? chosen,
    bool? hoverPreviews,
    DockPreviewStyle? previewStyle,
    bool? dimInactivePinned,
    DockPreviewHover? previewHover,
    bool? showBadges,
    bool? showSuggestions,
    DockScrollAction? scrollAction,
    bool? scrollReversed,
    bool? scrollWraps,
    DockSide? launcherSide,
    DockSide? extrasSide,
    bool? showTrash,
    List<DockFolder>? folders,
    List<DockFile>? files,
    List<String>? dismissedSuggestions,
    int? recentCount,
    List<String>? recentsOrder,
    List<String>? parkedRecents,
    DockMiddleClickAction? middleClickAction,
    DockHideScope? hideScope,
    int? revealDelayMs,
    int? hideDelayMs,
    int? previewDelayMs,
    Map<String, Object?>? look,
    Map<String, Map<String, Object?>>? lookByStyle,
    bool? showProgress,
    bool? showAttention,
    bool? showDesktopActions,
    bool? showAudioIndicator,
    bool? lockItems,
    bool? currentWorkspaceOnly,
    bool? previewMiddleClose,
    bool? avoidReservedEdge,
    bool? allMonitors,
    DockMonitorMode? monitorMode,
    bool? showMinimizedWindows,
    DockZones? zones,
    bool clearZones = false,
    DockAlign? align,
    int? labelDwellMs,
    double? maxScale,
    double? magnificationRadius,
    double? liftRatio,
    DockHoverAnimationStyle? hoverAnimationStyle,
    bool? showUnpinnedRunning,
    bool? currentMonitorOnly,
    int? previewMaxColumns,
    bool? previewShowCloseButton,
    DockModifierClickAction? shiftClickAction,
    DockModifierClickAction? ctrlClickAction,
    DockModifierClickAction? altClickAction,
    DockEmptyClickAction? emptyClickAction,
    DockHotkeyAction? hotkeyAction,
    double? cornerRadiusOverride,
    bool clearCornerRadiusOverride = false,
    double? floatingMarginOverride,
    bool clearFloatingMarginOverride = false,
    bool? distinctFocusedIndicator,
    List<DockCustomShortcut>? customShortcuts,
    List<DockAppGroup>? appGroups,
    int? previewHoverDelayMs,
    double? previewThumbSize,
    DockIndicatorPosition? indicatorPosition,
    double? indicatorSize,
    DockAttentionStyle? attentionStyle,
    double? autoHideEdgeDepth,
    double? baseInset,
    bool? touchEdgeSwipeReveal,
    double? touchEdgeSwipeThreshold,
    bool? touchMagnify,
    int? touchLongPressMs,
    DockTouchLongPressAction? touchLongPressAction,
    DockTouchSwipeAction? touchSwipeInwardAction,
    double? touchHitSlop,
    bool? folderShowHiddenFiles,
    int? folderMaxFanItems,
    int? folderGridColumns,
    DockEmptyClickAction? emptyDoubleClickAction,
    DockEmptyScrollAction? emptyScrollAction,
    KitPartGestures? Function()? dividerGestures,
    KitPartGestures? Function()? plateGestures,
  }) => DockSettings(
    pinned: pinned ?? this.pinned,
    visibility: visibility ?? this.visibility,
    clickAction: clickAction ?? this.clickAction,
    iconSize: clampIconSize(iconSize ?? this.iconSize),
    magnification: magnification ?? this.magnification,
    magnificationAmount: clampMagnification(
      magnificationAmount ?? this.magnificationAmount,
    ),
    position: position ?? this.position,
    iconMode: iconMode ?? this.iconMode,
    appearance: appearance ?? this.appearance,
    iconOpacity: clampIconOpacity(iconOpacity ?? this.iconOpacity),
    tintColor: clearTint ? null : (tintColor ?? this.tintColor),
    revealIndicator: revealIndicator ?? this.revealIndicator,
    launchFeedback: launchFeedback ?? this.launchFeedback,
    indicatorStyle: indicatorStyle ?? this.indicatorStyle,
    hoverPreviews: hoverPreviews ?? this.hoverPreviews,
    previewStyle: previewStyle ?? this.previewStyle,
    dimInactivePinned: dimInactivePinned ?? this.dimInactivePinned,
    previewHover: previewHover ?? this.previewHover,
    showBadges: showBadges ?? this.showBadges,
    showSuggestions: showSuggestions ?? this.showSuggestions,
    scrollAction: scrollAction ?? this.scrollAction,
    scrollReversed: scrollReversed ?? this.scrollReversed,
    scrollWraps: scrollWraps ?? this.scrollWraps,
    launcherSide: launcherSide ?? this.launcherSide,
    extrasSide: extrasSide ?? this.extrasSide,
    showTrash: showTrash ?? this.showTrash,
    folders: folders ?? this.folders,
    files: files ?? this.files,
    dismissedSuggestions: dismissedSuggestions ?? this.dismissedSuggestions,
    recentCount: clampRecentCount(recentCount ?? this.recentCount),
    recentsOrder: recentsOrder ?? this.recentsOrder,
    parkedRecents: parkedRecents ?? this.parkedRecents,
    middleClickAction: middleClickAction ?? this.middleClickAction,
    hideScope: hideScope ?? this.hideScope,
    revealDelayMs: clampDelay(
      revealDelayMs ?? this.revealDelayMs,
      maxRevealDelayMs,
    ),
    hideDelayMs: clampDelay(hideDelayMs ?? this.hideDelayMs, maxHideDelayMs),
    previewDelayMs: clampDelay(
      previewDelayMs ?? this.previewDelayMs,
      maxPreviewDelayMs,
    ),
    showProgress: showProgress ?? this.showProgress,
    showAttention: showAttention ?? this.showAttention,
    showDesktopActions: showDesktopActions ?? this.showDesktopActions,
    showAudioIndicator: showAudioIndicator ?? this.showAudioIndicator,
    lockItems: lockItems ?? this.lockItems,
    currentWorkspaceOnly: currentWorkspaceOnly ?? this.currentWorkspaceOnly,
    previewMiddleClose: previewMiddleClose ?? this.previewMiddleClose,
    avoidReservedEdge: avoidReservedEdge ?? this.avoidReservedEdge,
    monitorMode:
        monitorMode ??
        (allMonitors != null
            ? (allMonitors ? DockMonitorMode.all : DockMonitorMode.primaryOnly)
            : this.monitorMode),
    showMinimizedWindows: showMinimizedWindows ?? this.showMinimizedWindows,
    look: look ?? this.look,
    lookByStyle: lookByStyle ?? this.lookByStyle,
    // Setting one of these values is choosing it over the look's.
    chosen:
        chosen ??
        (iconSize == null &&
                magnification == null &&
                magnificationAmount == null &&
                indicatorStyle == null
            ? this.chosen
            : Set<String>.unmodifiable(<String>{
                ...this.chosen,
                if (iconSize != null) DockMetrics.iconSizeKey,
                if (magnification != null) DockMetrics.magnifyKey,
                if (magnificationAmount != null) DockMetrics.magnifyAmountKey,
                if (indicatorStyle != null) DockMetrics.indicatorKey,
              })),
    explicitZones: clearZones
        ? null
        : (zones ??
              _zonesAfter(
                launcherSide: launcherSide,
                extrasSide: extrasSide,
                showTrash: showTrash,
              )),
    align: align ?? this.align,
    labelDwellMs: clampLabelDwellMs(labelDwellMs ?? this.labelDwellMs),
    maxScale: clampMaxScale(maxScale ?? this.maxScale),
    magnificationRadius: clampMagnificationRadius(
      magnificationRadius ?? this.magnificationRadius,
    ),
    liftRatio: clampLiftRatio(liftRatio ?? this.liftRatio),
    hoverAnimationStyle: hoverAnimationStyle ?? this.hoverAnimationStyle,
    showUnpinnedRunning: showUnpinnedRunning ?? this.showUnpinnedRunning,
    currentMonitorOnly: currentMonitorOnly ?? this.currentMonitorOnly,
    previewMaxColumns: clampPreviewMaxColumns(
      previewMaxColumns ?? this.previewMaxColumns,
    ),
    previewShowCloseButton:
        previewShowCloseButton ?? this.previewShowCloseButton,
    shiftClickAction: shiftClickAction ?? this.shiftClickAction,
    ctrlClickAction: ctrlClickAction ?? this.ctrlClickAction,
    altClickAction: altClickAction ?? this.altClickAction,
    emptyClickAction: emptyClickAction ?? this.emptyClickAction,
    hotkeyAction: hotkeyAction ?? this.hotkeyAction,
    cornerRadiusOverride: clearCornerRadiusOverride
        ? null
        : clampOptionalRadius(cornerRadiusOverride ?? this.cornerRadiusOverride),
    floatingMarginOverride: clearFloatingMarginOverride
        ? null
        : clampOptionalMargin(
            floatingMarginOverride ?? this.floatingMarginOverride,
          ),
    distinctFocusedIndicator:
        distinctFocusedIndicator ?? this.distinctFocusedIndicator,
    customShortcuts: customShortcuts ?? this.customShortcuts,
    appGroups: appGroups ?? this.appGroups,
    previewHoverDelayMs: clampPreviewHoverDelayMs(
      previewHoverDelayMs ?? this.previewHoverDelayMs,
    ),
    previewThumbSize: clampPreviewThumbSize(
      previewThumbSize ?? this.previewThumbSize,
    ),
    indicatorPosition: indicatorPosition ?? this.indicatorPosition,
    indicatorSize: clampIndicatorSize(indicatorSize ?? this.indicatorSize),
    attentionStyle: attentionStyle ?? this.attentionStyle,
    autoHideEdgeDepth: clampAutoHideEdgeDepth(
      autoHideEdgeDepth ?? this.autoHideEdgeDepth,
    ),
    baseInset: clampBaseInset(baseInset ?? this.baseInset),
    touchEdgeSwipeReveal: touchEdgeSwipeReveal ?? this.touchEdgeSwipeReveal,
    touchEdgeSwipeThreshold: clampTouchEdgeSwipeThreshold(
      touchEdgeSwipeThreshold ?? this.touchEdgeSwipeThreshold,
    ),
    touchMagnify: touchMagnify ?? this.touchMagnify,
    touchLongPressMs: clampTouchLongPressMs(
      touchLongPressMs ?? this.touchLongPressMs,
    ),
    touchLongPressAction: touchLongPressAction ?? this.touchLongPressAction,
    touchSwipeInwardAction:
        touchSwipeInwardAction ?? this.touchSwipeInwardAction,
    touchHitSlop: clampTouchHitSlop(touchHitSlop ?? this.touchHitSlop),
    folderShowHiddenFiles:
        folderShowHiddenFiles ?? this.folderShowHiddenFiles,
    folderMaxFanItems: clampFolderMaxFanItems(
      folderMaxFanItems ?? this.folderMaxFanItems,
    ),
    folderGridColumns: clampFolderGridColumns(
      folderGridColumns ?? this.folderGridColumns,
    ),
    emptyDoubleClickAction:
        emptyDoubleClickAction ?? this.emptyDoubleClickAction,
    emptyScrollAction: emptyScrollAction ?? this.emptyScrollAction,
    dividerGestures: dividerGestures != null
        ? dividerGestures()
        : this.dividerGestures,
    plateGestures: plateGestures != null
        ? plateGestures()
        : this.plateGestures,
  );

  /// Stored zones after one of the side settings changed: the part the
  /// setting speaks of moves, everything else keeps its place.
  DockZones? _zonesAfter({
    DockSide? launcherSide,
    DockSide? extrasSide,
    bool? showTrash,
  }) {
    var zones = explicitZones;
    if (zones == null) return null;
    if (launcherSide != null && launcherSide != this.launcherSide) {
      zones = zones.withLauncher(leading: _leads(launcherSide));
    }
    final extras = extrasSide ?? this.extrasSide;
    final trash = showTrash ?? this.showTrash;
    if (extras != this.extrasSide || trash != this.showTrash) {
      zones = zones.withExtras(leading: _leads(extras), trash: trash);
    }
    return zones;
  }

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

  DockSettings withFolder(DockFolder folder) {
    final path = normalizeFolderPath(folder.path);
    if (path.isEmpty) return this;
    final without = folders
        .where((existing) => normalizeFolderPath(existing.path) != path)
        .toList();
    final label = folder.label.trim();
    return copyWith(
      folders: List.unmodifiable([
        ...without,
        DockFolder(
          path: path,
          label: label.isEmpty ? folderLabel(path) : label,
          view: folder.view,
          sort: folder.sort,
          order: folder.order,
          stacked: folder.stacked,
        ),
      ]),
    );
  }

  /// Changes how one folder opens, leaving the others alone.
  DockSettings withFolderStack(
    String path, {
    DockStackMode? view,
    DockStackSortMode? sort,
    List<String>? order,
    bool? stacked,
  }) {
    final key = normalizeFolderPath(path);
    return copyWith(
      folders: List.unmodifiable([
        for (final folder in folders)
          if (normalizeFolderPath(folder.path) != key)
            folder
          else
            DockFolder(
              path: folder.path,
              label: folder.label,
              view: view ?? folder.view,
              sort: sort ?? folder.sort,
              order: order ?? folder.order,
              stacked: stacked ?? folder.stacked,
            ),
      ]),
    );
  }

  /// Adds or replaces a pinned file, keeping the others in place.
  DockSettings withFile(DockFile file) {
    final path = normalizeFolderPath(file.path);
    if (path.isEmpty) return this;
    final without = files.where((existing) => existing.path != path).toList();
    final label = file.label.trim();
    return copyWith(
      files: List.unmodifiable([
        ...without,
        DockFile(path: path, label: label.isEmpty ? folderLabel(path) : label),
      ]),
    );
  }

  DockSettings withoutFile(String path) => copyWith(
    files: List.unmodifiable(files.where((file) => file.path != path)),
  );

  /// Adds or replaces a custom command/URL shortcut, preserving order on edit.
  DockSettings withCustomShortcut(DockCustomShortcut shortcut) {
    final cmd = shortcut.command.trim();
    if (cmd.isEmpty) return this;
    final label = shortcut.label.trim().isEmpty ? cmd : shortcut.label.trim();
    final id = shortcut.id.trim().isEmpty
        ? 'shortcut_${cmd.hashCode.toUnsigned(32)}'
        : shortcut.id.trim();
    final cleaned = shortcut.copyWith(id: id, label: label, command: cmd);
    final idx = customShortcuts.indexWhere((s) => s.id == id);
    final next = <DockCustomShortcut>[...customShortcuts];
    if (idx >= 0) {
      next[idx] = cleaned;
    } else {
      next.add(cleaned);
    }
    return copyWith(customShortcuts: List.unmodifiable(next));
  }

  DockSettings withoutCustomShortcut(String id) => copyWith(
    customShortcuts: List.unmodifiable(
      customShortcuts.where((shortcut) => shortcut.id != id),
    ),
  );

  DockSettings withUpsertedAppGroup(DockAppGroup group) {
    final name = group.name.trim();
    if (name.isEmpty) return this;
    final id = group.id.trim().isEmpty
        ? 'group_${name.hashCode.toUnsigned(32)}'
        : group.id.trim();
    final cleaned = group.copyWith(
      id: id,
      name: name,
      appIds: List<String>.unmodifiable(group.appIds.toSet()),
    );
    final idx = appGroups.indexWhere((g) => g.id == id);
    final next = <DockAppGroup>[...appGroups];
    if (idx >= 0) {
      next[idx] = cleaned;
    } else {
      next.add(cleaned);
    }
    return copyWith(appGroups: List.unmodifiable(next));
  }

  DockSettings withoutAppGroup(String id) => copyWith(
    appGroups: List.unmodifiable(appGroups.where((g) => g.id != id)),
  );

  DockSettings withoutAppInGroup(String groupId, String appId) {
    final idx = appGroups.indexWhere((g) => g.id == groupId);
    if (idx < 0) return this;
    final current = appGroups[idx];
    final nextApps = current.appIds
        .where((id) => id != appId)
        .toList(growable: false);
    final next = <DockAppGroup>[...appGroups];
    next[idx] = current.copyWith(appIds: List<String>.unmodifiable(nextApps));
    return copyWith(appGroups: List.unmodifiable(next));
  }

  DockSettings withoutFolder(String path) {
    final key = normalizeFolderPath(path);
    return copyWith(
      folders: List.unmodifiable(
        folders.where((folder) => normalizeFolderPath(folder.path) != key),
      ),
    );
  }

  factory DockSettings.fromJson(Map<String, dynamic> json) {
    final stored = json['pinnedApplications'];
    final seen = <String>{};
    final pins = <DockPin>[];
    if (stored is List) {
      for (final entry in stored) {
        if (entry is! Map) continue;
        final id = entry['id'];
        final appId = entry['appId'];
        final name = entry['name'];
        if (id is! String ||
            id.isEmpty ||
            appId is! String ||
            appId.isEmpty ||
            name is! String ||
            !seen.add(normalizeAppId(appId))) {
          continue;
        }
        pins.add(DockPin(id: id, appId: appId, name: name));
      }
    }
    final storedFiles = json['files'];
    final files = <DockFile>[];
    final seenFiles = <String>{};
    if (storedFiles is List) {
      for (final entry in storedFiles) {
        final file = DockFile.fromJson(entry);
        if (file == null) continue;
        if (!seenFiles.add(file.path)) continue;
        files.add(file);
      }
    }
    final storedFolders = json['folders'];
    final folders = <DockFolder>[];
    final seenFolders = <String>{};
    if (storedFolders is List) {
      for (final entry in storedFolders) {
        final folder = DockFolder.fromJson(entry);
        if (folder == null) continue;
        if (!seenFolders.add(normalizeFolderPath(folder.path))) continue;
        folders.add(folder);
      }
    }
    final storedShortcuts = json['customShortcuts'];
    final customShortcuts = <DockCustomShortcut>[];
    final seenShortcuts = <String>{};
    if (storedShortcuts is List) {
      for (final entry in storedShortcuts) {
        final shortcut = DockCustomShortcut.fromJson(entry);
        if (shortcut == null) continue;
        if (!seenShortcuts.add(shortcut.id)) continue;
        customShortcuts.add(shortcut);
      }
    }
    final storedGroups = json['appGroups'];
    final appGroups = <DockAppGroup>[];
    final seenGroups = <String>{};
    if (storedGroups is List) {
      for (final entry in storedGroups) {
        final group = DockAppGroup.fromJson(entry);
        if (group == null) continue;
        if (!seenGroups.add(group.id)) continue;
        appGroups.add(group);
      }
    }
    final storedDismissed = json['dismissedSuggestions'];
    final dismissed = <String>[];
    if (storedDismissed is List) {
      for (final entry in storedDismissed) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final key = appIdentity(entry);
        if (dismissed.contains(key)) continue;
        dismissed.add(key);
      }
    }
    final order = _identityList(json['recentsOrder']);
    final parked = [
      for (final id in _identityList(json['parkedRecents']))
        if (!order.contains(id)) id,
    ];
    final iconSize = json['iconSize'];
    final amount = json['magnificationAmount'];
    final storedChosen = json['chosen'];
    // A file from before the looks had metrics of their own names no
    // choices: a value that is not what every dock started with is taken
    // for the user's, and the rest follow the look.
    final chosen = storedChosen is List
        ? <String>{
            for (final entry in storedChosen)
              if (entry is String) entry,
          }
        : <String>{
            if (iconSize is num &&
                clampIconSize(iconSize.toDouble()) != defaultIconSize)
              DockMetrics.iconSizeKey,
            if (json['magnification'] == false) DockMetrics.magnifyKey,
            if (amount is num && clampMagnification(amount.toDouble()) != 0.6)
              DockMetrics.magnifyAmountKey,
            if (DockIndicatorStyle.parse(
                  json['indicatorStyle'] ??
                      (json['showIndicators'] == false ? 'none' : null),
                ) !=
                DockIndicatorStyle.dot)
              DockMetrics.indicatorKey,
          };
    return DockSettings(
      // An explicit empty list means the user removed every pin.
      pinned: stored is List ? List.unmodifiable(pins) : defaultPins,
      visibility: DockVisibilityMode.parse(json['visibility']),
      clickAction: DockClickAction.parse(json['clickAction']),
      iconSize: clampIconSize(
        iconSize is num ? iconSize.toDouble() : defaultIconSize,
      ),
      magnification: json['magnification'] is bool
          ? json['magnification'] as bool
          : true,
      magnificationAmount: clampMagnification(
        json['magnificationAmount'] is num
            ? (json['magnificationAmount'] as num).toDouble()
            : 0.6,
      ),
      position: DockPosition.parse(json['position']),
      iconMode: DockIconMode.parse(json['iconMode']),
      appearance: DockAppearance.parse(json['appearance']),
      iconOpacity: clampIconOpacity(
        json['iconOpacity'] is num
            ? (json['iconOpacity'] as num).toDouble()
            : 1.0,
      ),
      tintColor: normalizeTintColor(json['tintColor']),
      revealIndicator: json['revealIndicator'] is bool
          ? json['revealIndicator'] as bool
          : true,
      launchFeedback: DockLaunchFeedback.parse(
        json['launchFeedback'] ??
            (json['bounceOnLaunch'] is bool
                ? (json['bounceOnLaunch'] as bool ? 'hop' : 'none')
                : null),
      ),
      indicatorStyle: DockIndicatorStyle.parse(
        json['indicatorStyle'] ??
            (json['showIndicators'] is bool
                ? (json['showIndicators'] as bool ? 'dot' : 'none')
                : null),
      ),
      hoverPreviews: json['hoverPreviews'] is bool
          ? json['hoverPreviews'] as bool
          : true,
      previewStyle: DockPreviewStyle.parse(json['previewStyle']),
      dimInactivePinned: json['dimInactivePinned'] is bool
          ? json['dimInactivePinned'] as bool
          : false,
      previewHover: DockPreviewHover.parse(
        json['previewHover'],
        legacy: json['hoverFocusPreview'],
      ),
      showBadges: json['showBadges'] is bool
          ? json['showBadges'] as bool
          : true,
      showSuggestions: json['showSuggestions'] is bool
          ? json['showSuggestions'] as bool
          : true,
      scrollAction: DockScrollAction.parse(json['scrollAction']),
      scrollReversed: json['scrollReversed'] is bool
          ? json['scrollReversed'] as bool
          : false,
      scrollWraps: json['scrollWraps'] is bool
          ? json['scrollWraps'] as bool
          : false,
      launcherSide: DockSide.parse(
        json['launcherSide'],
        fallback: DockSide.left,
      ),
      extrasSide: DockSide.parse(json['extrasSide']),
      showTrash: json['showTrash'] is bool ? json['showTrash'] as bool : true,
      folders: List.unmodifiable(folders),
      files: List.unmodifiable(files),
      dismissedSuggestions: List.unmodifiable(dismissed),
      recentCount: clampRecentCount(
        json['recentCount'] is num
            ? (json['recentCount'] as num).toInt()
            : defaultRecentCount,
      ),
      recentsOrder: List.unmodifiable(order),
      parkedRecents: List.unmodifiable(parked),
      middleClickAction: DockMiddleClickAction.parse(json['middleClickAction']),
      hideScope: DockHideScope.parse(json['hideScope']),
      revealDelayMs: clampDelay(
        json['revealDelayMs'] is num
            ? (json['revealDelayMs'] as num).toInt()
            : defaultRevealDelayMs,
        maxRevealDelayMs,
      ),
      hideDelayMs: clampDelay(
        json['hideDelayMs'] is num
            ? (json['hideDelayMs'] as num).toInt()
            : defaultHideDelayMs,
        maxHideDelayMs,
      ),
      previewDelayMs: clampDelay(
        json['previewDelayMs'] is num
            ? (json['previewDelayMs'] as num).toInt()
            : defaultPreviewDelayMs,
        maxPreviewDelayMs,
      ),
      showProgress: json['showProgress'] is bool
          ? json['showProgress'] as bool
          : true,
      showAttention: json['showAttention'] is bool
          ? json['showAttention'] as bool
          : true,
      showDesktopActions: json['showDesktopActions'] is bool
          ? json['showDesktopActions'] as bool
          : true,
      showAudioIndicator: json['showAudioIndicator'] is bool
          ? json['showAudioIndicator'] as bool
          : false,
      lockItems: json['lockItems'] is bool ? json['lockItems'] as bool : false,
      currentWorkspaceOnly: json['currentWorkspaceOnly'] is bool
          ? json['currentWorkspaceOnly'] as bool
          : false,
      previewMiddleClose: json['previewMiddleClose'] is bool
          ? json['previewMiddleClose'] as bool
          : false,
      avoidReservedEdge: json['avoidReservedEdge'] is bool
          ? json['avoidReservedEdge'] as bool
          : true,
      monitorMode: DockMonitorMode.parse(
        json['monitorMode'],
        fallback: json['allMonitors'] == false
            ? DockMonitorMode.primaryOnly
            : DockMonitorMode.all,
      ),
      showMinimizedWindows: json['showMinimizedWindows'] is bool
          ? json['showMinimizedWindows'] as bool
          : true,
      look: DockLook.cleaned(json['look']),
      lookByStyle: _cleanedLookByStyle(json['lookByStyle']),
      chosen: Set<String>.unmodifiable(chosen),
      explicitZones: json['leading'] is List || json['trailing'] is List
          ? DockZones.stored(
              json['leading'],
              json['trailing'],
              fallback: const DockZones(),
            )
          : null,
      align: DockAlign.parse(json['align']),
      labelDwellMs: clampLabelDwellMs(
        json['labelDwellMs'] is num
            ? (json['labelDwellMs'] as num).toInt()
            : defaultLabelDwellMs,
      ),
      maxScale: clampMaxScale(
        json['maxScale'] is num
            ? (json['maxScale'] as num).toDouble()
            : defaultMaxScale,
      ),
      magnificationRadius: clampMagnificationRadius(
        json['magnificationRadius'] is num
            ? (json['magnificationRadius'] as num).toDouble()
            : (json['look'] is Map &&
                      (json['look'] as Map)[DockLook.magnifyRangeKey] is num
                  ? ((json['look'] as Map)[DockLook.magnifyRangeKey] as num)
                        .toDouble()
                  : defaultMagnificationRadius),
      ),
      liftRatio: clampLiftRatio(
        json['liftRatio'] is num
            ? (json['liftRatio'] as num).toDouble()
            : defaultLiftRatio,
      ),
      hoverAnimationStyle: DockHoverAnimationStyle.parse(
        json['hoverAnimationStyle'],
      ),
      showUnpinnedRunning: json['showUnpinnedRunning'] is bool
          ? json['showUnpinnedRunning'] as bool
          : true,
      currentMonitorOnly: json['currentMonitorOnly'] is bool
          ? json['currentMonitorOnly'] as bool
          : false,
      previewMaxColumns: clampPreviewMaxColumns(
        json['previewMaxColumns'] is num
            ? (json['previewMaxColumns'] as num).toInt()
            : defaultPreviewMaxColumns,
      ),
      previewShowCloseButton: json['previewShowCloseButton'] is bool
          ? json['previewShowCloseButton'] as bool
          : true,
      shiftClickAction: DockModifierClickAction.parse(
        json['shiftClickAction'],
        fallback: DockModifierClickAction.newWindow,
      ),
      ctrlClickAction: DockModifierClickAction.parse(
        json['ctrlClickAction'],
        fallback: DockModifierClickAction.none,
      ),
      altClickAction: DockModifierClickAction.parse(
        json['altClickAction'],
        fallback: DockModifierClickAction.none,
      ),
      emptyClickAction: DockEmptyClickAction.parse(json['emptyClickAction']),
      hotkeyAction: DockHotkeyAction.parse(json['hotkeyAction']),
      cornerRadiusOverride: clampOptionalRadius(
        json['cornerRadiusOverride'] is num
            ? (json['cornerRadiusOverride'] as num).toDouble()
            : null,
      ),
      floatingMarginOverride: clampOptionalMargin(
        json['floatingMarginOverride'] is num
            ? (json['floatingMarginOverride'] as num).toDouble()
            : (json['edgeDistance'] is num
                  ? (json['edgeDistance'] as num).toDouble()
                  : null),
      ),
      distinctFocusedIndicator: json['distinctFocusedIndicator'] is bool
          ? json['distinctFocusedIndicator'] as bool
          : true,
      customShortcuts: List.unmodifiable(customShortcuts),
      appGroups: List.unmodifiable(appGroups),
      previewHoverDelayMs: clampPreviewHoverDelayMs(
        json['previewHoverDelayMs'] is num
            ? (json['previewHoverDelayMs'] as num).toInt()
            : defaultPreviewHoverDelayMs,
      ),
      previewThumbSize: clampPreviewThumbSize(
        json['previewThumbSize'] is num
            ? (json['previewThumbSize'] as num).toDouble()
            : defaultPreviewThumbSize,
      ),
      indicatorPosition: DockIndicatorPosition.parse(
        json['indicatorPosition'],
      ),
      indicatorSize: clampIndicatorSize(
        json['indicatorSize'] is num
            ? (json['indicatorSize'] as num).toDouble()
            : defaultIndicatorSize,
      ),
      attentionStyle: DockAttentionStyle.parse(json['attentionStyle']),
      autoHideEdgeDepth: clampAutoHideEdgeDepth(
        json['autoHideEdgeDepth'] is num
            ? (json['autoHideEdgeDepth'] as num).toDouble()
            : defaultAutoHideEdgeDepth,
      ),
      baseInset: clampBaseInset(
        json['baseInset'] is num
            ? (json['baseInset'] as num).toDouble()
            : defaultBaseInset,
      ),
      touchEdgeSwipeReveal: json['touchEdgeSwipeReveal'] is bool
          ? json['touchEdgeSwipeReveal'] as bool
          : true,
      touchEdgeSwipeThreshold: clampTouchEdgeSwipeThreshold(
        json['touchEdgeSwipeThreshold'] is num
            ? (json['touchEdgeSwipeThreshold'] as num).toDouble()
            : defaultTouchEdgeSwipeThreshold,
      ),
      touchMagnify: json['touchMagnify'] is bool
          ? json['touchMagnify'] as bool
          : true,
      touchLongPressMs: clampTouchLongPressMs(
        json['touchLongPressMs'] is num
            ? (json['touchLongPressMs'] as num).toInt()
            : defaultTouchLongPressMs,
      ),
      touchLongPressAction: DockTouchLongPressAction.parse(
        json['touchLongPressAction'],
      ),
      touchSwipeInwardAction: DockTouchSwipeAction.parse(
        json['touchSwipeInwardAction'],
      ),
      touchHitSlop: clampTouchHitSlop(
        json['touchHitSlop'] is num
            ? (json['touchHitSlop'] as num).toDouble()
            : defaultTouchHitSlop,
      ),
      folderShowHiddenFiles: json['folderShowHiddenFiles'] is bool
          ? json['folderShowHiddenFiles'] as bool
          : false,
      folderMaxFanItems: clampFolderMaxFanItems(
        json['folderMaxFanItems'] is num
            ? (json['folderMaxFanItems'] as num).toInt()
            : defaultFolderMaxFanItems,
      ),
      folderGridColumns: clampFolderGridColumns(
        json['folderGridColumns'] is num
            ? (json['folderGridColumns'] as num).toInt()
            : defaultFolderGridColumns,
      ),
      emptyDoubleClickAction: DockEmptyClickAction.parse(
        json['emptyDoubleClickAction'],
      ),
      emptyScrollAction: DockEmptyScrollAction.parse(
        json['emptyScrollAction'],
      ),
      dividerGestures: json['dividerGestures'] is Map
          ? KitPartGestures.fromJson(json['dividerGestures'])
          : null,
      plateGestures: json['plateGestures'] is Map
          ? KitPartGestures.fromJson(json['plateGestures'])
          : null,
    );
  }
}

/// Atomic, plugin-owned preferences. Unknown keys survive an update and a
/// malformed file is surfaced instead of being silently replaced.
class DockPreferencesStore {
  DockPreferencesStore(this.file) : _io = KitJsonFileStore(file);

  final File file;
  final KitJsonFileStore _io;

  static File defaultFile() {
    final resolved = KitJsonFileStore.pluginFile('denial_dock.json');
    if (resolved == null) {
      throw const FileSystemException('No configuration directory');
    }
    return resolved;
  }

  Future<DockSettings> read() async =>
      DockSettings.fromJson(await _io.readAsync(strict: true));

  Future<void> write(DockSettings settings) async {
    final json = await _io.readAsync(strict: true);
    json['pinnedApplications'] = settings.pinned
        .map((pin) => pin.toJson())
        .toList();
    json['visibility'] = settings.visibility.key;
    json['clickAction'] = settings.clickAction.key;
    json['iconSize'] = settings.iconSize;
    json['magnification'] = settings.magnification;
    json['magnificationAmount'] = settings.magnificationAmount;
    json['position'] = settings.position.key;
    json['iconMode'] = settings.iconMode.key;
    json['appearance'] = settings.appearance.key;
    json['iconOpacity'] = settings.iconOpacity;
    if (settings.tintColor case final tint?) {
      json['tintColor'] = tint;
    } else {
      json.remove('tintColor');
    }
    json['revealIndicator'] = settings.revealIndicator;
    json['launchFeedback'] = settings.launchFeedback.key;
    json['indicatorStyle'] = settings.indicatorStyle.key;
    json['hoverPreviews'] = settings.hoverPreviews;
    json['previewStyle'] = settings.previewStyle.key;
    json['dimInactivePinned'] = settings.dimInactivePinned;
    json['previewHover'] = settings.previewHover.key;
    json.remove('hoverFocusPreview');
    json.remove('bounceOnLaunch');
    json.remove('showIndicators');
    json['showBadges'] = settings.showBadges;
    json['showSuggestions'] = settings.showSuggestions;
    json['scrollAction'] = settings.scrollAction.key;
    json['scrollReversed'] = settings.scrollReversed;
    json['scrollWraps'] = settings.scrollWraps;
    json['launcherSide'] = settings.launcherSide.key;
    json['extrasSide'] = settings.extrasSide.key;
    json['showTrash'] = settings.showTrash;
    json['folders'] = settings.folders
        .map((folder) => folder.toJson())
        .toList();
    json['files'] = settings.files.map((file) => file.toJson()).toList();
    if (settings.dismissedSuggestions.isEmpty) {
      json.remove('dismissedSuggestions');
    } else {
      json['dismissedSuggestions'] = settings.dismissedSuggestions;
    }
    json['recentCount'] = settings.recentCount;
    if (settings.recentsOrder.isEmpty) {
      json.remove('recentsOrder');
    } else {
      json['recentsOrder'] = settings.recentsOrder;
    }
    if (settings.parkedRecents.isEmpty) {
      json.remove('parkedRecents');
    } else {
      json['parkedRecents'] = settings.parkedRecents;
    }
    json['middleClickAction'] = settings.middleClickAction.key;
    json['hideScope'] = settings.hideScope.key;
    json['revealDelayMs'] = settings.revealDelayMs;
    json['hideDelayMs'] = settings.hideDelayMs;
    json['previewDelayMs'] = settings.previewDelayMs;
    json['showProgress'] = settings.showProgress;
    json['showAttention'] = settings.showAttention;
    json['showDesktopActions'] = settings.showDesktopActions;
    json['showAudioIndicator'] = settings.showAudioIndicator;
    json['lockItems'] = settings.lockItems;
    json['currentWorkspaceOnly'] = settings.currentWorkspaceOnly;
    json['previewMiddleClose'] = settings.previewMiddleClose;
    json['avoidReservedEdge'] = settings.avoidReservedEdge;
    json['monitorMode'] = settings.monitorMode.key;
    json['allMonitors'] = settings.allMonitors;
    json['showMinimizedWindows'] = settings.showMinimizedWindows;
    if (settings.look.isEmpty) {
      json.remove('look');
    } else {
      json['look'] = settings.look;
    }
    if (settings.lookByStyle.isEmpty) {
      json.remove('lookByStyle');
    } else {
      json['lookByStyle'] = settings.lookByStyle;
    }
    json['chosen'] = settings.chosen.toList()..sort();
    // A dock that never had its zones set keeps a file without them, and so
    // keeps following the side settings.
    final zones = settings.explicitZones;
    if (zones == null) {
      json.remove('leading');
      json.remove('trailing');
    } else {
      json['leading'] = zones.leading;
      json['trailing'] = zones.trailing;
    }
    if (settings.align == DockAlign.packed) {
      json.remove('align');
    } else {
      json['align'] = settings.align.key;
    }
    json['labelDwellMs'] = settings.labelDwellMs;
    json['maxScale'] = settings.maxScale;
    json['magnificationRadius'] = settings.magnificationRadius;
    json['liftRatio'] = settings.liftRatio;
    json['hoverAnimationStyle'] = settings.hoverAnimationStyle.key;
    json['showUnpinnedRunning'] = settings.showUnpinnedRunning;
    json['currentMonitorOnly'] = settings.currentMonitorOnly;
    json['previewMaxColumns'] = settings.previewMaxColumns;
    json['previewShowCloseButton'] = settings.previewShowCloseButton;
    json['shiftClickAction'] = settings.shiftClickAction.key;
    json['ctrlClickAction'] = settings.ctrlClickAction.key;
    json['altClickAction'] = settings.altClickAction.key;
    json['emptyClickAction'] = settings.emptyClickAction.key;
    json['hotkeyAction'] = settings.hotkeyAction.key;
    if (settings.cornerRadiusOverride case final radius?) {
      json['cornerRadiusOverride'] = radius;
    } else {
      json.remove('cornerRadiusOverride');
    }
    if (settings.floatingMarginOverride case final margin?) {
      json['floatingMarginOverride'] = margin;
    } else {
      json.remove('floatingMarginOverride');
    }
    json['distinctFocusedIndicator'] = settings.distinctFocusedIndicator;
    if (settings.customShortcuts.isEmpty) {
      json.remove('customShortcuts');
    } else {
      json['customShortcuts'] = settings.customShortcuts
          .map((shortcut) => shortcut.toJson())
          .toList();
    }
    if (settings.appGroups.isEmpty) {
      json.remove('appGroups');
    } else {
      json['appGroups'] = settings.appGroups
          .map((group) => group.toJson())
          .toList();
    }
    json['previewHoverDelayMs'] = settings.previewHoverDelayMs;
    json['previewThumbSize'] = settings.previewThumbSize;
    json['indicatorPosition'] = settings.indicatorPosition.key;
    json['indicatorSize'] = settings.indicatorSize;
    json['attentionStyle'] = settings.attentionStyle.key;
    json['autoHideEdgeDepth'] = settings.autoHideEdgeDepth;
    json['baseInset'] = settings.baseInset;
    json['touchEdgeSwipeReveal'] = settings.touchEdgeSwipeReveal;
    json['touchEdgeSwipeThreshold'] = settings.touchEdgeSwipeThreshold;
    json['touchMagnify'] = settings.touchMagnify;
    json['touchLongPressMs'] = settings.touchLongPressMs;
    json['touchLongPressAction'] = settings.touchLongPressAction.key;
    json['touchSwipeInwardAction'] = settings.touchSwipeInwardAction.key;
    json['touchHitSlop'] = settings.touchHitSlop;
    json['folderShowHiddenFiles'] = settings.folderShowHiddenFiles;
    json['folderMaxFanItems'] = settings.folderMaxFanItems;
    json['folderGridColumns'] = settings.folderGridColumns;
    json['emptyDoubleClickAction'] = settings.emptyDoubleClickAction.key;
    json['emptyScrollAction'] = settings.emptyScrollAction.key;
    if (settings.dividerGestures case final dg?) {
      json['dividerGestures'] = dg.toJson();
    } else {
      json.remove('dividerGestures');
    }
    if (settings.plateGestures case final pg?) {
      json['plateGestures'] = pg.toJson();
    } else {
      json.remove('plateGestures');
    }
    await _io.writeAsync(json);
  }
}
