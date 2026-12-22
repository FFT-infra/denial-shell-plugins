/// Pure-Dart preset policies and deterministic grid layout engine for
/// multi-preset Desktop File Icons (`mac`, `taskbar`, `material`, `capsule`,
/// `omarchy`).
///
/// Kept completely free of Flutter imports so layout math, multi-monitor /
/// multi-resolution persistence keys, desktop-widget cell avoidance, collision
/// resolution, and keyboard spatial navigation are unit-testable under
/// standalone `dart`.
library;

import 'dart:math' as math;

/// Primary icon fill direction on the desktop workArea.
enum DesktopIconsFlow {
  /// macOS Finder style: top-right corner downward, expanding column-by-column
  /// toward the left.
  topRightVertical,

  /// Windows 11 / Linux standard: top-left corner downward, expanding
  /// column-by-column toward the right.
  topLeftVertical,
}

/// Visual selection & surface language aligned 1:1 with each shell preset.
enum DesktopIconsVisualStyle {
  /// macOS Finder: dark translucent rounded icon plate + solid accent label
  /// capsule.
  macSplit,

  /// Windows 11 Explorer: unified Fluent rounded box spanning icon + label
  /// with crisp hover fill and hairline accent border.
  fluentBox,

  /// Dynamic Material 3: HCT `secondaryContainer` tonal card (`r=16`).
  materialTonal,

  /// Capsule: frosted floating pill (`r=12`) with soft luminance rim.
  capsulePill,

  /// Omarchy: sharp `0px` monochrome wireframe + inverted monospace label.
  omarchyMono,
}

/// Discrete icon size tiers spanning Windows Small/Medium/Large and macOS
/// default (`60pt`).
enum DesktopIconsSizePreset {
  small(id: 'small', iconSize: 36, cellWidth: 80, cellHeight: 90, fontSize: 11.0),
  medium(id: 'medium', iconSize: 48, cellWidth: 92, cellHeight: 106, fontSize: 12.0),
  large(id: 'large', iconSize: 60, cellWidth: 104, cellHeight: 120, fontSize: 12.5),
  extraLarge(
    id: 'extraLarge',
    iconSize: 72,
    cellWidth: 118,
    cellHeight: 134,
    fontSize: 13.0,
  );

  const DesktopIconsSizePreset({
    required this.id,
    required this.iconSize,
    required this.cellWidth,
    required this.cellHeight,
    required this.fontSize,
  });

  final String id;
  final double iconSize;
  final double cellWidth;
  final double cellHeight;
  final double fontSize;

  static DesktopIconsSizePreset fromId(String? raw, DesktopIconsSizePreset fallback) {
    for (final v in values) {
      if (v.id == raw) return v;
    }
    return fallback;
  }
}

/// Grouping mode for macOS-style Desktop Stacks.
enum DesktopStackGroupBy {
  kind('kind'),
  modified('modified'),
  tag('tag');

  const DesktopStackGroupBy(this.id);
  final String id;

  static DesktopStackGroupBy fromId(String? raw) {
    for (final v in values) {
      if (v.id == raw) return v;
    }
    return DesktopStackGroupBy.kind;
  }
}

/// Label placement relative to the icon glyph, matching macOS Finder's
/// "Show View Options -> Label position" (`Bottom` / `Right`).
enum DesktopLabelPosition {
  bottom('bottom'),
  right('right');

  const DesktopLabelPosition(this.id);
  final String id;

  static DesktopLabelPosition fromId(String? raw) {
    for (final v in values) {
      if (v.id == raw) return v;
    }
    return DesktopLabelPosition.bottom;
  }
}

/// Resolved icon + cell geometry supporting both discrete presets and macOS
/// Finder-style continuous icon-size sliders (`32..96` pt), independent font
/// sizes (`10..16` pt), right-aligned labels, and optional item-info subtitles.
class DesktopIconDimensions {
  const DesktopIconDimensions({
    required this.iconSize,
    required this.cellWidth,
    required this.cellHeight,
    required this.fontSize,
    this.labelPosition = DesktopLabelPosition.bottom,
    this.showItemInfo = false,
  });

