import 'dart:io';

import 'package:denial_services/desktop_files_service.dart';
import 'package:denial_services/mime_icon_resolver.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('desktop_files_service_test failed: $what');
}

Future<void> main() async {
  // 1. XDG_DESKTOP_DIR parsing, $HOME expansion, localized dirs, and $HOME guard.
  _expect(
    resolveXdgDesktopDirFromContent(
          'XDG_DESKTOP_DIR="\$HOME/桌面"\n',
          homeDir: '/tmp/denial_user',
        ) ==
        '/tmp/denial_user/桌面',
    'parses localized Chinese XDG_DESKTOP_DIR',
  );
  _expect(
    resolveXdgDesktopDirFromContent(
          'XDG_DESKTOP_DIR="\$HOME/"\n',
          homeDir: '/tmp/denial_user',
        ) ==
        '/tmp/denial_user/Desktop',
    'rejects misconfigured XDG_DESKTOP_DIR pointing to HOME itself',
  );
  _expect(
    resolveXdgDesktopDirFromContent(null, homeDir: '/tmp/denial_user') ==
        '/tmp/denial_user/Desktop',
    'falls back to HOME/Desktop when user-dirs.dirs absent',
  );

  // 2. .desktop parsing: localization + [Desktop Action] isolation + NoDisplay.
  const desktopSample = '''
[Desktop Entry]
Type=Application
Name=Remote Desktop
Name[zh_CN]=远程控制
Icon=/opt/remote/icon.png
Exec=/opt/remote/bin --start

[Desktop Action new-window]
Name=New Window
Exec=/opt/remote/bin --new
''';
  final parsed = parseDesktopEntryContent(desktopSample);
  _expect(parsed != null, 'parses valid desktop entry');
  _expect(
    parsed!.displayName(zh: false) == 'Remote Desktop' &&
        parsed.displayName(zh: true) == '远程控制' &&
        parsed.icon == '/opt/remote/icon.png',
    'preserves main Name and zh_CN Name without Desktop Action overwrite',
  );

  // 3. Freedesktop Thumbnail Managing Standard MD5 URI hash check.
  // RFC 1321: md5("file:///tmp/a.png")
  final hash = freedesktopThumbnailHash('/tmp/a.png');
  _expect(hash.length == 32, 'MD5 hex digest is 32 chars');
  _expect(
    hash == freedesktopThumbnailHash('/tmp/a.png') &&
        hash != freedesktopThumbnailHash('/tmp/b.png'),
    'MD5 digest is deterministic and distinct per path',
  );

  // 4. Filename validation & collision-free naming.
  _expect(isValidDesktopFileName('Notes.txt'), 'accepts normal filename');
  _expect(!isValidDesktopFileName('..'), 'rejects parent dotdot');
  _expect(!isValidDesktopFileName('a/b'), 'rejects path separator');
  final existing = <String>{'/d/Folder', '/d/Folder 2', '/d/Doc.txt'};
  _expect(
    resolveNonCollidingDesktopPath('/d', 'Folder', existsCheck: existing.contains) ==
        '/d/Folder 3',
    'increments numeric suffix for colliding folder',
  );
  _expect(
    resolveNonCollidingDesktopPath('/d', 'Doc.txt', existsCheck: existing.contains) ==
        '/d/Doc 2.txt',
    'preserves extension when deduplicating filename',
  );

  // 5. File URI decoding for external drops.
  _expect(
    DesktopFilesService.decodeDroppedFilePath('file:///tmp/my%20file.pdf') ==
        '/tmp/my file.pdf',
    'decodes percent-encoded file URI',
  );

  // 6. Stack categories.
  _expect(
    classifyDesktopStackExtension('png') == DesktopStackCategory.images &&
        classifyDesktopStackExtension('pdf') == DesktopStackCategory.pdfs &&
        classifyDesktopStackExtension('zip') == DesktopStackCategory.archives &&
        classifyDesktopStackExtension('mp4') == DesktopStackCategory.media,
    'classifies common stack categories accurately',
  );

  // 7. Live scan + create + rename + moveIntoFolder + self-cycle guard in temp dir.
  final tmp = Directory.systemTemp.createTempSync('denial_desktop_icons_test_');
  try {
    File('${tmp.path}/.directory').writeAsStringSync('[Desktop Entry]\n');
    File('${tmp.path}/notes.md').writeAsStringSync('hello');
    File('${tmp.path}/App.desktop').writeAsStringSync(desktopSample);
    Directory('${tmp.path}/Projects').createSync();

    final itemsHiddenOff = await DesktopFilesService.scanDirectory(
      tmp.path,
      preferChinese: true,
      showHidden: false,
    );
    _expect(
      itemsHiddenOff.length == 3 &&
          !itemsHiddenOff.any((i) => i.name == '.directory'),
      'hides dotfiles like .directory when showHidden is false',
    );
    final appItem = itemsHiddenOff.firstWhere((i) => i.name == 'App.desktop');
    _expect(
      appItem.kind == DesktopItemKind.desktopEntry &&
          appItem.displayName == '远程控制',
      'renders localized desktop entry name',
    );

    final svc = DesktopFilesService(desktopDirOverride: tmp.path);
    final created = await svc.createNewFolder(zh: true);
    _expect(
      created.ok && created.path != null && Directory(created.path!).existsSync(),
      'creates new folder cleanly',
    );
    await svc.refresh();
    _expect(
      svc.items.any((it) => it.path == created.path),
      'awaiting refresh after createNewFolder exposes created folder immediately',
    );

    // Self-cycle move guard must refuse moving folder into itself.
    final badMove = await svc.moveIntoFolder(
      <String>['${tmp.path}/Projects'],
      '${tmp.path}/Projects',
    );
    _expect(!badMove.ok, 'rejects moving a folder into itself');

    final goodMove = await svc.moveIntoFolder(
      <String>['${tmp.path}/notes.md'],
      '${tmp.path}/Projects',
    );
    _expect(
      goodMove.ok && File('${tmp.path}/Projects/notes.md').existsSync(),
      'moves desktop file into desktop folder cleanly',
    );

    // Verify MimeIconResolver parses globs2 identically.
    final globs = MimeIconResolver.parseGlobs2('50:application/pdf:*.pdf\n');
    _expect(globs['pdf'] == 'application/pdf', 'MimeIconResolver parses globs2');

    // 8. File clipboard encoding/parsing (x-special/gnome-copied-files + uri-list) & duplicate.
    final encodedCut = encodeGnomeCopiedFiles(
      <String>['${tmp.path}/App.desktop'],
      cut: true,
    );
    final parsedCut = parseGnomeCopiedFiles(encodedCut);
    _expect(
      parsedCut != null &&
          parsedCut.isCut &&
          parsedCut.paths.length == 1 &&
          parsedCut.paths.first == '${tmp.path}/App.desktop',
      'round-trips cut gnome-copied-files payload cleanly',
    );
    final parsedUri = parseUriListClipboard(
      '# comment\nfile:///tmp/my%20doc.txt\n',
    );
    _expect(
      parsedUri != null &&
          !parsedUri.isCut &&
          parsedUri.paths.first == '/tmp/my doc.txt',
      'parses text/uri-list clipboard cleanly',
    );

    final dup = await svc.duplicateItems(<String>['${tmp.path}/App.desktop']);
    _expect(
      dup.ok && dup.path != null && File(dup.path!).existsSync(),
      'duplicates desktop file in place without collision',
    );

    final md = await svc.createNewMarkdownFile(zh: false);
    _expect(
      md.ok && md.path != null && md.path!.endsWith('.md') && File(md.path!).existsSync(),
      'creates new markdown note cleanly',
    );

    const scriptItem = DesktopFileItem(
      id: 'file:run.sh',
      path: '/tmp/run.sh',
      name: 'run.sh',
      displayName: 'run.sh',
      kind: DesktopItemKind.file,
      extension: 'sh',
    );
    const plainDoc = DesktopFileItem(
      id: 'file:readme.txt',
      path: '/tmp/readme.txt',
      name: 'readme.txt',
      displayName: 'readme.txt',
      kind: DesktopItemKind.file,
      extension: 'txt',
    );
    _expect(
      svc.isRunnableScriptOrBinary(scriptItem) &&
          !svc.isRunnableScriptOrBinary(plainDoc),
      'identifies runnable script/binary items accurately',
    );

    // Reference-counted acquire / release stops watchers cleanly and allows
    // clean restart when Desktop Icons is toggled off and back on.
    await svc.acquire();
    await svc.acquire();
    _expect(svc.isRunning, 'acquire keeps service running');
    await svc.release();
    _expect(svc.isRunning, 'service stays running while another consumer holds it');
    await svc.release();
    _expect(!svc.isRunning, 'last release stops watchers with zero idle overhead');
    await svc.acquire();
    _expect(svc.isRunning, 'service cleanly restarts after stop');
    await svc.release();
    _expect(!svc.isRunning, 'service stops cleanly again on release');

    await svc.dispose();
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
