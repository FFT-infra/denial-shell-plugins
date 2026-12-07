/// Pure-Dart geometry, smart alignment guides, rotated AABB math, lasso hit
/// testing, rotation snapping, and non-overlapping placement engine for Desktop
/// Canvas 2.0.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'dart:math' as math;

/// Axis-aligned bounding box of a scaled and rotated desktop widget.
class DesktopRotatedBounds {
  const DesktopRotatedBounds({
    required this.scaledWidth,
    required this.scaledHeight,
    required this.aabbWidth,
    required this.aabbHeight,
    required this.left,
    required this.top,
  });

  final double scaledWidth;
  final double scaledHeight;
  final double aabbWidth;
  final double aabbHeight;
  final double left;
  final double top;

  double get right => left + aabbWidth;
  double get bottom => top + aabbHeight;

  DesktopRect toRect() => DesktopRect(
    left: left,
    top: top,
    width: aabbWidth,
    height: aabbHeight,
  );
}

/// Computes the exact axis-aligned bounding box of a widget centered at
/// ([cx], [cy]) with logical size ([width], [height]), [scale], and clockwise
/// rotation [rotationDeg] in degrees.
DesktopRotatedBounds computeRotatedWidgetBounds({
  required double cx,
  required double cy,
  required double width,
  required double height,
  double scale = 1.0,
  double rotationDeg = 0.0,
}) {
  final clampedScale = math.max(0.01, scale);
  final scaledWidth = math.max(1.0, width * clampedScale);
  final scaledHeight = math.max(1.0, height * clampedScale);
  final rad = rotationDeg * math.pi / 180.0;
  final cosTheta = math.cos(rad);
  final sinTheta = math.sin(rad);
  final aabbWidth =
      (scaledWidth * cosTheta).abs() + (scaledHeight * sinTheta).abs();
  final aabbHeight =
      (scaledWidth * sinTheta).abs() + (scaledHeight * cosTheta).abs();
  return DesktopRotatedBounds(
    scaledWidth: scaledWidth,
    scaledHeight: scaledHeight,
    aabbWidth: aabbWidth,
    aabbHeight: aabbHeight,
    left: cx - aabbWidth * 0.5,
    top: cy - aabbHeight * 0.5,
  );
}

/// Clamps widget center ([cx], [cy]) so at least [minVisibleFraction] of its
/// rotated bounding box remains inside `outputWidth x outputHeight`.
({double cx, double cy}) clampRotatedCenterToOutput({
  required double cx,
  required double cy,
  required double width,
  required double height,
  double scale = 1.0,
  double rotationDeg = 0.0,
  required double outputWidth,
  required double outputHeight,
  double minVisibleFraction = 1.0,
}) => _clampRotatedCenter(
  cx: cx,
  cy: cy,
  width: width,
  height: height,
  scale: scale,
  rotationDeg: rotationDeg,
  outputWidth: outputWidth,
  outputHeight: outputHeight,
  minVisibleFraction: minVisibleFraction,
);

({double cx, double cy}) _clampRotatedCenter({
  required double cx,
  required double cy,
  required double width,
  required double height,
  double scale = 1.0,
  double rotationDeg = 0.0,
  required double outputWidth,
  required double outputHeight,
  double minVisibleFraction = 1.0,
}) {
  final bounds = computeRotatedWidgetBounds(
    cx: 0.0,
    cy: 0.0,
    width: width,
    height: height,
    scale: scale,
    rotationDeg: rotationDeg,
  );
  final halfWidth = bounds.aabbWidth * 0.5;
  final halfHeight = bounds.aabbHeight * 0.5;
  final visibleFraction = minVisibleFraction.clamp(0.0, 1.0).toDouble();
  final minVisibleWidth = math.min(
    outputWidth,
    bounds.aabbWidth * visibleFraction,
  );
  final minVisibleHeight = math.min(
    outputHeight,
    bounds.aabbHeight * visibleFraction,
  );

  final minCenterX = minVisibleWidth - halfWidth;
  final maxCenterX = outputWidth - minVisibleWidth + halfWidth;
  final minCenterY = minVisibleHeight - halfHeight;
  final maxCenterY = outputHeight - minVisibleHeight + halfHeight;

  final clampedX = minCenterX <= maxCenterX
      ? cx.clamp(minCenterX, maxCenterX).toDouble()
      : outputWidth * 0.5;
  final clampedY = minCenterY <= maxCenterY
      ? cy.clamp(minCenterY, maxCenterY).toDouble()
      : outputHeight * 0.5;
  return (cx: clampedX, cy: clampedY);
}

