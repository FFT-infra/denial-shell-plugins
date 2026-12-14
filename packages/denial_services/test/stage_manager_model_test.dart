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
      workspaceId: 1,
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
      workspaceId: 1,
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
      workspaceId: -1, // Denial reports workspaceId=-1 for minimized windows.
      minimized: true,
      isUserApp: true,
    ),
    const StageWindowSnapshot(
      windowId: 4,
      objectId: 104,
      appId: 'code',
      title: 'VS Code',
      monitorId: 1,
      workspaceId: 1,
      minimized: true,
      isUserApp: true,
    ),
    // Different workspace on same monitor must be isolated when workspaceId=1.
    const StageWindowSnapshot(
      windowId: 6,
      objectId: 106,
      appId: 'org.gnome.Nautilus',
      title: 'Workspace 2 Files',
      monitorId: 1,
      workspaceId: 2,
      minimized: false,
      isUserApp: true,
      left: 20,
      top: 80,
      width: 700,
      height: 500,
    ),
    // Different monitor should be ignored.
    const StageWindowSnapshot(
      windowId: 5,
      objectId: 105,
      appId: 'other.app',
      title: 'Other Monitor',
      monitorId: 2,
      workspaceId: 1,
      minimized: false,
      isUserApp: true,
    ),
  ];

  // 1. Pure buildGroups respects workspaceId isolation and does not mutate recency.
  final g1 = engine.buildGroups(
    monitorId: 1,
    workspaceId: 1,
    windows: windows,
  );
  _expect(engine.recency.isEmpty, 'buildGroups is pure (no recency mutation)');
  _expect(
    g1.activeStage != null && g1.activeStage!.windows.length == 2,
    'active stage groups both Firefox windows on ws1',
  );
  _expect(
    g1.sidebarGroups.length == 2,
    'workspace 2 window excluded from workspace 1 sidebar',
  );

  // 2. Auto-swap single-stage focus enforcement ignores other workspaces.
  final withUnminimizedGhostty = <StageWindowSnapshot>[
    ...windows.where((w) => w.windowId != 3),
    const StageWindowSnapshot(
      windowId: 3,
      objectId: 103,
      appId: 'com.mitchellh.ghostty',
      title: 'Ghostty',
      monitorId: 1,
      workspaceId: 1,
      minimized: false,
      isUserApp: true,
      active: true,
    ),
  ];
  final autoSwap = engine.planAutoSwapForFocus(
    monitorId: 1,
    workspaceId: 1,
    focusedObjectId: 103,
    windows: withUnminimizedGhostty,
  );
  _expect(
    autoSwap.minimizeWindowIds.length == 2 &&
        autoSwap.minimizeWindowIds.contains(1) &&
        autoSwap.minimizeWindowIds.contains(2) &&
        !autoSwap.minimizeWindowIds.contains(6),
    'auto-swap parks ws1 Firefox windows without touching ws2 window 6',
  );

  // 3. Switching to Ghostty activates Ghostty and minimizes Firefox on ws1.
  final sw = engine.planSwitchToGroup(
    monitorId: 1,
    workspaceId: 1,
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
    'switch minimizes both visible ws1 Firefox windows',
  );

  // 4. Merging VS Code into active Firefox stage creates persistent multi-app
  // workspace group without minimizing Firefox, with localized Chinese title.
  final merge = engine.planMergeIntoActiveStage(
    monitorId: 1,
    workspaceId: 1,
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

  final g2 = engine.buildGroups(
    monitorId: 1,
    workspaceId: 1,
    windows: windows,
  );
  _expect(
    g2.activeStage != null &&
        g2.activeStage!.isCustomMultiApp &&
        g2.activeStage!.localizedTitle(zh: true) == '2 个应用工作组',
    'merged active stage localizes multi-app title in Chinese',
  );

  // 5. Restart seq collision safety with pre-existing persisted groups.
  final restarted = StageManagerEngine(
    initialCustomGroups: <String, String>{
      'a': 'group:3_a',
      'b': 'group:3_a',
    },
  );
  restarted.planMergeIntoActiveStage(
    monitorId: 1,
    workspaceId: 1,
    sourceGroupKey: 'app:code',
    windows: windows,
  );
  final newKey = restarted.customGroups['code'];
  _expect(
    newKey != null && newKey.startsWith('group:4_'),
    'restarted engine allocates collision-free seq >= 4 (got $newKey)',
  );

  // 6. Removing one app from a 2-app group dissolves the group cleanly.
  _expect(
    engine.removeAppFromCustomGroup('code'),
    'removeAppFromCustomGroup succeeds',
  );
  _expect(
    engine.customGroups.isEmpty,
    'singleton custom group dissolved automatically',
  );

  // 7. Overlap detection respects workspaceId (ws2 overlapping window ignored on ws1).
  _expect(
    !StageManagerEngine.isSidebarCovered(
      monitorId: 1,
      workspaceId: 1,
      windows: windows,
      sidebarLeft: 0,
      sidebarTop: 60,
      sidebarWidth: 182,
      sidebarHeight: 800,
    ),
    'ws2 window at x=20 does not cover ws1 sidebar',
  );
  _expect(
    StageManagerEngine.isSidebarCovered(
      monitorId: 1,
      workspaceId: 2,
      windows: windows,
      sidebarLeft: 0,
      sidebarTop: 60,
      sidebarWidth: 182,
      sidebarHeight: 800,
    ),
    'ws2 window at x=20 covers ws2 sidebar',
  );

  // 8. 3D perspective & bell-curve geometry checks.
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
