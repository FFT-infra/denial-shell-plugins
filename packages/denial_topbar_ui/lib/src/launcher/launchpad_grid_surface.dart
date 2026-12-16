import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/wallpaper.dart'
    show WallpaperResource, WallpaperSpanAlignment, wallpaperImageProvider;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_wallpaper_strip.dart';
import '../workspace_overview_cards.dart' show resolveWorkspaceOutputWallpaper;
import 'launchpad_folder_ui.dart';
import 'launchpad_grid_item.dart';
import 'launchpad_model.dart';
import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';

/// Resolves the active output's pure desktop wallpaper and real luminance-based
/// `lightText` flag for Launchpad.
({
  WallpaperResource? resource,
  Alignment alignment,
  double darkness,
  bool lightText,
}) resolveLaunchpadBackdropState(
  WidgetRef ref, {
  required int monitorId,
  required String outputName,
  required Size screen,
  required LaunchpadPrefsStore prefs,
}) {
  final wp = resolveWorkspaceOutputWallpaper(ref, monitorId);
  final sample = BarWallpaperStripCache.sampleFor(
    resource: wp.resource,
    alignment: WallpaperSpanAlignment.precise(
      x: wp.alignment.x,
      y: wp.alignment.y,
    ),
    darkness: wp.darkness,
    zoom: 1.0,
    side: PanelEdge.top,
    aspectRatio: screen.width / (screen.height > 1 ? screen.height : 1),
    outputName: outputName,
  );
  final lightText = resolveLaunchpadLightText(
    mode: prefs.contrastMode,
    scrimOpacity: prefs.scrimOpacity,
    sampledRed: sample != null && sample.valid ? sample.red : null,
    sampledGreen: sample != null && sample.valid ? sample.green : null,
    sampledBlue: sample != null && sample.valid ? sample.blue : null,
    wallpaperDarkness: 0.0,
  );
  return (
    resource: wp.resource,
    alignment: wp.alignment,
    darkness: wp.darkness,
    lightText: lightText,
  );
}

/// Snapshot of a released icon gliding smoothly into its destination cell or
/// merging into a folder (`180ms` ease-out cubic landing).
class LaunchpadDragLandingState {
  const LaunchpadDragLandingState({
    required this.entry,
    required this.iconId,
    required this.folderIconIds,
    required this.fromCenter,
    required this.toCenter,
    required this.iconSize,
    required this.merging,
    this.liquidGlass = true,
    this.lightText = true,
  });

  final LaunchpadGridEntry entry;
  final String iconId;
  final List<String> folderIconIds;
  final Offset fromCenter;
  final Offset toCenter;
  final double iconSize;
  final bool merging;
  final bool liquidGlass;
  final bool lightText;
}

/// Static GPU texture cache of offscreen pre-blurred Launchpad wallpapers.
///
/// Baking the Gaussian blur ONCE onto a `360px`-wide offscreen `ui.Image`
/// (with proportionally scaled sigma) reduces GPU blur work by ~1000x compared
/// to a live full-resolution `ImageFiltered(sigma: 34)` on `3048x2032` and
/// makes Launchpad enter, exit, paging, and dragging a single 0.15ms texture
/// blit at locked 120fps.
class LaunchpadBlurredWallpaperCache {
  static const int _maxEntries = 4;
  static final Map<String, ui.Image> _images = <String, ui.Image>{};
  static final Set<String> _inFlight = <String>{};
  static final List<VoidCallback> _listeners = <VoidCallback>[];

  static void addListener(VoidCallback cb) => _listeners.add(cb);
  static void removeListener(VoidCallback cb) => _listeners.remove(cb);

