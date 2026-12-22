import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/file_text_thumb.dart';
import 'package:denial_services/file_thumbs.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_rows.dart';

/// Native macOS 27 Spotlight Files grid pane powered by the shared
/// [DockStackThumbs] & [DockTextThumb] live preview pipeline:
/// - Natural aspect-ratio image, PDF first-page (`pdftoppm`/`mutool`/`gs`),
///   and video keyframe (`ffmpeg`) thumbnails.
/// - Real opening lines of text/markdown/code files rendered on a crisp
///   miniature white page sheet.
/// - Layered macOS 27 blue folders with luminous front ridge.
/// - Native lower-right rounded type/app corner badge on every preview card.
/// - Supports 3 user-configurable empty-query grouping modes:
///   `suggestedAndRecents` (macOS 27 default: 1 row of `Suggested` + hairline +
///   `Recents`), `byDate`, and `flat`. Active search queries always render as
///   a dense continuous grid.
class OmniSpotlightFilesGridPane extends StatefulWidget {
  const OmniSpotlightFilesGridPane({
    required this.controller,
    required this.entries,
    required this.selectedIndex,
    required this.focusVisual,
    required this.columns,
    required this.hasQuery,
    required this.grouping,
    required this.liveThumbnails,
    required this.showTypeBadges,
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
  final bool hasQuery;
  final SpotlightFileGrouping grouping;
  final bool liveThumbnails;
  final bool showTypeBadges;
  final bool zh;
  final bool searchingAsync;
  final GlobalKey Function(int index) rowKeyFor;
  final void Function(int index, Offset position) onHover;
  final void Function(int index, OmniLauncherEntry entry, {required bool touch})
  onPress;

  @override
  State<OmniSpotlightFilesGridPane> createState() =>
      _OmniSpotlightFilesGridPaneState();
}

class _OmniSpotlightFilesGridPaneState
    extends State<OmniSpotlightFilesGridPane> {
  static final Map<String, DateTime?> _mtimeCache = <String, DateTime?>{};
  static final Set<String> _mtimePending = <String>{};
  static final ValueNotifier<int> _mtimeRevision = ValueNotifier<int>(0);

  int _thumbRev = 0;

  @override
  void initState() {
    super.initState();
    dockThumbsRevision.addListener(_onThumbsUpdated);
    _requestThumbs();
  }

  @override
  void didUpdateWidget(covariant OmniSpotlightFilesGridPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries ||
        oldWidget.liveThumbnails != widget.liveThumbnails) {
      _requestThumbs();
    }
  }

  @override
  void dispose() {
    dockThumbsRevision.removeListener(_onThumbsUpdated);
    super.dispose();
  }

  void _onThumbsUpdated() {
    if (!mounted) return;
    setState(() => _thumbRev = dockThumbsRevision.value);
  }

  void _requestThumbs() {
    if (!widget.liveThumbnails) return;
    final paths = <String>[];
    for (final entry in widget.entries) {
      final isDir = entry.badge == 'Folder' || entry.iconName == 'folder';
      final p = entry.filePath;
      if (!isDir && p != null && p.isNotEmpty) {
        paths.add(p);
      }
      if (paths.length >= 60) break;
    }
    if (paths.isNotEmpty) {
      unawaited(DockStackThumbs.request(paths));
    }
  }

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
    ({
      String label,
      bool dividerAfter,
      List<({int index, OmniLauncherEntry entry})> items,
    })
  >
  _buildSections({
    required List<OmniLauncherEntry> entries,
    required int columns,
    required bool hasQuery,
    required SpotlightFileGrouping grouping,
    required bool zh,
  }) {
    final all = <({int index, OmniLauncherEntry entry})>[
      for (var i = 0; i < entries.length; i++) (index: i, entry: entries[i]),
    ];
    if (hasQuery || grouping == SpotlightFileGrouping.flat) {
      return <({
        String label,
        bool dividerAfter,
        List<({int index, OmniLauncherEntry entry})> items,
      })>[
        (label: '', dividerAfter: false, items: all),
      ];
    }
    if (grouping == SpotlightFileGrouping.suggestedAndRecents) {
      if (all.length <= columns) {
        return <({
          String label,
          bool dividerAfter,
          List<({int index, OmniLauncherEntry entry})> items,
        })>[
          (label: zh ? '最近使用' : 'Recents', dividerAfter: false, items: all),
        ];
      }
      final suggested = all.sublist(0, columns);
      final recents = all.sublist(columns);
      return <({
        String label,
        bool dividerAfter,
        List<({int index, OmniLauncherEntry entry})> items,
      })>[
        (label: zh ? '建议' : 'Suggested', dividerAfter: true, items: suggested),
        (label: zh ? '最近使用' : 'Recents', dividerAfter: false, items: recents),
      ];
    }
    // byDate grouping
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
    for (final item in all) {
      final path = item.entry.filePath;
      var key = 'earlier';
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
      buckets[key]!.add(item);
    }
    if (!anyStat) {
      return <({
        String label,
        bool dividerAfter,
        List<({int index, OmniLauncherEntry entry})> items,
      })>[
        (label: zh ? '最近使用' : 'Recents', dividerAfter: false, items: all),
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
      bool dividerAfter,
      List<({int index, OmniLauncherEntry entry})> items,
    })>[
      for (final key in const <String>['today', 'yesterday', 'week', 'earlier'])
        if (buckets[key]!.isNotEmpty)
          (label: labels[key]!, dividerAfter: false, items: buckets[key]!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (widget.entries.isEmpty) {
      return SizedBox(
        height: 160,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.folder_outlined,
                size: 34,
                color: theme.colors.textTertiary.withValues(alpha: 0.72),
              ),
              const SizedBox(height: 8),
              Text(
                widget.searchingAsync
                    ? (widget.zh ? '正在搜索文件...' : 'Searching files...')
                    : (widget.zh ? '没有匹配的文件' : 'No matching files'),
                style: OmniSpotType.subtitle(
                  context,
                ).copyWith(color: theme.colors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final dark = theme.brightness == Brightness.dark;
    final cols = widget.columns.clamp(4, 6);
    // Reference _thumbRev so rebuilds stay tied to thumbnail updates.
    final rev = _thumbRev;

    return ValueListenableBuilder<int>(
      valueListenable: _mtimeRevision,
      builder: (context, _, _) {
        final groups = _buildSections(
          entries: widget.entries,
          columns: cols,
          hasQuery: widget.hasQuery,
          grouping: widget.grouping,
          zh: widget.zh,
        );

        Widget buildGridRows(
          List<({int index, OmniLauncherEntry entry})> items,
        ) {
          final rows = (items.length + cols - 1) ~/ cols;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var r = 0; r < rows; r++) ...<Widget>[
                if (r > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (var c = 0; c < cols; c++) ...<Widget>[
                      if (c > 0) const SizedBox(width: 10),
                      Expanded(
                        child: () {
                          final localIdx = r * cols + c;
                          if (localIdx >= items.length) {
                            return const SizedBox.shrink();
                          }
                          final cell = items[localIdx];
                          return KeyedSubtree(
                            key: widget.rowKeyFor(cell.index),
                            child: _SpotlightFilePreviewTile(
                              entry: cell.entry,
                              thumbRevision: rev,
                              liveThumbnails: widget.liveThumbnails,
                              showTypeBadges: widget.showTypeBadges,
                              focusVisual: cell.index == widget.selectedIndex
                                  ? widget.focusVisual
                                  : SpotlightFocusVisual.none,
                              onHover: (pos) => widget.onHover(cell.index, pos),
                              onPress: ({required touch}) => widget.onPress(
                                cell.index,
                                cell.entry,
                                touch: touch,
                              ),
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
          controller: widget.controller,
          thickness: 4.5,
          radius: const Radius.circular(3),
          mainAxisMargin: 10,
          crossAxisMargin: 5,
          thumbColor: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
              .withValues(alpha: dark ? 0.24 : 0.22),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              controller: widget.controller,
              padding: EdgeInsets.fromLTRB(
                18,
                widget.hasQuery ? 12 : 8,
                18,
                16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var g = 0; g < groups.length; g++) ...<Widget>[
                    if (g > 0 && !groups[g - 1].dividerAfter)
                      const SizedBox(height: 14),
                    if (groups[g].label.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                        child: Text(
                          groups[g].label,
                          style: OmniSpotType.section(context).copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary.withValues(
                              alpha: dark ? 0.80 : 0.68,
                            ),
                          ),
                        ),
                      ),
                    buildGridRows(groups[g].items),
                    if (groups[g].dividerAfter && g + 1 < groups.length) ...<Widget>[
                      const SizedBox(height: 12),
                      const OmniSpotlightHairline(horizontalInset: 2),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SpotlightFilePreviewTile extends StatelessWidget {
  const _SpotlightFilePreviewTile({
    required this.entry,
    required this.thumbRevision,
    required this.liveThumbnails,
    required this.showTypeBadges,
    required this.focusVisual,
    required this.onHover,
    required this.onPress,
  });

  final OmniLauncherEntry entry;
  final int thumbRevision;
  final bool liveThumbnails;
  final bool showTypeBadges;
  final SpotlightFocusVisual focusVisual;
  final ValueChanged<Offset> onHover;
  final void Function({required bool touch}) onPress;

  static const double _slotW = 112.0;
  static const double _slotH = 78.0;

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
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.36)
              : const Color(0xFF000000).withValues(alpha: 0.24))
        : const Color(0x00000000);
    final path = entry.filePath ?? '';
    final isDir = entry.badge == 'Folder' || entry.iconName == 'folder';
    final dot = entry.title.lastIndexOf('.');
    final ext = !isDir && dot > 0
        ? entry.title.substring(dot + 1).toLowerCase()
        : '';

    final thumb = _buildVisual(
      isDir: isDir,
      path: path,
      ext: ext,
      dark: dark,
    );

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
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: ShapeDecoration(
                    color: active
                        ? accent.withValues(alpha: dark ? 0.22 : 0.12)
                        : const Color(0x00000000),
                    shape: ContinuousCorners(
                      radius: style.corner(13),
                      side: BorderSide(color: ringColor, width: 2.2),
                    ),
                  ),
                  child: SizedBox(
                    width: _slotW,
                    height: _slotH,
                    child: Center(child: thumb),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OmniSpotType.detail(context).copyWith(
                    fontSize: 11.5,
                    height: 1.24,
                    color: theme.colors.textPrimary,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVisual({
    required bool isDir,
    required String path,
    required String ext,
    required bool dark,
  }) {
    if (isDir) {
      return const _MacFolderThumb(width: 82, height: 68);
    }

    final previewPath = liveThumbnails && path.isNotEmpty
        ? DockStackThumbs.preview(path)
        : null;
    if (previewPath != null) {
      final ratio =
          (DockStackThumbs.aspectRatioCached(previewPath) ?? 1.25).clamp(
            0.62,
            1.78,
          );
      double w;
      double h;
      if (ratio >= _slotW / _slotH) {
        w = _slotW - 4;
        h = (w / ratio).clamp(44.0, _slotH - 2);
      } else {
        h = _slotH - 2;
        w = (h * ratio).clamp(46.0, _slotW - 4);
      }
      final imgRev = DockStackThumbs.revisionFor(path) + thumbRevision * 0;
      final isPdf = ext == 'pdf';
      final card = Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: isPdf ? const Color(0xFFFFFFFF) : const Color(0xFF1F2127),
          borderRadius: BorderRadius.circular(isPdf ? 6 : 8),
          border: Border.all(
            color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                .withValues(alpha: dark ? 0.16 : 0.12),
            width: 0.65,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 7,
              offset: Offset(0, 2.5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.file(
          File(previewPath),
          key: ValueKey<String>('$previewPath#$imgRev'),
          fit: BoxFit.cover,
          cacheWidth: 240,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => _buildFallbackVisual(
            path: path,
            ext: ext,
            dark: dark,
          ),
        ),
      );
      return _withCornerBadge(card, ext: ext, dark: dark);
    }

    final snippet = liveThumbnails && path.isNotEmpty
        ? DockTextThumb.snippet(path)
        : null;
    if (snippet != null && snippet.isNotEmpty) {
      final sheet = _LiveTextDocSheet(
        snippet: snippet,
        ext: ext,
        dark: dark,
      );
      return _withCornerBadge(sheet, ext: ext, dark: dark);
    }

    return _withCornerBadge(
      _buildFallbackVisual(path: path, ext: ext, dark: dark),
      ext: ext,
      dark: dark,
    );
  }

  Widget _buildFallbackVisual({
    required String path,
    required String ext,
    required bool dark,
  }) {
    if (const <String>{
      'mp3',
      'flac',
      'wav',
      'ogg',
      'm4a',
      'aac',
      'opus',
    }.contains(ext)) {
      return _MacAudioThumb(dark: dark);
    }
    if (const <String>{
      'mp4',
      'mkv',
      'mov',
      'webm',
      'avi',
      'm4v',
    }.contains(ext)) {
      return _MacVideoThumb(ext: ext);
    }
    return _FallbackDocSheet(ext: ext, dark: dark);
  }

  Widget _withCornerBadge(
    Widget thumb, {
    required String ext,
    required bool dark,
  }) {
    if (!showTypeBadges) return thumb;
    final badge = _fileCornerBadgeSpec(ext);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        thumb,
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: badge.colors,
              ),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFFFFFFFF).withValues(alpha: 0.90),
                width: 1.2,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x30000000),
                  blurRadius: 4,
                  offset: Offset(0, 1.5),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                badge.icon,
                size: 13,
                color: badge.iconColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

({List<Color> colors, IconData icon, Color iconColor}) _fileCornerBadgeSpec(
  String ext,
) => switch (ext) {
  'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' || 'svg' || 'bmp' || 'heic' => (
    colors: const <Color>[Color(0xFF56B4FF), Color(0xFFE07AC8)],
    icon: Icons.photo_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  'pdf' => (
    colors: const <Color>[Color(0xFFFF5A52), Color(0xFFD92D27)],
    icon: Icons.picture_as_pdf_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  'mp4' || 'mkv' || 'mov' || 'webm' || 'avi' || 'm4v' => (
    colors: const <Color>[Color(0xFF333642), Color(0xFF1D1F27)],
    icon: Icons.play_arrow_rounded,
    iconColor: const Color(0xFF4CA8FA),
  ),
  'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'aac' || 'opus' => (
    colors: const <Color>[Color(0xFF333642), Color(0xFF1D1F27)],
    icon: Icons.music_note_rounded,
    iconColor: const Color(0xFF4CA8FA),
  ),
  'doc' || 'docx' || 'rtf' || 'odt' => (
    colors: const <Color>[Color(0xFF2B7CE9), Color(0xFF1958B8)],
    icon: Icons.article_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  'xls' || 'xlsx' || 'csv' => (
    colors: const <Color>[Color(0xFF34C759), Color(0xFF1F9D45)],
    icon: Icons.table_chart_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  'dart' ||
  'rs' ||
  'py' ||
  'js' ||
  'ts' ||
  'tsx' ||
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
  'swift' => (
    colors: const <Color>[Color(0xFF2E86FF), Color(0xFF1464DB)],
    icon: Icons.code_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  'zip' || 'tar' || 'gz' || 'xz' || '7z' || 'rar' => (
    colors: const <Color>[Color(0xFFFFA033), Color(0xFFE07610)],
    icon: Icons.archive_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
  _ => (
    colors: const <Color>[Color(0xFF5FA8FF), Color(0xFF3B82E6)],
    icon: Icons.description_rounded,
    iconColor: const Color(0xFFFFFFFF),
  ),
};

/// Real miniature white paper sheet displaying actual opening lines of a text,
/// markdown, config, or source file (matching macOS Quick Look thumbnails).
class _LiveTextDocSheet extends StatelessWidget {
  const _LiveTextDocSheet({
    required this.snippet,
    required this.ext,
    required this.dark,
  });

  final String snippet;
  final String ext;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final badge = ext.trim().toUpperCase();
    return Container(
      width: 60,
      height: 76,
      decoration: BoxDecoration(
        color: const Color(0xFFFCFCFE),
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
              .withValues(alpha: dark ? 0.16 : 0.12),
          width: 0.65,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 7,
            offset: Offset(0, 2.5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(5.5, 5.5, 5.5, 13),
            child: ExcludeSemantics(
              child: Text(
                snippet,
                maxLines: 10,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 4.9,
                  height: 1.24,
                  color: Color(0xFF23252A),
                  fontWeight: FontWeight.w400,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          // Folded top-right dog-ear highlight accent.
          Positioned(
            top: 0,
            right: 0,
            child: CustomPaint(
              size: const Size(11, 11),
              painter: const _DogEarPainter(),
            ),
          ),
          if (badge.isNotEmpty && badge.length <= 5)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAECEF),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  badge,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 6.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.25,
                    color: Color(0xFF4F5665),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DogEarPainter extends CustomPainter {
  const _DogEarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final fold = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xFFE5E8EE));
    final corner = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(corner, Paint()..color = const Color(0xFFF3F5F8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FallbackDocSheet extends StatelessWidget {
  const _FallbackDocSheet({required this.ext, required this.dark});

  final String ext;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final isPdf = ext == 'pdf';
    final label = ext.isEmpty ? 'FILE' : ext.toUpperCase();
    final shortLabel = label.length > 4 ? label.substring(0, 4) : label;
    final accent = isPdf ? const Color(0xFFE53935) : const Color(0xFF6B7785);
    return Container(
      width: 60,
      height: 76,
      decoration: BoxDecoration(
        color: const Color(0xFFFCFCFE),
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
              .withValues(alpha: dark ? 0.16 : 0.12),
          width: 0.65,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 7,
            offset: Offset(0, 2.5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          if (isPdf)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 16,
              child: ColoredBox(
                color: Color(0xFFE53935),
                child: Center(
                  child: Text(
                    'PDF',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFFFFFF),
                      letterSpacing: 0.4,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(7, isPdf ? 22 : 11, 7, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  height: 3.2,
                  width: 28,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
                const SizedBox(height: 5.5),
                for (final w in const <double>[44, 38, 42, 32, 40]) ...<Widget>[
                  Container(
                    height: 2.0,
                    width: w,
                    margin: const EdgeInsets.only(bottom: 3.8),
                    decoration: BoxDecoration(
                      color: const Color(0x26000000),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
                const Spacer(),
                if (!isPdf)
                  Text(
                    shortLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                      decoration: TextDecoration.none,
                    ),
                  ),
              ],
            ),
          ),
          if (!isPdf)
            const Positioned(
              top: 0,
              right: 0,
              child: CustomPaint(
                size: Size(11, 11),
                painter: _DogEarPainter(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bespoke layered macOS 27 blue folder thumbnail matching native Finder/Spotlight.
class _MacFolderThumb extends StatelessWidget {
  const _MacFolderThumb({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(painter: const _MacFolderPainter()),
  );
}

class _MacFolderPainter extends CustomPainter {
  const _MacFolderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tabW = w * 0.42;
    final tabH = h * 0.16;
    final r = math.max(5.0, w * 0.085);

    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, tabH + 4, w - 4, h - tabH - 5),
      Radius.circular(r),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()
        ..color = const Color(0x26003A78)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    final backPath = Path()
      ..moveTo(r, 2)
      ..lineTo(tabW - r * 0.5, 2)
      ..quadraticBezierTo(tabW + 1, 2, tabW + 5.0, tabH * 0.85)
      ..lineTo(w - r, tabH * 0.85)
      ..quadraticBezierTo(w, tabH * 0.85, w, tabH * 0.85 + r)
      ..lineTo(w, h - r - 2)
      ..quadraticBezierTo(w, h - 2, w - r, h - 2)
      ..lineTo(r, h - 2)
      ..quadraticBezierTo(0, h - 2, 0, h - r - 2)
      ..lineTo(0, 2 + r)
      ..quadraticBezierTo(0, 2, r, 2)
      ..close();
    canvas.drawPath(
      backPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF63BAFB), Color(0xFF3E9CF5)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    final frontTop = tabH + 3.5;
    final frontRect = Rect.fromLTWH(0, frontTop, w, h - frontTop - 2);
    final frontRRect = RRect.fromRectAndRadius(frontRect, Radius.circular(r));
    canvas.drawRRect(
      frontRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFF82D0FF),
            Color(0xFF4CA8FA),
            Color(0xFF2885EC),
          ],
          stops: <double>[0.0, 0.34, 1.0],
        ).createShader(frontRect),
    );

    canvas.drawLine(
      Offset(r * 0.8, frontTop + 0.9),
      Offset(w - r * 0.8, frontTop + 0.9),
      Paint()
        ..color = const Color(0x96FFFFFF)
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MacAudioThumb extends StatelessWidget {
  const _MacAudioThumb({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    width: 68,
    height: 68,
    decoration: BoxDecoration(
      color: dark ? const Color(0xFF2E313A) : const Color(0xFFFFFFFF),
      borderRadius: BorderRadius.circular(11),
      border: Border.all(
        color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
            .withValues(alpha: 0.10),
        width: 0.65,
      ),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x20000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Center(
      child: Icon(
        Icons.music_note_rounded,
        size: 36,
        color: dark ? const Color(0xFF9EA6B5) : const Color(0xFFC2C6CE),
      ),
    ),
  );
}

class _MacVideoThumb extends StatelessWidget {
  const _MacVideoThumb({required this.ext});

  final String ext;

  @override
  Widget build(BuildContext context) => Container(
    width: 92,
    height: 64,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF33394A), Color(0xFF1A1D26)],
      ),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(
        color: const Color(0xFFFFFFFF).withValues(alpha: 0.14),
        width: 0.65,
      ),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x26000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Stack(
      children: <Widget>[
        Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF).withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              size: 19,
              color: Color(0xFFFFFFFF),
            ),
          ),
        ),
        Positioned(
          left: 7,
          bottom: 5,
          child: Text(
            ext.toUpperCase(),
            style: TextStyle(
              fontSize: 7.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFFFFFFFF).withValues(alpha: 0.72),
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    ),
  );
}
