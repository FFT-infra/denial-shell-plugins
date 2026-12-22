import 'dart:io';

import 'package:denial_topbar_ui/src/panels/fluent_taskbar_model.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('fluent_taskbar_model_test: $message');
}

void main() {
  final items = buildFluentTaskbarItems(
    pinnedAppIds: const <String>['firefox', 'code', 'org.gnome.Nautilus'],
    openWindows: const <FluentTaskbarWindowRef>[
      FluentTaskbarWindowRef(
        objectId: 10,
        appId: 'Code',
        title: 'project - VS Code',
        isActive: true,
      ),
      FluentTaskbarWindowRef(
        objectId: 11,
        appId: 'code',
        title: 'notes - VS Code',
      ),
      FluentTaskbarWindowRef(
        objectId: 20,
        appId: 'kitty',
        title: 'Terminal',
        wantsAttention: true,
      ),
    ],
    appLabels: const <String, String>{
      'firefox': 'Firefox',
      'code': 'Visual Studio Code',
      'org.gnome.nautilus': 'Files',
    },
  );

  _expect(items.length == 4, '3 pinned + 1 unpinned running app');
  _expect(
    items.map((e) => e.appId.toLowerCase()).toList().join(',') ==
        'firefox,code,org.gnome.nautilus,kitty',
    'pinned order preserved and unpinned running app appended',
  );

  final firefox = items[0];
  final code = items[1];
  final kitty = items[3];

  _expect(!firefox.isRunning && firefox.isPinned, 'firefox pinned not running');
  _expect(
    code.isRunning && code.isActive && code.windowCount == 2,
    'case-insensitive merge of 2 Code windows',
  );
  _expect(
    !kitty.isPinned && kitty.isRunning && kitty.wantsAttention,
    'unpinned running app propagates wantsAttention',
  );

  // Click semantics:
  // 1) Pinned not running -> launch
  _expect(
    resolveFluentTaskbarClick(firefox).kind == FluentTaskbarClickKind.launch,
    'not-running pinned app launches',
  );
  // 2) Multi-window active -> cycles to next window (id 11)
  final codeClick = resolveFluentTaskbarClick(code);
  _expect(
    codeClick.kind == FluentTaskbarClickKind.activate &&
        codeClick.targetWindowId == 11,
    'multi-window app cycles from active window 10 to window 11',
  );
  // 3) Single inactive window -> activate
  final kittyClick = resolveFluentTaskbarClick(kitty);
  _expect(
    kittyClick.kind == FluentTaskbarClickKind.activate &&
        kittyClick.targetWindowId == 20,
    'single inactive window activates',
  );
  // 4) Single active window -> minimize
  final singleActive = FluentTaskbarAppItem(
    appId: 'kitty',
    title: 'Terminal',
    isPinned: false,
    windows: const <FluentTaskbarWindowRef>[
      FluentTaskbarWindowRef(
        objectId: 20,
        appId: 'kitty',
        title: 'Terminal',
        isActive: true,
      ),
    ],
  );
  final minClick = resolveFluentTaskbarClick(singleActive);
  _expect(
    minClick.kind == FluentTaskbarClickKind.minimize &&
        minClick.targetWindowId == 20,
    'single active window minimizes on click',
  );

  // Pin/unpin mutations (case-insensitive):
  final unpinned = toggleFluentTaskbarPin(
    const <String>['firefox', 'code', 'kitty'],
    'CODE',
  );
  _expect(
    unpinned.join(',') == 'firefox,kitty',
    'toggleFluentTaskbarPin removes existing pin case-insensitively',
  );
  final repinned = toggleFluentTaskbarPin(unpinned, 'alacritty');
  _expect(
    repinned.join(',') == 'firefox,kitty,alacritty',
    'toggleFluentTaskbarPin appends new pin',
  );
  _expect(
    pinFluentTaskbarApp(repinned, 'KITTY').join(',') ==
        'firefox,kitty,alacritty',
    'pinFluentTaskbarApp is idempotent',
  );

  // Reordering pinned apps and dragging an unpinned app into pinned slots:
  final movedForward = reorderFluentTaskbarPins(
    const <String>['firefox', 'code', 'kitty'],
    'firefox',
    'kitty',
  );
  _expect(
    movedForward.join(',') == 'code,kitty,firefox',
    'reorder moves source forward to target slot',
  );
  final movedBack = reorderFluentTaskbarPins(
    const <String>['firefox', 'code', 'kitty'],
    'kitty',
    'firefox',
  );
  _expect(
    movedBack.join(',') == 'kitty,firefox,code',
    'reorder moves source backward to target slot',
  );
  final draggedUnpinned = reorderFluentTaskbarPins(
    const <String>['firefox', 'code'],
    'alacritty',
    'code',
  );
  _expect(
    draggedUnpinned.join(',') == 'firefox,alacritty,code',
    'dragging unpinned running app onto target slot pins and inserts it',
  );

  // Desktop file drop resolution:
  final dropResolved = resolveFluentTaskbarDesktopDropAppId(
    <Uri>[Uri.file('/usr/share/applications/org.gnome.Nautilus.desktop')],
    desktopPathToAppId: const <String, String>{
      '/usr/share/applications/org.gnome.Nautilus.desktop': 'org.gnome.Nautilus',
    },
  );
  _expect(
    dropResolved == 'org.gnome.Nautilus',
    'resolves dropped .desktop file via installed desktop path map',
  );
  final dropFallback = resolveFluentTaskbarDesktopDropAppId(
    <Uri>[Uri.file('/usr/share/applications/kitty.desktop')],
  );
  _expect(
    dropFallback == 'kitty',
    'falls back to .desktop filename stem when not in path map',
  );

  // Authentic Windows 11 IME badge formatting:
  _expect(
    formatFluentImeBadge('WE', zh: true) == '中' &&
        formatFluentImeBadge('WE', zh: false) == 'CHN',
    'Chinese IME maps to 中 / CHN',
  );
  _expect(
    formatFluentImeBadge('US', zh: true) == '英' &&
        formatFluentImeBadge('US', zh: false) == 'ENG',
    'English layout maps to 英 / ENG',
  );
  _expect(
    formatFluentImeBadge('JP', zh: true) == 'JP',
    'other layouts preserve short uppercase code',
  );

  // Stacked taskbar clock: 24-hour time plus regional short date.
  final clockZh = formatFluentTaskbarClock(
    DateTime(2026, 3, 7, 9, 5),
    zh: true,
  );
  _expect(
    clockZh.time == '09:05' && clockZh.date == '2026/3/7',
    'zh clock uses HH:mm and yyyy/M/d',
  );
  final clockEn = formatFluentTaskbarClock(
    DateTime(2026, 3, 7, 21, 45),
    zh: false,
  );
  _expect(
    clockEn.time == '21:45' && clockEn.date == '3/7/2026',
    'en clock uses HH:mm and M/d/yyyy',
  );
  final clockMidnight = formatFluentTaskbarClock(
    DateTime(2026, 12, 31, 0, 0),
    zh: false,
  );
  _expect(
    clockMidnight.time == '00:00' && clockMidnight.date == '12/31/2026',
    'clock pads midnight and keeps 24-hour time',
  );

  // Deduplication and merge across desktop:/ .desktop pinned IDs and Wayland appIds:
  final mergedDesktop = buildFluentTaskbarItems(
    pinnedAppIds: const <String>[
      'org.denialwm.Settings.desktop',
      'desktop:org.denialwm.Settings.desktop',
      'dev.noctalia.luciole.desktop',
      'desktop:dev.noctalia.luciole.desktop',
    ],
    openWindows: const <FluentTaskbarWindowRef>[
      FluentTaskbarWindowRef(
        objectId: 99,
        appId: 'org.denialwm.Settings',
        title: '设置',
        isActive: true,
      ),
    ],
  );
  _expect(
    mergedDesktop.length == 2 &&
        mergedDesktop[0].isPinned &&
        mergedDesktop[0].isActive &&
        mergedDesktop[0].windowCount == 1 &&
        mergedDesktop[1].isPinned &&
        !mergedDesktop[1].isRunning,
    'pinned .desktop / desktop: entries deduplicate and merge cleanly with running Wayland appId',
  );

  stdout.writeln('All fluent_taskbar_model_test cases passed.');
}
