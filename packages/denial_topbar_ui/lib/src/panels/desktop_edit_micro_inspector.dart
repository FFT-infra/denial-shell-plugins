import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Unified, compact contextual micro-inspector for Live Desktop Studio.
///
/// Consolidates Bar, Dynamic Island, Dock, and Desktop Widget live editing into
/// one on-demand floating card (zero default desktop occlusion). Exposes at
/// most 5 high-frequency controls per target plus a direct link into Settings.
class DesktopEditMicroInspector extends StatelessWidget {
  const DesktopEditMicroInspector({
    required this.selectionKind,
    required this.barEdge,
    required this.barHeight,
    required this.islandVisible,
    required this.islandHoverExpand,
    required this.dockPosition,
    required this.dockVisibility,
    required this.dockShape,
    required this.dockIconSize,
    required this.selectedWidgetCount,
    required this.gridEnabled,
    required this.onSelectKind,
    required this.onBarEdgeChanged,
    required this.onBarHeightChanged,
    required this.onToggleIsland,
    required this.onToggleIslandHover,
    required this.onToggleDock,
    required this.onDockPositionChanged,
    required this.onDockShapeChanged,
    required this.onDockVisibilityChanged,
    required this.onToggleGrid,
    required this.onDeleteSelectedWidgets,
    required this.onOpenMoreSettings,
    required this.onClose,
    super.key,
  });

  final String selectionKind; // 'bar' | 'island' | 'dock' | 'widgets'
  final PanelEdge barEdge;
  final double barHeight;
  final bool islandVisible;
  final bool islandHoverExpand;
  final String dockPosition;
  final String dockVisibility;
  final String dockShape;
  final double dockIconSize;
  final int selectedWidgetCount;
  final bool gridEnabled;
  final ValueChanged<String> onSelectKind;
  final ValueChanged<PanelEdge> onBarEdgeChanged;
  final ValueChanged<double> onBarHeightChanged;
  final ValueChanged<bool> onToggleIsland;
  final ValueChanged<bool> onToggleIslandHover;
  final ValueChanged<bool> onToggleDock;
  final ValueChanged<String> onDockPositionChanged;
  final ValueChanged<String> onDockShapeChanged;
  final ValueChanged<String> onDockVisibilityChanged;
  final VoidCallback onToggleGrid;
  final VoidCallback onDeleteSelectedWidgets;
  final VoidCallback onOpenMoreSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final activeKind = const <String>{'bar', 'island', 'dock', 'widgets'}
            .contains(selectionKind)
        ? selectionKind
        : 'bar';