/// Live alignment guide emitted during interactive drag snapping.
class DesktopSnapGuide {
  const DesktopSnapGuide({
    required this.vertical,
    required this.position,
    required this.spanStart,
    required this.spanEnd,
    this.isCenterLine = false,
  });

  final bool vertical;
  final double position;
  final double spanStart;
  final double spanEnd;
  final bool isCenterLine;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DesktopSnapGuide &&
          other.vertical == vertical &&
          (other.position - position).abs() < 1e-6 &&
          (other.spanStart - spanStart).abs() < 1e-6 &&
          (other.spanEnd - spanEnd).abs() < 1e-6 &&
          other.isCenterLine == isCenterLine;

  @override
  int get hashCode =>
      Object.hash(vertical, position, spanStart, spanEnd, isCenterLine);
}

/// Snapped top-left coordinate and active smart guides for a drag frame.
class DesktopSnapResult {
  const DesktopSnapResult({
    required this.x,
    required this.y,
    this.guides = const <DesktopSnapGuide>[],
  });

  final double x;
  final double y;
  final List<DesktopSnapGuide> guides;
}

/// Pure-Dart rectangle representing a widget's bounding box on a display.
class DesktopRect {
  const DesktopRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width * 0.5;
  double get centerY => top + height * 0.5;

  DesktopRect normalized() {
    final l = width >= 0 ? left : left + width;
    final t = height >= 0 ? top : top + height;
    return DesktopRect(
      left: l,
      top: t,
      width: width.abs(),
      height: height.abs(),
    );
  }

  DesktopRect inflate(double delta) => DesktopRect(
    left: left - delta,
    top: top - delta,
    width: math.max(0.0, width + delta * 2),
    height: math.max(0.0, height + delta * 2),
  );

  bool overlaps(DesktopRect other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DesktopRect &&
          other.left == left &&
          other.top == top &&
          other.width == width &&
          other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);
}

class _AxisTarget {
  const _AxisTarget({
    required this.position,
    required this.spanStart,
    required this.spanEnd,
    required this.isCenterLine,
  });

  final double position;
  final double spanStart;
  final double spanEnd;
  final bool isCenterLine;
}

class _AxisSnapOutcome {
  const _AxisSnapOutcome({
    required this.snappedCenter,
    required this.guides,
  });

  final double snappedCenter;
  final List<DesktopSnapGuide> guides;
}

