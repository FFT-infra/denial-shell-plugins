import 'dart:io' show Directory, File, FileSystemException, Platform;

import 'package:denial_services/detached_run.dart';

import 'dock_desktop_actions.dart';

/// Parsed `.desktop` entry fields needed for MIME-aware file dropping.
class DesktopDropEntry {
  const DesktopDropEntry({required this.exec, required this.mimeTypes});

  final String exec;
  final List<String> mimeTypes;
}

/// MIME-type matching and `.desktop` `Exec=` expansion for opening dropped
/// files with Dock applications, including XDG MIME subclass inheritance.
abstract final class DockMimeDrop {
  static Map<String, Set<String>>? _systemSubclasses;
  static final Map<String, DesktopDropEntry?> _desktopCache =
      <String, DesktopDropEntry?>{};
  static final Map<String, String?> _desktopPathCache = <String, String?>{};

  /// Loads parent MIME relationships from `/usr/share/mime/subclasses` lines.
  /// Each non-comment line has the form `<child-mime> <parent-mime>`.
  static Map<String, Set<String>> parseSubclasses(Iterable<String> lines) {
    final parents = <String, Set<String>>{};
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      parents.putIfAbsent(parts[0], () => <String>{}).add(parts[1]);
    }
    return parents;
  }

  static Map<String, Set<String>> _loadSystemSubclasses() {
    if (_systemSubclasses != null) return _systemSubclasses!;
    const candidates = <String>[
      '/usr/share/mime/subclasses',
      '/usr/local/share/mime/subclasses',
    ];
    final combined = <String, Set<String>>{};
    for (final path in candidates) {
      final file = File(path);
      if (!file.existsSync()) continue;
      try {
        final parsed = parseSubclasses(file.readAsLinesSync());
        for (final entry in parsed.entries) {
          combined.putIfAbsent(entry.key, () => <String>{}).addAll(entry.value);
        }
      } on FileSystemException {
        // Ignore unreadable system MIME tables.
      }
    }
    return _systemSubclasses = combined;
  }

  /// Whether [type] is identical to or transitively inherits from [ancestor]
  /// according to the XDG shared-mime-info subclass table.
  static bool inherits(
    String type,
    String ancestor, {
    Map<String, Set<String>>? subclasses,
  }) {
    if (type == ancestor) return true;
    final map = subclasses ?? _loadSystemSubclasses();
    final visited = <String>{type};
    final queue = <String>[type];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      final parents = map[current];
      if (parents == null) continue;
      for (final parent in parents) {
        if (parent == ancestor) return true;
        if (visited.add(parent)) queue.add(parent);
      }
    }
    return false;
  }

  /// Whether any entry in [listed] accepts [type] (exact match, `group/*`
  /// wildcard, or XDG subtype inheritance).
  static bool listsType(
    Iterable<String> listed,
    String type, {
    Map<String, Set<String>>? subclasses,
  }) {
    final normalized = type.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    for (final raw in listed) {
      final entry = raw.trim().toLowerCase();
      if (entry.isEmpty) continue;
      if (entry == normalized ||
          inherits(normalized, entry, subclasses: subclasses)) {
        return true;
      }
      if (entry.endsWith('/*')) {
        final prefix = entry.substring(0, entry.length - 1);
        if (normalized.startsWith(prefix)) return true;
      }
    }
    return false;
  }

  /// Whether an application declaring [listedMimeTypes] can open every MIME
  /// type in [fileMimeTypes].
  static bool opensFiles(
    Iterable<String> listedMimeTypes,
    Iterable<String> fileMimeTypes, {
    Map<String, Set<String>>? subclasses,
  }) {
    final types = fileMimeTypes
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (types.isEmpty) return false;
    return types.every(
      (type) => listsType(listedMimeTypes, type, subclasses: subclasses),
    );
  }

  /// Parses `Exec=` and `MimeType=` from the `[Desktop Entry]` section of a
  /// `.desktop` file.
  static DesktopDropEntry? parseDesktopEntry(Iterable<String> lines) {
    var inMain = false;
    var exec = '';
    final mimeTypes = <String>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        inMain = line == '[Desktop Entry]';
        continue;
      }
      if (!inMain) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      final value = line.substring(eq + 1).trim();
      if (key == 'Exec' && exec.isEmpty) {
        exec = value;
      } else if (key == 'MimeType') {
        for (final part in value.split(';')) {
          final mime = part.trim().toLowerCase();
          if (mime.isNotEmpty) mimeTypes.add(mime);
        }
      }
    }
    if (exec.isEmpty) return null;
    return DesktopDropEntry(exec: exec, mimeTypes: mimeTypes);
  }

  /// Reads and caches [DesktopDropEntry] for [desktopPath].
  static DesktopDropEntry? readDesktopEntry(String desktopPath) {
    if (desktopPath.isEmpty) return null;
    if (_desktopCache.containsKey(desktopPath)) {
      return _desktopCache[desktopPath];
    }
    final file = File(desktopPath);
    if (!file.existsSync()) return _desktopCache[desktopPath] = null;
    try {
      return _desktopCache[desktopPath] = parseDesktopEntry(
        file.readAsLinesSync(),
      );
    } on FileSystemException {
      return _desktopCache[desktopPath] = null;
    }
  }

  /// Expands an XDG `Exec=` command string with [paths] into an argv list.
  static List<String> expandExec(String exec, List<String> paths) {
    final tokens = _tokenizeExec(exec);
    if (tokens.isEmpty) return const <String>[];
    final out = <String>[];
    var injected = false;
    for (final token in tokens) {
      switch (token) {
        case '%f':
          if (paths.isNotEmpty) out.add(paths.first);
          injected = true;
        case '%F':
          out.addAll(paths);
          injected = true;
        case '%u':
          if (paths.isNotEmpty) out.add(Uri.file(paths.first).toString());
          injected = true;
        case '%U':
          for (final p in paths) {
            out.add(Uri.file(p).toString());
          }
          injected = true;
        case '%i' || '%c' || '%k' || '%d' || '%D' || '%n' || '%N' || '%v' || '%m':
          continue;
        default:
          out.add(token.replaceAll('%%', '%'));
      }
    }
    if (!injected && paths.isNotEmpty) {
      out.addAll(paths);
    }
    return out;
  }

  static List<String> _tokenizeExec(String exec) {
    final tokens = <String>[];
    final current = StringBuffer();
    String? quote;
    var escape = false;
    for (var i = 0; i < exec.length; i++) {
      final ch = exec[i];
      if (escape) {
        current.write(ch);
        escape = false;
        continue;
      }
      if (ch == r'\' && quote != "'") {
        escape = true;
        continue;
      }
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          current.write(ch);
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        continue;
      }
      if (ch.trim().isEmpty) {
        if (current.isNotEmpty) {
          tokens.add(current.toString());
          current.clear();
        }
        continue;
      }
      current.write(ch);
    }
    if (current.isNotEmpty) tokens.add(current.toString());
    return tokens;
  }

  /// Synchronous best-effort MIME type inference from directory check and file
  /// extension without spawning external helper processes.
  static String? guessMimeTypeSync(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return null;
    try {
      if (Directory(trimmed).existsSync()) return 'inode/directory';
    } on FileSystemException {
      // Fall through to extension lookup.
    }
    final dot = trimmed.lastIndexOf('.');
    if (dot >= 0 && dot < trimmed.length - 1) {
      final ext = trimmed.substring(dot + 1).toLowerCase();
      return _extMime[ext];
    }
    return null;
  }

  /// Resolves and caches the `.desktop` file path for [appId] across XDG
  /// application directories.
  static String? findDesktopFileSync(
    String appId, {
    Map<String, String>? environment,
  }) {
    final key = appId.trim();
    if (key.isEmpty) return null;
    if (environment == null && _desktopPathCache.containsKey(key)) {
      return _desktopPathCache[key];
    }
    final name = DesktopActions.fileName(key);
    if (name == null) {
      if (environment == null) _desktopPathCache[key] = null;
      return null;
    }
    final lowerName = name.toLowerCase();
    String? found;
    for (final dir in DesktopActions.directories(
      environment ?? Platform.environment,
    )) {
      final exact = File('$dir/$name');
      try {
        if (exact.existsSync()) {
          found = exact.path;
          break;
        }
        final folder = Directory(dir);
        if (!folder.existsSync()) continue;
        for (final entity in folder.listSync()) {
          if (entity is! File) continue;
          final base = entity.path.substring(entity.path.lastIndexOf('/') + 1);
          if (base.toLowerCase() == lowerName) {
            found = entity.path;
            break;
          }
        }
        if (found != null) break;
      } on FileSystemException {
        continue;
      }
    }
    if (environment == null) _desktopPathCache[key] = found;
    return found;
  }

  static const Set<String> _transportMimeTypes = <String>{
    'text/uri-list',
    'text/plain',
    'x-special/gnome-copied-files',
    'application/x-kde-cutselection',
    'text/x-moz-url',
    'application/x-oz-url',
    'utf8_string',
    'string',
    'text',
    'compound_text',
    'targets',
    'multiple',
    'timestamp',
    'save_targets',
  };

  /// Returns `true` when [mimeTypes] declares a file manager
  /// (`inode/directory`) or universal handler (`*/*`,
  /// `application/octet-stream`).
  static bool isUniversalOrFileManagerMimeTypes(Iterable<String> mimeTypes) {
    for (final raw in mimeTypes) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'inode/directory' ||
          norm == '*/*' ||
          norm == 'application/octet-stream') {
        return true;
      }
    }
    return false;
  }

  /// Resolves and caches the parsed [DesktopDropEntry] for [appId], or `null`
  /// when no `.desktop` file is found.
  static DesktopDropEntry? entryForAppSync(String appId) {
    final desktopPath = findDesktopFileSync(appId);
    return desktopPath == null ? null : readDesktopEntry(desktopPath);
  }

  /// Evaluates whether [entry] accepts [mime], allowing generic tools with no
  /// `MimeType=` declaration, file managers, universal handlers, or unknown
  /// extensions (`mime == null`).
  static bool acceptsDroppedMime(
    DesktopDropEntry? entry,
    String? mime, {
    Map<String, Set<String>>? subclasses,
  }) {
    if (entry == null || entry.mimeTypes.isEmpty || mime == null) return true;
    if (isUniversalOrFileManagerMimeTypes(entry.mimeTypes)) return true;
    return listsType(entry.mimeTypes, mime, subclasses: subclasses);
  }

  /// Evaluates whether [entry] accepts a single openable [target] (local file
  /// path or `http`/`https` URL).
  static bool acceptsUriTarget(
    DesktopDropEntry? entry,
    String target, {
    Map<String, Set<String>>? subclasses,
  }) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) return false;
    if (entry == null || entry.mimeTypes.isEmpty) return true;
    if (isUniversalOrFileManagerMimeTypes(entry.mimeTypes)) return true;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      final schemeMime = lower.startsWith('https://')
          ? 'x-scheme-handler/https'
          : 'x-scheme-handler/http';
      return listsType(entry.mimeTypes, schemeMime, subclasses: subclasses) ||
          listsType(
            entry.mimeTypes,
            'x-scheme-handler/http',
            subclasses: subclasses,
          ) ||
          listsType(entry.mimeTypes, 'text/html', subclasses: subclasses);
    }
    return acceptsDroppedMime(
      entry,
      guessMimeTypeSync(trimmed),
      subclasses: subclasses,
    );
  }

  /// Filters [targets] down to those accepted by [entry].
  static List<String> filterAcceptedTargets(
    DesktopDropEntry? entry,
    Iterable<String> targets, {
    Map<String, Set<String>>? subclasses,
  }) => <String>[
    for (final target in targets)
      if (acceptsUriTarget(entry, target, subclasses: subclasses)) target,
  ];

  /// Whether [entry] accepts at least one target in [targets].
  static bool acceptsTargets(
    DesktopDropEntry? entry,
    Iterable<String> targets, {
    Map<String, Set<String>>? subclasses,
  }) => filterAcceptedTargets(
    entry,
    targets,
    subclasses: subclasses,
  ).isNotEmpty;

  /// Checks whether [entry] is compatible with concrete content MIME types
  /// advertised on a Wayland `wl_data_offer` (`offeredMimeTypes`). Transport
  /// types (`text/uri-list`, `text/plain`, etc.) are ignored; when no concrete
  /// content MIME type is advertised, returns `true` so drop-time path checks
  /// make the final decision.
  static bool acceptsOfferedMimes(
    DesktopDropEntry? entry,
    Iterable<String> offeredMimeTypes, {
    Map<String, Set<String>>? subclasses,
  }) {
    if (entry == null || entry.mimeTypes.isEmpty) return true;
    if (isUniversalOrFileManagerMimeTypes(entry.mimeTypes)) return true;
    final concrete = <String>[];
    for (final raw in offeredMimeTypes) {
      final semi = raw.indexOf(';');
      final base = (semi >= 0 ? raw.substring(0, semi) : raw)
          .trim()
          .toLowerCase();
      if (base.isEmpty || !base.contains('/')) continue;
      if (_transportMimeTypes.contains(base) || base.startsWith('chromium/')) {
        continue;
      }
      concrete.add(base);
    }
    if (concrete.isEmpty) return true;
    return concrete.any(
      (mime) => acceptsDroppedMime(entry, mime, subclasses: subclasses),
    );
  }

  /// Returns `true` when [mimeTypes] declares at least one real file/content
  /// MIME type rather than being empty or exclusively `x-scheme-handler/*` URL
  /// scheme registrations.
  static bool hasFileMimeTypes(Iterable<String> mimeTypes) {
    for (final raw in mimeTypes) {
      final norm = raw.trim().toLowerCase();
      if (norm.isEmpty || !norm.contains('/')) continue;
      if (norm.startsWith('x-scheme-handler/')) continue;
      return true;
    }
    return false;
  }

  /// Extracts concrete non-transport MIME types from [offeredMimeTypes].
  static List<String> concreteOfferedMimes(Iterable<String> offeredMimeTypes) {
    final concrete = <String>[];
    for (final raw in offeredMimeTypes) {
      final semi = raw.indexOf(';');
      final base = (semi >= 0 ? raw.substring(0, semi) : raw)
          .trim()
          .toLowerCase();
      if (base.isEmpty || !base.contains('/')) continue;
      if (_transportMimeTypes.contains(base) || base.startsWith('chromium/')) {
        continue;
      }
      concrete.add(base);
    }
    return concrete;
  }

  /// Whether [offeredMimeTypes] carries at least one concrete content MIME
  /// type (such as `audio/mpeg` or `image/png`) rather than only Wayland
  /// transport types (`text/uri-list`, `text/plain`).
  static bool hasConcreteMimeOffer(Iterable<String> offeredMimeTypes) =>
      concreteOfferedMimes(offeredMimeTypes).isNotEmpty;

  /// Strict macOS-faithful hover check for Wayland `wl_data_offer` drags.
  ///
  /// Unlike drop-time fallback (`acceptsOfferedMimes`), apps that declare no
  /// `MimeType=` (or only `x-scheme-handler/*` URL schemes) stay completely
  /// calm and unhighlighted when a file is dragged across the Dock.
  static bool acceptsHoverOffer(
    DesktopDropEntry? entry,
    Iterable<String> offeredMimeTypes, {
    Map<String, Set<String>>? subclasses,
  }) {
    if (entry == null || entry.mimeTypes.isEmpty) return false;
    if (isUniversalOrFileManagerMimeTypes(entry.mimeTypes)) return true;
    final concrete = concreteOfferedMimes(offeredMimeTypes);
    if (concrete.isEmpty) {
      return hasFileMimeTypes(entry.mimeTypes);
    }
    return concrete.any(
      (mime) => acceptsDroppedMime(entry, mime, subclasses: subclasses),
    );
  }

  /// Whether [entry] should highlight immediately (0ms) on hover versus waiting
  /// for a short settle dwell on Wayland transport-only `text/uri-list` offers.
  ///
  /// When the drag source advertises concrete MIME types, matching apps
  /// highlight immediately just like macOS UTI matching. When the source only
  /// advertises `text/uri-list`, only file managers and universal handlers
  /// highlight immediately so sweeping a file across the left App zone stays
  /// calm and never flashes unrelated apps.
  static bool acceptsImmediateHoverVisual(
    DesktopDropEntry? entry,
    Iterable<String> offeredMimeTypes, {
    Map<String, Set<String>>? subclasses,
  }) {
    if (entry == null || entry.mimeTypes.isEmpty) return false;
    if (isUniversalOrFileManagerMimeTypes(entry.mimeTypes)) return true;
    final concrete = concreteOfferedMimes(offeredMimeTypes);
    if (concrete.isEmpty) return false;
    return concrete.any(
      (mime) => acceptsDroppedMime(entry, mime, subclasses: subclasses),
    );
  }

  /// Synchronous variant of [acceptsImmediateHoverVisual].
  static bool acceptsImmediateHoverVisualSync(
    String appId,
    Iterable<String> offeredMimeTypes,
  ) => acceptsImmediateHoverVisual(entryForAppSync(appId), offeredMimeTypes);

  /// Synchronously validates whether [appId] should highlight during an active
  /// Wayland drag hover, staying silent for apps without file `MimeType=`.
  static bool acceptsHoverOfferSync(
    String appId,
    Iterable<String> offeredMimeTypes,
  ) => acceptsHoverOffer(entryForAppSync(appId), offeredMimeTypes);

  /// Synchronously validates whether [appId]'s cached `.desktop` `MimeType=`
  /// accepts an active Wayland drag's [offeredMimeTypes] during hover.
  static bool acceptsOfferedDragSync(
    String appId,
    Iterable<String> offeredMimeTypes,
  ) => acceptsOfferedMimes(entryForAppSync(appId), offeredMimeTypes);

  /// Synchronously filters dropped [targets] to those accepted by [appId]'s
  /// cached `.desktop` `MimeType=`.
  static List<String> filterAcceptedTargetsSync(
    String appId,
    Iterable<String> targets,
  ) => filterAcceptedTargets(entryForAppSync(appId), targets);

  /// Synchronously checks whether [appId] accepts at least one target in
  /// [targets].
  static bool acceptsAnyTargetSync(String appId, Iterable<String> targets) =>
      acceptsTargets(entryForAppSync(appId), targets);

  /// Synchronously validates whether an application identified by [appId] can
  /// accept the dropped [path] according to its cached `.desktop` `MimeType=`.
  static bool canAcceptDropSync(String appId, String path) {
    if (path.trim().isEmpty) return false;
    return acceptsUriTarget(entryForAppSync(appId), path);
  }

  /// Opens [path] using the application's cached `.desktop` `Exec=` expansion.
  static Future<bool> openDroppedPath(String appId, String path) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return false;
    final desktopPath = findDesktopFileSync(appId);
    if (desktopPath == null) return false;
    return openFilesWithDesktop(desktopPath, <String>[trimmed]);
  }

  /// Best-effort MIME type inference for a local path (fast extension map,
  /// directory check, and `file --brief --mime-type` fallback).
  static Future<String> guessMimeType(String path) async {
    final quick = guessMimeTypeSync(path);
    if (quick != null) return quick;
    final res = await runDetached(
      'file',
      <String>['--brief', '--mime-type', path],
      timeout: const Duration(seconds: 2),
    );
    if (res.exitCode == 0) {
      final detected = res.stdout.trim().toLowerCase();
      if (detected.contains('/')) return detected;
    }
    return 'application/octet-stream';
  }

  /// Launches the application described by [desktopPath] with [paths].
  static Future<bool> openFilesWithDesktop(
    String desktopPath,
    List<String> paths,
  ) async {
    if (paths.isEmpty) return false;
    final entry = readDesktopEntry(desktopPath);
    if (entry == null) return false;
    final argv = expandExec(entry.exec, paths);
    if (argv.isEmpty) return false;
    return spawnDetachedFireAndForget(argv.first, argv.sublist(1));
  }

  static const Map<String, String> _extMime = <String, String>{
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'svg': 'image/svg+xml',
    'bmp': 'image/bmp',
    'ico': 'image/x-icon',
    'tif': 'image/tiff',
    'tiff': 'image/tiff',
    'avif': 'image/avif',
    'heic': 'image/heic',
    'pdf': 'application/pdf',
    'epub': 'application/epub+zip',
    'rtf': 'application/rtf',
    'txt': 'text/plain',
    'log': 'text/plain',
    'conf': 'text/plain',
    'ini': 'text/plain',
    'md': 'text/markdown',
    'csv': 'text/csv',
    'xml': 'application/xml',
    'json': 'application/json',
    'yaml': 'application/x-yaml',
    'yml': 'application/x-yaml',
    'toml': 'application/toml',
    'html': 'text/html',
    'htm': 'text/html',
    'css': 'text/css',
    'sh': 'application/x-shellscript',
    'bash': 'application/x-shellscript',
    'zsh': 'application/x-shellscript',
    'py': 'text/x-python',
    'dart': 'text/x-dart',
    'js': 'text/javascript',
    'ts': 'text/typescript',
    'rs': 'text/rust',
    'c': 'text/x-csrc',
    'h': 'text/x-chdr',
    'cpp': 'text/x-c++src',
    'hpp': 'text/x-c++hdr',
    'mp3': 'audio/mpeg',
    'flac': 'audio/flac',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'oga': 'audio/ogg',
    'opus': 'audio/opus',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'wma': 'audio/x-ms-wma',
    'mp4': 'video/mp4',
    'm4v': 'video/mp4',
    'mkv': 'video/x-matroska',
    'webm': 'video/webm',
    'avi': 'video/x-msvideo',
    'mov': 'video/quicktime',
    'flv': 'video/x-flv',
    'zip': 'application/zip',
    '7z': 'application/x-7z-compressed',
    'rar': 'application/vnd.rar',
    'tar': 'application/x-tar',
    'gz': 'application/gzip',
    'xz': 'application/x-xz',
    'bz2': 'application/x-bzip2',
    'odt': 'application/vnd.oasis.opendocument.text',
    'ods': 'application/vnd.oasis.opendocument.spreadsheet',
    'odp': 'application/vnd.oasis.opendocument.presentation',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };
}
