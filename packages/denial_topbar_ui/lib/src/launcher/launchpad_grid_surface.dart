import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/wallpaper.dart'
    show WallpaperResource, WallpaperSpanAlignment, wallpaperImageProvider;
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
    // `BarWallpaperStripCache.sampleFor` already applies `wp.darkness`.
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
/// merging into a folder (1:1 `LaunchNext/CAGridView+DragLanding.swift`).
class LaunchpadDragLandingState {
  const LaunchpadDragLandingState({
    required this.entry,
    required this.iconId,
    required this.folderIconIds,
    required this.fromCenter,
    required this.toCenter,
    required this.iconSize,
    required this.merging,
  });

  final LaunchpadGridEntry entry;
  final String iconId;
  final List<String> folderIconIds;
  final Offset fromCenter;
  final Offset toCenter;
  final double iconSize;
  final bool merging;
}

/// 1:1 macOS Sequoia pure-wallpaper Gaussian blur backdrop:
/// Renders ONLY the desktop wallpaper image with Gaussian blur (zero ghosting
/// of Top Bar text, desktop widgets, or underlying open windows — matching
/// `LaunchNext/BackgroundImageController.swift`).
class LaunchpadBackdropLayer extends StatelessWidget {
  const LaunchpadBackdropLayer({
    required this.wallpaper,
    required this.wallpaperAlignment,
    required this.wallpaperDarkness,
    required this.backdropBlurEnabled,
    required this.blurSigma,
    required this.scrimOpacity,
    required this.lightText,
    super.key,
  });

  final WallpaperResource? wallpaper;
  final Alignment wallpaperAlignment;
  final double wallpaperDarkness;
  final bool backdropBlurEnabled;
  final double blurSigma;
  final double scrimOpacity;
  final bool lightText;

