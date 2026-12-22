/// Pure-Dart domain logic for the macOS 26 Liquid Glass Spotlight skin:
/// search history recall, Top Hit inline ghost autocomplete, grouped section
/// layout with cross-section jumping, and per-item contextual actions.
///
/// Kept strictly free of Flutter imports so unit tests run directly under
/// standalone `dart`.
library;

import 'package:denial_design/kit_store.dart';

import 'omni_launcher_models.dart';

const String _historyStoreKey = 'omniSpotlightHistory';

/// Persistent deduplicated ring buffer of recent Spotlight queries, oldest to
/// newest, supporting macOS/Spotlight Up/Down recall on an empty query field.
class OmniSearchHistory {
  OmniSearchHistory({this.maxEntries = 32, this.persist = true});

  final int maxEntries;
  final bool persist;
  final List<String> _entries = <String>[];
  bool _loaded = false;

  List<String> get entries => List<String>.unmodifiable(_entries);

  void load() {
    if (_loaded) return;
    _loaded = true;
    if (!persist) return;
    final raw = kitStore.read()[_historyStoreKey];
    if (raw is List) {
      for (final item in raw) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) _entries.add(s);
      }
      if (_entries.length > maxEntries) {
        _entries.removeRange(0, _entries.length - maxEntries);
      }
    }
  }

  void record(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _entries.remove(trimmed);
    _entries.add(trimmed);
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    if (persist) {
      kitStore.put(_historyStoreKey, List<String>.of(_entries));
    }
  }

  /// Steps through [_entries]: [delta] < 0 walks to older queries (Up arrow),
  /// [delta] > 0 walks toward newer queries (Down arrow). Returns `null` when
  /// stepping past the newest entry back to an empty input.
  int? step(int? current, int delta) {
    if (_entries.isEmpty || delta == 0) return null;
    if (current == null) {
      return delta < 0 ? _entries.length - 1 : null;
    }
    final next = current + delta;
    if (next < 0) return 0;
    if (next >= _entries.length) return null;
    return next;
  }
}

final OmniSearchHistory shellSpotlightHistory = OmniSearchHistory();

/// Computes the macOS Spotlight Top Hit inline ghost suffix appended after the
/// user's typed text (e.g. query `"fir"` + topTitle `"Firefox"` -> `"efox"`).
/// Returns an empty string when there is no clean prefix match or when the
/// query uses an explicit mode prefix (`>`, `=`, `f:`, `/`, `~/`).
String computeSpotlightInlineCompletion(String rawQuery, String? topTitle) {
  if (topTitle == null || topTitle.isEmpty) return '';
  if (rawQuery.isEmpty) return '';
  final trimmedLeft = rawQuery.trimLeft();
  if (trimmedLeft.isEmpty ||
      trimmedLeft.startsWith('>') ||
      trimmedLeft.startsWith('=') ||
      trimmedLeft.startsWith('/') ||
      trimmedLeft.startsWith('~/') ||
      RegExp(r'^[a-zA-Z]{1,4}:').hasMatch(trimmedLeft)) {
    return '';
  }
  final qLower = rawQuery.toLowerCase();
  final tLower = topTitle.toLowerCase();
  if (!tLower.startsWith(qLower) || topTitle.length <= rawQuery.length) {
    return '';
  }
  return topTitle.substring(rawQuery.length);
}

/// Concise macOS 26 Spotlight inline header action verb appended inside the
/// completion pill (e.g. `Notes — 打开`).
String spotlightPrimaryActionVerb(
  OmniLauncherEntry entry, {
  required bool zh,
}) => switch (entry.mode) {
  OmniLauncherMode.apps =>
    entry.metadata['windowId'] is int
        ? (zh ? '切换' : 'Switch')
        : (zh ? '打开' : 'Open'),
  OmniLauncherMode.files => zh ? '打开' : 'Open',
  OmniLauncherMode.calc => zh ? '复制' : 'Copy',
  OmniLauncherMode.clipboard => zh ? '复制' : 'Copy',
  OmniLauncherMode.wallpaper => zh ? '设为壁纸' : 'Apply',
  OmniLauncherMode.settings => zh ? '打开' : 'Open',
  OmniLauncherMode.actions => zh ? '运行' : 'Run',
  OmniLauncherMode.scripts => zh ? '运行' : 'Run',
  OmniLauncherMode.all => zh ? '打开' : 'Open',
};