    return SizedBox(
      width: 320,
      child: GlassCard(
        radius: style.corner(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.tune_rounded, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      kitTr(context, 'Inspect'),
                      style: KitTypography.caption.copyWith(
                        fontSize: 13 * style.fontScale,
                        fontWeight: FontWeight.w700,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: onClose,
                    scale: Pressable.small,
                    wash: true,
                    semanticLabel: kitTr(context, 'Close'),
                    shape: BorderRadius.circular(style.corner(7)),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 15, color: ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              KitSettingsSegmentedRow<String>(
                label: kitTr(context, 'Target'),
                value: activeKind,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: 'bar',
                    label: kitTr(context, 'Top Bar'),
                  ),
                  KitSegmentOption<String>(
                    value: 'island',
                    label: kitTr(context, 'Island'),
                  ),
                  KitSegmentOption<String>(
                    value: 'dock',
                    label: kitTr(context, 'Dock'),
                  ),
                  KitSegmentOption<String>(
                    value: 'widgets',
                    label: kitTr(context, 'Widgets'),
                  ),
                ],
                onChanged: onSelectKind,
              ),
              const SizedBox(height: 6),
              if (activeKind == 'bar') ...<Widget>[
                KitSettingsSegmentedRow<PanelEdge>(
                  label: kitTr(context, 'Edge'),
                  value: barEdge,
                  options: <KitSegmentOption<PanelEdge>>[
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.top,
                      label: kitTr(context, 'Top'),
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.bottom,
                      label: kitTr(context, 'Bottom'),
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.left,
                      label: kitTr(context, 'Left'),
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.right,
                      label: kitTr(context, 'Right'),
                    ),
                  ],
                  onChanged: onBarEdgeChanged,
                ),
                KitSettingsSegmentedRow<double>(
                  label: kitTr(context, 'Height'),
                  value: <double>[26, 32, 38, 44].reduce(
                    (a, b) =>
                        (barHeight - a).abs() <= (barHeight - b).abs() ? a : b,
                  ),
                  options: <KitSegmentOption<double>>[
                    KitSegmentOption<double>(
                      value: 26,
                      label: kitTr(context, 'Compact'),
                    ),
                    KitSegmentOption<double>(
                      value: 32,
                      label: kitTr(context, 'Standard'),
                    ),
                    KitSegmentOption<double>(
                      value: 38,
                      label: kitTr(context, 'Comfortable'),
                    ),
                    KitSegmentOption<double>(
                      value: 44,
                      label: kitTr(context, 'Spacious'),
                    ),
                  ],
                  onChanged: onBarHeightChanged,
                ),
              ] else if (activeKind == 'island') ...<Widget>[
                KitSettingsToggle(
                  label: kitTr(context, 'Show Dynamic Island'),
                  value: islandVisible,
                  onChanged: onToggleIsland,
                ),
                KitSettingsToggle(
                  label: kitTr(context, 'Hover to expand'),
                  value: islandHoverExpand,
                  onChanged: onToggleIslandHover,
                ),
              ] else if (activeKind == 'dock') ...<Widget>[
                KitSettingsToggle(
                  label: kitTr(context, 'Show the Dock'),
                  value: kitDockEnabled.value,
                  onChanged: onToggleDock,
                ),
                KitSettingsSegmentedRow<String>(
                  label: kitTr(context, 'Edge'),
                  value: const <String>{'bottom', 'left', 'right'}.contains(
                    dockPosition,
                  )
                      ? dockPosition
                      : 'bottom',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'bottom',
                      label: kitTr(context, 'Bottom'),
                    ),
                    KitSegmentOption<String>(
                      value: 'left',
                      label: kitTr(context, 'Left'),
                    ),
                    KitSegmentOption<String>(
                      value: 'right',
                      label: kitTr(context, 'Right'),
                    ),
                  ],
                  onChanged: onDockPositionChanged,
                ),
                KitSettingsSegmentedRow<String>(
                  label: kitTr(context, 'Shape'),
                  value: dockShape == 'strip' ? 'strip' : 'floating',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'floating',
                      label: kitTr(context, 'Floating'),
                    ),
                    KitSegmentOption<String>(
                      value: 'strip',
                      label: kitTr(context, 'Edge bar'),
                    ),
                  ],
                  onChanged: onDockShapeChanged,
                ),
                KitSettingsSegmentedRow<String>(
                  label: kitTr(context, 'Auto-hide'),
                  value: dockVisibility == 'always' ? 'always' : 'smart',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'always',
                      label: kitTr(context, 'Always'),
                    ),
                    KitSegmentOption<String>(
                      value: 'smart',
                      label: kitTr(context, 'Smart'),
                    ),
                  ],
                  onChanged: onDockVisibilityChanged,
                ),
              ] else ...<Widget>[
                KitSettingsToggle(
                  label: kitTr(context, 'Snap to Grid'),
                  value: gridEnabled,
                  onChanged: (_) => onToggleGrid(),
                ),
                KitSettingsRow(
                  label: '${kitTr(context, 'Widgets')}: $selectedWidgetCount',
                  note: 'Arrows 1px / Shift+Arrows 8px / Del',
                  trailing: KitSettingsButton(
                    label: kitTr(context, 'Remove'),
                    danger: true,
                    onTap: selectedWidgetCount > 0
                        ? onDeleteSelectedWidgets
                        : null,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  KitSettingsButton(
                    label: kitTr(context, 'More Settings'),
                    icon: Icons.open_in_new_rounded,
                    onTap: onOpenMoreSettings,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
