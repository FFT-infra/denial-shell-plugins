import 'dart:io';

import 'package:denial_dock/src/dock_windows.dart';

void main() {
  final kept = DockWindows.onWorkspace<int>(
    [1, 2, 3, 4],
    idOf: (id) => id,
    workspaceById: {1: 1, 2: 2, 3: 1},
    workspace: 1,
  );
  _expect(kept.toString() == '[1, 3, 4]', 'workspace filter $kept');

  bool owns(String stream, String appId, String name) =>
      DockWindows.ownsStream(stream, appId: appId, name: name);
  _expect(owns('Firefox', 'firefox.desktop', 'Firefox Web Browser'), 'by id');
  _expect(owns('Google Chrome', 'google-chrome.desktop', 'Chrome'), 'spaces');
  _expect(owns('Chromium', 'org.chromium.Chromium', 'Web'), 'last segment');
  _expect(owns('mpv Media Player', 'mpv', 'mpv Media Player'), 'by name');
  _expect(!owns('Firefox', 'org.gnome.Nautilus', 'Files'), 'different app');
  _expect(!owns('  ', 'a', 'b'), 'unnamed stream');

  var minOrder = DockWindows.syncMinimizedWindowOrder(
    const [3, 1, 2],
    const [2, 1, 4],
  );
  _expect(
    minOrder.toString() == '[1, 2, 4]',
    'sync minimized order drops closed and appends new: $minOrder',
  );
  minOrder = DockWindows.moveMinimizedWindowId(minOrder, 4, -1);
  _expect(
    minOrder.toString() == '[1, 4, 2]',
    'move minimized window earlier: $minOrder',
  );
  minOrder = DockWindows.moveMinimizedWindowId(minOrder, 1, 1);
  _expect(
    minOrder.toString() == '[4, 1, 2]',
    'move minimized window later: $minOrder',
  );
  _expect(
    DockWindows.moveMinimizedWindowId(minOrder, 4, -1).toString() == '[4, 1, 2]',
    'clamps move at leading boundary',
  );

  final landscapeThumb = DockWindows.minimizedThumbnailSize(
    48,
    previewWidth: 1600,
    previewHeight: 1000,
  );
  _expect(
    (landscapeThumb.width - 48).abs() < 1e-6 &&
        (landscapeThumb.height - 30).abs() < 1e-6,
    'landscape minimized thumbnail fits inside 48x48 as 48x30: $landscapeThumb',
  );
  final portraitThumb = DockWindows.minimizedThumbnailSize(
    48,
    previewWidth: 600,
    previewHeight: 1000,
  );
  _expect(
    (portraitThumb.width - 28.8).abs() < 1e-6 &&
        (portraitThumb.height - 48).abs() < 1e-6,
    'portrait minimized thumbnail fits inside 48x48 as 28.8x48: $portraitThumb',
  );
  final extremeThumb = DockWindows.minimizedThumbnailSize(
    48,
    previewWidth: 4000,
    previewHeight: 400,
  );
  _expect(
    (extremeThumb.width - 48).abs() < 1e-6 &&
        (extremeThumb.height - 20).abs() < 1e-6,
    'extreme aspect minimized thumbnail clamps to 2.4: $extremeThumb',
  );
  final fallbackThumb = DockWindows.minimizedThumbnailSize(48);
  _expect(
    (fallbackThumb.width - 48).abs() < 1e-6 &&
        (fallbackThumb.height - 30).abs() < 1e-6,
    'zero-size fallback uses 16:10 inside 48x48: $fallbackThumb',
  );

  // Cross-workspace activation planning.
  final sameWs = DockWindows.planActivation(
    windowId: 10,
    minimized: false,
    targetWorkspace: 1,
    targetMonitor: 1,
    currentMonitor: 1,
    currentWorkspace: 1,
  );
  _expect(!sameWs.needsWorkspaceSwitch, 'same workspace activates directly');

  final otherWs = DockWindows.planActivation(
    windowId: 11,
    minimized: false,
    targetWorkspace: 3,
    targetMonitor: 1,
    currentMonitor: 1,
    currentWorkspace: 1,
  );
  _expect(
    otherWs.needsWorkspaceSwitch &&
        otherWs.switchMonitorId == 1 &&
        otherWs.switchWorkspaceId == 3,
    'unminimized window on another workspace switches workspace first',
  );

  final minOtherWs = DockWindows.planActivation(
    windowId: 12,
    minimized: true,
    targetWorkspace: 3,
    targetMonitor: 1,
    currentMonitor: 1,
    currentWorkspace: 1,
  );
  _expect(
    !minOtherWs.needsWorkspaceSwitch,
    'minimized window restores onto active workspace without switching first',
  );

  final otherMon = DockWindows.planActivation(
    windowId: 13,
    minimized: false,
    targetWorkspace: 1,
    targetMonitor: 2,
    currentMonitor: 1,
    currentWorkspace: 1,
  );
  _expect(
    otherMon.needsWorkspaceSwitch &&
        otherMon.switchMonitorId == 2 &&
        otherMon.switchWorkspaceId == 1,
    'window on another monitor targets that monitor',
  );

  final unknownWs = DockWindows.planActivation(
    windowId: 14,
    minimized: false,
    targetWorkspace: null,
    targetMonitor: null,
    currentMonitor: 1,
    currentWorkspace: 1,
  );
  _expect(
    !unknownWs.needsWorkspaceSwitch,
    'missing workspace placement activates directly',
  );

  stdout.writeln('All dock window tests passed.');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