  factory DesktopIconDimensions.fromPreset(
    DesktopIconsSizePreset preset, {
    double? customIconSize,
    double? customFontSize,
    DesktopLabelPosition labelPosition = DesktopLabelPosition.bottom,
    bool showItemInfo = false,
  }) {
    final double icon = customIconSize != null
        ? customIconSize.clamp(32.0, 96.0).toDouble()
        : preset.iconSize;
    final double baseFont = customIconSize != null
        ? (10.5 + (icon - 32.0) * (3.0 / 64.0)).clamp(10.5, 14.0).toDouble()
        : preset.fontSize;
    final double font = customFontSize != null
        ? customFontSize.clamp(10.0, 16.0).toDouble()
        : baseFont;
    final double extraFontH = math.max(0.0, font - baseFont) * 2.2;
    final double infoH = showItemInfo ? 14.0 : 0.0;

    if (labelPosition == DesktopLabelPosition.right) {
      final cellW = (icon + 128.0).clamp(164.0, 232.0).toDouble();
      final cellH = math.max(icon + 16.0, 52.0 + extraFontH + infoH).toDouble();
      return DesktopIconDimensions(
        iconSize: icon,
        cellWidth: cellW,
        cellHeight: cellH,
        fontSize: font,
        labelPosition: labelPosition,
        showItemInfo: showItemInfo,
      );
    }

    final double cellW = customIconSize != null
        ? (icon + 44.0).clamp(76.0, 148.0).toDouble()
        : preset.cellWidth;
    final double baseCellH = customIconSize != null
        ? (icon + 60.0).clamp(88.0, 162.0).toDouble()
        : preset.cellHeight;
    return DesktopIconDimensions(
      iconSize: icon,
      cellWidth: cellW,
      cellHeight: baseCellH + extraFontH + infoH,
      fontSize: font,
      labelPosition: labelPosition,
      showItemInfo: showItemInfo,
    );
  }

  final double iconSize;
  final double cellWidth;
  final double cellHeight;
  final double fontSize;
  final DesktopLabelPosition labelPosition;
  final bool showItemInfo;

  @override
  bool operator ==(Object other) =>
      other is DesktopIconDimensions &&
      other.iconSize == iconSize &&
      other.cellWidth == cellWidth &&
      other.cellHeight == cellHeight &&
      other.fontSize == fontSize &&
      other.labelPosition == labelPosition &&
      other.showItemInfo == showItemInfo;

  @override
  int get hashCode => Object.hash(
    iconSize,
    cellWidth,
    cellHeight,
    fontSize,
    labelPosition,
    showItemInfo,
  );
}

/// Sort criteria for auto-arrange and "Sort By" actions.
enum DesktopIconsSortBy {
  name('name'),
  kind('kind'),
  modified('modified'),
  size('size');

  const DesktopIconsSortBy(this.id);
  final String id;

  static DesktopIconsSortBy fromId(String? raw) {
    for (final v in values) {
      if (v.id == raw) return v;
    }
    return DesktopIconsSortBy.name;
  }
}

/// Per-preset default policy for Desktop Icons.
class DesktopIconsPresetPolicy {
  const DesktopIconsPresetPolicy({
    required this.presetId,
    required this.defaultEnabled,
    required this.defaultFlow,
    required this.defaultSize,
    required this.visualStyle,
    required this.defaultShowHome,
    required this.defaultShowTrash,
    required this.defaultShowVolumes,
    required this.defaultUseStacks,
    required this.defaultAutoArrange,
    required this.defaultSnapToGrid,
    required this.macKeybindings,
    this.gridGapX = 10,
    this.gridGapY = 10,
    this.edgePadding = 16,
  });

  final String presetId;
  final bool defaultEnabled;
  final DesktopIconsFlow defaultFlow;
  final DesktopIconsSizePreset defaultSize;
  final DesktopIconsVisualStyle visualStyle;
  final bool defaultShowHome;
  final bool defaultShowTrash;
  final bool defaultShowVolumes;
  final bool defaultUseStacks;
  final bool defaultAutoArrange;
  final bool defaultSnapToGrid;

  /// When true (macOS), `Enter` renames, `Cmd+O` opens, `Cmd+Backspace` trashes.
  /// When false (Win/Linux), `Enter` opens, `F2` renames, `Delete` trashes.
  final bool macKeybindings;

