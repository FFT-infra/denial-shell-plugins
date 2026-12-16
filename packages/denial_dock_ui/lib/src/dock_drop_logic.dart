import 'dart:convert' show LineSplitter;
import 'dart:io'
    show
        Directory,
        File,
        FileSystemEntity,
        FileSystemEntityType,
        FileSystemException;
import 'dart:math' as math;

import 'package:denial_services/detached_run.dart';

import 'dock_extras.dart';
import 'dock_mime_drop.dart';
import 'dock_settings.dart'
    show
        DockAccessoryKey,
        DockFile,
        DockFolder,
        folderLabel,
        normalizeFolderPath;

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
    this.orderedKeys = const <String>[],
  });

  final List<DockFolder> foldersToAdd;
  final List<DockFile> filesToAdd;
  final int skippedDuplicates;

  /// Interleaved `folder:/path` and `file:/path` keys in exact drop order.
  final List<String> orderedKeys;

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
    final orderedKeys = <String>[];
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
        orderedKeys.add(DockAccessoryKey.folderKey(norm));
      } else {
        if (!seenFiles.add(norm)) {
          skippedDuplicates++;
          continue;
        }
        filesToAdd.add(DockFile(path: norm, label: resolveLabel(norm)));
        orderedKeys.add(DockAccessoryKey.fileKey(norm));
      }
    }

    return DockPinDropPlan(
      foldersToAdd: List<DockFolder>.unmodifiable(foldersToAdd),
      filesToAdd: List<DockFile>.unmodifiable(filesToAdd),
      skippedDuplicates: skippedDuplicates,
      orderedKeys: List<String>.unmodifiable(orderedKeys),
    );
  }
}

/// Safe non-overwriting file/folder copy & move operations into a pinned Dock
/// folder via `gio` with `cp`/`mv` fallback.
abstract final class DockFolderTransfer {
  static bool isSelfOrDescendant(String sourcePath, String targetDir) {
    final src = normalizeFolderPath(sourcePath);
    final dst = normalizeFolderPath(targetDir);
    if (src.isEmpty || dst.isEmpty) return true;
    return dst == src || dst.startsWith('$src/');
  }

  /// Parses a `.desktop` file path into `(id, appId, name)` suitable for
  /// pinning an application dropped from an external file manager onto the
  /// left App zone of the Dock. Returns null when [path] is not a valid
  /// `.desktop` file.
  static ({String id, String appId, String name})? parseDesktopPinSync(
    String path,
  ) {
    final clean = path.trim();
    if (!clean.toLowerCase().endsWith('.desktop')) return null;
    final file = File(clean);
    if (!file.existsSync()) return null;
    final slash = clean.lastIndexOf('/');
    final fileName = slash >= 0 ? clean.substring(slash + 1) : clean;
    final stem = fileName.substring(0, fileName.length - '.desktop'.length);
    if (stem.isEmpty) return null;
    var name = stem;
    try {
      var inMain = false;
      for (final raw in file.readAsLinesSync()) {
        final line = raw.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        if (line.startsWith('[') && line.endsWith(']')) {
          inMain = line == '[Desktop Entry]';
          continue;
        }
        if (!inMain) continue;
        if (line.startsWith('Name=')) {
          final v = line.substring(5).trim();
          if (v.isNotEmpty) {
            name = v;
            break;
          }
        }
      }
    } on FileSystemException {
      return null;
    }
    return (id: 'desktop:$fileName', appId: fileName, name: name);
  }

  /// Resolves a collision-safe destination path inside [targetDir] by appending
  /// ` (2)`, ` (3)`, ... before the extension when the name already exists.
  static String resolveNonCollidingTargetPath(
    String sourcePath,
    String targetDir, {
    bool Function(String path)? exists,
  }) {
    final normSource = normalizeFolderPath(sourcePath);
    final normDir = normalizeFolderPath(targetDir);
    final slash = normSource.lastIndexOf('/');
    final baseName = slash >= 0 ? normSource.substring(slash + 1) : normSource;
    final checkExists =
        exists ??
        (String p) =>
            FileSystemEntity.typeSync(p, followLinks: false) !=
            FileSystemEntityType.notFound;

    final candidate0 = '$normDir/$baseName';
    if (!checkExists(candidate0)) return candidate0;

    final dot = baseName.lastIndexOf('.');
    final hasExt = dot > 0 && dot < baseName.length - 1;
    final stem = hasExt ? baseName.substring(0, dot) : baseName;
    final ext = hasExt ? baseName.substring(dot) : '';

    var index = 2;
    while (true) {
      final candidate = '$normDir/$stem ($index)$ext';
      if (!checkExists(candidate)) return candidate;
      index++;
    }
  }

