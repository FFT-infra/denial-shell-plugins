import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings.dart'
    show kitSettingsPages, kitSettingsToggles;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart' show kitPaletteOverride;
import 'package:denial_flutter_sdk/applications.dart'
    show applicationRecentsProvider;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceInstances;
import 'package:denial_module_engine/shell_script_runtime.dart'
    show ScriptLauncherItem, shellScriptManager;
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omni_file_rank.dart';
import 'omni_launcher_models.dart';
import 'omni_math_converter.dart';
import 'omni_spotlight_prefs.dart';

/// Quick Look file preview metadata and bounded content snippet.
class OmniFilePreviewData {
  const OmniFilePreviewData({
    required this.path,
    required this.exists,
    required this.isDirectory,
    required this.isImage,
    required this.sizeBytes,
    this.modified,
    this.snippet = '',
  });

  final String path;
  final bool exists;
  final bool isDirectory;
  final bool isImage;
  final int sizeBytes;
  final DateTime? modified;
  final String snippet;
}

const Set<String> _imageExts = <String>{
  '.png',
  '.jpg',
  '.jpeg',
  '.webp',
  '.gif',
  '.bmp',
  '.ico',
};

/// Reads bounded file stats and a safe UTF-8 text preview (or image flag) for
/// Quick Look without loading large binaries into memory.
Future<OmniFilePreviewData> readOmniFilePreview(String rawPath) async {
  final path = _expandHome(rawPath);
  try {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return OmniFilePreviewData(
        path: path,
        exists: false,
        isDirectory: false,
        isImage: false,
        sizeBytes: 0,
      );
    }
    if (type == FileSystemEntityType.directory) {
      final stat = await Directory(path).stat();
      return OmniFilePreviewData(
        path: path,
        exists: true,
        isDirectory: true,
        isImage: false,
        sizeBytes: stat.size,
        modified: stat.modified,
      );
    }
    final file = File(path);
    final stat = await file.stat();
    final lower = path.toLowerCase();
    final isImg = _imageExts.any(lower.endsWith);
    var snippet = '';
    if (!isImg && stat.size > 0) {
      final bytes = <int>[];
      await for (final chunk in file.openRead(0, 4096)) {
        bytes.addAll(chunk);
        if (bytes.length >= 4096) break;
      }
      final hasNull = bytes.contains(0);
      if (!hasNull) {
        snippet = utf8.decode(bytes, allowMalformed: true).trimRight();
      }
    }
    return OmniFilePreviewData(
      path: path,
      exists: true,
      isDirectory: false,
      isImage: isImg,
      sizeBytes: stat.size,
      modified: stat.modified,
      snippet: snippet,
    );
  } on Object {
    return OmniFilePreviewData(
      path: path,
      exists: false,
      isDirectory: false,
      isImage: false,
      sizeBytes: 0,
    );
  }
}

String _expandHome(String raw) {
  final home = Platform.environment['HOME']?.trim() ?? '';
  if (raw.startsWith('~/') && home.isNotEmpty) {
    return '$home/${raw.substring(2)}';
  }
  if (raw == '~' && home.isNotEmpty) return home;
  return raw;
}

/// Reads currently pinned Dock app IDs directly from `denial_dock.json` and
/// declarative `shellSurfaceInstances` so `denial_topbar_ui` remains decoupled
/// from `denial_dock_ui`.
Set<String> readOmniDockPinnedAppIds() {
  final out = <String>{};
  final raw = KitJsonFileStore(
    KitJsonFileStore.pluginFile('denial_dock.json'),
  ).readSync();
  final pinned = raw['pinnedApplications'];
  if (pinned is List) {
    for (final item in pinned) {
      if (item is Map) {
        final appId = item['appId']?.toString().trim().toLowerCase() ?? '';
        final id = item['id']?.toString().trim().toLowerCase() ?? '';
        if (appId.isNotEmpty) out.add(appId);
        if (id.isNotEmpty) out.add(id);
      }
    }
  }
  final primary = shellSurfaceInstances.byId('primary');
  if (primary?.pinnedApps != null) {
    for (final id in primary!.pinnedApps!) {
      final clean = id.trim().toLowerCase();
      if (clean.isNotEmpty) out.add(clean);
    }
  }
  return out;
}

