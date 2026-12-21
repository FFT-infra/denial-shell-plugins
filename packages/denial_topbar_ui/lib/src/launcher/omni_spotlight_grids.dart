import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_rows.dart';

/// Lazy in-memory XDG `.desktop` category index so Spotlight's Applications
/// scope can show authentic macOS 26 category filter pills without blocking
/// the UI thread.
class OmniAppCategoryIndex {
  final Map<String, String> _byKey = <String, String>{};
  final Map<String, List<String>> _rawByKey = <String, List<String>>{};
  bool _loaded = false;
  bool _loading = false;
  final List<VoidCallback> _listeners = <VoidCallback>[];

  bool get loaded => _loaded;

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  /// Returns raw freedesktop `.desktop` `Categories=` tokens for [id]/[appId],
  /// or an empty list if not indexed yet.
  List<String> rawCategoriesFor({
    required String id,
    required String appId,
  }) {
    String norm(String raw) {
      var s = raw.trim().toLowerCase();
      if (s.startsWith('desktop:')) s = s.substring(8);
      return s;
    }

    final a = norm(id);
    final b = norm(appId);
    return _rawByKey[a] ??
        _rawByKey['$a.desktop'] ??
        _rawByKey[b] ??
        _rawByKey['$b.desktop'] ??
        const <String>[];
  }

  String categoryFor(OmniLauncherEntry entry) {
    final desk = (entry.desktopId ?? '').toLowerCase();
    final appId = (entry.appId ?? '').toLowerCase();
    final hit =
        _byKey[desk] ??
        _byKey['$desk.desktop'] ??
        _byKey[appId] ??
        _byKey['$appId.desktop'];
    if (hit != null) return hit;
    return classifySpotlightAppCategory(
      rawCategories: '',
      appId: appId.isEmpty ? desk : appId,
      title: entry.title,
    );
  }

  Future<void> ensureLoaded() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final home = Platform.environment['HOME'] ?? '';
      final dirs = <String>[
        '/usr/share/applications',
        '/usr/local/share/applications',
        '/var/lib/flatpak/exports/share/applications',
        if (home.isNotEmpty) '$home/.local/share/applications',
        if (home.isNotEmpty)
          '$home/.local/share/flatpak/exports/share/applications',
      ];
      for (final dirPath in dirs) {
        final dir = Directory(dirPath);
        if (!await dir.exists()) continue;
        await for (final entity
            in dir.list(followLinks: false).handleError((_) {})) {
          if (entity is! File || !entity.path.endsWith('.desktop')) continue;
          final slash = entity.path.lastIndexOf('/');
          final fileName = slash >= 0
              ? entity.path.substring(slash + 1).toLowerCase()
              : entity.path.toLowerCase();
          final stem = fileName.endsWith('.desktop')
              ? fileName.substring(0, fileName.length - 8)
              : fileName;
          try {
            final raf = await entity.open();
            try {
              final bytes = await raf.read(2048);
              final text = String.fromCharCodes(
                bytes.where((b) => b == 10 || b == 13 || (b >= 32 && b < 127)),
              );
              String rawCats = '';
              String name = '';
              for (final line in text.split('\n')) {
                if (line.startsWith('Categories=')) {
                  rawCats = line.substring(11).trim();
                } else if (name.isEmpty && line.startsWith('Name=')) {
                  name = line.substring(5).trim();
                }
                if (rawCats.isNotEmpty && name.isNotEmpty) break;
              }
              final bucket = classifySpotlightAppCategory(
                rawCategories: rawCats,
                appId: stem,
                title: name,
              );
              _byKey[fileName] = bucket;
              _byKey[stem] = bucket;
              if (rawCats.isNotEmpty) {
                final tokens = <String>[
                  for (final part in rawCats.split(';'))
                    if (part.trim().isNotEmpty) part.trim(),
                ];
                if (tokens.isNotEmpty) {
                  _rawByKey[fileName] = tokens;
                  _rawByKey[stem] = tokens;
                }
              }
            } finally {
              await raf.close();
            }
          } on Object {
            // Skip unreadable desktop entries.
          }
        }
      }
    } on Object {
      // Best-effort category scan.
    } finally {
      _loaded = true;
      _loading = false;
      for (final cb in List<VoidCallback>.of(_listeners)) {
        cb();
      }
    }
  }
}

final OmniAppCategoryIndex shellSpotlightAppCategories = OmniAppCategoryIndex();

/// macOS 26 Spotlight Applications-scope category filter pill strip.
class OmniSpotlightAppCategoryBar extends StatelessWidget {
  const OmniSpotlightAppCategoryBar({
    required this.activeCategory,
    required this.availableCategories,
    required this.zh,
    required this.onSelect,
    super.key,
  });