  /// Copies (or moves when [move] is `true`) [sourcePaths] into [targetDir]
  /// without overwriting existing entries. Returns the count of transferred
  /// items.
  static Future<int> transferIntoFolder({
    required List<String> sourcePaths,
    required String targetDir,
    bool move = false,
  }) async {
    final normDir = normalizeFolderPath(targetDir);
    if (normDir.isEmpty || !Directory(normDir).existsSync()) return 0;
    var count = 0;
    for (final raw in sourcePaths) {
      final src = normalizeFolderPath(raw);
      if (src.isEmpty || !src.startsWith('/')) continue;
      if (FileSystemEntity.typeSync(src, followLinks: false) ==
          FileSystemEntityType.notFound) {
        continue;
      }
      if (isSelfOrDescendant(src, normDir)) continue;
      final parentSlash = src.lastIndexOf('/');
      final srcParent = parentSlash > 0 ? src.substring(0, parentSlash) : '/';
      if (move && normalizeFolderPath(srcParent) == normDir) continue;

      final dest = resolveNonCollidingTargetPath(src, normDir);
      final gioVerb = move ? 'move' : 'copy';
      final gioResult = await runDetached('gio', <String>[gioVerb, src, dest]);
      if (gioResult.exitCode == 0) {
        count++;
        continue;
      }
      final fallbackResult = move
          ? await runDetached('mv', <String>['-n', src, dest])
          : await runDetached('cp', <String>['-R', '-n', src, dest]);
      if (fallbackResult.exitCode == 0) {
        count++;
      }
    }
    return count;
  }
}

/// Pure-Dart slot geometry math for right-zone parting gap & reorder animations.
abstract final class DockAccessoryPartingMath {
  /// Computes the external-drop insertion slot index `0..restCenters.length`
  /// along the Dock's main axis given un-parted [restCenters].
  static int computeInsertIndex({
    required List<double> restCenters,
    required double pointerMain,
  }) {
    if (restCenters.isEmpty || !pointerMain.isFinite) return 0;
    for (var i = 0; i < restCenters.length; i++) {
      if (pointerMain < restCenters[i]) return i;
    }
    return restCenters.length;
  }

  /// Hysteresis-safe insertion slot computation while a parting gap is open.
  ///
  /// When [openness] is near zero, uses un-parted [restCenters]. Once icons
  /// have parted, compares [pointerMain] against the actual shifted
  /// [visualCenters] so keeping the pointer anywhere inside the open empty gap
  /// never oscillates [currentSlot], while crossing a neighbour's visual
  /// centre glides the gap cleanly across it.
  static int computePartedInsertIndex({
    required List<double> restCenters,
    required List<double> visualCenters,
    required double pointerMain,
    required int currentSlot,
    required double openness,
  }) {
    final k = restCenters.length;
    if (k == 0 || !pointerMain.isFinite) return 0;
    if (openness < 0.05 || visualCenters.length != k) {
      return computeInsertIndex(
        restCenters: restCenters,
        pointerMain: pointerMain,
      );
    }
    var slot = currentSlot.clamp(0, k);
    while (slot > 0 && pointerMain < visualCenters[slot - 1]) {
      slot--;
    }
    while (slot < k && pointerMain > visualCenters[slot]) {
      slot++;
    }
    return slot;
  }

  /// Computes the live reorder target index `0..restCenters.length - 1` when
  /// dragging the accessory item at [draggedIndex] along the main axis.
  static int computeReorderTargetIndex({
    required List<double> restCenters,
    required double pointerMain,
    required int draggedIndex,
  }) {
    final k = restCenters.length;
    if (k <= 1 || !pointerMain.isFinite) return 0;
    final from = draggedIndex.clamp(0, k - 1);
    for (var i = 0; i < from; i++) {
      if (pointerMain <= restCenters[i]) return i;
    }
    for (var i = k - 1; i > from; i--) {
      if (pointerMain >= restCenters[i]) return i;
    }
    return from;
  }

