import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../bar_settings.dart' show BarShape;

/// Subtle interactive grab badge placed along the inner edge of a live shell
/// surface (Top Bar or Dock) during Live Desktop Edit Mode.
///
/// Clicking selects the surface and pops open [DesktopEditSurfaceToolbar] right
/// beside it; dragging immediately starts live screen-edge snap relocation.
class DesktopEditSurfaceHandleChip extends StatelessWidget {
  const DesktopEditSurfaceHandleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.onEdgeDragStart,
    required this.onEdgeDragUpdate,
    required this.onEdgeDragEnd,
    required this.onEdgeDragCancel,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final GestureDragStartCallback onEdgeDragStart;
  final GestureDragUpdateCallback onEdgeDragUpdate;
  final GestureDragEndCallback onEdgeDragEnd;
  final VoidCallback onEdgeDragCancel;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final fg = selected ? style.onAccent(theme) : theme.colors.textPrimary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onEdgeDragStart,
      onPanUpdate: onEdgeDragUpdate,
      onPanEnd: onEdgeDragEnd,
      onPanCancel: onEdgeDragCancel,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: !selected,
          semanticSelected: selected,
          shape: BorderRadius.circular(style.corner(11)),
          child: GlassCard(
            radius: style.corner(11),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: selected ? accent : accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(style.corner(11)),
                border: Border.all(
                  color: accent.withValues(alpha: selected ? 0.9 : 0.42),
                  width: 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.drag_indicator_rounded, size: 13, color: fg),
                  const SizedBox(width: 4),
                  Icon(icon, size: 13, color: fg),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: KitTypography.caption.copyWith(
                      fontSize: 11.5 * style.fontScale,
                      fontWeight: FontWeight.w600,
                      color: fg,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// KDE Plasma-style contextual floating toolbar anchored right beside the
/// currently selected surface (`bar`, `island`, `dock`, or multi-selected
/// desktop widgets).
class DesktopEditSurfaceToolbar extends StatelessWidget {
  const DesktopEditSurfaceToolbar({
    required this.selectionKind,
    required this.barEdge,
    required this.barShape,
    required this.barHeight,
    required this.islandVisible,
    required this.islandHoverExpand,
    required this.dockEnabled,
    required this.dockPosition,
    required this.dockVisibility,
    required this.dockShape,
    required this.dockIconSize,
    required this.selectedWidgetCount,
    required this.gridEnabled,
    required this.onBarEdgeChanged,
    required this.onBarShapeChanged,
    required this.onBarHeightChanged,
    required this.onToggleIsland,
    required this.onToggleIslandHover,
    required this.onOpenBarModulesDrawer,
    required this.onToggleDock,
    required this.onDockPositionChanged,
    required this.onDockShapeChanged,
    required this.onDockVisibilityChanged,
    required this.onDockIconSizeChanged,
    required this.onToggleGrid,
    required this.onDuplicateSelectedWidgets,
    required this.onDeleteSelectedWidgets,
    required this.onEdgeDragStart,
    required this.onEdgeDragUpdate,
    required this.onEdgeDragEnd,
    required this.onEdgeDragCancel,
    required this.onOpenMoreSettings,
    required this.onClose,
    super.key,
  });

  final String selectionKind; // 'bar' | 'island' | 'dock' | 'widgets'
  final PanelEdge barEdge;
  final BarShape barShape;
  final double barHeight;
  final bool islandVisible;
  final bool islandHoverExpand;
  final bool dockEnabled;
  final String dockPosition;
  final String dockVisibility;
  final String dockShape;
  final double dockIconSize;
  final int selectedWidgetCount;
  final bool gridEnabled;
  final ValueChanged<PanelEdge> onBarEdgeChanged;
  final ValueChanged<BarShape> onBarShapeChanged;
  final ValueChanged<double> onBarHeightChanged;
  final ValueChanged<bool> onToggleIsland;
  final ValueChanged<bool> onToggleIslandHover;
  final VoidCallback onOpenBarModulesDrawer;
  final ValueChanged<bool> onToggleDock;
  final ValueChanged<String> onDockPositionChanged;
  final ValueChanged<String> onDockShapeChanged;
  final ValueChanged<String> onDockVisibilityChanged;
  final ValueChanged<double> onDockIconSizeChanged;
  final VoidCallback onToggleGrid;
  final VoidCallback onDuplicateSelectedWidgets;
  final VoidCallback onDeleteSelectedWidgets;
  final GestureDragStartCallback onEdgeDragStart;
  final GestureDragUpdateCallback onEdgeDragUpdate;
  final GestureDragEndCallback onEdgeDragEnd;
  final VoidCallback onEdgeDragCancel;
  final VoidCallback onOpenMoreSettings;
  final VoidCallback onClose;

  Widget _sep(ShellThemeData theme) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 5),
    color: theme.colors.hairlineSoft,
  );

  Widget _chip(
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    Color ink, {
    required String label,
    required VoidCallback onTap,
    bool selected = false,
    IconData? icon,
    bool danger = false,
  }) {
    final fg = danger
        ? const Color(0xFFFF453A)
        : selected
        ? style.onAccent(theme)
        : ink;
    final bg = danger
        ? const Color(0xFFFF453A).withValues(alpha: 0.14)
        : selected
        ? accent
        : ink.withValues(alpha: 0.06);
    return Pressable(
      onTap: onTap,
      scale: 0.95,
      wash: !selected,
      semanticSelected: selected,
      shape: BorderRadius.circular(style.corner(8)),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(style.corner(8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: KitTypography.caption.copyWith(
                fontSize: 11.5 * style.fontScale,
                fontWeight: FontWeight.w600,
                color: fg,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dragMoveHandle(KitStyle style, Color accent, String label) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: onEdgeDragStart,
        onPanUpdate: onEdgeDragUpdate,
        onPanEnd: onEdgeDragEnd,
        onPanCancel: onEdgeDragCancel,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(style.corner(8)),
              border: Border.all(
                color: accent.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.open_with_rounded, size: 13, color: accent),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5 * style.fontScale,
                    fontWeight: FontWeight.w600,
                    color: accent,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _stepper(
    KitStyle style,
    Color ink, {
    required String valueText,
    required VoidCallback? onMinus,
    required VoidCallback? onPlus,
  }) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 3),
    decoration: BoxDecoration(
      color: ink.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(style.corner(8)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Opacity(
          opacity: onMinus == null ? 0.35 : 1.0,
          child: Pressable(
            onTap: onMinus,
            scale: 0.92,
            wash: true,
            shape: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Icon(Icons.remove_rounded, size: 13, color: ink),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            valueText,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5 * style.fontScale,
              fontWeight: FontWeight.w600,
              color: ink,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        Opacity(
          opacity: onPlus == null ? 0.35 : 1.0,
          child: Pressable(
            onTap: onPlus,
            scale: 0.92,
            wash: true,
            shape: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Icon(Icons.add_rounded, size: 13, color: ink),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _buildBarItems(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    Color ink,
  ) => <Widget>[
    _dragMoveHandle(style, accent, kitTr(context, 'Drag Edge')),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Top'),
      selected: barEdge == PanelEdge.top,
      onTap: () => onBarEdgeChanged(PanelEdge.top),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Bottom'),
      selected: barEdge == PanelEdge.bottom,
      onTap: () => onBarEdgeChanged(PanelEdge.bottom),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Left'),
      selected: barEdge == PanelEdge.left,
      onTap: () => onBarEdgeChanged(PanelEdge.left),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Right'),
      selected: barEdge == PanelEdge.right,
      onTap: () => onBarEdgeChanged(PanelEdge.right),
    ),
    _sep(theme),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Strip'),
      selected: barShape == BarShape.strip,
      onTap: () => onBarShapeChanged(BarShape.strip),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Float'),
      selected: barShape == BarShape.floating,
      onTap: () => onBarShapeChanged(BarShape.floating),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Islands'),
      selected: barShape == BarShape.islands,
      onTap: () => onBarShapeChanged(BarShape.islands),
    ),
    _sep(theme),
    _stepper(
      style,
      ink,
      valueText: '${barHeight.round()}px',
      onMinus: barHeight > 24
          ? () => onBarHeightChanged((barHeight - 2).clamp(24.0, 52.0))
          : null,
      onPlus: barHeight < 52
          ? () => onBarHeightChanged((barHeight + 2).clamp(24.0, 52.0))
          : null,
    ),
    _sep(theme),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Island'),
      icon: Icons.panorama_horizontal_rounded,
      selected: islandVisible,
      onTap: () => onToggleIsland(!islandVisible),
    ),
    _chip(
      theme, style, accent, ink,
      label: kitTr(context, 'Parts'),
      icon: Icons.add_rounded,
      onTap: onOpenBarModulesDrawer,
    ),
  ];

  List<Widget> _buildDockItems(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    Color ink,
  ) {
    final pos = const <String>{'bottom', 'left', 'right'}.contains(dockPosition)
        ? dockPosition
        : 'bottom';
    return <Widget>[
      _dragMoveHandle(style, accent, kitTr(context, 'Drag Edge')),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Bottom'),
        selected: pos == 'bottom',
        onTap: () => onDockPositionChanged('bottom'),
      ),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Left'),
        selected: pos == 'left',
        onTap: () => onDockPositionChanged('left'),
      ),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Right'),
        selected: pos == 'right',
        onTap: () => onDockPositionChanged('right'),
      ),
      _sep(theme),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Float'),
        selected: dockShape != 'strip',
        onTap: () => onDockShapeChanged('floating'),
      ),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Strip'),
        selected: dockShape == 'strip',
        onTap: () => onDockShapeChanged('strip'),
      ),
      _sep(theme),
      _chip(
        theme, style, accent, ink,
        label: dockVisibility == 'always'
            ? kitTr(context, 'Always')
            : kitTr(context, 'Smart Hide'),
        icon: Icons.visibility_rounded,
        selected: dockVisibility != 'always',
        onTap: () => onDockVisibilityChanged(
          dockVisibility == 'always' ? 'smart' : 'always',
        ),
      ),
      _sep(theme),
      _stepper(
        style,
        ink,
        valueText: '${dockIconSize.round()}px',
        onMinus: dockIconSize > 28
            ? () => onDockIconSizeChanged((dockIconSize - 4).clamp(28.0, 64.0))
            : null,
        onPlus: dockIconSize < 64
            ? () => onDockIconSizeChanged((dockIconSize + 4).clamp(28.0, 64.0))
            : null,
      ),
      _sep(theme),
      _chip(
        theme, style, accent, ink,
        label: dockEnabled ? kitTr(context, 'Shown') : kitTr(context, 'Hidden'),
        selected: dockEnabled,
        onTap: () => onToggleDock(!dockEnabled),
      ),
    ];
  }

  List<Widget> _buildSecondaryItems(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    Color ink,
  ) {
    if (selectionKind == 'island') {
      return <Widget>[
        _chip(
          theme, style, accent, ink,
          label: kitTr(context, 'Show Island'),
          icon: Icons.panorama_horizontal_rounded,
          selected: islandVisible,
          onTap: () => onToggleIsland(!islandVisible),
        ),
        _chip(
          theme, style, accent, ink,
          label: kitTr(context, 'Hover Expand'),
          icon: Icons.open_in_full_rounded,
          selected: islandHoverExpand,
          onTap: () => onToggleIslandHover(!islandHoverExpand),
        ),
      ];
    }
    return <Widget>[
      Text(
        kitTr(context, '{} selected', '$selectedWidgetCount'),
        style: KitTypography.caption.copyWith(
          fontSize: 11.5 * style.fontScale,
          fontWeight: FontWeight.w700,
          color: accent,
          decoration: TextDecoration.none,
        ),
      ),
      _sep(theme),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Snap Grid'),
        icon: Icons.grid_4x4_rounded,
        selected: gridEnabled,
        onTap: onToggleGrid,
      ),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Duplicate'),
        icon: Icons.copy_rounded,
        onTap: onDuplicateSelectedWidgets,
      ),
      _chip(
        theme, style, accent, ink,
        label: kitTr(context, 'Delete'),
        icon: Icons.delete_outline_rounded,
        danger: true,
        onTap: onDeleteSelectedWidgets,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    final items = <Widget>[
      if (selectionKind == 'bar')
        ..._buildBarItems(context, theme, style, accent, ink)
      else if (selectionKind == 'dock')
        ..._buildDockItems(context, theme, style, accent, ink)
      else
        ..._buildSecondaryItems(context, theme, style, accent, ink),
      _sep(theme),
      Pressable(
        onTap: onOpenMoreSettings,
        scale: Pressable.small,
        wash: true,
        shape: BorderRadius.circular(style.corner(8)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.tune_rounded, size: 13.5, color: accent),
              const SizedBox(width: 4),
              Text(
                kitTr(context, 'Settings'),
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5 * style.fontScale,
                  fontWeight: FontWeight.w600,
                  color: accent,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
      Pressable(
        onTap: onClose,
        scale: Pressable.small,
        wash: true,
        semanticLabel: kitTr(context, 'Close'),
        shape: BorderRadius.circular(style.corner(8)),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(Icons.close_rounded, size: 14, color: ink),
        ),
      ),
    ];

    return GlassCard(
      radius: style.corner(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Wrap(
          spacing: 4,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: items,
        ),
      ),
    );
  }
}
