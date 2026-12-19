/// Pure-Dart freedesktop-compliant desktop file discovery, watcher, `.desktop`
/// metadata parser, thumbnail lookup, and safe file operations for Desktop Icons.
///
/// Kept free of Flutter imports so unit tests run directly under standalone
/// `dart`. All external subprocess calls route exclusively through
/// `detached_run.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'detached_run.dart';
import 'desktop_file_actions.dart'
    show
        readDesktopTagsBatch,
        shellDesktopUndoStack,
        shouldProtectTransientSource,
        tryAtomicSameFsMove;
import 'mime_icon_resolver.dart';
import 'system_launchers.dart'
    show launchCommandInTerminal, launchSystemTerminalInDirectory;
import 'trash_watcher.dart';
import 'wayland_display.dart' show WaylandDisplay;

/// Semantic kind of a desktop item (real filesystem entry or virtual system item).
enum DesktopItemKind {
  file,
  directory,
  desktopEntry,
  symlink,
  virtualHome,
  virtualTrash,
  virtualVolume,
}

/// Kind-based grouping category used by macOS-style Desktop Stacks.
enum DesktopStackCategory {
  images,
  documents,
  pdfs,
  archives,
  media,
  apps,
  other;

  String label({required bool zh}) => switch (this) {
    DesktopStackCategory.images => zh ? '图像' : 'Images',
    DesktopStackCategory.documents => zh ? '文稿' : 'Documents',
    DesktopStackCategory.pdfs => zh ? 'PDF 文稿' : 'PDF Documents',
    DesktopStackCategory.archives => zh ? '压缩文件' : 'Archives',
    DesktopStackCategory.media => zh ? '影音媒体' : 'Media',
    DesktopStackCategory.apps => zh ? '快捷方式' : 'Shortcuts',
    DesktopStackCategory.other => zh ? '其他' : 'Other',
  };
}

/// Parsed `[Desktop Entry]` fields from a `.desktop` file on the desktop.
class ParsedDesktopEntry {
  const ParsedDesktopEntry({
    required this.name,
    this.zhName,
    this.icon = '',
    this.type = 'Application',
    this.exec = '',
    this.url = '',
    this.hidden = false,
    this.noDisplay = false,
  });

  final String name;
  final String? zhName;
  final String icon;
  final String type;
  final String exec;
  final String url;
  final bool hidden;
  final bool noDisplay;

  String displayName({required bool zh}) =>
      (zh && zhName != null && zhName!.isNotEmpty) ? zhName! : name;
}

/// Immutable snapshot of one item displayed on the desktop canvas.
class DesktopFileItem {
  const DesktopFileItem({
    required this.id,
    required this.path,
    required this.name,
    required this.displayName,
    required this.kind,
    this.extension = '',
    this.sizeBytes = 0,
    this.modifiedMs = 0,
    this.iconName = '',
    this.thumbnailPath,
    this.isHidden = false,
    this.isExecutable = false,
    this.isBrokenLink = false,
    this.desktopUrl = '',
    this.devicePath = '',
    this.trashCount = 0,
    this.tags = const <String>[],
  });

  /// Stable persistence key (`file:<basename>`, `virtual:home`, `virtual:trash`,
  /// `virtual:vol:<mountPoint>`).
  final String id;

  /// Absolute local filesystem path (or `trash:///` for virtual Trash).
  final String path;

  /// Raw filesystem entry basename (or logical virtual name).
  final String name;

  /// User-facing label (localized `.desktop` name or basename).
  final String displayName;

  final DesktopItemKind kind;

  /// Lowercase file extension without leading dot.
  final String extension;

  final int sizeBytes;
  final int modifiedMs;

  /// Optional freedesktop icon name or absolute raster path from `.desktop`.
  final String iconName;

  /// Optional verified raster preview path (freedesktop cache or small image).
  final String? thumbnailPath;

  final bool isHidden;
  final bool isExecutable;
  final bool isBrokenLink;
  final String desktopUrl;
  final String devicePath;
  final int trashCount;

  /// Colored labels stored in `user.xdg.tags` (see [kDesktopTags]).
  final List<String> tags;

  bool get isVirtual =>
      kind == DesktopItemKind.virtualHome ||
      kind == DesktopItemKind.virtualTrash ||
      kind == DesktopItemKind.virtualVolume;

  bool get isDirectory =>
      kind == DesktopItemKind.directory ||
      kind == DesktopItemKind.virtualHome ||
      kind == DesktopItemKind.virtualVolume;

  bool get canRename => !isVirtual;

  bool get canTrash => !isVirtual;

  /// Classifies stackable files into macOS-style kind stacks. Folders and
  /// virtual icons stay unstacked (`null`) just like macOS Finder.
  DesktopStackCategory? get stackCategory {
    if (isVirtual || kind == DesktopItemKind.directory) return null;
    if (kind == DesktopItemKind.desktopEntry) return DesktopStackCategory.apps;
    return classifyDesktopStackExtension(extension);
  }
}

const Set<String> _imageExts = <String>{
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
  'svg',
  'avif',
  'heic',
  'tiff',
  'tif',
  'ico',
};

const Set<String> _directRasterExts = <String>{
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
};

const Set<String> _pdfExts = <String>{'pdf', 'epub', 'djvu'};

const Set<String> _docExts = <String>{
  'txt',
  'md',
  'markdown',
  'rtf',
  'doc',
  'docx',
  'odt',
  'xls',
  'xlsx',
  'ods',
  'csv',
  'ppt',
  'pptx',
  'odp',
  'json',
  'yaml',
  'yml',
  'toml',
  'xml',
  'html',
  'htm',
  'dart',
  'py',
  'js',
  'ts',
  'rs',
  'c',
  'cpp',
  'h',
  'sh',
  'log',
};

const Set<String> _archiveExts = <String>{
  'zip',
  'tar',
  'gz',
  'tgz',
  'xz',
  'bz2',
  'zst',
  '7z',
  'rar',
  'deb',
  'rpm',
  'apk',
  'iso',
  'dmg',
  'appimage',
};

const Set<String> _mediaExts = <String>{
  'mp3',
  'flac',
  'wav',
  'ogg',
  'opus',
  'm4a',
  'aac',
  'mp4',
  'mkv',
  'webm',
  'mov',
  'avi',
  'wmv',
  'm4v',
};

/// Classifies a lowercase file extension into a [DesktopStackCategory].
DesktopStackCategory classifyDesktopStackExtension(String ext) {
  final e = ext.trim().toLowerCase();
  if (_imageExts.contains(e)) return DesktopStackCategory.images;
  if (_pdfExts.contains(e)) return DesktopStackCategory.pdfs;
  if (_docExts.contains(e)) return DesktopStackCategory.documents;
  if (_archiveExts.contains(e)) return DesktopStackCategory.archives;
  if (_mediaExts.contains(e)) return DesktopStackCategory.media;
  return DesktopStackCategory.other;
}