  final String activeCategory;
  final Set<String> availableCategories;
  final bool zh;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    // macOS 26 style: no redundant "All" pill — all pills unselected means All,
    // tapping a pill activates it and tapping again clears back to All.
    final pills = <({String id, String en, String zh})>[
      for (final cat in shellSpotlightPrefs.enabledAppCategories)
        if (availableCategories.contains(cat.id)) cat,
    ];
    if (pills.length < 2) return const SizedBox.shrink();

    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < pills.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  KitHaptics.tick();
                  onSelect(
                    activeCategory == pills[i].id ? 'all' : pills[i].id,
                  );
                },
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: activeCategory == pills[i].id
                        ? accent.withValues(alpha: dark ? 0.88 : 0.94)
                        : (dark
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.11)
                              : const Color(0xFFFFFFFF).withValues(alpha: 0.84)),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: activeCategory == pills[i].id
                          ? accent
                          : (dark
                                    ? const Color(0xFFFFFFFF)
                                    : const Color(0xFF000000))
                                .withValues(alpha: dark ? 0.10 : 0.06),
                      width: 0.6,
                    ),
                  ),
                  child: Text(
                    zh ? pills[i].zh : pills[i].en,
                    maxLines: 1,
                    style: OmniSpotType.detail(context).copyWith(
                      fontSize: 12.5,
                      fontWeight: activeCategory == pills[i].id
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: activeCategory == pills[i].id
                          ? const Color(0xFFFFFFFF)
                          : theme.colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline Global Search quick filter pill strip matching macOS 26 Spotlight
/// search results (shows only categories present in current results; tap to
/// filter in place, tap again to clear).
class OmniSpotlightGlobalFilterBar extends StatelessWidget {
  const OmniSpotlightGlobalFilterBar({
    required this.activeModeFilter,
    required this.availableModes,
    required this.zh,
    required this.onSelect,
    super.key,
  });

  final OmniLauncherMode? activeModeFilter;
  final List<OmniLauncherMode> availableModes;
  final bool zh;
  final ValueChanged<OmniLauncherMode?> onSelect;

  @override
  Widget build(BuildContext context) {
    if (availableModes.length < 2) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;

    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < availableModes.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              () {
                final m = availableModes[i];
                final active = activeModeFilter == m;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    KitHaptics.tick();
                    onSelect(active ? null : m);
                  },
                  child: Container(
                    height: 29,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? accent.withValues(alpha: dark ? 0.88 : 0.94)
                          : (dark
                                ? const Color(0xFFFFFFFF)
                                      .withValues(alpha: 0.11)
                                : const Color(0xFFFFFFFF)
                                      .withValues(alpha: 0.84)),
                      borderRadius: BorderRadius.circular(14.5),
                      border: Border.all(
                        color: active
                            ? accent
                            : (dark
                                      ? const Color(0xFFFFFFFF)
                                      : const Color(0xFF000000))
                                  .withValues(alpha: dark ? 0.10 : 0.06),
                        width: 0.6,
                      ),
                    ),
                    child: Text(
                      m.label(zh: zh),
                      maxLines: 1,
                      style: OmniSpotType.detail(context).copyWith(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? const Color(0xFFFFFFFF)
                            : theme.colors.textPrimary,
                      ),
                    ),
                  ),
                );
              }(),
            ],
          ],
        ),
      ),
    );
  }
}

/// 5-column macOS 26 Spotlight Files-scope thumbnail grid (`建议 / 最近使用`)
/// matching native Sequoia/Tahoe Spotlight file browsing.
class OmniSpotlightFilesGridPane extends StatelessWidget {
  const OmniSpotlightFilesGridPane({
    required this.controller,
    required this.entries,
    required this.selectedIndex,
    required this.focusVisual,
    required this.columns,
    required this.zh,
    required this.searchingAsync,
    required this.rowKeyFor,
    required this.onHover,
    required this.onPress,
    super.key,
  });

  final ScrollController controller;
  final List<OmniLauncherEntry> entries;
  final int selectedIndex;
  final SpotlightFocusVisual focusVisual;
  final int columns;
  final bool zh;
  final bool searchingAsync;
  final GlobalKey Function(int index) rowKeyFor;
  final void Function(int index, Offset position) onHover;
  final void Function(int index, OmniLauncherEntry entry, {required bool touch})
  onPress;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (entries.isEmpty) {
      return SizedBox(
        height: 64,
        child: Center(
          child: Text(
            searchingAsync
                ? (zh ? '正在搜索文件...' : 'Searching files...')
                : (zh ? '没有匹配的文件' : 'No matching files'),
            style: OmniSpotType.title(
              context,
            ).copyWith(color: theme.colors.textSecondary),
          ),
        ),
      );
    }

