import 'dart:math' as math;

import 'launchpad_model.dart';
import 'launchpad_prefs.dart';

/// Standard macOS Launchpad timing & geometry constants (kept pure-Dart for
/// standalone unit testability across architectures).
const double kLaunchpadPageSpacing = 80.0;
const int kLaunchpadPartingDurationMs = 450;
const int kLaunchpadLandingDurationMs = 180;
const int kLaunchpadHoverUpdateDelayMs = 150;
const int kLaunchpadCreationHoldMs = 420;
const int kLaunchpadDissolveDurationMs = 240;
const int kLaunchpadPageSnapDurationMs = 360;
const int kLaunchpadEdgeFlipIntervalMs = 800;

/// Smooth underdamped spring curve matching native macOS page-snap feel
/// (`damping: 0.78`, `frequency: 1.4` yields ~2% calm overshoot).
double launchpadSpringEaseOut(
  double t, {
  double damping = 0.78,
  double frequency = 1.4,
}) {
  final clamped = t.clamp(0.0, 1.0);
  if (clamped == 0.0) return 0.0;
  if (clamped == 1.0) return 1.0;
  final z = damping.clamp(0.0, 1.0);
  final omega = 2.0 * math.pi * math.max(0.1, frequency);
  if (z >= 1.0) {
    return 1.0 - math.exp(-omega * clamped);
  }
  final root = math.sqrt(1.0 - z * z);
  final omegaD = omega * root;
  final expTerm = math.exp(-z * omega * clamped);
  final cosTerm = math.cos(omegaD * clamped);
  final sinTerm = math.sin(omegaD * clamped);
  final coeff = z / root;
  return 1.0 - expTerm * (cosTerm + coeff * sinTerm);
}

/// Exact 3x3 mini-icon layout inside a Launchpad folder plate (shared by the
/// rendered folder icon, merge landing target, and folder dissolve expansion).
class LaunchpadFolderPreviewMetrics {
  const LaunchpadFolderPreviewMetrics({
    required this.plateSide,
    required this.cornerRadius,
    required this.plateInset,
    required this.innerInset,
    required this.spacing,
    required this.tileSize,
    required this.gridOffset,
  });

  final double plateSide;
  final double cornerRadius;
  final double plateInset;
  final double innerInset;
  final double spacing;
  final double tileSize;
  final double gridOffset;

  /// Top-left `(left, top, size)` of mini-icon [index] (`0..8`) relative to
  /// the full `iconSize x iconSize` icon slot.
  ({double left, double top, double size})? miniIconRect(int index) {
    if (index < 0 || index >= 9) return null;
    final col = index % 3;
    final row = index ~/ 3;
    final origin = plateInset + innerInset + gridOffset;
    return (
      left: origin + col * (tileSize + spacing),
      top: origin + row * (tileSize + spacing),
      size: tileSize,
    );
  }
}

/// Computes optical folder plate & 3x3 preview tile geometry for [iconSize].
/// Uses `0.88x` plate width so Liquid Glass folders visually match adjacent
/// Linux rounded-square app icons (which carry less outer transparent padding
/// than legacy macOS `.icns` masks) with a `0.24x` continuous squircle radius.
LaunchpadFolderPreviewMetrics launchpadFolderPreviewMetrics(double iconSize) {
  final safeIcon = math.max(16.0, iconSize);
  final plateSide = (safeIcon * 0.88).roundToDouble();
  final plateInset = (safeIcon - plateSide) / 2.0;
  final cornerRadius = plateSide * 0.24;
  final innerInset = (plateSide * 0.095).roundToDouble();
  final innerWidth = math.max(1.0, plateSide - innerInset * 2.0);
  final spacing = math.max(1.5, (innerWidth * 0.055).roundToDouble());
  final tileSize = math.max(
    4.0,
    ((innerWidth - 2.0 * spacing) / 3.0).floorToDouble(),
  );
  final gridOffset = (innerWidth - (3.0 * tileSize + 2.0 * spacing)) / 2.0;
  return LaunchpadFolderPreviewMetrics(
    plateSide: plateSide,
    cornerRadius: cornerRadius,
    plateInset: plateInset,
    innerInset: innerInset,
    spacing: spacing,
    tileSize: tileSize,
    gridOffset: gridOffset,
  );
}

/// Computes centered 4:3 windowed Launchpad dimensions fitting [screenWidth] x
/// [screenHeight] cleanly without stretching excessively on ultrawide displays.
({double width, double height}) computeLaunchpadWindowSize({
  required double screenWidth,
  required double screenHeight,
}) {
  const aspect = 4.0 / 3.0;
  final maxW = math.max(320.0, screenWidth - 72.0);
  final maxH = math.max(240.0, screenHeight - 96.0);
  final fitW = math.min(maxW, maxH * aspect);
  final refW = math.min(screenWidth, screenHeight * 16.0 / 9.0);
  final desiredW = math.max(refW * 0.64, 860.0);
  final width = desiredW.clamp(math.min(680.0, fitW), math.min(1180.0, fitW));
  final height = width / aspect;
  return (width: width.roundToDouble(), height: height.roundToDouble());
}

