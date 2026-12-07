import 'dart:convert' show LineSplitter;
import 'dart:io' show Directory, File;

import 'package:denial_services/detached_run.dart';

import 'dock_extras.dart';
import 'dock_mime_drop.dart';
import 'dock_settings.dart'
    show DockFile, DockFolder, folderLabel, normalizeFolderPath;

/// Pure-Dart URI parsing helpers for Wayland `text/uri-list` and `text/plain`
/// drops onto Dock and Taskbar targets.
abstract final class DockDropUriParser {
  /// Decodes a `text/uri-list` or newline-separated text payload into URIs,
  /// skipping blank lines and `#` comment lines. Also accepts bare absolute
  /// filesystem paths (`/path/to/file`) when dropped as `text/plain`.
  static List<Uri> parsePayload(String raw, {bool allowPlainPaths = true}) {
    final uris = <Uri>[];
    for (final rawLine in const LineSplitter().convert(raw)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (allowPlainPaths && line.startsWith('/')) {
        uris.add(Uri.file(line));
        continue;
      }
      final parsed = Uri.tryParse(line);
      if (parsed != null && parsed.scheme.isNotEmpty) {
        uris.add(parsed);
      }
    }
    return uris;
  }

  /// Safely converts a single [Uri] to a local filesystem path, handling both
  /// `file:///...` and `file://localhost/...` while guarding against remote
  /// authorities, non-file schemes, and malformed percent-escapes.
  static String? tryLocalFilePath(Uri uri) {
    if (uri.scheme.isEmpty) {
      final raw = uri.path.trim();
      return raw.startsWith('/') ? raw : null;
    }
    if (uri.scheme.toLowerCase() != 'file') return null;
    final host = uri.host.toLowerCase();
    if (host.isNotEmpty && host != 'localhost') return null;
    try {
      final normalized = host == 'localhost'
          ? Uri(scheme: 'file', pathSegments: uri.pathSegments)
          : uri;
      final path = normalized.toFilePath();
      return path.startsWith('/') ? path : null;
    } catch (_) {
      return null;
    }
  }

  /// Extracts deduplicated local filesystem paths from [uris], ignoring
  /// non-local schemes (such as `http`, `https`, `mailto`) safely.
  static List<String> extractLocalFilePaths(Iterable<Uri> uris) {
    final paths = <String>[];
    final seen = <String>{};
    for (final uri in uris) {
      final path = tryLocalFilePath(uri);
      if (path == null || path.isEmpty) continue;
      final key = normalizeFolderPath(path);
      if (seen.add(key)) paths.add(path);
    }
    return paths;
  }

  /// Extracts openable targets from [uris]: local `file://` URIs become file
  /// paths, while `http://` and `https://` URIs are preserved verbatim so
  /// browsers and web-aware apps can open them directly.
  static List<String> extractOpenableTargets(Iterable<Uri> uris) {
    final targets = <String>[];
    final seen = <String>{};
    for (final uri in uris) {
      final local = tryLocalFilePath(uri);
      if (local != null && local.isNotEmpty) {
        final key = normalizeFolderPath(local);
        if (seen.add(key)) targets.add(local);
        continue;
      }
      final scheme = uri.scheme.toLowerCase();
      if (scheme == 'http' || scheme == 'https') {
        final text = uri.toString();
        if (text.isNotEmpty && seen.add(text)) targets.add(text);
      }
    }
    return targets;
  }
}

/// Pure-Dart `.desktop` `Exec=` expansion and detached launch helper for
/// dropping one or more files/URIs onto a Dock or Taskbar application icon.
abstract final class DockDropExecResolver {
  static const Set<String> _ignoredCodes = <String>{
    '%i',
    '%c',
    '%k',
    '%d',
    '%D',
    '%n',
    '%N',
    '%v',
    '%m',
  };