/// Parses `XDG_DESKTOP_DIR` from `user-dirs.dirs` content, expanding `$HOME`
/// and rejecting dangerous mappings that resolve to `$HOME` itself.
String resolveXdgDesktopDirFromContent(
  String? userDirsContent, {
  required String homeDir,
}) {
  final cleanHome = _stripTrailingSlash(homeDir.trim());
  final fallback = cleanHome.isNotEmpty ? '$cleanHome/Desktop' : '/tmp/Desktop';
  if (userDirsContent == null || userDirsContent.isEmpty) return fallback;

  for (final rawLine in const LineSplitter().convert(userDirsContent)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (!line.startsWith('XDG_DESKTOP_DIR=')) continue;
    var value = line.substring('XDG_DESKTOP_DIR='.length).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    }
    value = value
        .replaceAll(r'${HOME}', cleanHome)
        .replaceAll(r'$HOME', cleanHome);
    final resolved = _stripTrailingSlash(value.trim());
    // Never dump the entire $HOME directory onto the desktop when misconfigured.
    if (resolved.isEmpty ||
        !resolved.startsWith('/') ||
        resolved == '/' ||
        (cleanHome.isNotEmpty && resolved == cleanHome)) {
      return fallback;
    }
    return resolved;
  }
  return fallback;
}

/// Resolves the active user's freedesktop desktop directory (`XDG_DESKTOP_DIR`).
String resolveXdgDesktopDir({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  final xdgConfig = e['XDG_CONFIG_HOME']?.trim();
  final configDir = (xdgConfig != null && xdgConfig.startsWith('/'))
      ? _stripTrailingSlash(xdgConfig)
      : (home.startsWith('/') ? '${_stripTrailingSlash(home)}/.config' : '');
  String? content;
  if (configDir.isNotEmpty) {
    final file = File('$configDir/user-dirs.dirs');
    try {
      if (file.existsSync()) {
        content = file.readAsStringSync();
      }
    } on FileSystemException {
      content = null;
    }
  }
  return resolveXdgDesktopDirFromContent(content, homeDir: home);
}

/// Parses `[Desktop Entry]` fields from raw `.desktop` file content, ignoring
/// `[Desktop Action ...]` sections so action labels never overwrite main `Name`.
ParsedDesktopEntry? parseDesktopEntryContent(String content) {
  String? section;
  String? name;
  String? zhCnName;
  String? zhName;
  String icon = '';
  String type = 'Application';
  String exec = '';
  String url = '';
  bool hidden = false;
  bool noDisplay = false;

  for (final raw in const LineSplitter().convert(content)) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      continue;
    }
    if (section != 'Desktop Entry') continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final val = line.substring(eq + 1).trim();
    switch (key) {
      case 'Name':
        name = val;
      case 'Name[zh_CN]':
      case 'Name[zh-CN]':
        zhCnName = val;
      case 'Name[zh]':
        zhName = val;
      case 'Icon':
        icon = val;
      case 'Type':
        type = val;
      case 'Exec':
        exec = val;
      case 'URL':
        url = val;
      case 'Hidden':
        hidden = val.toLowerCase() == 'true';
      case 'NoDisplay':
        noDisplay = val.toLowerCase() == 'true';
    }
  }
  final resolvedName = name ?? zhCnName ?? zhName;
  if (resolvedName == null || resolvedName.isEmpty) return null;
  return ParsedDesktopEntry(
    name: resolvedName,
    zhName: zhCnName ?? zhName,
    icon: icon,
    type: type,
    exec: exec,
    url: url,
    hidden: hidden,
    noDisplay: noDisplay,
  );
}

/// Computes the freedesktop Thumbnail Managing Standard MD5 hash for [path]
/// (`md5(Uri.file(path).toString())`) using pure Dart with zero dependencies.
String freedesktopThumbnailHash(String absolutePath) {
  final uri = Uri.file(absolutePath).toString();
  return _md5Hex(utf8.encode(uri));
}

/// Checks `$XDG_CACHE_HOME/thumbnails/{large,normal}/<md5>.png` asynchronously
/// read-only so directory scans perform zero synchronous stat calls on the UI
/// isolate. Never writes to `fail/`.
Future<String?> lookupFreedesktopThumbnail(
  String absolutePath, {
  Map<String, String>? env,
}) async {
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  final xdgCache = e['XDG_CACHE_HOME']?.trim();
  final cacheRoot = (xdgCache != null && xdgCache.startsWith('/'))
      ? _stripTrailingSlash(xdgCache)
      : (home.startsWith('/') ? '${_stripTrailingSlash(home)}/.cache' : '');
  if (cacheRoot.isEmpty) return null;
  final hash = freedesktopThumbnailHash(absolutePath);
  for (final sizeDir in const <String>['large', 'normal']) {
    final candidate = '$cacheRoot/thumbnails/$sizeDir/$hash.png';
    try {
      if (await File(candidate).exists()) return candidate;
    } on FileSystemException {
      continue;
    }
  }
  return null;
}

/// Synchronous sibling of [lookupFreedesktopThumbnail] for pure-Dart tests.
String? lookupFreedesktopThumbnailSync(
  String absolutePath, {
  Map<String, String>? env,
}) {
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  final xdgCache = e['XDG_CACHE_HOME']?.trim();
  final cacheRoot = (xdgCache != null && xdgCache.startsWith('/'))
      ? _stripTrailingSlash(xdgCache)
      : (home.startsWith('/') ? '${_stripTrailingSlash(home)}/.cache' : '');
  if (cacheRoot.isEmpty) return null;
  final hash = freedesktopThumbnailHash(absolutePath);
  for (final sizeDir in const <String>['large', 'normal']) {
    final candidate = '$cacheRoot/thumbnails/$sizeDir/$hash.png';
    try {
      if (File(candidate).existsSync()) return candidate;
    } on FileSystemException {
      continue;
    }
  }
  return null;
}

/// Validates a new single-segment filename for inline rename / create actions.
bool isValidDesktopFileName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') return false;
  if (trimmed.contains('/') || trimmed.contains('\\') || trimmed.contains('\x00')) {
    return false;
  }
  return true;
}

/// Generates a non-colliding filename inside [dirPath] (`name`, `name 2`, ...).
String resolveNonCollidingDesktopPath(
  String dirPath,
  String desiredName, {
  bool Function(String path)? existsCheck,
}) {
  final check =
      existsCheck ??
      (p) => FileSystemEntity.typeSync(p, followLinks: false) !=
          FileSystemEntityType.notFound;
  final baseDir = _stripTrailingSlash(dirPath);
  final first = '$baseDir/$desiredName';
  if (!check(first)) return first;

  final dot = desiredName.lastIndexOf('.');
  final hasExt = dot > 0 && dot < desiredName.length - 1;
  final stem = hasExt ? desiredName.substring(0, dot) : desiredName;
  final ext = hasExt ? desiredName.substring(dot) : '';

  for (var i = 2; i < 1000; i++) {
    final candidate = '$baseDir/$stem $i$ext';
    if (!check(candidate)) return candidate;
  }
  return '$baseDir/$stem ${DateTime.now().millisecondsSinceEpoch}$ext';
}

/// Parsed file-clipboard payload (`x-special/gnome-copied-files` or `text/uri-list`).
class DesktopFileClipboardPayload {
  const DesktopFileClipboardPayload({
    required this.isCut,
    required this.paths,
  });

  final bool isCut;
  final List<String> paths;
}

