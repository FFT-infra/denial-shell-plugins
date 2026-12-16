/// Pure-Dart state and persistence model for the 1:1 classic macOS Sequoia
/// full-screen Launchpad:
/// - True per-page layout (`List<List<LaunchpadGridEntry>>`) so pages keep
///   independent spacing and dragging past the last page creates a real new
///   trailing page without collapsing subsequent pages.
/// - Smart default folders on first launch / reset (`其他`, `开发工具`,
///   `创意与影音`, `效率与办公`) matching macOS Launchpad out of the box.
/// - Live drag-reorder gap preview, cross-page move, batch multi-select move &
///   folder merge, folder drag-out handoff, hidden apps, last-page recall,
///   2D keyboard grid navigation, and Mandarin pinyin + folder search.
///
/// Kept free of Flutter imports so unit tests run directly under standalone
/// `dart`.
library;

import 'dart:convert';

import 'package:denial_design/kit_store.dart';

import 'omni_launcher_models.dart';
import 'omni_pinyin.dart';

const String _launchpadPagesKey = 'classicLaunchpadPages';
const String _launchpadLegacyLayoutKey = 'classicLaunchpadLayout';
const String _launchpadHiddenKey = 'classicLaunchpadHiddenApps';
const String _launchpadLastPageKey = 'classicLaunchpadLastPage';

/// Minimal app metadata passed into pure-Dart Launchpad seeding & search.
class LaunchpadAppMeta {
  const LaunchpadAppMeta({
    required this.id,
    required this.name,
    required this.appId,
  });

  final String id;
  final String name;
  final String appId;
}

/// A single top-level entry in a Launchpad page: either an app or a folder.
class LaunchpadGridEntry {
  const LaunchpadGridEntry.app(this.appId)
    : folderId = null,
      folderName = null,
      folderAppIds = const <String>[],
      pinnedQuickLaunchIds = const <String>[];

  const LaunchpadGridEntry.folder({
    required String id,
    required String name,
    required List<String> appIds,
    this.pinnedQuickLaunchIds = const <String>[],
  }) : appId = null,
       folderId = id,
       folderName = name,
       folderAppIds = appIds;

  final String? appId;
  final String? folderId;
  final String? folderName;
  final List<String> folderAppIds;
  final List<String> pinnedQuickLaunchIds;

  bool get isFolder => folderId != null;
  String get key => isFolder ? 'folder:$folderId' : 'app:$appId';

  /// Returns folder apps ordered with pinned quick-launch apps first.
  List<String> get orderedQuickLaunchIds {
    if (!isFolder || pinnedQuickLaunchIds.isEmpty) return folderAppIds;
    final pinnedSet = pinnedQuickLaunchIds.toSet();
    return <String>[
      for (final id in pinnedQuickLaunchIds)
        if (folderAppIds.contains(id)) id,
      for (final id in folderAppIds)
        if (!pinnedSet.contains(id)) id,
    ];
  }

  LaunchpadGridEntry copyWithFolder({
    String? name,
    List<String>? appIds,
    List<String>? pinnedQuickLaunchIds,
  }) {
    assert(isFolder);
    final nextApps = appIds ?? folderAppIds;
    final rawPinned = pinnedQuickLaunchIds ?? this.pinnedQuickLaunchIds;
    final cleanPinned = <String>[
      for (final id in rawPinned)
        if (nextApps.contains(id)) id,
    ];
    return LaunchpadGridEntry.folder(
      id: folderId!,
      name: name ?? folderName ?? 'Folder',
      appIds: nextApps,
      pinnedQuickLaunchIds: cleanPinned,
    );
  }

  Map<String, Object?> toJson() => isFolder
      ? <String, Object?>{
          'kind': 'folder',
          'id': folderId,
          'name': folderName,
          'apps': folderAppIds,
          if (pinnedQuickLaunchIds.isNotEmpty) 'pinned': pinnedQuickLaunchIds,
        }
      : <String, Object?>{'kind': 'app', 'id': appId};

  static LaunchpadGridEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind']?.toString();
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    if (kind == 'folder') {
      final rawApps = raw['apps'];
      final apps = <String>[
        if (rawApps is List)
          for (final a in rawApps)
            if (a != null && a.toString().trim().isNotEmpty)
              a.toString().trim(),
      ];
      if (apps.isEmpty) return null;
      final rawPinned = raw['pinned'];
      final pinned = <String>[
        if (rawPinned is List)
          for (final p in rawPinned)
            if (p != null && apps.contains(p.toString().trim()))
              p.toString().trim(),
      ];
      final name = raw['name']?.toString().trim();
      return LaunchpadGridEntry.folder(
        id: id,
        name: (name == null || name.isEmpty) ? 'Folder' : name,
        appIds: apps,
        pinnedQuickLaunchIds: pinned,
      );
    }
    return LaunchpadGridEntry.app(id);
  }
}

/// Result of locating an app inside the paged Launchpad layout (for "Show in
/// Layout" from search results).
class LaunchpadAppLocation {
  const LaunchpadAppLocation({
    required this.pageIndex,
    required this.localIndex,
    this.folderId,
  });

  final int pageIndex;
  final int localIndex;
  final String? folderId;
}

/// Direction for 2D keyboard grid cursor navigation across pages.
enum LaunchpadNavDir { left, right, up, down }

/// Cursor coordinate inside a paged Launchpad grid.
class LaunchpadGridCursor {
  const LaunchpadGridCursor(this.page, this.localIndex);

  final int page;
  final int localIndex;

  @override
  bool operator ==(Object other) =>
      other is LaunchpadGridCursor &&
      other.page == page &&
      other.localIndex == localIndex;

  @override
  int get hashCode => Object.hash(page, localIndex);
}

