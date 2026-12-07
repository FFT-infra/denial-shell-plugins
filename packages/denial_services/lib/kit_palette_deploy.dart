/// Pure-Dart opt-in palette config deployment (copy or symlink), automatic
/// timestamped backups + atomic rollback, GNOME `gsettings` color-scheme sync,
/// and quote-aware shell-arg / `&&` hook command parser.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';

import 'detached_run.dart';
import 'kit_palette_templates.dart';

/// Parses a user-supplied palette reload hook command line into sequential
/// argv vectors split on unquoted `&&`.
///
/// Properly preserves single-quoted (`'...'`), double-quoted (`"..."`), and
/// backslash-escaped characters so arguments with spaces and chained commands
/// execute safely without `sh -c` injection.
List<List<String>> parsePaletteHookCommands(String rawCommand) {
  final input = rawCommand.trim();
  if (input.isEmpty) return const <List<String>>[];

  final commands = <List<String>>[];
  var currentCmd = <String>[];
  final token = StringBuffer();
  var hasToken = false;
  var inSingle = false;
  var inDouble = false;

  void flushToken() {
    if (!hasToken) return;
    currentCmd.add(token.toString());
    token.clear();
    hasToken = false;
  }

  void flushCommand() {
    flushToken();
    if (currentCmd.isNotEmpty) {
      commands.add(List<String>.unmodifiable(currentCmd));
      currentCmd = <String>[];
    }
  }

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (inSingle) {
      if (ch == "'") {
        inSingle = false;
      } else {
        token.write(ch);
      }
      continue;
    }
    if (inDouble) {
      if (ch == '"') {
        inDouble = false;
      } else if (ch == r'\' && i + 1 < input.length) {
        final next = input[i + 1];
        if (next == '"' || next == r'\' || next == r'$' || next == '`') {
          token.write(next);
          i++;
        } else {
          token.write(ch);
        }
      } else {
        token.write(ch);
      }
      continue;
    }

    if (ch == "'") {
      inSingle = true;
      hasToken = true;
      continue;
    }
    if (ch == '"') {
      inDouble = true;
      hasToken = true;
      continue;
    }
    if (ch == r'\' && i + 1 < input.length) {
      token.write(input[++i]);
      hasToken = true;
      continue;
    }
    if (ch == '&' && i + 1 < input.length && input[i + 1] == '&') {
      flushCommand();
      i++;
      continue;
    }
    if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
      flushToken();
      continue;
    }
    token.write(ch);
    hasToken = true;
  }
  flushCommand();
  return List<List<String>>.unmodifiable(commands);
}

/// Runner signature for pure-Dart unit testing of hook & gsettings execution.
typedef PaletteCommandRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
    });

Future<DetachedResult> _defaultPaletteRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
}) => runDetached(program, arguments, timeout: timeout);

/// Executes parsed hook command chains sequentially, stopping if any step fails.
Future<bool> runPaletteHookCommands(
  List<List<String>> commands, {
  PaletteCommandRunner? runner,
}) async {
  if (commands.isEmpty) return true;
  final exec = runner ?? _defaultPaletteRunner;
  for (final argv in commands) {
    if (argv.isEmpty) continue;
    final cmd = argv.first.trim();
    if (cmd.isEmpty) continue;
    final res = await exec(
      cmd,
      argv.skip(1).toList(growable: false),
      timeout: const Duration(seconds: 5),
    );
    if (res.exitCode != 0) return false;
  }
  return true;
}

/// Syncs GNOME desktop interface color-scheme (`prefer-dark` / `prefer-light`)
/// via `gsettings` strictly through [runDetached].
Future<bool> syncGnomeColorScheme(
  bool dark, {
  PaletteCommandRunner? runner,
}) async {
  final exec = runner ?? _defaultPaletteRunner;
  final res = await exec(
    'gsettings',
    <String>[
      'set',
      'org.gnome.desktop.interface',
      'color-scheme',
      dark ? 'prefer-dark' : 'prefer-light',
    ],
    timeout: const Duration(seconds: 3),
  );
  return res.exitCode == 0;
}

/// Resolves the active user XDG config base directory (`$XDG_CONFIG_HOME` or
/// `$HOME/.config`).
Directory? defaultPaletteConfigDirectory({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final xdg = env['XDG_CONFIG_HOME'];
  final home = env['HOME'];
  final base = xdg != null && xdg.startsWith('/')
      ? xdg
      : home != null && home.startsWith('/')
      ? '$home/.config'
      : null;
  return base == null ? null : Directory(base);
}

/// Reads persisted opt-in palette deployment settings from [store].
({Set<String> apps, bool useSymlink, bool syncGsettings})
readPaletteDeployPrefs({KitStore? store}) {
  final data = (store ?? kitStore).read();
  final rawApps = data['paletteDeployApps'];
  final validIds = <String>{
    for (final t in kBuiltinPaletteTemplates) t.appId,
  };
  final apps = <String>{
    if (rawApps is List)
      for (final item in rawApps)
        if (validIds.contains(item.toString())) item.toString(),
  };
  return (
    apps: apps,
    useSymlink: data['paletteDeployUseSymlink'] == true,
    syncGsettings: data['paletteSyncGsettings'] == true,
  );
}

/// Persists opt-in palette deployment settings into [store].
void savePaletteDeployPrefs({
  Set<String>? apps,
  bool? useSymlink,
  bool? syncGsettings,
  KitStore? store,
}) {
  final target = store ?? kitStore;
  if (apps != null) {
    final sorted = apps.toList()..sort();
    target.put('paletteDeployApps', sorted);
  }
  if (useSymlink != null) {
    target.put('paletteDeployUseSymlink', useSymlink);
  }
  if (syncGsettings != null) {
    target.put('paletteSyncGsettings', syncGsettings);
  }
}

/// Deploys rendered templates for opted-in [deployApps] directly into their
/// real XDG config directories (`~/.config/<app>/...`) as either atomic files
/// or symlinks to [cacheDir], creating a timestamped backup manifest prior to
/// overwriting any existing file.
Future<int> deployPaletteApps({
  required Set<String> deployApps,
  required Directory cacheDir,
  required Map<String, String> renderedByAppId,
  Directory? configDir,
  bool useSymlink = false,
  DateTime Function()? clock,
}) async {
  if (deployApps.isEmpty) return 0;
  final cfgBase = configDir ?? defaultPaletteConfigDirectory();
  if (cfgBase == null) return 0;

  final now = (clock ?? DateTime.now)();
  final stamp =
      '${now.year.toString().padLeft(4, '0')}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}_'
      '${now.hour.toString().padLeft(2, '0')}'
      '${now.minute.toString().padLeft(2, '0')}'
      '${now.second.toString().padLeft(2, '0')}_'
      '${now.millisecond.toString().padLeft(3, '0')}';

  final backupRoot = Directory('${cacheDir.path}/backups/$stamp');
  final manifestItems = <Map<String, Object?>>[];
  var deployed = 0;

  for (final tpl in kBuiltinPaletteTemplates) {
    if (!deployApps.contains(tpl.appId)) continue;
    final content = renderedByAppId[tpl.appId];
    if (content == null) continue;
    final targetPath = '${cfgBase.path}/${tpl.deployRelativePath}';
    final targetFile = File(targetPath);
    final targetLink = Link(targetPath);
    final cacheSourcePath = '${cacheDir.path}/${tpl.fileName}';

    await targetFile.parent.create(recursive: true);

    final entityType = await FileSystemEntity.type(
      targetPath,
      followLinks: false,
    );
    var skipWrite = false;
    if (entityType == FileSystemEntityType.link) {
      final existingTarget = await targetLink.target();
      if (useSymlink && existingTarget == cacheSourcePath) {
        skipWrite = true;
      } else {
        manifestItems.add(<String, Object?>{
          'appId': tpl.appId,
          'targetPath': targetPath,
          'existed': true,
          'wasSymlink': true,
          'previousLinkTarget': existingTarget,
        });
        await targetLink.delete();
      }
    } else if (entityType == FileSystemEntityType.file) {
      final prev = await targetFile.readAsString();
      if (!useSymlink && prev == content) {
        skipWrite = true;
      } else {
        await backupRoot.create(recursive: true);
        final bakFile = File('${backupRoot.path}/${tpl.appId}_${tpl.fileName}');
        await bakFile.writeAsString(prev, flush: true);
        manifestItems.add(<String, Object?>{
          'appId': tpl.appId,
          'targetPath': targetPath,
          'existed': true,
          'wasSymlink': false,
          'backupPath': bakFile.path,
        });
        if (useSymlink) {
          await targetFile.delete();
        }
      }
    } else if (entityType == FileSystemEntityType.notFound) {
      manifestItems.add(<String, Object?>{
        'appId': tpl.appId,
        'targetPath': targetPath,
        'existed': false,
        'wasSymlink': false,
      });
    } else {
      continue;
    }

    if (skipWrite) continue;

    if (useSymlink) {
      await targetLink.create(cacheSourcePath, recursive: true);
    } else {
      final tmp = File('$targetPath.$pid.tmp');
      try {
        await tmp.writeAsString(content, flush: true);
        await tmp.rename(targetPath);
      } finally {
        if (await tmp.exists()) await tmp.delete();
      }
    }
    deployed++;
  }

  if (manifestItems.isNotEmpty) {
    await backupRoot.create(recursive: true);
    final manifestFile = File('${backupRoot.path}/manifest.json');
    await manifestFile.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'timestamp': now.toIso8601String(),
        'items': manifestItems,
      })}\n',
      flush: true,
    );
  }
  return deployed;
}

/// Restores the most recent timestamped deployed app backup manifest under
/// `<cacheDir>/backups/*/manifest.json`, returning how many target files were
/// restored or cleaned up.
Future<int> restoreLastDeployedBackup({required Directory cacheDir}) async {
  final backupsDir = Directory('${cacheDir.path}/backups');
  if (!await backupsDir.exists()) return 0;

  final batches = <Directory>[];
  await for (final entity in backupsDir.list(followLinks: false)) {
    if (entity is Directory &&
        await File('${entity.path}/manifest.json').exists()) {
      batches.add(entity);
    }
  }
  if (batches.isEmpty) return 0;
  batches.sort((a, b) => a.path.compareTo(b.path));
  final latest = batches.last;
  final manifestFile = File('${latest.path}/manifest.json');

  Object? decoded;
  try {
    decoded = jsonDecode(await manifestFile.readAsString());
  } on Object {
    return 0;
  }
  if (decoded is! Map || decoded['items'] is! List) return 0;

  var restored = 0;
  for (final rawItem in decoded['items'] as List) {
    if (rawItem is! Map) continue;
    final targetPath = rawItem['targetPath']?.toString() ?? '';
    if (targetPath.isEmpty) continue;
    final existed = rawItem['existed'] == true;
    final wasSymlink = rawItem['wasSymlink'] == true;

    final currentType = await FileSystemEntity.type(
      targetPath,
      followLinks: false,
    );
    if (currentType == FileSystemEntityType.link) {
      await Link(targetPath).delete();
    } else if (currentType == FileSystemEntityType.file &&
        (!existed || wasSymlink)) {
      await File(targetPath).delete();
    }

    if (!existed) {
      restored++;
      continue;
    }

    if (wasSymlink) {
      final prevTarget = rawItem['previousLinkTarget']?.toString() ?? '';
      if (prevTarget.isNotEmpty) {
        await Link(targetPath).create(prevTarget, recursive: true);
        restored++;
      }
      continue;
    }

    final backupPath = rawItem['backupPath']?.toString() ?? '';
    if (backupPath.isEmpty) continue;
    final bakFile = File(backupPath);
    if (!await bakFile.exists()) continue;
    final prevContent = await bakFile.readAsString();
    final targetFile = File(targetPath);
    await targetFile.parent.create(recursive: true);
    final tmp = File('$targetPath.$pid.tmp');
    try {
      await tmp.writeAsString(prevContent, flush: true);
      await tmp.rename(targetPath);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
    restored++;
  }

  try {
    await latest.delete(recursive: true);
  } on FileSystemException {
    // Best-effort cleanup of consumed backup batch.
  }
  return restored;
}
