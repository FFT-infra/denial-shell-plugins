import 'dart:io';

import 'package:denial_topbar/src/active_window.dart';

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

  stdout.writeln('All active window tests passed.');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