/// Computes the next `(page, localIndex)` cursor when navigating a true
/// per-page grid with arrow keys (matching native macOS Launchpad).
LaunchpadGridCursor? launchpadNextPageCursor({
  required LaunchpadGridCursor? current,
  required LaunchpadNavDir dir,
  required List<List<LaunchpadGridEntry>> pages,
  required int columns,
  required int rows,
  int fallbackPage = 0,
}) {
  if (pages.isEmpty || columns <= 0 || rows <= 0) return null;
  if (current == null) {
    final p = fallbackPage.clamp(0, pages.length - 1);
    if (pages[p].isEmpty) return null;
    return LaunchpadGridCursor(p, 0);
  }
  final page = current.page.clamp(0, pages.length - 1);
  final pageItems = pages[page];
  if (pageItems.isEmpty) return null;
  final local = current.localIndex.clamp(0, pageItems.length - 1);
  final row = local ~/ columns;
  final col = local % columns;

  switch (dir) {
    case LaunchpadNavDir.right:
      if (col < columns - 1 && local + 1 < pageItems.length) {
        return LaunchpadGridCursor(page, local + 1);
      }
      if (page + 1 < pages.length && pages[page + 1].isNotEmpty) {
        final nextItems = pages[page + 1];
        final target = (row * columns).clamp(0, nextItems.length - 1);
        return LaunchpadGridCursor(page + 1, target);
      }
      return LaunchpadGridCursor(page, local);
    case LaunchpadNavDir.left:
      if (col > 0) {
        return LaunchpadGridCursor(page, local - 1);
      }
      if (page > 0 && pages[page - 1].isNotEmpty) {
        final prevItems = pages[page - 1];
        final target = (row * columns + (columns - 1)).clamp(
          0,
          prevItems.length - 1,
        );
        return LaunchpadGridCursor(page - 1, target);
      }
      return LaunchpadGridCursor(page, local);
    case LaunchpadNavDir.down:
      if (row < rows - 1 && local + columns < pageItems.length) {
        return LaunchpadGridCursor(page, local + columns);
      }
      return LaunchpadGridCursor(page, local);
    case LaunchpadNavDir.up:
      if (row > 0) {
        return LaunchpadGridCursor(page, local - columns);
      }
      return LaunchpadGridCursor(page, local);
  }
}

/// Computes the next index inside a flat grid (used inside open folders and
/// search grids).
int? launchpadNextFlatIndex({
  required int? currentIndex,
  required LaunchpadNavDir dir,
  required int totalItems,
  required int columns,
  required int rows,
  int currentPage = 0,
}) {
  if (totalItems <= 0 || columns <= 0 || rows <= 0) return null;
  final perPage = columns * rows;
  if (currentIndex == null) {
    return (currentPage * perPage).clamp(0, totalItems - 1);
  }
  final cur = currentIndex.clamp(0, totalItems - 1);
  final page = cur ~/ perPage;
  final local = cur % perPage;
  final row = local ~/ columns;
  final col = local % columns;
  final pageCount = (totalItems + perPage - 1) ~/ perPage;

  switch (dir) {
    case LaunchpadNavDir.right:
      if (col < columns - 1 && cur + 1 < totalItems) return cur + 1;
      if (page + 1 < pageCount) {
        final target = (page + 1) * perPage + row * columns;
        return target < totalItems ? target : totalItems - 1;
      }
      return cur;
    case LaunchpadNavDir.left:
      if (col > 0) return cur - 1;
      if (page > 0) {
        final target = (page - 1) * perPage + row * columns + (columns - 1);
        return target < totalItems ? target : totalItems - 1;
      }
      return cur;
    case LaunchpadNavDir.down:
      return (row < rows - 1 && cur + columns < totalItems)
          ? cur + columns
          : cur;
    case LaunchpadNavDir.up:
      return row > 0 ? cur - columns : cur;
  }
}

/// Computes a non-mutating live-gap preview for a single page while dragging an
/// item (either from the same page or from another page!).
///
/// When [perPage] is supplied and inserting an external item would push the
/// page beyond [perPage], the trailing overflow item cascades cleanly onto the
/// next page instead of drawing below the bottom grid row.
List<LaunchpadGridEntry> launchpadPreviewPageEntries(
  List<LaunchpadGridEntry> pageEntries, {
  required LaunchpadGridEntry draggedEntry,
  required int hoverLocalIndex,
  Set<String> hiddenBatchKeys = const <String>{},
  int? perPage,
}) {
  final filtered = <LaunchpadGridEntry>[
    for (final e in pageEntries)
      if (e.key != draggedEntry.key && !hiddenBatchKeys.contains(e.key)) e,
  ];
  final maxInsert = perPage != null && perPage > 0
      ? (filtered.length < perPage ? filtered.length : perPage - 1)
      : filtered.length;
  final insertAt = hoverLocalIndex.clamp(0, maxInsert);
  filtered.insert(insertAt, draggedEntry);
  if (perPage != null && perPage > 0 && filtered.length > perPage) {
    return filtered.sublist(0, perPage);
  }
  return filtered;
}

