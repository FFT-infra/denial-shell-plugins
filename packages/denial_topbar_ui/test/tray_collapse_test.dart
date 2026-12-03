import 'dart:io';

import 'package:denial_topbar_ui/src/bar_settings.dart';
import 'package:denial_topbar_ui/src/tray_motion_spec.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

bool _eq(List<String> a, List<String> b) => a.join(',') == b.join(',');

void main() {
  // Enum parsing and non-collapsible guard constants.
  _expect(
    TrayItemTier.parse('auto') == TrayItemTier.auto &&
        TrayItemTier.parse('shown') == TrayItemTier.shown &&
        TrayItemTier.parse('hidden') == TrayItemTier.hidden &&
        TrayItemTier.parse('alwaysHidden') == TrayItemTier.alwaysHidden &&
        TrayItemTier.parse('never') == TrayItemTier.never &&
        TrayItemTier.parse('unknown') == TrayItemTier.auto,
    'TrayItemTier parsing and fallback',
  );
  _expect(
    trayNonCollapsibleKeys.contains('status.controlcenter') &&
        trayNonCollapsibleKeys.contains('status.tray') &&
        isTrayNonCollapsibleKey('status.controlcenter') &&
        isTrayNonCollapsibleKey('status.tray') &&
        !isTrayNonCollapsibleKey('status.wifi'),
    'non-collapsible guard keys',
  );

  // BarTrayFold labeledDrawer and aliases.
  _expect(
    BarTrayFold.parse('labeledDrawer') == BarTrayFold.labeledDrawer &&
        BarTrayFold.parse('hoverPill') == BarTrayFold.hover &&
        BarTrayFold.parse('shelf') == BarTrayFold.floatingBar &&
        BarTrayFold.parse('gridFlyout') == BarTrayFold.popover &&
        BarTrayFold.parse('hover') == BarTrayFold.hover &&
        BarTrayFold.parse('floatingBar') == BarTrayFold.floatingBar &&
        BarTrayFold.parse('popover') == BarTrayFold.popover &&
        BarTrayFold.parse('controlCenter') == BarTrayFold.controlCenter &&
        BarTrayFold.parse('inline') == BarTrayFold.inline,
    'BarTrayFold labeledDrawer and aliases parse cleanly',
  );

  // Partitioning with customOrder, built-in status keys, shownPins,
  // alwaysHidden, never, and non-collapsible protection.
  final mixedKeys = <String>[
    'status.wifi',
    'status.bluetooth',
    'nm-applet',
    'discord',
    'obs',
    'dropbox',
    'status.controlcenter',
    'status.tray',
  ];
  final partitioned = partitionCollapsibleItems(
    itemKeys: mixedKeys,
    collapseItems: false,
    shownPins: const <String>{'status.wifi'},
    hiddenSet: const <String>{'discord', 'status.bluetooth'},
    alwaysHiddenSet: const <String>{'obs'},
    neverSet: const <String>{'dropbox', 'status.controlcenter', 'status.tray'},
    customOrder: const <String>['discord', 'nm-applet', 'status.wifi'],
  );
  _expect(
    _eq(partitioned.shown, <String>[
          'nm-applet',
          'status.wifi',
          'status.controlcenter',
          'status.tray',
        ]) &&
        _eq(partitioned.hidden, <String>['discord', 'status.bluetooth']) &&
        _eq(partitioned.alwaysHidden, <String>['obs']) &&
        _eq(partitioned.never, <String>['dropbox']) &&
        partitioned.hasHidden &&
        partitioned.hasAlwaysHidden &&
        partitioned.hasCollapsed,
    'customOrder applies first and non-collapsible keys never hide/never',
  );

  // Built-in status items stay visible even when collapseItems & autoHideByFreq are active,
  // unless explicitly placed in hiddenSet / alwaysHiddenSet / neverSet.
  final collapsed = partitionCollapsibleItems(
    itemKeys: <String>[
      'status.wifi',
      'status.volume',
      'status.bluetooth',
      'nm-applet',
      'discord',
      'steam',
      'status.controlcenter',
    ],
    collapseItems: true,
    shownPins: const <String>{'nm-applet'},
    hiddenSet: const <String>{'status.bluetooth'},
    alwaysHiddenSet: const <String>{'steam'},
    neverSet: const <String>{},
    customOrder: const <String>[],
    autoHideByFreq: true,
    usageCounts: const <String, int>{'nm-applet': 0, 'status.volume': 1, 'discord': 0},
    freqThreshold: 3,
  );
  _expect(
    _eq(collapsed.shown, <String>[
          'status.wifi',
          'status.volume',
          'nm-applet',
          'status.controlcenter',
        ]) &&
        _eq(collapsed.hidden, <String>['status.bluetooth', 'discord']) &&
        _eq(collapsed.alwaysHidden, <String>['steam']) &&
        collapsed.never.isEmpty,
    'built-in status stays shown unless explicitly hidden while 3rd-party SNI collapses',
  );

  // autoHideByFreq without collapseItems folds low-usage items except shownPins.
  final freqOnly = partitionCollapsibleItems(
    itemKeys: const <String>['a', 'b', 'c'],
    collapseItems: false,
    shownPins: const <String>{'a'},
    hiddenSet: const <String>{},
    alwaysHiddenSet: const <String>{},
    neverSet: const <String>{},
    customOrder: const <String>[],
    autoHideByFreq: true,
    usageCounts: const <String, int>{'a': 0, 'b': 1, 'c': 5},
    freqThreshold: 3,
  );
  _expect(
    _eq(freqOnly.shown, <String>['a', 'c']) &&
        _eq(freqOnly.hidden, <String>['b']),
    'autoHideByFreq folds low-usage items while honoring shownPins',
  );

  // setTrayItemTier moves cleanly across tiers and protects non-collapsible keys.
  var rules = setTrayItemTier(
    key: 'discord',
    tier: TrayItemTier.hidden,
    order: const <String>['discord', 'slack'],
    shown: const <String>{'discord'},
    hidden: const <String>{},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    !rules.shown.contains('discord') && rules.hidden.contains('discord'),
    'setTrayItemTier moves item from shown to hidden',
  );
  rules = setTrayItemTier(
    key: 'discord',
    tier: TrayItemTier.alwaysHidden,
    order: rules.order,
    shown: rules.shown,
    hidden: rules.hidden,
    alwaysHidden: rules.alwaysHidden,
    never: rules.never,
  );
  _expect(
    !rules.hidden.contains('discord') &&
        rules.alwaysHidden.contains('discord'),
    'setTrayItemTier moves item from hidden to alwaysHidden',
  );
  rules = setTrayItemTier(
    key: 'discord',
    tier: TrayItemTier.auto,
    order: rules.order,
    shown: rules.shown,
    hidden: rules.hidden,
    alwaysHidden: rules.alwaysHidden,
    never: rules.never,
  );
  _expect(
    !rules.shown.contains('discord') &&
        !rules.hidden.contains('discord') &&
        !rules.alwaysHidden.contains('discord') &&
        !rules.never.contains('discord'),
    'setTrayItemTier auto clears all explicit tier sets',
  );
  final protectedUpdate = setTrayItemTier(
    key: 'status.controlcenter',
    tier: TrayItemTier.never,
    order: const <String>[],
    shown: const <String>{},
    hidden: const <String>{},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    protectedUpdate.shown.contains('status.controlcenter') &&
        !protectedUpdate.never.contains('status.controlcenter'),
    'non-collapsible key cannot be moved to never or hidden',
  );

  // reorderTrayItem across divider/flyout updates both order and tier.
  final reordered = reorderTrayItem(
    key: 'slack',
    targetIndex: 0,
    targetTier: TrayItemTier.hidden,
    currentKeys: const <String>['discord', 'slack', 'status.wifi'],
    order: const <String>[],
    shown: const <String>{},
    hidden: const <String>{'discord'},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    _eq(reordered.order, <String>['slack', 'discord', 'status.wifi']) &&
        reordered.hidden.contains('slack'),
    'reorderTrayItem builds order from currentKeys and updates tier',
  );

  // shiftTrayDivider right (+1) and left (-1).
  final shiftedRight = shiftTrayDivider(
    delta: 1,
    shownKeys: const <String>['status.controlcenter', 'status.wifi', 'nm-applet'],
    hiddenKeys: const <String>['discord'],
    order: const <String>[],
    shown: const <String>{'status.wifi'},
    hidden: const <String>{'discord'},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    shiftedRight.hidden.contains('discord') &&
        shiftedRight.hidden.contains('status.wifi') &&
        !shiftedRight.hidden.contains('status.controlcenter') &&
        !shiftedRight.shown.contains('status.wifi'),
    'shiftTrayDivider(+1) skips non-collapsible key and hides boundary shown item',
  );
  final shiftedLeft = shiftTrayDivider(
    delta: -1,
    shownKeys: const <String>['nm-applet'],
    hiddenKeys: const <String>['discord', 'status.wifi'],
    order: const <String>[],
    shown: const <String>{},
    hidden: const <String>{'discord', 'status.wifi'},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    shiftedLeft.shown.contains('status.wifi') &&
        !shiftedLeft.hidden.contains('status.wifi') &&
        shiftedLeft.hidden.contains('discord'),
    'shiftTrayDivider(-1) promotes last hidden item to shown pin',
  );

  // BarSettings integration helpers.
  final settings = BarSettings.defaults
      .copyWith(collapseItems: true)
      .withTrayItemTier('status.wifi', TrayItemTier.shown)
      .withTrayItemTier('obs', TrayItemTier.alwaysHidden)
      .withTrayOrder(const <String>['obs', 'nm-applet', 'status.wifi']);
  final res = settings.partitionTrayItems(
    const <String>['status.wifi', 'nm-applet', 'obs', 'status.tray'],
  );
  _expect(
    _eq(res.shown, <String>['status.wifi', 'status.tray']) &&
        _eq(res.hidden, <String>['nm-applet']) &&
        _eq(res.alwaysHidden, <String>['obs']),
    'BarSettings tray helpers partition cleanly',
  );

  // Disabling alwaysHidden falls back cleanly to hidden without dropping rules.
  final noAlwaysRes = settings
      .copyWith(trayEnableAlwaysHidden: false)
      .partitionTrayItems(const <String>['status.wifi', 'nm-applet', 'obs']);
  _expect(
    _eq(noAlwaysRes.shown, <String>['status.wifi']) &&
        _eq(noAlwaysRes.hidden, <String>['obs', 'nm-applet']) &&
        noAlwaysRes.alwaysHidden.isEmpty,
    'partitionTrayItems falls back alwaysHidden into hidden when disabled',
  );

  // shiftTrayAlwaysHiddenDivider moves items across [alwaysHidden | hidden].
  final ahShiftedRight = shiftTrayAlwaysHiddenDivider(
    delta: 1,
    alwaysHiddenKeys: const <String>['obs'],
    hiddenKeys: const <String>['discord', 'slack'],
    order: const <String>[],
    shown: const <String>{},
    hidden: const <String>{'discord', 'slack'},
    alwaysHidden: const <String>{'obs'},
    never: const <String>{},
  );
  _expect(
    ahShiftedRight.alwaysHidden.containsAll(const <String>['obs', 'discord']) &&
        ahShiftedRight.hidden.contains('slack') &&
        !ahShiftedRight.hidden.contains('discord'),
    'shiftTrayAlwaysHiddenDivider(+1) moves leading hidden item to alwaysHidden',
  );
  final ahShiftedLeft = shiftTrayAlwaysHiddenDivider(
    delta: -1,
    alwaysHiddenKeys: const <String>['obs', 'discord'],
    hiddenKeys: const <String>['slack'],
    order: const <String>[],
    shown: const <String>{},
    hidden: const <String>{'slack'},
    alwaysHidden: const <String>{'obs', 'discord'},
    never: const <String>{},
  );
  _expect(
    ahShiftedLeft.hidden.containsAll(const <String>['discord', 'slack']) &&
        ahShiftedLeft.alwaysHidden.contains('obs') &&
        !ahShiftedLeft.alwaysHidden.contains('discord'),
    'shiftTrayAlwaysHiddenDivider(-1) promotes trailing alwaysHidden item to hidden',
  );

  // sortTraySectionAlphabetically sorts target section keys while leaving others intact.
  final sortedOrder = sortTraySectionAlphabetically(
    sectionKeys: const <String>['zeta', 'alpha', 'mu'],
    order: const <String>['pinned', 'zeta', 'alpha', 'mu', 'tail'],
    allKnownKeys: const <String>['pinned', 'zeta', 'alpha', 'mu', 'tail'],
    labelForKey: (k) => k,
  );
  _expect(
    _eq(sortedOrder, <String>['pinned', 'alpha', 'mu', 'zeta', 'tail']),
    'sortTraySectionAlphabetically sorts section items in-place',
  );

  // Per-mode tray panel motion specs give popup modes non-instant spring blooms
  // and collapse cleanly under reduced motion.
  for (final fold in const <BarTrayFold>[
    BarTrayFold.floatingBar,
    BarTrayFold.popover,
    BarTrayFold.labeledDrawer,
  ]) {
    final spec = trayPanelMotionFor(fold);
    _expect(
      !spec.fadeOnly &&
          spec.beadX != null &&
          spec.beadY != null &&
          spec.beadX! > 0.7 &&
          spec.beadY! > 0.7 &&
          spec.openMs >= 180 &&
          spec.closeMs >= 140 &&
          spec.settleDrop > 0,
      'trayPanelMotionFor(${fold.name}) defines responsive entrance motion',
    );
    final reduced = trayPanelMotionFor(fold, reduced: true);
    _expect(
      reduced.fadeOnly &&
          reduced.beadX == null &&
          reduced.beadY == null &&
          reduced.openMs == 0 &&
          reduced.settleDrop == 0.0,
      'trayPanelMotionFor(${fold.name}, reduced: true) disables bloom & slide',
    );
  }
  final searchSpec = traySearchMotion();
  final searchReduced = traySearchMotion(reduced: true);
  _expect(
    !searchSpec.fadeOnly &&
        searchSpec.openMs > 0 &&
        searchSpec.closeMs > 0 &&
        searchSpec.settleDrop > 0 &&
        searchReduced.fadeOnly &&
        searchReduced.openMs == 0 &&
        searchReduced.settleDrop == 0.0,
    'traySearchMotion respects normal and reduced motion',
  );

  stdout.writeln('All tray collapse tests passed.');
}