  final double gridGapX;
  final double gridGapY;
  final double edgePadding;

  /// Pure-data menu & sorting traits derived from [visualStyle] so desktop
  /// menus and icon grids never branch on hardcoded preset ID strings.
  bool get usesMacMenuStyle => visualStyle == DesktopIconsVisualStyle.macSplit;
  bool get usesRecycleBinTerminology =>
      visualStyle == DesktopIconsVisualStyle.fluentBox;
  bool get usesOmarchyMenuStyle =>
      visualStyle == DesktopIconsVisualStyle.omarchyMono;
  bool get sortsDirectoriesFirst =>
      visualStyle == DesktopIconsVisualStyle.fluentBox;

  Map<String, Object?> toJson() => <String, Object?>{
    'presetId': presetId,
    'defaultEnabled': defaultEnabled,
    'defaultFlow': defaultFlow.name,
    'defaultSize': defaultSize.id,
    'visualStyle': visualStyle.name,
    'defaultShowHome': defaultShowHome,
    'defaultShowTrash': defaultShowTrash,
    'defaultShowVolumes': defaultShowVolumes,
    'defaultUseStacks': defaultUseStacks,
    'defaultAutoArrange': defaultAutoArrange,
    'defaultSnapToGrid': defaultSnapToGrid,
    'macKeybindings': macKeybindings,
    'gridGapX': gridGapX,
    'gridGapY': gridGapY,
    'edgePadding': edgePadding,
  };

  static DesktopIconsPresetPolicy? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['presetId']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final flowName = raw['defaultFlow']?.toString();
    final flow = DesktopIconsFlow.values.firstWhere(
      (v) => v.name == flowName,
      orElse: () => DesktopIconsFlow.topLeftVertical,
    );
    final styleName = raw['visualStyle']?.toString();
    final style = DesktopIconsVisualStyle.values.firstWhere(
      (v) => v.name == styleName,
      orElse: () => DesktopIconsVisualStyle.capsulePill,
    );
    bool b(String key, bool fallback) {
      final v = raw[key];
      return v is bool ? v : fallback;
    }

    double numClamp(String key, double min, double max, double fallback) {
      final v = raw[key];
      return v is num && v.isFinite ? v.toDouble().clamp(min, max) : fallback;
    }

    return DesktopIconsPresetPolicy(
      presetId: id,
      defaultEnabled: b('defaultEnabled', false),
      defaultFlow: flow,
      defaultSize: DesktopIconsSizePreset.fromId(
        raw['defaultSize']?.toString(),
        DesktopIconsSizePreset.medium,
      ),
      visualStyle: style,
      defaultShowHome: b('defaultShowHome', false),
      defaultShowTrash: b('defaultShowTrash', false),
      defaultShowVolumes: b('defaultShowVolumes', false),
      defaultUseStacks: b('defaultUseStacks', false),
      defaultAutoArrange: b('defaultAutoArrange', false),
      defaultSnapToGrid: b('defaultSnapToGrid', true),
      macKeybindings: b('macKeybindings', false),
      gridGapX: numClamp('gridGapX', 0, 64, 10),
      gridGapY: numClamp('gridGapY', 0, 64, 10),
      edgePadding: numClamp('edgePadding', 0, 64, 16),
    );
  }
}

const DesktopIconsPresetPolicy kMacDesktopIconsPolicy = DesktopIconsPresetPolicy(
  presetId: 'mac',
  defaultEnabled: true,
  defaultFlow: DesktopIconsFlow.topRightVertical,
  defaultSize: DesktopIconsSizePreset.large,
  visualStyle: DesktopIconsVisualStyle.macSplit,
  defaultShowHome: false,
  defaultShowTrash: false,
  defaultShowVolumes: true,
  defaultUseStacks: false,
  defaultAutoArrange: false,
  defaultSnapToGrid: false,
  macKeybindings: true,
  gridGapX: 10,
  gridGapY: 12,
  edgePadding: 18,
);

const DesktopIconsPresetPolicy kTaskbarDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'taskbar',
      defaultEnabled: true,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.fluentBox,
      defaultShowHome: true,
      defaultShowTrash: true,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 8,
      gridGapY: 8,
      edgePadding: 12,
    );

