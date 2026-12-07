import 'package:denial_topbar_ui/src/bar_settings.dart';
import 'package:denial_topbar_ui/src/cc_menubar_linkage.dart';
import 'package:denial_topbar_ui/src/panel_context_menu_math.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('FAIL: $message');
}

void main() {
  // 1. BarSettings focusVisibility & displayVisibility defaults, round-trip, and ops.
  const defaults = BarSettings.defaults;
  _expect(
    defaults.focusVisibility == BarStatusVisibility.whenActive,
    'focusVisibility must default to whenActive',
  );
  _expect(
    defaults.displayVisibility == BarStatusVisibility.never,
    'displayVisibility must default to never',
  );
  _expect(defaults.showFocus, 'showFocus true when whenActive');
  _expect(!defaults.showDisplay, 'showDisplay false when never');

  final updated = defaults
      .withFocusVisibility(BarStatusVisibility.always)
      .withDisplayVisibility(BarStatusVisibility.whenActive);
  _expect(
    updated.focusVisibility == BarStatusVisibility.always,
    'withFocusVisibility sets always',
  );
  _expect(
    updated.displayVisibility == BarStatusVisibility.whenActive,
    'withDisplayVisibility sets whenActive',
  );

  final json = <String, dynamic>{};
  updated.writeJson(json);
  final roundTripped = BarSettings.fromJson(json);
  _expect(
    roundTripped.focusVisibility == BarStatusVisibility.always,
    'focusVisibility round-trips always',
  );
  _expect(
    roundTripped.displayVisibility == BarStatusVisibility.whenActive,
    'displayVisibility round-trips whenActive',
  );

  final freshFromEmpty = BarSettings.fromJson(<String, dynamic>{});
  _expect(
    freshFromEmpty.focusVisibility == BarStatusVisibility.whenActive &&
        freshFromEmpty.displayVisibility == BarStatusVisibility.never,
    'missing JSON keys default to focus=whenActive, display=never',
  );

  // 2. CC tile <-> Menu Bar linkage mapping (binary vs 3-way, toggle, 1x1 subpages).
  for (final binId in const <String>[
    'wifi',
    'bluetooth',
    'battery',
    'search',
    'clipboard',
    'notifications',
  ]) {
    final spec = ccMenuBarLinkFor(binId);
    _expect(
      spec != null && spec.kind == CcMenuBarLinkKind.binary,
      '$binId should map as binary link',
    );
  }
  for (final threeId in const <String>[
    'sound',
    'media',
    'keyboard',
    'focus',
    'display',
  ]) {
    final spec = ccMenuBarLinkFor(threeId);
    _expect(
      spec != null && spec.kind == CcMenuBarLinkKind.threeWay,
      '$threeId should map as 3-way link',
    );
  }
  _expect(ccMenuBarLinkFor('dark') == null, 'dark tile has no Menu Bar link');

  final wifiOff = applyCcTileMenuBarToggle(defaults, 'wifi', visible: false);
  _expect(!isCcTileShownInMenuBar(wifiOff, 'wifi'), 'wifi toggled off live');
  final wifiOn = applyCcTileMenuBarToggle(wifiOff, 'wifi', visible: true);
  _expect(isCcTileShownInMenuBar(wifiOn, 'wifi'), 'wifi toggled back on live');

  final soundNever = applyCcTileMenuBarVisibility(
    defaults,
    'sound',
    BarStatusVisibility.never,
  );
  _expect(
    ccTileMenuBarVisibility(soundNever, 'sound') == BarStatusVisibility.never,
    'sound 3-way updates to never',
  );
  final focusAlways = applyCcTileMenuBarVisibility(
    defaults,
    'focus',
    BarStatusVisibility.always,
  );
  _expect(
    ccTileMenuBarVisibility(focusAlways, 'focus') == BarStatusVisibility.always,
    'focus 3-way updates to always',
  );
  final displayAlways = applyCcTileMenuBarVisibility(
    defaults,
    'display',
    BarStatusVisibility.always,
  );
  _expect(
    ccTileMenuBarVisibility(displayAlways, 'display') ==
        BarStatusVisibility.always,
    'display 3-way updates to always',
  );

  for (final id in const <String>[
    'wifi',
    'bluetooth',
    'sound',
    'display',
    'battery',
    'focus',
    'timer',
    'caffeine',
  ]) {
    _expect(
      ccTileSubpageId(id) != null,
      '$id must expose a detail subpage for 1x1 Open Details',
    );
  }

  // 3. Panel-scoped context menu coordinate clamping & auto-dismiss lifecycle.
  final normalOrigin = clampPanelContextMenuOrigin(
    anchorX: 120,
    anchorY: 80,
    menuWidth: 200,
    menuHeight: 160,
    sceneWidth: 1440,
    sceneHeight: 900,
  );
  _expect(
    normalOrigin.left == 124 && normalOrigin.top == 84,
    'normal origin opens down-right of pointer',
  );

  final flippedOrigin = clampPanelContextMenuOrigin(
    anchorX: 1400,
    anchorY: 860,
    menuWidth: 220,
    menuHeight: 180,
    sceneWidth: 1440,
    sceneHeight: 900,
  );
  _expect(
    flippedOrigin.left + 220 <= 1432 && flippedOrigin.top + 180 <= 892,
    'near bottom-right edge flips & clamps inside scene margin',
  );

  final tinyOrigin = clampPanelContextMenuOrigin(
    anchorX: 5,
    anchorY: 5,
    menuWidth: 240,
    menuHeight: 200,
    sceneWidth: 200,
    sceneHeight: 150,
  );
  _expect(
    tinyOrigin.left == 8 && tinyOrigin.top == 8,
    'tiny scene clamps cleanly to top-left margin without throwing',
  );

  final life = PanelContextMenuLifecycle<String>();
  _expect(!life.isOpen, 'lifecycle starts closed');
  life.open('tile-wifi');
  _expect(life.isOpen && life.active == 'tile-wifi', 'menu opened');
  _expect(life.handleBack(), 'Escape consumes open context menu');
  _expect(!life.isOpen, 'menu closed after Escape');
  _expect(!life.handleBack(), 'second Escape passes through to panel');
  life.open('tile-focus');
  _expect(life.onHostClosed(), 'host close tears down active menu');
  _expect(!life.isOpen, 'no leaked menu after host close');

  // 4. Cmd-drag-off threshold (> 36px) & cc:<id> payload + insertion index helpers.
  _expect(
    !isMenuBarDragOffThresholdExceeded(startCross: 14, currentCross: 50),
    '36px exact delta does not exceed > 36px threshold',
  );
  _expect(
    isMenuBarDragOffThresholdExceeded(startCross: 14, currentCross: 51),
    '37px downward drag off top bar exceeds > 36px threshold',
  );
  _expect(
    isMenuBarDragOffThresholdExceeded(
      startCross: 886,
      currentCross: 845,
      awayIsNegative: true,
    ),
    'upward drag off bottom bar exceeds > 36px threshold',
  );

  _expect(parseCcDragPayload('cc:focus') == 'focus', 'parses linkable cc:focus');
  _expect(parseCcDragPayload('cc:dark') == null, 'rejects non-linkable cc:dark');
  _expect(parseCcDragPayload('status:wifi') == null, 'ignores non-cc payload');

  const spans = <({double start, double end})>[
    (start: 1000, end: 1028),
    (start: 1034, end: 1062),
    (start: 1068, end: 1096),
  ];
  _expect(
    computeMenuBarInsertIndex(pointerAlong: 1005, slotSpans: spans) == 0,
    'before first midpoint inserts at 0',
  );
  _expect(
    computeMenuBarInsertIndex(pointerAlong: 1040, slotSpans: spans) == 1,
    'between 1st and 2nd midpoint inserts at 1',
  );
  _expect(
    computeMenuBarInsertIndex(pointerAlong: 1095, slotSpans: spans) == 3,
    'past last midpoint appends at end',
  );

  final dropped = applyCcTileDropToMenuBar(
    defaults,
    'display',
    insertIndex: 1,
    visibleStatusIds: const <String>['wifi', 'battery', 'controlcenter'],
  );
  _expect(
    dropped.displayVisibility == BarStatusVisibility.always,
    'dropping display tile pins Display to always in Menu Bar',
  );
  _expect(
    dropped.statusOrder.indexOf('display') <
        dropped.statusOrder.indexOf('battery'),
    'display inserted before battery at slot index 1',
  );
}