/// Encodes local paths into freedesktop `x-special/gnome-copied-files` format
/// for seamless Copy/Cut/Paste interoperability with Nautilus, Dolphin, Thunar,
/// Nemo, and PCManFM.
String encodeGnomeCopiedFiles(List<String> paths, {required bool cut}) {
  final uris = <String>[
    for (final p in paths)
      if (p.trim().startsWith('/')) Uri.file(p.trim()).toString(),
  ];
  if (uris.isEmpty) return '';
  return '${cut ? 'cut' : 'copy'}\n${uris.join('\n')}';
}

/// Parses `x-special/gnome-copied-files` clipboard text.
DesktopFileClipboardPayload? parseGnomeCopiedFiles(String content) {
  final lines = const LineSplitter()
      .convert(content)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList(growable: false);
  if (lines.length < 2) return null;
  final mode = lines.first.toLowerCase();
  if (mode != 'copy' && mode != 'cut') return null;
  final paths = <String>[];
  for (var i = 1; i < lines.length; i++) {
    final decoded = DesktopFilesService.decodeDroppedFilePath(lines[i]);
    if (decoded != null) paths.add(decoded);
  }
  if (paths.isEmpty) return null;
  return DesktopFileClipboardPayload(isCut: mode == 'cut', paths: paths);
}

/// Parses RFC 2483 `text/uri-list` clipboard text as a Copy payload.
DesktopFileClipboardPayload? parseUriListClipboard(String content) {
  final paths = <String>[];
  for (final raw in const LineSplitter().convert(content)) {
    final decoded = DesktopFilesService.decodeDroppedFilePath(raw);
    if (decoded != null) paths.add(decoded);
  }
  if (paths.isEmpty) return null;
  return DesktopFileClipboardPayload(isCut: false, paths: paths);
}

/// Result of a desktop file mutation (rename, create, trash, drop).
class DesktopFileOpResult {
  const DesktopFileOpResult({
    required this.ok,
    this.path,
    this.error,
  });

  final bool ok;
  final String? path;
  final String? error;
}

/// Headless, event-driven desktop directory service with coalesced `inotify`
/// debouncing, Trash count monitoring, and freedesktop file actions.
class DesktopFilesService {
  DesktopFilesService({
    String? desktopDirOverride,
    this.maxEntries = 256,
    this.debounce = const Duration(milliseconds: 150),
  }) : _desktopDirOverride = desktopDirOverride;

  final String? _desktopDirOverride;
  final int maxEntries;
  final Duration debounce;

  final KitChangeSignal changes = KitChangeSignal();

  String _desktopDir = '';
  List<DesktopFileItem> _items = const <DesktopFileItem>[];
  int _trashCount = 0;
  List<String> _clipboardPaths = const <String>[];
  bool _clipboardIsCut = false;
  bool _preferChinese = false;
  bool _showHidden = false;
  bool _started = false;
  bool _disposed = false;
  int _activeConsumers = 0;
  Future<void>? _activeScan;
  bool _rescanRequested = false;

  bool get isRunning => _started && !_disposed;

  StreamSubscription<FileSystemEvent>? _dirWatch;
  StreamSubscription<FileSystemEvent>? _parentWatch;
  DockTrashWatcher? _trashWatcher;
  Timer? _debounceTimer;

  String get desktopDir =>
      _desktopDir.isNotEmpty ? _desktopDir : (_desktopDirOverride ?? resolveXdgDesktopDir());

  List<DesktopFileItem> get items => _items;

  int get trashCount => _trashCount;

  List<String> get clipboardPaths => _clipboardPaths;

  bool get clipboardIsCut => _clipboardIsCut;

  bool get hasInternalClipboard => _clipboardPaths.isNotEmpty;

  Set<String> get cutPathSet =>
      _clipboardIsCut ? Set<String>.of(_clipboardPaths) : const <String>{};

  /// Updates display options and rescans only when flags actually changed.
  void configure({required bool preferChinese, required bool showHidden}) {
    final changed =
        _preferChinese != preferChinese || _showHidden != showHidden;
    _preferChinese = preferChinese;
    _showHidden = showHidden;
    if (changed && _started && !_disposed) {
      unawaited(refresh());
    }
  }

  /// Starts event-driven watchers and performs the initial async scan.
  Future<void> start({
    bool preferChinese = false,
    bool showHidden = false,
  }) async {
    if (_disposed) return;
    _preferChinese = preferChinese;
    _showHidden = showHidden;
    if (_started) {
      await refresh();
      return;
    }
    _started = true;
    _desktopDir = _desktopDirOverride ?? resolveXdgDesktopDir();
    await _attachWatchers();
    await _startTrashWatcher();
    await refresh();
  }

  /// Reference-counted start for UI consumers (`DesktopIconsLayer`). When the
  /// last consumer calls [release], all directory and trash watchers are torn
  /// down via [stop] so disabling Desktop Icons leaves zero background watches.
  Future<void> acquire({
    bool preferChinese = false,
    bool showHidden = false,
  }) {
    _activeConsumers++;
    return start(preferChinese: preferChinese, showHidden: showHidden);
  }

  /// Releases one consumer acquired via [acquire], calling [stop] when no
  /// consumers remain.
  Future<void> release() async {
    if (_activeConsumers > 0) _activeConsumers--;
    if (_activeConsumers == 0) await stop();
  }

  /// Stops active watchers without permanently disposing this service so a
  /// future [start] or [acquire] cleanly resumes monitoring.
  Future<void> stop() async {
    _started = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _dirWatch?.cancel();
    _dirWatch = null;
    await _parentWatch?.cancel();
    _parentWatch = null;
    await _trashWatcher?.dispose();
    _trashWatcher = null;
  }

