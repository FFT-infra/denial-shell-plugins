import 'dart:io';
import 'dart:typed_data';

import 'package:denial_services/desktop_file_actions.dart';
import 'package:denial_services/desktop_open_with.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('desktop_open_with_test failed: $what');
}

Future<void> main() async {
  // 1. Parses a desktop entry with localized name, icon and MIME types.
  const entry = '''
[Desktop Entry]
Type=Application
Name=Image Viewer
Name[zh_CN]=图片查看器
Icon=org.example.Viewer
MimeType=image/png;image/jpeg;
NoDisplay=false
Actions=new-window;slideshow;

[Desktop Action new-window]
Name=New Window
Exec=viewer --new-window %U

[Desktop Action slideshow]
Name[zh_CN]=幻灯片
Exec=viewer --slideshow %F

[Desktop Action orphan]
Name=Not Declared
Exec=viewer --orphan
''';
  final app = parseDesktopAppEntry(
    entry,
    desktopId: 'org.example.Viewer.desktop',
    path: '/usr/share/applications/org.example.Viewer.desktop',
  );
  _expect(app != null, 'parses desktop entry');
  _expect(app!.name == 'Image Viewer', 'keeps default Name');
  _expect(app.displayName(zh: true) == '图片查看器', 'uses zh_CN name');
  _expect(app.icon == 'org.example.Viewer', 'reads Icon');
  _expect(
    app.mimeTypes.length == 2 && app.mimeTypes.first == 'image/png',
    'splits MimeType list',
  );

  // 2. Only actions listed in Actions= are exposed, in declared order.
  final actions = parseDesktopActions(entry);
  _expect(actions.length == 2, 'exposes only declared actions');
  _expect(actions.first.id == 'new-window', 'preserves Actions= order');
  _expect(
    actions.last.displayName(zh: true) == '幻灯片',
    'localizes action names',
  );

  // 3. Field codes expand the way the spec requires.
  final argv = buildDesktopExecArgv(
    'app --flag %f --all %F --icon %i --name %c %% done',
    paths: <String>['/tmp/a.txt', '/tmp/b.txt'],
    icon: 'app-icon',
    name: 'App',
  );
  _expect(argv[0] == 'app', 'keeps program');
  _expect(argv.contains('/tmp/a.txt'), 'expands %f');
  _expect(
    argv.where((a) => a == '/tmp/b.txt').length == 1,
    'expands %F once per file',
  );
  _expect(
    argv.contains('--icon') && argv.contains('app-icon'),
    'expands %i into --icon pair',
  );
  _expect(argv.contains('App'), 'expands %c');
  _expect(argv.last == '%' || argv.contains('%'), 'expands %%');
  final dropped = buildDesktopExecArgv('app %k %d %D %n %N %v %m');
  _expect(dropped.length == 1 && dropped.first == 'app', 'drops %k style codes');
  final noPaths = buildDesktopExecArgv('app %f');
  _expect(noPaths.length == 1, 'drops %f when nothing is selected');

  // 3b. Quoted Exec= paths with spaces and escaped quotes.
  final quoted = buildDesktopExecArgv(
    r'"/opt/My App/bin/viewer" --title="Hello \"World\"" --file=%f %U',
    paths: <String>['/tmp/my file.png', '/tmp/two.png'],
  );
  _expect(
    quoted.length == 5 &&
        quoted[0] == '/opt/My App/bin/viewer' &&
        quoted[1] == '--title=Hello "World"' &&
        quoted[2] == '--file=/tmp/my file.png' &&
        quoted[3] == '/tmp/my file.png' &&
        quoted[4] == '/tmp/two.png',
    'parses quoted Exec= paths and escaped quotes',
  );

  // 4. mimeapps.list default resolution prefers [Default Applications].
  const mimeapps = '''
[Default Applications]
image/png=org.example.Viewer.desktop;
text/plain=org.example.Editor.desktop

[Added Associations]
image/png=org.example.Other.desktop;
''';
  _expect(
    parseMimeappsDefault(mimeapps, 'image/png') == 'org.example.Viewer.desktop',
    'reads default handler',
  );
  _expect(
    parseMimeappsDefault(mimeapps, 'text/plain') == 'org.example.Editor.desktop',
    'reads second default handler',
  );
  _expect(
    parseMimeappsDefault(mimeapps, 'video/mp4') == null,
    'returns null for unlisted MIME',
  );

  // 4b. Subclasses, Added/Removed associations, and mimeapps default upsert.
  const subclassesText = '''
text/x-python text/plain
application/json text/plain
text/plain application/octet-stream
''';
  final subs = parseMimeSubclasses(subclassesText);
  _expect(
    subs['text/x-python']?.contains('text/plain') == true,
    'parses Freedesktop mime subclasses',
  );
  const fullMimeapps = '''
[Default Applications]
text/x-python=code.desktop;

[Added Associations]
text/x-python=extra.desktop;

[Removed Associations]
text/x-python=hidden-by-user.desktop;
''';
  final assoc = parseMimeappsAssociations(fullMimeapps, 'text/x-python');
  _expect(assoc.defaultId == 'code.desktop', 'reads defaultId');
  _expect(assoc.added.contains('extra.desktop'), 'reads Added Associations');
  _expect(
    assoc.removed.contains('hidden-by-user.desktop'),
    'reads Removed Associations',
  );
  final index = DesktopAppIndex()
    ..seedForTest(
      apps: const <DesktopAppEntry>[
        DesktopAppEntry(
          desktopId: 'code.desktop',
          path: '/usr/share/applications/code.desktop',
          name: 'VS Code',
          zhName: 'VS Code',
          mimeTypes: <String>['text/plain'],
        ),
        DesktopAppEntry(
          desktopId: 'gedit.desktop',
          path: '/usr/share/applications/gedit.desktop',
          name: 'Text Editor',
          zhName: '文本编辑器',
          mimeTypes: <String>['text/plain'],
        ),
        DesktopAppEntry(
          desktopId: 'extra.desktop',
          path: '/usr/share/applications/extra.desktop',
          name: 'Extra IDE',
          zhName: 'Extra IDE',
        ),
        DesktopAppEntry(
          desktopId: 'hidden-by-user.desktop',
          path: '/usr/share/applications/hidden-by-user.desktop',
          name: 'Removed Editor',
          zhName: 'Removed Editor',
          mimeTypes: <String>['text/x-python'],
        ),
      ],
      subclasses: subs,
    );
  final resolvedApps = index.appsForMime(
    'text/x-python',
    defaultDesktopId: assoc.defaultId,
    addedDesktopIds: assoc.added,
    removedDesktopIds: assoc.removed,
  );
  _expect(
    resolvedApps.length == 3 &&
        resolvedApps[0].desktopId == 'code.desktop' &&
        resolvedApps[1].desktopId == 'extra.desktop' &&
        resolvedApps[2].desktopId == 'gedit.desktop',
    'orders default -> added -> parent-subclass while excluding removed',
  );
  final upserted = upsertMimeappsDefault(
    fullMimeapps,
    'image/png',
    'viewer.desktop',
  );
  _expect(
    parseMimeappsDefault(upserted, 'image/png') == 'viewer.desktop' &&
        parseMimeappsDefault(upserted, 'text/x-python') == 'code.desktop',
    'upserts new mime default without clobbering existing entries',
  );

  // 5. Archive helpers classify compound extensions correctly.
  _expect(archiveExtensionOf('a.tar.gz') == 'tar.gz', 'detects tar.gz');
  _expect(archiveStemOf('a.tar.gz') == 'a', 'strips tar.gz');
  _expect(archiveExtensionOf('a.zip') == 'zip', 'detects zip');
  _expect(archiveExtensionOf('a.txt') == null, 'rejects non-archive');

  // 6. Tags round-trip through user.xdg.tags syntax.
  _expect(
    parseXdgTags('red; blue,red;;') .join(',') == 'red,blue',
    'parses and de-dupes tags',
  );
  _expect(encodeXdgTags(<String>['red', 'blue']) == 'red;blue', 'encodes tags');
  _expect(
    desktopTagById('purple')?.colorArgb == 0xFFBF5AF2,
    'resolves tag swatch',
  );

  _tagDumpTests();

  // 7. KDE Connect device listing parsing.
  final devices = parseKdeConnectDevices('abc123 Phone\n\ndef456 Tablet\n');
  _expect(devices.length == 2, 'parses paired devices');
  _expect(devices.first.name == 'Phone', 'keeps device name');

  // 8. Real filesystem round-trip for alias, single-stream gz, zip & failure cleanup.
  await _filesystemActionTests();
}

