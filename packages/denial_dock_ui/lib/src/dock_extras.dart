import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';
import 'package:denial_services/wayland_display.dart';

import 'dock_desktop_actions.dart';

/// Trash and folder-shortcut helpers. Denial exposes no trash or file-manager
/// service to plugins, so the dock works with the freedesktop trash layout and
/// hands paths to `xdg-open`.
///
/// Kept free of Flutter imports so the path and command rules can be tested
/// without a shell.
/// One restorable XDG Trash item parsed from its `.trashinfo` sidecar.
class DockTrashEntry {
  const DockTrashEntry({
    required this.name,
    required this.trashedPath,
    required this.trashInfoPath,
    required this.originalPath,
    this.deletedAt,
  });

  final String name;
  final String trashedPath;
  final String trashInfoPath;
  final String originalPath;
  final DateTime? deletedAt;
}

abstract final class DockExtras {
  /// `$XDG_DATA_HOME`, or `~/.local/share` when the variable is unset or not
  /// absolute, as the base directory specification requires.
  static String? dataHome(Map<String, String> env) {
    final configured = env['XDG_DATA_HOME'];
    if (configured != null && configured.startsWith('/')) return configured;
    final home = env['HOME'];
    if (home == null || !home.startsWith('/')) return null;
    return '$home/.local/share';
  }

  /// The home trash directory from the freedesktop trash specification.
  static String? homeTrash(Map<String, String> env) {
    final base = dataHome(env);
    return base == null ? null : '$base/Trash';
  }

  /// Candidate trash roots for [mountPoints], in home-first order. A root is
  /// only usable when it exists, so listing a mount that has no trash costs
  /// nothing.
  static List<String> trashRoots({
    required Map<String, String> env,
    required int uid,
    Iterable<String> mountPoints = const [],
  }) {
    final roots = <String>[];
    final home = homeTrash(env);
    if (home != null) roots.add(home);
    for (final mount in mountPoints) {
      if (!mount.startsWith('/') || mount == '/') continue;
      final base = mount.endsWith('/')
          ? mount.substring(0, mount.length - 1)
          : mount;
      roots.add('$base/.Trash-$uid');
      roots.add('$base/.Trash/$uid');
    }
    return roots;
  }

  /// The process uid, read from `/proc/self/status`. Trash directories on other
  /// mounts are keyed by it.
  static int? readUid({String path = '/proc/self/status'}) {
    try {
      return _parseUid(File(path).readAsStringSync());
    } on FileSystemException {
      return null;
    }
  }

  /// Non-blocking [readUid] for UI callers.
  static Future<int?> readUidAsync({String path = '/proc/self/status'}) async {
    try {
      return _parseUid(await File(path).readAsString());
    } on FileSystemException {
      return null;
    }
  }

  static int? _parseUid(String contents) {
    for (final line in const LineSplitter().convert(contents)) {
      final match = RegExp(r'^Uid:\s+(\d+)').firstMatch(line);
      if (match != null) return int.parse(match.group(1)!);
    }
    return null;
  }

  /// Filesystems that never hold a trash directory. Probing them only produces
  /// permission errors — `/sys/fs/pstore` is root-only — so they are skipped
  /// when the mounts table is read.
  static const Set<String> _pseudoFilesystems = {
    'autofs',
    'binfmt_misc',
    'bpf',
    'cgroup',
    'cgroup2',
    'configfs',
    'debugfs',
    'devpts',
    'devtmpfs',
    'efivarfs',
    'fuse.gvfsd-fuse',
    'fuse.lxcfs',
    'fuse.portal',
    'fusectl',
    'hugetlbfs',
    'mqueue',
    'nsfs',
    'proc',
    'pstore',
    'ramfs',
    'rpc_pipefs',
    'securityfs',
    'selinuxfs',
    'squashfs',
    'sysfs',
    'tracefs',
  };

