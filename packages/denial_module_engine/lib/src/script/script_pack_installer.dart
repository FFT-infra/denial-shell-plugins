/// Safe local script pack installer and folder opener utilities for Settings UX
/// (`shell.home#gallery`, `shell.extensions#packs`, and `ScriptPackCard`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';
import 'package:denial_services/shell_action_envelope.dart';

import 'script_pack_spec.dart';

const int _kMaxInstallFiles = 128;
const int _kMaxInstallTotalBytes = 8 * 1024 * 1024;
const int _kMaxInstallDepth = 6;
final RegExp _kValidInstallPackId = RegExp(r'^[a-z0-9_-]{1,64}$');

/// Result returned after safely installing a local pack folder into
/// `<rootDirectory>/{shells,extensions}/<packId>/`.
class ScriptPackInstallResult {
  const ScriptPackInstallResult({
    required this.packId,
    required this.mode,
    required this.directoryPath,
    required this.fileCount,
  });

  final String packId;
  final ScriptPackMode mode;
  final String directoryPath;
  final int fileCount;

  String get groupFolder => mode == ScriptPackMode.shell ? 'shells' : 'extensions';
}

/// Validates and copies a local script pack directory containing `package.json`
/// into `<rootDirectory>/{shells,extensions}/<packId>/`.
///
/// Enforces path traversal protection, rejects symlinks escaping [sourcePath],
/// verifies `package.json` metadata and entry file existence, and bounds total
/// file count and byte size.
ScriptPackInstallResult installLocalScriptPack({
  required Directory rootDirectory,
  required String sourcePath,
  Map<String, String>? environment,
}) {
  final raw = sourcePath.trim();
  if (raw.isEmpty || raw.contains('\x00')) {
    throw const FormatException('Pack folder path cannot be empty');
  }
  final expanded = raw.startsWith('~/')
      ? '${(environment ?? Platform.environment)['HOME'] ?? ''}/${raw.substring(2)}'
      : raw;
  final sourceDir = Directory(expanded);
  if (!sourceDir.existsSync()) {
    throw FileSystemException('Pack folder not found', expanded);
  }
  final canonicalSource = sourceDir.resolveSymbolicLinksSync();
  final pkgFile = File('$canonicalSource/package.json');
  if (!pkgFile.existsSync()) {
    throw const FormatException('Selected folder does not contain package.json');
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(pkgFile.readAsStringSync());
  } on Object catch (err) {
    throw FormatException('Invalid package.json: $err');
  }
  if (decoded is! Map) {
    throw const FormatException('package.json root must be a JSON object');
  }
  final pkg = <String, Object?>{
    for (final e in decoded.entries)
      if (e.key is String) e.key as String: e.value,
  };

  final dirName = Directory(canonicalSource)
      .uri
      .pathSegments
      .where((s) => s.isNotEmpty)
      .last;
  final rawId = (pkg['id'] is String ? pkg['id'] as String : dirName)
      .trim()
      .toLowerCase();
  if (!_kValidInstallPackId.hasMatch(rawId)) {
    throw FormatException(
      'Invalid pack id "$rawId" (expected lowercase [a-z0-9_-])',
    );
  }

  final mainRaw = (pkg['main'] is String ? pkg['main'] as String : 'index.js')
      .trim();
  final mainFile = mainRaw.isEmpty ? 'index.js' : mainRaw;
  if (mainFile.contains('..') ||
      mainFile.startsWith('/') ||
      mainFile.contains('\\') ||
      mainFile.contains('\x00')) {
    throw FormatException('Unsafe entry path "$mainFile" in package.json');
  }
  final entryFile = File('$canonicalSource/$mainFile');
  if (!entryFile.existsSync()) {
    throw FormatException('Missing entry script "$mainFile" in pack folder');
  }
  final canonicalEntry = entryFile.resolveSymbolicLinksSync();
  if (!canonicalEntry.startsWith('$canonicalSource/')) {
    throw const FileSystemException('Entry script escapes pack root');
  }

  final mode = ScriptPackMode.parse(
    pkg['mode'],
    fallback: ScriptPackMode.widget,
  );
  final group = mode == ScriptPackMode.shell ? 'shells' : 'extensions';
  rootDirectory.createSync(recursive: true);
  final canonicalRoot = rootDirectory.resolveSymbolicLinksSync();
  final groupDir = Directory('$canonicalRoot/$group')..createSync(recursive: true);
  final destPath = '${groupDir.path}/$rawId';

  if (destPath == canonicalSource ||
      destPath.startsWith('$canonicalSource/') ||
      canonicalSource.startsWith('$destPath/')) {
    throw const FormatException(
      'Source folder overlaps destination pack directory',
    );
  }

  final stagedFiles = <({String relPath, File file, int bytes})>[];
  var totalBytes = 0;

  void collect(Directory dir, String relPrefix, int depth) {
    if (depth > _kMaxInstallDepth) {
      throw const FormatException('Pack directory nesting exceeds limit');
    }
    final children = dir.listSync(followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in children) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (name.startsWith('.') || name == 'node_modules') continue;
      if (entity is Link) continue;
      final rel = relPrefix.isEmpty ? name : '$relPrefix/$name';
      if (entity is Directory) {
        collect(entity, rel, depth + 1);
      } else if (entity is File) {
        final resolved = entity.resolveSymbolicLinksSync();
        if (!resolved.startsWith('$canonicalSource/')) {
          throw FileSystemException('File escapes pack root', rel);
        }
        final len = entity.lengthSync();
        totalBytes += len;
        if (stagedFiles.length >= _kMaxInstallFiles) {
          throw const FormatException(
            'Pack exceeds $_kMaxInstallFiles file limit',
          );
        }
        if (totalBytes > _kMaxInstallTotalBytes) {
          throw const FormatException('Pack exceeds 8 MiB size limit');
        }
        stagedFiles.add((relPath: rel, file: entity, bytes: len));
      }
    }
  }

  collect(Directory(canonicalSource), '', 0);

  final stagingDir = Directory(
    '${groupDir.path}/.$rawId.install.$pid.${DateTime.now().microsecondsSinceEpoch}',
  )..createSync(recursive: true);
  final destDir = Directory(destPath);
  Directory? backupDir;

  try {
    for (final item in stagedFiles) {
      final outFile = File('${stagingDir.path}/${item.relPath}');
      outFile.parent.createSync(recursive: true);
      outFile.writeAsBytesSync(item.file.readAsBytesSync(), flush: true);
    }
    if (destDir.existsSync()) {
      backupDir = Directory(
        '${groupDir.path}/.$rawId.prev.$pid.${DateTime.now().microsecondsSinceEpoch}',
      );
      destDir.renameSync(backupDir.path);
    }
    stagingDir.renameSync(destPath);
    if (backupDir != null && backupDir.existsSync()) {
      backupDir.deleteSync(recursive: true);
    }
  } on Object {
    if (stagingDir.existsSync()) {
      try {
        stagingDir.deleteSync(recursive: true);
      } on Object {
        // Ignore cleanup failure during rollback.
      }
    }
    if (backupDir != null && backupDir.existsSync() && !destDir.existsSync()) {
      try {
        backupDir.renameSync(destPath);
      } on Object {
        // Ignore rollback rename failure.
      }
    }
    rethrow;
  }

  return ScriptPackInstallResult(
    packId: rawId,
    mode: mode,
    directoryPath: destPath,
    fileCount: stagedFiles.length,
  );
}

/// Opens [directoryPath] in the user's file manager strictly via
/// `ShellActionDispatcher` (`system.open_url`) or `detached_run.dart`
/// (`spawnDetachedFireAndForget('xdg-open', ...)`).
Future<bool> openScriptPackFolder(
  String directoryPath, {
  bool createIfMissing = false,
}) async {
  final clean = directoryPath.trim();
  if (clean.isEmpty || clean.contains('\x00')) return false;
  final dir = Directory(clean);
  if (!dir.existsSync()) {
    if (!createIfMissing) return false;
    try {
      dir.createSync(recursive: true);
    } on FileSystemException {
      return false;
    }
  }
  if (shellActions.hasHandler('system.open_url')) {
    final res = await shellActions.dispatch(
      ShellActionEnvelope(
        id: 'system.open_url',
        params: <String, Object?>{'url': dir.path},
      ),
    );
    if (res.isOk) return true;
  }
  return spawnDetachedFireAndForget('xdg-open', <String>[dir.path]);
}
