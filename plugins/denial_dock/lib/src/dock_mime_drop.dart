import 'dart:io' show Directory, File, FileSystemException;

import 'package:denial_shell_kit/detached_run.dart';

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

  /// Best-effort MIME type inference for a local path (fast extension map,
  /// directory check, and `file --brief --mime-type` fallback).
  static Future<String> guessMimeType(String path) async {
    if (Directory(path).existsSync()) return 'inode/directory';
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && dot < path.length - 1) {
      final ext = path.substring(dot + 1).toLowerCase();
      final mapped = _extMime[ext];
      if (mapped != null) return mapped;
    }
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
    'pdf': 'application/pdf',
    'txt': 'text/plain',
    'md': 'text/markdown',
    'json': 'application/json',
    'yaml': 'application/x-yaml',
    'yml': 'application/x-yaml',
    'html': 'text/html',
    'htm': 'text/html',
    'mp3': 'audio/mpeg',
    'flac': 'audio/flac',
    'wav': 'audio/wav',
    'mp4': 'video/mp4',
    'mkv': 'video/x-matroska',
    'webm': 'video/webm',
    'zip': 'application/zip',
    'tar': 'application/x-tar',
    'gz': 'application/gzip',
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