  /// Mount points from `/proc/self/mounts`, with pseudo filesystems left out.
  /// Unreadable or unparsable lines are skipped; a missing file yields an empty
  /// list.
  static List<String> readMountPoints({String path = '/proc/self/mounts'}) {
    try {
      return _parseMountPoints(File(path).readAsStringSync());
    } on FileSystemException {
      return const [];
    }
  }

  /// Non-blocking [readMountPoints] for UI callers.
  static Future<List<String>> readMountPointsAsync({
    String path = '/proc/self/mounts',
  }) async {
    try {
      return _parseMountPoints(await File(path).readAsString());
    } on FileSystemException {
      return const [];
    }
  }

  static final RegExp _octalEscape = RegExp(r'\\([0-7]{3})');

  static List<String> _parseMountPoints(String contents) {
    final points = <String>[];
    for (final line in const LineSplitter().convert(contents)) {
      final parts = line.split(' ');
      if (parts.length < 2) continue;
      if (parts.length >= 3 && _pseudoFilesystems.contains(parts[2])) continue;
      // Read-only mounts can never hold a writable per-mount Trash directory.
      if (parts.length >= 4 && parts[3].split(',').contains('ro')) continue;
      // Octal escapes (\040 for a space) are part of the mounts format.
      final mount = parts[1].replaceAllMapped(
        _octalEscape,
        (match) => String.fromCharCode(int.parse(match[1]!, radix: 8)),
      );
      if (!points.contains(mount)) points.add(mount);
    }
    return points;
  }

  /// Number of items in the given trash roots. A root that does not exist or
  /// cannot be read contributes nothing.
  static int countTrash(Iterable<String> roots) {
    var count = 0;
    for (final root in roots) {
      final files = Directory('$root/files');
      try {
        // `existsSync` itself throws on a permission-denied parent, not just
        // returns false.
        if (!files.existsSync()) continue;
        count += files.listSync(followLinks: false).length;
      } on FileSystemException {
        continue;
      }
    }
    return count;
  }

  /// Non-blocking [countTrash] for periodic dock polling so large trash folders
  /// never stall UI frames.
  static Future<int> countTrashAsync(Iterable<String> roots) async {
    var count = 0;
    for (final root in roots) {
      final files = Directory('$root/files');
      try {
        if (!await files.exists()) continue;
        count += await files.list(followLinks: false).length;
      } on FileSystemException {
        continue;
      }
    }
    return count;
  }

  /// Deletes every item and its `.trashinfo`. Missing roots are ignored, and a
  /// single unreadable entry does not stop the rest.
  static Future<int> emptyTrash(Iterable<String> roots) async {
    var removed = 0;
    for (final root in roots) {
      for (final name in const ['files', 'info']) {
        final directory = Directory('$root/$name');
        List<FileSystemEntity> entries;
        try {
          if (!await directory.exists()) continue;
          entries = await directory.list(followLinks: false).toList();
        } on FileSystemException {
          continue;
        }
        for (final entry in entries) {
          try {
            await entry.delete(recursive: true);
            if (name == 'files') removed++;
          } on FileSystemException {
            continue;
          }
        }
      }
    }
    return removed;
  }