  /// Computes per-slot main-axis offsets and capsule bounds adjustment for an
  /// external drag hovering over the trailing accessory zone.
  static ({double capsuleStartDelta, double extentDelta, List<double> offsets})
  computeExternalParting({
    required int slotCount,
    required List<int> accessorySlotIndices,
    required int virtualBoundarySlotIndex,
    required double animatedInsertSlot,
    required double openness,
    required double slotStep,
    required bool isBarSpread,
    required bool extrasLeading,
  }) {
    final offsets = List<double>.filled(slotCount, 0.0);
    final t = openness.clamp(0.0, 1.0);
    if (slotCount == 0 || t <= 0.0001 || slotStep <= 0) {
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }
    final gapAmount = slotStep * t;
    final k = accessorySlotIndices.length;
    final clampedP = animatedInsertSlot.clamp(0.0, k.toDouble()).toDouble();

    if (k == 0) {
      final split = virtualBoundarySlotIndex.clamp(0, slotCount);
      if (isBarSpread) {
        if (extrasLeading) {
          for (var i = split; i < slotCount; i++) {
            offsets[i] = gapAmount;
          }
        } else {
          for (var i = 0; i < split; i++) {
            offsets[i] = -gapAmount;
          }
        }
        return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
      }
      for (var i = 0; i < split; i++) {
        offsets[i] = -0.5 * gapAmount;
      }
      for (var i = split; i < slotCount; i++) {
        offsets[i] = 0.5 * gapAmount;
      }
      return (
        capsuleStartDelta: -0.5 * gapAmount,
        extentDelta: gapAmount,
        offsets: offsets,
      );
    }

    final firstAcc = accessorySlotIndices.first;
    final lastAcc = accessorySlotIndices.last;

    if (isBarSpread) {
      if (extrasLeading) {
        for (var j = 0; j < k; j++) {
          final slotIdx = accessorySlotIndices[j];
          final factor = clampedP <= j
              ? 1.0
              : (clampedP >= j + 1 ? 0.0 : 1.0 - (clampedP - j));
          offsets[slotIdx] = factor * gapAmount;
        }
        for (var i = lastAcc + 1; i < slotCount; i++) {
          offsets[i] = gapAmount;
        }
      } else {
        for (var i = 0; i < firstAcc; i++) {
          offsets[i] = -gapAmount;
        }
        for (var j = 0; j < k; j++) {
          final slotIdx = accessorySlotIndices[j];
          final factor = clampedP <= j
              ? 0.0
              : (clampedP >= j + 1 ? -1.0 : -(clampedP - j));
          offsets[slotIdx] = factor * gapAmount;
        }
      }
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }

    for (var i = 0; i < firstAcc; i++) {
      offsets[i] = -0.5 * gapAmount;
    }
    for (var j = 0; j < k; j++) {
      final slotIdx = accessorySlotIndices[j];
      final factor = clampedP <= j
          ? 0.5
          : (clampedP >= j + 1 ? -0.5 : 0.5 - (clampedP - j));
      offsets[slotIdx] = factor * gapAmount;
    }
    for (var i = lastAcc + 1; i < slotCount; i++) {
      offsets[i] = 0.5 * gapAmount;
    }
    return (
      capsuleStartDelta: -0.5 * gapAmount,
      extentDelta: gapAmount,
      offsets: offsets,
    );
  }

  /// Computes per-slot main-axis offsets and capsule bounds delta when
  /// collapsing a single dragged slot [collapsedSlotIndex] as the user pulls
  /// it outside the Dock to remove/unpin (`collapse` in `[0, 1]`).
  static ({double capsuleStartDelta, double extentDelta, List<double> offsets})
  computeSlotCollapse({
    required int slotCount,
    required int collapsedSlotIndex,
    required double collapse,
    required double slotStep,
    required bool isBarSpread,
  }) {
    final offsets = List<double>.filled(slotCount, 0.0);
    final c = collapse.clamp(0.0, 1.0);
    if (slotCount == 0 ||
        collapsedSlotIndex < 0 ||
        collapsedSlotIndex >= slotCount ||
        c <= 0.0001 ||
        slotStep <= 0) {
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }
    final shrink = slotStep * c;
    if (isBarSpread) {
      for (var i = collapsedSlotIndex + 1; i < slotCount; i++) {
        offsets[i] = -shrink;
      }
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }
    for (var i = 0; i < collapsedSlotIndex; i++) {
      offsets[i] = 0.5 * shrink;
    }
    for (var i = collapsedSlotIndex + 1; i < slotCount; i++) {
      offsets[i] = -0.5 * shrink;
    }
    return (
      capsuleStartDelta: 0.5 * shrink,
      extentDelta: -shrink,
      offsets: offsets,
    );
  }

