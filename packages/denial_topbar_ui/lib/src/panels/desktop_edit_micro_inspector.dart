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
/// Mounted strictly on demand (zero default desktop occlusion). Exposes at most
/// 5 high-frequency controls for the active selection (`bar`, `dock`, or
/// `widgets`) plus a direct "More settings" link into the redesigned Settings
/// window. All mutations route through [DesktopEditOverlay]'s history callbacks.
class DesktopEditMicroInspector extends StatelessWidget {
  const DesktopEditMicroInspector({
    required this.selectionKind,
    required this.barEdge,
    required this.barHeight,
    required this.dockPosition,
    required this.dockVisibility,
    required this.dockShape,
    required this.dockIconSize,
    required this.selectedWidgetCount,
    required this.gridEnabled,
    required this.onSelectKind,
    required this.onBarEdgeChanged,
    required this.onBarHeightChanged,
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

  final String selectionKind; // 'bar' | 'dock' | 'widgets'
  final PanelEdge barEdge;
  final double barHeight;
  final String dockPosition;
  final String dockVisibility;
  final String dockShape;
  final double dockIconSize;
  final int selectedWidgetCount;
  final bool gridEnabled;
  final ValueChanged<String> onSelectKind;
  final ValueChanged<PanelEdge> onBarEdgeChanged;
  final ValueChanged<double> onBarHeightChanged;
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
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return SizedBox(
      width: 312,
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
                      zh ? '微检查器' : 'Inspector',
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
                    semanticLabel: zh ? '关闭检查器' : 'Close inspector',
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
                label: zh ? '编辑对象' : 'Target',
                value: selectionKind,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: 'bar',
                    label: zh ? '顶栏' : 'Bar',
                  ),
                  KitSegmentOption<String>(
                    value: 'dock',
                    label: zh ? '程序坞' : 'Dock',
                  ),
                  KitSegmentOption<String>(
                    value: 'widgets',
                    label: zh ? '小组件' : 'Widgets',
                  ),
                ],
                onChanged: onSelectKind,
              ),
              const SizedBox(height: 6),
              if (selectionKind == 'bar') ...<Widget>[
                KitSettingsSegmentedRow<PanelEdge>(
                  label: zh ? '停靠边' : 'Edge',
                  value: barEdge,
                  options: <KitSegmentOption<PanelEdge>>[
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.top,
                      label: zh ? '上' : 'Top',
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.bottom,
                      label: zh ? '下' : 'Bot',
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.left,
                      label: zh ? '左' : 'Left',
                    ),
                    KitSegmentOption<PanelEdge>(
                      value: PanelEdge.right,
                      label: zh ? '右' : 'Right',
                    ),
                  ],
                  onChanged: onBarEdgeChanged,
                ),
                KitSettingsSegmentedRow<double>(
                  label: zh ? '高度档位' : 'Height',
                  value: <double>[26, 32, 38, 44].reduce(
                    (a, b) =>
                        (barHeight - a).abs() <= (barHeight - b).abs() ? a : b,
                  ),
                  options: <KitSegmentOption<double>>[
                    KitSegmentOption<double>(value: 26, label: zh ? '紧凑' : '26'),
                    KitSegmentOption<double>(value: 32, label: zh ? '标准' : '32'),
                    KitSegmentOption<double>(value: 38, label: zh ? '舒适' : '38'),
                    KitSegmentOption<double>(value: 44, label: zh ? '宽松' : '44'),
                  ],
                  onChanged: onBarHeightChanged,
                ),
              ] else if (selectionKind == 'dock') ...<Widget>[
                KitSettingsToggle(
                  label: zh ? '显示程序坞' : 'Show Dock',
                  value: kitDockEnabled.value,
                  onChanged: onToggleDock,
                ),
                KitSettingsSegmentedRow<String>(
                  label: zh ? '位置' : 'Edge',
                  value: const <String>{'bottom', 'left', 'right'}.contains(
                    dockPosition,
                  )
                      ? dockPosition
                      : 'bottom',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'bottom',
                      label: zh ? '底部' : 'Bottom',
                    ),
                    KitSegmentOption<String>(
                      value: 'left',
                      label: zh ? '左侧' : 'Left',
                    ),
                    KitSegmentOption<String>(
                      value: 'right',
                      label: zh ? '右侧' : 'Right',
                    ),
                  ],
                  onChanged: onDockPositionChanged,
                ),
                KitSettingsSegmentedRow<String>(
                  label: zh ? '形态' : 'Shape',
                  value: dockShape == 'strip' ? 'strip' : 'floating',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'floating',
                      label: zh ? '悬浮胶囊' : 'Floating',
                    ),
                    KitSegmentOption<String>(
                      value: 'strip',
                      label: zh ? '贴边任务栏' : 'Edge Bar',
                    ),
                  ],
                  onChanged: onDockShapeChanged,
                ),
                KitSettingsSegmentedRow<String>(
                  label: zh ? '自动隐藏' : 'Auto-hide',
                  value: dockVisibility == 'always' ? 'always' : 'smart',
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'always',
                      label: zh ? '常驻' : 'Always',
                    ),
                    KitSegmentOption<String>(
                      value: 'smart',
                      label: zh ? '智能隐藏' : 'Smart',
                    ),
                  ],
                  onChanged: onDockVisibilityChanged,
                ),
              ] else ...<Widget>[
                KitSettingsToggle(
                  label: zh ? '磁吸网格对齐' : 'Snap to Grid',
                  value: gridEnabled,
                  onChanged: (_) => onToggleGrid(),
                ),
                KitSettingsRow(
                  label: zh
                      ? '已选中 $selectedWidgetCount 个小组件'
                      : '$selectedWidgetCount widget(s) selected',
                  note: zh
                      ? '方向键 1px / Shift+方向键 8px 微调，Delete 移除'
                      : 'Arrows nudge 1px, Shift+Arrows 8px, Delete removes',
                  trailing: KitSettingsButton(
                    label: zh ? '删除' : 'Remove',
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
                    label: zh ? '更多设置' : 'More Settings',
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