/// Pure-Dart snap, rotation, lasso hit-test, and placement engine.
abstract final class DesktopSnapEngine {
  static DesktopSnapResult snapPosition({
    required double x,
    required double y,
    required double width,
    required double height,
    double rotationDeg = 0.0,
    required double outputWidth,
    required double outputHeight,
    double safeInset = 16.0,
    List<DesktopRect> siblingBounds = const <DesktopRect>[],
    bool gridEnabled = false,
    double gridSize = 16.0,
    double guideThreshold = 8.0,
    bool freeMove = false,
  }) {
    if (freeMove) {
      return DesktopSnapResult(x: x, y: y);
    }
    final cx = x + width * 0.5;
    final cy = y + height * 0.5;
    final bounds = computeRotatedWidgetBounds(
      cx: cx,
      cy: cy,
      width: width,
      height: height,
      rotationDeg: rotationDeg,
    );
    final safeOutW = math.max(1.0, outputWidth);
    final safeOutH = math.max(1.0, outputHeight);
    final inset = math.max(0.0, safeInset);

    final xTargets = <_AxisTarget>[
      _AxisTarget(
        position: inset,
        spanStart: 0.0,
        spanEnd: safeOutH,
        isCenterLine: false,
      ),
      _AxisTarget(
        position: safeOutW * 0.5,
        spanStart: 0.0,
        spanEnd: safeOutH,
        isCenterLine: true,
      ),
      _AxisTarget(
        position: math.max(inset, safeOutW - inset),
        spanStart: 0.0,
        spanEnd: safeOutH,
        isCenterLine: false,
      ),
      for (final s in siblingBounds) ...<_AxisTarget>[
        _AxisTarget(
          position: s.left,
          spanStart: s.top,
          spanEnd: s.bottom,
          isCenterLine: false,
        ),
        _AxisTarget(
          position: s.centerX,
          spanStart: s.top,
          spanEnd: s.bottom,
          isCenterLine: false,
        ),
        _AxisTarget(
          position: s.right,
          spanStart: s.top,
          spanEnd: s.bottom,
          isCenterLine: false,
        ),
      ],
    ];

    final xSnap = _snapAxis(
      center: cx,
      extent: bounds.aabbWidth,
      crossStart: bounds.top,
      crossEnd: bounds.bottom,
      vertical: true,
      targets: xTargets,
      threshold: guideThreshold,
      gridEnabled: gridEnabled,
      gridSize: gridSize,
      unrotatedOffset: (bounds.aabbWidth - width) * 0.5,
    );

    final yTargets = <_AxisTarget>[
      _AxisTarget(
        position: inset,
        spanStart: 0.0,
        spanEnd: safeOutW,
        isCenterLine: false,
      ),
      _AxisTarget(
        position: safeOutH * 0.5,
        spanStart: 0.0,
        spanEnd: safeOutW,
        isCenterLine: true,
      ),
      _AxisTarget(
        position: math.max(inset, safeOutH - inset),
        spanStart: 0.0,
        spanEnd: safeOutW,
        isCenterLine: false,
      ),
      for (final s in siblingBounds) ...<_AxisTarget>[
        _AxisTarget(
          position: s.top,
          spanStart: s.left,
          spanEnd: s.right,
          isCenterLine: false,
        ),
        _AxisTarget(
          position: s.centerY,
          spanStart: s.left,
          spanEnd: s.right,
          isCenterLine: false,
        ),
        _AxisTarget(
          position: s.bottom,
          spanStart: s.left,
          spanEnd: s.right,
          isCenterLine: false,
        ),
      ],
    ];

    final ySnap = _snapAxis(
      center: cy,
      extent: bounds.aabbHeight,
      crossStart: xSnap.snappedCenter - bounds.aabbWidth * 0.5,
      crossEnd: xSnap.snappedCenter + bounds.aabbWidth * 0.5,
      vertical: false,
      targets: yTargets,
      threshold: guideThreshold,
      gridEnabled: gridEnabled,
      gridSize: gridSize,
      unrotatedOffset: (bounds.aabbHeight - height) * 0.5,
    );

    return DesktopSnapResult(
      x: xSnap.snappedCenter - width * 0.5,
      y: ySnap.snappedCenter - height * 0.5,
      guides: List<DesktopSnapGuide>.unmodifiable(<DesktopSnapGuide>[
        ...xSnap.guides,
        ...ySnap.guides,
      ]),
    );
  }