  /// Stops all watchers cleanly.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _activeConsumers = 0;
    await stop();
  }

  /// Coalesced async scan of [desktopDir] and trash count.
  ///
  /// Callers awaiting [refresh] while a scan is already in flight wait until
  /// the coalesced rescan completes so [items] reflects all prior mutations.
  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    final existing = _activeScan;
    if (existing != null) {
      _rescanRequested = true;
      return existing;
    }
    final future = _runScanLoop();
    _activeScan = future;
    return future;
  }

  Future<void> _runScanLoop() async {
    try {
      do {
        _rescanRequested = false;
        final nextDir = _desktopDirOverride ?? resolveXdgDesktopDir();
        if (nextDir != _desktopDir) {
          _desktopDir = nextDir;
          await _attachWatchers();
        }
        final scanned = await scanDirectory(
          _desktopDir,
          preferChinese: _preferChinese,
          showHidden: _showHidden,
          maxEntries: maxEntries,
        );
        final trashRoots = await resolveAllTrashRoots();
        final trashCnt = await countTrashItems(trashRoots);
        if (_disposed) return;
        _items = await _attachTags(scanned);
        _trashCount = trashCnt;
        // Kick async MIME + icon theme indexing for newly discovered entries.
        unawaited(
          MimeIconResolver.request(
            scanned.map((e) => e.path),
            iconNames: <String>[
              for (final e in scanned)
                if (e.iconName.isNotEmpty) e.iconName,
              'folder',
              'user-home',
              'user-trash',
              'user-trash-full',
              'drive-removable-media',
            ],
            onResolved: () {
              if (!_disposed) changes.notify();
            },
          ),
        );
        changes.notify();
      } while (_rescanRequested && !_disposed);
    } finally {
      _activeScan = null;
    }
  }

  /// Attaches `user.xdg.tags` labels to scanned items in one batch call.
  ///
  /// Only real files are queried; the whole desktop costs a single `getfattr`
  /// per 120 entries, and a machine without the attribute simply gets none.
  static Future<List<DesktopFileItem>> _attachTags(
    List<DesktopFileItem> items,
  ) async {
    final paths = <String>[
      for (final it in items)
        if (!it.isVirtual && it.path.startsWith('/')) it.path,
    ];
    if (paths.isEmpty) return items;
    final Map<String, List<String>> tags;
    try {
      tags = await readDesktopTagsBatch(paths);
    } on Object {
      return items;
    }
    if (tags.isEmpty) return items;
    return <DesktopFileItem>[
      for (final it in items)
        if (tags[it.path] == null)
          it
        else
          DesktopFileItem(
            id: it.id,
            path: it.path,
            name: it.name,
            displayName: it.displayName,
            kind: it.kind,
            extension: it.extension,
            sizeBytes: it.sizeBytes,
            modifiedMs: it.modifiedMs,
            iconName: it.iconName,
            thumbnailPath: it.thumbnailPath,
            isHidden: it.isHidden,
            isExecutable: it.isExecutable,
            isBrokenLink: it.isBrokenLink,
            desktopUrl: it.desktopUrl,
            devicePath: it.devicePath,
            trashCount: it.trashCount,
            tags: tags[it.path]!,
          ),
    ];
  }

  /// Pure scan helper exposed for unit testing against temporary directories.
  static Future<List<DesktopFileItem>> scanDirectory(
    String dirPath, {
    bool preferChinese = false,
    bool showHidden = false,
    int maxEntries = 256,
  }) async {
    final dir = Directory(dirPath);
    try {
      if (!await dir.exists()) return const <DesktopFileItem>[];
    } on FileSystemException {
      return const <DesktopFileItem>[];
    }

    final result = <DesktopFileItem>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (result.length >= maxEntries) break;
        final path = entity.path;
        final name = _basename(path);
        if (name.isEmpty) continue;
        final hidden = name.startsWith('.') ||
            name.endsWith('~') ||
            name == 'desktop.ini';
        if (hidden && !showHidden) continue;

        final linkType = await FileSystemEntity.type(path, followLinks: false);
        final resolvedType = linkType == FileSystemEntityType.link
            ? await FileSystemEntity.type(path, followLinks: true)
            : linkType;
        final brokenLink = linkType == FileSystemEntityType.link &&
            resolvedType == FileSystemEntityType.notFound;

        FileStat? stat;
        try {
          stat = await FileStat.stat(path);
        } on FileSystemException {
          stat = null;
        }
        final sizeBytes = stat?.size ?? 0;
        final modifiedMs = stat?.modified.millisecondsSinceEpoch ?? 0;
        final isExec = stat != null && (stat.mode & 0x49) != 0;

        if (resolvedType == FileSystemEntityType.directory) {
          result.add(
            DesktopFileItem(
              id: 'file:$name',
              path: path,
              name: name,
              displayName: name,
              kind: DesktopItemKind.directory,
              sizeBytes: sizeBytes,
              modifiedMs: modifiedMs,
              iconName: 'folder',
              isHidden: hidden,
              isBrokenLink: brokenLink,
            ),
          );
          continue;
        }

        final ext = _extOf(name);
        if (ext == 'desktop' && !brokenLink) {
          ParsedDesktopEntry? parsed;
          try {
            final raw = await File(path).readAsString();
            parsed = parseDesktopEntryContent(raw);
          } catch (_) {
            parsed = null;
          }
          if (parsed != null) {
            if ((parsed.hidden || parsed.noDisplay) && !showHidden) continue;
            result.add(
              DesktopFileItem(
                id: 'file:$name',
                path: path,
                name: name,
                displayName: parsed.displayName(zh: preferChinese),
                kind: DesktopItemKind.desktopEntry,
                extension: ext,
                sizeBytes: sizeBytes,
                modifiedMs: modifiedMs,
                iconName: parsed.icon,
                isHidden: hidden,
                isExecutable: isExec,
                desktopUrl: parsed.url,
              ),
            );
            continue;
          }
        }

        String? thumb;
        if (!brokenLink) {
          thumb = await lookupFreedesktopThumbnail(path);
          if (thumb == null &&
              _directRasterExts.contains(ext) &&
              sizeBytes > 0 &&
              sizeBytes <= 16 * 1024 * 1024) {
            thumb = path;
          }
        }

        result.add(
          DesktopFileItem(
            id: 'file:$name',
            path: path,
            name: name,
            displayName: name,
            kind: linkType == FileSystemEntityType.link
                ? DesktopItemKind.symlink
                : DesktopItemKind.file,
            extension: ext,
            sizeBytes: sizeBytes,
            modifiedMs: modifiedMs,
            thumbnailPath: thumb,
            isHidden: hidden,
            isExecutable: isExec,
            isBrokenLink: brokenLink,
          ),
        );
      }
    } on FileSystemException {
      return result;
    }

    result.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return result;
  }

  /// Grants user execute permission (`chmod u+x`) on a `.desktop` shortcut so
  /// it becomes launchable via `gio launch` (matching GNOME / KDE trust model).
  Future<DesktopFileOpResult> allowLaunching(DesktopFileItem item) async {
    if (item.kind != DesktopItemKind.desktopEntry || item.isVirtual) {
      return const DesktopFileOpResult(ok: false, error: 'Not a desktop entry');
    }
    final res = await runDetached(
      'chmod',
      <String>['u+x', '--', item.path],
      timeout: const Duration(seconds: 5),
    );
    if (res.exitCode == 0) {
      await refresh();
      return DesktopFileOpResult(ok: true, path: item.path);
    }
    return DesktopFileOpResult(
      ok: false,
      error: 'chmod u+x exited with ${res.exitCode}',
    );
  }

  /// Opens a desktop item following freedesktop conventions (`gio launch` for
  /// trusted `.desktop`, `xdg-open` for files/folders/URLs/Trash).
  Future<bool> openItem(DesktopFileItem item) async {
    final env = WaylandDisplay.openerEnvironment();
    if (item.kind == DesktopItemKind.virtualTrash) {
      return spawnDetachedFireAndForget(
        'xdg-open',
        const <String>['trash:///'],
        environment: env,
      );
    }
    if (item.kind == DesktopItemKind.desktopEntry) {
      if (item.desktopUrl.isNotEmpty) {
        return spawnDetachedFireAndForget(
          'xdg-open',
          <String>[item.desktopUrl],
          environment: env,
        );
      }
      if (item.isExecutable && resolveCommandPath('gio') != null) {
        return spawnDetachedFireAndForget(
          'gio',
          <String>['launch', item.path],
          environment: env,
        );
      }
    }
    return spawnDetachedFireAndForget(
      'xdg-open',
      <String>[item.path],
      environment: env,
    );
  }

  /// Moves [paths] to freedesktop Trash via `gio trash` (never raw delete).
  Future<DesktopFileOpResult> trashItems(List<String> paths) async {
    final clean = <String>[
      for (final p in paths)
        if (p.trim().isNotEmpty && p.startsWith('/')) p.trim(),
    ];
    if (clean.isEmpty) {
      return const DesktopFileOpResult(ok: false, error: 'No valid paths');
    }
    final res = await runDetached(
      'gio',
      <String>['trash', '--', ...clean],
      timeout: const Duration(seconds: 12),
    );
    if (res.exitCode == 0) {
      shellDesktopUndoStack.recordTrash(clean);
      unawaited(refresh());
      return const DesktopFileOpResult(ok: true);
    }
    return DesktopFileOpResult(
      ok: false,
      error: 'gio trash exited with ${res.exitCode}',
    );
  }

  /// Empties freedesktop Trash via `gio trash --empty`.
  Future<DesktopFileOpResult> emptyTrash() async {
    final res = await runDetached(
      'gio',
      const <String>['trash', '--empty'],
      timeout: const Duration(seconds: 15),
    );
    if (res.exitCode == 0) {
      unawaited(refresh());
      return const DesktopFileOpResult(ok: true);
    }
    return DesktopFileOpResult(
      ok: false,
      error: 'gio trash --empty exited with ${res.exitCode}',
    );
  }

  /// Safely renames a real desktop item within its parent directory.
  Future<DesktopFileOpResult> renameItem(
    DesktopFileItem item,
    String nextName,
  ) async {
    if (!item.canRename) {
      return const DesktopFileOpResult(ok: false, error: 'Virtual item');
    }
    final trimmed = nextName.trim();
    if (!isValidDesktopFileName(trimmed)) {
      return const DesktopFileOpResult(ok: false, error: 'Invalid filename');
    }
    if (trimmed == item.name) {
      return DesktopFileOpResult(ok: true, path: item.path);
    }
    final parent = _parentDir(item.path);
    if (parent == null) {
      return const DesktopFileOpResult(ok: false, error: 'No parent dir');
    }
    final dest = '$parent/$trimmed';
    if (await FileSystemEntity.type(dest, followLinks: false) !=
        FileSystemEntityType.notFound) {
      return const DesktopFileOpResult(ok: false, error: 'Already exists');
    }
    try {
      final type = await FileSystemEntity.type(item.path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        await Directory(item.path).rename(dest);
      } else if (type == FileSystemEntityType.link) {
        await Link(item.path).rename(dest);
      } else {
        await File(item.path).rename(dest);
      }
      shellDesktopUndoStack.recordRename(fromPath: item.path, toPath: dest);
      unawaited(refresh());
      return DesktopFileOpResult(ok: true, path: dest);
    } on FileSystemException catch (e) {
      return DesktopFileOpResult(ok: false, error: e.message);
    }
  }

  /// Creates a new uniquely named folder inside [desktopDir].
  Future<DesktopFileOpResult> createNewFolder({
    required bool zh,
    String? baseName,
  }) async {
    final dir = desktopDir;
    try {
      await Directory(dir).create(recursive: true);
      final target = resolveNonCollidingDesktopPath(
        dir,
        baseName ?? (zh ? '新建文件夹' : 'Untitled Folder'),
      );
      await Directory(target).create();
      unawaited(refresh());
      return DesktopFileOpResult(ok: true, path: target);
    } on FileSystemException catch (e) {
      return DesktopFileOpResult(ok: false, error: e.message);
    }
  }

  /// Creates a new uniquely named empty text document inside [desktopDir].
  Future<DesktopFileOpResult> createNewTextFile({
    required bool zh,
    String? baseName,
  }) async {
    final dir = desktopDir;
    try {
      await Directory(dir).create(recursive: true);
      final target = resolveNonCollidingDesktopPath(
        dir,
        baseName ?? (zh ? '新建文本文档.txt' : 'Untitled.txt'),
      );
      await File(target).create();
      unawaited(refresh());
      return DesktopFileOpResult(ok: true, path: target);
    } on FileSystemException catch (e) {
      return DesktopFileOpResult(ok: false, error: e.message);
    }
  }

  /// Creates a new uniquely named empty Markdown note inside [desktopDir].
  Future<DesktopFileOpResult> createNewMarkdownFile({
    required bool zh,
    String? baseName,
  }) async {
    final dir = desktopDir;
    try {
      await Directory(dir).create(recursive: true);
      final target = resolveNonCollidingDesktopPath(
        dir,
        baseName ?? (zh ? '新建笔记.md' : 'Untitled.md'),
      );
      await File(target).create();
      unawaited(refresh());
      return DesktopFileOpResult(ok: true, path: target);
    } on FileSystemException catch (e) {
      return DesktopFileOpResult(ok: false, error: e.message);
    }
  }

  static const Set<String> _scriptExts = <String>{
    'sh',
    'bash',
    'zsh',
    'fish',
    'py',
    'rb',
    'pl',
  };

  /// Returns whether [item] is a runnable plain script or native executable
  /// eligible for a top-level "Run" context menu action.
  bool isRunnableScriptOrBinary(DesktopFileItem item) {
    if (item.kind != DesktopItemKind.file || item.isVirtual || item.isBrokenLink) {
      return false;
    }
    return item.isExecutable || _scriptExts.contains(item.extension);
  }

  /// Executes a native ELF binary directly or runs a script inside the user's
  /// terminal emulator so stdout/stderr remain visible.
  Future<bool> runExecutableItem(DesktopFileItem item) async {
    if (!isRunnableScriptOrBinary(item)) return false;
    final env = WaylandDisplay.openerEnvironment();
    final parent = _parentDir(item.path) ?? desktopDir;
    List<int> head = const <int>[];
    try {
      final raf = await File(item.path).open();
      try {
        head = await raf.read(4);
      } finally {
        await raf.close();
      }
    } catch (_) {
      head = const <int>[];
    }
    final isElf =
        head.length >= 4 &&
        head[0] == 0x7f &&
        head[1] == 0x45 &&
        head[2] == 0x4c &&
        head[3] == 0x46;
    if (isElf && item.isExecutable) {
      return spawnDetachedFireAndForget(
        item.path,
        const <String>[],
        environment: env,
      );
    }
    final hasShebang = head.length >= 2 && head[0] == 0x23 && head[1] == 0x21;
    final String shellSnippet;
    if (item.isExecutable && hasShebang) {
      shellSnippet = r'"$1"; printf "\n[Exited: %s — press Enter]" "$?"; read _';
    } else if (item.extension == 'py') {
      shellSnippet =
          r'python3 "$1"; printf "\n[Exited: %s — press Enter]" "$?"; read _';
    } else {
      shellSnippet =
          r'sh "$1"; printf "\n[Exited: %s — press Enter]" "$?"; read _';
    }
    return launchCommandInTerminal(
      <String>['sh', '-c', shellSnippet, '_', item.path],
      workingDirectory: parent,
    );
  }

  /// Copies newline-separated absolute paths of [paths] as plain text into the
  /// Wayland clipboard (`wl-copy`).
  Future<bool> copyPathsAsText(List<String> paths) async {
    final clean = <String>[
      for (final p in paths)
        if (p.trim().startsWith('/')) _stripTrailingSlash(p.trim()),
    ];
    if (clean.isEmpty) return false;
    return copyTextToClipboard(clean.join('\n'));
  }

  /// Copies arbitrary plain text to the Wayland clipboard.
  ///
  /// Used by "Copy as Link", which needs `file://` URIs rather than bare paths.
  Future<bool> copyTextToClipboard(String text) async {
    if (text.isEmpty) return false;
    if (resolveCommandPath('wl-copy') == null) return false;
    final res = await runDetached(
      'sh',
      const <String>['-c', 'wl-copy --type text/plain >/dev/null 2>&1'],
      input: text,
      environment: WaylandDisplay.openerEnvironment(),
      timeout: const Duration(seconds: 3),
    );
    return res.exitCode == 0;
  }

  /// Moves [sourcePaths] into [targetFolderPath], rejecting self/descendant cycles.
  Future<DesktopFileOpResult> moveIntoFolder(
    List<String> sourcePaths,
    String targetFolderPath,
  ) async {
    final targetDir = _stripTrailingSlash(targetFolderPath);
    if (await FileSystemEntity.type(targetDir, followLinks: true) !=
        FileSystemEntityType.directory) {
      return const DesktopFileOpResult(ok: false, error: 'Target not a folder');
    }
    final movedPairs = <({String from, String to})>[];
    for (final raw in sourcePaths) {
      final src = _stripTrailingSlash(raw);
      if (src.isEmpty || src == targetDir || targetDir.startsWith('$src/')) {
        continue;
      }
      final dest = resolveNonCollidingDesktopPath(targetDir, _basename(src));
      try {
        final type = await FileSystemEntity.type(src, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          await Directory(src).rename(dest);
        } else if (type == FileSystemEntityType.link) {
          await Link(src).rename(dest);
        } else if (type == FileSystemEntityType.file) {
          await File(src).rename(dest);
        } else {
          continue;
        }
        movedPairs.add((from: src, to: dest));
      } on FileSystemException {
        // Cross-device rename fallback via `mv`.
        final res = await runDetached('mv', <String>['--', src, dest]);
        if (res.exitCode == 0) movedPairs.add((from: src, to: dest));
      }
    }
    if (movedPairs.isNotEmpty) {
      shellDesktopUndoStack.recordMove(movedPairs);
      unawaited(refresh());
    }
    return DesktopFileOpResult(ok: movedPairs.isNotEmpty);
  }

  /// Copies or cuts [paths] into both the in-process desktop file clipboard
  /// (for immediate Cut visual dimming) and the Wayland clipboard
  /// (`x-special/gnome-copied-files`) for file-manager interoperability.
  Future<bool> copyItemsToClipboard(
    List<String> paths, {
    bool cut = false,
  }) async {
    final clean = <String>[
      for (final p in paths)
        if (p.trim().startsWith('/')) _stripTrailingSlash(p.trim()),
    ];
    if (clean.isEmpty) return false;
    _clipboardPaths = List<String>.unmodifiable(clean);
    _clipboardIsCut = cut;
    changes.notify();
    final encoded = encodeGnomeCopiedFiles(clean, cut: cut);
    if (encoded.isNotEmpty && resolveCommandPath('wl-copy') != null) {
      // Redirect stdio to /dev/null so wl-copy's background clipboard daemon
      // never holds the runner's output stream open until timeout.
      await runDetached(
        'sh',
        const <String>[
          '-c',
          'wl-copy --type x-special/gnome-copied-files >/dev/null 2>&1',
        ],
        input: encoded,
        environment: WaylandDisplay.openerEnvironment(),
        timeout: const Duration(seconds: 3),
      );
    }
    return true;
  }

  /// Reads the active file clipboard (preferring external Wayland
  /// `x-special/gnome-copied-files` / `text/uri-list`, falling back to internal
  /// desktop clipboard) and pastes into [targetDirPath] (default [desktopDir]).
  Future<DesktopFileOpResult> pasteIntoDirectory({
    String? targetDirPath,
  }) async {
    final destDir = _stripTrailingSlash(targetDirPath ?? desktopDir);
    DesktopFileClipboardPayload? payload;
    if (resolveCommandPath('wl-paste') != null) {
      final env = WaylandDisplay.openerEnvironment();
      final gnomeRes = await runDetached(
        'wl-paste',
        const <String>['--no-newline', '--type', 'x-special/gnome-copied-files'],
        environment: env,
        timeout: const Duration(seconds: 2),
      );
      if (gnomeRes.exitCode == 0 && gnomeRes.stdout.trim().isNotEmpty) {
        payload = parseGnomeCopiedFiles(gnomeRes.stdout);
      }
      if (payload == null) {
        final uriRes = await runDetached(
          'wl-paste',
          const <String>['--no-newline', '--type', 'text/uri-list'],
          environment: env,
          timeout: const Duration(seconds: 2),
        );
        if (uriRes.exitCode == 0 && uriRes.stdout.trim().isNotEmpty) {
          payload = parseUriListClipboard(uriRes.stdout);
        }
      }
    }
    payload ??= _clipboardPaths.isNotEmpty
        ? DesktopFileClipboardPayload(
            isCut: _clipboardIsCut,
            paths: _clipboardPaths,
          )
        : null;
    if (payload == null || payload.paths.isEmpty) {
      return const DesktopFileOpResult(ok: false, error: 'Clipboard empty');
    }

    await Directory(destDir).create(recursive: true);
    var pastedAny = false;
    String? lastPath;
    for (final raw in payload.paths) {
      final src = _stripTrailingSlash(raw);
      if (src.isEmpty || src == destDir || destDir.startsWith('$src/')) {
        continue;
      }
      if (await FileSystemEntity.type(src, followLinks: false) ==
          FileSystemEntityType.notFound) {
        continue;
      }
      final sameParent = _parentDir(src) == destDir;
      if (payload.isCut && sameParent) continue;
      final dest = resolveNonCollidingDesktopPath(destDir, _basename(src));
      final res = payload.isCut
          ? await runDetached('mv', <String>['--', src, dest])
          : await runDetached('cp', <String>['-a', '--', src, dest]);
      if (res.exitCode == 0) {
        pastedAny = true;
        lastPath = dest;
      }
    }
    if (pastedAny && payload.isCut) {
      _clipboardPaths = const <String>[];
      _clipboardIsCut = false;
    }
    if (pastedAny) await refresh();
    return DesktopFileOpResult(ok: pastedAny, path: lastPath);
  }

  /// Duplicates [paths] in place inside their parent directory with collision-free
  /// names (matching macOS Finder `Cmd+D` / Duplicate).
  Future<DesktopFileOpResult> duplicateItems(List<String> paths) async {
    var okAny = false;
    String? lastPath;
    for (final raw in paths) {
      final src = _stripTrailingSlash(raw.trim());
      final parent = _parentDir(src);
      if (parent == null || src.isEmpty) continue;
      if (await FileSystemEntity.type(src, followLinks: false) ==
          FileSystemEntityType.notFound) {
        continue;
      }
      final dest = resolveNonCollidingDesktopPath(parent, _basename(src));
      final res = await runDetached('cp', <String>['-a', '--', src, dest]);
      if (res.exitCode == 0) {
        okAny = true;
        lastPath = dest;
      }
    }
    if (okAny) await refresh();
    return DesktopFileOpResult(ok: okAny, path: lastPath);
  }

  /// Opens the user's detected terminal emulator in [dirPath] (default [desktopDir]).
  Future<bool> openInTerminal([String? dirPath]) =>
      launchSystemTerminalInDirectory(dirPath ?? desktopDir);

  /// Delegates "Show in File Manager" to standard `org.freedesktop.FileManager1`.
  Future<bool> showInFileManager(List<String> paths) async {
    final env = WaylandDisplay.openerEnvironment();
    final uris = _toFileUris(paths);
    if (uris.isEmpty) {
      return spawnDetachedFireAndForget(
        'xdg-open',
        <String>[desktopDir],
        environment: env,
      );
    }
    if (resolveCommandPath('gdbus') != null) {
      final ok = await spawnDetachedFireAndForget(
        'gdbus',
        <String>[
          'call',
          '--session',
          '--dest',
          'org.freedesktop.FileManager1',
          '--object-path',
          '/org/freedesktop/FileManager1',
          '--method',
          'org.freedesktop.FileManager1.ShowItems',
          _formatGVariantStringArray(uris),
          '',
        ],
        environment: env,
      );
      if (ok) return true;
    }
    final fallbackDir = _parentDir(paths.first) ?? desktopDir;
    return spawnDetachedFireAndForget(
      'xdg-open',
      <String>[fallbackDir],
      environment: env,
    );
  }

  /// Delegates "Properties / Get Info" to standard `org.freedesktop.FileManager1`.
  Future<bool> showProperties(List<String> paths) async {
    final uris = _toFileUris(paths);
    if (uris.isEmpty) return false;
    if (resolveCommandPath('gdbus') != null) {
      return spawnDetachedFireAndForget(
        'gdbus',
        <String>[
          'call',
          '--session',
          '--dest',
          'org.freedesktop.FileManager1',
          '--object-path',
          '/org/freedesktop/FileManager1',
          '--method',
          'org.freedesktop.FileManager1.ShowItemProperties',
          _formatGVariantStringArray(uris),
          '',
        ],
        environment: WaylandDisplay.openerEnvironment(),
      );
    }
    return showInFileManager(paths);
  }

  /// Decodes either a plain absolute path or an RFC 2483 `file://` URI.
  static String? decodeDroppedFilePath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) return null;
    if (trimmed.startsWith('file://')) {
      try {
        final uri = Uri.parse(trimmed);
        final local = uri.toFilePath();
        return local.startsWith('/') ? local : null;
      } catch (_) {
        return null;
      }
    }
    return trimmed.startsWith('/') ? trimmed : null;
  }

  Future<void> _attachWatchers() async {
    await _dirWatch?.cancel();
    _dirWatch = null;
    await _parentWatch?.cancel();
    _parentWatch = null;
    if (_disposed || _desktopDir.isEmpty) return;

    final dir = Directory(_desktopDir);
    try {
      if (await dir.exists()) {
        _dirWatch = dir.watch().listen(
          (_) => _scheduleRefresh(),
          onError: (_) {},
          onDone: () {
            if (!_disposed) _scheduleRefresh();
          },
        );
        return;
      }
    } on FileSystemException {
      // Fall through to parent watcher.
    } on UnsupportedError {
      return;
    }

    final parent = _parentDir(_desktopDir);
    if (parent != null) {
      final pDir = Directory(parent);
      try {
        if (await pDir.exists()) {
          final targetBase = _basename(_desktopDir);
          _parentWatch = pDir.watch().listen(
            (ev) {
              if (_basename(ev.path) == targetBase) {
                unawaited(_attachWatchers());
                _scheduleRefresh();
              }
            },
            onError: (_) {},
          );
        }
      } catch (_) {}
    }
  }

  Future<void> _startTrashWatcher() async {
    final watcher = DockTrashWatcher(
      resolveRoots: () => resolveAllTrashRoots(),
      mountWatchDirs: defaultTrashMountWatchDirs(Platform.environment),
      onChange: _scheduleRefresh,
    );
    _trashWatcher = watcher;
    await watcher.start();
  }

  void _scheduleRefresh() {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      _debounceTimer = null;
      if (!_disposed) unawaited(refresh());
    });
  }

  static List<String> _toFileUris(List<String> paths) => <String>[
    for (final p in paths)
      if (p.trim().startsWith('/')) Uri.file(p.trim()).toString(),
  ];

  static String _formatGVariantStringArray(List<String> values) {
    final escaped = values.map(
      (v) => "'${v.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'",
    );
    return '[${escaped.join(', ')}]';
  }
}

