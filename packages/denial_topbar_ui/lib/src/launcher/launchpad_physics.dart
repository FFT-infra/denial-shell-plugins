import 'dart:math' as math;
import 'dart:typed_data';

import 'launchpad_model.dart';
import 'launchpad_prefs.dart';

/// Standard macOS Launchpad timing & geometry constants (kept pure-Dart for
/// standalone unit testability across architectures).
const double kLaunchpadPageSpacing = 80.0;
const int kLaunchpadPartingDurationMs = 450;
const int kLaunchpadLandingDurationMs = 180;
const int kLaunchpadHoverUpdateDelayMs = 150;
const int kLaunchpadCreationHoldMs = 420;
const int kLaunchpadMergeDurationMs = 240;
const int kLaunchpadDissolveDurationMs = 240;
const int kLaunchpadFolderMotionDurationMs = 260;
const int kLaunchpadPageSnapDurationMs = 360;
const int kLaunchpadEdgeFlipIntervalMs = 800;

/// Complete single-item reorder calculation with per-page compaction and
/// cross-page cascading spill. Both the multi-page drag preview, landing
/// animation destination, and layout model commit consume this same plan.
class LaunchpadReorderPlan {
  const LaunchpadReorderPlan({
    required this.slots,
    required this.destinationIndex,
  });

  /// Flat page-padded index array (`page * itemsPerPage + local`). Each
  /// non-null integer is the source slot index in the original flat list;
  /// `null` represents trailing empty padding on a partially filled page.
  final List<int?> slots;

  /// Final flat index of the moved item after compaction and empty-page pruning.
  final int destinationIndex;

  int destinationPage(int itemsPerPage) =>
      itemsPerPage > 0 ? destinationIndex ~/ itemsPerPage : 0;

  int destinationLocal(int itemsPerPage) =>
      itemsPerPage > 0 ? destinationIndex % itemsPerPage : 0;

  static LaunchpadReorderPlan? make({
    required List<bool> occupied,
    required int from,
    required int to,
    required int itemsPerPage,
    required bool cascading,
  }) {
    if (itemsPerPage <= 0 ||
        from < 0 ||
        from >= occupied.length ||
        !occupied[from] ||
        to < 0 ||
        to > occupied.length) {
      return null;
    }
    final p = itemsPerPage;
    final slots = <int?>[for (var i = 0; i < occupied.length; i++) i];
    bool isOccupied(int? slot) =>
        slot != null && slot >= 0 && slot < occupied.length && occupied[slot];

    if (cascading) {
      slots[from] = null;
      final padding = (p - (slots.length % p)) % p;
      if (padding > 0) slots.addAll(List<int?>.filled(padding, null));
      var page = to ~/ p;
      var local = to % p;
      int? carry = from;
      while (carry != null) {
        final moving = carry;
        final start = page * p;
        final end = start + p;
        if (slots.length < end) {
          slots.addAll(List<int?>.filled(end - slots.length, null));
        }
        final slice = slots.sublist(start, end);
        slice.insert(local.clamp(0, slice.length), moving);
        final spilled = slice.removeLast();
        slots.setRange(start, end, slice);
        carry = isOccupied(spilled) ? spilled : null;
        page += 1;
        local = 0;
      }
    } else {
      if (from ~/ p != to ~/ p) return null;
      final start = (from ~/ p) * p;
      final end = math.min(start + p, slots.length);
      final dest = math.min(to, end - 1);
      final moving = slots.removeAt(from);
      slots.insert(dest, moving);
    }

    final finalSlots = <int?>[];
    for (var start = 0; start < slots.length; start += p) {
      final end = math.min(start + p, slots.length);
      final pageSlice = slots.sublist(start, end);
      final filled = <int?>[
        for (final s in pageSlice)
          if (isOccupied(s)) s,
      ];
      if (cascading && filled.isEmpty) continue;
      finalSlots.addAll(filled);
      finalSlots.addAll(
        <int?>[
          for (final s in pageSlice)
            if (!isOccupied(s)) s,
        ],
      );
    }
    final destIdx = finalSlots.indexOf(from);
    if (destIdx < 0) return null;
    return LaunchpadReorderPlan(slots: finalSlots, destinationIndex: destIdx);
  }
}

