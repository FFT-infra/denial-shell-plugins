/// Pure-Dart opt-in palette config deployment (copy or symlink), automatic
/// timestamped backups + atomic rollback, GNOME `gsettings` color-scheme sync,
/// and quote-aware shell-arg / `&&` hook command parser.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';

import 'detached_run.dart';
import 'kit_palette_injector.dart';
import 'kit_palette_templates.dart';

export 'kit_palette_injector.dart';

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

/// Target file and rendered content for a custom `.tpl`/`.tmpl` `@output:`
/// deployment inside `$XDG_CONFIG_HOME` / `configDir`.
class PaletteCustomDeployTarget {
  const PaletteCustomDeployTarget({
    required this.id,
    required this.targetFile,
    required this.content,
  });

  final String id;
  final File targetFile;
  final String content;
}

/// Reads persisted opt-in palette deployment and injection settings from [store].
({
  Set<String> apps,
  Set<String> injectApps,
  bool useSymlink,
  bool syncGsettings,
})
readPaletteDeployPrefs({KitStore? store}) {
  final data = (store ?? kitStore).read();
  final rawApps = data['paletteDeployApps'];
  final rawInject = data['paletteInjectApps'];
  final validIds = <String>{
    for (final t in kBuiltinPaletteTemplates) t.appId,
  };
  final apps = <String>{
    if (rawApps is List)
      for (final item in rawApps)
        if (validIds.contains(item.toString())) item.toString(),
  };
  final injectApps = <String>{
    if (rawInject is List)
      for (final item in rawInject)
        if (kPaletteInjectionTargets.containsKey(item.toString()) ||
            item.toString() == 'vscode' ||
            item.toString() == 'firefox')
          item.toString(),
  };
  return (
    apps: apps,
    injectApps: injectApps,
    useSymlink: data['paletteDeployUseSymlink'] == true,
    syncGsettings: data['paletteSyncGsettings'] == true,
  );
}

/// Persists opt-in palette deployment and injection settings into [store].
void savePaletteDeployPrefs({
  Set<String>? apps,
  Set<String>? injectApps,
  bool? useSymlink,
  bool? syncGsettings,
  KitStore? store,
}) {
  final target = store ?? kitStore;
  if (apps != null) {
    final sorted = apps.toList()..sort();
    target.put('paletteDeployApps', sorted);
  }
  if (injectApps != null) {
    final sorted = injectApps.toList()..sort();
    target.put('paletteInjectApps', sorted);
  }
  if (useSymlink != null) {
    target.put('paletteDeployUseSymlink', useSymlink);
  }
  if (syncGsettings != null) {
    target.put('paletteSyncGsettings', syncGsettings);
  }
}

String _sanitizeBackupName(String raw) =>
    raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

Future<String> _readFileOrEmpty(File file) async {
  final entityType = await FileSystemEntity.type(
    file.path,
    followLinks: false,
  );
  if (entityType != FileSystemEntityType.file &&
      entityType != FileSystemEntityType.link) {
    return '';
  }
  try {
    return await file.readAsString();
  } on FileSystemException {
    return '';
  }
}