/// Shared singleton [DesktopFilesService] used by the desktop icons layer.
final DesktopFilesService shellDesktopFilesService = DesktopFilesService();

/// Additional batch folder helpers for [DesktopFilesService].
extension DesktopFilesServiceBatchOps on DesktopFilesService {
  /// Imports dropped paths / `file://` URIs into [desktopDir].
  ///
  /// When [smartSameFsMove] is true (macOS Finder semantics), non-transient
  /// sources on the same writable filesystem are atomically moved via
  /// `rename(2)` and recorded in [shellDesktopUndoStack]; cross-device,
  /// read-only, or `/tmp` app-staging sources safely fall back to `cp -a`.
  /// Pass [autoRefresh] `false` when the caller pre-places target coordinates
  /// before calling [refresh] to eliminate any 1-frame slot jump.
  Future<List<String>> importDroppedPaths(
    List<String> rawPathsOrUris, {
    bool move = false,
    bool smartSameFsMove = false,
    bool autoRefresh = true,
  }) async {
    final dir = _stripTrailingSlash(desktopDir);
    await Directory(dir).create(recursive: true);
    final imported = <String>[];
    final movedPairs = <({String from, String to})>[];
    for (final raw in rawPathsOrUris) {
      final path = DesktopFilesService.decodeDroppedFilePath(raw);
      if (path == null) continue;
      final clean = _stripTrailingSlash(path);
      if (clean.isEmpty || clean == dir || dir.startsWith('$clean/')) continue;
      if (_parentDir(clean) == dir) {
        imported.add(clean);
        continue;
      }
      final dest = resolveNonCollidingDesktopPath(dir, _basename(clean));
      final tryMove =
          move ||
          (smartSameFsMove && !shouldProtectTransientSource(clean, dir));
      if (tryMove && await tryAtomicSameFsMove(clean, dest)) {
        imported.add(dest);
        movedPairs.add((from: clean, to: dest));
        continue;
      }
      if (move) {
        final res = await runDetached('mv', <String>['--', clean, dest]);
        if (res.exitCode == 0) {
          imported.add(dest);
          movedPairs.add((from: clean, to: dest));
        }
        continue;
      }
      final res = await runDetached('cp', <String>['-a', '--', clean, dest]);
      if (res.exitCode == 0) imported.add(dest);
    }
    if (movedPairs.isNotEmpty) {
      shellDesktopUndoStack.recordMove(movedPairs);
    }
    if (autoRefresh && imported.isNotEmpty) unawaited(refresh());
    return imported;
  }

