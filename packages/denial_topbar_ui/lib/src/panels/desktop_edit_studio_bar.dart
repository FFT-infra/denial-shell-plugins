import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Active lightweight drop-down popover attached to [DesktopEditStudioBar].
enum DesktopEditStudioPopover { none, add, appearance, arrange }

/// Calico-inspired single 52px floating transactional Studio Bar.
///
/// Layout:
/// `[ Studio ] | [ + Add ][ Appearance ][ Arrange ][ Inspector ] | [ Scope ] | [ Undo Redo ] | [ Cancel ][ Done ]`
/// Keeps the desktop 100% unobstructed by default until the user explicitly
/// opens a popover or clicks Inspector.
class DesktopEditStudioBar extends StatelessWidget {
  const DesktopEditStudioBar({
    required this.activePopover,
    required this.inspectorOpen,
    required this.multiOutput,
    required this.scopeOutputName,
    required this.onlyCurrentOutput,
    required this.canUndo,
    required this.canRedo,
    required this.isDirty,
    required this.onSelectPopover,
    required this.onToggleInspector,
    required this.onToggleScope,
    required this.onUndo,
    required this.onRedo,
    required this.onCancel,
    required this.onDone,
    super.key,
  });

  final DesktopEditStudioPopover activePopover;
  final bool inspectorOpen;
  final bool multiOutput;
  final String scopeOutputName;
  final bool onlyCurrentOutput;
  final bool canUndo;
  final bool canRedo;
  final bool isDirty;
  final ValueChanged<DesktopEditStudioPopover> onSelectPopover;
  final VoidCallback onToggleInspector;
  final VoidCallback onToggleScope;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget divider() => Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 6),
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
          : ink.withValues(alpha: 0.05);
      return Opacity(
        opacity: onTap == null ? 0.38 : 1.0,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: !primary,
          semanticLabel: label,
          semanticSelected: active,
          shape: BorderRadius.circular(style.corner(9)),
          child: Container(
            height: 32,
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
    }) => Opacity(
      opacity: onTap == null ? 0.35 : 1.0,
      child: Pressable(
        onTap: onTap,
        scale: Pressable.small,
        wash: true,
        semanticLabel: label,
        shape: BorderRadius.circular(style.corner(8)),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(icon, size: 15, color: ink),
        ),
      ),
    );

    return SizedBox(
      height: 52,
      child: GlassCard(
        radius: style.corner(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 15, color: accent),
              const SizedBox(width: 6),
              Text(
                zh ? '桌面工坊' : 'Studio',
                style: KitTypography.caption.copyWith(
                  fontSize: 12.5 * style.fontScale,
                  fontWeight: FontWeight.w700,
                  color: ink,
                  decoration: TextDecoration.none,
                ),
              ),
              divider(),
              pill(
                label: zh ? '添加' : 'Add',
                icon: Icons.add_rounded,
                active: activePopover == DesktopEditStudioPopover.add,
                onTap: () => onSelectPopover(
                  activePopover == DesktopEditStudioPopover.add
                      ? DesktopEditStudioPopover.none
                      : DesktopEditStudioPopover.add,
                ),
              ),
              const SizedBox(width: 4),
              pill(
                label: zh ? '外观' : 'Appearance',
                icon: Icons.palette_outlined,
                active: activePopover == DesktopEditStudioPopover.appearance,
                onTap: () => onSelectPopover(
                  activePopover == DesktopEditStudioPopover.appearance
                      ? DesktopEditStudioPopover.none
                      : DesktopEditStudioPopover.appearance,
                ),
              ),
              const SizedBox(width: 4),
              pill(
                label: zh ? '排列' : 'Arrange',
                icon: Icons.grid_view_rounded,
                active: activePopover == DesktopEditStudioPopover.arrange,
                onTap: () => onSelectPopover(
                  activePopover == DesktopEditStudioPopover.arrange
                      ? DesktopEditStudioPopover.none
                      : DesktopEditStudioPopover.arrange,
                ),
              ),
              const SizedBox(width: 4),
              pill(
                label: zh ? '检查器' : 'Inspect',
                icon: Icons.tune_rounded,
                active: inspectorOpen,
                onTap: onToggleInspector,
              ),
              if (multiOutput) ...<Widget>[
                divider(),
                pill(
                  label: onlyCurrentOutput
                      ? (zh ? '仅 $scopeOutputName' : scopeOutputName)
                      : (zh ? '全部屏幕' : 'All Displays'),
                  icon: Icons.monitor_rounded,
                  active: onlyCurrentOutput,
                  onTap: onToggleScope,
                ),
              ],
              divider(),
              iconBtn(
                icon: Icons.undo_rounded,
                label: zh ? '撤销 (Ctrl+Z)' : 'Undo (Ctrl+Z)',
                onTap: canUndo ? onUndo : null,
              ),
              iconBtn(
                icon: Icons.redo_rounded,
                label: zh ? '重做 (Ctrl+Shift+Z)' : 'Redo (Ctrl+Shift+Z)',
                onTap: canRedo ? onRedo : null,
              ),
              divider(),
              pill(
                label: zh ? '取消' : 'Cancel',
                icon: Icons.close_rounded,
                danger: isDirty,
                onTap: onCancel,
              ),
              const SizedBox(width: 4),
              pill(
                label: zh ? '完成' : 'Done',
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
