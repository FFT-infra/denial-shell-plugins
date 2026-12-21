import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart' show TapDragUpDetails;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../kit_icons.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_theme.dart';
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

/// Native inline search input at the top of the settings sidebar.
///
/// Uses bare [EditableText] wrapped in [DefaultTextEditingShortcuts] and
/// [KeyboardOnTap] so it never depends on `MaterialLocalizations` and works
/// seamlessly under Denial's `WidgetsApp` with CJK IMEs.
class KitSettingsSearchBar extends StatefulWidget {
  const KitSettingsSearchBar({
    required this.controller,
    required this.hint,
    required this.textStyle,
    required this.hintStyle,
    required this.onClear,
    this.focusNode,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final TextStyle textStyle;
  final TextStyle hintStyle;
  final VoidCallback onClear;
  final ValueChanged<String>? onSubmitted;

  @override
  State<KitSettingsSearchBar> createState() => _KitSettingsSearchBarState();
}

class _KitSettingsSearchBarState extends State<KitSettingsSearchBar>
    implements TextSelectionGestureDetectorBuilderDelegate {
  FocusNode? _ownedFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownedFocus ??= FocusNode());

  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;

  late final _SearchBarGestures _gestures = _SearchBarGestures(delegate: this);

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant KitSettingsSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownedFocus)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    widget.controller.removeListener(_changed);
    _ownedFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    final focused = _focus.hasFocus;
    final radius = p.visualStyle == KitSettingsVisualStyle.omarchy
        ? 0.0
        : (p.visualStyle == KitSettingsVisualStyle.fluent
              ? p.controlRadius
              : 999.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _focus.requestFocus();
        editableTextKey.currentState?.requestKeyboard();
      },
      child: AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fade),
        height: 33,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: focused
              ? p.cardBg
              : p.textPrimary.withValues(alpha: p.isDark ? 0.075 : 0.055),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: focused
                ? p.accent.withValues(alpha: 0.65)
                : const Color(0x00000000),
            width: 1.1,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              KitIcons.search,
              size: 14,
              color: focused ? p.accent : p.textTertiary,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: DefaultTextEditingShortcuts(
                child: MouseRegion(
                  cursor: SystemMouseCursors.text,
                  child: KeyboardOnTap(
                    focusNode: _focus,
                    child: _gestures.buildGestureDetector(
                      behavior: HitTestBehavior.opaque,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: <Widget>[
                          if (widget.controller.text.isEmpty)
                            IgnorePointer(
                              child: Text(
                                widget.hint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: widget.hintStyle,
                              ),
                            ),
                          EditableText(
                            key: editableTextKey,
                            controller: widget.controller,
                            focusNode: _focus,
                            maxLines: 1,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.search,
                            autocorrect: false,
                            enableSuggestions: false,
                            rendererIgnoresPointer: true,
                            onEditingComplete: () {},
                            onSubmitted: widget.onSubmitted,
                            onTapOutside: (_) {},
                            style: widget.textStyle,
                            cursorColor: p.accent,
                            backgroundCursorColor: p.textTertiary,
                            selectionColor: p.accent.withValues(alpha: 0.28),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.controller.text.isNotEmpty)
              Pressable(
                onTap: () {
                  widget.onClear();
                  _focus.requestFocus();
                },
                scale: Pressable.small,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    KitIcons.xmark,
                    size: 13,
                    color: p.textTertiary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchBarGestures extends TextSelectionGestureDetectorBuilder {
  _SearchBarGestures({required super.delegate});

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    super.onSingleTapUp(details);
    editableText.requestKeyboard();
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
    final p = KitSettingsThemePalette.of(context);
    final vs = p.visualStyle;
    final radius = switch (vs) {
      KitSettingsVisualStyle.omarchy => 0.0,
      KitSettingsVisualStyle.tonalPill => 999.0,
      KitSettingsVisualStyle.fluent => p.controlRadius,
      KitSettingsVisualStyle.macos => p.controlRadius + 1,
    };
    final shape = BorderRadius.circular(radius);
    final itemH = found == null
        ? (p.density == KitSettingsDensity.compact ? 31.0 : 35.0)
        : 46.0;
    final selectedBg = switch (vs) {
      KitSettingsVisualStyle.tonalPill => p.accent.withValues(alpha: 0.14),
      KitSettingsVisualStyle.fluent => p.textPrimary.withValues(
        alpha: p.isDark ? 0.09 : 0.065,
      ),
      KitSettingsVisualStyle.omarchy => p.accent.withValues(alpha: 0.14),
      KitSettingsVisualStyle.macos => p.textPrimary.withValues(
        alpha: p.isDark ? 0.11 : 0.075,
      ),
    };
    final activeIconColor = vs == KitSettingsVisualStyle.macos
        ? p.accent
        : (vs == KitSettingsVisualStyle.fluent ? p.accent : p.accent);
    final activeTextColor = vs == KitSettingsVisualStyle.tonalPill
        ? p.accent
        : p.textPrimary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Pressable(
        onTap: onTap,
        scale: 0.985,
        shape: shape,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          height: itemH,
          padding: EdgeInsets.only(
            left: vs == KitSettingsVisualStyle.fluent ? 0 : 10,
            right: 10,
          ),
          decoration: BoxDecoration(
            color: selected
                ? selectedBg
                : hovered
                ? p.textPrimary.withValues(alpha: p.isDark ? 0.06 : 0.04)
                : const Color(0x00000000),
            borderRadius: shape,
            border: vs == KitSettingsVisualStyle.omarchy && selected
                ? Border.all(color: p.accent.withValues(alpha: 0.7), width: 1.0)
                : null,
          ),
          child: Row(
            children: <Widget>[
              if (vs == KitSettingsVisualStyle.fluent) ...<Widget>[
                Container(
                  width: 3,
                  height: selected ? 16 : 0,
                  margin: const EdgeInsets.only(right: 9),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
              Icon(
                icon,
                size: 16,
                color: selected ? activeIconColor : p.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: selected
                          ? style.copyWith(
                              color: activeTextColor,
                              fontWeight: FontWeight.w600,
                            )
                          : style.copyWith(color: p.textPrimary),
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

/// Clean top tab bar for multi-section Settings pages (replaces collapsed
/// accordion walls with instant scannable tabs).
class KitSettingsPageTab {
  const KitSettingsPageTab({
    required this.id,
    required this.label,
    this.icon,
  });

  final String id;
  final String label;
  final IconData? icon;
}

class KitSettingsPageTabs extends StatelessWidget {
  const KitSettingsPageTabs({
    required this.tabs,
    required this.activeId,
    required this.onSelected,
    super.key,
  });

  final List<KitSettingsPageTab> tabs;
  final String activeId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (tabs.length <= 1) return const SizedBox.shrink();
    final p = KitSettingsThemePalette.of(context);
    final vs = p.visualStyle;
    final outerR = vs == KitSettingsVisualStyle.omarchy
        ? 0.0
        : (vs == KitSettingsVisualStyle.tonalPill ? 999.0 : p.controlRadius + 2);
    final itemR = vs == KitSettingsVisualStyle.omarchy
        ? 0.0
        : (vs == KitSettingsVisualStyle.tonalPill ? 999.0 : p.controlRadius);

    return Padding(
      padding: EdgeInsets.only(bottom: p.sectionGap),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: p.textPrimary.withValues(alpha: p.isDark ? 0.06 : 0.048),
            borderRadius: BorderRadius.circular(outerR),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final tab in tabs) ...<Widget>[
                Pressable(
                  onTap: () => onSelected(tab.id),
                  scale: 0.985,
                  shape: BorderRadius.circular(itemR),
                  child: AnimatedContainer(
                    duration: KitMotion.duration(context, KitMotion.fade),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6.5,
                    ),
                    decoration: BoxDecoration(
                      color: tab.id == activeId
                          ? (vs == KitSettingsVisualStyle.tonalPill
                                ? p.accent.withValues(alpha: 0.16)
                                : p.cardBg)
                          : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(itemR),
                      boxShadow: tab.id == activeId &&
                              !p.isDark &&
                              vs != KitSettingsVisualStyle.tonalPill &&
                              vs != KitSettingsVisualStyle.omarchy
                          ? const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x12000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      tab.label,
                      style: kitSettingsChromeType(
                        context,
                        13,
                        tab.id == activeId
                            ? FontWeight.w600
                            : FontWeight.w500,
                        tab.id == activeId
                            ? (vs == KitSettingsVisualStyle.tonalPill
                                  ? p.accent
                                  : p.textPrimary)
                            : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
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
