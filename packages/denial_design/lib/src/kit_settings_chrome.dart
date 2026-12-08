import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import '../kit_icons.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_style.dart';

/// Shared typography helper for Settings window chrome.
TextStyle kitSettingsChromeType(
  BuildContext context,
  double size,
  FontWeight weight,
  Color colour, {
  double letterSpacing = 0,
}) {
  final style = KitStyle.of(context);
  return TextStyle(
    fontFamily: style.fontFamily,
    package: style.fontFamily == null ? null : style.fontPackage,
    fontFamilyFallback: const <String>[
      'Source Han Sans CN',
      'Noto Sans CJK SC',
    ],
    fontSize: size * style.fontScale,
    fontWeight: style.weight(weight),
    height: 1.25,
    letterSpacing: letterSpacing,
    color: colour,
    decoration: TextDecoration.none,
  );
}

/// Compact search input in the settings sidebar.
class KitSettingsSearchBar extends StatelessWidget {
  const KitSettingsSearchBar({
    required this.controller,
    required this.hint,
    required this.textStyle,
    required this.hintStyle,
    required this.onClear,
    this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final TextStyle textStyle;
  final TextStyle hintStyle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: colors.textPrimary.withValues(alpha: dark ? 0.07 : 0.06),
        borderRadius: BorderRadius.circular(look.corner(8)),
        border: Border.all(
          color: colors.textPrimary.withValues(alpha: dark ? 0.09 : 0.10),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.search_rounded, size: 15, color: colors.textTertiary),
          const SizedBox(width: 6),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                maxLines: 1,
                style: textStyle,
                cursorColor: look.accent(theme),
                decoration: InputDecoration(
                  isDense: true,
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: hintStyle,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            Pressable(
              onTap: onClear,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: colors.textTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One top-level hub entry in the settings sidebar.
class KitSettingsSidebarItem extends StatelessWidget {
  const KitSettingsSidebarItem({
    required this.label,
    required this.icon,
    required this.colour,
    required this.selected,
    required this.style,
    required this.onTap,
    this.found,
    this.foundStyle,
    super.key,
  });

  final String? found;
  final TextStyle? foundStyle;
  final String label;
  final IconData icon;
  final Color colour;
  final bool selected;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final shape = BorderRadius.circular(look.corner(8));
    final ink = theme.colors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        shape: shape,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          height: found == null ? 36 : 48,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected
                ? look.accent(theme)
                : hovered
                ? ink.withValues(alpha: 0.08)
                : const Color(0x00000000),
            borderRadius: shape,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected
                      ? look.onAccent(theme).withValues(alpha: 0.18)
                      : colour,
                  borderRadius: BorderRadius.circular(look.corner(6)),
                  border: Border.all(
                    color: const Color(0x28ffffff),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 13,
                  color: selected
                      ? look.onAccent(theme)
                      : const Color(0xffffffff),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                    if (found != null)
                      Text(
                        found!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: foundStyle,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        child: const SizedBox.shrink(),
      ),
    );
  }
}

/// Direct declarative search hit row allowing 1-click jump to a hub sub-tab.
class KitSettingsSearchHitTile extends StatelessWidget {
  const KitSettingsSearchHitTile({
    required this.label,
    required this.breadcrumb,
    required this.icon,
    required this.colour,
    required this.onTap,
    super.key,
  });

  final String label;
  final String breadcrumb;
  final IconData icon;
  final Color colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final shape = BorderRadius.circular(look.corner(8));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        shape: shape,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: hovered
                ? colors.textPrimary.withValues(alpha: 0.08)
                : const Color(0x00000000),
            borderRadius: shape,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: colour.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(look.corner(5)),
                ),
                child: Icon(icon, size: 12, color: colour),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        12.5,
                        FontWeight.w500,
                        colors.textPrimary,
                      ),
                    ),
                    Text(
                      breadcrumb,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        10.5,
                        FontWeight.w400,
                        colors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        child: const SizedBox.shrink(),
      ),
    );
  }
}