  /// Copies [sourcePaths] into [targetFolderPath], rejecting self/descendant cycles.
  Future<DesktopFileOpResult> copyIntoFolder(
    List<String> sourcePaths,
    String targetFolderPath,
  ) async {
    final targetDir = _stripTrailingSlash(targetFolderPath);
    if (await FileSystemEntity.type(targetDir, followLinks: true) !=
        FileSystemEntityType.directory) {
      return const DesktopFileOpResult(ok: false, error: 'Target not a folder');
    }
    var copiedAny = false;
    for (final raw in sourcePaths) {
      final src = _stripTrailingSlash(raw);
      if (src.isEmpty || src == targetDir || targetDir.startsWith('$src/')) {
        continue;
      }
      final dest = resolveNonCollidingDesktopPath(targetDir, _basename(src));
      final res = await runDetached('cp', <String>['-a', '--', src, dest]);
      if (res.exitCode == 0) copiedAny = true;
    }
    if (copiedAny) unawaited(refresh());
    return DesktopFileOpResult(ok: copiedAny);
  }

  /// Imports [sourcePaths] into [targetFolderPath] using macOS Finder
  /// semantics: atomic same-filesystem `rename(2)` with undo history when
  /// [forceCopy] is false and the source is not in a transient temp folder,
  /// safely falling back to `cp -a` across filesystems or read-only sources.
  Future<DesktopFileOpResult> importIntoFolder(
    List<String> sourcePaths,
    String targetFolderPath, {
    bool forceCopy = false,
  }) async {
    if (forceCopy) return copyIntoFolder(sourcePaths, targetFolderPath);
    final targetDir = _stripTrailingSlash(targetFolderPath);
    if (await FileSystemEntity.type(targetDir, followLinks: true) !=
        FileSystemEntityType.directory) {
      return const DesktopFileOpResult(ok: false, error: 'Target not a folder');
    }
    var okAny = false;
    final movedPairs = <({String from, String to})>[];
    for (final raw in sourcePaths) {
      final src = _stripTrailingSlash(raw);
      if (src.isEmpty ||
          src == targetDir ||
          targetDir.startsWith('$src/') ||
          _parentDir(src) == targetDir) {
        continue;
      }
      final dest = resolveNonCollidingDesktopPath(targetDir, _basename(src));
      if (!shouldProtectTransientSource(src, targetDir) &&
          await tryAtomicSameFsMove(src, dest)) {
        okAny = true;
        movedPairs.add((from: src, to: dest));
        continue;
      }
      final res = await runDetached('cp', <String>['-a', '--', src, dest]);
      if (res.exitCode == 0) okAny = true;
    }
    if (movedPairs.isNotEmpty) {
      shellDesktopUndoStack.recordMove(movedPairs);
    }
    if (okAny) unawaited(refresh());
    return DesktopFileOpResult(ok: okAny);
  }