  @override
  Widget build(BuildContext context) {
    final scrimColor = (lightText
            ? const Color(0xFF0A0D14)
            : const Color(0xFFF3F5FA))
        .withValues(alpha: scrimOpacity);

    if (wallpaper != null) {
      final decodeSize = blurSigma > 4.0
          ? const Size(960, 640)
          : MediaQuery.sizeOf(context);
      Widget wpImage = Image(
        image: wallpaperImageProvider(
          wallpaper!,
          targetPixelSize: decodeSize,
        ),
        fit: BoxFit.cover,
        alignment: wallpaperAlignment,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => ColoredBox(
          color: lightText ? const Color(0xFF141822) : const Color(0xFFE7ECF3),
        ),
      );
      if (backdropBlurEnabled && blurSigma > 0.5) {
        // Scale slightly inside ClipRect so Gaussian blur borders never vignette.
        wpImage = ClipRect(
          child: Transform.scale(
            scale: 1.08,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: blurSigma,
                sigmaY: blurSigma,
                tileMode: ui.TileMode.clamp,
              ),
              child: wpImage,
            ),
          ),
        );
      }
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(
            color: lightText ? const Color(0xFF0E1118) : const Color(0xFFEDF0F5),
          ),
          wpImage,
          if (wallpaperDarkness > 0.01)
            ColoredBox(
              color: const Color(0xFF000000).withValues(
                alpha: wallpaperDarkness.clamp(0.0, 0.75),
              ),
            ),
          ColoredBox(color: scrimColor),
        ],
      );
    }

    if (backdropBlurEnabled && blurSigma > 0.5) {
      return BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: ColoredBox(color: scrimColor),
      );
    }
    return ColoredBox(
      color: (lightText ? const Color(0xFF10131C) : const Color(0xFFE8ECF2))
          .withValues(alpha: 0.90),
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
        child: Text(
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
      );
    }
    final sel = selectedIndex.clamp(0, hits.length - 1);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizPad),
      child: GridView.builder(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: prefs.columns,
          mainAxisSpacing: 16,
          crossAxisSpacing: 12,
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
            lightText: lightText,
            hoverMagnification: prefs.hoverMagnification,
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

/// Explicit-coordinate animated Launchpad page grid: every icon is positioned
/// via `AnimatedPositioned` keyed by `entry.key` so live drag reordering,
/// folder creation/dissolve, and sorting slide icons smoothly in real time.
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
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
    required this.cursor,
    required this.highlightedAppKey,
    required this.batchMode,
    required this.batchSelectedKeys,
    required this.jigglePhase,
    required this.onTapEntry,
    required this.onSecondaryTapEntry,
    this.jiggleMode = false,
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
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
  final LaunchpadGridCursor? cursor;
  final String? highlightedAppKey;
  final bool batchMode;
  final Set<String> batchSelectedKeys;
  final double jigglePhase; // -1..1 when edit/jiggle mode active, else 0
  final bool jiggleMode;
  final ValueChanged<String>? onHideApp;
  final void Function(LaunchpadGridEntry entry, int localIdx) onTapEntry;
  final void Function(LaunchpadGridEntry entry, int localIdx, Offset pos)
      onSecondaryTapEntry;

  @override
  Widget build(BuildContext context) {
    final cols = prefs.columns;
    final rows = prefs.rows;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizPad),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cellW = constraints.maxWidth / cols;
          final cellH = constraints.maxHeight / rows;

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
                      landingKey == entry.key ||
                      (entry.isFolder && entry.folderId == openFolderId);
                  final isMergeHover =
                      mergeTargetPage == pageIndex &&
                      mergeTargetLocal != null &&
                      canonicalLocal == mergeTargetLocal;
                  final isFocused =
                      cursor != null &&
                      cursor!.page == pageIndex &&
                      cursor!.localIndex == i;
                  final isHighlighted =
                      highlightedAppKey != null &&
                      highlightedAppKey == entry.key;
                  final jiggle = jigglePhase == 0.0
                      ? 0.0
                      : (i.isEven ? 1.35 : -1.35) * jigglePhase;

                  final title = entry.isFolder
                      ? (entry.folderName ?? (zh ? '文件夹' : 'Folder'))
                      : (appById[entry.appId!]?.name ?? entry.appId!);
                  final iconId = entry.isFolder
                      ? ''
                      : (appById[entry.appId!]?.appId ?? entry.appId!);

                  return AnimatedPositioned(
                    key: ValueKey<String>(entry.key),
                    duration: prefs.animationsEnabled
                        ? const Duration(milliseconds: 220)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    left: col * cellW,
                    top: row * cellH,
                    width: cellW,
                    height: cellH,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 110),
                      opacity: hiddenByMotion ? 0.0 : 1.0,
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
                        animationsEnabled: prefs.animationsEnabled,
                        isSelected: isFocused,
                        isHighlighted: isHighlighted,
                        isMergeHover: isMergeHover,
                        batchMode: batchMode,
                        isBatchSelected: batchSelectedKeys.contains(entry.key),
                        jiggleMode: jiggleMode,
                        jiggleAngle: jiggle,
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
    );
  }
}

/// Main foreground chrome of Launchpad (top search pill + batch Done chip +
/// search/pages grid area + hover-capsule page dots) that recesses smoothly
/// when a folder modal opens.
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
    required this.scrollOffsetX,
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
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
    required this.cursor,
    required this.highlightedAppKey,
    required this.jiggleAnimation,
    required this.onDoneEditing,
    required this.onSelectPage,
    required this.onLaunchApp,
    required this.onSecondaryTapHit,
    required this.onTapEntry,
    required this.onSecondaryTapEntry,
    required this.onSecondaryTapBlank,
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
  final double scrollOffsetX;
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
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
  final LaunchpadGridCursor? cursor;
  final String? highlightedAppKey;
  final Animation<double> jiggleAnimation;
  final VoidCallback onDoneEditing;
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
      scale: folderOpen ? 0.965 : 1.0,
      duration: prefs.animationsEnabled
          ? const Duration(milliseconds: 230)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: folderOpen ? 0.28 : 1.0,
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
                  height: 36,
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
                      if (jiggleMode || batchMode)
                        Positioned(
                          right: horizPad,
                          child: GestureDetector(
                            onTap: onDoneEditing,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A84FF),
                                borderRadius: BorderRadius.circular(999),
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
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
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
                          scrollOffsetX: scrollOffsetX,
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
                          landingKey: landingKey,
                          openFolderId: openFolderId,
                          mergeTargetPage: mergeTargetPage,
                          mergeTargetLocal: mergeTargetLocal,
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
                    padding: const EdgeInsets.only(top: 10, bottom: 26),
                    child: LaunchpadPageDots(
                      pageCount: effectivePageCount,
                      currentPage: currentPage.clamp(0, effectivePageCount - 1),
                      lightText: lightText,
                      animationsEnabled: prefs.animationsEnabled,
                      onSelect: onSelectPage,
                    ),
                  )
                else
                  const SizedBox(height: 44),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal animated strip of Launchpad pages translated by [scrollOffsetX]
