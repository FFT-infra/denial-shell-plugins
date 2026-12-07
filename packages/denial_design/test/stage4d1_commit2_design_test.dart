import 'dart:io';

import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_design/kit_output_target.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('stage4d1_commit2_design_test failed: $message');
  }
}

void _testDesktopWidgetAutoHeightAndHistory() {
  // 1. Auto-height serialization omits 'height' key
  const geo = KitDesktopSurfaceGeo(
    xNorm: 0.25,
    yNorm: 0.35,
    width: 300,
    height: null,
  );
  final json = geo.toJson();
  _expect(!json.containsKey('height'), 'Auto-height geo must omit height key');
  final decoded = KitDesktopSurfaceGeo.fromJson(json);
  _expect(
    decoded != null && decoded.width == 300 && decoded.height == null,
    'Round-trip auto-height must stay null',
  );

  // 2. Dragging an auto-height widget NEVER truncates to 140px
  final afterDrag = resolveCommittedDesktopWidgetHeight(
    currentExplicitHeight: null,
    resizedByUser: false,
    measuredHeight: 280.0,
    maxHeight: 1080.0,
  );
  _expect(afterDrag == null, 'Dragging auto-height widget must preserve null');

  // 3. Resizing an auto-height widget initializes from real measured RenderBox height
  final afterResize = resolveCommittedDesktopWidgetHeight(
    currentExplicitHeight: null,
    resizedByUser: true,
    measuredHeight: 284.0,
    maxHeight: 1080.0,
  );
  _expect(
    afterResize == 284.0,
    'Resizing auto-height widget must use measuredHeight (284), got $afterResize',
  );

  // 4. Desktop widget add/move/remove integrates cleanly into KitDesktopEditHistory
  final base = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'side': 'top'},
    dockLayout: const <String, Object?>{'position': 'bottom'},
    desktopWidgets: const <Map<String, Object?>>[],
    desktopGeo: const <String, Object?>{},
  );
  final history = KitDesktopEditHistory(base);

  const weatherItem = KitDesktopWidgetItem(
    id: 'weather_1',
    kind: KitDesktopWidgetKind.weather,
    title: 'Weather',
  );
  final addedSnap = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'side': 'top'},
    dockLayout: const <String, Object?>{'position': 'bottom'},
    desktopWidgets: <Map<String, Object?>>[weatherItem.toJson()],
    desktopGeo: const <String, Object?>{},
  );
  history.record(addedSnap);
  _expect(history.canUndo && history.current.desktopWidgets.length == 1,
      'History should record desktop widget addition');

  final movedSnap = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'side': 'top'},
    dockLayout: const <String, Object?>{'position': 'bottom'},
    desktopWidgets: <Map<String, Object?>>[weatherItem.toJson()],
    desktopGeo: <String, Object?>{
      'DP-1': <String, Object?>{
        weatherItem.surfaceId: geo.toJson(),
      },
    },
  );
  history.record(movedSnap);
  _expect(history.current.desktopGeo.containsKey('DP-1'),
      'History should record desktop widget move');

  final undoneMove = history.undo();
  _expect(
    undoneMove != null &&
        undoneMove.desktopGeo.isEmpty &&
        undoneMove.desktopWidgets.length == 1,
    'Undo should revert desktop move while keeping added widget',
  );
  final undoneAdd = history.undo();
  _expect(
    undoneAdd != null && undoneAdd.desktopWidgets.isEmpty,
    'Second undo should remove added desktop widget',
  );
  final redoneAdd = history.redo();
  _expect(
    redoneAdd != null && redoneAdd.desktopWidgets.length == 1,
    'Redo should restore added desktop widget',
  );
}

void _testMultiMonitorOutputTargeting() {
  // 1. Focus-aware routing on dual monitor setup
  final targetFocused = resolveTargetOutputMonitorId(
    focusedMonitorId: 2,
    mainMonitorId: 1,
    availableMonitorIds: const <int>[1, 2],
  );
  _expect(targetFocused == 2, 'Should route to focused monitor 2');

  _expect(
    !isTargetOutputActive(
      outputMonitorId: 1,
      isMainOutput: true,
      focusedMonitorId: 2,
      availableMonitorIds: const <int>[1, 2],
    ),
    'Main monitor 1 should yield overlay while monitor 2 is focused',
  );
  _expect(
    isTargetOutputActive(
      outputMonitorId: 2,
      isMainOutput: false,
      focusedMonitorId: 2,
      availableMonitorIds: const <int>[1, 2],
    ),
    'Focused monitor 2 should host active overlay',
  );

  // 2. Single-monitor fallback preserves main output behavior identically
  _expect(
    isTargetOutputActive(
      outputMonitorId: 1,
      isMainOutput: true,
      focusedMonitorId: null,
      availableMonitorIds: const <int>[1],
    ),
    'Single-monitor main output must remain active',
  );

  // 3. Per-monitor panel tracker keeps global compatibility
  final tracker = KitOutputPanelTracker();
  tracker.setOpen('controlcenter', monitorId: 2);
  _expect(
    tracker.activePanelId == 'controlcenter' &&
        tracker.activeMonitorId == 2 &&
        tracker.panelForMonitor(2) == 'controlcenter' &&
        tracker.panelForMonitor(1) == null,
    'Per-monitor panel tracker mismatch',
  );
  tracker.clear(panelId: 'controlcenter', monitorId: 2);
  _expect(
    tracker.activePanelId == null && tracker.panelForMonitor(2) == null,
    'Clearing monitor panel should reset tracker cleanly',
  );
}

void main() {
  _testDesktopWidgetAutoHeightAndHistory();
  _testMultiMonitorOutputTargeting();
  stdout.writeln('stage4d1_commit2_design_test passed');
}