    final dark = theme.brightness == Brightness.dark;
    return ValueListenableBuilder<int>(
      valueListenable: _mtimeRevision,
      builder: (context, _, _) {
        final groups = _groupFilesByRecency(entries, zh: zh);

        Widget buildGridRows(List<({int index, OmniLauncherEntry entry})> items) {
          final rows = (items.length + columns - 1) ~/ columns;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var r = 0; r < rows; r++) ...<Widget>[
                if (r > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (var c = 0; c < columns; c++) ...<Widget>[
                      if (c > 0) const SizedBox(width: 8),
                      Expanded(
                        child: () {
                          final localIdx = r * columns + c;
                          if (localIdx >= items.length) {
                            return const SizedBox.shrink();
                          }
                          final cell = items[localIdx];
                          return KeyedSubtree(
                            key: rowKeyFor(cell.index),
                            child: _SpotlightFileTile(
                              entry: cell.entry,
                              focusVisual: cell.index == selectedIndex
                                  ? focusVisual
                                  : SpotlightFocusVisual.none,
                              onHover: (pos) => onHover(cell.index, pos),
                              onPress: ({required touch}) =>
                                  onPress(cell.index, cell.entry, touch: touch),
                            ),
                          );
                        }(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          );
        }

        return RawScrollbar(
          controller: controller,
          thickness: 4.5,
          radius: const Radius.circular(3),
          mainAxisMargin: 10,
          crossAxisMargin: 5,
          thumbColor: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
              .withValues(alpha: dark ? 0.24 : 0.22),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var g = 0; g < groups.length; g++) ...<Widget>[
                    if (g > 0) const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                      child: Text(
                        groups[g].label,
                        style: OmniSpotType.section(
                          context,
                        ).copyWith(color: theme.colors.textSecondary),
                      ),
                    ),
                    buildGridRows(groups[g].items),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static final Map<String, DateTime?> _mtimeCache = <String, DateTime?>{};
  static final Set<String> _mtimePending = <String>{};
  static final ValueNotifier<int> _mtimeRevision = ValueNotifier<int>(0);

  static DateTime? _cachedMtime(String path) {
    if (_mtimeCache.containsKey(path)) return _mtimeCache[path];
    if (_mtimePending.add(path)) {
      unawaited(
        FileStat.stat(path).then(
          (stat) {
            _mtimePending.remove(path);
            _mtimeCache[path] = stat.type == FileSystemEntityType.notFound
                ? null
                : stat.modified;
            _mtimeRevision.value++;
          },
          onError: (Object _) {
            _mtimePending.remove(path);
            _mtimeCache[path] = null;
          },
        ),
      );
    }
    return null;
  }

  static List<
    ({String label, List<({int index, OmniLauncherEntry entry})> items})
  >
  _groupFilesByRecency(List<OmniLauncherEntry> entries, {required bool zh}) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));
    final weekStart = todayStart.subtract(const Duration(days: 7));
    final buckets = <String, List<({int index, OmniLauncherEntry entry})>>{
      'today': <({int index, OmniLauncherEntry entry})>[],
      'yesterday': <({int index, OmniLauncherEntry entry})>[],
      'week': <({int index, OmniLauncherEntry entry})>[],
      'earlier': <({int index, OmniLauncherEntry entry})>[],
    };
    var anyStat = false;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final path = entry.filePath;
      String key = 'earlier';
      if (path != null && path.isNotEmpty) {
        final mod = _cachedMtime(path);
        if (mod != null) {
          anyStat = true;
          if (!mod.isBefore(todayStart)) {
            key = 'today';
          } else if (!mod.isBefore(yesterdayStart)) {
            key = 'yesterday';
          } else if (!mod.isBefore(weekStart)) {
            key = 'week';
          }
        }
      }
      buckets[key]!.add((index: i, entry: entry));
    }
    if (!anyStat) {
      return <({
        String label,
        List<({int index, OmniLauncherEntry entry})> items,
      })>[
        (
          label: zh ? '最近使用' : 'Recents',
          items: <({int index, OmniLauncherEntry entry})>[
            for (var i = 0; i < entries.length; i++)
              (index: i, entry: entries[i]),
          ],
        ),
      ];
    }
    final labels = <String, String>{
      'today': zh ? '今天' : 'Today',
      'yesterday': zh ? '昨天' : 'Yesterday',
      'week': zh ? '本周' : 'This Week',
      'earlier': zh ? '更早' : 'Earlier',
    };
    return <({
      String label,
      List<({int index, OmniLauncherEntry entry})> items,
    })>[
      for (final key in const <String>['today', 'yesterday', 'week', 'earlier'])
        if (buckets[key]!.isNotEmpty)
          (label: labels[key]!, items: buckets[key]!),
    ];
  }
}

class _SpotlightFileTile extends StatelessWidget {
  const _SpotlightFileTile({
    required this.entry,
    required this.focusVisual,
    required this.onHover,
    required this.onPress,
  });

