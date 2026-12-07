import 'dart:io';

import 'package:denial_dock_ui/src/dock_merge_logic.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';
import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('dock_live_edit_merge_test failed: $message');
  }
}

Future<void> main() async {
  // 1. Center 48% hit zone check.
  _expect(
    DockAppMergeDwellController.defaultDwellDuration ==
        const Duration(milliseconds: 450),
    'default dwell duration is 450ms',
  );

  const targets = <({String id, double center, double half, bool isGroup})>[
    (id: 'kitty.desktop', center: 100, half: 25, isGroup: false),
    (id: 'firefox.desktop', center: 160, half: 25, isGroup: false),
    (id: 'group_dev', center: 220, half: 25, isGroup: true),
  ];

  final hitCenter = DockAppMergeDwellController.hitTestCenterZone(
    pointerMain: 108, // |108 - 100| = 8 <= 25 * 0.48 = 12
    targets: targets,
    excludeId: 'firefox.desktop',
  );
  _expect(
    hitCenter != null && hitCenter.id == 'kitty.desktop' && !hitCenter.isGroup,
    'pointer within 48% center band hits app target',
  );

  final hitExcluded = DockAppMergeDwellController.hitTestCenterZone(
    pointerMain: 160,
    targets: targets,
    excludeId: 'firefox.desktop',
  );
  _expect(hitExcluded == null, 'excluded dragged item is never hit');

  final missEdge = DockAppMergeDwellController.hitTestCenterZone(
    pointerMain: 118, // |118 - 100| = 18 > 12 (outer edge)
    targets: targets,
  );
  _expect(missEdge == null, 'outer edge gap does not trigger center hit');

  final hitGroup = DockAppMergeDwellController.hitTestCenterZone(
    pointerMain: 224,
    targets: targets,
  );
  _expect(
    hitGroup != null && hitGroup.id == 'group_dev' && hitGroup.isGroup,
    'existing DockAppGroup center hit preserves isGroup true',
  );

  // 2. Deterministic clock dwell threshold verification (449ms vs 450ms).
  var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
  var changes = 0;
  final dwellClock = DockAppMergeDwellController(
    clock: () => now,
    onChanged: () => changes++,
  );

  dwellClock.updateHoverTarget(targetId: 'kitty.desktop', isGroup: false);
  _expect(
    dwellClock.candidateTargetId == 'kitty.desktop' && !dwellClock.isMergeActive,
    'candidate enters pending dwell at t=0ms',
  );

  now = now.add(const Duration(milliseconds: 449));
  dwellClock.updateHoverTarget(targetId: 'kitty.desktop', isGroup: false);
  _expect(!dwellClock.isMergeActive, 'merge stays inactive at 449ms');

  now = now.add(const Duration(milliseconds: 1));
  dwellClock.updateHoverTarget(targetId: 'kitty.desktop', isGroup: false);
  _expect(
    dwellClock.isMergeActive && dwellClock.activeMergeTargetId == 'kitty.desktop',
    'merge activates cleanly at 450ms',
  );

  dwellClock.updateHoverTarget(targetId: null, isGroup: false);
  _expect(
    !dwellClock.isMergeActive && dwellClock.candidateTargetId == null,
    'leaving center zone resets dwell state cleanly',
  );
  dwellClock.dispose();

  // 3. Real async Timer 450ms dwell check.
  var timerChanges = 0;
  final timerDwell = DockAppMergeDwellController(
    onChanged: () => timerChanges++,
  );
  timerDwell.updateHoverTarget(targetId: 'group_dev', isGroup: true);
  await Future<void>.delayed(const Duration(milliseconds: 200));
  _expect(
    !timerDwell.isMergeActive,
    'real timer has not fired before 450ms',
  );
  await Future<void>.delayed(const Duration(milliseconds: 300));
  _expect(
    timerDwell.isMergeActive &&
        timerDwell.activeMergeTargetId == 'group_dev' &&
        timerDwell.activeTargetIsGroup &&
        timerChanges >= 2,
    'real timer activates merge after 450ms',
  );
  timerDwell.dispose();

  // 4. applyDockAppMergeToSettings (Pin + Pin, Pin + Group, Dissolve).
  const initial = DockSettings(
    pinned: <DockPin>[
      DockPin(id: 'kitty', appId: 'kitty.desktop', name: 'Kitty'),
      DockPin(id: 'firefox', appId: 'firefox.desktop', name: 'Firefox'),
      DockPin(id: 'code', appId: 'code.desktop', name: 'VS Code'),
    ],
  );

  final mergedGroupSettings = applyDockAppMergeToSettings(
    initial,
    dragged: initial.pinned[0], // Kitty
    targetId: 'firefox',
    customGroupName: 'Browsers & Term',
  );
  _expect(
    mergedGroupSettings.pinned.length == 1 &&
        mergedGroupSettings.pinned.single.id == 'code' &&
        mergedGroupSettings.appGroups.length == 1 &&
        mergedGroupSettings.appGroups.single.name == 'Browsers & Term' &&
        mergedGroupSettings.appGroups.single.appIds.length == 2,
    'pin + pin creates DockAppGroup and removes both merged standalone pins',
  );

  final createdGroup = mergedGroupSettings.appGroups.single;
  final appendedSettings = applyDockAppMergeToSettings(
    mergedGroupSettings,
    dragged: const DockPin(id: 'code', appId: 'code', name: 'VS Code'),
    targetId: createdGroup.id,
    targetIsGroup: true,
  );
  _expect(
    appendedSettings.pinned.isEmpty &&
        appendedSettings.appGroups.single.appIds.length == 3,
    'pin + existing group appends member cleanly',
  );

  // Re-merging same identity (code vs code.desktop) deduplicates cleanly.
  final dedupedSettings = applyDockAppMergeToSettings(
    appendedSettings,
    dragged: const DockPin(id: 'code_dup', appId: 'code.desktop', name: 'Code'),
    targetId: createdGroup.id,
    targetIsGroup: true,
  );
  _expect(
    dedupedSettings.appGroups.single.appIds.length == 3,
    'identity deduplication skips already-present code.desktop/code member',
  );

  final dissolved = dissolveDockAppGroupToPins(
    dedupedSettings,
    createdGroup.id,
    namesByAppId: const <String, String>{
      'firefox.desktop': 'Firefox',
      'kitty.desktop': 'Kitty',
      'code': 'VS Code',
    },
  );
  _expect(
    dissolved.appGroups.isEmpty &&
        dissolved.pinned.length == 3 &&
        dissolved.pinned.first.name == 'Firefox',
    'dissolveDockAppGroupToPins restores pins with names cleanly',
  );

  // 5. Cross-surface Dock widget & Launcher app payload mapping.
  _expect(
    mapDragPayloadToDockWidgetId(
          const ShellDragPayload(kind: ShellDragPayloadKind.barPart, id: 'clock'),
        ) ==
        'clock',
    'bar clock maps directly to embedded Dock widget',
  );
  _expect(
    mapDragPayloadToDockWidgetId(
          const ShellDragPayload(kind: ShellDragPayloadKind.barPart, id: 'spacer'),
        ) ==
        null &&
        mapDragPayloadToDockWidgetId(
              const ShellDragPayload(
                kind: ShellDragPayloadKind.barPart,
                id: 'spacer.fixed',
              ),
            ) ==
            null &&
        mapDragPayloadToDockWidgetId(
              const ShellDragPayload(
                kind: ShellDragPayloadKind.barPart,
                id: 'island',
              ),
            ) ==
            null,
    'structural bar parts are rejected from Dock embedding',
  );
  _expect(
    mapDragPayloadToDockWidgetId(
          const ShellDragPayload(kind: ShellDragPayloadKind.ccTile, id: 'sound'),
        ) ==
        'status.volume' &&
        mapDragPayloadToDockWidgetId(
              const ShellDragPayload(
                kind: ShellDragPayloadKind.ccTile,
                id: 'recording',
              ),
            ) ==
            'privacy' &&
        mapDragPayloadToDockWidgetId(
              const ShellDragPayload(kind: ShellDragPayloadKind.ccTile, id: 'wifi'),
            ) ==
            'status.wifi',
    'ccTile payloads normalize to Dock embedded widget IDs',
  );

  final pin = dockPinFromLauncherPayload(
    const ShellDragPayload(
      kind: ShellDragPayloadKind.launcherApp,
      id: 'org.wezfurlong.wezterm',
      label: 'WezTerm',
      extra: <String, Object?>{'appId': 'org.wezfurlong.wezterm.desktop'},
    ),
  );
  _expect(
    pin.id == 'org.wezfurlong.wezterm' &&
        pin.appId == 'org.wezfurlong.wezterm.desktop' &&
        pin.name == 'WezTerm',
    'dockPinFromLauncherPayload builds valid DockPin',
  );

  stdout.writeln('All Dock live edit merge tests passed.');
}