/// Reads an ordered, deduplicated list of canonical pinned application IDs
/// (one entry per pinned app, stripping any `desktop:` prefix so taskbar and
/// Start menu never render duplicate or broken fallback icons).
List<String> readOmniDockPinnedAppList() {
  final out = <String>[];
  final seen = <String>{};
  void addCanonical(String raw) {
    var clean = raw.trim();
    if (clean.isEmpty) return;
    if (clean.toLowerCase().startsWith('desktop:')) {
      clean = clean.substring('desktop:'.length).trim();
    }
    if (clean.isEmpty) return;
    var stem = clean.toLowerCase();
    if (stem.endsWith('.desktop')) {
      stem = stem.substring(0, stem.length - '.desktop'.length);
    }
    if (stem.isEmpty || !seen.add(stem)) return;
    out.add(clean);
  }

  final raw = KitJsonFileStore(
    KitJsonFileStore.pluginFile('denial_dock.json'),
  ).readSync();
  final pinned = raw['pinnedApplications'];
  if (pinned is List) {
    for (final item in pinned) {
      if (item is Map) {
        final appId = item['appId']?.toString().trim() ?? '';
        final id = item['id']?.toString().trim() ?? '';
        addCanonical(appId.isNotEmpty ? appId : id);
      }
    }
  }
  final primary = shellSurfaceInstances.byId('primary');
  if (primary?.pinnedApps != null) {
    for (final id in primary!.pinnedApps!) {
      addCanonical(id);
    }
  }
  return out;
}

/// Runs bounded async `fd` file search scoped to `$HOME` (or explicit path)
/// while excluding heavy build/cache trees and deterministically ranking hits
/// with [rankOmniFiles].
Future<List<OmniLauncherEntry>> queryOmniFiles({
  required String needle,
  int maxResults = 20,
}) async {
  final home = Platform.environment['HOME']?.trim() ?? '';
  if (home.isEmpty || !home.startsWith('/')) {
    return const <OmniLauncherEntry>[];
  }
  var searchRoot = home;
  var pattern = needle.trim();
  if (pattern.length > 256) {
    pattern = pattern.substring(0, 256);
  }
  if (pattern.startsWith('~/')) {
    final rest = pattern.substring(2);
    final slash = rest.lastIndexOf('/');
    if (slash > 0) {
      final dirCandidate = '$home/${rest.substring(0, slash)}';
      if (Directory(dirCandidate).existsSync()) {
        searchRoot = dirCandidate;
        pattern = rest.substring(slash + 1);
      }
    } else {
      pattern = rest;
    }
  } else if (pattern.startsWith('/')) {
    final slash = pattern.lastIndexOf('/');
    if (slash > 0) {
      final dirCandidate = pattern.substring(0, slash);
      if (Directory(dirCandidate).existsSync()) {
        searchRoot = dirCandidate;
        pattern = pattern.substring(slash + 1);
      }
    }
  }
  final terms = pattern
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .take(8)
      .toList();
  final poolLimit = (maxResults * 10).clamp(80, 300);
  const excludes = <String>[
    '.git',
    'node_modules',
    '.dart_tool',
    '.cache',
    'target',
    '__pycache__',
    'venv',
    '.venv',
    'build',
    'dist',
    '.cargo',
    '.gradle',
    '.npm',
  ];
  final args = <String>[
    '-a',
    '--max-results',
    '$poolLimit',
    '--hidden',
    '--follow',
    '--one-file-system',
    '--ignore-case',
    if (terms.isNotEmpty) '--fixed-strings',
    for (final dir in excludes) ...<String>['--exclude', dir],
    '--color',
    'never',
    if (terms.isNotEmpty) ...<String>[
      for (var i = 1; i < terms.length; i++) ...<String>['--and', terms[i]],
      '--',
      terms.first,
    ] else ...<String>['--', '.'],
    searchRoot,
  ];
  var res = await runDetached(
    'fd',
    args,
    timeout: const Duration(seconds: 3),
    maxOutputBytes: 128 * 1024,
  );
  if (res.exitCode != 0 && res.stdout.trim().isEmpty) {
    res = await runDetached(
      'fdfind',
      args,
      timeout: const Duration(seconds: 3),
      maxOutputBytes: 128 * 1024,
    );
  }
  if (res.exitCode != 0 && res.stdout.trim().isEmpty) {
    final findArgs = <String>[
      searchRoot,
      '-maxdepth',
      '4',
      '-not',
      '-path',
      '*/.git/*',
      '-not',
      '-path',
      '*/node_modules/*',
      '-not',
      '-path',
      '*/.dart_tool/*',
      '-not',
      '-path',
      '*/.cache/*',
      for (final term in terms) ...<String>['-iname', '*$term*'],
    ];
    res = await runDetached(
      'find',
      findArgs,
      timeout: const Duration(seconds: 3),
      maxOutputBytes: 128 * 1024,
    );
  }
  if (res.exitCode != 0 && res.stdout.trim().isEmpty) {
    return const <OmniLauncherEntry>[];
  }
  final hits = <OmniFileHit>[];
  for (final rawLine in res.stdout.split('\n')) {
    final raw = rawLine.trim();
    if (raw.isEmpty || raw == searchRoot || raw.length > 4096) continue;
    final isDir = raw.endsWith('/');
    final path = isDir && raw.length > 1
        ? raw.substring(0, raw.length - 1)
        : raw;
    if (path == searchRoot) continue;
    final slash = path.lastIndexOf('/');
    final name = slash >= 0 ? path.substring(slash + 1) : path;
    final dir = slash > 0 ? path.substring(0, slash) : '/';
    if (name.isEmpty) continue;
    hits.add((path: path, name: name, dir: dir, isDir: isDir));
  }
  final ranked = rankOmniFiles(
    hits,
    pattern.isEmpty ? '.' : pattern,
    searchRoot,
    maxTerms: 8,
  );
  final entries = <OmniLauncherEntry>[];
  for (final hit in ranked.take(maxResults)) {
    final displayPath = home.isNotEmpty && hit.path.startsWith(home)
        ? '~${hit.path.substring(home.length)}'
        : hit.path;
    entries.add(
      OmniLauncherEntry(
        id: 'file:${hit.path}',
        mode: OmniLauncherMode.files,
        title: hit.name,
        subtitle: displayPath,
        badge: hit.isDir ? 'Folder' : 'File',
        iconName: hit.isDir ? 'folder' : 'doc.text',
        searchableText: hit.path,
        filePath: hit.path,
      ),
    );
  }
  return entries;
}

