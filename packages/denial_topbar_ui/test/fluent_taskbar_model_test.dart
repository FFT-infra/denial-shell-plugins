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
        title: 'denial-plugin - VS Code',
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

  stdout.writeln('All fluent_taskbar_model_test cases passed.');
}