/// (zero PageView gesture arena conflict, 1:1 rubber-band follow).
class LaunchpadPagesStrip extends StatelessWidget {
  const LaunchpadPagesStrip({
    required this.viewportWidth,
    required this.pageStride,
    required this.scrollOffsetX,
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
    required this.landingKey,
    required this.openFolderId,
    required this.mergeTargetPage,
    required this.mergeTargetLocal,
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
  final double scrollOffsetX;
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
  final String? landingKey;
  final String? openFolderId;
  final int? mergeTargetPage;
  final int? mergeTargetLocal;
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
    return ClipRect(
      child: AnimatedBuilder(
        animation: jiggleAnimation,
        builder: (context, _) {
          final jiggleVal = jiggleMode ? (jiggleAnimation.value * 2.0 - 1.0) : 0.0;
          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (var p = 0; p < effectivePageCount; p++)
                Positioned(
                  left: scrollOffsetX + p * pageStride,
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
                      landingKey: landingKey,
                      openFolderId: openFolderId,
                      mergeTargetPage: mergeTargetPage,
                      mergeTargetLocal: mergeTargetLocal,
                      cursor: cursor,
                      highlightedAppKey: highlightedAppKey,
                      batchMode: batchMode,
                      batchSelectedKeys: batchSelectedKeys,
                      jiggleMode: jiggleMode,
                      jigglePhase: jiggleVal,
                      onTapEntry: onTapEntry,
                      onHideApp: onHideApp,
                      onSecondaryTapEntry: onSecondaryTapEntry,
                    );
                  }(),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Renders edge-flip drag chevrons, the active floating dragged icon (with
/// optional batch count badge), and the smooth drag-landing settle glide.
class LaunchpadDragOverlays extends StatelessWidget {
  const LaunchpadDragOverlays({
    required this.screen,
    required this.services,
    required this.appById,
    required this.iconSize,
    required this.currentPage,
    required this.edgeFlipDir,
    required this.dragEntry,
    required this.dragPointerGlobal,
    required this.mergingDrag,
    required this.batchDragCount,
    required this.landing,
    required this.landingAnimation,
    super.key,
  });

  final Size screen;
  final ShellServices services;
  final Map<String, LaunchableApplication> appById;
  final double iconSize;
  final int currentPage;
  final int edgeFlipDir;
  final LaunchpadGridEntry? dragEntry;
  final Offset? dragPointerGlobal;
  final bool mergingDrag;
  final int batchDragCount;
  final LaunchpadDragLandingState? landing;
  final Animation<double> landingAnimation;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned(
          left: 14,
          top: screen.height / 2 - 42,
          child: LaunchpadEdgeFlipHint(
            isRight: false,
            visible:
                dragPointerGlobal != null && edgeFlipDir == -1 && currentPage > 0,
          ),
        ),
        Positioned(
          right: 14,
          top: screen.height / 2 - 42,
          child: LaunchpadEdgeFlipHint(
            isRight: true,
            visible: dragPointerGlobal != null && edgeFlipDir == 1,
          ),
        ),
        if (dragEntry != null && dragPointerGlobal != null)
          Positioned(
            left: dragPointerGlobal!.dx - iconSize / 2,
            top: dragPointerGlobal!.dy - iconSize / 2,
            child: IgnorePointer(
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
      ],
    );
  }
}