/// One contextual action shown inside Spotlight's in-place Actions drawer
/// (`Tab` / `Ctrl+K`).
class OmniItemAction {
  const OmniItemAction({
    required this.id,
    required this.label,
    required this.iconName,
    this.shortcutHint = '',
    this.destructive = false,
  });

  final String id;
  final String label;
  final String iconName;
  final String shortcutHint;
  final bool destructive;
}

/// Builds the ordered list of contextual actions for [entry].
List<OmniItemAction> buildOmniItemActions(
  OmniLauncherEntry entry, {
  required bool zh,
}) {
  final actions = <OmniItemAction>[];
  switch (entry.mode) {
    case OmniLauncherMode.apps:
      final isWindow = entry.metadata['windowId'] is int;
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: isWindow
              ? (zh ? '切换到窗口' : 'Switch to Window')
              : (zh ? '打开应用' : 'Open Application'),
          iconName: 'arrow.up.right.square',
          shortcutHint: '↵',
        ),
      );
      if (entry.supportsDockPin) {
        actions.add(
          OmniItemAction(
            id: 'toggle_pin',
            label: entry.isPinnedToDock
                ? (zh ? '从程序坞中移除' : 'Remove from Dock')
                : (zh ? '在程序坞中保留' : 'Keep in Dock'),
            iconName: 'pin',
          ),
        );
      }
      if (entry.filePath != null && entry.filePath!.isNotEmpty) {
        actions.add(
          OmniItemAction(
            id: 'reveal',
            label: zh ? '在文件管理器中显示' : 'Show in Files',
            iconName: 'folder',
            shortcutHint: '⌘↵',
          ),
        );
      }
      actions.add(
        OmniItemAction(
          id: 'copy',
          label: zh ? '复制应用名称' : 'Copy Name',
          iconName: 'doc.on.doc',
          shortcutHint: '⌘C',
        ),
      );
    case OmniLauncherMode.files:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '打开文件' : 'Open',
          iconName: 'arrow.up.right.square',
          shortcutHint: '↵',
        ),
      );
      if (entry.filePath != null && entry.filePath!.isNotEmpty) {
        actions.add(
          OmniItemAction(
            id: 'reveal',
            label: zh ? '在文件管理器中显示' : 'Show in Files',
            iconName: 'folder',
            shortcutHint: '⌘↵',
          ),
        );
        actions.add(
          OmniItemAction(
            id: 'copy_path',
            label: zh ? '复制完整路径' : 'Copy Path',
            iconName: 'doc.on.doc',
            shortcutHint: '⌘C',
          ),
        );
        actions.add(
          OmniItemAction(
            id: 'trash',
            label: zh ? '移到废纸篓' : 'Move to Trash',
            iconName: 'trash',
            destructive: true,
          ),
        );
      }
    case OmniLauncherMode.calc:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '复制计算结果' : 'Copy Result',
          iconName: 'doc.on.doc',
          shortcutHint: '↵',
        ),
      );
      if (entry.conversionBreakdown != null &&
          entry.conversionBreakdown!.isNotEmpty) {
        actions.add(
          OmniItemAction(
            id: 'copy_breakdown',
            label: zh ? '复制完整换算' : 'Copy Full Breakdown',
            iconName: 'text.alignleft',
          ),
        );
      }
    case OmniLauncherMode.clipboard:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '复制到剪贴板' : 'Copy to Clipboard',
          iconName: 'doc.on.doc',
          shortcutHint: '↵',
        ),
      );
    case OmniLauncherMode.wallpaper:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '设为桌面壁纸' : 'Set as Wallpaper',
          iconName: 'photo',
          shortcutHint: '↵',
        ),
      );
      if (entry.wallpaperPath != null && entry.wallpaperPath!.isNotEmpty) {
        actions.add(
          OmniItemAction(
            id: 'reveal',
            label: zh ? '在文件管理器中显示' : 'Show in Files',
            iconName: 'folder',
            shortcutHint: '⌘↵',
          ),
        );
        actions.add(
          OmniItemAction(
            id: 'copy_path',
            label: zh ? '复制壁纸路径' : 'Copy Path',
            iconName: 'doc.on.doc',
          ),
        );
      }
    case OmniLauncherMode.settings:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '打开设置项' : 'Open Setting',
          iconName: 'gearshape',
          shortcutHint: '↵',
        ),
      );
    case OmniLauncherMode.actions:
    case OmniLauncherMode.scripts:
    case OmniLauncherMode.all:
      actions.add(
        OmniItemAction(
          id: 'primary',
          label: zh ? '执行操作' : 'Run Action',
          iconName: 'bolt',
          shortcutHint: '↵',
        ),
      );
      actions.add(
        OmniItemAction(
          id: 'copy',
          label: zh ? '复制名称' : 'Copy Name',
          iconName: 'doc.on.doc',
        ),
      );
  }
  return actions;
}

