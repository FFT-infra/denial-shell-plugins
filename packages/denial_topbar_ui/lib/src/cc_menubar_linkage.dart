/// Pure-Dart mapping and drag-linkage helpers connecting Control Centre tiles
/// to top Menu Bar status items (zero Flutter imports so pure-Dart unit tests
/// run directly under `dart test`).
library;

import 'bar_settings.dart';

/// How a Control Centre tile links to the top Menu Bar status cluster.
enum CcMenuBarLinkKind {
  /// Shown or hidden with a single Add / Remove toggle.
  binary,

  /// Contextual 3-way visibility (`Always Show`, `Show When Active`, `Don't Show`).
  threeWay,
}

/// Static descriptor linking a Control Centre [tileId] to its canonical Menu
/// Bar status slot [barStatusId].
class CcMenuBarLinkSpec {
  const CcMenuBarLinkSpec({
    required this.tileId,
    required this.barStatusId,
    required this.kind,
  });

  final String tileId;
  final String barStatusId;
  final CcMenuBarLinkKind kind;
}

const Map<String, CcMenuBarLinkSpec> _ccMenuBarLinks =
    <String, CcMenuBarLinkSpec>{
      'wifi': CcMenuBarLinkSpec(
        tileId: 'wifi',
        barStatusId: 'wifi',
        kind: CcMenuBarLinkKind.binary,
      ),
      'bluetooth': CcMenuBarLinkSpec(
        tileId: 'bluetooth',
        barStatusId: 'bluetooth',
        kind: CcMenuBarLinkKind.binary,
      ),
      'battery': CcMenuBarLinkSpec(
        tileId: 'battery',
        barStatusId: 'battery',
        kind: CcMenuBarLinkKind.binary,
      ),
      'search': CcMenuBarLinkSpec(
        tileId: 'search',
        barStatusId: 'search',
        kind: CcMenuBarLinkKind.binary,
      ),
      'clipboard': CcMenuBarLinkSpec(
        tileId: 'clipboard',
        barStatusId: 'clipboard',
        kind: CcMenuBarLinkKind.binary,
      ),
      'notifications': CcMenuBarLinkSpec(
        tileId: 'notifications',
        barStatusId: 'notifications',
        kind: CcMenuBarLinkKind.binary,
      ),
      'sound': CcMenuBarLinkSpec(
        tileId: 'sound',
        barStatusId: 'volume',
        kind: CcMenuBarLinkKind.threeWay,
      ),
      'media': CcMenuBarLinkSpec(
        tileId: 'media',
        barStatusId: 'media',
        kind: CcMenuBarLinkKind.threeWay,
      ),
      'keyboard': CcMenuBarLinkSpec(
        tileId: 'keyboard',
        barStatusId: 'keyboard',
        kind: CcMenuBarLinkKind.threeWay,
      ),
      'focus': CcMenuBarLinkSpec(
        tileId: 'focus',
        barStatusId: 'focus',
        kind: CcMenuBarLinkKind.threeWay,
      ),
      'display': CcMenuBarLinkSpec(
        tileId: 'display',
        barStatusId: 'display',
        kind: CcMenuBarLinkKind.threeWay,
      ),
    };

/// Returns the Menu Bar linkage descriptor for Control Centre [tileId], or
/// `null` when that tile has no Menu Bar counterpart.
CcMenuBarLinkSpec? ccMenuBarLinkFor(String tileId) => _ccMenuBarLinks[tileId];

/// Returns true when Control Centre [tileId] can be dragged onto the Menu Bar.
bool isCcTileMenuBarLinkable(String tileId) => _ccMenuBarLinks.containsKey(tileId);

/// Current binary Menu Bar visibility for [tileId] (also returns true for
/// 3-way items whose visibility is not `never`).
bool isCcTileShownInMenuBar(BarSettings settings, String tileId) =>
    switch (tileId) {
      'wifi' => settings.showWifi,
      'bluetooth' => settings.showBluetooth,
      'battery' => settings.showBattery,
      'search' => settings.showSearch,
      'clipboard' => settings.showClipboard,
      'notifications' => settings.showNotifications,
      'sound' => settings.volumeVisibility != BarStatusVisibility.never,
      'media' => settings.mediaVisibility != BarStatusVisibility.never,
      'keyboard' => settings.keyboardVisibility != BarStatusVisibility.never,
      'focus' => settings.focusVisibility != BarStatusVisibility.never,
      'display' => settings.displayVisibility != BarStatusVisibility.never,
      _ => false,
    };

/// Current 3-way Menu Bar visibility for a contextual Control Centre [tileId],
/// or `null` when [tileId] is not a 3-way linked tile.
BarStatusVisibility? ccTileMenuBarVisibility(
  BarSettings settings,
  String tileId,
) => switch (tileId) {
  'sound' => settings.volumeVisibility,
  'media' => settings.mediaVisibility,
  'keyboard' => settings.keyboardVisibility,
  'focus' => settings.focusVisibility,
  'display' => settings.displayVisibility,
  _ => null,
};

/// Toggles a binary-linked Control Centre [tileId] in the Menu Bar.
BarSettings applyCcTileMenuBarToggle(
  BarSettings settings,
  String tileId, {
  required bool visible,
}) {
  final spec = _ccMenuBarLinks[tileId];
  if (spec == null) return settings;
  return settings.withStatusItemVisible(spec.barStatusId, visible);
}