/// Applies [LaunchpadReorderPlan] across a paged Launchpad grid so the source
/// page, target page, and any spilled trailing page preview in exact lockstep
/// with the drop commit.
({
  List<List<LaunchpadGridEntry>> pages,
  int destinationPage,
  int destinationLocal,
})? launchpadPreviewPagesWithPlan({
  required List<List<LaunchpadGridEntry>> canonicalPages,
  required int fromPage,
  required int fromLocal,
  required int toPage,
  required int toLocal,
  required int perPage,
}) {
  if (perPage <= 0 ||
      fromPage < 0 ||
      fromPage >= canonicalPages.length ||
      fromLocal < 0 ||
      fromLocal >= canonicalPages[fromPage].length) {
    return null;
  }
  final totalPages = math.max(canonicalPages.length, toPage + 1);
  final flatEntries = <LaunchpadGridEntry?>[];
  final occupied = <bool>[];
  for (var p = 0; p < totalPages; p++) {
    final page = p < canonicalPages.length
        ? canonicalPages[p]
        : const <LaunchpadGridEntry>[];
    for (var i = 0; i < perPage; i++) {
      if (i < page.length) {
        flatEntries.add(page[i]);
        occupied.add(true);
      } else {
        flatEntries.add(null);
        occupied.add(false);
      }
    }
  }
  final srcFlat = fromPage * perPage + fromLocal;
  final targetPageItems = toPage < canonicalPages.length
      ? canonicalPages[toPage].length
      : 0;
  final clampedLocal = toLocal
      .clamp(
        0,
        fromPage == toPage
            ? math.max(0, targetPageItems - 1)
            : math.min(targetPageItems, perPage - 1),
      )
      .toInt();
  final dstFlat = toPage * perPage + clampedLocal;
  final plan = LaunchpadReorderPlan.make(
    occupied: occupied,
    from: srcFlat,
    to: dstFlat,
    itemsPerPage: perPage,
    cascading: fromPage != toPage,
  );
  if (plan == null) return null;

  final outPages = <List<LaunchpadGridEntry>>[];
  for (var start = 0; start < plan.slots.length; start += perPage) {
    final end = math.min(start + perPage, plan.slots.length);
    final pageOut = <LaunchpadGridEntry>[];
    for (var i = start; i < end; i++) {
      final srcIdx = plan.slots[i];
      if (srcIdx != null && srcIdx >= 0 && srcIdx < flatEntries.length) {
        final entry = flatEntries[srcIdx];
        if (entry != null) pageOut.add(entry);
      }
    }
    if (pageOut.isNotEmpty) outPages.add(pageOut);
  }
  return (
    pages: outPages,
    destinationPage: plan.destinationPage(perPage),
    destinationLocal: plan.destinationLocal(perPage),
  );
}

/// Bounded cubic Hermite trajectory with velocity continuity for interruptible
/// folder open/close presentation (retargeting mid-flight preserves momentum
/// without snapping or overshooting `[0, 1]`).
class LaunchpadHermiteMotion {
  factory LaunchpadHermiteMotion({
    required double start,
    required double target,
    double initialVelocity = 0.0,
    double baseDurationSeconds = 0.26,
  }) {
    final s = start.clamp(0.0, 1.0);
    final tgt = target.clamp(0.0, 1.0);
    var v = initialVelocity;
    if ((tgt - s).abs() < 1e-6) v = 0.0;
    if ((s <= 0.0 && v < 0.0) || (s >= 1.0 && v > 0.0)) v = 0.0;
    var dur = baseDurationSeconds * math.max(0.25, math.sqrt((tgt - s).abs()));
    if (v > 0.0) dur = math.min(dur, 3.0 * (1.0 - s) / v);
    if (v < 0.0) dur = math.min(dur, 3.0 * s / -v);
    dur = math.max(0.0001, dur);
    return LaunchpadHermiteMotion._(
      start: s,
      target: tgt,
      initialVelocity: v,
      durationSeconds: dur,
    );
  }

  const LaunchpadHermiteMotion._({
    required this.start,
    required this.target,
    required this.initialVelocity,
    required this.durationSeconds,
  });

  final double start;
  final double target;
  final double initialVelocity;
  final double durationSeconds;

  double positionAt(double elapsedSeconds) {
    final t = (elapsedSeconds / durationSeconds).clamp(0.0, 1.0);
    return (start +
            (target - start) * t * t * (3.0 - 2.0 * t) +
            initialVelocity * durationSeconds * t * (1.0 - t) * (1.0 - t))
        .clamp(0.0, 1.0);
  }