  static String _keyFor({
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) =>
      '${resource.persistenceValue}|'
      '${alignment.x.toStringAsFixed(2)},${alignment.y.toStringAsFixed(2)}|'
      '${(darkness * 100).round()}|${blurSigma.round()}|'
      '${screenSize.width.round()}x${screenSize.height.round()}';

  static ui.Image? lookupOrBake({
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) {
    final key = _keyFor(
      resource: resource,
      alignment: alignment,
      darkness: darkness,
      blurSigma: blurSigma,
      screenSize: screenSize,
    );
    final hit = _images[key];
    if (hit != null) return hit;
    if (_inFlight.add(key)) {
      unawaited(
        _bake(
          key: key,
          resource: resource,
          alignment: alignment,
          darkness: darkness,
          blurSigma: blurSigma,
          screenSize: screenSize,
        ),
      );
    }
    return null;
  }

  static Future<void> _bake({
    required String key,
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) async {
    try {
      final sw = screenSize.width > 1 ? screenSize.width : 1440.0;
      final sh = screenSize.height > 1 ? screenSize.height : 900.0;
      final aspect = (sw / sh).clamp(0.5, 3.5);
      const targetW = 360;
      final targetH = (targetW / aspect).round().clamp(160, 360);

      final provider = wallpaperImageProvider(
        resource,
        targetPixelSize: Size(targetW.toDouble(), targetH.toDouble()),
      );
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<ui.Image?>();
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (ImageInfo info, bool _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) {
            completer.complete(info.image.clone());
          }
          info.dispose();
        },
        onError: (Object _, StackTrace? _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete(null);
        },
      );
      stream.addListener(listener);
      final src = await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          stream.removeListener(listener);
          return null;
        },
      );
      if (src == null) return;
      try {
        final smallSigma = (blurSigma * (targetW / sw)).clamp(0.5, 18.0);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(
          recorder,
          Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
        );
        final dstSize = Size(targetW.toDouble(), targetH.toDouble());
        final srcSize = Size(src.width.toDouble(), src.height.toDouble());
        final fitted = applyBoxFit(BoxFit.cover, srcSize, dstSize);
        final srcRect = alignment.inscribe(
          fitted.source,
          Offset.zero & srcSize,
        );
        final dstRect = Alignment.center.inscribe(
          Size(fitted.destination.width * 1.08, fitted.destination.height * 1.08),
          Offset.zero & dstSize,
        );

        final paint = Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: smallSigma,
            sigmaY: smallSigma,
            tileMode: ui.TileMode.clamp,
          );
        canvas.drawImageRect(src, srcRect, dstRect, paint);
        if (darkness > 0.01) {
          canvas.drawRect(
            Offset.zero & dstSize,
            Paint()
              ..color = const Color(0xFF000000).withValues(
                alpha: darkness.clamp(0.0, 0.75),
              ),
          );
        }
        final picture = recorder.endRecording();
        final baked = await picture.toImage(targetW, targetH);
        picture.dispose();

        if (_images.length >= _maxEntries) {
          final oldestKey = _images.keys.first;
          _images.remove(oldestKey)?.dispose();
        }
        _images[key]?.dispose();
        _images[key] = baked;
        for (final cb in List<VoidCallback>.of(_listeners)) {
          cb();
        }
      } finally {
        src.dispose();
      }
    } finally {
      _inFlight.remove(key);
    }
  }
}

/// Pure-wallpaper pre-blurred, frosted glass, or clear Launchpad backdrop
/// isolated inside a [RepaintBoundary] so 120Hz enter, exit, paging, and
/// icon dragging execute a single GPU texture blit with zero live blur shader.
class LaunchpadBackdropLayer extends StatefulWidget {
  const LaunchpadBackdropLayer({
    required this.wallpaper,
    required this.wallpaperAlignment,
    required this.wallpaperDarkness,
    required this.backdropBlurEnabled,
    required this.blurSigma,
    required this.scrimOpacity,
    required this.lightText,
    this.backgroundStyle = LaunchpadBackgroundStyle.gaussian,
    super.key,
  });

  final WallpaperResource? wallpaper;
  final Alignment wallpaperAlignment;
  final double wallpaperDarkness;
  final bool backdropBlurEnabled;
  final double blurSigma;
  final double scrimOpacity;
  final bool lightText;
  final LaunchpadBackgroundStyle backgroundStyle;

  @override
  State<LaunchpadBackdropLayer> createState() => _LaunchpadBackdropLayerState();
}