  static _AxisSnapOutcome _snapAxis({
    required double center,
    required double extent,
    required double crossStart,
    required double crossEnd,
    required bool vertical,
    required List<_AxisTarget> targets,
    required double threshold,
    required bool gridEnabled,
    required double gridSize,
    required double unrotatedOffset,
  }) {
    final half = extent * 0.5;
    final probes = <double>[center - half, center, center + half];

    double? bestDelta;
    var bestDist = double.infinity;
    var bestIsCenter = false;

    for (final probe in probes) {
      for (final target in targets) {
        final dist = (target.position - probe).abs();
        if (dist > threshold) continue;
        final closer = dist < bestDist - 1e-4;
        final centerTie =
            (dist - bestDist).abs() <= 1e-4 &&
            target.isCenterLine &&
            !bestIsCenter;
        if (closer || centerTie) {
          bestDist = dist;
          bestDelta = target.position - probe;
          bestIsCenter = target.isCenterLine;
        }
      }
    }

    if (bestDelta != null) {
      final snappedCenter = center + bestDelta;
      final snappedProbes = <double>[
        snappedCenter - half,
        snappedCenter,
        snappedCenter + half,
      ];
      final guides = <DesktopSnapGuide>[];
      final seenPositions = <int>{};
      for (final target in targets) {
        final matched = snappedProbes.any(
          (p) => (p - target.position).abs() <= 0.5,
        );
        if (!matched) continue;
        final posKey = (target.position * 100).round();
        if (!seenPositions.add(posKey)) continue;
        var spanStart = math.min(crossStart, target.spanStart);
        var spanEnd = math.max(crossEnd, target.spanEnd);
        var anyCenter = target.isCenterLine;
        for (final other in targets) {
          if ((other.position - target.position).abs() <= 0.5) {
            spanStart = math.min(spanStart, other.spanStart);
            spanEnd = math.max(spanEnd, other.spanEnd);
            if (other.isCenterLine) anyCenter = true;
          }
        }
        guides.add(
          DesktopSnapGuide(
            vertical: vertical,
            position: target.position,
            spanStart: spanStart,
            spanEnd: spanEnd,
            isCenterLine: anyCenter,
          ),
        );
      }
      return _AxisSnapOutcome(snappedCenter: snappedCenter, guides: guides);
    }

    if (gridEnabled && gridSize > 0) {
      final edge = center - half + unrotatedOffset;
      final snappedEdge = (edge / gridSize).round() * gridSize;
      return _AxisSnapOutcome(
        snappedCenter: snappedEdge - unrotatedOffset + half,
        guides: const <DesktopSnapGuide>[],
      );
    }

    return _AxisSnapOutcome(
      snappedCenter: center,
      guides: const <DesktopSnapGuide>[],
    );
  }

  /// Finds a clean non-overlapping normalized `(xNorm, yNorm)` placement on
  /// an output of size ([outputWidth], [outputHeight]).
  static ({double xNorm, double yNorm}) findNonOverlappingPlacement({
    required double width,
    required double height,
    required double outputWidth,
    required double outputHeight,
    List<DesktopRect> occupied = const <DesktopRect>[],
    double safeInset = 24.0,
    double gap = 16.0,
  }) {
    final outW = math.max(1.0, outputWidth);
    final outH = math.max(1.0, outputHeight);
    final maxX = math.max(safeInset, outW - safeInset - width);
    final maxY = math.max(safeInset, outH - safeInset - height);
    final paddedOccupied = <DesktopRect>[
      for (final rect in occupied) rect.inflate(gap * 0.5),
    ];

    bool isFree(double x, double y) {
      final candidate = DesktopRect(
        left: x,
        top: y,
        width: width,
        height: height,
      );
      for (final occ in paddedOccupied) {
        if (candidate.overlaps(occ)) return false;
      }
      return true;
    }

    final stepX = math.max(32.0, width + gap);
    final stepY = math.max(32.0, height + gap);
    final startX = math.min(maxX, math.max(safeInset, outW * 0.08));
    final startY = math.min(maxY, math.max(safeInset, outH * 0.10));

    for (var y = startY; y <= maxY + 0.5; y += stepY) {
      final cy = y.clamp(safeInset, maxY).toDouble();
      for (var x = startX; x <= maxX + 0.5; x += stepX) {
        final cx = x.clamp(safeInset, maxX).toDouble();
        if (isFree(cx, cy)) {
          return (
            xNorm: (cx / outW).clamp(0.0, 1.0).toDouble(),
            yNorm: (cy / outH).clamp(0.0, 1.0).toDouble(),
          );
        }
      }
    }

    // Fine scan if coarse grid slots overlapped existing irregular widgets.
    const fineStep = 32.0;
    for (var y = safeInset; y <= maxY + 0.5; y += fineStep) {
      final cy = y.clamp(safeInset, maxY).toDouble();
      for (var x = safeInset; x <= maxX + 0.5; x += fineStep) {
        final cx = x.clamp(safeInset, maxX).toDouble();
        if (isFree(cx, cy)) {
          return (
            xNorm: (cx / outW).clamp(0.0, 1.0).toDouble(),
            yNorm: (cy / outH).clamp(0.0, 1.0).toDouble(),
          );
        }
      }
    }

    final cascadeIdx = occupied.length;
    final fallbackX = (startX + (cascadeIdx % 4) * 32.0).clamp(safeInset, maxX);
    final fallbackY = (startY + (cascadeIdx ~/ 4) * 32.0).clamp(safeInset, maxY);
    return (
      xNorm: (fallbackX / outW).clamp(0.0, 1.0).toDouble(),
      yNorm: (fallbackY / outH).clamp(0.0, 1.0).toDouble(),
    );
  }