Future<bool> _backupAndWriteTarget({
  required String appId,
  required String backupFileName,
  required File targetFile,
  required String content,
  required bool useSymlink,
  String? cacheSourcePath,
  required Directory backupRoot,
  required List<Map<String, Object?>> manifestItems,
}) async {
  final targetPath = targetFile.path;
  final targetLink = Link(targetPath);
  await targetFile.parent.create(recursive: true);

  final entityType = await FileSystemEntity.type(
    targetPath,
    followLinks: false,
  );
  if (entityType == FileSystemEntityType.link) {
    final existingTarget = await targetLink.target();
    if (useSymlink &&
        cacheSourcePath != null &&
        existingTarget == cacheSourcePath) {
      return false;
    }
    manifestItems.add(<String, Object?>{
      'appId': appId,
      'targetPath': targetPath,
      'existed': true,
      'wasSymlink': true,
      'previousLinkTarget': existingTarget,
    });
    await targetLink.delete();
  } else if (entityType == FileSystemEntityType.file) {
    final prev = await targetFile.readAsString();
    if (!useSymlink && prev == content) {
      return false;
    }
    await backupRoot.create(recursive: true);
    final bakFile = File(
      '${backupRoot.path}/${_sanitizeBackupName('${appId}_$backupFileName')}',
    );
    await bakFile.writeAsString(prev, flush: true);
    manifestItems.add(<String, Object?>{
      'appId': appId,
      'targetPath': targetPath,
      'existed': true,
      'wasSymlink': false,
      'backupPath': bakFile.path,
    });
    if (useSymlink) {
      await targetFile.delete();
    }
  } else if (entityType == FileSystemEntityType.notFound) {
    manifestItems.add(<String, Object?>{
      'appId': appId,
      'targetPath': targetPath,
      'existed': false,
      'wasSymlink': false,
    });
  } else {
    return false;
  }

  if (useSymlink && cacheSourcePath != null) {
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
  return true;
}

/// Deploys rendered templates for opted-in [deployApps], custom `.tmpl`/`.tpl`
/// [customTargets], and marked-block host config injections ([injectApps]) into
/// their real XDG config directories, creating a unified timestamped backup
/// manifest prior to modifying any existing file.
Future<int> deployPaletteApps({
  required Set<String> deployApps,
  required Directory cacheDir,
  required Map<String, String> renderedByAppId,
  Directory? configDir,
  bool useSymlink = false,
  Set<String> injectApps = const <String>{},
  List<PaletteCustomDeployTarget> customTargets =
      const <PaletteCustomDeployTarget>[],
  DateTime Function()? clock,
}) async {
  if (deployApps.isEmpty && injectApps.isEmpty && customTargets.isEmpty) {
    return 0;
  }
  final cfgBase = configDir ?? defaultPaletteConfigDirectory();
  if (cfgBase == null) return 0;

  final now = (clock ?? DateTime.now)();
  final baseStamp =
      '${now.year.toString().padLeft(4, '0')}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}_'
      '${now.hour.toString().padLeft(2, '0')}'
      '${now.minute.toString().padLeft(2, '0')}'
      '${now.second.toString().padLeft(2, '0')}_'
      '${now.millisecond.toString().padLeft(3, '0')}';

  var backupRoot = Directory('${cacheDir.path}/backups/$baseStamp');
  var seq = 1;
  while (await backupRoot.exists()) {
    backupRoot = Directory('${cacheDir.path}/backups/${baseStamp}_$seq');
    seq++;
  }

  final manifestItems = <Map<String, Object?>>[];
  final writtenTargets = <String>{};
  var deployed = 0;

  final effectiveDeployApps = <String>{...deployApps, ...injectApps};
  for (final tpl in kBuiltinPaletteTemplates) {
    if (!effectiveDeployApps.contains(tpl.appId)) continue;
    final content = renderedByAppId[tpl.appId];
    if (content == null) continue;
    final targetFile = File('${cfgBase.path}/${tpl.deployRelativePath}');
    if (!writtenTargets.add(targetFile.path)) continue;
    final ok = await _backupAndWriteTarget(
      appId: tpl.appId,
      backupFileName: tpl.fileName,
      targetFile: targetFile,
      content: content,
      useSymlink: useSymlink,
      cacheSourcePath: '${cacheDir.path}/${tpl.fileName}',
      backupRoot: backupRoot,
      manifestItems: manifestItems,
    );
    if (ok) deployed++;
  }

  for (final custom in customTargets) {
    if (!writtenTargets.add(custom.targetFile.path)) continue;
    final fileName = custom.targetFile.uri.pathSegments.last;
    final ok = await _backupAndWriteTarget(
      appId: custom.id,
      backupFileName: fileName,
      targetFile: custom.targetFile,
      content: custom.content,
      useSymlink: false,
      backupRoot: backupRoot,
      manifestItems: manifestItems,
    );
    if (ok) deployed++;
  }

  final sortedInject = injectApps.toList()..sort();
  final deployedById = <String, PaletteTemplateEntry>{
    for (final tpl in kBuiltinPaletteTemplates)
      if (effectiveDeployApps.contains(tpl.appId)) tpl.appId: tpl,
  };
  for (final appId in sortedInject) {
    final spec = kPaletteInjectionTargets[appId];
    if (spec != null) {
      // Only inject when the palette file was deployed in this pass or already
      // exists on disk so host configs never gain dangling include errors.
      final tpl = deployedById[appId];
      if (tpl == null) {
        final fallbackTpl = kBuiltinPaletteTemplates
            .where((t) => t.appId == appId)
            .firstOrNull;
        if (fallbackTpl != null &&
            !await File(
              '${cfgBase.path}/${fallbackTpl.deployRelativePath}',
            ).exists()) {
          continue;
        }
      }
      final targetFile = File('${cfgBase.path}/${spec.configRelativePath}');
      if (!writtenTargets.add(targetFile.path)) continue;
      final existing = await _readFileOrEmpty(targetFile);
      final String nextContent;
      if (appId == 'alacritty') {
        nextContent = upsertAlacrittyImport(
          existing,
          '${cfgBase.path}/alacritty/denial-palette.toml',
        );
      } else if (appId == 'starship') {
        final table = renderedByAppId['starship'] ?? '';
        if (table.trim().isEmpty) continue;
        nextContent = upsertStarshipPalette(existing, table);
      } else {
        nextContent = upsertMarkedConfigBlock(
          existing,
          line: spec.buildDirective(cfgBase),
          style: spec.style,
          placement: spec.placement,
          sectionHeader: spec.sectionHeader,
        );
      }
      final ok = await _backupAndWriteTarget(
        appId: 'inject_$appId',
        backupFileName: targetFile.uri.pathSegments.last,
        targetFile: targetFile,
        content: nextContent,
        useSymlink: false,
        backupRoot: backupRoot,
        manifestItems: manifestItems,
      );
      if (ok) deployed++;
      continue;
    }

    if (appId == 'vscode') {
      final paletteJson = renderedByAppId['vscode'];
      if (paletteJson == null) continue;
      final settingsFile = File('${cfgBase.path}/Code/User/settings.json');
      if (!writtenTargets.add(settingsFile.path)) continue;
      final existing = await _readFileOrEmpty(settingsFile);
      final merged = mergeVscodeColorCustomizations(existing, paletteJson);
      if (merged == null) continue;
      final ok = await _backupAndWriteTarget(
        appId: 'inject_vscode',
        backupFileName: 'settings.json',
        targetFile: settingsFile,
        content: merged,
        useSymlink: false,
        backupRoot: backupRoot,
        manifestItems: manifestItems,
      );
      if (ok) deployed++;
      continue;
    }

    if (appId == 'firefox') {
      final home = Platform.environment['HOME']?.trim() ?? '';
      final ffRoot = home.isNotEmpty
          ? Directory('$home/.mozilla/firefox')
          : null;
      if (ffRoot == null || !await ffRoot.exists()) continue;
      final cssSource = '${cfgBase.path}/denial/firefox-palette.css';
      if (!effectiveDeployApps.contains('firefox') &&
          !await File(cssSource).exists()) {
        continue;
      }
      await for (final ent in ffRoot.list(followLinks: false)) {
        if (ent is! Directory) continue;
        final chromeDir = Directory('${ent.path}/chrome');
        final userChrome = File('${chromeDir.path}/userChrome.css');
        if (!await chromeDir.exists() && !await userChrome.exists()) continue;
        if (!writtenTargets.add(userChrome.path)) continue;
        final existing = await _readFileOrEmpty(userChrome);
        final nextContent = upsertMarkedConfigBlock(
          existing,
          line: '@import url("file://$cssSource");',
          style: PaletteMarkerStyle.css,
          placement: PaletteInjectionPlacement.prepend,
        );
        final ok = await _backupAndWriteTarget(
          appId: 'inject_firefox',
          backupFileName: 'userChrome.css',
          targetFile: userChrome,
          content: nextContent,
          useSymlink: false,
          backupRoot: backupRoot,
          manifestItems: manifestItems,
        );
        if (ok) deployed++;
      }
    }
  }

  // Clean up previously injected marker blocks for targets the user unchecked.
  for (final entry in kPaletteInjectionTargets.entries) {
    if (injectApps.contains(entry.key)) continue;
    final spec = entry.value;
    final targetFile = File('${cfgBase.path}/${spec.configRelativePath}');
    if (writtenTargets.contains(targetFile.path)) continue;
    if (!await targetFile.exists()) continue;
    final existing = await _readFileOrEmpty(targetFile);
    final String cleaned;
    if (entry.key == 'alacritty') {
      final tomlPath = '${cfgBase.path}/alacritty/denial-palette.toml';
      if (!hasMarkedConfigBlock(existing, style: spec.style) &&
          !existing.contains('"$tomlPath"')) {
        continue;
      }
      cleaned = removeAlacrittyImport(existing, tomlPath);
    } else if (entry.key == 'starship') {
      if (!hasMarkedConfigBlock(existing, style: spec.style) &&
          !existing.contains('# >>> denial-palette-key >>>')) {
        continue;
      }
      cleaned = removeStarshipPalette(existing);
    } else {
      if (!hasMarkedConfigBlock(existing, style: spec.style)) continue;
      cleaned = removeMarkedConfigBlock(existing, style: spec.style);
    }
    if (cleaned == existing) continue;
    writtenTargets.add(targetFile.path);
    final ok = await _backupAndWriteTarget(
      appId: 'uninject_${entry.key}',
      backupFileName: targetFile.uri.pathSegments.last,
      targetFile: targetFile,
      content: cleaned,
      useSymlink: false,
      backupRoot: backupRoot,
      manifestItems: manifestItems,
    );
    if (ok) deployed++;
  }

  if (!injectApps.contains('vscode')) {
    final settingsFile = File('${cfgBase.path}/Code/User/settings.json');
    if (!writtenTargets.contains(settingsFile.path) &&
        await settingsFile.exists()) {
      final existing = await _readFileOrEmpty(settingsFile);
      final cleaned = removeVscodeColorCustomizations(
        existing,
        kVscodeManagedColorKeys,
      );
      if (cleaned != null && cleaned != existing) {
        writtenTargets.add(settingsFile.path);
        final ok = await _backupAndWriteTarget(
          appId: 'uninject_vscode',
          backupFileName: 'settings.json',
          targetFile: settingsFile,
          content: cleaned,
          useSymlink: false,
          backupRoot: backupRoot,
          manifestItems: manifestItems,
        );
        if (ok) deployed++;
      }
    }
  }

  if (!injectApps.contains('firefox')) {
    final home = Platform.environment['HOME']?.trim() ?? '';
    final ffRoot = home.isNotEmpty
        ? Directory('$home/.mozilla/firefox')
        : null;
    if (ffRoot != null && await ffRoot.exists()) {
      await for (final ent in ffRoot.list(followLinks: false)) {
        if (ent is! Directory) continue;
        final userChrome = File('${ent.path}/chrome/userChrome.css');
        if (writtenTargets.contains(userChrome.path) ||
            !await userChrome.exists()) {
          continue;
        }
        final existing = await _readFileOrEmpty(userChrome);
        if (!hasMarkedConfigBlock(existing, style: PaletteMarkerStyle.css)) {
          continue;
        }
        writtenTargets.add(userChrome.path);
        final cleaned = removeMarkedConfigBlock(
          existing,
          style: PaletteMarkerStyle.css,
        );
        final ok = await _backupAndWriteTarget(
          appId: 'uninject_firefox',
          backupFileName: 'userChrome.css',
          targetFile: userChrome,
          content: cleaned,
          useSymlink: false,
          backupRoot: backupRoot,
          manifestItems: manifestItems,
        );
        if (ok) deployed++;
      }
    }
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