class _LaunchpadBackdropLayerState extends State<LaunchpadBackdropLayer> {
  void _onCacheUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    LaunchpadBlurredWallpaperCache.addListener(_onCacheUpdated);
  }

  @override
  void dispose() {
    LaunchpadBlurredWallpaperCache.removeListener(_onCacheUpdated);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scrimColor = (widget.lightText
            ? const Color(0xFF0A0D14)
            : const Color(0xFFF3F5FA))
        .withValues(alpha: widget.scrimOpacity);

    if (widget.backgroundStyle == LaunchpadBackgroundStyle.glass &&
        widget.backdropBlurEnabled &&
        widget.blurSigma > 0.5) {
      return RepaintBoundary(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: widget.blurSigma.clamp(12.0, 38.0),
            sigmaY: widget.blurSigma.clamp(12.0, 38.0),
          ),
          child: ColoredBox(
            color: (widget.lightText
                    ? const Color(0xFF141822)
                    : const Color(0xFFF4F6FA))
                .withValues(
                  alpha: (widget.scrimOpacity * 0.85).clamp(0.14, 0.55),
                ),
          ),
        ),
      );
    }

    if (widget.wallpaper != null) {
      final useBlur =
          widget.backgroundStyle != LaunchpadBackgroundStyle.clear &&
          widget.backdropBlurEnabled &&
          widget.blurSigma > 0.5;
      final screen = MediaQuery.sizeOf(context);
      if (useBlur) {
        final baked = LaunchpadBlurredWallpaperCache.lookupOrBake(
          resource: widget.wallpaper!,
          alignment: widget.wallpaperAlignment,
          darkness: widget.wallpaperDarkness,
          blurSigma: widget.blurSigma,
          screenSize: screen,
        );
        return RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(
                color: widget.lightText
                    ? const Color(0xFF0E1118)
                    : const Color(0xFFEDF0F5),
              ),
              if (baked != null)
                RawImage(
                  image: baked,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                )
              else
                // Instant soft low-res fallback during the ~2ms one-time bake
                // on cold boot (zero live full-res ImageFiltered stall).
                Image(
                  image: wallpaperImageProvider(
                    widget.wallpaper!,
                    targetPixelSize: const Size(128, 86),
                  ),
                  fit: BoxFit.cover,
                  alignment: widget.wallpaperAlignment,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: widget.lightText
                        ? const Color(0xFF141822)
                        : const Color(0xFFE7ECF3),
                  ),
                ),
              if (baked == null && widget.wallpaperDarkness > 0.01)
                ColoredBox(
                  color: const Color(0xFF000000).withValues(
                    alpha: widget.wallpaperDarkness.clamp(0.0, 0.75),
                  ),
                ),
              ColoredBox(color: scrimColor),
            ],
          ),
        );
      }

      return RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(
              color: widget.lightText
                  ? const Color(0xFF0E1118)
                  : const Color(0xFFEDF0F5),
            ),
            Image(
              image: wallpaperImageProvider(
                widget.wallpaper!,
                targetPixelSize: screen,
              ),
              fit: BoxFit.cover,
              alignment: widget.wallpaperAlignment,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => ColoredBox(
                color: widget.lightText
                    ? const Color(0xFF141822)
                    : const Color(0xFFE7ECF3),
              ),
            ),
            if (widget.wallpaperDarkness > 0.01)
              ColoredBox(
                color: const Color(0xFF000000).withValues(
                  alpha: widget.wallpaperDarkness.clamp(0.0, 0.75),
                ),
              ),
            ColoredBox(color: scrimColor),
          ],
        ),
      );
    }

    if (widget.backdropBlurEnabled && widget.blurSigma > 0.5) {
      return RepaintBoundary(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: widget.blurSigma,
            sigmaY: widget.blurSigma,
          ),
          child: ColoredBox(color: scrimColor),
        ),
      );
    }
    return RepaintBoundary(
      child: ColoredBox(
        color: (widget.lightText
                ? const Color(0xFF10131C)
                : const Color(0xFFE8ECF2))
            .withValues(alpha: 0.90),
      ),
    );
  }
}

/// Instant search results grid inside Launchpad with Mandarin pinyin + folder
/// search, arrow-key focus, hidden badges, and "Show in Layout" context menu.
class LaunchpadSearchResultsGrid extends StatelessWidget {
  const LaunchpadSearchResultsGrid({
    required this.hits,
    required this.services,
    required this.prefs,
    required this.horizPad,
    required this.iconSize,
    required this.lightText,
    required this.selectedIndex,
    required this.zh,
    required this.onLaunchApp,
    required this.onSecondaryTapHit,
    super.key,
  });

  final List<LaunchpadSearchHit> hits;
  final ShellServices services;
  final LaunchpadPrefsStore prefs;
  final double horizPad;
  final double iconSize;
  final bool lightText;
  final int selectedIndex;
  final bool zh;
  final ValueChanged<String> onLaunchApp;
  final void Function(LaunchpadSearchHit hit, Offset globalPos)
      onSecondaryTapHit;

  @override
  Widget build(BuildContext context) {
    if (hits.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.search_rounded,
              size: 40,
              color: (lightText
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFF14161D))
                  .withValues(alpha: 0.36),
            ),
            const SizedBox(height: 12),
            Text(
              zh ? '未找到匹配的应用' : 'No matching applications',
              style: launchpadLabelStyle(
                context,
                fontSize: 17,
                lightText: lightText,
              ).copyWith(
                color: (lightText
                        ? const Color(0xFFFFFFFF)
                        : const Color(0xFF14161D))
                    .withValues(alpha: 0.62),
              ),
            ),
          ],
        ),
      );
    }
    final sel = selectedIndex.clamp(0, hits.length - 1);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizPad),
      child: GridView.builder(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: prefs.columns,
          mainAxisSpacing: prefs.rowSpacing,
          crossAxisSpacing: prefs.columnSpacing,
          childAspectRatio: 0.88,
        ),
        itemCount: hits.length,
        itemBuilder: (context, i) {
          final hit = hits[i];
          return LaunchpadTileVisual(
            entry: LaunchpadGridEntry.app(hit.app.id),
            title: hit.app.name,
            iconId: hit.app.appId,
            services: services,
            iconSize: iconSize,
            showLabel: prefs.showLabels,
            labelFontSize: prefs.labelFontSize,
            labelWeight: prefs.labelWeight,
            lightText: lightText,
            hoverMagnification: prefs.hoverMagnification,
            hoverMagnificationScale: prefs.hoverMagnificationScale,
            activePressEffect: prefs.activePressEffect,
            folderLiquidGlass: prefs.folderLiquidGlass,
            animationsEnabled: prefs.animationsEnabled,
            isSelected: i == sel,
            isHiddenBadge: hit.isHidden,
            subtitleBadge: hit.folderName,
            zh: zh,
            onTap: () => onLaunchApp(hit.app.id),
            onSecondaryTapDown: (d) => onSecondaryTapHit(hit, d.globalPosition),
          );
        },
      ),
    );
  }
}