  /// Normalizes [rawDegrees] to `[0, 360)` and snaps to [stepDegrees] (15 deg
  /// by default) unless [freeRotate] is true (`Shift` held).
  static double snapRotationDegrees({
    required double rawDegrees,
    bool freeRotate = false,
    double stepDegrees = 15.0,
  }) {
    if (!rawDegrees.isFinite) return 0.0;
    var deg = ((rawDegrees % 360.0) + 360.0) % 360.0;
    if (!freeRotate && stepDegrees > 0) {
      deg = ((deg / stepDegrees).round() * stepDegrees) % 360.0;
    }
    if ((deg - 360.0).abs() < 1e-6 || deg.abs() < 1e-6) {
      return 0.0;
    }
    return deg;
  }

  /// Returns IDs of all widgets whose bounding rectangle intersects [lasso].
  static Set<String> hitTestLasso({
    required DesktopRect lasso,
    required Map<String, DesktopRect> itemBounds,
  }) {
    final normLasso = lasso.normalized();
    final hits = <String>{};
    for (final entry in itemBounds.entries) {
      if (normLasso.overlaps(entry.value.normalized())) {
        hits.add(entry.key);
      }
    }
    return hits;
  }

  /// Clamps widget center ([cx], [cy]) so at least [minVisibleFraction] of its
  /// rotated bounding box stays visible inside `outputWidth x outputHeight`.
  static ({double cx, double cy}) clampRotatedCenterToOutput({
    required double cx,
    required double cy,
    required double width,
    required double height,
    double scale = 1.0,
    double rotationDeg = 0.0,
    required double outputWidth,
    required double outputHeight,
    double minVisibleFraction = 1.0,
  }) => _clampRotatedCenter(
    cx: cx,
    cy: cy,
    width: width,
    height: height,
    scale: scale,
    rotationDeg: rotationDeg,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    minVisibleFraction: minVisibleFraction,
  );

  /// Computes scaled dimensions for size preset `'S'` (`0.82x`), `'M'` (`1.0x`),
  /// or `'L'` (`1.28x`).
  static ({double width, double? height}) sizeForPreset(
    String preset, {
    required double defaultWidth,
    double? defaultHeight,
  }) {
    final scale = switch (preset.trim().toUpperCase()) {
      'S' => 0.82,
      'L' => 1.28,
      _ => 1.0,
    };
    final w = math.max(120.0, (defaultWidth * scale).roundToDouble());
    final h = defaultHeight == null
        ? null
        : math.max(64.0, (defaultHeight * scale).roundToDouble());
    return (width: w, height: h);
  }
}