  /// Creates a new folder on the Desktop and moves [sourcePaths] into it in
  /// one atomic undoable step (matching macOS Finder's "New Folder with
  /// Selection").
  Future<DesktopFileOpResult> createNewFolderWithItems(
    List<String> sourcePaths, {
    required bool zh,
  }) async {
    final clean = <String>[
      for (final p in sourcePaths)
        if (p.trim().startsWith('/')) _stripTrailingSlash(p.trim()),
    ];
    if (clean.isEmpty) {
      return const DesktopFileOpResult(ok: false, error: 'No items selected');
    }
    final dir = desktopDir;
    try {
      await Directory(dir).create(recursive: true);
      final targetDir = resolveNonCollidingDesktopPath(
        dir,
        zh ? '包含所选项目的新建文件夹' : 'New Folder With Items',
      );
      await Directory(targetDir).create();
      final movedPairs = <({String from, String to})>[];
      for (final src in clean) {
        if (src == targetDir || targetDir.startsWith('$src/')) continue;
        final dest = resolveNonCollidingDesktopPath(targetDir, _basename(src));
        try {
          final type = await FileSystemEntity.type(src, followLinks: false);
          if (type == FileSystemEntityType.directory) {
            await Directory(src).rename(dest);
          } else if (type == FileSystemEntityType.link) {
            await Link(src).rename(dest);
          } else if (type == FileSystemEntityType.file) {
            await File(src).rename(dest);
          } else {
            continue;
          }
          movedPairs.add((from: src, to: dest));
        } on FileSystemException {
          final res = await runDetached('mv', <String>['--', src, dest]);
          if (res.exitCode == 0) movedPairs.add((from: src, to: dest));
        }
      }
      if (movedPairs.isEmpty) {
        try {
          await Directory(targetDir).delete();
        } on FileSystemException {
          // Ignore cleanup error.
        }
        return const DesktopFileOpResult(ok: false, error: 'Move failed');
      }
      shellDesktopUndoStack.recordMove(movedPairs, createdDirPath: targetDir);
      unawaited(refresh());
      return DesktopFileOpResult(ok: true, path: targetDir);
    } on FileSystemException catch (e) {
      return DesktopFileOpResult(ok: false, error: e.message);
    }
  }
}