  double velocityAt(double elapsedSeconds) {
    if (elapsedSeconds < 0.0 || elapsedSeconds >= durationSeconds) return 0.0;
    final t = elapsedSeconds / durationSeconds;
    return (target - start) * 6.0 * t * (1.0 - t) / durationSeconds +
        initialVelocity * (1.0 - 4.0 * t + 3.0 * t * t);
  }
}

/// Neutral adaptive text legibility shadow computed from full-wallpaper pixel
/// luminance distribution.
class LaunchpadLabelShadow {
  const LaunchpadLabelShadow({
    required this.opacity,
    required this.radius,
    required this.offset,
  });

  static const LaunchpadLabelShadow none = LaunchpadLabelShadow(
    opacity: 0.0,
    radius: 0.0,
    offset: 0.0,
  );

  static const LaunchpadLabelShadow fallbackLightText = LaunchpadLabelShadow(
    opacity: 0.56,
    radius: 1.8,
    offset: 0.5,
  );

  final double opacity;
  final double radius;
  final double offset;

  bool get isVisible => opacity > 0.01 && radius > 0.01;
}

class LaunchpadWallpaperContrastResult {
  const LaunchpadWallpaperContrastResult({
    required this.usesWhiteText,
    required this.shadow,
  });

  final bool usesWhiteText;
  final LaunchpadLabelShadow shadow;
}