/// A display section inside the Spotlight results list (e.g. Top Hit, Apps,
/// Files, Settings).
class OmniSpotlightSection {
  const OmniSpotlightSection({
    required this.id,
    required this.title,
    required this.startIndex,
    required this.entries,
  });

  final String id;
  final String title;
  final int startIndex;
  final List<OmniLauncherEntry> entries;
}

String spotlightKindLabel(OmniLauncherMode mode, {required bool zh}) =>
    switch (mode) {
      OmniLauncherMode.apps => zh ? '应用程序' : 'Application',
      OmniLauncherMode.files => zh ? '文件' : 'File',
      OmniLauncherMode.clipboard => zh ? '剪贴板' : 'Clipboard',
      OmniLauncherMode.calc => zh ? '计算器' : 'Calculator',
      OmniLauncherMode.wallpaper => zh ? '壁纸' : 'Wallpaper',
      OmniLauncherMode.settings => zh ? '系统设置' : 'Settings',
      OmniLauncherMode.actions => zh ? '操作' : 'Action',
      OmniLauncherMode.scripts => zh ? '脚本' : 'Script',
      OmniLauncherMode.all => '',
    };

/// Visual selection intensity matching macOS 26 Spotlight's three-state focus
/// model:
/// - [none]: empty grid before arrow navigation (zero selection ring/box).
/// - [implicit]: typed query before arrow navigation (soft neutral gray pill or
///   subtle gray icon ring indicating Enter launches the top match).
/// - [active]: explicit keyboard/pointer selection inside the results pane
///   (vibrant system accent blue pill with white ink, or vivid blue icon ring).
enum SpotlightFocusVisual { none, implicit, active }

/// Groups [entries] into macOS Spotlight sections (Top Hit + categories) when
/// [flat] is `false`, or produces macOS 26's clean headerless unified list when
/// [flat] is `true`, keeping Calc hero rows pinned first.
({List<OmniLauncherEntry> ordered, List<OmniSpotlightSection> sections})
buildSpotlightSections(
  List<OmniLauncherEntry> entries, {
  required OmniLauncherMode activeMode,
  required bool hasQuery,
  required bool zh,
  bool flat = false,
}) {
  if (entries.isEmpty) {
    return (
      ordered: const <OmniLauncherEntry>[],
      sections: const <OmniSpotlightSection>[],
    );
  }
  if (flat) {
    final calcRows = <OmniLauncherEntry>[];
    final rest = <OmniLauncherEntry>[];
    for (final e in entries) {
      if (e.mode == OmniLauncherMode.calc) {
        calcRows.add(e);
      } else {
        rest.add(e);
      }
    }
    final combined = <OmniLauncherEntry>[...calcRows, ...rest];
    return (
      ordered: combined,
      sections: <OmniSpotlightSection>[
        OmniSpotlightSection(
          id: activeMode.name,
          title: '',
          startIndex: 0,
          entries: combined,
        ),
      ],
    );
  }
  if (activeMode == OmniLauncherMode.actions && !hasQuery) {
    return buildSpotlightActionSections(entries, zh: zh);
  }
  if (activeMode != OmniLauncherMode.all || !hasQuery || entries.length <= 2) {
    return (
      ordered: entries,
      sections: <OmniSpotlightSection>[
        OmniSpotlightSection(
          id: activeMode.name,
          title: '',
          startIndex: 0,
          entries: entries,
        ),
      ],
    );
  }

  final ordered = <OmniLauncherEntry>[];
  final sections = <OmniSpotlightSection>[];

  // Keep Calculator hero row above Top Hit without duplicating it.
  final calcRows = <OmniLauncherEntry>[];
  final rest = <OmniLauncherEntry>[];
  for (final e in entries) {
    if (e.mode == OmniLauncherMode.calc) {
      calcRows.add(e);
    } else {
      rest.add(e);
    }
  }

  if (calcRows.isNotEmpty) {
    sections.add(
      OmniSpotlightSection(
        id: 'calc',
        title: zh ? '计算器' : 'Calculator',
        startIndex: ordered.length,
        entries: calcRows,
      ),
    );
    ordered.addAll(calcRows);
  }

  if (rest.isNotEmpty) {
    final topHit = rest.first;
    sections.add(
      OmniSpotlightSection(
        id: 'top_hit',
        title: zh ? '最佳匹配' : 'Top Hit',
        startIndex: ordered.length,
        entries: <OmniLauncherEntry>[topHit],
      ),
    );
    ordered.add(topHit);

    const bucketOrder = <OmniLauncherMode>[
      OmniLauncherMode.apps,
      OmniLauncherMode.settings,
      OmniLauncherMode.files,
      OmniLauncherMode.actions,
      OmniLauncherMode.clipboard,
      OmniLauncherMode.wallpaper,
      OmniLauncherMode.scripts,
    ];
    final byMode = <OmniLauncherMode, List<OmniLauncherEntry>>{};
    for (var i = 1; i < rest.length; i++) {
      final item = rest[i];
      (byMode[item.mode] ??= <OmniLauncherEntry>[]).add(item);
    }
    for (final mode in bucketOrder) {
      final bucket = byMode[mode];
      if (bucket == null || bucket.isEmpty) continue;
      sections.add(
        OmniSpotlightSection(
          id: mode.name,
          title: spotlightKindLabel(mode, zh: zh),
          startIndex: ordered.length,
          entries: bucket,
        ),
      );
      ordered.addAll(bucket);
    }
  }

  return (ordered: ordered, sections: sections);
}

