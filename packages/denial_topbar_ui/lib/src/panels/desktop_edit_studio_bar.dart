import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Compact, draggable free-canvas action pill for Live Desktop Edit Mode.
///
/// Keeps the desktop unobstructed while exposing only high-frequency canvas
/// actions: Component Drawer toggle, Snap Grid, Desktop/Windows peek, optional
/// multi-display scope, Undo/Redo, Revert (when dirty), and Done.
class DesktopEditCanvasBar extends StatelessWidget {
  const DesktopEditCanvasBar({
    required this.drawerOpen,
    required this.gridEnabled,
    required this.desktopRevealed,
    required this.multiOutput,
    required this.scopeOutputName,
    required this.onlyCurrentOutput,
    required this.canUndo,
    required this.canRedo,
    required this.isDirty,
    required this.onToggleDrawer,
    required this.onToggleGrid,
    required this.onToggleDesktopPeek,
    required this.onToggleScope,
    required this.onUndo,
    required this.onRedo,
    required this.onRevert,
    required this.onDone,
    required this.onDragDelta,
    super.key,
  });

  final bool drawerOpen;
  final bool gridEnabled;
  final bool desktopRevealed;
  final bool multiOutput;
  final String scopeOutputName;
  final bool onlyCurrentOutput;
  final bool canUndo;
  final bool canRedo;
  final bool isDirty;
  final VoidCallback onToggleDrawer;
  final VoidCallback onToggleGrid;
  final VoidCallback onToggleDesktopPeek;
  final VoidCallback onToggleScope;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onRevert;
  final VoidCallback onDone;
  final ValueChanged<Offset> onDragDelta;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget divider() => Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: theme.colors.hairlineSoft,
    );

    Widget pill({
      required String label,
      required IconData icon,
      required VoidCallback? onTap,
      bool active = false,
      bool primary = false,
      bool danger = false,
    }) {
      final fg = primary
          ? style.onAccent(theme)
          : danger
          ? const Color(0xFFFF453A)
          : active
          ? accent
          : ink;
      final bg = primary
          ? accent
          : active
          ? accent.withValues(alpha: 0.16)
          : ink.withValues(alpha: 0.06);
      return Opacity(
        opacity: onTap == null ? 0.36 : 1.0,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: !primary,
          semanticSelected: active,
          shape: BorderRadius.circular(style.corner(9)),
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(style.corner(9)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: KitTypography.caption.copyWith(
                    fontSize: 12 * style.fontScale,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget iconBtn({
      required IconData icon,
      required String label,
      required VoidCallback? onTap,
      bool active = false,
    }) {
      final fg = active ? accent : ink;
      return Opacity(
        opacity: onTap == null ? 0.34 : 1.0,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: true,
          semanticLabel: label,
          semanticSelected: active,
          shape: BorderRadius.circular(style.corner(8)),
          child: Container(
            width: 30,
            height: 30,
            decoration: active
                ? BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(style.corner(8)),
                  )
                : null,
            child: Icon(icon, size: 15, color: fg),
          ),
        ),
      );
    }

    return SizedBox(
      height: 46,
      child: GlassCard(
        radius: style.corner(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Semantics(
                label: zh ? '拖动工具条' : 'Drag toolbar',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => onDragDelta(d.delta),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 16,
                        color: theme.colors.textSecondary.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                ),
              ),
              pill(
                label: zh ? '添加组件' : 'Add Widgets',
                icon: Icons.add_rounded,
                active: drawerOpen,
                onTap: onToggleDrawer,
              ),
              const SizedBox(width: 4),
              iconBtn(
                icon: Icons.grid_4x4_rounded,
                label: zh ? '网格对齐' : 'Snap Grid',
                active: gridEnabled,
                onTap: onToggleGrid,
              ),
              const SizedBox(width: 2),
              iconBtn(
                icon: desktopRevealed
                    ? Icons.web_asset_rounded
                    : Icons.desktop_windows_rounded,
                label: desktopRevealed
                    ? (zh ? '显示窗口' : 'Show Windows')
                    : (zh ? '显示桌面' : 'Show Desktop'),
                active: !desktopRevealed,
                onTap: onToggleDesktopPeek,
              ),
              if (multiOutput) ...<Widget>[
                divider(),
                pill(
                  label: onlyCurrentOutput
                      ? scopeOutputName
                      : kitTr(context, 'All Displays'),
                  icon: Icons.monitor_rounded,
                  active: onlyCurrentOutput,
                  onTap: onToggleScope,
                ),
              ],
              divider(),
              iconBtn(
                icon: Icons.undo_rounded,
                label: '${kitTr(context, 'Undo')} (Ctrl+Z)',
                onTap: canUndo ? onUndo : null,
              ),
              iconBtn(
                icon: Icons.redo_rounded,
                label: '${kitTr(context, 'Redo')} (Ctrl+Shift+Z)',
                onTap: canRedo ? onRedo : null,
              ),
              divider(),
              if (isDirty) ...<Widget>[
                pill(
                  label: zh ? '还原' : 'Revert',
                  icon: Icons.restart_alt_rounded,
                  danger: true,
                  onTap: onRevert,
                ),
                const SizedBox(width: 4),
              ],
              pill(
                label: kitTr(context, 'Done'),
                icon: Icons.check_rounded,
                primary: true,
                onTap: onDone,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
