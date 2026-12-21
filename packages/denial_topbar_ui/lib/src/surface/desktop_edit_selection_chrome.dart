import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Compact floating action toolbar anchored above or below the active selected
/// desktop widget inside [ShellDesktopEditWrapper].
class DesktopSelectionToolbar extends StatelessWidget {
  const DesktopSelectionToolbar({
    required this.activePreset,
    required this.onSelectPreset,
    required this.onBringToFront,
    required this.onSendToBack,
    required this.onOpenEditor,
    required this.onDuplicate,
    required this.onRemove,
    super.key,
  });

  final String activePreset;
  final ValueChanged<String> onSelectPreset;
  final VoidCallback onBringToFront;
  final VoidCallback onSendToBack;
  final VoidCallback onOpenEditor;
  final VoidCallback onDuplicate;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget presetChip(String preset) {
      final selected = activePreset == preset;
      return Pressable(
        onTap: () => onSelectPreset(preset),
        scale: 0.94,
        shape: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: selected
                ? accent
                : ink.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            preset,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: selected ? style.onAccent(theme) : ink,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }

    Widget iconBtn({
      required IconData icon,
      required VoidCallback onTap,
      Color? color,
      String? tooltip,
    }) => Semantics(
      label: tooltip,
      child: Pressable(
        onTap: onTap,
        scale: 0.94,
        wash: true,
        shape: BorderRadius.circular(5),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            size: 13,
            color: color ?? theme.colors.textSecondary,
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colors.panelBackground.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: 0.65),
          width: 0.9,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          presetChip('S'),
          const SizedBox(width: 2),
          presetChip('M'),
          const SizedBox(width: 2),
          presetChip('L'),
          Container(
            width: 1,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: ink.withValues(alpha: 0.14),
          ),
          iconBtn(
            icon: Icons.vertical_align_top_rounded,
            tooltip: zh ? '置顶' : 'Bring to Front',
            onTap: onBringToFront,
          ),
          iconBtn(
            icon: Icons.vertical_align_bottom_rounded,
            tooltip: zh ? '置底' : 'Send to Back',
            onTap: onSendToBack,
          ),
          iconBtn(
            icon: Icons.tune_rounded,
            color: accent,
            tooltip: zh ? '编辑参数' : 'Configure',
            onTap: onOpenEditor,
          ),
          iconBtn(
            icon: Icons.copy_rounded,
            tooltip: zh ? '复制' : 'Duplicate',
            onTap: onDuplicate,
          ),
          if (onRemove != null)
            iconBtn(
              icon: KitIcons.trash,
              color: const Color(0xffff453a),
              tooltip: zh ? '删除' : 'Delete',
              onTap: onRemove!,
            ),
        ],
      ),
    );
  }
}

/// Interactive `15°`-snap / `Shift`-free rotation handle and live degree pill
/// mounted above the widget's padded selection ring.
class DesktopRotationRingHandle extends StatelessWidget {
  const DesktopRotationRingHandle({
    required this.rotationDeg,
    required this.rotating,
    required this.freeRotate,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    required this.onDoubleTapReset,
    super.key,
  });

  final double rotationDeg;
  final bool rotating;
  final bool freeRotate;
  final GestureDragStartCallback onPanStart;
  final GestureDragUpdateCallback onPanUpdate;
  final GestureDragEndCallback onPanEnd;
  final VoidCallback onDoubleTapReset;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final degText = '${rotationDeg.round()}°'
        '${rotating && freeRotate ? (zh ? ' 自由' : ' Free') : ''}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (rotating || rotationDeg.abs() > 0.1)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colors.panelBackground.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: accent.withValues(alpha: 0.7),
                width: 0.8,
              ),
            ),
            child: Text(
              degText,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: rotating ? accent : theme.colors.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: onPanStart,
          onPanUpdate: onPanUpdate,
          onPanEnd: onPanEnd,
          onDoubleTap: onDoubleTapReset,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: rotating ? accent : theme.colors.panelBackground,
                shape: BoxShape.circle,
                border: Border.all(
                  color: rotating ? style.onAccent(theme) : accent,
                  width: 1.8,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xff000000).withValues(alpha: 0.22),
                    blurRadius: 6,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.rotate_right_rounded,
                size: 11,
                color: rotating ? style.onAccent(theme) : accent,
              ),
            ),
          ),
        ),
        Container(
          width: 1.5,
          height: 8,
          color: accent.withValues(alpha: 0.8),
        ),
      ],
    );
  }
}

/// Small floating pill showing live coordinates, dimensions, and optional
/// cross-display transfer destination while editing.
class DesktopCoordinateBadge extends StatelessWidget {
  const DesktopCoordinateBadge({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.targetCrossOutput,
    required this.onResetGeo,
    super.key,
  });

  final double left;
  final double top;
  final double width;
  final double? height;
  final String? targetCrossOutput;
  final VoidCallback onResetGeo;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final heightBadge = height != null ? '${height!.round()}' : 'auto';
    final label = targetCrossOutput != null
        ? '-> $targetCrossOutput'
        : '${left.round()}, ${top.round()} | ${width.round()} x $heightBadge';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colors.panelBackground.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: targetCrossOutput != null
                  ? accent
                  : theme.colors.textPrimary,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(width: 4),
          Pressable(
            onTap: onResetGeo,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                KitIcons.arrowClockwise,
                size: 10.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