  /// Computes per-slot main-axis offsets and capsule bounds delta during
  /// internal drag-to-reorder of accessory slot [draggedAccessoryIndex] toward
  /// [animatedTargetSlot], with optional smooth gap [collapse] (`0` = open in
  /// Dock, `1` = gap closed while pulled outside the Dock or over left Apps).
  static ({double capsuleStartDelta, double extentDelta, List<double> offsets})
  computeReorderAndCollapse({
    required int slotCount,
    required List<int> accessorySlotIndices,
    required int draggedAccessoryIndex,
    required double animatedTargetSlot,
    required double openness,
    required double collapse,
    required double slotStep,
    required bool isBarSpread,
    required bool extrasLeading,
  }) {
    final offsets = List<double>.filled(slotCount, 0.0);
    final k = accessorySlotIndices.length;
    final t = openness.clamp(0.0, 1.0);
    final c = collapse.clamp(0.0, 1.0);
    if (k == 0 ||
        draggedAccessoryIndex < 0 ||
        draggedAccessoryIndex >= k ||
        slotStep <= 0 ||
        (t <= 0.0001 && c <= 0.0001)) {
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }
    final shrink = slotStep * c;
    final firstAcc = accessorySlotIndices.first;
    final lastAcc = accessorySlotIndices.last;
    final clampedP = animatedTargetSlot.clamp(0.0, math.max(0, k - 1).toDouble());
    final gapKeep = 1.0 - c;

    if (isBarSpread) {
      if (extrasLeading) {
        var rank = 0;
        for (var j = 0; j < k; j++) {
          if (j == draggedAccessoryIndex) continue;
          final shift = clampedP <= rank
              ? 1.0
              : (clampedP >= rank + 1 ? 0.0 : 1.0 - (clampedP - rank));
          final targetSlot = rank + shift * gapKeep;
          offsets[accessorySlotIndices[j]] = (targetSlot - j) * slotStep * t;
          rank++;
        }
        for (var i = lastAcc + 1; i < slotCount; i++) {
          offsets[i] = -shrink;
        }
      } else {
        for (var i = 0; i < firstAcc; i++) {
          offsets[i] = shrink;
        }
        var rank = 0;
        for (var j = 0; j < k; j++) {
          if (j == draggedAccessoryIndex) continue;
          final shift = clampedP <= rank
              ? 1.0
              : (clampedP >= rank + 1 ? 0.0 : 1.0 - (clampedP - rank));
          final targetSlot = rank + shift * gapKeep;
          offsets[accessorySlotIndices[j]] =
              (targetSlot - j) * slotStep * t + shrink;
          rank++;
        }
      }
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: offsets);
    }

