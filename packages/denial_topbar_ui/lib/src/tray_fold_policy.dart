/// Pure-Dart tray folding policy, 4-edge chevron direction resolver, preset
/// default vs user override rules, attention popout filtering, and
/// bidirectional overflow drag/tier helpers.
///
/// Kept 100% Flutter-free so pure-Dart unit tests can verify every edge,
/// preset, serialization, and drag-mutation rule directly.
library;

import 'dart:math' as math;

import 'tray_collapse.dart';

/// Host screen edge where the bar or taskbar hosting the tray resides.
enum TrayHostEdge {
  top,
  bottom,
  left,
  right;

  bool get isHorizontal => this == top || this == bottom;

  static TrayHostEdge parse(
    Object? value, {
    TrayHostEdge fallback = TrayHostEdge.top,
  }) => switch (value) {
    'top' => TrayHostEdge.top,
    'bottom' => TrayHostEdge.bottom,
    'left' => TrayHostEdge.left,
    'right' => TrayHostEdge.right,
    _ => fallback,
  };
}

/// Customizable visual glyph style for the tray fold trigger button.
enum BarTrayChevronStyle {
  /// Automatically points inward away from the host screen edge:
  /// bottom -> `^` (up), top -> `v` (down), left -> `>` (right), right -> `<` (left).
  autoEdge,

  /// macOS Bartender double chevron (`<<` / `>>`).
  doubleChevron,

  /// Minimal ellipsis / dot trigger.
  dots,

  /// Auto-hiding minimal trigger that reveals on hover, open, or arrange mode.
  autoHide;

  String get key => name;

  static BarTrayChevronStyle parse(
    Object? value, {
    BarTrayChevronStyle fallback = BarTrayChevronStyle.autoEdge,
  }) => switch (value) {
    'autoEdge' || 'auto' || 'chevron' => BarTrayChevronStyle.autoEdge,
    'doubleChevron' || 'double' || 'bartender' =>
      BarTrayChevronStyle.doubleChevron,
    'dots' || 'ellipsis' || 'dot' => BarTrayChevronStyle.dots,
    'autoHide' || 'hidden' || 'none' => BarTrayChevronStyle.autoHide,
    _ => fallback,
  };

  /// Parses an optional user override (`null` or `'followPreset'` returns `null`).
  static BarTrayChevronStyle? parseNullable(Object? value) {
    if (value == null || value == '' || value == 'followPreset') return null;
    return switch (value) {
      'autoEdge' || 'auto' || 'chevron' => BarTrayChevronStyle.autoEdge,
      'doubleChevron' || 'double' || 'bartender' =>
        BarTrayChevronStyle.doubleChevron,
      'dots' || 'ellipsis' || 'dot' => BarTrayChevronStyle.dots,
      'autoHide' || 'hidden' || 'none' => BarTrayChevronStyle.autoHide,
      _ => null,
    };
  }
}

/// Semantic icon glyph chosen by [resolveTrayChevronGlyph].
enum TrayChevronGlyphKind {
  chevronUp,
  chevronDown,
  chevronLeft,
  chevronRight,
  doubleChevronLeft,
  doubleChevronRight,
  dots,
}

/// Resolved resting glyph, active (expanded) glyph, and animation parameters
/// for a tray fold trigger on [TrayHostEdge].
class TrayChevronResolution {
  const TrayChevronResolution({
    required this.baseGlyph,
    required this.effectiveGlyph,
    required this.openTurns,
    required this.quarterTurns,
    required this.autoHideWhenIdle,
  });

  /// Resting (collapsed) glyph drawn inside an `AnimatedRotation`.
  final TrayChevronGlyphKind baseGlyph;

  /// Effective visual direction for the requested `expanded` state.
  final TrayChevronGlyphKind effectiveGlyph;

  /// Rotation turns applied when expanded (typically `0.5` for a 180-degree flip).
  final double openTurns;

  /// Quarter turns applied to orient double-chevrons on vertical bars.
  final int quarterTurns;

  /// Whether the handle should fade out when idle, closed, and unhovered.
  final bool autoHideWhenIdle;
}

TrayChevronGlyphKind _edgeChevronBase(TrayHostEdge edge) => switch (edge) {
  TrayHostEdge.bottom => TrayChevronGlyphKind.chevronUp,
  TrayHostEdge.top => TrayChevronGlyphKind.chevronDown,
  TrayHostEdge.left => TrayChevronGlyphKind.chevronRight,
  TrayHostEdge.right => TrayChevronGlyphKind.chevronLeft,
};