/// Unified drop preview state displayed during an active Launchpad item drag.
/// Mouse-up commits strictly the currently displayed [LaunchpadDropPreview].
enum LaunchpadDropPreviewKind { none, insert, merge }

class LaunchpadDropPreview {
  const LaunchpadDropPreview.none()
      : kind = LaunchpadDropPreviewKind.none,
        page = -1,
        local = -1,
        targetKey = null;

  const LaunchpadDropPreview.insert({
    required this.page,
    required this.local,
  })  : kind = LaunchpadDropPreviewKind.insert,
        targetKey = null;

  const LaunchpadDropPreview.merge({
    required this.page,
    required this.local,
    required String this.targetKey,
  }) : kind = LaunchpadDropPreviewKind.merge;

  final LaunchpadDropPreviewKind kind;
  final int page;
  final int local;
  final String? targetKey;

  bool get isNone => kind == LaunchpadDropPreviewKind.none;
  bool get isInsert => kind == LaunchpadDropPreviewKind.insert;
  bool get isMerge => kind == LaunchpadDropPreviewKind.merge;

  @override
  bool operator ==(Object other) =>
      other is LaunchpadDropPreview &&
      other.kind == kind &&
      other.page == page &&
      other.local == local &&
      other.targetKey == targetKey;

  @override
  int get hashCode => Object.hash(kind, page, local, targetKey);
}

/// Decision for transitioning from [displayed] to [requested] drop preview:
/// - Entering or switching `.merge` applies immediately (instant folder feedback).
/// - Leaving `.merge` clears the merge highlight immediately and schedules any
///   following `.insert` parting after `kLaunchpadHoverUpdateDelayMs` (150ms).
/// - Moving between `.insert` slots debounces by `150ms` so sweeping across
///   icons toward a merge target or distant slot never thrashes neighbors.
class LaunchpadDropPreviewTransition {
  const LaunchpadDropPreviewTransition({
    this.immediate,
    this.delayed,
    this.cancelPendingTimer = false,
  });

  final LaunchpadDropPreview? immediate;
  final LaunchpadDropPreview? delayed;
  final bool cancelPendingTimer;
}

LaunchpadDropPreviewTransition decideLaunchpadDropPreviewTransition({
  required LaunchpadDropPreview displayed,
  required LaunchpadDropPreview? pending,
  required LaunchpadDropPreview requested,
}) {
  if (requested == displayed) {
    return LaunchpadDropPreviewTransition(
      cancelPendingTimer: pending != null,
    );
  }
  if (requested.isMerge) {
    return LaunchpadDropPreviewTransition(
      immediate: requested,
      cancelPendingTimer: true,
    );
  }
  if (displayed.isMerge) {
    if (requested.isInsert) {
      return LaunchpadDropPreviewTransition(
        immediate: const LaunchpadDropPreview.none(),
        delayed: requested,
        cancelPendingTimer: true,
      );
    }
    return const LaunchpadDropPreviewTransition(
      immediate: LaunchpadDropPreview.none(),
      cancelPendingTimer: true,
    );
  }
  if (requested == pending) {
    return const LaunchpadDropPreviewTransition();
  }
  if (requested.isInsert || requested.isNone) {
    return LaunchpadDropPreviewTransition(
      delayed: requested,
      cancelPendingTimer: true,
    );
  }
  return const LaunchpadDropPreviewTransition();
}

/// Result of committing a Launchpad drag operation (reorder, cross-page move,
/// batch move, folder merge, or continuous folder drag-out handoff).
class LaunchpadDropCommitResult {
  const LaunchpadDropCommitResult({
    this.dest,
    this.merging = false,
    this.createdOrMergedFolderId,
  });

