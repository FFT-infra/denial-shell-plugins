import 'package:denial_dock_ui/src/dock_attention_bridge.dart';
import 'package:denial_dock_ui/src/dock_drop_logic.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';
import 'package:denial_services/launcher_entry.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void _expectListEquals(List<String> actual, List<String> expected, String label) {
  if (actual.length != expected.length) {
    throw StateError('FAIL ($label): expected $expected, got $actual');
  }
  for (var i = 0; i < actual.length; i++) {
    if (actual[i] != expected[i]) {
      throw StateError('FAIL ($label[$i]): expected ${expected[i]}, got ${actual[i]}');
    }
  }
}

void main() {
  // 1. text/uri-list parsing: comments, spaces, localhost, non-local guard, dedup.
  const rawUriList = '''
# Dragged from file manager
file:///home/user/My%20Docs/report%20final.pdf
file://localhost/home/user/notes.txt
file://remote-host/share/secret.txt
https://example.com/guide
mailto:someone@example.com
file:///home/user/My%20Docs/report%20final.pdf
/home/user/plain%20path.md
''';
  final parsed = DockDropUriParser.parsePayload(rawUriList);
  final localPaths = DockDropUriParser.extractLocalFilePaths(parsed);
  _expectListEquals(
    localPaths,
    const <String>[
      '/home/user/My Docs/report final.pdf',
      '/home/user/notes.txt',
      '/home/user/plain%20path.md',
    ],
    'extractLocalFilePaths',
  );

  final openable = DockDropUriParser.extractOpenableTargets(parsed);
  _expectListEquals(
    openable,
    const <String>[
      '/home/user/My Docs/report final.pdf',
      '/home/user/notes.txt',
      'https://example.com/guide',
      '/home/user/plain%20path.md',
    ],
    'extractOpenableTargets',
  );

  // Guard malformed / non-file URIs safely without throwing.
  _expect(
    DockDropUriParser.tryLocalFilePath(Uri.parse('https://example.com/a')) ==
        null,
    'https URI must not convert to local file path',
  );
  _expect(
    DockDropUriParser.tryLocalFilePath(Uri.parse('file://otherhost/tmp/x')) ==
        null,
    'remote file:// authority must be rejected safely',
  );

  // 2. .desktop Exec= placeholder expansion (%U, %F, %u, %f, quotes, stripping).
  final multiF = DockDropExecResolver.expandExecInvocations(
    'code --reuse-window %i %c %k "%F"',
    const <String>['/home/user/a.dart', '/home/user/my file.dart'],
  );
  _expect(multiF.length == 1, '%F should produce a single invocation');
  _expectListEquals(
    multiF.first,
    const <String>[
      'code',
      '--reuse-window',
      '/home/user/a.dart',
      '/home/user/my file.dart',
    ],
    'expand %F with stripped codes',
  );

  final multiU = DockDropExecResolver.expandExecInvocations(
    'firefox --new-tab %U',
    const <String>['/home/user/my doc.html', 'https://example.com'],
  );
  _expect(multiU.length == 1, '%U should produce a single invocation');
  _expectListEquals(
    multiU.first,
    const <String>[
      'firefox',
      '--new-tab',
      'file:///home/user/my%20doc.html',
      'https://example.com',
    ],
    'expand %U preserving https URLs',
  );

  final singleF = DockDropExecResolver.expandExecInvocations(
    '"/opt/My App/editor" --flag="hello world" %f',
    const <String>['/home/user/one.txt', '/home/user/two.txt'],
  );
  _expect(singleF.length == 2, '%f with 2 files should produce 2 invocations');
  _expectListEquals(
    singleF[0],
    const <String>['/opt/My App/editor', '--flag=hello world', '/home/user/one.txt'],
    'expand %f first invocation',
  );
  _expectListEquals(
    singleF[1],
    const <String>['/opt/My App/editor', '--flag=hello world', '/home/user/two.txt'],
    'expand %f second invocation',
  );

  final singleU = DockDropExecResolver.expandExecInvocations(
    'viewer --zoom 100%% %u',
    const <String>['/home/user/pic 1.png'],
  );
  _expectListEquals(
    singleU.first,
    const <String>['viewer', '--zoom', '100%', 'file:///home/user/pic%201.png'],
    'expand %u with %% unescape',
  );

  final noPlaceholder = DockDropExecResolver.expandExecInvocations(
    'mpv --no-terminal',
    const <String>['/home/user/clip.mp4'],
  );
  _expectListEquals(
    noPlaceholder.first,
    const <String>['mpv', '--no-terminal', '/home/user/clip.mp4'],
    'append targets when Exec has no placeholder',
  );

  // 3. Folder & file pin deduplication via DockPinDropPlanner.
  final existingFolders = const <DockFolder>[
    DockFolder(path: '/home/user/Downloads', label: 'Downloads'),
  ];
  final existingFiles = const <DockFile>[
    DockFile(path: '/home/user/todo.md', label: 'todo.md'),
  ];
  final dirs = const <String>{
    '/home/user/Downloads',
    '/home/user/Projects',
  };
  final files = const <String>{
    '/home/user/todo.md',
    '/home/user/notes.txt',
  };
  final plan = DockPinDropPlanner.planPins(
    paths: const <String>[
      '/home/user/Downloads/',
      '/home/user/Projects/',
      '/home/user/Projects',
      '/home/user/todo.md',
      '/home/user/notes.txt',
      '/home/user/notes.txt',
      '/home/user/missing.txt',
    ],
    existingFolders: existingFolders,
    existingFiles: existingFiles,
    isDirectory: dirs.contains,
    exists: (p) => dirs.contains(p) || files.contains(p),
    labelFor: (p) => folderLabel(p, home: '/home/user'),
  );
  _expect(plan.foldersToAdd.length == 1, 'exactly 1 new folder should be planned');
  _expect(
    plan.foldersToAdd.first.path == '/home/user/Projects',
    'folder path should be normalized',
  );
  _expect(plan.filesToAdd.length == 1, 'exactly 1 new file should be planned');
  _expect(
    plan.filesToAdd.first.path == '/home/user/notes.txt',
    'new file path should match',
  );
  _expect(
    plan.skippedDuplicates == 4,
    '4 duplicate entries (existing + intra-batch) should be skipped, got ${plan.skippedDuplicates}',
  );

  // 4. Native wantsAttention + Unity DBus merge & workspace urgency.
  final urgentApps = DockAttentionBridge.collectAttentionAppIds(const [
    (appId: 'org.telegram.desktop', wantsAttention: true, active: false),
    (appId: 'firefox', wantsAttention: true, active: true),
    (appId: 'code', wantsAttention: false, active: false),
  ]);
  _expect(
    urgentApps.contains(appIdentity('org.telegram.desktop')),
    'unfocused wantsAttention window should be collected',
  );
  _expect(
    !urgentApps.contains(appIdentity('firefox')),
    'focused window should clear attention',
  );

  _expect(
    DockAttentionBridge.appWantsAttention(
      appId: 'discord',
      entryWindows: const [(wantsAttention: true, active: false)],
    ),
    'direct entry window wantsAttention triggers attention',
  );
  _expect(
    !DockAttentionBridge.appWantsAttention(
      appId: 'discord',
      entryWindows: const [(wantsAttention: true, active: true)],
    ),
    'focused entry window clears native wantsAttention',
  );
  _expect(
    DockAttentionBridge.appWantsAttention(
      appId: 'slack',
      entryWindows: const [],
      launcherEntry: const LauncherEntry(urgent: true),
    ),
    'Unity DBus LauncherEntry.urgent triggers attention',
  );
  _expect(
    DockAttentionBridge.appWantsAttention(
      appId: 'org.telegram.desktop',
      entryWindows: const [],
      globalAttentionAppIds: urgentApps,
    ),
    'cross-workspace globalAttentionAppIds triggers attention',
  );

  final urgentWs = DockAttentionBridge.collectUrgentWorkspaces(
    const [
      (monitorId: 1, workspaceId: 3, wantsAttention: true, active: false),
      (monitorId: 1, workspaceId: 1, wantsAttention: true, active: true),
      (monitorId: 1, workspaceId: 2, wantsAttention: true, active: false),
      (monitorId: 2, workspaceId: 4, wantsAttention: true, active: false),
    ],
    monitorId: 1,
  );
  _expect(
    urgentWs.length == 2 && urgentWs[0] == 2 && urgentWs[1] == 3,
    'collectUrgentWorkspaces should return sorted unfocused urgent spaces on monitor 1, got $urgentWs',
  );

  _expect(
    DockAttentionBridge.resolvePresentation(
          attention: true,
          isTaskbarBar: true,
          preferredStyle: DockAttentionStyle.bounce,
        ) ==
        DockAttentionPresentation.taskbarAmber,
    'bar-shape taskbar should use taskbarAmber presentation',
  );
  _expect(
    DockAttentionBridge.resolvePresentation(
          attention: true,
          isTaskbarBar: false,
          preferredStyle: DockAttentionStyle.bounce,
        ) ==
        DockAttentionPresentation.bounce,
    'floating dock should use preferred bounce presentation',
  );
  _expect(
    DockAttentionBridge.resolvePresentation(
          attention: false,
          isTaskbarBar: true,
          preferredStyle: DockAttentionStyle.bounce,
        ) ==
        DockAttentionPresentation.none,
    'no attention means presentation none',
  );

  // 5. Toast copy sanity (zero middle dots).
  for (final copy in <String>[
    DockDropCopy.openedWithApp(appName: 'VS Code', count: 2, zh: true),
    DockDropCopy.openedWithApp(appName: 'VS Code', count: 2, zh: false),
    DockDropCopy.movedToTrash(count: 3, zh: true),
    DockDropCopy.movedToTrash(count: 1, zh: false),
    DockDropCopy.pinnedItems(folders: 1, files: 0, zh: true),
    DockDropCopy.pinnedItems(folders: 0, files: 2, zh: false),
  ]) {
    _expect(copy.isNotEmpty, 'toast copy must not be empty');
    _expect(!copy.contains('\u00B7'), 'toast copy must never contain middle dot');
  }

  print('PASS: phase_a_drop_and_attention_test');
}