// ── getfattr dump parsing ────────────────────────────────────────────────────
void _tagDumpTests() {
  // `\346\226\260\345\273\272` is UTF-8 for `新建`.
  const dump = r'''
# file: /tmp/denial_user/Desktop/notes.md
user.xdg.tags="red;blue"

# file: tmp/denial_user/Desktop/\346\226\260\345\273\272\040\346\226\207\346\241\243.md
user.xdg.tags="green;orange"

# file: /tmp/denial_user/Desktop/work.md
user.xdg.tags=0scmVkO+W3peS9nA==

# file: /tmp/denial_user/Desktop/plain.txt
''';
  final parsed = parseGetfattrDump(dump);
  _expect(parsed.length == 3, 'parses only tagged files');
  _expect(
    parsed['/tmp/denial_user/Desktop/notes.md']?.join(',') == 'red,blue',
    'keeps absolute path header',
  );
  _expect(
    parsed['/tmp/denial_user/Desktop/新建 文档.md']?.join(',') == 'green,orange',
    'decodes getfattr octal escapes for CJK filenames and spaces',
  );
  _expect(
    parsed['/tmp/denial_user/Desktop/work.md']?.join(',') == 'red,工作',
    'decodes getfattr 0s base64 encoding for CJK custom tag values',
  );
  _expect(
    parseGetfattrDump('').isEmpty,
    'empty dump yields no tags',
  );
}

