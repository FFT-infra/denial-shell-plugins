import 'dart:math' as math;

import 'launchpad_model.dart';
import 'launchpad_prefs.dart';

/// Result of committing a Launchpad drag operation (reorder, cross-page move,
/// batch move, folder merge, or continuous folder drag-out handoff).
class LaunchpadDropCommitResult {
  const LaunchpadDropCommitResult({this.dest, this.merging = false});

  final ({int page, int local})? dest;
  final bool merging;
}

/// Executes the store mutation for a completed Launchpad drag operation.
LaunchpadDropCommitResult commitLaunchpadDragDrop({
  required LaunchpadLayoutStore store,
  required LaunchpadGridEntry entry,
  required int currentPage,
  required int currentPageLength,
  required int perPage,
  required bool zh,
  int? fromPage,
  int? fromLocal,
  String? handoffFolderId,
  int? mergePage,
  int? mergeLocal,
  int? reorderLocal,
  bool isBatchDrag = false,
  List<String> batchKeys = const <String>[],
  List<String> batchAppIds = const <String>[],
}) {
  if (handoffFolderId != null && !entry.isFolder) {
    if (mergePage != null && mergeLocal != null) {
      store.extractAppFromFolderToSlot(
        handoffFolderId,
        entry.appId!,
        targetPage: currentPage,
        targetLocal: 0,
        perPage: perPage,
      );
      final fid = store.mergeAppsIntoSlot(
        draggedAppIds: <String>[entry.appId!],
        targetPage: mergePage,
        targetLocal: mergeLocal,
        defaultName: zh ? '新建文件夹' : 'New Folder',
      );
      if (fid != null) {
        return LaunchpadDropCommitResult(
          dest: (page: mergePage, local: mergeLocal),
          merging: true,
        );
      }
      return const LaunchpadDropCommitResult();
    }
    return LaunchpadDropCommitResult(
      dest: store.extractAppFromFolderToSlot(
        handoffFolderId,
        entry.appId!,
        targetPage: currentPage,
        targetLocal: reorderLocal ?? currentPageLength,
        perPage: perPage,
      ),
    );
  }

  if (mergePage != null && mergeLocal != null && batchAppIds.isNotEmpty) {
    final fid = store.mergeAppsIntoSlot(
      draggedAppIds: batchAppIds,
      targetPage: mergePage,
      targetLocal: mergeLocal,
      defaultName: zh ? '新建文件夹' : 'New Folder',
    );
    if (fid != null) {
      return LaunchpadDropCommitResult(
        dest: (page: mergePage, local: mergeLocal),
        merging: true,
      );
    }
    return const LaunchpadDropCommitResult();
  }

  if (isBatchDrag) {
    return LaunchpadDropCommitResult(
      dest: store.moveBatchToSlot(
        itemKeys: batchKeys,
        toPage: currentPage,
        toLocal: reorderLocal ?? 0,
        perPage: perPage,
      ),
    );
  }

  if (fromPage != null && fromLocal != null) {
    final targetLocal = reorderLocal ?? currentPageLength;
    if (currentPage != fromPage || targetLocal != fromLocal) {
      return LaunchpadDropCommitResult(
        dest: store.moveItemToSlot(
          fromPage: fromPage,
          fromLocal: fromLocal,
          toPage: currentPage,
          toLocal: targetLocal,
          perPage: perPage,
        ),
      );
    }
    return LaunchpadDropCommitResult(dest: (page: fromPage, local: fromLocal));
  }

  return const LaunchpadDropCommitResult();
}

/// Classic macOS Launchpad page-to-page gap (matching `LaunchNext/GridConfig`).
const double kLaunchpadPageSpacing = 72.0;

/// Classic macOS rubber-band overscroll resistance curve (exact port of
/// `LaunchNext/CAGridView+Input.swift` `rubberBand(_:limit:)`).
double launchpadRubberBand(double overscroll, {required double limit}) {
  if (limit <= 0 || overscroll == 0) return 0;
  final absVal = overscroll.abs();
  final damped = (1.0 - (1.0 / ((absVal * 0.55 / limit) + 1.0))) * limit;
  return overscroll.isNegative ? -damped : damped;
}