    for (var i = 0; i < firstAcc; i++) {
      offsets[i] = 0.5 * shrink;
    }
    var rank = 0;
    for (var j = 0; j < k; j++) {
      if (j == draggedAccessoryIndex) continue;
      final shift = clampedP <= rank
          ? 1.0
          : (clampedP >= rank + 1 ? 0.0 : 1.0 - (clampedP - rank));
      final targetSlot = rank + shift * gapKeep;
      offsets[accessorySlotIndices[j]] =
          (targetSlot - j) * slotStep * t + 0.5 * shrink;
      rank++;
    }
    for (var i = lastAcc + 1; i < slotCount; i++) {
      offsets[i] = -0.5 * shrink;
    }
    return (
      capsuleStartDelta: 0.5 * shrink,
      extentDelta: -shrink,
      offsets: offsets,
    );
  }

  /// Computes per-slot main-axis offsets during internal drag-to-reorder of
  /// accessory slot [draggedAccessoryIndex] toward [animatedTargetSlot].
  static List<double> computeReorderOffsets({
    required int slotCount,
    required List<int> accessorySlotIndices,
    required int draggedAccessoryIndex,
    required double animatedTargetSlot,
    required double openness,
    required double slotStep,
  }) => computeReorderAndCollapse(
    slotCount: slotCount,
    accessorySlotIndices: accessorySlotIndices,
    draggedAccessoryIndex: draggedAccessoryIndex,
    animatedTargetSlot: animatedTargetSlot,
    openness: openness,
    collapse: 0.0,
    slotStep: slotStep,
    isBarSpread: false,
    extrasLeading: false,
  ).offsets;

  /// Computes per-slot main-axis offsets and capsule bounds delta when an
  /// external App (for example from Omni Launcher) hovers over the left pinned
  /// App zone to open a 1x insertion slot at [animatedInsertSlot].
  static ({double capsuleStartDelta, double extentDelta, List<double> offsets})
  computeLeftZoneParting({
    required int slotCount,
    required List<int> pinnedAppSlotIndices,
    required int virtualBoundarySlotIndex,
    required double animatedInsertSlot,
    required double openness,
    required double slotStep,
    required bool isBarSpread,
  }) => computeExternalParting(
    slotCount: slotCount,
    accessorySlotIndices: pinnedAppSlotIndices,
    virtualBoundarySlotIndex: virtualBoundarySlotIndex,
    animatedInsertSlot: animatedInsertSlot,
    openness: openness,
    slotStep: slotStep,
    isBarSpread: isBarSpread,
    extrasLeading: true,
  );

  static double slotStepFor({required double iconSize, required double gap}) =>
      math.max(1.0, iconSize + gap);

  /// Computes the surface main-axis drop/parting hit bounds `[start, end]` for
  /// an empty accessory zone (`folders`, `files`, and `customShortcuts` all
  /// empty). Exposes a generous ~1-icon hit band across the boundary gap and
  /// divider without overlapping the centre of adjacent App or Trash icons.
  static ({double start, double end}) computeEmptyAccessoryZoneBounds({
    required double capsuleStart,
    required double capsuleEnd,
    required List<({double start, double end, double half})> slotBounds,
    required int virtualBoundarySlotIndex,
    required double slotStep,
    required bool dividerBeforeBoundary,
  }) {
    final n = slotBounds.length;
    if (n == 0 || capsuleEnd <= capsuleStart) {
      return (start: capsuleStart, end: math.max(capsuleStart, capsuleEnd));
    }
    final split = virtualBoundarySlotIndex.clamp(0, n);
    if (split == 0) {
      final next = slotBounds[0];
      final rightLip = math.min(next.half * 0.55, 16.0);
      final end = (next.start + rightLip).clamp(capsuleStart, capsuleEnd);
      return (start: capsuleStart, end: math.max(capsuleStart, end));
    }
    if (split >= n) {
      final double start;
      if (dividerBeforeBoundary && n >= 2) {
        final prevApp = slotBounds[n - 2];
        final leftLip = math.min(prevApp.half * 0.30, 10.0);
        start = prevApp.end - leftLip;
      } else {
        final last = slotBounds[n - 1];
        final leftLip = math.min(last.half * 0.55, 16.0);
        start = last.end - leftLip;
      }
      final clampedStart = start.clamp(capsuleStart, capsuleEnd);
      return (start: clampedStart, end: math.max(clampedStart, capsuleEnd));
    }
    final next = slotBounds[split];
    final rightLip = math.min(next.half * 0.45, 16.0);
    final double rawStart;
    if (dividerBeforeBoundary) {
      if (split >= 2) {
        final prevApp = slotBounds[split - 2];
        final leftLip = math.min(prevApp.half * 0.30, 10.0);
        rawStart = prevApp.end - leftLip;
      } else {
        rawStart = slotBounds[split - 1].start - slotStep * 0.25;
      }
    } else {
      final prevApp = slotBounds[split - 1];
      final leftLip = math.min(prevApp.half * 0.35, 12.0);
      rawStart = prevApp.end - leftLip;
    }
    final start = rawStart.clamp(capsuleStart, capsuleEnd);
    final end = (next.start + rightLip).clamp(capsuleStart, capsuleEnd);
    return (start: start, end: math.max(start, end));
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

  static String copiedToFolder({
    required int count,
    required String folderName,
    required bool move,
    required bool zh,
  }) {
    final safeName = folderName.trim().isEmpty
        ? (zh ? '文件夹' : 'folder')
        : folderName.trim();
    if (zh) {
      return move
          ? '已将 $count 个项目移入“$safeName”'
          : '已将 $count 个项目拷贝到“$safeName”';
    }
    if (move) {
      return count == 1
          ? 'Moved 1 item to $safeName'
          : 'Moved $count items to $safeName';
    }
    return count == 1
        ? 'Copied 1 item to $safeName'
        : 'Copied $count items to $safeName';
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