/// Compact hamburger toggle button shown in the header when window width < 840px.
class KitSettingsDrawerToggle extends StatelessWidget {
  const KitSettingsDrawerToggle({
    required this.open,
    required this.onTap,
    this.iconOverride,
    this.tooltip,
    super.key,
  });

  final bool open;
  final VoidCallback onTap;
  final IconData? iconOverride;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellTheme.colors;
    final look = KitStyle.of(context);
    final shape = BorderRadius.circular(look.corner(7));
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      semanticLabel: tooltip ?? (open ? 'Close sidebar' : 'Open sidebar'),
      shape: shape,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: shape,
          color: colors.textPrimary.withValues(alpha: open ? 0.14 : 0.07),
        ),
        child: Icon(
          iconOverride ?? (open ? Icons.menu_open_rounded : Icons.menu_rounded),
          size: 16,
          color: colors.textPrimary,
        ),
      ),
    );
  }
}

/// Circular close button in the top-right corner of the settings window.
class KitSettingsCloseButton extends StatelessWidget {
  const KitSettingsCloseButton({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellTheme.colors;
    final shape = KitStyle.of(context).disc(28);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: shape,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: shape,
          color: colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: CustomPaint(painter: _CrossPainter(colors.textSecondary)),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colour
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final centre = size.center(Offset.zero);
    const reach = 4.2;
    canvas
      ..drawLine(
        centre - const Offset(reach, reach),
        centre + const Offset(reach, reach),
        paint,
      )
      ..drawLine(
        centre + const Offset(-reach, reach),
        centre + const Offset(reach, -reach),
        paint,
      );
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => oldDelegate.colour != colour;
}

/// Edge and corner resize handles framing the settings window.
class KitSettingsResizeHandles extends StatelessWidget {
  const KitSettingsResizeHandles({
    required this.layerScale,
    required this.onResizeBy,
    required this.onPersistSize,
    super.key,
  });

  final double layerScale;
  final void Function(double dx, double dy) onResizeBy;
  final VoidCallback onPersistSize;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned(
          top: 48,
          bottom: 18,
          right: 0,
          width: 7,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (d) =>
                  onResizeBy(d.delta.dx / layerScale, 0),
              onHorizontalDragEnd: (_) => onPersistSize(),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 0,
          height: 7,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeUpDown,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: (d) =>
                  onResizeBy(0, d.delta.dy / layerScale),
              onVerticalDragEnd: (_) => onPersistSize(),
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: 18,
          height: 18,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => onResizeBy(
                d.delta.dx / layerScale,
                d.delta.dy / layerScale,
              ),
              onPanEnd: (_) => onPersistSize(),
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4, bottom: 4),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 11,
                    color: context.shellTheme.colors.textTertiary.withValues(
                      alpha: 0.55,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom footer button toggling Desktop Edit Mode inside the sidebar.
class KitSettingsEditFooter extends StatelessWidget {
  const KitSettingsEditFooter({required this.onEnteredEdit, super.key});

  final VoidCallback onEnteredEdit;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: ValueListenableBuilder<bool>(
        valueListenable: kitDesktopEditMode,
        builder: (context, editing, _) {
          final accent = look.accent(theme);
          return Pressable(
            onTap: () {
              kitDesktopEditMode.value = !editing;
              if (!editing) onEnteredEdit();
            },
            scale: 0.98,
            shape: BorderRadius.circular(look.corner(9)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: editing
                    ? accent.withValues(alpha: 0.20)
                    : colors.textPrimary.withValues(
                        alpha: dark ? 0.07 : 0.055,
                      ),
                borderRadius: BorderRadius.circular(look.corner(9)),
                border: Border.all(
                  color: editing
                      ? accent.withValues(alpha: 0.45)
                      : colors.textPrimary.withValues(alpha: 0.08),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    KitIcons.paintbrushFill,
                    size: 13.5,
                    color: editing ? accent : colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      kitTr(
                        context,
                        editing ? 'Exit Desktop Edit' : 'Edit Desktop Layout',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        12,
                        FontWeight.w600,
                        editing ? accent : colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