/// Computes the generous 1:1 macOS Sequoia icon size from screen & grid
/// geometry (synthesizing `LaunchyLayoutMetrics.swift` and `LaunchNext`).
double computeLaunchpadIconSize({
  required double screenWidth,
  required double screenHeight,
  required int columns,
  required int rows,
  required double iconScale,
  required double horizPad,
  required double topPad,
}) {
  final gridW = math.max(1.0, screenWidth - horizPad * 2);
  final gridH = math.max(1.0, screenHeight - topPad - 132.0);
  final cellW = gridW / math.max(1, columns);
  final cellH = gridH / math.max(1, rows);
  final raw = math.min(cellW * 0.58, cellH * 0.54).clamp(62.0, 108.0);
  return (raw * iconScale).clamp(48.0, 128.0);
}

/// Computes a cell's global `Rect` (left, top, width, height) inside a grid
/// area for [localIndex].
({double left, double top, double width, double height}) launchpadCellBounds({
  required double areaLeft,
  required double areaTop,
  required double areaWidth,
  required double areaHeight,
  required double horizPad,
  required int columns,
  required int rows,
  required int localIndex,
}) {
  final innerW = math.max(1.0, areaWidth - horizPad * 2);
  final cellW = innerW / math.max(1, columns);
  final cellH = areaHeight / math.max(1, rows);
  return (
    left: areaLeft + horizPad + (localIndex % columns) * cellW,
    top: areaTop + (localIndex ~/ columns) * cellH,
    width: cellW,
    height: cellH,
  );
}

/// Hit-tests a pointer `(posX, posY)` against a Launchpad grid area, returning
/// `(localIndex, inMergeBox)` or `null` when outside horizontal margins.
({int local, bool inMergeBox})? launchpadHitTestSlot({
  required double posX,
  required double posY,
  required double areaLeft,
  required double areaTop,
  required double areaWidth,
  required double areaHeight,
  required double horizPad,
  required double iconSize,
  required int columns,
  required int rows,
}) {
  if (posX < areaLeft ||
      posX > areaLeft + areaWidth ||
      posY < areaTop ||
      posY > areaTop + areaHeight) {
    return null;
  }
  final innerW = math.max(1.0, areaWidth - horizPad * 2);
  final relX = posX - (areaLeft + horizPad);
  final relY = posY - areaTop;
  if (relX < 0 || relX > innerW) return null;
  final cellW = innerW / math.max(1, columns);
  final cellH = areaHeight / math.max(1, rows);
  final col = (relX / cellW).floor().clamp(0, columns - 1);
  final row = (relY / cellH).floor().clamp(0, rows - 1);
  final inMergeBox =
      (relX - (col + 0.5) * cellW).abs() < iconSize * 0.44 &&
      (relY - ((row + 0.5) * cellH - 8)).abs() < iconSize * 0.44;
  return (local: row * columns + col, inMergeBox: inMergeBox);
}

/// Evaluates whether Launchpad labels should use light (white) or dark ink
/// based on [mode], sampled wallpaper RGB (`0..1`), wallpaper [darkness], and
/// Launchpad [scrimOpacity] (matching `LaunchNext/BackgroundLabelContrast.swift`).
bool resolveLaunchpadLightText({
  required LaunchpadContrastMode mode,
  required double scrimOpacity,
  double? sampledRed,
  double? sampledGreen,
  double? sampledBlue,
  double wallpaperDarkness = 0.0,
}) {
  switch (mode) {
    case LaunchpadContrastMode.lightText:
      return true;
    case LaunchpadContrastMode.darkText:
      return false;
    case LaunchpadContrastMode.auto:
      if (sampledRed == null || sampledGreen == null || sampledBlue == null) {
        return true;
      }
      double linearize(double c) =>
          c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
      final darkMul = (1.0 - wallpaperDarkness.clamp(0.0, 0.85));
      final r = (sampledRed * darkMul).clamp(0.0, 1.0);
      final g = (sampledGreen * darkMul).clamp(0.0, 1.0);
      final b = (sampledBlue * darkMul).clamp(0.0, 1.0);
      final baseLuma =
          0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b);
      // Only switch to dark labels when the wallpaper is unmistakably bright
      // AND the user chose a light/low scrim.
      return !(baseLuma > 0.64 && scrimOpacity < 0.24);
  }
}