/// Computes the next index when jumping across [sections] via `Cmd/Ctrl+Up/Down`.
int jumpSpotlightSection(
  List<OmniSpotlightSection> sections,
  int currentIndex,
  int delta,
) {
  if (sections.isEmpty || delta == 0) return currentIndex;
  var currentSec = 0;
  for (var i = 0; i < sections.length; i++) {
    final s = sections[i];
    if (currentIndex >= s.startIndex &&
        currentIndex < s.startIndex + s.entries.length) {
      currentSec = i;
      break;
    }
  }
  final targetSec = (currentSec + (delta > 0 ? 1 : -1)).clamp(
    0,
    sections.length - 1,
  );
  return sections[targetSec].startIndex;
}

/// Returns the full filesystem path or identifier to display in Spotlight's
/// footer bar while the user holds `Cmd/Super` or `Alt`.
String spotlightPathForEntry(OmniLauncherEntry? entry) {
  if (entry == null) return '';
  if (entry.filePath != null && entry.filePath!.isNotEmpty) {
    return entry.filePath!;
  }
  if (entry.wallpaperPath != null && entry.wallpaperPath!.isNotEmpty) {
    return entry.wallpaperPath!;
  }
  if (entry.desktopId != null && entry.desktopId!.isNotEmpty) {
    return entry.desktopId!;
  }
  if (entry.appId != null && entry.appId!.isNotEmpty) {
    return entry.appId!;
  }
  return entry.subtitle;
}

/// Canonical macOS 26 Spotlight Applications category filter buckets.
const List<({String id, String en, String zh})> kSpotlightAppCategories =
    <({String id, String en, String zh})>[
      (id: 'all', en: 'All', zh: '全部'),
      (id: 'dev', en: 'Developer', zh: '开发者工具'),
      (id: 'tools', en: 'Utilities', zh: '工具'),
      (id: 'office', en: 'Productivity', zh: '效率办公'),
      (id: 'net', en: 'Internet', zh: '网络与社交'),
      (id: 'media', en: 'Media & Creative', zh: '影音与创意'),
      (id: 'system', en: 'System', zh: '系统'),
      (id: 'other', en: 'Other', zh: '其他'),
    ];