/// Classifies an installed application into a macOS Launchpad default folder
/// bucket (or `null` when it should remain a top-level standalone icon).
/// Prefers freedesktop XDG `.desktop` [xdgCategories] when available and falls
/// back to generic open-source desktop naming hints.
String? classifyLaunchpadDefaultFolder(
  LaunchpadAppMeta app, {
  Iterable<String> xdgCategories = const <String>[],
}) {
  final hint = '${app.name} ${app.appId} ${app.id}'.toLowerCase();

  // Keep daily flagship browsers, file managers, and chat apps directly on Page 1.
  if (hint.contains('firefox') ||
      hint.contains('chrome') ||
      hint.contains('chromium') ||
      hint.contains('brave') ||
      hint.contains('zen') ||
      hint.contains('files') ||
      hint.contains('nautilus') ||
      hint.contains('dolphin') ||
      hint.contains('thunar') ||
      hint.contains('localsend') ||
      hint.contains('telegram') ||
      hint.contains('discord') ||
      hint.contains('signal') ||
      hint.contains('slack')) {
    return null;
  }

  // Standard XDG Desktop Entry categories take precedence when provided.
  final cats = <String>{
    for (final raw in xdgCategories) raw.trim().toLowerCase(),
  };
  if (cats.contains('development') ||
      cats.contains('ide') ||
      cats.contains('terminalemulator')) {
    return 'dev';
  }
  if (cats.contains('audiovideo') ||
      cats.contains('audio') ||
      cats.contains('video') ||
      cats.contains('graphics') ||
      cats.contains('photography') ||
      cats.contains('game')) {
    return 'media';
  }
  if (cats.contains('office') ||
      cats.contains('calendar') ||
      cats.contains('calculator')) {
    return 'productivity';
  }
  if (cats.contains('settings') ||
      cats.contains('system') ||
      cats.contains('hardwareSettings'.toLowerCase()) ||
      cats.contains('desktopsettings') ||
      cats.contains('packagemanager') ||
      cats.contains('monitor')) {
    return 'other';
  }

  // System tools & utilities -> classic macOS "其他" ("Other") folder.
  if (hint.contains('fcitx') ||
      hint.contains('ibus') ||
      hint.contains('系统设置') ||
      hint.contains('桌面设置') ||
      hint.contains('欢迎使用') ||
      hint.contains('welcome') ||
      hint.contains('bluetooth') ||
      hint.contains('blueman') ||
      hint.contains('蓝牙') ||
      hint.contains('键盘布局') ||
      (hint.contains('keyboard') && hint.contains('test')) ||
      hint.contains('文档扫描') ||
      hint.contains('simple-scan') ||
      hint.contains('scanner') ||
      hint.contains('systemsettings') ||
      hint.contains('theme') ||
      hint.contains('主题设置') ||
      hint.contains('settings') ||
      hint.contains('preferences') ||
      hint.contains('monitor') ||
      hint.contains('kvantum') ||
      hint.contains('btop') ||
      hint.contains('htop') ||
      hint.contains('spectacle') ||
      hint.contains('截图') ||
      hint.contains('音量') ||
      hint.contains('网络')) {
    return 'other';
  }

  // Developer tools -> "开发工具" ("Developer") folder.
  if (hint.contains('alacritty') ||
      hint.contains('ghostty') ||
      hint.contains('kitty') ||
      hint.contains('wezterm') ||
      hint.contains('konsole') ||
      hint.contains('xterm') ||
      hint.contains('terminal') ||
      hint.contains('zed') ||
      hint.contains('intellij') ||
      hint.contains('idea') ||
      hint.contains('vscode') ||
      hint.contains('visual studio') ||
      hint.contains('openjdk') ||
      hint.contains('qt6') ||
      hint.contains('qt5') ||
      hint.contains('designer') ||
      hint.contains('cmake') ||
      hint.contains('git')) {
    return 'dev';
  }

  // Creative & media -> "创意与影音" ("Creative & Media") folder.
  if (hint.contains('blender') ||
      hint.contains('gimp') ||
      hint.contains('图像处理') ||
      hint.contains('inkscape') ||
      hint.contains('krita') ||
      hint.contains('obs') ||
      hint.contains('mpv') ||
      hint.contains('音频播放器') ||
      hint.contains('音乐播放器') ||
      hint.contains('audio player') ||
      hint.contains('audacious') ||
      hint.contains('rhythmbox') ||
      hint.contains('amberol') ||
      hint.contains('lollypop') ||
      hint.contains('vlc') ||
      hint.contains('媒体播放器') ||
      hint.contains('music') ||
      hint.contains('spotify') ||
      hint.contains('steam')) {
    return 'media';
  }

  // Productivity & Office -> "效率与工具" ("Productivity") folder.
  if (hint.contains('wps') ||
      hint.contains('日历') ||
      hint.contains('calendar') ||
      hint.contains('待办') ||
      hint.contains('todo') ||
      hint.contains('天气') ||
      hint.contains('weather') ||
      hint.contains('计算器') ||
      hint.contains('calculator') ||
      hint.contains('libreoffice') ||
      hint.contains('obsidian') ||
      hint.contains('notion')) {
    return 'productivity';
  }

  return null;
}

String _defaultFolderTitle(String bucket, {required bool zh}) => switch (bucket) {
  'other' => zh ? '其他' : 'Other',
  'dev' => zh ? '开发工具' : 'Developer',
  'media' => zh ? '创意与影音' : 'Creative & Media',
  'productivity' => zh ? '效率与工具' : 'Productivity',
  _ => zh ? '文件夹' : 'Folder',
};

/// Search result item returned by [launchpadSearchApps]: supports Mandarin
/// pinyin (full + initials), English fuzzy/acronym scoring, folder name hits,
/// and hidden apps.
class LaunchpadSearchHit {
  const LaunchpadSearchHit({
    required this.app,
    required this.score,
    this.isHidden = false,
    this.folderName,
  });

  final LaunchpadAppMeta app;
  final int score;
  final bool isHidden;
  final String? folderName;
}