  /// Parses an XDG `.trashinfo` file body into its decoded original path and
  /// optional deletion timestamp. Returns null when `Path=` is missing.
  static ({String originalPath, DateTime? deletedAt})? parseTrashInfo(
    String content, {
    required String trashRoot,
  }) {
    String? rawPath;
    DateTime? deletedAt;
    var inSection = false;
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        inSection = line == '[Trash Info]';
        continue;
      }
      if (!inSection) continue;
      if (line.startsWith('Path=')) {
        rawPath = line.substring(5).trim();
      } else if (line.startsWith('DeletionDate=')) {
        deletedAt = DateTime.tryParse(line.substring(13).trim());
      }
    }
    if (rawPath == null || rawPath.isEmpty) return null;
    String decoded;
    try {
      decoded = Uri.decodeComponent(rawPath);
    } on ArgumentError {
      decoded = rawPath;
    }
    if (!decoded.startsWith('/')) {
      final rootDir = Directory(trashRoot).parent.path;
      decoded = '$rootDir/$decoded';
    }
    return (originalPath: decoded, deletedAt: deletedAt);
  }

  /// Lists restorable items currently in XDG Trash [roots], newest first.
  static Future<List<DockTrashEntry>> listTrashEntries(
    Iterable<String> roots, {
    int limit = 16,
  }) async {
    final out = <DockTrashEntry>[];
    for (final root in roots) {
      final infoDir = Directory('$root/info');
      final filesDir = Directory('$root/files');
      try {
        if (!await infoDir.exists() || !await filesDir.exists()) continue;
        await for (final entity in infoDir.list(followLinks: false)) {
          if (entity is! File || !entity.path.endsWith('.trashinfo')) continue;
          final base = _basename(entity.path);
          final itemName = base.substring(0, base.length - '.trashinfo'.length);
          if (itemName.isEmpty) continue;
          final trashedPath = '${filesDir.path}/$itemName';
          if (FileSystemEntity.typeSync(trashedPath, followLinks: false) ==
              FileSystemEntityType.notFound) {
            continue;
          }
          try {
            final parsed = parseTrashInfo(
              await entity.readAsString(),
              trashRoot: root,
            );
            if (parsed == null) continue;
            out.add(
              DockTrashEntry(
                name: _basename(parsed.originalPath),
                trashedPath: trashedPath,
                trashInfoPath: entity.path,
                originalPath: parsed.originalPath,
                deletedAt: parsed.deletedAt,
              ),
            );
          } on FileSystemException {
            continue;
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    out.sort((a, b) {
      final at = a.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  /// Restores a trashed [entry] back to its original path (Put Back), avoiding
  /// overwrites by appending ` (2)`, ` (3)`, ... when the destination exists.
  /// Returns the restored destination path, or null on failure.
  static Future<String?> restoreTrashEntry(DockTrashEntry entry) async {
    final srcType = FileSystemEntity.typeSync(
      entry.trashedPath,
      followLinks: false,
    );
    if (srcType == FileSystemEntityType.notFound) return null;
    final dest = _nonCollidingRestorePath(entry.originalPath);
    final parentSlash = dest.lastIndexOf('/');
    if (parentSlash > 0) {
      final parent = Directory(dest.substring(0, parentSlash));
      try {
        if (!await parent.exists()) {
          await parent.create(recursive: true);
        }
      } on FileSystemException {
        return null;
      }
    }
    var moved = false;
    try {
      if (srcType == FileSystemEntityType.directory) {
        await Directory(entry.trashedPath).rename(dest);
      } else {
        await File(entry.trashedPath).rename(dest);
      }
      moved = true;
    } on FileSystemException {
      // Cross-device fallback via mv.
      final res = await runDetached('mv', <String>['-n', entry.trashedPath, dest]);
      moved = res.exitCode == 0;
    }
    if (!moved) return null;
    try {
      final info = File(entry.trashInfoPath);
      if (await info.exists()) await info.delete();
    } on FileSystemException {
      // Destination is already restored cleanly.
    }
    return dest;
  }

  static String _nonCollidingRestorePath(String originalPath) {
    if (FileSystemEntity.typeSync(originalPath, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return originalPath;
    }
    final slash = originalPath.lastIndexOf('/');
    final dir = slash > 0 ? originalPath.substring(0, slash) : '';
    final name = slash >= 0 ? originalPath.substring(slash + 1) : originalPath;
    final dot = name.lastIndexOf('.');
    final hasExt = dot > 0 && dot < name.length - 1;
    final stem = hasExt ? name.substring(0, dot) : name;
    final ext = hasExt ? name.substring(dot) : '';
    var i = 2;
    while (true) {
      final candidate = '$dir/$stem ($i)$ext';
      if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return candidate;
      }
      i++;
    }
  }

  /// Primary opener. `xdg-open` is the freedesktop entry point and handles both
  /// directories and the `trash:///` URI.
  static List<String> openCommand(String target) => ['xdg-open', target];

  /// Fallback when `xdg-open` is not installed; `gio open` ships with glib.
  static List<String> openFallback(String target) => ['gio', 'open', target];

  static const String trashUri = 'trash:///';

  /// The Wayland socket a spawned application should connect to.
  ///
  /// The compositor creates its socket but does not put `WAYLAND_DISPLAY` in
  /// its own environment, so children of the shell inherit no display name and
  /// GTK/Qt apps fall back to "no session". The socket in `XDG_RUNTIME_DIR`
  /// is the answer; the highest-numbered one is the current session.
  static String? discoverWaylandDisplay({
    Map<String, String>? env,
    String? runtimeDir,
  }) => WaylandDisplay.discoverWaylandDisplay(env: env, runtimeDir: runtimeDir);

  /// Environment overrides for a spawned opener: the parent's variables plus
  /// the display name when the shell did not export one.
  static Map<String, String> openerEnvironment({Map<String, String>? env}) =>
      WaylandDisplay.openerEnvironment(env: env);

  /// Opens [target] with the session's default handler, falling back to gio.
  /// Returns false when neither helper exists.
  static Future<bool> openPath(String target) async {
    if (await _run(openCommand(target))) return true;
    return _run(openFallback(target));
  }

  /// Command that opens [target] in a specific desktop application [appId].
  static List<String> openWithAppCommand(String appId, String target) {
    final trimmed = appId.trim();
    final desktopId = trimmed.endsWith('.desktop')
        ? trimmed
        : '$trimmed.desktop';
    return <String>['gtk-launch', desktopId, target];
  }

  /// Opens [target] in the specific application [appId] (used by Dock
  /// Drag-to-Open), falling back to [openPath] if `gtk-launch` fails.
  static Future<bool> openPathWithApp(String target, String appId) async {
    final cleanedTarget = target.trim();
    if (cleanedTarget.isEmpty) return false;
    final cleanedApp = appId.trim();
    if (cleanedApp.isNotEmpty) {
      if (await _run(openWithAppCommand(cleanedApp, cleanedTarget))) {
        return true;
      }
      if (!cleanedApp.endsWith('.desktop') &&
          await _run(<String>['gtk-launch', cleanedApp, cleanedTarget])) {
        return true;
      }
    }
    return openPath(cleanedTarget);
  }

  /// The freedesktop call that opens a folder with one file selected, which
  /// Nautilus, Dolphin and Thunar export on the session bus.
  static List<String> revealCommand(String path) => [
    'dbus-send',
    '--session',
    '--print-reply',
    '--dest=$fileManagerService',
    '--type=method_call',
    fileManagerPath,
    '$fileManagerService.ShowItems',
    'array:string:${Uri.file(path)}',
    'string:',
  ];

  static const String fileManagerService = 'org.freedesktop.FileManager1';
  static const String fileManagerPath = '/org/freedesktop/FileManager1';

  /// Shows [path] selected in the file manager, falling back to opening its
  /// folder. Returns false when nothing could be started.
  ///
  /// The D-Bus call is waited on rather than fired off: a file manager that is
  /// not running leaves the name unowned, and only the exit status says so.
  static Future<bool> revealPath(String path) async {
    final command = revealCommand(path);
    final result = await runDetached(command.first, command.sublist(1));
    // A missing dbus-send falls through to the folder as a refusal does.
    if (result.exitCode == 0) return true;
    return openPath(File(path).parent.path);
  }

  static String? _cachedDefaultFileManager;
  static DateTime? _cachedDefaultFileManagerAt;

  /// Last resolved default `inode/directory` desktop ID (synchronous read).
  static String? get cachedDefaultFileManagerId => _cachedDefaultFileManager;

  /// Resolves the user's configured default `inode/directory` desktop ID
  /// (cached briefly so repeated clicks avoid extra subprocess lookups).
  static Future<String?> defaultFileManagerId() async {
    final now = DateTime.now();
    final cachedAt = _cachedDefaultFileManagerAt;
    if (cachedAt != null &&
        now.difference(cachedAt) < const Duration(seconds: 30)) {
      return _cachedDefaultFileManager;
    }
    final mimeResult = await runDetached(
      'xdg-mime',
      const <String>['query', 'default', 'inode/directory'],
      timeout: const Duration(seconds: 2),
    );
    _cachedDefaultFileManagerAt = now;
    if (mimeResult.exitCode == 0) {
      final id = mimeResult.stdout.trim();
      _cachedDefaultFileManager = id.isEmpty ? null : id;
    } else {
      _cachedDefaultFileManager = null;
    }
    return _cachedDefaultFileManager;
  }

  /// Opens the trash in the user's default file manager.
  ///
  /// First resolves the default `inode/directory` desktop entry and launches
  /// its `Exec=` directly with `trash:///`: file managers that declare `%F`
  /// instead of `%U` (e.g. Luciole) are skipped by `gio open trash:///` even
  /// though they natively handle `trash:///`, and launching the desktop entry's
  /// `Exec=` also honours `--new-window` flags (e.g. Nautilus). Falls back to
  /// `gio open` / `xdg-open` if no graphical default file manager is resolved.
  static Future<bool> openTrash() async {
    final desktopId = await defaultFileManagerId();
    if (desktopId != null && desktopId.isNotEmpty) {
      final execArgv = await DesktopActions.loadExecArgv(<String>[desktopId]);
      if (execArgv.isNotEmpty &&
          await _run(<String>[...execArgv, trashUri])) {
        return true;
      }
    }
    for (final command in trashCommands) {
      if (await _run(command)) return true;
    }
    return false;
  }

  /// Openers for [trashUri], file manager first.
  static List<List<String>> get trashCommands => [
    openFallback(trashUri),
    openCommand(trashUri),
  ];

  static Future<bool> _run(List<String> command) async {
    if (command.isEmpty) return false;
    return spawnDetachedFireAndForget(
      command.first,
      command.sublist(1),
      environment: openerEnvironment(),
    );
  }

  /// Moves [path] to the trash through `gio`, which writes the freedesktop
  /// `.trashinfo` sidecar that the dock's own trash count reads. Returns false
  /// when gio is missing or refuses the file.
  static Future<bool> trashPath(String path) async {
    return (await runDetached('gio', ['trash', path])).exitCode == 0;
  }

  /// Immediate subdirectories of [path], sorted, hidden entries included so
  /// dot-folders remain reachable. Unreadable directories yield an empty list.
  static List<String> listDirectories(String path) {
    try {
      final entries = Directory(path)
          .listSync(followLinks: false)
          .whereType<Directory>()
          .map((directory) => directory.path)
          .toList();
      entries.sort();
      return entries;
    } on FileSystemException {
      return const [];
    }
  }

  /// Files in [path] a user might pin to the dock: real files, sorted. Hidden
  /// entries are skipped the way a file picker skips them by default, unless
  /// [hidden] includes them.
  static List<String> listFiles(String path, {bool hidden = false}) {
    try {
      final entries = Directory(path)
          .listSync(followLinks: false)
          .whereType<File>()
          .map((file) => file.path)
          .where((file) => hidden || !_basename(file).startsWith('.'))
          .toList();
      entries.sort();
      return entries;
    } on FileSystemException {
      return const [];
    }
  }

  static String _basename(String path) {
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final index = trimmed.lastIndexOf('/');
    return index < 0 ? trimmed : trimmed.substring(index + 1);
  }

  /// Standard user folder presets (Downloads, Documents, Pictures, Desktop,
  /// Home) for quick pinning from Dock settings.
  static List<({String id, String path, String en, String zh})> presetFolders({
    Map<String, String>? env,
    bool existingOnly = true,
  }) {
    final environment = env ?? Platform.environment;
    final home = environment['HOME'];
    if (home == null || !home.startsWith('/')) return const [];
    final normalizedHome = home.length > 1 && home.endsWith('/')
        ? home.substring(0, home.length - 1)
        : home;
    final candidates = <({String id, String path, String en, String zh})>[
      (
        id: 'downloads',
        path: '$normalizedHome/Downloads',
        en: 'Downloads',
        zh: '下载',
      ),
      (
        id: 'documents',
        path: '$normalizedHome/Documents',
        en: 'Documents',
        zh: '文档',
      ),
      (
        id: 'pictures',
        path: '$normalizedHome/Pictures',
        en: 'Pictures',
        zh: '图片',
      ),
      (
        id: 'desktop',
        path: '$normalizedHome/Desktop',
        en: 'Desktop',
        zh: '桌面',
      ),
      (id: 'home', path: normalizedHome, en: 'Home', zh: '主目录'),
    ];
    if (!existingOnly) return candidates;
    return [
      for (final preset in candidates)
        if (Directory(preset.path).existsSync()) preset,
    ];
  }

  static final RegExp _safeProcName = RegExp(r'^[A-Za-z0-9._+-]+$');
  static const Set<String> _ignoredSegments = <String>{
    'org',
    'com',
    'net',
    'io',
    'dev',
    'app',
    'desktop',
    'local',
    'env',
    'sh',
    'bash',
    'zsh',
    'flatpak',
    'denial',
    'deniald',
  };

  /// Safe process-name candidates derived from [appId], [launchId], and an
  /// optional [execProgram] binary path/name for Force Quit.
  static List<String> forceQuitCandidates({
    required String appId,
    String? launchId,
    String? execProgram,
  }) {
    final out = <String>[];
    void addCandidate(String raw) {
      var text = raw.trim();
      final colon = text.indexOf(':');
      if (colon >= 0) text = text.substring(colon + 1);
      final slash = text.lastIndexOf('/');
      if (slash >= 0) text = text.substring(slash + 1);
      text = text.replaceFirst(RegExp(r'\.desktop$', caseSensitive: false), '');
      if (text.isEmpty) return;
      for (final variant in <String>[
        text,
        text.toLowerCase(),
        if (text.contains('.')) text.split('.').last,
        if (text.contains('.')) text.split('.').last.toLowerCase(),
      ]) {
        if (variant.length < 2) continue;
        if (_ignoredSegments.contains(variant.toLowerCase())) continue;
        if (!_safeProcName.hasMatch(variant)) continue;
        if (!out.contains(variant)) out.add(variant);
      }
    }

    if (execProgram != null && execProgram.isNotEmpty) {
      addCandidate(execProgram);
    }
    addCandidate(appId);
    if (launchId != null && launchId.isNotEmpty) {
      addCandidate(launchId);
    }
    return out;
  }

  /// Launches a custom Dock shortcut: URLs via `xdg-open`, shell commands via
  /// detached `sh -c`.
  static Future<bool> launchCustomShortcut({
    required String command,
    bool isUrl = false,
  }) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return false;
    if (isUrl) return openPath(trimmed);
    return spawnDetachedFireAndForget(
      'sh',
      <String>['-c', trimmed],
      environment: openerEnvironment(),
    );
  }

  /// Sends SIGKILL via detached `pkill` to processes matching the app's
  /// current-user executable candidates. Returns true if any matched process
  /// was signaled.
  static Future<bool> forceQuit({
    required String appId,
    String? launchId,
    String? execProgram,
  }) async {
    final candidates = forceQuitCandidates(
      appId: appId,
      launchId: launchId,
      execProgram: execProgram,
    );
    if (candidates.isEmpty) return false;
    final uid = await readUidAsync();
    var killed = false;
    for (final name in candidates) {
      final args = <String>[
        '-KILL',
        if (uid != null) ...['-u', '$uid'],
        '-x',
        name,
      ];
      final result = await runDetached('pkill', args);
      if (result.exitCode == 0) killed = true;
    }
    if (killed) return true;
    // Fallback: match argv[0] basename via pkill -f only anchored after a
    // path separator or start, constrained to current uid.
    for (final name in candidates) {
      final args = <String>[
        '-KILL',
        if (uid != null) ...['-u', '$uid'],
        '-f',
        '(^|/)${RegExp.escape(name)}(\\s|\$)',
      ];
      final result = await runDetached('pkill', args);
      if (result.exitCode == 0) {
        killed = true;
        break;
      }
    }
    return killed;
  }
}