  final ({int page, int local})? dest;
  final bool merging;
  final String? createdOrMergedFolderId;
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
      final merged = store.mergeExtractedAppFromFolder(
        folderId: handoffFolderId,
        appId: entry.appId!,
        targetPage: mergePage,
        targetLocal: mergeLocal,
        defaultName: zh ? '新建文件夹' : 'New Folder',
      );
      if (merged != null) {
        return LaunchpadDropCommitResult(
          dest: merged.dest,
          merging: true,
          createdOrMergedFolderId: merged.folderId,
        );
      }
      return const LaunchpadDropCommitResult();
    }
    if (reorderLocal == null) {
      return const LaunchpadDropCommitResult();
    }
    return LaunchpadDropCommitResult(
      dest: store.extractAppFromFolderToSlot(
        handoffFolderId,
        entry.appId!,
        targetPage: currentPage,
        targetLocal: reorderLocal,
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
        createdOrMergedFolderId: fid,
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

/// Classic macOS rubber-band overscroll resistance curve.
double launchpadRubberBand(double overscroll, {required double limit}) {
  if (limit <= 0 || overscroll == 0) return 0;
  final absVal = overscroll.abs();
  final damped = (1.0 - (1.0 / ((absVal * 0.55 / limit) + 1.0))) * limit;
  return overscroll.isNegative ? -damped : damped;
}

/// Computes the generous classic macOS icon size from viewport & grid metrics.
double computeLaunchpadIconSize({
  required double screenWidth,
  required double screenHeight,
  required int columns,
  required int rows,
  required double iconScale,
  required double horizPad,
  required double topPad,
  double columnSpacing = 0.0,
  double rowSpacing = 0.0,
}) {
  final totalColGap = columnSpacing * math.max(0, columns - 1);
  final totalRowGap = rowSpacing * math.max(0, rows - 1);
  final gridW = math.max(1.0, screenWidth - horizPad * 2 - totalColGap);
  final gridH = math.max(1.0, screenHeight - topPad - 132.0 - totalRowGap);
  final cellW = gridW / math.max(1, columns);
  final cellH = gridH / math.max(1, rows);
  final raw = math.min(cellW * 0.58, cellH * 0.54).clamp(58.0, 108.0);
  return (raw * iconScale).clamp(46.0, 128.0);
}

/// Computes a cell's global `Rect` (left, top, width, height) inside a grid
/// area for [localIndex], honoring explicit [columnSpacing] and [rowSpacing].
({double left, double top, double width, double height}) launchpadCellBounds({
  required double areaLeft,
  required double areaTop,
  required double areaWidth,
  required double areaHeight,
  required double horizPad,
  required int columns,
  required int rows,
  required int localIndex,
  double columnSpacing = 0.0,
  double rowSpacing = 0.0,
}) {
  final cols = math.max(1, columns);
  final rws = math.max(1, rows);
  final innerW = math.max(1.0, areaWidth - horizPad * 2);
  final usableW = math.max(1.0, innerW - columnSpacing * (cols - 1));
  final usableH = math.max(1.0, areaHeight - rowSpacing * (rws - 1));
  final cellW = usableW / cols;
  final cellH = usableH / rws;
  final col = localIndex % cols;
  final row = localIndex ~/ cols;
  return (
    left: areaLeft + horizPad + col * (cellW + columnSpacing),
    top: areaTop + row * (cellH + rowSpacing),
    width: cellW,
    height: cellH,
  );
}

/// Hit-tests a pointer `(posX, posY)` against a Launchpad grid area, returning
/// `(localIndex, inMergeBox)` or `null` when outside horizontal margins.
///
/// Uses [folderDropZoneScale] (fraction of `iconSize`, default `0.78`) and a
/// small exit hysteresis (`+0.12` width) when [currentlyMergingSlot] matches
/// the hovered slot so merge vs insert never flickers at the boundary.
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
  double columnSpacing = 0.0,
  double rowSpacing = 0.0,
  double folderDropZoneScale = 0.78,
  int? currentlyMergingSlot,
}) {
  if (posX < areaLeft ||
      posX > areaLeft + areaWidth ||
      posY < areaTop ||
      posY > areaTop + areaHeight) {
    return null;
  }
  final cols = math.max(1, columns);
  final rws = math.max(1, rows);
  final innerW = math.max(1.0, areaWidth - horizPad * 2);
  final relX = posX - (areaLeft + horizPad);
  final relY = posY - areaTop;
  if (relX < 0 || relX > innerW) return null;
  final usableW = math.max(1.0, innerW - columnSpacing * (cols - 1));
  final usableH = math.max(1.0, areaHeight - rowSpacing * (rws - 1));
  final cellW = usableW / cols;
  final cellH = usableH / rws;
  final strideX = cellW + columnSpacing;
  final strideY = cellH + rowSpacing;
  final col = (relX / strideX).floor().clamp(0, cols - 1);
  final row = (relY / strideY).floor().clamp(0, rws - 1);
  final local = row * cols + col;
  final centerX = col * strideX + cellW * 0.5;
  final centerY = row * strideY + cellH * 0.5 - 8.0;
  final baseHalf = iconSize * folderDropZoneScale * 0.5;
  final half = currentlyMergingSlot == local
      ? baseHalf + iconSize * 0.06
      : baseHalf;
  final inMergeBox =
      (relX - centerX).abs() < half && (relY - centerY).abs() < half;
  return (local: local, inMergeBox: inMergeBox);
}

/// Evaluates whether Launchpad labels should use light (white) or dark ink
/// based on [mode], sampled wallpaper RGB (`0..1`), wallpaper [darkness], and
/// Launchpad [scrimOpacity].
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
          0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.722 * linearize(b);
      return !(baseLuma > 0.64 && scrimOpacity < 0.24);
  }
}