/// Searches installed apps (optionally including hidden apps and apps inside
/// matching folders) using Mandarin pinyin, initials, prefix, substring, and
/// optional subsequence fuzzy scoring.
List<LaunchpadSearchHit> launchpadSearchApps({
  required List<LaunchpadAppMeta> apps,
  required String query,
  required Set<String> hiddenAppIds,
  Map<String, String> folderNameByAppId = const <String, String>{},
  bool includeHidden = true,
  bool fuzzyEnabled = true,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const <LaunchpadSearchHit>[];

  final hits = <LaunchpadSearchHit>[];
  for (final app in apps) {
    final hidden = hiddenAppIds.contains(app.id);
    if (hidden && !includeHidden) continue;
    final folderName = folderNameByAppId[app.id];
    int score;
    if (fuzzyEnabled) {
      score = OmniFrecencyStore.fuzzyTextScore(
        q,
        app.name,
        secondary: app.appId,
      );
    } else {
      final nameLower = app.name.toLowerCase();
      final idLower = app.appId.toLowerCase();
      final namePinyin = omniHasChinese(nameLower) ? omniPinyinOf(nameLower) : '';
      if (nameLower == q) {
        score = 1000;
      } else if (nameLower.startsWith(q)) {
        score = 700;
      } else if (nameLower.contains(q) || idLower.contains(q)) {
        score = 450;
      } else if (namePinyin.isNotEmpty && namePinyin.contains(q)) {
        score = 350;
      } else {
        score = 0;
      }
    }
    if (score == 0 && folderName != null && folderName.isNotEmpty) {
      final fLower = folderName.toLowerCase();
      final fPinyin = omniHasChinese(fLower) ? omniPinyinOf(fLower) : '';
      if (fLower.contains(q) || (fPinyin.isNotEmpty && fPinyin.contains(q))) {
        score = 260;
      }
    }
    if (score > 0) {
      hits.add(
        LaunchpadSearchHit(
          app: app,
          score: score,
          isHidden: hidden,
          folderName: folderName,
        ),
      );
    }
  }
  hits.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return a.app.name.toLowerCase().compareTo(b.app.name.toLowerCase());
  });
  return hits;
}

/// Persistent true per-page Launchpad layout, smart default folders, hidden
/// apps, and last-visited page store backed by [kitStore].
class LaunchpadLayoutStore {
  LaunchpadLayoutStore({this.persist = true});

  final bool persist;
  final List<void Function()> _listeners = <void Function()>[];
  List<List<LaunchpadGridEntry>> _pages = <List<LaunchpadGridEntry>>[];
  final Set<String> _hiddenAppIds = <String>{};
  int _lastPage = 0;
  bool _loaded = false;
  bool _preferFlatReset = false;
  int _folderSeq = 1;
  int _revision = 0;

  int get revision => _revision;

  List<List<LaunchpadGridEntry>> get pages => <List<LaunchpadGridEntry>>[
    for (final p in _pages) List<LaunchpadGridEntry>.unmodifiable(p),
  ];

  /// Flat view of all top-level entries across pages (for legacy callers/tests).
  List<LaunchpadGridEntry> get entries => <LaunchpadGridEntry>[
    for (final p in _pages) ...p,
  ];

  Set<String> get hiddenAppIds => Set<String>.unmodifiable(_hiddenAppIds);
  int get lastPage => _lastPage;

  bool isHidden(String appId) => _hiddenAppIds.contains(appId);

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    _revision++;
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  void ensureLoaded() {
    if (_loaded) return;
    reloadFromStore();
  }

  void reloadFromStore() {
    _loaded = true;
    if (!persist) return;
    final data = kitStore.read();

    final parsedPages = <List<LaunchpadGridEntry>>[];
    final rawPages = data[_launchpadPagesKey];
    if (rawPages is List) {
      for (final rawPage in rawPages) {
        if (rawPage is! List) continue;
        final page = <LaunchpadGridEntry>[];
        for (final item in rawPage) {
          final entry = LaunchpadGridEntry.fromJson(item);
          if (entry != null) page.add(entry);
        }
        if (page.isNotEmpty) parsedPages.add(page);
      }
    } else {
      // Migrate legacy flat layout if present.
      final rawLegacy = data[_launchpadLegacyLayoutKey];
      if (rawLegacy is List && rawLegacy.isNotEmpty) {
        final flat = <LaunchpadGridEntry>[];
        for (final item in rawLegacy) {
          final entry = LaunchpadGridEntry.fromJson(item);
          if (entry != null) flat.add(entry);
        }
        parsedPages.addAll(paginate(flat, perPage: 35));
      }
    }
    _pages = parsedPages;

    _hiddenAppIds.clear();
    final rawHidden = data[_launchpadHiddenKey];
    if (rawHidden is List) {
      for (final item in rawHidden) {
        final id = item?.toString().trim() ?? '';
        if (id.isNotEmpty) _hiddenAppIds.add(id);
      }
    }

    final rawLastPage = data[_launchpadLastPageKey];
    if (rawLastPage is num) {
      _lastPage = rawLastPage.round().clamp(0, 99);
    }
    _notify();
  }

  void _save() {
    _pruneEmptyPages();
    if (persist) {
      kitStore.put(
        _launchpadPagesKey,
        <List<Map<String, Object?>>>[
          for (final p in _pages)
            <Map<String, Object?>>[for (final e in p) e.toJson()],
        ],
      );
      kitStore.put(_launchpadHiddenKey, _hiddenAppIds.toList()..sort());
    }
    _notify();
  }

  void setLastPage(int page) {
    ensureLoaded();
    final clamped = page.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
    if (_lastPage == clamped) return;
    _lastPage = clamped;
    if (persist) {
      kitStore.put(_launchpadLastPageKey, _lastPage);
    }
  }

  void _pruneEmptyPages() {
    _pages = <List<LaunchpadGridEntry>>[
      for (final p in _pages)
        if (p.isNotEmpty) p,
    ];
  }

  /// Ensures no page exceeds [perPage] items by spilling overflow items to the
  /// start of the next page (without pulling items backward across pages!).
  void _reflowOverflow(int perPage) {
    if (perPage <= 0) return;
    var i = 0;
    while (i < _pages.length) {
      while (_pages[i].length > perPage) {
        final overflow = _pages[i].removeLast();
        if (i + 1 >= _pages.length) {
          _pages.add(<LaunchpadGridEntry>[]);
        }
        _pages[i + 1].insert(0, overflow);
      }
      i++;
    }
    _pruneEmptyPages();
  }