/// Evaluates wallpaper readability from a downsampled RGBA pixel buffer
/// (e.g., `64x64`): chooses dark ink only when `>= 2/3` of composited pixels
/// reach linear luminance `>= 0.45`, and ramps a bounded neutral shadow
/// monotonically based on the low-contrast pixel fraction (`luminance > 0.2`).
LaunchpadWallpaperContrastResult computeLaunchpadWallpaperContrast({
  required Uint8List rgba,
  required int width,
  required int height,
  required bool darkAppearance,
  required double scrimOpacity,
  double wallpaperDarkness = 0.0,
  LaunchpadContrastMode mode = LaunchpadContrastMode.auto,
}) {
  if (mode == LaunchpadContrastMode.darkText) {
    return const LaunchpadWallpaperContrastResult(
      usesWhiteText: false,
      shadow: LaunchpadLabelShadow.none,
    );
  }
  final total = width * height;
  if (total <= 0 || rgba.length < total * 4) {
    return const LaunchpadWallpaperContrastResult(
      usesWhiteText: true,
      shadow: LaunchpadLabelShadow.fallbackLightText,
    );
  }

  double linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

  final darkAlpha = wallpaperDarkness.clamp(0.0, 0.85);
  final scrimAlpha = scrimOpacity.clamp(0.0, 0.90);
  // Scrim tint: dark neutral scrim over dark/auto, light mist over bright mode.
  final scrimTint = darkAppearance ? 0.05 : 0.05;
  final bgBase = darkAppearance ? 0.0 : 1.0;

  var brightPixels = 0;
  var lowContrastPixels = 0;
  for (var i = 0; i < total; i++) {
    final off = i * 4;
    final alpha = rgba[off + 3] / 255.0;
    final uncovered = bgBase * (1.0 - alpha);
    var r = rgba[off] / 255.0 + uncovered;
    var g = rgba[off + 1] / 255.0 + uncovered;
    var b = rgba[off + 2] / 255.0 + uncovered;
    if (darkAlpha > 0.001) {
      final keep = 1.0 - darkAlpha;
      r *= keep;
      g *= keep;
      b *= keep;
    }
    if (scrimAlpha > 0.001) {
      final keep = 1.0 - scrimAlpha;
      r = r * keep + scrimTint * scrimAlpha;
      g = g * keep + scrimTint * scrimAlpha;
      b = b * keep + scrimTint * scrimAlpha;
    }
    final lum = 0.2126 * linear(r.clamp(0.0, 1.0)) +
        0.7152 * linear(g.clamp(0.0, 1.0)) +
        0.0722 * linear(b.clamp(0.0, 1.0));
    if (lum >= 0.45) brightPixels++;
    if (lum > 0.20) lowContrastPixels++;
  }

  final usesWhite = mode == LaunchpadContrastMode.lightText ||
      (brightPixels / total) < (2.0 / 3.0);
  if (!usesWhite || lowContrastPixels == 0) {
    return LaunchpadWallpaperContrastResult(
      usesWhiteText: usesWhite,
      shadow: LaunchpadLabelShadow.none,
    );
  }
  final strength = math.min(1.0, (lowContrastPixels / total) / 0.5);
  final adjusted = strength + 0.8 * strength * (1.0 - strength);
  return LaunchpadWallpaperContrastResult(
    usesWhiteText: true,
    shadow: LaunchpadLabelShadow(
      opacity: 0.30 + 0.50 * math.sqrt(adjusted),
      radius: 0.80 + 0.70 * adjusted,
      offset: 0.50,
    ),
  );
}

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
      final liveDest =
          store.locateFolder(fid) ?? (page: mergePage, local: mergeLocal);
      return LaunchpadDropCommitResult(
        dest: liveDest,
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

/// Effective Launchpad grid metrics resolved for the active viewport.
///
/// Desktop viewports (`>= 720x520`) use the user's persisted preferences
/// verbatim; narrower portrait or short landscape screens adapt columns,
/// rows, and margins non-destructively so cells never squeeze below usable
/// tap targets.
typedef LaunchpadEffectiveGrid = ({
  int columns,
  int rows,
  double columnSpacing,
  double rowSpacing,
  double horizPad,
  double topPad,
});

LaunchpadEffectiveGrid resolveLaunchpadEffectiveGrid({
  required double viewportWidth,
  required double viewportHeight,
  required bool windowed,
  required int prefColumns,
  required int prefRows,
  required double prefColumnSpacing,
  required double prefRowSpacing,
}) {
  final isWide = viewportWidth >= 720.0 && viewportHeight >= 520.0;
  final horizPad = windowed
      ? (viewportWidth < 600.0 ? 16.0 : 28.0)
      : (viewportWidth < 720.0
            ? (viewportWidth * 0.045).clamp(16.0, 36.0).toDouble()
            : (viewportWidth * 0.088).clamp(52.0, 184.0).toDouble());
  final topPad = windowed
      ? (viewportHeight < 520.0 ? 10.0 : 16.0)
      : (viewportHeight < 520.0
            ? (viewportHeight * 0.025).clamp(10.0, 20.0).toDouble()
            : (viewportHeight * 0.044).clamp(24.0, 56.0).toDouble());
  if (isWide) {
    return (
      columns: prefColumns,
      rows: prefRows,
      columnSpacing: prefColumnSpacing,
      rowSpacing: prefRowSpacing,
      horizPad: horizPad,
      topPad: topPad,
    );
  }
  final colGap = viewportWidth < 720.0
      ? math.min(prefColumnSpacing, 12.0)
      : prefColumnSpacing;
  final rowGap = viewportHeight < 520.0
      ? math.min(prefRowSpacing, 10.0)
      : (viewportWidth < 720.0
            ? math.min(prefRowSpacing, 12.0)
            : prefRowSpacing);
  final availW = math.max(120.0, viewportWidth - horizPad * 2);
  final maxCols = ((availW + colGap) / (92.0 + colGap))
      .floor()
      .clamp(3, math.max(3, prefColumns))
      .toInt();
  final cols = math.min(prefColumns, maxCols);
  final availH = math.max(180.0, viewportHeight - topPad - 116.0);
  final maxRows = ((availH + rowGap) / (92.0 + rowGap))
      .floor()
      .clamp(2, math.max(2, prefRows))
      .toInt();
  final rows = viewportHeight < 520.0 ? math.min(prefRows, maxRows) : prefRows;
  return (
    columns: cols,
    rows: rows,
    columnSpacing: colGap,
    rowSpacing: rowGap,
    horizPad: horizPad,
    topPad: topPad,
  );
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
  final cellCap = math.max(
    24.0,
    math.min(cellW * 0.84, math.max(24.0, cellH - 22.0)),
  );
  final minRaw = math.min(58.0, cellCap);
  final raw = math.min(cellW * 0.58, cellH * 0.54).clamp(minRaw, 108.0);
  final minIcon = math.min(46.0, cellCap);
  final maxIcon = math.max(minIcon, math.min(128.0, cellCap));
  return (raw * iconScale).clamp(minIcon, maxIcon);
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