  /// Expands an XDG `.desktop` `Exec=` string with [targets] into one or more
  /// argv invocations:
  /// - `%F` / `%U` (or no placeholder): single invocation receiving all targets.
  /// - `%f` / `%u`: one invocation per target per freedesktop Desktop Entry spec.
  /// - Strips `%i`, `%c`, `%k`, and deprecated codes; handles quoted arguments.
  static List<List<String>> expandExecInvocations(
    String exec,
    List<String> targets,
  ) {
    final tokens = tokenizeExec(exec);
    if (tokens.isEmpty) return const <List<String>>[];

    final hasSingle = tokens.any((t) => t == '%f' || t == '%u');
    final hasMulti = tokens.any((t) => t == '%F' || t == '%U');

    if (targets.isEmpty) {
      final argv = _buildArgv(tokens, const <String>[]);
      return argv.isEmpty ? const <List<String>>[] : <List<String>>[argv];
    }

    if (hasSingle && !hasMulti) {
      final invocations = <List<String>>[];
      for (final target in targets) {
        final argv = _buildArgv(tokens, <String>[target]);
        if (argv.isNotEmpty) invocations.add(argv);
      }
      return invocations;
    }

    final argv = _buildArgv(tokens, targets);
    return argv.isEmpty ? const <List<String>>[] : <List<String>>[argv];
  }

  static List<String> _buildArgv(List<String> tokens, List<String> targets) {
    final out = <String>[];
    var injected = false;
    for (final token in tokens) {
      switch (token) {
        case '%f':
          if (targets.isNotEmpty) out.add(targets.first);
          injected = true;
        case '%F':
          out.addAll(targets);
          injected = true;
        case '%u':
          if (targets.isNotEmpty) out.add(_toUriArg(targets.first));
          injected = true;
        case '%U':
          for (final t in targets) {
            out.add(_toUriArg(t));
          }
          injected = true;
        default:
          if (_ignoredCodes.contains(token)) continue;
          out.add(token.replaceAll('%%', '%'));
      }
    }
    if (!injected && targets.isNotEmpty) {
      out.addAll(targets);
    }
    return out;
  }

  static String _toUriArg(String target) {
    final lower = target.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('file://')) {
      return target;
    }
    return Uri.file(target).toString();
  }

  /// Splits an XDG `Exec=` string respecting single/double quotes and
  /// backslash escapes.
  static List<String> tokenizeExec(String exec) {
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

  /// Opens [targets] with [appId] using its `.desktop` `Exec=` entry via
  /// `spawnDetachedFireAndForget`, falling back cleanly to `gio open` when
  /// `.desktop` lookup or launch fails.
  static Future<bool> openTargetsWithApp({
    required String appId,
    required List<String> targets,
  }) async {
    if (targets.isEmpty) return false;
    final env = DockExtras.openerEnvironment();
    final desktopPath = DockMimeDrop.findDesktopFileSync(appId);
    if (desktopPath != null) {
      final entry = DockMimeDrop.readDesktopEntry(desktopPath);
      if (entry != null) {
        final invocations = expandExecInvocations(entry.exec, targets);
        if (invocations.isNotEmpty) {
          var anyOk = false;
          for (final argv in invocations) {
            if (argv.isEmpty) continue;
            final ok = await spawnDetachedFireAndForget(
              argv.first,
              argv.sublist(1),
              environment: env,
            );
            if (ok) anyOk = true;
          }
          if (anyOk) return true;
        }
      }
    }
    // Clean fallback to `gio open` (and `xdg-open` via DockExtras.openPath).
    var anyFallback = false;
    for (final target in targets) {
      final ok = await spawnDetachedFireAndForget(
        'gio',
        <String>['open', target],
        environment: env,
      );
      if (ok) {
        anyFallback = true;
      } else if (await DockExtras.openPath(target)) {
        anyFallback = true;
      }
    }
    return anyFallback;
  }
}