const DesktopIconsPresetPolicy kMaterialDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'material',
      defaultEnabled: true,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.materialTonal,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: true,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

const DesktopIconsPresetPolicy kCapsuleDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'capsule',
      defaultEnabled: true,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.capsulePill,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

const DesktopIconsPresetPolicy kOmarchyDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'omarchy',
      defaultEnabled: false,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.omarchyMono,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: true,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 8,
      gridGapY: 8,
      edgePadding: 12,
    );

const DesktopIconsPresetPolicy kGnomeDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'gnome',
      defaultEnabled: false,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.capsulePill,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

const DesktopIconsPresetPolicy kPlasmaDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'plasma',
      defaultEnabled: true,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.fluentBox,
      defaultShowHome: true,
      defaultShowTrash: true,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 14,
    );

const DesktopIconsPresetPolicy kCosmicDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'cosmic',
      defaultEnabled: false,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.capsulePill,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

const DesktopIconsPresetPolicy kDuxDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'dux',
      defaultEnabled: false,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.materialTonal,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

const DesktopIconsPresetPolicy kNoctaliaDesktopIconsPolicy =
    DesktopIconsPresetPolicy(
      presetId: 'noctalia',
      defaultEnabled: false,
      defaultFlow: DesktopIconsFlow.topLeftVertical,
      defaultSize: DesktopIconsSizePreset.medium,
      visualStyle: DesktopIconsVisualStyle.capsulePill,
      defaultShowHome: false,
      defaultShowTrash: false,
      defaultShowVolumes: false,
      defaultUseStacks: false,
      defaultAutoArrange: false,
      defaultSnapToGrid: true,
      macKeybindings: false,
      gridGapX: 10,
      gridGapY: 10,
      edgePadding: 16,
    );

/// Resolves the canonical [DesktopIconsPresetPolicy] for any built-in or
/// legacy-aliased shell preset ID.
DesktopIconsPresetPolicy desktopIconsPolicyForPreset(String presetId) {
  return switch (presetId.trim().toLowerCase()) {
    'taskbar' || 'windows' => kTaskbarDesktopIconsPolicy,
    'plasma' => kPlasmaDesktopIconsPolicy,
    'gnome' => kGnomeDesktopIconsPolicy,
    'cosmic' => kCosmicDesktopIconsPolicy,
    'dux' => kDuxDesktopIconsPolicy,
    'material' || 'dms' => kMaterialDesktopIconsPolicy,
    'noctalia' => kNoctaliaDesktopIconsPolicy,
    'capsule' || 'caelestia' => kCapsuleDesktopIconsPolicy,
    'omarchy' => kOmarchyDesktopIconsPolicy,
    _ => kMacDesktopIconsPolicy,
  };
}

/// Pure-Dart immutable rectangle used by the desktop icons grid engine.
class DesktopGridRect {
  const DesktopGridRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width * 0.5;
  double get centerY => top + height * 0.5;

  bool overlaps(DesktopGridRect other) {
    if (width <= 0 || height <= 0 || other.width <= 0 || other.height <= 0) {
      return false;
    }
    return left < other.right &&
        right > other.left &&
        top < other.bottom &&
        bottom > other.top;
  }

  bool containsPoint(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  @override
  bool operator ==(Object other) =>
      other is DesktopGridRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);
}

/// Zero-indexed `(col, row)` coordinate on the desktop icon grid.
///
/// Column `0` is always the **start column** for the active [DesktopIconsFlow]:
/// - for [DesktopIconsFlow.topRightVertical], `col == 0` is the right-most column;
/// - for [DesktopIconsFlow.topLeftVertical], `col == 0` is the left-most column.
/// Storing coordinates relative to the flow origin ensures icons stay pinned to
/// the right edge when resizing a macOS-style monitor!
class DesktopGridCoord {
  const DesktopGridCoord(this.col, this.row);

  final int col;
  final int row;

  @override
  bool operator ==(Object other) =>
      other is DesktopGridCoord && other.col == col && other.row == row;

  @override
  int get hashCode => Object.hash(col, row);

  @override
  String toString() => 'DesktopGridCoord($col, $row)';
}