TrayChevronGlyphKind _flipChevron(TrayChevronGlyphKind kind) => switch (kind) {
  TrayChevronGlyphKind.chevronUp => TrayChevronGlyphKind.chevronDown,
  TrayChevronGlyphKind.chevronDown => TrayChevronGlyphKind.chevronUp,
  TrayChevronGlyphKind.chevronLeft => TrayChevronGlyphKind.chevronRight,
  TrayChevronGlyphKind.chevronRight => TrayChevronGlyphKind.chevronLeft,
  TrayChevronGlyphKind.doubleChevronLeft =>
    TrayChevronGlyphKind.doubleChevronRight,
  TrayChevronGlyphKind.doubleChevronRight =>
    TrayChevronGlyphKind.doubleChevronLeft,
  TrayChevronGlyphKind.dots => TrayChevronGlyphKind.dots,
};

/// Resolves the exact chevron glyph and rotation for [edge], [chevronStyle],
/// and [expanded] state.
///
/// On a bottom taskbar (`TrayHostEdge.bottom`) with [BarTrayChevronStyle.autoEdge]:
/// - collapsed (`expanded: false`) -> `chevronUp` (`^`)
/// - expanded (`expanded: true`) -> `chevronDown` (`v`, animated via `openTurns: 0.5`).
TrayChevronResolution resolveTrayChevronGlyph({
  required TrayHostEdge edge,
  required BarTrayChevronStyle chevronStyle,
  required bool expanded,
}) {
  switch (chevronStyle) {
    case BarTrayChevronStyle.autoEdge:
      final base = _edgeChevronBase(edge);
      return TrayChevronResolution(
        baseGlyph: base,
        effectiveGlyph: expanded ? _flipChevron(base) : base,
        openTurns: 0.5,
        quarterTurns: 0,
        autoHideWhenIdle: false,
      );
    case BarTrayChevronStyle.doubleChevron:
      const base = TrayChevronGlyphKind.doubleChevronLeft;
      return TrayChevronResolution(
        baseGlyph: base,
        effectiveGlyph: expanded
            ? TrayChevronGlyphKind.doubleChevronRight
            : TrayChevronGlyphKind.doubleChevronLeft,
        openTurns: 0.0,
        quarterTurns: edge.isHorizontal ? 0 : 1,
        autoHideWhenIdle: false,
      );
    case BarTrayChevronStyle.dots:
      return const TrayChevronResolution(
        baseGlyph: TrayChevronGlyphKind.dots,
        effectiveGlyph: TrayChevronGlyphKind.dots,
        openTurns: 0.0,
        quarterTurns: 0,
        autoHideWhenIdle: false,
      );
    case BarTrayChevronStyle.autoHide:
      final base = _edgeChevronBase(edge);
      return TrayChevronResolution(
        baseGlyph: base,
        effectiveGlyph: expanded ? _flipChevron(base) : base,
        openTurns: 0.5,
        quarterTurns: 0,
        autoHideWhenIdle: true,
      );
  }
}

/// Canonical preset defaults for tray folding behavior.
class TrayFoldPresetDefaults {
  const TrayFoldPresetDefaults({
    required this.foldKey,
    required this.chevronStyle,
    required this.popoutOnAttention,
  });

  /// Canonical `BarTrayFold.key` (`inline`, `popover`, `labeledDrawer`,
  /// `floatingBar`, `controlCenter`).
  final String foldKey;
  final BarTrayChevronStyle chevronStyle;
  final bool popoutOnAttention;
}

/// Returns the default tray folding policy for a built-in shell preset ID.
TrayFoldPresetDefaults trayFoldDefaultsForPreset(String presetId) {
  final id = presetId.trim().toLowerCase();
  return switch (id) {
    'windows' || 'taskbar' => const TrayFoldPresetDefaults(
      foldKey: 'popover',
      chevronStyle: BarTrayChevronStyle.autoEdge,
      popoutOnAttention: true,
    ),
    'mac' || 'macos' || 'denial' || 'cutefish' => const TrayFoldPresetDefaults(
      foldKey: 'inline',
      chevronStyle: BarTrayChevronStyle.doubleChevron,
      popoutOnAttention: false,
    ),
    'cosmic' || 'noctalia' || 'plasma' => const TrayFoldPresetDefaults(
      foldKey: 'labeledDrawer',
      chevronStyle: BarTrayChevronStyle.autoEdge,
      popoutOnAttention: true,
    ),
    'segments' || 'unified' => const TrayFoldPresetDefaults(
      foldKey: 'floatingBar',
      chevronStyle: BarTrayChevronStyle.autoEdge,
      popoutOnAttention: false,
    ),
    _ => const TrayFoldPresetDefaults(
      foldKey: 'inline',
      chevronStyle: BarTrayChevronStyle.autoEdge,
      popoutOnAttention: false,
    ),
  };
}