String _stripTrailingSlash(String path) =>
    path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;

String _basename(String path) {
  final clean = _stripTrailingSlash(path);
  final slash = clean.lastIndexOf('/');
  return slash >= 0 ? clean.substring(slash + 1) : clean;
}

String? _parentDir(String path) {
  final clean = _stripTrailingSlash(path);
  final slash = clean.lastIndexOf('/');
  if (slash <= 0) return slash == 0 ? '/' : null;
  return clean.substring(0, slash);
}

String _extOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 || dot == name.length - 1
      ? ''
      : name.substring(dot + 1).toLowerCase();
}

// ── Minimal RFC 1321 MD5 (for freedesktop Thumbnail Managing Standard URIs) ───

const List<int> _md5Shift = <int>[
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

const List<int> _md5K = <int>[
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
  0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
  0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
  0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
  0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
  0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
  0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
  0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
  0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
];

String _md5Hex(List<int> input) {
  final msgLen = input.length;
  final padLen = ((56 - (msgLen + 1) % 64) + 64) % 64;
  final buf = Uint8List(msgLen + 1 + padLen + 8);
  buf.setRange(0, msgLen, input);
  buf[msgLen] = 0x80;
  final bd = ByteData.sublistView(buf);
  final bitLen = msgLen * 8;
  bd.setUint32(buf.length - 8, bitLen & 0xffffffff, Endian.little);
  bd.setUint32(buf.length - 4, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.little);

  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;

  final m = Uint32List(16);
  for (var offset = 0; offset < buf.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      m[i] = bd.getUint32(offset + i * 4, Endian.little);
    }
    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;
    for (var i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | ((~b & 0xffffffff) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d & 0xffffffff) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & 0xffffffff));
        g = (7 * i) % 16;
      }
      final tmp = (a + f + _md5K[i] + m[g]) & 0xffffffff;
      final s = _md5Shift[i];
      final rot = ((tmp << s) | (tmp >>> (32 - s))) & 0xffffffff;
      a = d;
      d = c;
      c = b;
      b = (b + rot) & 0xffffffff;
    }
    a0 = (a0 + a) & 0xffffffff;
    b0 = (b0 + b) & 0xffffffff;
    c0 = (c0 + c) & 0xffffffff;
    d0 = (d0 + d) & 0xffffffff;
  }

  final out = Uint8List(16);
  final obd = ByteData.sublistView(out);
  obd.setUint32(0, a0, Endian.little);
  obd.setUint32(4, b0, Endian.little);
  obd.setUint32(8, c0, Endian.little);
  obd.setUint32(12, d0, Endian.little);
  final sb = StringBuffer();
  for (final byte in out) {
    sb.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}