/// Arbitrary workArea-relative pixel coordinate `(dx, dy)` representing the
/// top-left corner of a desktop icon tile in macOS-style freeform placement
/// mode (`snapToGrid == false`).
class DesktopFreePos {
  const DesktopFreePos(this.dx, this.dy);

  final double dx;
  final double dy;

  @override
  bool operator ==(Object other) =>
      other is DesktopFreePos && other.dx == dx && other.dy == dy;

  @override
  int get hashCode => Object.hash(dx, dy);

  @override
  String toString() => 'DesktopFreePos(${dx.toStringAsFixed(1)}, ${dy.toStringAsFixed(1)})';
}

/// Computed grid geometry derived from an output's [workArea] and icon metrics.
class DesktopGridMetrics {
  const DesktopGridMetrics({
    required this.workArea,
    required this.flow,
    required this.cols,
    required this.rows,
    required this.cellWidth,
    required this.cellHeight,
    required this.stepX,
    required this.stepY,
    required this.edgePadding,
  });

  final DesktopGridRect workArea;
  final DesktopIconsFlow flow;
  final int cols;
  final int rows;
  final double cellWidth;
  final double cellHeight;
  final double stepX;
  final double stepY;
  final double edgePadding;

  bool get isValid => cols > 0 && rows > 0;

  bool inBounds(DesktopGridCoord c) =>
      c.col >= 0 && c.col < cols && c.row >= 0 && c.row < rows;

  /// Resolves the exact local-to-output rectangle for grid cell [coord].
  DesktopGridRect rectForCell(DesktopGridCoord coord) {
    final top = workArea.top + edgePadding + coord.row * stepY;
    final left = switch (flow) {
      DesktopIconsFlow.topLeftVertical =>
        workArea.left + edgePadding + coord.col * stepX,
      DesktopIconsFlow.topRightVertical =>
        workArea.right - edgePadding - cellWidth - coord.col * stepX,
    };
    return DesktopGridRect(left, top, cellWidth, cellHeight);
  }

  /// Converts an arbitrary pointer position `(x, y)` into the clamped nearest
  /// grid coordinate.
  DesktopGridCoord cellForPoint(double x, double y) {
    if (!isValid) return const DesktopGridCoord(0, 0);
    final rawRow =
        ((y - (workArea.top + edgePadding) - cellHeight * 0.5) / stepY).round();
    final rawCol = switch (flow) {
      DesktopIconsFlow.topLeftVertical =>
        ((x - (workArea.left + edgePadding) - cellWidth * 0.5) / stepX).round(),
      DesktopIconsFlow.topRightVertical =>
        ((workArea.right - edgePadding - cellWidth * 0.5 - x) / stepX).round(),
    };
    return DesktopGridCoord(
      rawCol.clamp(0, cols - 1),
      rawRow.clamp(0, rows - 1),
    );
  }
}

/// Output of one deterministic [DesktopIconsGridEngine.layout] pass.
class DesktopIconsLayoutResult {
  const DesktopIconsLayoutResult({
    required this.metrics,
    required this.coords,
    required this.rects,
    required this.blockedCells,
  });

  final DesktopGridMetrics metrics;
  final Map<String, DesktopGridCoord> coords;
  final Map<String, DesktopGridRect> rects;
  final Set<DesktopGridCoord> blockedCells;
}

/// Pure-Dart deterministic grid engine for desktop icons.
abstract final class DesktopIconsGridEngine {
  /// Guards against transient `0x0` or degenerate geometries reported during
  /// DPMS sleep, monitor hotplug, or Wayland output reconfiguration.
  static bool isValidDisplaySize(double width, double height) =>
      width.isFinite && height.isFinite && width >= 200 && height >= 200;

  /// Canonical per-monitor + per-resolution persistence key (`HDMI-A-1@1920x1080`).
  static String layoutKeyForOutput(
    String outputName,
    double width,
    double height,
  ) => '${outputName.trim()}@${width.round()}x${height.round()}';

