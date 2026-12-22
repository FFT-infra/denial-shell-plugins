import 'package:denial_design/kit_chrome_spec.dart'
    show KitChromeSpec, KitSwitcherStyle;
import 'package:denial_design/kit_panel_style.dart' show KitShellArchetype;
import 'package:denial_topbar_ui/src/surface/window_switcher_policy.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('FAIL: $msg');
}

void main() {
  final mac = KitChromeSpec.forArchetype(KitShellArchetype.macos);
  final win = KitChromeSpec.forArchetype(KitShellArchetype.windows);
  final omarchy = KitChromeSpec.forArchetype(KitShellArchetype.omarchy);

  // Preset defaults follow each desktop archetype.
  final macAuto = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    macAuto.style == KitSwitcherStyle.iconBar && macAuto.groupByApp,
    'mac preset defaults to iconBar grouped by app',
  );

  final winAuto = resolveSwitcherPresentation(
    chrome: win,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    winAuto.style == KitSwitcherStyle.thumbnailGrid && !winAuto.groupByApp,
    'windows preset defaults to thumbnailGrid showing all windows',
  );

  final omarchyAuto = resolveSwitcherPresentation(
    chrome: omarchy,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    omarchyAuto.style == KitSwitcherStyle.compactList && !omarchyAuto.groupByApp,
    'omarchy preset defaults to compactList showing all windows',
  );

  // User on mac can switch to Win11 cards and auto-group follows Win11 convention.
  final macWin11 = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.thumbnailGrid,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    macWin11.style == KitSwitcherStyle.thumbnailGrid && !macWin11.groupByApp,
    'explicit Win11 override defaults grouping off when groupOverride is auto',
  );

  // Explicit group override always wins.
  final macWin11Grouped = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.thumbnailGrid,
    groupOverride: WindowSwitcherGroupOverride.grouped,
  );
  _expect(
    macWin11Grouped.groupByApp,
    'explicit grouped override enables grouping on Win11 style',
  );

  // Grouping collapses duplicate app windows while preserving MRU order.
  final windows = <({String id, String app})>[
    (id: 'w1', app: 'foot'),
    (id: 'w2', app: 'Foot'),
    (id: 'w3', app: 'firefox'),
    (id: 'w4', app: 'foot'),
  ];
  final grouped = groupSwitcherEntries(
    windows,
    appKeyOf: (w) => normalizeSwitcherAppKey(w.app, w.id),
    groupByApp: true,
  );
  _expect(
    grouped.length == 2 &&
        grouped[0].primary.id == 'w1' &&
        grouped[0].count == 3 &&
        grouped[1].primary.id == 'w3' &&
        grouped[1].count == 1,
    'grouping collapses 3 foot windows into 1 MRU entry + 1 firefox entry',
  );

  final ungrouped = groupSwitcherEntries(
    windows,
    appKeyOf: (w) => normalizeSwitcherAppKey(w.app, w.id),
    groupByApp: false,
  );
  _expect(
    ungrouped.length == 4,
    'ungrouped mode keeps all 4 windows intact',
  );

  // Parse aliases cleanly.
  _expect(
    WindowSwitcherStyleOverride.parse('win11') ==
            WindowSwitcherStyleOverride.thumbnailGrid &&
        WindowSwitcherStyleOverride.parse('macos') ==
            WindowSwitcherStyleOverride.iconBar &&
        WindowSwitcherGroupOverride.parse('all') ==
            WindowSwitcherGroupOverride.allWindows,
    'override enum parsers handle aliases',
  );

  print('window_switcher_policy_test: PASS');
}