  /// Reconciles per-page layout against [installedApps] (already A-Z sorted):
  /// - When no layout has been seeded yet, automatically creates macOS-style
  ///   smart default folders (`其他`, `开发工具`, `创意与影音`, `效率与工具`)
  ///   unless flat reset was explicitly chosen!
  /// - Preserves independent per-page slots & folders (never pulls Page 2 back
  ///   onto Page 1 when a Page 1 app is removed/hidden).
  /// - Appends newly installed visible apps onto the last page with room.
  bool _pendingPersist = false;

  /// Flushes any deferred page layout write scheduled during a build pass.
  void flushPendingPersist() {
    if (!_pendingPersist || !persist) return;
    _pendingPersist = false;
    kitStore.put(
      _launchpadPagesKey,
      <List<Map<String, Object?>>>[
        for (final p in _pages)
          <Map<String, Object?>>[for (final e in p) e.toJson()],
      ],
    );
  }

  List<List<LaunchpadGridEntry>> reconcilePages(
    List<LaunchpadAppMeta> installedApps, {
    int perPage = 35,
    bool zh = true,
    bool deferPersist = false,
    Iterable<String> Function(LaunchpadAppMeta app)? categoriesForApp,
  }) {
    ensureLoaded();
    final visibleApps = <LaunchpadAppMeta>[
      for (final a in installedApps)
        if (!_hiddenAppIds.contains(a.id)) a,
    ];
    final visibleSet = <String>{for (final a in visibleApps) a.id};

    // First launch (or after default-folder reset): seed curated macOS folders!
    if (_pages.isEmpty && visibleApps.isNotEmpty) {
      final seeded = _preferFlatReset
          ? <LaunchpadGridEntry>[
              for (final a in visibleApps) LaunchpadGridEntry.app(a.id),
            ]
          : _buildSmartDefaultEntries(
              visibleApps,
              zh: zh,
              perPage: perPage,
              categoriesForApp: categoriesForApp,
            );
      _preferFlatReset = false;
      _pages = paginate(seeded, perPage: perPage);
      if (persist) {
        if (deferPersist) {
          _pendingPersist = true;
        } else {
          kitStore.put(
            _launchpadPagesKey,
            <List<Map<String, Object?>>>[
              for (final p in _pages)
                <Map<String, Object?>>[for (final e in p) e.toJson()],
            ],
          );
        }
      }
      return pages;
    }

    final seen = <String>{};
    final nextPages = <List<LaunchpadGridEntry>>[];

    for (final page in _pages) {
      final nextPage = <LaunchpadGridEntry>[];
      for (final entry in page) {
        if (entry.isFolder) {
          final live = <String>[
            for (final a in entry.folderAppIds)
              if (visibleSet.contains(a) && seen.add(a)) a,
          ];
          if (live.length >= 2) {
            nextPage.add(entry.copyWithFolder(appIds: live));
          } else if (live.length == 1) {
            nextPage.add(LaunchpadGridEntry.app(live.first));
          }
        } else {
          final id = entry.appId!;
          if (visibleSet.contains(id) && seen.add(id)) {
            nextPage.add(entry);
          }
        }
      }
      if (nextPage.isNotEmpty) nextPages.add(nextPage);
    }

    // Append newly discovered apps onto the last page (or a new page if full).
    for (final app in visibleApps) {
      if (!seen.add(app.id)) continue;
      if (nextPages.isEmpty || nextPages.last.length >= perPage) {
        nextPages.add(<LaunchpadGridEntry>[]);
      }
      nextPages.last.add(LaunchpadGridEntry.app(app.id));
    }

    _pages = nextPages;
    _reflowOverflow(perPage);
    return pages;
  }

  List<LaunchpadGridEntry> _buildSmartDefaultEntries(
    List<LaunchpadAppMeta> apps, {
    required bool zh,
    required int perPage,
    Iterable<String> Function(LaunchpadAppMeta app)? categoriesForApp,
  }) {
    final standalone = <LaunchpadAppMeta>[];
    final buckets = <String, List<LaunchpadAppMeta>>{};
    for (final app in apps) {
      final bucket = classifyLaunchpadDefaultFolder(
        app,
        xdgCategories: categoriesForApp?.call(app) ?? const <String>[],
      );
      if (bucket == null) {
        standalone.add(app);
      } else {
        buckets.putIfAbsent(bucket, () => <LaunchpadAppMeta>[]).add(app);
      }
    }

    // Any bucket with only 1 app stays standalone instead of a single-app folder.
    final folders = <LaunchpadGridEntry>[];
    const bucketOrder = <String>['dev', 'media', 'productivity', 'other'];
    for (final bucket in bucketOrder) {
      final list = buckets[bucket];
      if (list == null || list.isEmpty) continue;
      if (list.length < 2) {
        standalone.addAll(list);
        continue;
      }
      list.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      folders.add(
        LaunchpadGridEntry.folder(
          id: 'lp_default_$bucket',
          name: _defaultFolderTitle(bucket, zh: zh),
          appIds: <String>[for (final a in list) a.id],
        ),
      );
    }

    standalone.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    // Keep default folders prominently visible on Page 0 alongside the core
    // daily apps (matching native macOS Launchpad).
    final page0StandaloneCap = (perPage - folders.length).clamp(
      0,
      standalone.length,
    );
    return <LaunchpadGridEntry>[
      for (final a in standalone.take(page0StandaloneCap))
        LaunchpadGridEntry.app(a.id),
      ...folders,
      for (final a in standalone.skip(page0StandaloneCap))
        LaunchpadGridEntry.app(a.id),
    ];
  }

  /// Locates [appId] across all pages and inside folders (for "Show in Layout").
  LaunchpadAppLocation? locateApp(String appId) {
    ensureLoaded();
    for (var p = 0; p < _pages.length; p++) {
      final page = _pages[p];
      for (var i = 0; i < page.length; i++) {
        final e = page[i];
        if (!e.isFolder && e.appId == appId) {
          return LaunchpadAppLocation(pageIndex: p, localIndex: i);
        }
        if (e.isFolder && e.folderAppIds.contains(appId)) {
          return LaunchpadAppLocation(
            pageIndex: p,
            localIndex: i,
            folderId: e.folderId,
          );
        }
      }
    }
    return null;
  }

