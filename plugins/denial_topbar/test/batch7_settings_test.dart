import 'package:denial_shell_kit/kit_requests.dart';
import 'package:denial_shell_kit/kit_tiles.dart';
import 'package:denial_topbar/src/bar_settings.dart';
import 'package:denial_topbar/src/tray_usage.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

void _expectList(List<String> actual, List<String> expected, String label) {
  if (actual.length != expected.length) {
    throw StateError('$label: expected $expected, got $actual');
  }
  for (var i = 0; i < actual.length; i++) {
    if (actual[i] != expected[i]) {
      throw StateError('$label: expected $expected, got $actual');
    }
  }
}

Map<String, dynamic> _encode(BarSettings settings) {
  final map = <String, dynamic>{};
  settings.writeJson(map);
  return map;
}

Future<void> main() async {
  // 1. overviewCardWidth defaults, clamps, and round-trips JSON.
  const def = BarSettings.defaults;
  _expect(def.overviewCardWidth == 300, 'default overviewCardWidth is 300');

  final customWidth = def.copyWith(overviewCardWidth: 380);
  final restoredWidth = BarSettings.fromJson(_encode(customWidth));
  _expect(restoredWidth.overviewCardWidth == 380, 'overviewCardWidth round-trips');

  final tooSmall = BarSettings.fromJson(<String, Object?>{
    'overviewCardWidth': 80,
  });
  final tooLarge = BarSettings.fromJson(<String, Object?>{
    'overviewCardWidth': 900,
  });
  _expect(tooSmall.overviewCardWidth == 200, 'overviewCardWidth lower clamp');
  _expect(tooLarge.overviewCardWidth == 420, 'overviewCardWidth upper clamp');

  // 2. trayAutoHideByFreq and threshold clamp & round-trip JSON.
  _expect(!def.trayAutoHideByFreq, 'trayAutoHideByFreq defaults false');
  _expect(def.trayAutoHideThreshold == 3, 'trayAutoHideThreshold defaults 3');

  final editedTray = def.copyWith(
    trayAutoHideByFreq: true,
    trayAutoHideThreshold: 6,
  );
  final restoredTray = BarSettings.fromJson(_encode(editedTray));
  _expect(restoredTray.trayAutoHideByFreq, 'trayAutoHideByFreq round-trips');
  _expect(
    restoredTray.trayAutoHideThreshold == 6,
    'trayAutoHideThreshold round-trips',
  );

  final clampedLow = BarSettings.fromJson(<String, Object?>{
    'trayAutoHideThreshold': 0,
  });
  final clampedHigh = BarSettings.fromJson(<String, Object?>{
    'trayAutoHideThreshold': 99,
  });
  _expect(clampedLow.trayAutoHideThreshold == 1, 'threshold lower clamp');
  _expect(clampedHigh.trayAutoHideThreshold == 20, 'threshold upper clamp');

  // 3. TrayUsageTracker records, persists, sanitizes, and clears cleanly.
  Map<String, int>? persisted;
  final tracker = TrayUsageTracker(
    reader: () => parseTrayUsageMap(<String, Object?>{
      'discord': 2,
      'bad': -4,
      '': 5,
      'str': 'nope',
    }),
    writer: (counts) => persisted = Map<String, int>.of(counts),
  );
  _expect(tracker.countOf('discord') == 2, 'reads positive count');
  _expect(tracker.countOf('bad') == 0, 'ignores negative count');
  _expect(!tracker.counts.containsKey(''), 'ignores empty key');

  tracker.record('discord');
  _expect(tracker.countOf('discord') == 3, 'increments count');
  _expect(persisted?['discord'] == 3, 'persists increment');

  tracker.record('   ');
  _expect(tracker.counts.length == 1, 'ignores whitespace key');

  tracker.clear();
  _expect(tracker.counts.isEmpty, 'clear empties counts');
  _expect(persisted != null && persisted!.isEmpty, 'clear persists empty');

  // 4. partitionTrayIds folds low-frequency items while respecting explicit rules.
  const freqSettings = BarSettings(
    trayAutoHideByFreq: true,
    trayAutoHideThreshold: 3,
    trayHidden: <String>['forced_hidden'],
    trayNever: <String>['blocked'],
  );
  final freqPart = partitionTrayIds(
    const <String>['frequent', 'rare', 'forced_hidden', 'blocked'],
    settings: freqSettings,
    resolveKey: (id) => id,
    usageCounts: const <String, int>{
      'frequent': 5,
      'rare': 1,
      'forced_hidden': 10,
      'blocked': 20,
    },
  );
  _expectList(freqPart.visible, const <String>['frequent'], 'freq visible');
  _expectList(
    freqPart.folded,
    const <String>['rare', 'forced_hidden'],
    'freq folded',
  );

  const offSettings = BarSettings(
    trayAutoHideByFreq: false,
    trayAutoHideThreshold: 3,
    trayHidden: <String>['forced_hidden'],
  );
  final offPart = partitionTrayIds(
    const <String>['frequent', 'rare', 'forced_hidden'],
    settings: offSettings,
    resolveKey: (id) => id,
    usageCounts: const <String, int>{'frequent': 5, 'rare': 1},
  );
  _expectList(
    offPart.visible,
    const <String>['frequent', 'rare'],
    'off visible',
  );
  _expectList(offPart.folded, const <String>['forced_hidden'], 'off folded');

  // 5. KitRequests.triggerSearch invokes custom handler or falls back + broadcasts.
  try {
    int? receivedMonitor;
    var fallbackCalls = 0;
    KitRequests.registerSearchHandler((monitorId) {
      receivedMonitor = monitorId;
      return true;
    });
    KitRequests.triggerSearch(
      monitorId: 42,
      fallback: () => fallbackCalls++,
    );
    _expect(receivedMonitor == 42, 'handler receives monitorId');
    _expect(fallbackCalls == 0, 'handled search skips fallback');

    KitRequests.registerSearchHandler((_) => false);
    KitRequests.triggerSearch(
      monitorId: 7,
      fallback: () => fallbackCalls++,
    );
    _expect(fallbackCalls == 1, 'unhandled search invokes fallback once');
  } finally {
    KitRequests.registerSearchHandler(null);
  }

  // 6. Deep customization settings round-trip, clamp, and reset cleanly.
  const tileDef = KitCustomTileDef(
    id: 'custom.vpn',
    title: 'VPN',
    kind: KitCustomTileKind.command,
    command: 'warp-cli connect',
    offCommand: 'warp-cli disconnect',
    statusCommand: 'warp-cli status | grep -q Connected',
    isToggle: true,
    iconName: 'globe',
    accentRgb: 0x0a84ff,
    defaultSize: KitTileSize.s2x1,
  );
  final customized = def
      .copyWith(
        barAutoHideMode: BarAutoHideMode.dodgeActive,
        barRevealDelayMs: 260,
        barHideDelayMs: 1200,
        clockFormat24h: false,
        clockShowSeconds: true,
        clockShowWeekday: false,
        clockShowDate: false,
        clockCustomFormat: 'HH:mm',
        windowTitleMaxWidth: 340,
        windowTitleShowIcon: false,
        vitalsMetrics: const <String>['cpu', 'gpu', 'net'],
        vitalsShowIcons: false,
        statusScrollVolumeStep: 0.10,
        statusScrollBrightnessStep: 0.08,
        keyboardAlwaysShow: true,
        bellShowUnreadCount: false,
        clipboardLimit: 60,
        collapseAutoSeconds: 90,
        workspacePreview: true,
        workspacePreviewMode: BarWorkspacePreviewMode.tooltip,
        workspacePreviewDelayMs: 600,
        workspacePreviewHoverClose: false,
        workspacePreviewLeaveGraceMs: 400,
        workspaceTapActiveOpensOverview: false,
        workspaceIndicatorStyle: WorkspaceLabelStyle.kanji,
        workspaceShowEmpty: false,
        workspaceShowWindowDots: false,
        workspaceScrollWrap: false,
        workspaceScrollReverse: true,
        overviewLiveCurrentWorkspace: false,
        overviewLiveLimit: 0,
        overviewCloseOnSwitch: false,
        overviewShowWindowTitles: BarOverviewWindowTitles.always,
        overviewCardSize: BarOverviewCardSize.large,
        overviewShowWallpaper: false,
        islandHoverIntentMs: 320,
        islandLeaveGraceMs: 240,
        islandHudHoldMs: 3200,
        islandStatusHoldMs: 4500,
        islandScrollAction: BarIslandScrollAction.brightness,
        islandScrollStep: 0.12,
        islandLyricsEnabled: false,
        islandOnlineLyrics: true,
        islandNotchLabel: 'Denial',
        islandNoticeSeconds: 10,
        ncWidgetColumns: 3,
        ncShowDndToggle: false,
        ccCustomTiles: <Map<String, Object?>>[tileDef.toJson()],
        recentsClearedAt: 123456,
      )
      .withWorkspaceName(1, 'Code')
      .withPartOptions(BarPart.clock, <String, Object?>{'showSeconds': true});

  final decoded = BarSettings.fromJson(_encode(customized));
  _expect(
    decoded.barAutoHideMode == BarAutoHideMode.dodgeActive &&
        decoded.barRevealDelayMs == 260 &&
        decoded.barHideDelayMs == 1200 &&
        !decoded.clockFormat24h &&
        decoded.clockShowSeconds &&
        !decoded.clockShowWeekday &&
        !decoded.clockShowDate &&
        decoded.clockCustomFormat == 'HH:mm' &&
        decoded.windowTitleMaxWidth == 340 &&
        !decoded.windowTitleShowIcon &&
        decoded.vitalsMetrics.join(',') == 'cpu,gpu,net' &&
        !decoded.vitalsShowIcons &&
        (decoded.statusScrollVolumeStep - 0.10).abs() < 1e-6 &&
        (decoded.statusScrollBrightnessStep - 0.08).abs() < 1e-6 &&
        decoded.keyboardAlwaysShow &&
        !decoded.bellShowUnreadCount &&
        decoded.clipboardLimit == 60 &&
        decoded.collapseAutoSeconds == 90,
    'bar & status customization round-trips JSON',
  );
  _expect(
    decoded.workspacePreviewMode == BarWorkspacePreviewMode.tooltip &&
        decoded.workspacePreviewDelayMs == 600 &&
        !decoded.workspacePreviewHoverClose &&
        decoded.workspacePreviewLeaveGraceMs == 400 &&
        !decoded.workspaceTapActiveOpensOverview &&
        decoded.workspaceIndicatorStyle == WorkspaceLabelStyle.kanji &&
        !decoded.workspaceShowEmpty &&
        !decoded.workspaceShowWindowDots &&
        !decoded.workspaceScrollWrap &&
        decoded.workspaceScrollReverse &&
        decoded.workspaceName(1) == 'Code' &&
        !decoded.overviewLiveCurrentWorkspace &&
        decoded.overviewLiveLimit == 0 &&
        !decoded.overviewCloseOnSwitch &&
        decoded.overviewShowWindowTitles == BarOverviewWindowTitles.always &&
        decoded.overviewCardSize == BarOverviewCardSize.large &&
        !decoded.overviewShowWallpaper,
    'workspace & overview customization round-trips JSON',
  );
  _expect(
    decoded.islandHoverIntentMs == 320 &&
        decoded.islandLeaveGraceMs == 240 &&
        decoded.islandHudHoldMs == 3200 &&
        decoded.islandStatusHoldMs == 4500 &&
        decoded.islandScrollAction == BarIslandScrollAction.brightness &&
        (decoded.islandScrollStep - 0.12).abs() < 1e-6 &&
        !decoded.islandLyricsEnabled &&
        decoded.islandOnlineLyrics &&
        decoded.islandNotchLabel == 'Denial' &&
        decoded.islandNoticeSeconds == 10 &&
        decoded.ncWidgetColumns == 3 &&
        !decoded.ncShowDndToggle &&
        decoded.ccCustomTiles.length == 1 &&
        KitCustomTileDef.fromJson(decoded.ccCustomTiles.first)?.id == 'custom.vpn' &&
        decoded.partOptionsFor(BarPart.clock)['showSeconds'] == true,
    'island, nc, ccCustomTiles, and partOptions round-trip JSON',
  );

  // Restore Bar Defaults keeps recentsClearedAt while resetting bar keys.
  final restoredDefaults = BarSettings(
    recentsClearedAt: customized.recentsClearedAt,
  );
  _expect(
    restoredDefaults.recentsClearedAt == 123456 &&
        restoredDefaults.barAutoHideMode == BarAutoHideMode.never &&
        restoredDefaults.workspaceIndicatorStyle == WorkspaceLabelStyle.dots &&
        restoredDefaults.ccCustomTiles.isEmpty &&
        restoredDefaults.partOptions.isEmpty &&
        restoredDefaults.ncWidgetColumns == 2,
    'restore bar defaults preserves recentsClearedAt and resets all bar keys',
  );

  // 7. New BarPart identifiers & dynamic external parts are valid in BarZones.
  BarPart.registerPart('ext.sample');
  try {
    const newParts = <String>[
      BarPart.windowTitle,
      BarPart.taskbar,
      BarPart.privacy,
      BarPart.caffeine,
      BarPart.vitals,
      BarPart.media,
      BarPart.clipboard,
      'ext.sample',
    ];
    var zones = const BarZones(center: <String>[BarPart.island]);
    for (final id in newParts) {
      zones = zones.inserted(2, id);
    }
    for (final id in newParts) {
      _expect(zones.contains(id), 'BarZones preserves $id');
    }
    final withoutIsland = zones.without(BarPart.island);
    _expect(
      !withoutIsland.contains(BarPart.island),
      'BarZones removes island cleanly',
    );
  } finally {
    BarPart.unregisterPart('ext.sample');
  }

  // 8. KitTileRegistry custom tile load/register/remove round-trip.
  try {
    kitTileRegistry.loadCustomJson(decoded.ccCustomTiles);
    _expect(
      kitTileRegistry.byId('custom.vpn')?.custom?.isToggle == true,
      'kitTileRegistry loads custom tile from BarSettings JSON',
    );
    kitTileRegistry.removeCustom('custom.vpn');
    _expect(
      kitTileRegistry.byId('custom.vpn') == null,
      'kitTileRegistry removes custom tile cleanly',
    );
  } finally {
    kitTileRegistry.loadCustomJson(const <Object>[]);
  }

  // 9. Wave 4A/4B Tray & Menu Bar Collapse: all 6 BarTrayFold modes, behavior
  // flags, selective item tiers, ordering, divider shift, and protected keys.
  for (final mode in BarTrayFold.values) {
    final withMode = def.copyWith(trayFold: mode);
    final roundTrip = BarSettings.fromJson(_encode(withMode));
    _expect(
      roundTrip.trayFold == mode,
      'BarTrayFold.${mode.name} round-trips JSON',
    );
  }
  _expect(
    BarTrayFold.parse('labeledDrawer') == BarTrayFold.labeledDrawer,
    'BarTrayFold.parse handles labeledDrawer',
  );

  final collapseSettings = def
      .copyWith(
        trayFold: BarTrayFold.labeledDrawer,
        trayShowDivider: false,
        trayHighlightHidden: false,
        trayInlineHoverExpand: true,
        trayExpandOnScroll: false,
        trayAutoRehideOnOutsideClick: false,
        trayCollapseBuiltinStatus: false,
        collapseItems: true,
      )
      .withTrayOrder(const <String>['status.wifi', 'discord', 'steam'])
      .withTrayItemTier('status.wifi', TrayItemTier.shown)
      .withTrayItemTier('discord', TrayItemTier.alwaysHidden)
      .withTrayItemTier('steam', TrayItemTier.never)
      .withTrayItemTier('status.controlcenter', TrayItemTier.never);

  final decodedCollapse = BarSettings.fromJson(_encode(collapseSettings));
  _expect(
    decodedCollapse.trayFold == BarTrayFold.labeledDrawer &&
        !decodedCollapse.trayShowDivider &&
        !decodedCollapse.trayHighlightHidden &&
        decodedCollapse.trayInlineHoverExpand &&
        !decodedCollapse.trayExpandOnScroll &&
        !decodedCollapse.trayAutoRehideOnOutsideClick &&
        !decodedCollapse.trayCollapseBuiltinStatus &&
        decodedCollapse.trayShown.contains('status.wifi') &&
        decodedCollapse.trayAlwaysHidden.contains('discord') &&
        decodedCollapse.trayNever.contains('steam') &&
        !decodedCollapse.trayNever.contains('status.controlcenter') &&
        decodedCollapse.trayShown.contains('status.controlcenter'),
    'tray collapse behavior flags, tiers, and protected keys round-trip JSON',
  );
  _expectList(
    decodedCollapse.trayOrder,
    const <String>['status.wifi', 'discord', 'steam'],
    'trayOrder round-trips JSON',
  );

  final partRes = decodedCollapse.partitionTrayItems(
    const <String>['steam', 'obsidian', 'discord', 'status.wifi'],
  );
  _expectList(partRes.shown, const <String>['status.wifi'], 'partition shown');
  _expectList(partRes.hidden, const <String>['obsidian'], 'partition hidden');
  _expectList(
    partRes.alwaysHidden,
    const <String>['discord'],
    'partition alwaysHidden',
  );
  _expectList(partRes.never, const <String>['steam'], 'partition never');

  final reordered = reorderTrayItem(
    key: 'steam',
    targetIndex: 0,
    order: decodedCollapse.trayOrder,
    shown: decodedCollapse.trayShown,
    hidden: decodedCollapse.trayHidden.toSet(),
    alwaysHidden: decodedCollapse.trayAlwaysHidden,
    never: decodedCollapse.trayNever.toSet(),
  );
  _expectList(
    reordered.order,
    const <String>['steam', 'status.wifi', 'discord'],
    'reorderTrayItem moves item to front',
  );
}