/// Maps FreeDesktop `.desktop` `Categories=` tokens (with appId/title fallback)
/// into one of [kSpotlightAppCategories].
String classifySpotlightAppCategory({
  required String rawCategories,
  required String appId,
  required String title,
}) {
  final tokens = rawCategories
      .split(';')
      .map((t) => t.trim().toLowerCase())
      .where((t) => t.isNotEmpty)
      .toSet();
  if (tokens.contains('development') ||
      tokens.contains('ide') ||
      tokens.contains('debugger') ||
      tokens.contains('building') ||
      tokens.contains('revisioncontrol')) {
    return 'dev';
  }
  if (tokens.contains('audiovideo') ||
      tokens.contains('audio') ||
      tokens.contains('video') ||
      tokens.contains('music') ||
      tokens.contains('graphics') ||
      tokens.contains('photography') ||
      tokens.contains('game')) {
    return 'media';
  }
  if (tokens.contains('network') ||
      tokens.contains('webbrowser') ||
      tokens.contains('chat') ||
      tokens.contains('instantmessaging') ||
      tokens.contains('email')) {
    return 'net';
  }
  if (tokens.contains('office') ||
      tokens.contains('wordprocessor') ||
      tokens.contains('spreadsheet') ||
      tokens.contains('calendar') ||
      tokens.contains('finance')) {
    return 'office';
  }
  if (tokens.contains('system') ||
      tokens.contains('settings') ||
      tokens.contains('hardware') ||
      tokens.contains('monitor')) {
    return 'system';
  }
  if (tokens.contains('utility') ||
      tokens.contains('accessories') ||
      tokens.contains('terminalemulator') ||
      tokens.contains('filemanager') ||
      tokens.contains('archiving')) {
    return 'tools';
  }

  final hint = '$appId $title'.toLowerCase();
  if (hint.contains('code') ||
      hint.contains('studio') ||
      hint.contains('antigravity') ||
      hint.contains('ghostty') ||
      hint.contains('alacritty') ||
      hint.contains('kitty') ||
      hint.contains('terminal') ||
      hint.contains('jdk') ||
      hint.contains('git')) {
    return 'dev';
  }
  if (hint.contains('firefox') ||
      hint.contains('chrome') ||
      hint.contains('browser') ||
      hint.contains('clash') ||
      hint.contains('telegram') ||
      hint.contains('discord') ||
      hint.contains('chatgpt') ||
      hint.contains('grok')) {
    return 'net';
  }
  if (hint.contains('music') ||
      hint.contains('blender') ||
      hint.contains('gimp') ||
      hint.contains('vlc') ||
      hint.contains('mpv') ||
      hint.contains('obs') ||
      hint.contains('spotify')) {
    return 'media';
  }
  if (hint.contains('note') ||
      hint.contains('obsidian') ||
      hint.contains('libreoffice') ||
      hint.contains('writer') ||
      hint.contains('calc')) {
    return 'office';
  }
  if (hint.contains('files') ||
      hint.contains('nautilus') ||
      hint.contains('fcitx') ||
      hint.contains('flameshot') ||
      hint.contains('calc')) {
    return 'tools';
  }
  return 'other';
}

/// Orders empty `Ctrl+1` Applications grid matching macOS 26 Tahoe:
/// - When [showSuggestedRow] is true and there are more than [columns] apps,
///   keeps the top [columns] frequent/recent apps in Row 1 and sorts all
///   remaining apps cleanly A-Z (case-insensitive) below the divider.
/// - Otherwise sorts all apps A-Z.
List<OmniLauncherEntry> orderSpotlightAppsForEmptyGrid(
  List<OmniLauncherEntry> entries, {
  required int columns,
  required bool showSuggestedRow,
}) {
  if (entries.length <= 1) return entries;
  int byTitle(OmniLauncherEntry a, OmniLauncherEntry b) =>
      a.title.toLowerCase().compareTo(b.title.toLowerCase());
  if (!showSuggestedRow || entries.length <= columns) {
    return List<OmniLauncherEntry>.of(entries)..sort(byTitle);
  }
  final suggested = entries.take(columns).toList(growable: false);
  final rest = entries.skip(columns).toList(growable: false)..sort(byTitle);
  return <OmniLauncherEntry>[...suggested, ...rest];
}