  /// Builds a lookup map `appId -> folderName` for folder-aware search.
  Map<String, String> folderNameByAppId() {
    ensureLoaded();
    final map = <String, String>{};
    for (final p in _pages) {
      for (final e in p) {
        if (!e.isFolder) continue;
        final name = e.folderName ?? '';
        for (final id in e.folderAppIds) {
          map[id] = name;
        }
      }
    }
    return map;
  }

  void hideApp(String appId) {
    ensureLoaded();
    if (!_hiddenAppIds.add(appId)) return;
    _save();
  }

  void unhideApp(String appId) {
    ensureLoaded();
    if (!_hiddenAppIds.remove(appId)) return;
    _save();
  }

  void unhideAll() {
    ensureLoaded();
    if (_hiddenAppIds.isEmpty) return;
    _hiddenAppIds.clear();
    _save();
  }

  /// Moves a single item from `(fromPage, fromLocal)` to `(toPage, toLocal)`.
  /// Supports moving onto a brand-new trailing page (`toPage == _pages.length`)!
  ({int page, int local})? moveItemToSlot({
    required int fromPage,
    required int fromLocal,
    required int toPage,
    required int toLocal,
    int perPage = 35,
  }) {
    ensureLoaded();
    if (fromPage < 0 ||
        fromPage >= _pages.length ||
        fromLocal < 0 ||
        fromLocal >= _pages[fromPage].length) {
      return null;
    }
    final moved = _pages[fromPage].removeAt(fromLocal);

    // Allow dropping onto a brand-new trailing page.
    final clampedPage = toPage.clamp(0, _pages.length);
    if (clampedPage == _pages.length) {
      _pages.add(<LaunchpadGridEntry>[]);
    }
    final targetList = _pages[clampedPage];
    final insertAt = toLocal.clamp(0, targetList.length);
    targetList.insert(insertAt, moved);

    _reflowOverflow(perPage);
    _save();
    return _findEntryPosition(moved.key);
  }

  /// Moves a batch of selected app entries together to `(toPage, toLocal)`.
  ({int page, int local})? moveBatchToSlot({
    required List<String> itemKeys,
    required int toPage,
    required int toLocal,
    int perPage = 35,
  }) {
    ensureLoaded();
    final keySet = itemKeys.toSet();
    final extracted = <LaunchpadGridEntry>[];
    for (final p in _pages) {
      p.removeWhere((e) {
        if (keySet.contains(e.key)) {
          extracted.add(e);
          return true;
        }
        return false;
      });
    }
    if (extracted.isEmpty) return null;

    final clampedPage = toPage.clamp(0, _pages.length);
    if (clampedPage == _pages.length) {
      _pages.add(<LaunchpadGridEntry>[]);
    }
    final targetList = _pages[clampedPage];
    var insertAt = toLocal.clamp(0, targetList.length);
    for (final e in extracted) {
      targetList.insert(insertAt++, e);
    }
    _reflowOverflow(perPage);
    _save();
    return _findEntryPosition(extracted.first.key);
  }

  /// Finds the current `(page, local)` of a folder by [folderId], or `null`.
  ({int page, int local})? locateFolder(String folderId) =>
      _findEntryPosition('folder:$folderId');

  /// Merges one or more apps (single drag or batch drag) onto the target slot
  /// at `(targetPage, targetLocal)`.
  String? mergeAppsIntoSlot({
    required List<String> draggedAppIds,
    required int targetPage,
    required int targetLocal,
    String defaultName = 'New Folder',
  }) {
    ensureLoaded();
    if (draggedAppIds.isEmpty ||
        targetPage < 0 ||
        targetPage >= _pages.length ||
        targetLocal < 0 ||
        targetLocal >= _pages[targetPage].length) {
      return null;
    }
    final target = _pages[targetPage][targetLocal];
    final toAdd = <String>[
      for (final id in draggedAppIds)
        if (target.isFolder
            ? !target.folderAppIds.contains(id)
            : target.appId != id)
          id,
    ];
    if (toAdd.isEmpty) return null;

    final addSet = toAdd.toSet();
    final targetKey = target.key;

    // Remove all dragged apps from their current top-level slots.
    for (final p in _pages) {
      p.removeWhere((e) => !e.isFolder && addSet.contains(e.appId));
    }

    // Re-locate target after removals.
    final pos = _findEntryPosition(targetKey);
    if (pos == null) return null;
    final liveTarget = _pages[pos.page][pos.local];

    if (liveTarget.isFolder) {
      _pages[pos.page][pos.local] = liveTarget.copyWithFolder(
        appIds: <String>[...liveTarget.folderAppIds, ...toAdd],
      );
      _pruneEmptyPages();
      _save();
      return liveTarget.folderId;
    }

    final newId =
        'lp_folder_${DateTime.now().millisecondsSinceEpoch}_${_folderSeq++}';
    _pages[pos.page][pos.local] = LaunchpadGridEntry.folder(
      id: newId,
      name: defaultName,
      appIds: <String>[liveTarget.appId!, ...toAdd],
    );
    _pruneEmptyPages();
    _save();
    return newId;
  }