/// Aggregates synchronous Omni Launcher entries (apps, clipboard, calc,
/// settings, actions) and scores them with [shellOmniFrecency].
List<OmniLauncherEntry> collectSyncOmniEntries({
  required BuildContext context,
  required WidgetRef ref,
  required ShellServices services,
  required OmniLauncherMode activeMode,
  required String needle,
  required bool rawStartsWithEquals,
  required Set<String> pinnedDockApps,
  List<WallpaperCandidate> cachedWallpapers = const <WallpaperCandidate>[],
  List<ScriptLauncherItem> cachedScripts = const <ScriptLauncherItem>[],
  List<OmniLauncherEntry> cachedFiles = const <OmniLauncherEntry>[],
}) {
  final zh = kitIsChinese(context);
  final out = <OmniLauncherEntry>[];
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final apps = ref.read(services.applications);
  final recents = ref.read(applicationRecentsProvider);
  final recentSet = <String>{for (final r in recents) r.toLowerCase()};

  bool wants(OmniLauncherMode m) {
    if (activeMode == m) return true;
    if (activeMode != OmniLauncherMode.all) return false;
    return shellSpotlightPrefs.isSearchSourceEnabled(m.name);
  }

  // 1. Inline Calc / Unit & Currency Converter
  if (wants(OmniLauncherMode.calc) && needle.isNotEmpty) {
    final calc = evaluateOmniMathOrUnit(
      needle,
      allowPlainNumber:
          activeMode == OmniLauncherMode.calc || rawStartsWithEquals,
    );
    if (calc != null) {
      out.add(
        OmniLauncherEntry(
          id: 'calc:${calc.query}',
          mode: OmniLauncherMode.calc,
          title: calc.resultText,
          subtitle: calc.formula,
          badge: calc.isReferenceRate
              ? (zh ? '参考汇率' : 'Ref. rate')
              : calc.isConversion
              ? (zh ? '单位换算' : 'Convert')
              : (zh ? '计算结果' : 'Result'),
          iconName: 'equal.square',
          mathResult: calc.resultText,
          conversionBreakdown: calc.breakdown,
          metadata: <String, Object?>{
            'formula': calc.formula,
            'breakdown': calc.breakdown,
          },
        ),
      );
    }
  }

  // 2. Active Open Windows (Global Search) + Desktop Apps
  if (wants(OmniLauncherMode.apps)) {
    if (activeMode == OmniLauncherMode.all &&
        shellSpotlightPrefs.isSearchSourceEnabled('windows')) {
      final openWindows = ref.read(shellControllerProvider).openAppWindows;
      for (final win in openWindows) {
        if (!win.isUserApp) continue;
        final title = win.title.trim().isNotEmpty ? win.title.trim() : win.appId;
        final winEntry = OmniLauncherEntry(
          id: 'window:${win.objectId}',
          mode: OmniLauncherMode.apps,
          title: title,
          subtitle: win.appId,
          badge: zh ? '切换窗口' : 'Window',
          iconName: 'app',
          searchableText: '${win.title} ${win.appId} window 窗口',
          appId: win.appId,
          metadata: <String, Object?>{
            'windowId': win.objectId,
            'appId': win.appId,
            'minimized': win.minimized,
          },
        );
        final score = shellOmniFrecency.scoreEntry(
          needle,
          winEntry,
          isRecent: true,
          nowMs: nowMs,
        );
        if (score > 0) {
          out.add(
            winEntry.copyWith(score: score + (needle.isNotEmpty ? 18 : 6)),
          );
        }
      }
    }
    for (final app in apps) {
      final isPinned =
          pinnedDockApps.contains(app.appId.toLowerCase()) ||
          pinnedDockApps.contains(app.id.toLowerCase());
      final isRecent =
          recentSet.contains('desktop:${app.id}'.toLowerCase()) ||
          recentSet.contains(app.id.toLowerCase());
      final entry = OmniLauncherEntry(
        id: 'app:${app.id}',
        mode: OmniLauncherMode.apps,
        title: app.name,
        subtitle: app.appId,
        badge: isPinned ? (zh ? '已固定' : 'Pinned') : (zh ? '应用' : 'App'),
        iconName: 'app',
        searchableText: '${app.id} ${app.windowAppIds.join(' ')}',
        appId: app.appId,
        desktopId: app.id,
        isPinnedToDock: isPinned,
        metadata: <String, Object?>{
          'desktopId': app.id,
          'appId': app.appId,
          'windowAppIds': app.windowAppIds,
        },
      );
      final score = shellOmniFrecency.scoreEntry(
        needle,
        entry,
        isRecent: isRecent,
        nowMs: nowMs,
      );
      if (score > 0) out.add(entry.copyWith(score: score));
    }
  }

  // 3. Clipboard History
  if (wants(OmniLauncherMode.clipboard)) {
    final clips = ref.read(clipboardHistoryProvider).entries;
    for (final clip in clips.take(40)) {
      final label = clip.isImage
          ? (zh
                ? '图片 (${clip.width}x${clip.height})'
                : 'Image (${clip.width}x${clip.height})')
          : clip.preview.replaceAll('\n', ' ').trim();
      final sub = <String>[
        if (clip.sourceTitle.isNotEmpty) clip.sourceTitle,
        if (clip.sourceAppId.isNotEmpty && clip.sourceTitle.isEmpty)
          clip.sourceAppId,
        '${(clip.byteLength / 1024).toStringAsFixed(1)} KB',
      ].join(' - ');
      final entry = OmniLauncherEntry(
        id: 'clip:${clip.id}',
        mode: OmniLauncherMode.clipboard,
        title: label.isEmpty ? 'Clipboard #${clip.id}' : label,
        subtitle: sub,
        badge: clip.pinned ? (zh ? '置顶' : 'Pinned') : (zh ? '剪贴板' : 'Clip'),
        iconName: 'doc.on.clipboard',
        searchableText: '${clip.preview} ${clip.sourceTitle} ${clip.sourceAppId}',
        clipboardId: clip.id,
        clipboardIsImage: clip.isImage,
        metadata: <String, Object?>{
          'preview': clip.preview,
          'mimeTypes': clip.mimeTypes,
          'byteLength': clip.byteLength,
          'width': clip.width,
          'height': clip.height,
          'sourceAppId': clip.sourceAppId,
          'sourceTitle': clip.sourceTitle,
        },
      );
      final score = shellOmniFrecency.scoreEntry(needle, entry, nowMs: nowMs);
      if (score > 0) out.add(entry.copyWith(score: score));
    }
  }

  // 4. Settings Routes & Direct Quick Toggles
  if (wants(OmniLauncherMode.settings)) {
    for (final toggle in kitSettingsToggles.search(needle, limit: 6)) {
      final on = toggle.read();
      final title = zh && toggle.zhLabel.isNotEmpty
          ? toggle.zhLabel
          : toggle.label;
      final toggleEntry = OmniLauncherEntry(
        id: 'settings_toggle:${toggle.id}',
        mode: OmniLauncherMode.settings,
        title: title,
        subtitle: on ? kitTr(context, 'On') : kitTr(context, 'Off'),
        badge: zh ? '一键切换' : 'Toggle',
        iconName: 'slider.horizontal.3',
        searchableText:
            '${toggle.label} ${toggle.zhLabel} ${toggle.keywords.join(' ')}',
        settingsPageId: toggle.pageId,
        settingsTabId: toggle.tabId,
        metadata: <String, Object?>{'toggleId': toggle.id},
      );
      final score = shellOmniFrecency.scoreEntry(
        needle,
        toggleEntry,
        nowMs: nowMs,
      );
      if (score > 0) out.add(toggleEntry.copyWith(score: score + 14));
    }
    for (final palette in KitPalette.omarchyOfficial) {
      final active = kitPaletteOverride.value == palette.id;
      final themeEntry = OmniLauncherEntry(
        id: 'theme:${palette.id}',
        mode: OmniLauncherMode.settings,
        title: zh ? '主题: ${palette.label}' : 'Theme: ${palette.label}',
        subtitle: active
            ? (zh ? '当前配色方案' : 'Active color palette')
            : (zh ? '一键切换配色方案' : 'Apply color palette'),
        badge: zh ? '配色' : 'Theme',
        iconName: 'paintbrush.fill',
        searchableText:
            'theme palette style color omarchy ${palette.id} ${palette.label} 主题 配色',
        metadata: <String, Object?>{'paletteId': palette.id},
      );
      final score = shellOmniFrecency.scoreEntry(
        needle,
        themeEntry,
        nowMs: nowMs,
      );
      if (score > 0) out.add(themeEntry.copyWith(score: score + 10));
    }
    if (kitPaletteOverride.value != null) {
      final resetEntry = OmniLauncherEntry(
        id: 'theme:reset',
        mode: OmniLauncherMode.settings,
        title: zh ? '主题: 恢复预设默认' : 'Theme: Preset Default',
        subtitle: zh ? '清除配色覆盖并跟随当前预设' : 'Clear palette override',
        badge: zh ? '配色' : 'Theme',
        iconName: 'paintbrush.fill',
        searchableText: 'theme palette reset default 主题 配色 重置 默认',
        metadata: const <String, Object?>{'paletteId': '__reset__'},
      );
      final score = shellOmniFrecency.scoreEntry(
        needle,
        resetEntry,
        nowMs: nowMs,
      );
      if (score > 0) out.add(resetEntry.copyWith(score: score + 10));
    }
    for (final page in kitSettingsPages.pages) {
      final pageTitle = page.title(context);
      final pageSub = page.subtitle?.call(context) ?? page.id;
      final pageEntry = OmniLauncherEntry(
        id: 'settings:${page.id}',
        mode: OmniLauncherMode.settings,
        title: pageTitle,
        subtitle: pageSub,
        badge: zh ? '设置' : 'Settings',
        iconName: 'gearshape',
        searchableText: '${page.id} ${page.keywords.join(' ')}',
        settingsPageId: page.id,
      );
      final pageScore = shellOmniFrecency.scoreEntry(
        needle,
        pageEntry,
        nowMs: nowMs,
      );
      if (pageScore > 0) out.add(pageEntry.copyWith(score: pageScore));

      for (final item in page.searchItems) {
        final itemTitle = zh ? item.zhLabel : item.label;
        final itemSection = zh ? item.zhSection : item.section;
        final subEntry = OmniLauncherEntry(
          id: 'settings:${page.id}:${item.tabId ?? ''}:${item.focusId ?? item.label}',
          mode: OmniLauncherMode.settings,
          title: itemTitle,
          subtitle: '$pageTitle - $itemSection',
          badge: zh ? '设置项' : 'Setting',
          iconName: 'slider.horizontal.3',
          searchableText: '${item.label} ${item.zhLabel} ${item.keywords.join(' ')}',
          settingsPageId: page.id,
          settingsTabId: item.tabId,
          settingsFocusId: item.focusId,
        );
        final subScore = shellOmniFrecency.scoreEntry(
          needle,
          subEntry,
          nowMs: nowMs,
        );
        if (subScore > 0) out.add(subEntry.copyWith(score: subScore));
      }
    }
  }

  // 5. Actions
  if (wants(OmniLauncherMode.actions)) {
    for (final spec in kitActions.specs) {
      final entry = OmniLauncherEntry(
        id: 'action:${spec.id}',
        mode: OmniLauncherMode.actions,
        title: spec.label(chinese: zh),
        subtitle: spec.defaultShortcut != null
            ? '${spec.id} (${spec.defaultShortcut})'
            : spec.id,
        badge: zh ? '动作' : 'Action',
        iconName: spec.iconName ?? 'bolt',
        searchableText: '${spec.id} ${spec.labelEn} ${spec.labelZh}',
        actionId: spec.id,
      );
      final score = shellOmniFrecency.scoreEntry(needle, entry, nowMs: nowMs);
      if (score > 0) out.add(entry.copyWith(score: score));
    }
  }

  // 6. Wallpapers (already fetched asynchronously)
  if (wants(OmniLauncherMode.wallpaper)) {
    for (final wp in cachedWallpapers) {
      final path = wp.resource?.path ?? wp.id;
      final entry = OmniLauncherEntry(
        id: 'wallpaper:${wp.key}',
        mode: OmniLauncherMode.wallpaper,
        title: wp.label.isEmpty ? path.split('/').last : wp.label,
        subtitle: path,
        badge: zh ? '壁纸' : 'Wallpaper',
        iconName: 'photo',
        searchableText: '$path ${wp.label}',
        wallpaperPath: path,
        wallpaperKey: wp.key,
        metadata: <String, Object?>{'candidate': wp},
      );
      final score = shellOmniFrecency.scoreEntry(needle, entry, nowMs: nowMs);
      if (score > 0) out.add(entry.copyWith(score: score));
    }
  }

  // 7. QuickJS Script Launcher Items
  if (wants(OmniLauncherMode.scripts)) {
    for (final item in cachedScripts) {
      final entry = OmniLauncherEntry(
        id: 'script:${item.packId}:${item.id}',
        mode: OmniLauncherMode.scripts,
        title: item.name,
        subtitle: item.subtitle.isNotEmpty
            ? '${item.subtitle} (${item.packId})'
            : item.packId,
        badge: zh ? '脚本' : 'Script',
        iconName: item.iconName,
        searchableText: '${item.packId} ${item.id} ${item.subtitle}',
        scriptPackId: item.packId,
        scriptItemId: item.id,
        metadata: <String, Object?>{'scriptItem': item},
      );
      final score = shellOmniFrecency.scoreEntry(needle, entry, nowMs: nowMs);
      if (score > 0) out.add(entry.copyWith(score: score));
    }
  }

  // 8. Files (already fetched asynchronously via `fd`)
  if (wants(OmniLauncherMode.files)) {
    for (final fileEntry in cachedFiles) {
      final score = shellOmniFrecency.scoreEntry(
        needle,
        fileEntry,
        nowMs: nowMs,
      );
      if (score > 0 || activeMode == OmniLauncherMode.files) {
        out.add(fileEntry.copyWith(score: score > 0 ? score : 120));
      }
    }
  }

  out.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });

  final limit = activeMode == OmniLauncherMode.all ? 48 : 80;
  return out.length > limit ? out.sublist(0, limit) : out;
}

/// Fetches local wallpaper candidates when needed by Omni Launcher.
Future<List<WallpaperCandidate>> queryOmniWallpapers(
  WidgetRef ref,
  String needle,
) async {
  try {
    final source = ref.read(localWallpaperSourceProvider);
    final page = await source.search(
      WallpaperQuery(
        text: needle,
        page: 1,
        limit: 18,
        targetPixelSize: const Size(320, 180),
      ),
    );
    return page.items;
  } on Object {
    return const <WallpaperCandidate>[];
  }
}

/// Queries QuickJS script packs implementing `launcherSource`.
Future<List<ScriptLauncherItem>> queryOmniScriptEntries(String needle) async {
  if (!shellScriptManager.hasLauncherSources) {
    return const <ScriptLauncherItem>[];
  }
  try {
    return await shellScriptManager.queryLauncherSources(needle);
  } on Object {
    return const <ScriptLauncherItem>[];
  }
}