/// Formats a compact macOS-style file subtitle (`PNG 图片, Pictures` or
/// `文件夹, ~`) instead of dumping raw long filesystem paths.
String formatSpotlightFileSubtitle(
  OmniLauncherEntry entry, {
  required bool zh,
}) {
  final rawPath = (entry.filePath ?? entry.subtitle).trim();
  if (rawPath.isEmpty) return '';
  final isDir = entry.badge == 'Folder' || entry.iconName == 'folder';
  final normalized = rawPath.endsWith('/') && rawPath.length > 1
      ? rawPath.substring(0, rawPath.length - 1)
      : rawPath;
  final slash = normalized.lastIndexOf('/');
  var parent = slash > 0 ? normalized.substring(0, slash) : '/';
  final parentSlash = parent.lastIndexOf('/');
  if (parentSlash >= 0 && parentSlash < parent.length - 1) {
    parent = parent.substring(parentSlash + 1);
  }
  if (isDir) {
    return zh ? '文件夹, $parent' : 'Folder, $parent';
  }
  final dot = entry.title.lastIndexOf('.');
  final ext = dot > 0 && dot < entry.title.length - 1
      ? entry.title.substring(dot + 1).toUpperCase()
      : '';
  final kind = switch (ext) {
    'PNG' || 'JPG' || 'JPEG' || 'WEBP' || 'GIF' || 'SVG' =>
      zh ? '$ext 图像' : '$ext Image',
    'PDF' => zh ? 'PDF 文稿' : 'PDF Document',
    'MD' || 'TXT' => zh ? '文本文稿' : 'Text Document',
    'MP4' || 'MKV' || 'MOV' || 'WEBM' => zh ? '$ext 视频' : '$ext Video',
    'MP3' || 'FLAC' || 'OGG' || 'WAV' || 'M4A' =>
      zh ? '$ext 音频' : '$ext Audio',
    'DART' || 'TS' || 'JS' || 'PY' || 'RS' || 'SH' || 'JSON' || 'YAML' =>
      zh ? '$ext 源代码' : '$ext Source',
    '' => zh ? '文件' : 'File',
    _ => zh ? '$ext 文件' : '$ext File',
  };
  return parent.isEmpty ? kind : '$kind, $parent';
}

/// Trailing inline `tab` action label on the selected Spotlight row
/// (e.g. `操作 Folio` for apps, matching macOS 26 Spotlight).
String spotlightTabHintLabel(OmniLauncherEntry entry, {required bool zh}) =>
    switch (entry.mode) {
      OmniLauncherMode.apps =>
        zh ? '操作 ${entry.title}' : 'Actions for ${entry.title}',
      _ => zh ? '操作' : 'Actions',
    };

/// Human-readable category metadata for a Denial shell action ID so Spotlight
/// Actions never leaks raw dot-separated identifiers like `workspace.prev`.
({String id, String label, int order}) spotlightActionCategoryGroup(
  String actionId, {
  required bool zh,
}) {
  final dot = actionId.indexOf('.');
  final prefix = (dot > 0 ? actionId.substring(0, dot) : actionId)
      .toLowerCase();
  return switch (prefix) {
    'capture' => (id: 'capture', label: zh ? '截图与取色' : 'Capture', order: 1),
    'system' => (id: 'system', label: zh ? '系统' : 'System', order: 2),
    'panel' || 'omni_launcher' || 'launchpad' => (
      id: 'panel',
      label: zh ? '系统面板' : 'Panels',
      order: 3,
    ),
    'media' => (id: 'media', label: zh ? '媒体播放' : 'Media', order: 4),
    'audio' => (id: 'audio', label: zh ? '声音' : 'Sound', order: 5),
    'brightness' || 'display' => (
      id: 'display',
      label: zh ? '显示器' : 'Display',
      order: 6,
    ),
    'workspace' || 'window' => (
      id: 'workspace',
      label: zh ? '工作区与窗口' : 'Workspaces',
      order: 7,
    ),
    'dock' => (id: 'dock', label: zh ? '程序坞' : 'Dock', order: 8),
    'power' => (id: 'power', label: zh ? '电池与电源' : 'Power', order: 9),
    'keyboard' => (id: 'keyboard', label: zh ? '键盘与输入法' : 'Keyboard', order: 10),
    'shell' || 'preset' => (
      id: 'shell',
      label: zh ? '桌面与预设' : 'Desktop',
      order: 11,
    ),
    _ => (id: 'other', label: zh ? '快捷操作' : 'Quick Action', order: 12),
  };
}