  /// Atomically extracts [appId] from [folderId] and merges it onto the target
  /// entry currently at `(targetPage, targetLocal)` without shifting indices.
  ({String folderId, ({int page, int local}) dest})?
  mergeExtractedAppFromFolder({
    required String folderId,
    required String appId,
    required int targetPage,
    required int targetLocal,
    String defaultName = 'New Folder',
  }) {
    ensureLoaded();
    if (targetPage < 0 ||
        targetPage >= _pages.length ||
        targetLocal < 0 ||
        targetLocal >= _pages[targetPage].length) {
      return null;
    }
    final target = _pages[targetPage][targetLocal];
    if (target.isFolder && target.folderId == folderId) return null;
    if (target.isFolder
        ? target.folderAppIds.contains(appId)
        : target.appId == appId) {
      return null;
    }
    final srcPos = _findEntryPosition('folder:$folderId');
    if (srcPos == null) return null;
    final srcFolder = _pages[srcPos.page][srcPos.local];
    if (!srcFolder.folderAppIds.contains(appId)) return null;

    final targetKey = target.key;
    final remaining = <String>[
      for (final id in srcFolder.folderAppIds)
        if (id != appId) id,
    ];
    if (remaining.length >= 2) {
      _pages[srcPos.page][srcPos.local] = srcFolder.copyWithFolder(
        appIds: remaining,
      );
    } else if (remaining.length == 1) {
      _pages[srcPos.page][srcPos.local] = LaunchpadGridEntry.app(
        remaining.first,
      );
    } else {
      _pages[srcPos.page].removeAt(srcPos.local);
    }

    final livePos = _findEntryPosition(targetKey);
    if (livePos == null) {
      _save();
      return null;
    }
    final liveTarget = _pages[livePos.page][livePos.local];
    final String resultFolderId;
    if (liveTarget.isFolder) {
      resultFolderId = liveTarget.folderId!;
      _pages[livePos.page][livePos.local] = liveTarget.copyWithFolder(
        appIds: <String>[...liveTarget.folderAppIds, appId],
      );
    } else {
      resultFolderId =
          'lp_folder_${DateTime.now().millisecondsSinceEpoch}_${_folderSeq++}';
      _pages[livePos.page][livePos.local] = LaunchpadGridEntry.folder(
        id: resultFolderId,
        name: defaultName,
        appIds: <String>[liveTarget.appId!, appId],
      );
    }
    _pruneEmptyPages();
    _save();
    final finalPos = _findEntryPosition('folder:$resultFolderId') ?? livePos;
    return (folderId: resultFolderId, dest: finalPos);
  }

  void renameFolder(String folderId, String newName) {
    ensureLoaded();
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return;
    _pages[pos.page][pos.local] = _pages[pos.page][pos.local].copyWithFolder(
      name: trimmed,
    );
    _save();
  }

  void dissolveFolder(String folderId, {int perPage = 35}) {
    ensureLoaded();
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return;
    final folder = _pages[pos.page].removeAt(pos.local);
    for (var i = 0; i < folder.folderAppIds.length; i++) {
      _pages[pos.page].insert(
        pos.local + i,
        LaunchpadGridEntry.app(folder.folderAppIds[i]),
      );
    }
    _reflowOverflow(perPage);
    _save();
  }

  /// Extracts [appId] from [folderId] onto `(targetPage, targetLocal)`
  /// (defaults to immediately after the folder on the same page). Auto-dissolves
  /// the folder if <= 1 app remains.
  ({int page, int local})? extractAppFromFolderToSlot(
    String folderId,
    String appId, {
    int? targetPage,
    int? targetLocal,
    int perPage = 35,
  }) {
    ensureLoaded();
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return null;
    final folder = _pages[pos.page][pos.local];
    if (!folder.folderAppIds.contains(appId)) return null;

    final remaining = <String>[
      for (final a in folder.folderAppIds)
        if (a != appId) a,
    ];
    if (remaining.length >= 2) {
      _pages[pos.page][pos.local] = folder.copyWithFolder(appIds: remaining);
    } else if (remaining.length == 1) {
      _pages[pos.page][pos.local] = LaunchpadGridEntry.app(remaining.first);
    } else {
      _pages[pos.page].removeAt(pos.local);
    }

    final destPage = (targetPage ?? pos.page).clamp(0, _pages.length);
    if (destPage == _pages.length) {
      _pages.add(<LaunchpadGridEntry>[]);
    }
    final pageList = _pages[destPage];
    final destLocal = (targetLocal ?? (pos.local + 1)).clamp(0, pageList.length);
    pageList.insert(destLocal, LaunchpadGridEntry.app(appId));

    _reflowOverflow(perPage);
    _save();
    return _findEntryPosition('app:$appId');
  }

  void removeAppFromFolder(String folderId, String appId, {int perPage = 35}) {
    extractAppFromFolderToSlot(folderId, appId, perPage: perPage);
  }

  void reorderInsideFolder(String folderId, int from, int to) {
    ensureLoaded();
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return;
    final apps = List<String>.of(_pages[pos.page][pos.local].folderAppIds);
    if (from < 0 || from >= apps.length || to < 0 || to >= apps.length) return;
    if (from == to) return;
    final moved = apps.removeAt(from);
    apps.insert(to, moved);
    _pages[pos.page][pos.local] = _pages[pos.page][pos.local].copyWithFolder(
      appIds: apps,
    );
    _save();
  }

  /// Toggles whether [appId] is pinned at the top of [folderId]'s right-click
  /// quick-launch list.
  bool toggleFolderQuickLaunchPin(String folderId, String appId) {
    ensureLoaded();
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return false;
    final folder = _pages[pos.page][pos.local];
    if (!folder.folderAppIds.contains(appId)) return false;
    final pinned = List<String>.of(folder.pinnedQuickLaunchIds);
    final nowPinned = !pinned.contains(appId);
    if (nowPinned) {
      pinned.insert(0, appId);
    } else {
      pinned.remove(appId);
    }
    _pages[pos.page][pos.local] = folder.copyWithFolder(
      pinnedQuickLaunchIds: pinned,
    );
    _save();
    return nowPinned;
  }

  bool isFolderQuickLaunchPinned(String folderId, String appId) {
    ensureLoaded();
    final pos = _findEntryPosition('folder:$folderId');
    if (pos == null) return false;
    return _pages[pos.page][pos.local].pinnedQuickLaunchIds.contains(appId);
  }