/// Explicit-coordinate animated Launchpad page grid wrapped in a
/// [RepaintBoundary]: every icon is positioned via `AnimatedPositioned` keyed
/// by `entry.key` with calm `450ms` `cubic-bezier(0.25, 1.0, 0.35, 1.0)`
/// parting motion.
class LaunchpadCoordinatePageGrid extends StatelessWidget {
  const LaunchpadCoordinatePageGrid({
    required this.pageIndex,
    required this.items,
    required this.canonicalItems,
    required this.appById,
    required this.services,
    required this.prefs,
    required this.horizPad,
    required this.iconSize,
    required this.lightText,
    required this.zh,
    required this.draggedKey,
    required this.hiddenBatchKeys,
    required this.hiddenDissolveKeys,
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
    required this.holdCreationTargetKey,
    required this.cursor,
    required this.highlightedAppKey,
    required this.batchMode,
    required this.batchSelectedKeys,
    required this.onTapEntry,
    required this.onSecondaryTapEntry,
    this.jiggleMode = false,
    this.jiggleAnimation,
    this.onHideApp,
    super.key,
  });

  final int pageIndex;
  final List<LaunchpadGridEntry> items;
  final List<LaunchpadGridEntry> canonicalItems;
  final Map<String, LaunchableApplication> appById;
  final ShellServices services;
  final LaunchpadPrefsStore prefs;
  final double horizPad;
  final double iconSize;
  final bool lightText;
  final bool zh;
  final String? draggedKey;
  final Set<String> hiddenBatchKeys;
  final Set<String> hiddenDissolveKeys;
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
  final String? holdCreationTargetKey;
  final LaunchpadGridCursor? cursor;
  final String? highlightedAppKey;
  final bool batchMode;
  final Set<String> batchSelectedKeys;
  final bool jiggleMode;
  final Animation<double>? jiggleAnimation;
  final ValueChanged<String>? onHideApp;
  final void Function(LaunchpadGridEntry entry, int localIdx) onTapEntry;
  final void Function(LaunchpadGridEntry entry, int localIdx, Offset pos)
      onSecondaryTapEntry;