  /// Computes grid dimensions inside [workArea] using [sizePreset] (or
  /// optional continuous [dimensions]) and gaps.
  static DesktopGridMetrics computeMetrics({
    required DesktopGridRect workArea,
    required DesktopIconsFlow flow,
    required DesktopIconsSizePreset sizePreset,
    DesktopIconDimensions? dimensions,
    double gapX = 10,
    double gapY = 10,
    double edgePadding = 16,
  }) {
    final cellW = dimensions?.cellWidth ?? sizePreset.cellWidth;
    final cellH = dimensions?.cellHeight ?? sizePreset.cellHeight;
    if (!isValidDisplaySize(workArea.width, workArea.height)) {
      return DesktopGridMetrics(
        workArea: workArea,
        flow: flow,
        cols: 0,
        rows: 0,
        cellWidth: cellW,
        cellHeight: cellH,
        stepX: cellW + gapX,
        stepY: cellH + gapY,
        edgePadding: edgePadding,
      );
    }
    final usableW = math.max(0.0, workArea.width - edgePadding * 2);
    final usableH = math.max(0.0, workArea.height - edgePadding * 2);
    final stepX = cellW + gapX;
    final stepY = cellH + gapY;
    final cols = math.max(1, ((usableW + gapX) / stepX).floor());
    final rows = math.max(1, ((usableH + gapY) / stepY).floor());
    return DesktopGridMetrics(
      workArea: workArea,
      flow: flow,
      cols: cols,
      rows: rows,
      cellWidth: cellW,
      cellHeight: cellH,
      stepX: stepX,
      stepY: stepY,
      edgePadding: edgePadding,
    );
  }

  /// Marks every grid cell whose rect intersects any desktop widget rect in
  /// [avoidRects] as blocked so desktop icons never render underneath widgets.
  static Set<DesktopGridCoord> computeBlockedCells(
    DesktopGridMetrics metrics,
    Iterable<DesktopGridRect> avoidRects,
  ) {
    final blocked = <DesktopGridCoord>{};
    if (!metrics.isValid) return blocked;
    final list = avoidRects.toList(growable: false);
    if (list.isEmpty) return blocked;
    for (var col = 0; col < metrics.cols; col++) {
      for (var row = 0; row < metrics.rows; row++) {
        final coord = DesktopGridCoord(col, row);
        final rect = metrics.rectForCell(coord);
        for (final avoid in list) {
          if (rect.overlaps(avoid)) {
            blocked.add(coord);
            break;
          }
        }
      }
    }
    return blocked;
  }

  /// Clamps a workArea-relative freeform top-left `(dx, dy)` inside the safe
  /// bounds of [metrics.workArea] so icons never clip under panels or off-edge.
  static DesktopFreePos clampFreePos({
    required double dx,
    required double dy,
    required DesktopGridMetrics metrics,
  }) {
    const margin = 4.0;
    final maxX = math.max(margin, metrics.workArea.width - metrics.cellWidth - margin);
    final maxY = math.max(margin, metrics.workArea.height - metrics.cellHeight - margin);
    final safeX = dx.isFinite ? dx.clamp(margin, maxX).toDouble() : margin;
    final safeY = dy.isFinite ? dy.clamp(margin, maxY).toDouble() : margin;
    return DesktopFreePos(safeX, safeY);
  }

  /// Resolves the output-local rectangle for a workArea-relative freeform [pos].
  static DesktopGridRect rectForFreePos(
    DesktopFreePos pos,
    DesktopGridMetrics metrics,
  ) {
    final clamped = clampFreePos(dx: pos.dx, dy: pos.dy, metrics: metrics);
    return DesktopGridRect(
      metrics.workArea.left + clamped.dx,
      metrics.workArea.top + clamped.dy,
      metrics.cellWidth,
      metrics.cellHeight,
    );
  }