  /// Gathers two or more top-level apps into a brand-new folder placed at the
  /// first selected app's slot (used by Batch Select "Create Folder").
  ({String folderId, int page, int local})? createFolderFromApps(
    List<String> appIds, {
    String defaultName = 'New Folder',
    int perPage = 35,
  }) {
    ensureLoaded();
    final unique = <String>[];
    final seen = <String>{};
    for (final id in appIds) {
      if (id.isNotEmpty && seen.add(id)) unique.add(id);
    }
    if (unique.length < 2) return null;
    ({int page, int local})? anchor;
    final gathered = <String>[];
    for (var p = 0; p < _pages.length; p++) {
      for (var i = 0; i < _pages[p].length; i++) {
        final e = _pages[p][i];
        if (!e.isFolder && seen.contains(e.appId)) {
          anchor ??= (page: p, local: i);
          gathered.add(e.appId!);
        }
      }
    }
    if (anchor == null || gathered.length < 2) return null;
    final gatheredSet = gathered.toSet();
    final newId =
        'lp_folder_${DateTime.now().millisecondsSinceEpoch}_${_folderSeq++}';
    var inserted = false;
    for (var p = 0; p < _pages.length; p++) {
      final next = <LaunchpadGridEntry>[];
      for (final e in _pages[p]) {
        if (!e.isFolder && gatheredSet.contains(e.appId)) {
          if (!inserted && p == anchor.page) {
            next.add(
              LaunchpadGridEntry.folder(
                id: newId,
                name: defaultName,
                appIds: gathered,
              ),
            );
            inserted = true;
          }
          continue;
        }
        next.add(e);
      }
      _pages[p] = next;
    }
    _reflowOverflow(perPage);
    _save();
    final pos = _findEntryPosition('folder:$newId');
    if (pos == null) return null;
    return (folderId: newId, page: pos.page, local: pos.local);
  }

  /// Exports pages, folders, pinned quick-launch apps, and hidden apps as a
  /// portable pretty-printed JSON backup string.
  String exportLayoutJson() {
    ensureLoaded();
    final payload = <String, Object?>{
      'version': 1,
      'pages': <List<Map<String, Object?>>>[
        for (final p in _pages)
          <Map<String, Object?>>[for (final e in p) e.toJson()],
      ],
      'hidden': _hiddenAppIds.toList()..sort(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Imports a previously exported JSON backup string, returning `true` on
  /// valid structure and rejecting malformed input safely without data loss.
  bool importLayoutJson(String raw) {
    ensureLoaded();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final rawPages = decoded['pages'];
      if (rawPages is! List) return false;
      final parsedPages = <List<LaunchpadGridEntry>>[];
      for (final p in rawPages) {
        if (p is! List) continue;
        final pageList = <LaunchpadGridEntry>[];
        for (final item in p) {
          final entry = LaunchpadGridEntry.fromJson(item);
          if (entry != null) pageList.add(entry);
        }
        if (pageList.isNotEmpty) parsedPages.add(pageList);
      }
      if (parsedPages.isEmpty) return false;
      final parsedHidden = <String>{};
      final rawHidden = decoded['hidden'];
      if (rawHidden is List) {
        for (final h in rawHidden) {
          final id = h?.toString().trim() ?? '';
          if (id.isNotEmpty) parsedHidden.add(id);
        }
      }
      _pages = parsedPages;
      _hiddenAppIds
        ..clear()
        ..addAll(parsedHidden);
      _lastPage = _lastPage.clamp(0, _pages.length - 1);
      _save();
      return true;
    } catch (_) {
      return false;
    }
  }

  void alphabetizeOrder(
    String Function(String appId) nameForAppId, {
    int perPage = 35,
  }) {
    ensureLoaded();
    String entryName(LaunchpadGridEntry e) =>
        (e.isFolder ? (e.folderName ?? '') : nameForAppId(e.appId!))
            .toLowerCase();
    final all = <LaunchpadGridEntry>[
      for (final p in _pages)
        for (final e in p)
          if (e.isFolder)
            e.copyWithFolder(
              appIds: List<String>.of(e.folderAppIds)
                ..sort(
                  (a, b) => nameForAppId(
                    a,
                  ).toLowerCase().compareTo(nameForAppId(b).toLowerCase()),
                ),
            )
          else
            e,
    ]..sort((a, b) => entryName(a).compareTo(entryName(b)));

    _pages = paginate(all, perPage: perPage);
    _save();
  }

  /// Resets layout: by default re-seeds macOS smart folders on next reconcile;
  /// pass `flatAlphabetical: true` for a flat folder-less A-Z grid.
  void resetLayout({
    bool alsoUnhideAll = false,
    bool flatAlphabetical = false,
  }) {
    ensureLoaded();
    _pages = <List<LaunchpadGridEntry>>[];
    _lastPage = 0;
    _preferFlatReset = flatAlphabetical;
    if (alsoUnhideAll) _hiddenAppIds.clear();
    if (persist) {
      kitStore.put(_launchpadLastPageKey, 0);
    }
    _save();
  }

  ({int page, int local})? _findEntryPosition(String key) {
    for (var p = 0; p < _pages.length; p++) {
      final idx = _pages[p].indexWhere((e) => e.key == key);
      if (idx >= 0) return (page: p, local: idx);
    }
    return null;
  }

  static List<List<LaunchpadGridEntry>> paginate(
    List<LaunchpadGridEntry> items, {
    int perPage = 35,
  }) {
    if (items.isEmpty) return const <List<LaunchpadGridEntry>>[];
    final out = <List<LaunchpadGridEntry>>[];
    for (var i = 0; i < items.length; i += perPage) {
      final end = (i + perPage < items.length) ? i + perPage : items.length;
      out.add(items.sublist(i, end));
    }
    return out;
  }
}

final LaunchpadLayoutStore shellLaunchpadLayout = LaunchpadLayoutStore();