/// Curated set of high-frequency quick actions surfaced in the top `建议 /
/// Suggested` group of Spotlight's empty Actions scope (`Ctrl+3`).
const List<String> kSpotlightSuggestedActionIds = <String>[
  'capture.region',
  'capture.full',
  'capture.color_picker',
  'system.toggle_dark_mode',
  'system.dnd',
  'system.lock',
];

/// Clean localized subtitle for one Spotlight Action row.
String formatSpotlightActionSubtitle(
  String actionId, {
  required bool zh,
}) => spotlightActionCategoryGroup(actionId, zh: zh).label;

/// Groups empty-query Spotlight Actions into a macOS 26 style `Suggested`
/// section followed by clean category sections (`Capture`, `System`, `Panels`,
/// `Media`, `Workspaces`, `Dock`, ...), with zero duplicate entries.
({List<OmniLauncherEntry> ordered, List<OmniSpotlightSection> sections})
buildSpotlightActionSections(
  List<OmniLauncherEntry> entries, {
  required bool zh,
}) {
  if (entries.isEmpty) {
    return (
      ordered: const <OmniLauncherEntry>[],
      sections: const <OmniSpotlightSection>[],
    );
  }
  final byActionId = <String, OmniLauncherEntry>{};
  for (final e in entries) {
    final key = (e.actionId ?? e.id).trim();
    byActionId.putIfAbsent(key, () => e);
  }
  final ordered = <OmniLauncherEntry>[];
  final sections = <OmniSpotlightSection>[];
  final usedKeys = <String>{};

  final suggested = <OmniLauncherEntry>[];
  for (final id in kSpotlightSuggestedActionIds) {
    final hit = byActionId[id];
    if (hit != null && usedKeys.add(id)) {
      suggested.add(hit);
    }
  }
  if (suggested.isNotEmpty) {
    sections.add(
      OmniSpotlightSection(
        id: 'suggested',
        title: zh ? '建议' : 'Suggested',
        startIndex: ordered.length,
        entries: suggested,
      ),
    );
    ordered.addAll(suggested);
  }

  final buckets =
      <String, ({String label, int order, List<OmniLauncherEntry> items})>{};
  for (final entry in entries) {
    final key = (entry.actionId ?? entry.id).trim();
    if (!usedKeys.add(key)) continue;
    final grp = spotlightActionCategoryGroup(key, zh: zh);
    final bucket = buckets.putIfAbsent(
      grp.id,
      () => (
        label: grp.label,
        order: grp.order,
        items: <OmniLauncherEntry>[],
      ),
    );
    bucket.items.add(entry);
  }
  final sortedGroups = buckets.entries.toList()
    ..sort((a, b) => a.value.order.compareTo(b.value.order));
  for (final grp in sortedGroups) {
    if (grp.value.items.isEmpty) continue;
    sections.add(
      OmniSpotlightSection(
        id: 'act_${grp.key}',
        title: grp.value.label,
        startIndex: ordered.length,
        entries: grp.value.items,
      ),
    );
    ordered.addAll(grp.value.items);
  }
  return (ordered: ordered, sections: sections);
}

/// Clamps Spotlight's rendered stage width safely to both the screen viewport
/// and the hosting surface's real layout constraint so grid views never clip
/// left/right edges at any DPI or shell scale.
double clampSpotlightStageWidth({
  required double targetWidth,
  required double viewportWidth,
  double? parentMaxWidth,
}) {
  var safe = viewportWidth > 0 ? viewportWidth - 32.0 : targetWidth;
  if (safe < 320.0) safe = 320.0;
  if (parentMaxWidth != null && parentMaxWidth.isFinite && parentMaxWidth > 0) {
    if (parentMaxWidth < safe) safe = parentMaxWidth;
  }
  return targetWidth < safe ? targetWidth : safe;
}