  final OmniLauncherEntry entry;
  final SpotlightFocusVisual focusVisual;
  final ValueChanged<Offset> onHover;
  final void Function({required bool touch}) onPress;

  static const Set<String> _imageExts = <String>{
    'png',
    'jpg',
    'jpeg',
    'webp',
    'gif',
    'bmp',
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final active = focusVisual == SpotlightFocusVisual.active;
    final implicit = focusVisual == SpotlightFocusVisual.implicit;
    final ringColor = active
        ? accent
        : implicit
        ? (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.34)
              : const Color(0xFF000000).withValues(alpha: 0.26))
        : const Color(0x00000000);
    final path = entry.filePath ?? '';
    final isDir = entry.badge == 'Folder' || entry.iconName == 'folder';
    final dot = entry.title.lastIndexOf('.');
    final ext = !isDir && dot > 0
        ? entry.title.substring(dot + 1).toLowerCase()
        : '';
    final isImage = !isDir && _imageExts.contains(ext) && path.isNotEmpty;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (e) => onHover(e.position),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons != 1 && e.kind == PointerDeviceKind.mouse) return;
          onPress(touch: e.kind == PointerDeviceKind.touch);
        },
        child: Semantics(
          button: true,
          selected: active || implicit,
          label: entry.title,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: ShapeDecoration(
                    shape: ContinuousCorners(
                      radius: style.corner(13),
                      side: BorderSide(color: ringColor, width: 2.5),
                    ),
                  ),
                  child: _buildThumb(
                    isDir: isDir,
                    isImage: isImage,
                    path: path,
                    ext: ext,
                    dark: dark,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OmniSpotType.detail(context).copyWith(
                    fontSize: 11.5,
                    height: 1.25,
                    color: theme.colors.textPrimary,
                    fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumb({
    required bool isDir,
    required bool isImage,
    required String path,
    required String ext,
    required bool dark,
  }) {
    if (isDir) {
      return const SizedBox(
        width: 58,
        height: 58,
        child: Center(
          child: Icon(
            Icons.folder_rounded,
            size: 52,
            color: Color(0xFF4BA3F7),
          ),
        ),
      );
    }
    if (isImage) {
      return Container(
        width: 68,
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                .withValues(alpha: 0.12),
            width: 0.6,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x18000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: 160,
          errorBuilder: (_, _, _) => _buildDocSheet(ext: ext, dark: dark),
        ),
      );
    }
    return _buildDocSheet(ext: ext, dark: dark);
  }

  static Widget _buildDocSheet({required String ext, required bool dark}) {
    final (:Color accent, :IconData icon) = switch (ext) {
      'pdf' => (accent: const Color(0xFFE53935), icon: Icons.picture_as_pdf_rounded),
      'mp4' || 'mkv' || 'mov' || 'webm' => (
        accent: const Color(0xFF3F51B5),
        icon: Icons.play_circle_filled_rounded,
      ),
      'mp3' || 'flac' || 'wav' || 'ogg' => (
        accent: const Color(0xFFEC407A),
        icon: Icons.music_note_rounded,
      ),
      'dart' || 'rs' || 'py' || 'js' || 'ts' || 'json' || 'yaml' || 'sh' => (
        accent: const Color(0xFF0288D1),
        icon: Icons.code_rounded,
      ),
      'zip' || 'tar' || 'gz' || 'xz' || '7z' => (
        accent: const Color(0xFFF57C00),
        icon: Icons.archive_rounded,
      ),
      _ => (
        accent: const Color(0xFF78909C),
        icon: Icons.description_rounded,
      ),
    };
    final label = ext.isEmpty ? 'FILE' : ext.toUpperCase();
    return Container(
      width: 48,
      height: 56,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2B2E36) : const Color(0xFFF8F9FB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
              .withValues(alpha: 0.12),
          width: 0.6,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 22, color: accent),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? 0.28 : 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label.length > 4 ? label.substring(0, 4) : label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: accent,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