  /// Deterministic slot layout supporting both macOS-style freeform pixel
  /// placement (`snapToGrid == false`) and integer grid snapping
  /// (`snapToGrid == true`), while resolving out-of-bounds, blocked, or
  /// colliding cells cleanly.
  static DesktopIconsLayoutResult layout({
    required List<String> orderedIds,
    required DesktopGridMetrics metrics,
    Map<String, DesktopGridCoord> savedCoords = const <String, DesktopGridCoord>{},
    Map<String, DesktopFreePos> savedFreePositions =
        const <String, DesktopFreePos>{},
    bool autoArrange = false,
    bool snapToGrid = true,
    Iterable<DesktopGridRect> avoidRects = const <DesktopGridRect>[],
  }) {
    final blocked = computeBlockedCells(metrics, avoidRects);
    if (!metrics.isValid || orderedIds.isEmpty) {
      return DesktopIconsLayoutResult(
        metrics: metrics,
        coords: const <String, DesktopGridCoord>{},
        rects: const <String, DesktopGridRect>{},
        blockedCells: blocked,
      );
    }

    final coords = <String, DesktopGridCoord>{};
    final rects = <String, DesktopGridRect>{};
    final occupied = <DesktopGridCoord>{};

    // Pass 1: honor saved positions when not auto-arranging.
    final unplaced = <String>[];
    if (!autoArrange && !snapToGrid) {
      for (final id in orderedIds) {
        final freePos = savedFreePositions[id];
        if (freePos != null) {
          final rect = rectForFreePos(freePos, metrics);
          final approx = metrics.cellForPoint(rect.centerX, rect.centerY);
          coords[id] = approx;
          rects[id] = rect;
          // Mark overlapped cells occupied so newly arrived unplaced items do
          // not spawn directly underneath an explicitly placed freeform icon.
          for (var col = 0; col < metrics.cols; col++) {
            for (var row = 0; row < metrics.rows; row++) {
              final c = DesktopGridCoord(col, row);
              if (metrics.rectForCell(c).overlaps(rect)) {
                occupied.add(c);
              }
            }
          }
          continue;
        }
        final saved = savedCoords[id];
        if (saved != null &&
            metrics.inBounds(saved) &&
            !blocked.contains(saved) &&
            !occupied.contains(saved)) {
          coords[id] = saved;
          rects[id] = metrics.rectForCell(saved);
          occupied.add(saved);
        } else {
          unplaced.add(id);
        }
      }
    } else if (!autoArrange) {
      for (final id in orderedIds) {
        final saved = savedCoords[id];
        if (saved != null &&
            metrics.inBounds(saved) &&
            !blocked.contains(saved) &&
            !occupied.contains(saved)) {
          coords[id] = saved;
          rects[id] = metrics.rectForCell(saved);
          occupied.add(saved);
          continue;
        }
        // When toggling Snap to Grid ON from Freeform mode, snap each icon to
        // the nearest free cell to its current freeform position instead of
        // scrambling its location.
        final freePos = savedFreePositions[id];
        if (freePos != null) {
          final freeRect = rectForFreePos(freePos, metrics);
          final snapped = nearestFreeCellForPoint(
            x: freeRect.centerX,
            y: freeRect.centerY,
            metrics: metrics,
            occupied: occupied,
            blocked: blocked,
          );
          if (snapped != null) {
            coords[id] = snapped;
            rects[id] = metrics.rectForCell(snapped);
            occupied.add(snapped);
            continue;
          }
        }
        unplaced.add(id);
      }
    } else {
      unplaced.addAll(orderedIds);
    }

    // Pass 2: pack remaining items in column-major flow order, skipping blocked & occupied cells.
    final freeSlots = <DesktopGridCoord>[];
    for (var col = 0; col < metrics.cols; col++) {
      for (var row = 0; row < metrics.rows; row++) {
        final c = DesktopGridCoord(col, row);
        if (!blocked.contains(c) && !occupied.contains(c)) {
          freeSlots.add(c);
        }
      }
    }
    // Extreme fallback: if widgets cover the entire desktop, allow blocked cells last.
    if (freeSlots.length < unplaced.length) {
      for (var col = 0; col < metrics.cols; col++) {
        for (var row = 0; row < metrics.rows; row++) {
          final c = DesktopGridCoord(col, row);
          if (blocked.contains(c) && !occupied.contains(c)) {
            freeSlots.add(c);
          }
        }
      }
    }

    var cursor = 0;
    for (final id in unplaced) {
      if (cursor >= freeSlots.length) break;
      final slot = freeSlots[cursor++];
      coords[id] = slot;
      rects[id] = metrics.rectForCell(slot);
      occupied.add(slot);
    }

    return DesktopIconsLayoutResult(
      metrics: metrics,
      coords: coords,
      rects: rects,
      blockedCells: blocked,
    );
  }