Future<void> _filesystemActionTests() async {
  final tmp = await Directory.systemTemp.createTemp('denial_actions_test_');
  try {
    final sample = File('${tmp.path}/hello.txt');
    await sample.writeAsString('hello denial');

    // Alias respects language flag.
    final aliasEn = await makeAlias(sample.path, zh: false);
    _expect(
      aliasEn.ok &&
          aliasEn.path != null &&
          aliasEn.path!.endsWith('/hello.txt alias') &&
          Link(aliasEn.path!).existsSync(),
      'makeAlias creates English symlink',
    );
    final aliasZh = await makeAlias(sample.path, zh: true);
    _expect(
      aliasZh.ok &&
          aliasZh.path != null &&
          aliasZh.path!.endsWith('/hello.txt 的替身') &&
          Link(aliasZh.path!).existsSync(),
      'makeAlias creates Chinese symlink',
    );

    // Failed extraction on a corrupt zip must not leave an empty sibling folder.
    final corrupt = File('${tmp.path}/broken.zip');
    await corrupt.writeAsString('not a real zip archive');
    final badExtract = await extractArchive(corrupt.path);
    _expect(!badExtract.ok, 'corrupt zip fails cleanly');
    _expect(
      !Directory('${tmp.path}/broken').existsSync(),
      'corrupt extraction leaves no empty folder behind',
    );

    // Single-stream .gz extraction writes a sibling file instead of invoking tar.
    final gzFile = File('${tmp.path}/single.txt.gz');
    await gzFile.writeAsBytes(gzip.encode('payload-123'.codeUnits));
    final gzRes = await extractArchive(gzFile.path);
    if (gzRes.ok) {
      _expect(
        gzRes.path != null &&
            File(gzRes.path!).existsSync() &&
            await File(gzRes.path!).readAsString() == 'payload-123',
        'extractArchive handles single-stream .gz files',
      );
    }

    // Compress + extract real zip round-trip when zip & unzip exist on host.
    final zipRes = await compressPathsToZip(<String>[sample.path], zh: true);
    if (zipRes.ok && zipRes.path != null) {
      _expect(
        zipRes.path!.endsWith('/hello.txt.zip') &&
            File(zipRes.path!).existsSync(),
        'compressPathsToZip creates sibling archive',
      );
      final unzipRes = await extractArchive(zipRes.path!);
      if (unzipRes.ok && unzipRes.path != null) {
        final extractedFile = File('${unzipRes.path}/hello.txt');
        _expect(
          extractedFile.existsSync() &&
              await extractedFile.readAsString() == 'hello denial',
          'extractArchive restores compressed file contents',
        );
      }
      final listed = await listArchivePreviewEntries(zipRes.path!);
      if (listed.isNotEmpty) {
        _expect(
          listed.any((e) => e.endsWith('hello.txt')),
          'listArchivePreviewEntries inspects zip entries without extraction',
        );
      }
    }

    // Undo stack: rename, move+folder cleanup, and Freedesktop .trashinfo Put Back.
    final undo = DesktopUndoStack();
    final origFile = File('${tmp.path}/before.txt');
    await origFile.writeAsString('undo-me');
    final renamedPath = '${tmp.path}/after.txt';
    await origFile.rename(renamedPath);
    undo.recordRename(fromPath: origFile.path, toPath: renamedPath);
    final undoRename = await undo.undoLast();
    _expect(
      undoRename.ok && origFile.existsSync() && !File(renamedPath).existsSync(),
      'DesktopUndoStack reverts rename',
    );

    final createdFolder = await Directory('${tmp.path}/grouped').create();
    final movedPath = '${createdFolder.path}/before.txt';
    await origFile.rename(movedPath);
    undo.recordMove(
      <({String from, String to})>[(from: origFile.path, to: movedPath)],
      createdDirPath: createdFolder.path,
    );
    final undoMove = await undo.undoLast();
    _expect(
      undoMove.ok && origFile.existsSync() && !createdFolder.existsSync(),
      'DesktopUndoStack reverts move and deletes empty created folder',
    );

    final fakeTrash = await Directory('${tmp.path}/fake_trash').create();
    await Directory('${fakeTrash.path}/info').create();
    await Directory('${fakeTrash.path}/files').create();
    final trashedTarget = '${fakeTrash.path}/files/before.txt';
    await origFile.rename(trashedTarget);
    await File('${fakeTrash.path}/info/before.txt.trashinfo').writeAsString(
      '[Trash Info]\nPath=${Uri.encodeFull(origFile.path)}\nDeletionDate=2026-12-18T10:00:00\n',
    );
    undo.recordTrash(<String>[origFile.path]);
    final undoTrash = await undo.undoLast(
      trashRootsOverride: () async => <String>[fakeTrash.path],
    );
    _expect(
      undoTrash.ok &&
          origFile.existsSync() &&
          !File('${fakeTrash.path}/info/before.txt.trashinfo').existsSync(),
      'DesktopUndoStack restores trashed item from Freedesktop .trashinfo',
    );

    // Dropped raw content saving (image bytes, HTTPS URL link, plain text).
    final dropDir = await Directory('${tmp.path}/drops').create();
    final imgDrop = await saveDroppedContentToDirectory(
      targetDir: dropDir.path,
      mimeType: 'image/png',
      data: Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47]),
      zh: false,
    );
    _expect(
      imgDrop.ok && imgDrop.path != null && imgDrop.path!.endsWith('.png'),
      'saveDroppedContentToDirectory saves raw image bytes',
    );
    final urlDrop = await saveDroppedContentToDirectory(
      targetDir: dropDir.path,
      mimeType: 'text/plain',
      data: Uint8List.fromList('https://example.com/docs'.codeUnits),
      zh: false,
    );
    _expect(
      urlDrop.ok &&
          urlDrop.path != null &&
          urlDrop.path!.endsWith('.desktop') &&
          (await File(urlDrop.path!).readAsString()).contains('Type=Link'),
      'saveDroppedContentToDirectory creates Freedesktop .desktop link for URLs',
    );
    final txtDrop = await saveDroppedContentToDirectory(
      targetDir: dropDir.path,
      mimeType: 'text/plain',
      data: Uint8List.fromList('hello clipping'.codeUnits),
      zh: true,
    );
    _expect(
      txtDrop.ok && txtDrop.path != null && txtDrop.path!.endsWith('.txt'),
      'saveDroppedContentToDirectory saves plain text clipping',
    );

    // Inspect directory details + formatUnixMode + permanent delete.
    final subDir = await Directory('${tmp.path}/sub').create();
    final innerFile = File('${subDir.path}/item.txt');
    await innerFile.writeAsString('12345');
    final info = await inspectDesktopItemDetails(subDir.path);
    _expect(
      info.itemCount == 1 &&
          info.totalBytes == 5 &&
          info.previewEntries.length == 1 &&
          info.previewEntries.first.name == 'item.txt',
      'inspectDesktopItemDetails summarizes directory entries and bytes',
    );
    _expect(
      formatUnixMode(0x1ED) == 'rwxr-xr-x (755)',
      'formatUnixMode formats symbolic and octal permissions',
    );
    final lockRes = await setDesktopItemReadOnly(innerFile.path, readOnly: true);
    _expect(lockRes.ok, 'setDesktopItemReadOnly locks file');
    final lockedInfo = await inspectDesktopItemDetails(innerFile.path);
    _expect((lockedInfo.mode & 0x92) == 0, 'locked file clears write bits');
    final unlockRes = await setDesktopItemReadOnly(innerFile.path, readOnly: false);
    _expect(unlockRes.ok, 'setDesktopItemReadOnly unlocks file');
    final unlockedInfo = await inspectDesktopItemDetails(innerFile.path);
    _expect((unlockedInfo.mode & 0x80) != 0, 'unlocked file restores owner write bit');
    final delRes = await deletePathsPermanently(<String>[subDir.path]);
    _expect(
      delRes.ok && !subDir.existsSync(),
      'deletePathsPermanently removes directory recursively',
    );

    // Transient staging path protection & atomic same-filesystem move.
    _expect(
      isTransientTempPath('/tmp/extract/foo.zip') &&
          isTransientTempPath('/home/alice/.cache/app/bar.png') &&
          !isTransientTempPath('/home/alice/Downloads/bar.png'),
      'isTransientTempPath flags /tmp and /.cache while keeping user folders movable',
    );
    _expect(
      shouldProtectTransientSource(
            '/tmp/extract/foo.zip',
            '/home/alice/Desktop',
          ) &&
          !shouldProtectTransientSource(
            '/home/alice/Downloads/foo.zip',
            '/home/alice/Desktop',
          ),
      'shouldProtectTransientSource forces copy only from transient staging to persistent dirs',
    );
    final moveSrcDir = await Directory('${tmp.path}/from_fm').create();
    final moveDstDir = await Directory('${tmp.path}/to_desktop').create();
    final dragged = File('${moveSrcDir.path}/report.pdf');
    await dragged.writeAsString('pdf-bytes');
    final movedOk = await tryAtomicSameFsMove(
      dragged.path,
      '${moveDstDir.path}/report.pdf',
    );
    _expect(
      movedOk &&
          !dragged.existsSync() &&
          File('${moveDstDir.path}/report.pdf').existsSync(),
      'tryAtomicSameFsMove atomically moves file on same filesystem',
    );
  } finally {
    await tmp.delete(recursive: true);
  }
}