/// Resolves the effective tray chevron style from user override, pure-data
/// [chromeStyle] token (when an external desktop style is active), preset
/// defaults, popup vs inline mode, and legacy divider style.
BarTrayChevronStyle resolveEffectiveTrayChevronStyle({
  required String presetId,
  required bool popupMode,
  BarTrayChevronStyle? userOverride,
  String? chromeStyle,
  String legacyDividerStyleKey = 'chevron',
}) {
  if (userOverride != null) return userOverride;
  if (!popupMode) {
    if (legacyDividerStyleKey == 'dot') return BarTrayChevronStyle.dots;
    if (legacyDividerStyleKey == 'none') return BarTrayChevronStyle.autoHide;
    return BarTrayChevronStyle.doubleChevron;
  }
  final effectiveId =
      (chromeStyle != null && chromeStyle.trim().isNotEmpty)
      ? chromeStyle.trim()
      : presetId;
  final presetDefault = trayFoldDefaultsForPreset(effectiveId).chevronStyle;
  if (presetDefault == BarTrayChevronStyle.doubleChevron) {
    return BarTrayChevronStyle.autoEdge;
  }
  return presetDefault;
}

/// Filters [foldedKeys] to the subset currently flagged in [attentionKeys]
/// when [popoutEnabled] is active, allowing urgent folded icons to surface
/// temporarily on the visible bar.
Set<String> resolveAttentionPopoutKeys({
  required Iterable<String> foldedKeys,
  required Set<String> attentionKeys,
  required bool popoutEnabled,
}) {
  if (!popoutEnabled || attentionKeys.isEmpty) return const <String>{};
  final surfaced = <String>{};
  for (final raw in foldedKeys) {
    final key = raw.trim();
    if (key.isNotEmpty && attentionKeys.contains(key)) {
      surfaced.add(key);
    }
  }
  return Set<String>.unmodifiable(surfaced);
}

/// Promotes [key] out of the overflow grid into the always-visible tray tier
/// (`TrayItemTier.shown`), preserving custom order cleanly.
TrayRulesUpdate promoteTrayItemToBar({
  required String key,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) => setTrayItemTier(
  key: key,
  tier: TrayItemTier.shown,
  order: order,
  shown: shown,
  hidden: hidden,
  alwaysHidden: alwaysHidden,
  never: never,
);

/// Folds a visible tray item [key] into the overflow grid (`TrayItemTier.hidden`).
/// Protected keys (`status.controlcenter`, `status.tray`) stay visible.
TrayRulesUpdate foldTrayItemToOverflow({
  required String key,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) => setTrayItemTier(
  key: key,
  tier: TrayItemTier.hidden,
  order: order,
  shown: shown,
  hidden: hidden,
  alwaysHidden: alwaysHidden,
  never: never,
);

/// Permanently hides [key] from both bar and overflow grid (`TrayItemTier.never`).
TrayRulesUpdate hideTrayItemCompletely({
  required String key,
  required List<String> order,
  required Set<String> shown,
  required Set<String> hidden,
  required Set<String> alwaysHidden,
  required Set<String> never,
}) => setTrayItemTier(
  key: key,
  tier: TrayItemTier.never,
  order: order,
  shown: shown,
  hidden: hidden,
  alwaysHidden: alwaysHidden,
  never: never,
);

/// Sizing metrics for the Windows 11 compact 3-4 column square-tile overflow
/// popover.
class TrayOverflowGridMetrics {
  const TrayOverflowGridMetrics({
    required this.columns,
    required this.cellSize,
    required this.gap,
    required this.padding,
    required this.popupWidth,
  });

  final int columns;
  final double cellSize;
  final double gap;
  final double padding;
  final double popupWidth;

  /// Computes crisp Windows 11 grid dimensions for [itemCount] overflow items:
  /// - 1..3 items -> `itemCount` columns (or min 3-column aesthetic width)
  /// - 4..9 items -> 3 or 4 columns (`itemCount <= 3` -> itemCount, `4..6` -> 3 or 4, `>= 4` -> 4)
  /// - Default Windows 11 overflow uses up to 4 columns of `36x36` tiles.
  static TrayOverflowGridMetrics compute({
    required int itemCount,
    double density = 1.0,
    bool hasFooterControls = false,
  }) {
    final d = density.clamp(0.85, 1.25);
    final cell = (36.0 * d).roundToDouble();
    final gap = (4.0 * d).roundToDouble();
    final padding = (10.0 * d).roundToDouble();
    final int cols;
    if (itemCount <= 0) {
      cols = 3;
    } else if (itemCount <= 3) {
      cols = itemCount;
    } else if (itemCount == 4) {
      cols = 4;
    } else if (itemCount <= 6) {
      cols = 3;
    } else {
      cols = 4;
    }
    final gridWidth = cols * cell + math.max(0, cols - 1) * gap + padding * 2;
    final minWidth = hasFooterControls ? 148.0 * d : (itemCount <= 0 ? 184.0 : gridWidth);
    return TrayOverflowGridMetrics(
      columns: cols,
      cellSize: cell,
      gap: gap,
      padding: padding,
      popupWidth: math.max(gridWidth, minWidth),
    );
  }
}