  /// Resolves a drag-drop target point `(x, y)` to the nearest free unblocked
  /// grid cell using deterministic Manhattan-distance spiral search.
  static DesktopGridCoord? nearestFreeCellForPoint({
    required double x,
    required double y,
    required DesktopGridMetrics metrics,
    required Set<DesktopGridCoord> occupied,
    required Set<DesktopGridCoord> blocked,
  }) {
    if (!metrics.isValid) return null;
    final target = metrics.cellForPoint(x, y);
    if (!occupied.contains(target) && !blocked.contains(target)) {
      return target;
    }
    DesktopGridCoord? best;
    var bestScore = double.infinity;
    for (var col = 0; col < metrics.cols; col++) {
      for (var row = 0; row < metrics.rows; row++) {
        final c = DesktopGridCoord(col, row);
        if (occupied.contains(c) || blocked.contains(c)) continue;
        final rect = metrics.rectForCell(c);
        final dx = rect.centerX - x;
        final dy = rect.centerY - y;
        final distSq = dx * dx + dy * dy;
        if (distSq < bestScore) {
          bestScore = distSq;
          best = c;
        }
      }
    }
    return best;
  }

  /// Returns all item IDs whose tile rect intersects the rubber-band marquee.
  static Set<String> idsIntersectingMarquee(
    Map<String, DesktopGridRect> rects,
    DesktopGridRect marquee,
  ) {
    final hits = <String>{};
    for (final entry in rects.entries) {
      if (entry.value.overlaps(marquee)) hits.add(entry.key);
    }
    return hits;
  }

  /// Spatial keyboard navigation (`dx, dy` in `{-1, 0, 1}`) from [currentId].
  static String? nextIdForArrow({
    required String? currentId,
    required Map<String, DesktopGridRect> rects,
    required int dx,
    required int dy,
  }) {
    if (rects.isEmpty) return null;
    final cur = currentId != null ? rects[currentId] : null;
    if (cur == null) return rects.keys.first;
    String? bestId;
    var bestScore = double.infinity;
    for (final entry in rects.entries) {
      if (entry.key == currentId) continue;
      final r = entry.value;
      final vx = r.centerX - cur.centerX;
      final vy = r.centerY - cur.centerY;
      final primary = dx != 0 ? vx * dx : vy * dy;
      if (primary <= 4.0) continue;
      final cross = dx != 0 ? vy.abs() : vx.abs();
      // Strongly prefer items aligned on the same row/column.
      final score = primary + cross * 2.5;
      if (score < bestScore) {
        bestScore = score;
        bestId = entry.key;
      }
    }
    return bestId ?? currentId;
  }
}

/// Pure-Dart timing and progress schedule for macOS-style spring-loaded
/// desktop folders (opt-in, calm grace period before showing ring progress).
abstract final class DesktopSpringLoadSchedule {
  static const int minDelayMs = 500;
  static const int maxDelayMs = 2000;
  static const int defaultDelayMs = 1000;
  static const int blinkStepMs = 60;

  /// Clamps a persisted or user-configured spring-loading delay into the safe
  /// `500..2000 ms` range.
  static int clampDelayMs(int ms) => ms.clamp(minDelayMs, maxDelayMs);

  /// Calm initial hover window during which a quick drop-into-folder shows only
  /// steady highlight with no countdown ring (`~35%` of total delay, clamped to
  /// `200..420 ms`).
  static int graceDelayMs(int totalDelayMs) {
    final total = clampDelayMs(totalDelayMs);
    return (total * 0.35).round().clamp(200, 420);
  }

  /// Returns smooth `[0.0, 1.0]` ring progress for [elapsedMs] out of
  /// [totalDelayMs], staying at `0.0` during [graceDelayMs] so quick drops
  /// never flash an anxious countdown ring.
  static double ringProgress({
    required int elapsedMs,
    required int totalDelayMs,
  }) {
    final total = clampDelayMs(totalDelayMs);
    final grace = graceDelayMs(total);
    if (elapsedMs <= grace) return 0.0;
    if (elapsedMs >= total) return 1.0;
    final span = total - grace;
    if (span <= 0) return 1.0;
    final t = (elapsedMs - grace) / span;
    // Gentle ease-out curve so the ring fills calmly instead of feeling rushed.
    return (1.0 - (1.0 - t) * (1.0 - t)).clamp(0.0, 1.0);
  }
}