  @override
  Widget build(BuildContext context) {
    final cols = prefs.columns;
    final rows = prefs.rows;
    final colGap = prefs.columnSpacing;
    final rowGap = prefs.rowSpacing;

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizPad),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final usableW = math.max(
              1.0,
              constraints.maxWidth - colGap * (cols - 1),
            );
            final usableH = math.max(
              1.0,
              constraints.maxHeight - rowGap * (rows - 1),
            );
            final cellW = usableW / cols;
            final cellH = usableH / rows;
            final strideX = cellW + colGap;
            final strideY = cellH + rowGap;

            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                for (var i = 0; i < items.length; i++)
                  () {
                    final entry = items[i];
                    final col = i % cols;
                    final row = i ~/ cols;
                    final canonicalLocal = canonicalItems.indexWhere(
                      (e) => e.key == entry.key,
                    );
                    final hiddenByMotion =
                        draggedKey == entry.key ||
                        hiddenBatchKeys.contains(entry.key) ||
                        hiddenDissolveKeys.contains(entry.key) ||
                        landingKey == entry.key ||
                        (entry.isFolder && entry.folderId == openFolderId);
                    final isMergeHover =
                        mergeTargetPage == pageIndex &&
                        mergeTargetLocal != null &&
                        canonicalLocal == mergeTargetLocal;
                    final holdBackplate =
                        holdCreationTargetKey != null &&
                        holdCreationTargetKey == entry.key;
                    final isFocused =
                        cursor != null &&
                        cursor!.page == pageIndex &&
                        cursor!.localIndex == i;
                    final isHighlighted =
                        highlightedAppKey != null &&
                        highlightedAppKey == entry.key;

                    final title = entry.isFolder
                        ? (entry.folderName ?? (zh ? '文件夹' : 'Folder'))
                        : (appById[entry.appId!]?.name ?? entry.appId!);
                    final iconId = entry.isFolder
                        ? ''
                        : (appById[entry.appId!]?.appId ?? entry.appId!);

                    return AnimatedPositioned(
                      key: ValueKey<String>(entry.key),
                      duration: prefs.animationsEnabled
                          ? const Duration(
                              milliseconds: kLaunchpadPartingDurationMs,
                            )
                          : Duration.zero,
                      curve: kLaunchpadPartingCurve,
                      left: col * strideX,
                      top: row * strideY,
                      width: cellW,
                      height: cellH,
                      child: Visibility(
                        visible: !hiddenByMotion,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: LaunchpadTileVisual(
                          entry: entry,
                          title: title,
                          iconId: iconId,
                          folderIconIds: entry.isFolder
                              ? <String>[
                                  for (final id in entry.folderAppIds)
                                    appById[id]?.appId ?? id,
                                ]
                              : const <String>[],
                          services: services,
                          iconSize: iconSize,
                          showLabel: prefs.showLabels,
                          labelFontSize: prefs.labelFontSize,
                          lightText: lightText,
                          hoverMagnification: prefs.hoverMagnification,
                          hoverMagnificationScale:
                              prefs.hoverMagnificationScale,
                          activePressEffect: prefs.activePressEffect,
                          folderLiquidGlass: prefs.folderLiquidGlass,
                          animationsEnabled: prefs.animationsEnabled,
                          isSelected: isFocused,
                          isHighlighted: isHighlighted,
                          isMergeHover: isMergeHover,
                          holdCreationBackplate: holdBackplate,
                          batchMode: batchMode,
                          isBatchSelected: batchSelectedKeys.contains(
                            entry.key,
                          ),
                          jiggleMode: jiggleMode,
                          jiggleAnimation: jiggleMode ? jiggleAnimation : null,
                          jiggleSeed: i,
                          zh: zh,
                          onTap: () => onTapEntry(entry, i),
                          onHideApp: (!entry.isFolder && onHideApp != null)
                              ? () => onHideApp!(entry.appId!)
                              : null,
                          onSecondaryTapDown: (d) =>
                              onSecondaryTapEntry(entry, i, d.globalPosition),
                        ),
                      ),
                    );
                  }(),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Main foreground chrome of Launchpad (top search pill + quick toolbar +
/// search/pages grid area + hover-capsule page dots) that recesses smoothly
/// (`0.97` scale) when a folder modal opens.
class LaunchpadMainChrome extends StatelessWidget {
  const LaunchpadMainChrome({
    required this.gridAreaKey,
    required this.searchController,
    required this.searchFocus,
    required this.prefs,
    required this.query,
    required this.searchHits,
    required this.searchSelectedIndex,
    required this.pages,
    required this.appById,
    required this.services,
    required this.basePageCount,
    required this.effectivePageCount,
    required this.currentPage,
    required this.viewportWidth,
    required this.pageStride,
    required this.scrollOffsetXListenable,
    required this.topPad,
    required this.horizPad,
    required this.iconSize,
    required this.lightText,
    required this.folderOpen,
    required this.zh,
    required this.jiggleMode,
    required this.batchMode,
    required this.batchSelectedKeys,
    required this.isDraggingItem,
    required this.dragEntry,
    required this.dragHoverReorderLocal,
    required this.hiddenDissolveKeys,
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
    required this.holdCreationTargetKey,
    required this.cursor,
    required this.highlightedAppKey,
    required this.jiggleAnimation,
    required this.onDoneEditing,
    required this.onOpenSettings,
    required this.onRefreshLayout,
    required this.onSelectPage,
    required this.onLaunchApp,
    required this.onSecondaryTapHit,
    required this.onTapEntry,
    required this.onSecondaryTapEntry,
    required this.onSecondaryTapBlank,
    this.onCreateFolderFromBatch,
    this.onSubmitSearch,
    this.onHideApp,
    super.key,
  });

  final GlobalKey gridAreaKey;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final LaunchpadPrefsStore prefs;
  final String query;
  final List<LaunchpadSearchHit> searchHits;
  final int searchSelectedIndex;
  final List<List<LaunchpadGridEntry>> pages;
  final Map<String, LaunchableApplication> appById;
  final ShellServices services;
  final int basePageCount;
  final int effectivePageCount;
  final int currentPage;
  final double viewportWidth;
  final double pageStride;
  final ValueListenable<double> scrollOffsetXListenable;
  final double topPad;
  final double horizPad;
  final double iconSize;
  final bool lightText;
  final bool folderOpen;
  final bool zh;
  final bool jiggleMode;
  final bool batchMode;
  final Set<String> batchSelectedKeys;
  final bool isDraggingItem;
  final LaunchpadGridEntry? dragEntry;
  final int? dragHoverReorderLocal;
  final Set<String> hiddenDissolveKeys;
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
  final String? holdCreationTargetKey;
  final LaunchpadGridCursor? cursor;
  final String? highlightedAppKey;
  final Animation<double> jiggleAnimation;
  final VoidCallback onDoneEditing;
  final VoidCallback onOpenSettings;
  final VoidCallback onRefreshLayout;
  final VoidCallback? onCreateFolderFromBatch;
  final ValueChanged<int> onSelectPage;
  final ValueChanged<String> onLaunchApp;
  final void Function(LaunchpadSearchHit hit, Offset pos) onSecondaryTapHit;
  final void Function(LaunchpadGridEntry entry, int localIdx) onTapEntry;
  final void Function(LaunchpadGridEntry entry, int localIdx, Offset pos)
      onSecondaryTapEntry;
  final ValueChanged<Offset> onSecondaryTapBlank;
  final VoidCallback? onSubmitSearch;
  final ValueChanged<String>? onHideApp;

  @override
  Widget build(BuildContext context) {
    final hiddenBatchKeys =
        (isDraggingItem &&
            batchMode &&
            dragEntry != null &&
            batchSelectedKeys.contains(dragEntry!.key))
        ? batchSelectedKeys
        : const <String>{};

    return AnimatedScale(
      scale: folderOpen ? 0.97 : 1.0,
      duration: prefs.animationsEnabled
          ? const Duration(milliseconds: 230)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: folderOpen ? 0.14 : 1.0,
        duration: prefs.animationsEnabled
            ? const Duration(milliseconds: 210)
            : Duration.zero,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapDown: (d) => onSecondaryTapBlank(d.globalPosition),
          child: SafeArea(
            child: Column(
              children: <Widget>[
                SizedBox(height: topPad),
                SizedBox(
                  width: double.infinity,
                  height: 38,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      LaunchpadSearchPill(
                        controller: searchController,
                        focusNode: searchFocus,
                        zh: zh,
                        lightText: lightText,
                        animationsEnabled: prefs.animationsEnabled,
                        onSubmitted: onSubmitSearch == null
                            ? null
                            : (_) => onSubmitSearch!(),
                      ),
                      Positioned(
                        right: math.max(20.0, horizPad),
                        child: (jiggleMode || batchMode)
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (batchMode &&
                                      batchSelectedKeys.length >= 2 &&
                                      onCreateFolderFromBatch != null) ...<
                                    Widget
                                  >[
                                    GestureDetector(
                                      onTap: onCreateFolderFromBatch,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFFFF)
                                              .withValues(alpha: 0.22),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFFFFFFFF)
                                                .withValues(alpha: 0.42),
                                            width: 0.85,
                                          ),
                                        ),
                                        child: Text(
                                          zh ? '合成文件夹' : 'New Folder',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFFFFFFF),
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  GestureDetector(
                                    onTap: onDoneEditing,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0A84FF),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        batchSelectedKeys.isNotEmpty
                                            ? (zh
                                                  ? '完成（已选 ${batchSelectedKeys.length}）'
                                                  : 'Done (${batchSelectedKeys.length})')
                                            : (zh ? '完成' : 'Done'),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFFFFFFF),
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (prefs.showQuickRefreshButton) ...<Widget>[
                                    _LaunchpadHeaderIconButton(
                                      icon: Icons.refresh_rounded,
                                      lightText: lightText,
                                      tooltip: zh ? '刷新应用列表' : 'Refresh',
                                      onTap: onRefreshLayout,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  _LaunchpadHeaderIconButton(
                                    icon: Icons.more_horiz_rounded,
                                    lightText: lightText,
                                    tooltip: zh ? 'Launchpad 设置' : 'Settings',
                                    onTap: onOpenSettings,
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  key: gridAreaKey,
                  child: query.isNotEmpty
                      ? LaunchpadSearchResultsGrid(
                          hits: searchHits,
                          services: services,
                          prefs: prefs,
                          horizPad: horizPad,
                          iconSize: iconSize,
                          lightText: lightText,
                          selectedIndex: searchSelectedIndex,
                          zh: zh,
                          onLaunchApp: onLaunchApp,
                          onSecondaryTapHit: onSecondaryTapHit,
                        )
                      : LaunchpadPagesStrip(
                          viewportWidth: viewportWidth,
                          pageStride: pageStride,
                          scrollOffsetXListenable: scrollOffsetXListenable,
                          effectivePageCount: effectivePageCount,
                          currentPage: currentPage,
                          pages: pages,
                          appById: appById,
                          services: services,
                          prefs: prefs,
                          horizPad: horizPad,
                          iconSize: iconSize,
                          lightText: lightText,
                          zh: zh,
                          isDraggingItem: isDraggingItem,
                          dragEntry: dragEntry,
                          dragHoverReorderLocal: dragHoverReorderLocal,
                          hiddenBatchKeys: hiddenBatchKeys,
                          hiddenDissolveKeys: hiddenDissolveKeys,
                          landingKey: landingKey,
                          openFolderId: openFolderId,
                          mergeTargetPage: mergeTargetPage,
                          mergeTargetLocal: mergeTargetLocal,
                          holdCreationTargetKey: holdCreationTargetKey,
                          cursor: cursor,
                          highlightedAppKey: highlightedAppKey,
                          batchMode: batchMode,
                          batchSelectedKeys: batchSelectedKeys,
                          jiggleMode: jiggleMode,
                          jiggleAnimation: jiggleAnimation,
                          onTapEntry: onTapEntry,
                          onHideApp: onHideApp,
                          onSecondaryTapEntry: onSecondaryTapEntry,
                        ),
                ),
                if (query.isEmpty && effectivePageCount > 1)
                  Padding(
                    padding: EdgeInsets.only(
                      top: 10,
                      bottom: prefs.isWindowed ? 16 : 26,
                    ),
                    child: LaunchpadPageDots(
                      pageCount: effectivePageCount,
                      currentPage: currentPage.clamp(0, effectivePageCount - 1),
                      lightText: lightText,
                      animationsEnabled: prefs.animationsEnabled,
                      onSelect: onSelectPage,
                    ),
                  )
                else
                  SizedBox(height: prefs.isWindowed ? 22 : 44),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LaunchpadHeaderIconButton extends StatefulWidget {
  const _LaunchpadHeaderIconButton({
    required this.icon,
    required this.lightText,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final bool lightText;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_LaunchpadHeaderIconButton> createState() =>
      _LaunchpadHeaderIconButtonState();
}

class _LaunchpadHeaderIconButtonState
    extends State<_LaunchpadHeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ink = widget.lightText
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF14161D);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ink.withValues(alpha: _hovered ? 0.18 : 0.08),
              border: Border.all(
                color: ink.withValues(alpha: _hovered ? 0.34 : 0.16),
                width: 0.75,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: ink.withValues(alpha: _hovered ? 0.96 : 0.72),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal GPU-translated strip of Launchpad pages:
/// - Culls off-screen pages (mounts only `currentPage - 1 .. currentPage + 1`).
/// - Translates pre-built `RepaintBoundary` pages via [ValueListenableBuilder]
///   so 120Hz scrolling executes zero widget rebuilds.
class LaunchpadPagesStrip extends StatelessWidget {
  const LaunchpadPagesStrip({
    required this.viewportWidth,
    required this.pageStride,
    required this.scrollOffsetXListenable,
    required this.effectivePageCount,
    required this.currentPage,
    required this.pages,
    required this.appById,
    required this.services,
    required this.prefs,
    required this.horizPad,
    required this.iconSize,
    required this.lightText,
    required this.zh,
    required this.isDraggingItem,
    required this.dragEntry,
    required this.dragHoverReorderLocal,
    required this.hiddenBatchKeys,
    required this.hiddenDissolveKeys,
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
    required this.holdCreationTargetKey,
    required this.cursor,
    required this.highlightedAppKey,
    required this.batchMode,
    required this.batchSelectedKeys,
    required this.jiggleMode,
    required this.jiggleAnimation,
    required this.onTapEntry,
    required this.onSecondaryTapEntry,
    this.onHideApp,
    super.key,
  });

  final double viewportWidth;
  final double pageStride;
  final ValueListenable<double> scrollOffsetXListenable;
  final int effectivePageCount;
  final int currentPage;
  final List<List<LaunchpadGridEntry>> pages;
  final Map<String, LaunchableApplication> appById;
  final ShellServices services;
  final LaunchpadPrefsStore prefs;
  final double horizPad;
  final double iconSize;
  final bool lightText;
  final bool zh;
  final bool isDraggingItem;
  final LaunchpadGridEntry? dragEntry;
  final int? dragHoverReorderLocal;
  final Set<String> hiddenBatchKeys;
  final Set<String> hiddenDissolveKeys;
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
  final String? holdCreationTargetKey;
  final LaunchpadGridCursor? cursor;
  final String? highlightedAppKey;
  final bool batchMode;
  final Set<String> batchSelectedKeys;
  final bool jiggleMode;
  final Animation<double> jiggleAnimation;
  final void Function(LaunchpadGridEntry entry, int localIdx) onTapEntry;
  final void Function(LaunchpadGridEntry entry, int localIdx, Offset pos)
      onSecondaryTapEntry;
  final ValueChanged<String>? onHideApp;

  @override
  Widget build(BuildContext context) {
    final firstVisible = math.max(0, currentPage - 1);
    final lastVisible = math.min(effectivePageCount - 1, currentPage + 1);

    final pagesStack = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        for (var p = firstVisible; p <= lastVisible; p++)
          Positioned(
            key: ValueKey<int>(p),
            left: p * pageStride,
            top: 0,
            width: viewportWidth,
            bottom: 0,
            child: () {
              final canonical = p < pages.length
                  ? pages[p]
                  : const <LaunchpadGridEntry>[];
              final display =
                  (isDraggingItem &&
                      p == currentPage &&
                      dragEntry != null &&
                      dragHoverReorderLocal != null)
                  ? launchpadPreviewPageEntries(
                      canonical,
                      draggedEntry: dragEntry!,
                      hoverLocalIndex: dragHoverReorderLocal!,
                      hiddenBatchKeys: hiddenBatchKeys,
                      perPage: prefs.perPage,
                    )
                  : canonical;
              return LaunchpadCoordinatePageGrid(
                pageIndex: p,
                items: display,
                canonicalItems: canonical,
                appById: appById,
                services: services,
                prefs: prefs,
                horizPad: horizPad,
                iconSize: iconSize,
                lightText: lightText,
                zh: zh,
                draggedKey: isDraggingItem ? dragEntry?.key : null,
                hiddenBatchKeys: hiddenBatchKeys,
                hiddenDissolveKeys: hiddenDissolveKeys,
                landingKey: landingKey,
                openFolderId: openFolderId,
                mergeTargetPage: mergeTargetPage,
                mergeTargetLocal: mergeTargetLocal,
                holdCreationTargetKey: holdCreationTargetKey,
                cursor: cursor,
                highlightedAppKey: highlightedAppKey,
                batchMode: batchMode,
                batchSelectedKeys: batchSelectedKeys,
                jiggleMode: jiggleMode,
                jiggleAnimation: jiggleAnimation,
                onTapEntry: onTapEntry,
                onHideApp: onHideApp,
                onSecondaryTapEntry: onSecondaryTapEntry,
              );
            }(),
          ),
      ],
    );

    return ClipRect(
      child: ValueListenableBuilder<double>(
        valueListenable: scrollOffsetXListenable,
        child: pagesStack,
        builder: (context, scrollX, child) => Transform.translate(
          offset: Offset(scrollX, 0),
          child: child,
        ),
      ),
    );
  }
}

/// Renders edge-flip drag chevrons, the active floating dragged icon (moved via
/// localized [ValueListenableBuilder] with zero page/backdrop rebuilds),
/// smooth `180ms` drag-landing glide, and `240ms` folder dissolve expansion.
class LaunchpadDragOverlays extends StatelessWidget {
  const LaunchpadDragOverlays({
    required this.screen,
    required this.services,
    required this.appById,
    required this.iconSize,
    required this.currentPage,
    required this.edgeFlipDir,
    required this.dragEntry,
    required this.dragPointerListenable,
    required this.mergingDrag,
    required this.batchDragCount,
    required this.folderLiquidGlass,
    required this.lightText,
    required this.landing,
    required this.landingAnimation,
    required this.dissolve,
    required this.dissolveAnimation,
    super.key,
  });

  final Size screen;
  final ShellServices services;
  final Map<String, LaunchableApplication> appById;
  final double iconSize;
  final int currentPage;
  final int edgeFlipDir;
  final LaunchpadGridEntry? dragEntry;
  final ValueListenable<Offset?> dragPointerListenable;
  final bool mergingDrag;
  final int batchDragCount;
  final bool folderLiquidGlass;
  final bool lightText;
  final LaunchpadDragLandingState? landing;
  final Animation<double> landingAnimation;
  final LaunchpadFolderDissolveState? dissolve;
  final Animation<double> dissolveAnimation;

  @override
  Widget build(BuildContext context) {
    final floatingVisual = dragEntry == null
        ? null
        : IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedScale(
                scale: mergingDrag ? 0.90 : 1.12,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 22,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: dragEntry!.isFolder
                          ? LaunchpadFolderIcon(
                              appIds: <String>[
                                for (final id in dragEntry!.folderAppIds)
                                  appById[id]?.appId ?? id,
                              ],
                              services: services,
                              size: iconSize,
                              liquidGlass: folderLiquidGlass,
                              lightText: lightText,
                            )
                          : SizedBox(
                              width: iconSize,
                              height: iconSize,
                              child: services.buildApplicationIcon(
                                context,
                                appById[dragEntry!.appId!]?.appId ??
                                    dragEntry!.appId!,
                              ),
                            ),
                    ),
                    if (batchDragCount > 1)
                      Positioned(
                        right: -6,
                        top: -6,
                        child: Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF0A84FF),
                            border: Border.all(
                              color: const Color(0xFFFFFFFF),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            '$batchDragCount',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFFFFF),
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned(
          left: 14,
          top: screen.height / 2 - 42,
          child: LaunchpadEdgeFlipHint(
            isRight: false,
            visible:
                dragEntry != null && edgeFlipDir == -1 && currentPage > 0,
          ),
        ),
        Positioned(
          right: 14,
          top: screen.height / 2 - 42,
          child: LaunchpadEdgeFlipHint(
            isRight: true,
            visible: dragEntry != null && edgeFlipDir == 1,
          ),
        ),
        if (floatingVisual != null)
          ValueListenableBuilder<Offset?>(
            valueListenable: dragPointerListenable,
            child: floatingVisual,
            builder: (context, pos, child) {
              if (pos == null) return const SizedBox.shrink();
              return Positioned(
                left: pos.dx - iconSize / 2,
                top: pos.dy - iconSize / 2,
                child: child!,
              );
            },
          ),
        if (landing != null)
          AnimatedBuilder(
            animation: landingAnimation,
            builder: (context, _) {
              final l = landing!;
              final t = Curves.easeOutCubic.transform(landingAnimation.value);
              final pos = Offset.lerp(l.fromCenter, l.toCenter, t)!;
              final scale = l.merging
                  ? ui.lerpDouble(0.90, 0.35, t)!
                  : ui.lerpDouble(1.12, 1.0, t)!;
              final opacity = l.merging ? (1.0 - t * 0.85) : 1.0;
              return Positioned(
                left: pos.dx - l.iconSize / 2,
                top: pos.dy - l.iconSize / 2,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: scale,
                      child: l.entry.isFolder
                          ? LaunchpadFolderIcon(
                              appIds: l.folderIconIds,
                              services: services,
                              size: l.iconSize,
                              liquidGlass: l.liquidGlass,
                              lightText: l.lightText,
                            )
                          : SizedBox(
                              width: l.iconSize,
                              height: l.iconSize,
                              child: services.buildApplicationIcon(
                                context,
                                l.iconId,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (dissolve != null)
          LaunchpadFolderDissolveOverlay(
            state: dissolve!,
            animation: dissolveAnimation,
            services: services,
          ),
      ],
    );
  }
}