/// Computes a calm, content-fitted canvas height for Spotlight's Applications
/// and Files grids so sparse machines (e.g. 10 installed apps) never display a
/// giant empty gray slab while dense machines fill [maxListHeight] cleanly.
double computeSpotlightGridCanvasHeight({
  required int itemCount,
  required int columns,
  required double rowHeight,
  required double rowGap,
  required double verticalPadding,
  required double maxListHeight,
  bool showDivider = false,
  bool hasQuery = false,
}) {
  final cols = columns < 1 ? 1 : columns;
  final rows = itemCount <= 0 ? 1 : (itemCount + cols - 1) ~/ cols;
  final dividerH = (showDivider && rows > 1) ? 24.0 : 0.0;
  final gapCount = rows <= 1 ? 0 : rows - 1 - ((showDivider && rows > 1) ? 1 : 0);
  final natural =
      verticalPadding + rows * rowHeight + gapCount * rowGap + dividerH;
  final minCalm = hasQuery
      ? (verticalPadding + 2 * rowHeight + rowGap)
      : (verticalPadding + rowHeight);
  final desired = natural > minCalm ? natural : minCalm;
  return desired > maxListHeight ? maxListHeight : desired;
}

/// Ordered candidate filter IDs for Spotlight's Files scope chip strip.
const List<String> spotlightFileFilterOrder = <String>[
  'folder',
  'doc',
  'pdf',
  'image',
  'audio',
  'video',
  'code',
  'archive',
];

/// Localized macOS-style label for a Spotlight Files filter chip ID.
String spotlightFileFilterLabel(String filterId, {required bool zh}) =>
    switch (filterId) {
      'folder' => zh ? '文件夹' : 'Folders',
      'doc' => zh ? '文稿' : 'Documents',
      'pdf' => 'PDF',
      'image' => zh ? '图片' : 'Images',
      'audio' => zh ? '音频' : 'Audio',
      'video' => zh ? '视频' : 'Videos',
      'code' => zh ? '代码' : 'Code',
      'archive' => zh ? '压缩包' : 'Archives',
      _ => zh ? '全部' : 'All',
    };

/// Classifies a file entry into a Spotlight Files filter bucket.
String spotlightFileFilterBucketFor(OmniLauncherEntry entry) {
  if (entry.badge == 'Folder' || entry.iconName == 'folder') return 'folder';
  final p = (entry.filePath ?? entry.title).toLowerCase();
  final dot = p.lastIndexOf('.');
  final ext = dot > 0 ? p.substring(dot + 1) : '';
  return switch (ext) {
    'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' || 'svg' || 'bmp' || 'heic' =>
      'image',
    'pdf' => 'pdf',
    'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'aac' || 'opus' => 'audio',
    'mp4' || 'mkv' || 'mov' || 'webm' || 'avi' || 'm4v' => 'video',
    'zip' || 'tar' || 'gz' || 'xz' || '7z' || 'rar' || 'bz2' || 'zst' =>
      'archive',
    'dart' ||
    'rs' ||
    'py' ||
    'js' ||
    'ts' ||
    'tsx' ||
    'jsx' ||
    'json' ||
    'yaml' ||
    'yml' ||
    'toml' ||
    'sh' ||
    'c' ||
    'h' ||
    'cpp' ||
    'go' ||
    'html' ||
    'css' ||
    'swift' ||
    'kt' => 'code',
    'md' ||
    'txt' ||
    'doc' ||
    'docx' ||
    'rtf' ||
    'odt' ||
    'csv' ||
    'xlsx' ||
    'pptx' ||
    'pages' ||
    'numbers' ||
    'key' => 'doc',
    _ => 'doc',
  };
}

/// Returns whether [entry] matches Spotlight Files filter [filterId].
bool matchesSpotlightFileFilter(OmniLauncherEntry entry, String filterId) {
  if (filterId == 'all' || filterId.isEmpty) return true;
  return spotlightFileFilterBucketFor(entry) == filterId;
}

/// Computes the dynamic macOS 27 Spotlight Files filter chip list from the
/// current [entries], ordered by descending match frequency with stable tie
/// breaking by [spotlightFileFilterOrder].
List<String> availableSpotlightFileFilters(List<OmniLauncherEntry> entries) {
  if (entries.isEmpty) return const <String>[];
  final counts = <String, int>{};
  for (final e in entries) {
    final bucket = spotlightFileFilterBucketFor(e);
    counts[bucket] = (counts[bucket] ?? 0) + 1;
  }
  final ids = counts.keys.toList()
    ..sort((a, b) {
      final cmp = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      if (cmp != 0) return cmp;
      return spotlightFileFilterOrder
          .indexOf(a)
          .compareTo(spotlightFileFilterOrder.indexOf(b));
    });
  return ids;
}