/// Planned pin additions computed from dropped local paths after deduplicating
/// against already-pinned folders and files.
class DockPinDropPlan {
  const DockPinDropPlan({
    required this.foldersToAdd,
    required this.filesToAdd,
    required this.skippedDuplicates,
  });

  final List<DockFolder> foldersToAdd;
  final List<DockFile> filesToAdd;
  final int skippedDuplicates;

  int get addedCount => foldersToAdd.length + filesToAdd.length;
  bool get isEmpty => addedCount == 0;
}

/// Plans folder stack and file shortcut pins from dropped local paths with
/// strict path normalization and duplicate protection.
abstract final class DockPinDropPlanner {
  static DockPinDropPlan planPins({
    required Iterable<String> paths,
    required Iterable<DockFolder> existingFolders,
    required Iterable<DockFile> existingFiles,
    bool Function(String path)? isDirectory,
    bool Function(String path)? exists,
    String Function(String path)? labelFor,
  }) {
    final checkDir =
        isDirectory ?? (String p) => Directory(p).existsSync();
    final checkExists =
        exists ??
        (String p) => Directory(p).existsSync() || File(p).existsSync();
    final resolveLabel = labelFor ?? (String p) => folderLabel(p);

    final seenFolders = <String>{
      for (final f in existingFolders) normalizeFolderPath(f.path),
    };
    final seenFiles = <String>{
      for (final f in existingFiles) normalizeFolderPath(f.path),
    };

    final foldersToAdd = <DockFolder>[];
    final filesToAdd = <DockFile>[];
    var skippedDuplicates = 0;

    for (final raw in paths) {
      final norm = normalizeFolderPath(raw);
      if (norm.isEmpty || !norm.startsWith('/')) continue;
      if (!checkExists(norm)) continue;
      final dir = checkDir(norm);
      if (dir) {
        if (!seenFolders.add(norm)) {
          skippedDuplicates++;
          continue;
        }
        foldersToAdd.add(DockFolder(path: norm, label: resolveLabel(norm)));
      } else {
        if (!seenFiles.add(norm)) {
          skippedDuplicates++;
          continue;
        }
        filesToAdd.add(DockFile(path: norm, label: resolveLabel(norm)));
      }
    }

    return DockPinDropPlan(
      foldersToAdd: List<DockFolder>.unmodifiable(foldersToAdd),
      filesToAdd: List<DockFile>.unmodifiable(filesToAdd),
      skippedDuplicates: skippedDuplicates,
    );
  }
}

/// Localized feedback copy for Wayland file drops onto the Dock and Taskbar.
abstract final class DockDropCopy {
  static String openedWithApp({
    required String appName,
    required int count,
    required bool zh,
  }) {
    final safeName = appName.trim().isEmpty
        ? (zh ? '应用' : 'app')
        : appName.trim();
    if (zh) return '已通过 $safeName 打开 $count 个项目';
    return count == 1
        ? 'Opened 1 item with $safeName'
        : 'Opened $count items with $safeName';
  }

  static String movedToTrash({required int count, required bool zh}) {
    if (zh) return '已将 $count 个项目移入废纸篓';
    return count == 1
        ? 'Moved 1 item to Trash'
        : 'Moved $count items to Trash';
  }

  static String pinnedItems({
    required int folders,
    required int files,
    required bool zh,
  }) {
    final total = folders + files;
    if (zh) {
      if (folders > 0 && files == 0) {
        return '已将 $folders 个文件夹固定到程序坞';
      }
      if (files > 0 && folders == 0) {
        return '已将 $files 个文件固定到程序坞';
      }
      return '已将 $total 个项目固定到程序坞';
    }
    if (folders > 0 && files == 0) {
      return folders == 1
          ? 'Pinned 1 folder to Dock'
          : 'Pinned $folders folders to Dock';
    }
    if (files > 0 && folders == 0) {
      return files == 1
          ? 'Pinned 1 file to Dock'
          : 'Pinned $files files to Dock';
    }
    return 'Pinned $total items to Dock';
  }
}
