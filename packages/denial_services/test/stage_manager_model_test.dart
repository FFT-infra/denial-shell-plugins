import 'package:denial_services/stage_manager_model.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  final engine = StageManagerEngine();

  final windows = <StageWindowSnapshot>[
    const StageWindowSnapshot(
      windowId: 1,
      objectId: 101,
      appId: 'org.mozilla.firefox',
      title: 'Firefox - Docs',
      monitorId: 1,
      minimized: false,
      isUserApp: true,
      active: true,
      left: 300,
      top: 80,
      width: 1000,
      height: 700,
    ),
    const StageWindowSnapshot(
      windowId: 2,
      objectId: 102,
      appId: 'org.mozilla.firefox',
      title: 'Firefox - Mail',
      monitorId: 1,
      minimized: false,
      isUserApp: true,
      left: 340,
      top: 100,
      width: 960,
      height: 680,
    ),
    const StageWindowSnapshot(
      windowId: 3,
      objectId: 103,
      appId: 'com.mitchellh.ghostty',
      title: 'Ghostty',
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
    const StageWindowSnapshot(
      windowId: 4,
      objectId: 104,
      appId: 'code',
      title: 'VS Code',
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
    // Different monitor should be ignored.
    const StageWindowSnapshot(
      windowId: 5,
      objectId: 105,
      appId: 'other.app',
      title: 'Other Monitor',
      monitorId: 2,
      minimized: false,
      isUserApp: true,
    ),
  ];

  // 1. Default grouping by appId + active stage identification.
  final g1 = engine.buildGroups(monitorId: 1, windows: windows);
  _expect(
    g1.activeStage != null && g1.activeStage!.windows.length == 2,
    'active stage groups both Firefox windows',
  );
  _expect(g1.sidebarGroups.length == 2, 'two other apps appear in sidebar');

  // 2. Switching to Ghostty activates Ghostty and minimizes both Firefox wins.
  final sw = engine.planSwitchToGroup(
    monitorId: 1,
    targetGroupKey: 'app:com.mitchellh.ghostty',
    windows: windows,
  );
  _expect(
    sw.activateObjectIds.length == 1 && sw.activateObjectIds.first == 103,
    'switch activates Ghostty objectId 103',
  );
  _expect(
    sw.minimizeWindowIds.length == 2 &&
        sw.minimizeWindowIds.contains(1) &&
        sw.minimizeWindowIds.contains(2),
    'switch minimizes both visible Firefox windows',
  );

  // 3. Merging VS Code into active Firefox stage creates persistent multi-app
  // workspace group without minimizing Firefox.
  final merge = engine.planMergeIntoActiveStage(
    monitorId: 1,
    sourceGroupKey: 'app:code',
    windows: windows,
  );
  _expect(
    merge.activateObjectIds.length == 1 && merge.activateObjectIds.first == 104,
    'merge activates VS Code',
  );
  _expect(
    merge.minimizeWindowIds.isEmpty,
    'merge keeps active stage windows visible',
  );

  final g2 = engine.buildGroups(monitorId: 1, windows: windows);
  _expect(
    g2.activeStage != null &&
        g2.activeStage!.isCustomMultiApp &&
        g2.activeStage!.appIds.length == 2,
    'merged active stage contains both Firefox and VS Code',
  );
  _expect(g2.sidebarGroups.length == 1, 'only Ghostty remains in sidebar');

  // 4. Removing one app from a 2-app group dissolves the group cleanly.
  _expect(
    engine.removeAppFromCustomGroup('code'),
    'removeAppFromCustomGroup succeeds',
  );
  _expect(
    engine.customGroups.isEmpty,
    'singleton custom group dissolved automatically',
  );

  // 5. Overlap detection for auto-hide.
  _expect(
    !StageManagerEngine.isSidebarCovered(
      monitorId: 1,
      windows: windows,
      sidebarLeft: 0,
      sidebarTop: 60,
      sidebarWidth: 182,
      sidebarHeight: 800,
    ),
    'Firefox starting at x=300 does not cover left 182px sidebar',
  );
  final overlapping = <StageWindowSnapshot>[
    ...windows,
    const StageWindowSnapshot(
      windowId: 9,
      objectId: 109,
      appId: 'org.gnome.Nautilus',
      title: 'Files',
      monitorId: 1,
      minimized: false,
      isUserApp: true,
      left: 40,
      top: 120,
      width: 600,
      height: 500,
    ),
  ];
  _expect(
    StageManagerEngine.isSidebarCovered(
      monitorId: 1,
      windows: overlapping,
      sidebarLeft: 0,
      sidebarTop: 60,
      sidebarWidth: 182,
      sidebarHeight: 800,
    ),
    'window at x=40 overlaps left sidebar',
  );

  // 6. Park active stage minimizes visible windows on monitor 1.
  final park = engine.planParkActiveStage(monitorId: 1, windows: windows);
  _expect(
    park.minimizeWindowIds.length == 2,
    'park minimizes the 2 visible windows',
  );

  // 7. 3D perspective & bell-curve geometry checks.
  final leftTilt = StageCardMetrics.tiltRadians(
    side: 'left',
    perspective3d: true,
    hovered: false,
  );
  final rightTilt = StageCardMetrics.tiltRadians(
    side: 'right',
    perspective3d: true,
    hovered: false,
  );
  _expect(
    leftTilt < 0 && rightTilt > 0 && (leftTilt + rightTilt).abs() < 0.0001,
    'left and right 3D tilts are symmetric',
  );
  _expect(
    StageCardMetrics.tiltRadians(
          side: 'left',
          perspective3d: false,
          hovered: false,
        ) ==
        0.0,
    'disabled 3D perspective yields 0 tilt',
  );
  final s0 = StageCardMetrics.cardScale(1, 1);
  final s1 = StageCardMetrics.cardScale(2, 1);
  final s2 = StageCardMetrics.cardScale(4, 1);
  _expect(
    s0 > s1 && s1 > s2,
    'bell-curve hover scale decays monotonically with distance',
  );

  print('PASS: stage_manager_model_test');
}