/// Applies a 3-way [mode] to a contextual Control Centre [tileId] in the Menu
/// Bar.
BarSettings applyCcTileMenuBarVisibility(
  BarSettings settings,
  String tileId,
  BarStatusVisibility mode,
) => switch (tileId) {
  'sound' => settings.withVolumeVisibility(mode),
  'media' => settings.withMediaVisibility(mode),
  'keyboard' => settings.withKeyboardVisibility(mode),
  'focus' => settings.withFocusVisibility(mode),
  'display' => settings.withDisplayVisibility(mode),
  _ => settings,
};

/// Canonical detail subpage ID for Control Centre [tileId], used to offer
/// `Open Details` in the right-click menu when a tile is shrunk to `1x1`.
String? ccTileSubpageId(String tileId) => switch (tileId) {
  'wifi' => 'wifi',
  'bluetooth' => 'bluetooth',
  'sound' => 'sound',
  'display' => 'display',
  'battery' => 'battery',
  'focus' => 'focus',
  'timer' => 'timer',
  'caffeine' => 'caffeine',
  'media' => 'media',
  'clipboard' => 'clipboard',
  'powermode' => 'powermode',
  'input' => 'input',
  'shortcuts' => 'shortcuts',
  'vitals' => 'vitals',
  _ => null,
};

/// Drag payload prefix for Control Centre -> Menu Bar pinning.
const String ccTileDragPayloadPrefix = 'cc:';

/// Formats a Control Centre tile ID into a drag payload accepted by the Menu
/// Bar status cluster.
String formatCcDragPayload(String tileId) => '$ccTileDragPayloadPrefix$tileId';

/// Parses a `'cc:<id>'` drag payload and returns `<id>` only when it maps to a
/// linkable Control Centre tile; otherwise returns `null`.
String? parseCcDragPayload(String payload) {
  if (!payload.startsWith(ccTileDragPayloadPrefix)) return null;
  final id = payload.substring(ccTileDragPayloadPrefix.length).trim();
  return isCcTileMenuBarLinkable(id) ? id : null;
}

/// Computes the 0..N insertion slot index along the Menu Bar's primary axis
/// for a pointer coordinate [pointerAlong] given each visible status item's
/// `[start, end]` span along that axis.
int computeMenuBarInsertIndex({
  required double pointerAlong,
  required List<({double start, double end})> slotSpans,
}) {
  for (var i = 0; i < slotSpans.length; i++) {
    final mid = (slotSpans[i].start + slotSpans[i].end) * 0.5;
    if (pointerAlong < mid) return i;
  }
  return slotSpans.length;
}

/// Enables Control Centre [tileId] in the Menu Bar (setting binary items to
/// visible and 3-way items to [BarStatusVisibility.always]) and inserts its
/// canonical status ID into `statusOrder` at the slot corresponding to
/// [insertIndex] within [visibleStatusIds].
BarSettings applyCcTileDropToMenuBar(
  BarSettings settings,
  String tileId, {
  int? insertIndex,
  List<String> visibleStatusIds = const <String>[],
}) {
  final spec = _ccMenuBarLinks[tileId];
  if (spec == null) return settings;

  final updated = spec.kind == CcMenuBarLinkKind.threeWay
      ? applyCcTileMenuBarVisibility(settings, tileId, BarStatusVisibility.always)
      : applyCcTileMenuBarToggle(settings, tileId, visible: true);

  final statusId = spec.barStatusId;
  if (statusId == 'media') return updated;

  final order = <String>[
    for (final id in updated.statusOrder)
      if (id != statusId) id,
  ];
  if (insertIndex == null || visibleStatusIds.isEmpty) {
    final ccIdx = order.indexOf('controlcenter');
    if (ccIdx >= 0) {
      order.insert(ccIdx, statusId);
    } else {
      order.add(statusId);
    }
    return updated.copyWith(statusOrder: order);
  }

  final clamped = insertIndex.clamp(0, visibleStatusIds.length);
  if (clamped < visibleStatusIds.length) {
    final targetId = visibleStatusIds[clamped];
    final targetIdx = order.indexOf(targetId);
    if (targetIdx >= 0) {
      order.insert(targetIdx, statusId);
      return updated.copyWith(statusOrder: order);
    }
  } else if (visibleStatusIds.isNotEmpty) {
    final lastId = visibleStatusIds.last;
    final lastIdx = order.indexOf(lastId);
    if (lastIdx >= 0) {
      order.insert(lastIdx + 1, statusId);
      return updated.copyWith(statusOrder: order);
    }
  }
  order.add(statusId);
  return updated.copyWith(statusOrder: order);
}

/// Default distance (logical px) off the Menu Bar edge required to remove a
/// status icon via `Cmd`-drag-off-bar.
const double menuBarDragOffThresholdPx = 36.0;

/// Returns true when dragging a Menu Bar status icon perpendicular to the bar
/// exceeds [threshold] (`> 36px` by default) in the away-from-bar direction.
bool isMenuBarDragOffThresholdExceeded({
  required double startCross,
  required double currentCross,
  bool awayIsNegative = false,
  double threshold = menuBarDragOffThresholdPx,
}) {
  final delta = awayIsNegative
      ? (startCross - currentCross)
      : (currentCross - startCross);
  return delta > threshold;
}
