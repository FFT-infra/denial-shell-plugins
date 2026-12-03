import 'dart:io';

import 'package:denial_topbar_ui/src/active_window.dart';
import 'package:denial_topbar_ui/src/bar_settings.dart';

void main() {
  const activeWin = ActiveWindowCandidate(
    id: 1,
    appId: 'org.mozilla.firefox',
    title: 'Firefox',
    active: true,
    minimized: false,
  );
  const inactiveWin = ActiveWindowCandidate(
    id: 2,
    appId: 'org.gnome.Terminal',
    title: 'Terminal',
    active: false,
    minimized: false,
  );
  const minimizedActiveWin = ActiveWindowCandidate(
    id: 3,
    appId: 'org.kde.dolphin',
    title: 'Dolphin',
    active: true,
    minimized: true,
  );

  final picked = resolveActiveBarWindow(
    monitorWindows: const <ActiveWindowCandidate>[inactiveWin, activeWin],
    desktopVisible: false,
  );
  _expect(picked?.id == 1, 'active non-minimized window should be selected');

  _expect(
    resolveActiveBarWindow(
          monitorWindows: const <ActiveWindowCandidate>[activeWin],
          desktopVisible: true,
        ) ==
        null,
    'desktopVisible=true clears active app back to null',
  );

  _expect(
    resolveActiveBarWindow(
          monitorWindows: const <ActiveWindowCandidate>[minimizedActiveWin],
          desktopVisible: false,
        ) ==
        null,
    'minimized window is never treated as active',
  );

  _expect(
    resolveActiveBarWindow(
          monitorWindows: const <ActiveWindowCandidate>[],
          desktopVisible: false,
        ) ==
        null,
    'empty monitor/workspace returns null',
  );

  _expect(
    resolveActiveBarWindow(
          monitorWindows: const <ActiveWindowCandidate>[inactiveWin],
          desktopVisible: false,
        ) ==
        null,
    'multiple inactive windows return null',
  );

  final mixed = resolveActiveBarWindow(
    monitorWindows: const <ActiveWindowCandidate>[
      minimizedActiveWin,
      inactiveWin,
      activeWin,
    ],
    desktopVisible: false,
  );
  _expect(
    mixed?.id == 1,
    'skips minimized windows and selects visible active window',
  );

  // Structural equality for ActiveWindowCandidate (keeps .select() rebuild-free
  // when window geometry updates without title/focus changes).
  const activeWinCopy = ActiveWindowCandidate(
    id: 1,
    appId: 'org.mozilla.firefox',
    title: 'Firefox',
    active: true,
    minimized: false,
  );
  const activeWinRenamed = ActiveWindowCandidate(
    id: 1,
    appId: 'org.mozilla.firefox',
    title: 'New Tab - Firefox',
    active: true,
    minimized: false,
  );
  _expect(
    activeWin == activeWinCopy &&
        activeWin.hashCode == activeWinCopy.hashCode &&
        activeWin != activeWinRenamed,
    'ActiveWindowCandidate equality compares all identity fields cleanly',
  );

  // Pure evaluateBarAutoHide SSOT tests across all 5 BarAutoHideMode values.
  const barStrip = BarAutoHideRect(left: 0, top: 0, right: 1524, bottom: 32);
  const safeWindowA = BarAutoHideWindow(
    id: 10,
    isUserApp: true,
    minimized: false,
    maximized: false,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
    geometry: BarAutoHideRect(left: 100, top: 64, right: 800, bottom: 600),
  );
  const safeWindowDragged = BarAutoHideWindow(
    id: 10,
    isUserApp: true,
    minimized: false,
    maximized: false,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
    geometry: BarAutoHideRect(left: 101, top: 65, right: 801, bottom: 601),
  );
  const overlappingWindow = BarAutoHideWindow(
    id: 11,
    isUserApp: true,
    minimized: false,
    maximized: false,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
    geometry: BarAutoHideRect(left: 100, top: 10, right: 700, bottom: 500),
  );
  const maximizedOtherWs = BarAutoHideWindow(
    id: 12,
    isUserApp: true,
    minimized: false,
    maximized: true,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 2,
  );
  const maximizedMinimized = BarAutoHideWindow(
    id: 13,
    isUserApp: true,
    minimized: true,
    maximized: true,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
  );
  const maximizedActive = BarAutoHideWindow(
    id: 14,
    isUserApp: true,
    minimized: false,
    maximized: true,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
  );
  const nonUserOverlap = BarAutoHideWindow(
    id: 15,
    isUserApp: false,
    minimized: false,
    maximized: true,
    fullscreen: false,
    monitorId: 1,
    workspaceId: 1,
  );

  _expect(
    !evaluateBarAutoHide(
      mode: BarAutoHideMode.never,
      windows: const [overlappingWindow, maximizedActive],
      activeWindowId: 14,
      monitorId: 1,
      activeWorkspace: 1,
      barRect: barStrip,
    ),
    'BarAutoHideMode.never never auto-hides',
  );
  _expect(
    evaluateBarAutoHide(
      mode: BarAutoHideMode.always,
      windows: const [],
      activeWindowId: null,
      monitorId: 1,
      activeWorkspace: 1,
      barRect: barStrip,
    ),
    'BarAutoHideMode.always always auto-hides even with no windows',
  );
  _expect(
    !evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeAll,
          windows: const [safeWindowA],
          activeWindowId: 10,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ) &&
        !evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeAll,
          windows: const [safeWindowDragged],
          activeWindowId: 10,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ),
    '1px window drag outside bar keeps auto-hide false (zero rebuild churn)',
  );
  _expect(
    !evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeActive,
          windows: const [safeWindowA, overlappingWindow],
          activeWindowId: 10,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ) &&
        evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeActive,
          windows: const [safeWindowA, overlappingWindow],
          activeWindowId: 11,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ),
    'dodgeActive hides only when the focused window overlaps the bar',
  );
  _expect(
    !evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeMaximized,
          windows: const [
            overlappingWindow,
            maximizedOtherWs,
            maximizedMinimized,
            nonUserOverlap,
          ],
          activeWindowId: 11,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ) &&
        evaluateBarAutoHide(
          mode: BarAutoHideMode.dodgeMaximized,
          windows: const [overlappingWindow, maximizedActive],
          activeWindowId: 11,
          monitorId: 1,
          activeWorkspace: 1,
          barRect: barStrip,
        ),
    'dodgeMaximized ignores non-maximized/minimized/off-ws/system windows',
  );
  _expect(
    evaluateBarAutoHide(
      mode: BarAutoHideMode.dodgeAll,
      windows: const [safeWindowA, overlappingWindow],
      activeWindowId: 10,
      monitorId: 1,
      activeWorkspace: 1,
      barRect: barStrip,
    ),
    'dodgeAll hides when any visible user window on monitor/workspace overlaps',
  );

  // 1,000-frame 1px drag selector simulation: dragging a window in safe space
  // must emit 0 active-candidate diffs and 0 auto-hide bool flips; entering and
  // leaving the bar strip emits exactly 1 flip each way.
  ActiveWindowCandidate? prevCandidate = resolveActiveBarWindow(
    monitorWindows: const <ActiveWindowCandidate>[activeWin],
    desktopVisible: false,
  );
  var prevHidden = evaluateBarAutoHide(
    mode: BarAutoHideMode.dodgeAll,
    windows: const [safeWindowA],
    activeWindowId: 10,
    monitorId: 1,
    activeWorkspace: 1,
    barRect: barStrip,
  );
  var candidateDiffs = 0;
  var hideFlips = 0;
  for (var frame = 0; frame < 1000; frame++) {
    final nextCandidate = resolveActiveBarWindow(
      monitorWindows: const <ActiveWindowCandidate>[
        ActiveWindowCandidate(
          id: 1,
          appId: 'org.mozilla.firefox',
          title: 'Firefox',
          active: true,
          minimized: false,
        ),
      ],
      desktopVisible: false,
    );
    if (nextCandidate != prevCandidate) candidateDiffs++;
    prevCandidate = nextCandidate;

    final movedWin = BarAutoHideWindow(
      id: 10,
      isUserApp: true,
      minimized: false,
      maximized: false,
      fullscreen: false,
      monitorId: 1,
      workspaceId: 1,
      geometry: BarAutoHideRect(
        left: 100.0 + (frame % 200),
        top: 64.0 + (frame % 150),
        right: 800.0 + (frame % 200),
        bottom: 600.0 + (frame % 150),
      ),
    );
    final nextHidden = evaluateBarAutoHide(
      mode: BarAutoHideMode.dodgeAll,
      windows: <BarAutoHideWindow>[movedWin],
      activeWindowId: 10,
      monitorId: 1,
      activeWorkspace: 1,
      barRect: barStrip,
    );
    if (nextHidden != prevHidden) hideFlips++;
    prevHidden = nextHidden;
  }
  _expect(
    candidateDiffs == 0 && hideFlips == 0 && !prevHidden,
    '1,000-frame safe-zone drag produces 0 topbar candidate or hide rebuilds',
  );

  for (var frame = 0; frame < 50; frame++) {
    final insideWin = BarAutoHideWindow(
      id: 10,
      isUserApp: true,
      minimized: false,
      maximized: false,
      fullscreen: false,
      monitorId: 1,
      workspaceId: 1,
      geometry: BarAutoHideRect(
        left: 100.0 + frame,
        top: 8.0,
        right: 700.0 + frame,
        bottom: 500.0,
      ),
    );
    final nextHidden = evaluateBarAutoHide(
      mode: BarAutoHideMode.dodgeAll,
      windows: <BarAutoHideWindow>[insideWin],
      activeWindowId: 10,
      monitorId: 1,
      activeWorkspace: 1,
      barRect: barStrip,
    );
    if (nextHidden != prevHidden) hideFlips++;
    prevHidden = nextHidden;
  }
  final exitedHidden = evaluateBarAutoHide(
    mode: BarAutoHideMode.dodgeAll,
    windows: const [safeWindowA],
    activeWindowId: 10,
    monitorId: 1,
    activeWorkspace: 1,
    barRect: barStrip,
  );
  if (exitedHidden != prevHidden) hideFlips++;
  _expect(
    hideFlips == 2 && !exitedHidden,
    'entering bar strip and exiting bar strip emit 1 flip each ($hideFlips)',
  );

  stdout.writeln('All active window tests passed.');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
