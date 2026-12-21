import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_ui.dart';
import '../kit_style.dart';

/// Numeric integer stepper (`value` + `- | +` control) with tabular figures.
class KitSettingsStepper extends StatelessWidget {
  const KitSettingsStepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    super.key,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;

    Widget stepButton(IconData icon, int next) {
      final enabled = next >= min && next <= max;
      return Pressable(
        onTap: enabled ? () => onChanged(next) : null,
        scale: 0.88,
        child: SizedBox(
          width: 30,
          height: 24,
          child: Center(
            child: Icon(
              icon,
              size: 14,
              color: ink.withValues(alpha: enabled ? 0.9 : 0.28),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('$value', style: KitSettingsType.value(context, color: ink)),
        const SizedBox(width: 10),
        Container(
          height: 28,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: dark ? 0.08 : 0.06),
            borderRadius: BorderRadius.circular(style.corner(8)),
            border: Border.all(
              color: ink.withValues(alpha: dark ? 0.08 : 0.09),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              stepButton(Icons.remove_rounded, value - 1),
              SizedBox(
                width: 1,
                height: 14,
                child: ColoredBox(color: ink.withValues(alpha: 0.14)),
              ),
              stepButton(Icons.add_rounded, value + 1),
            ],
          ),
        ),
      ],
    );
  }
}

/// Action button aligned with segmented controls: subtle neutral, accent
/// [primary], or destructive [danger].
class KitSettingsButton extends StatelessWidget {
  const KitSettingsButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final enabled = onTap != null;
    final dark = theme.brightness == Brightness.dark;
    final ink = danger ? const Color(0xffff453a) : theme.colors.textPrimary;
    final fg = primary ? style.onAccent(theme) : ink;
    final radius = BorderRadius.circular(style.corner(8));

    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Pressable(
        onTap: onTap,
        scale: 0.96,
        shape: radius,
        builder: (context, hovered, pressed) => Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: primary
                ? style.accent(theme).withValues(
                    alpha: pressed ? 0.85 : (hovered ? 0.92 : 1.0),
                  )
                : danger
                ? const Color(0xffff453a).withValues(
                    alpha: hovered && enabled ? 0.16 : 0.10,
                  )
                : theme.colors.textPrimary.withValues(
                    alpha: hovered && enabled
                        ? (dark ? 0.15 : 0.11)
                        : (dark ? 0.08 : 0.06),
                  ),
            borderRadius: radius,
            border: primary
                ? null
                : Border.all(
                    color: danger
                        ? const Color(0xffff453a).withValues(alpha: 0.35)
                        : theme.colors.textPrimary.withValues(
                            alpha: dark ? 0.10 : 0.11,
                          ),
                  ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: KitSettingsType.button(
                  context,
                  color: fg,
                  weight: primary ? FontWeight.w600 : FontWeight.w500,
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

/// Clickable navigation/action row inside a settings card with leading icon and
/// trailing chevron or status badge.
class KitSettingsActionRow extends StatelessWidget {
  const KitSettingsActionRow({
    required this.label,
    required this.onTap,
    this.icon,
    this.note,
    this.trailingText,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final String? note;
  final String? trailingText;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final fg = danger ? const Color(0xffff453a) : theme.colors.textPrimary;
    return KitSettingsRow(
      label: label,
      note: note,
      onTap: onTap,
      leading: icon == null
          ? null
          : Icon(
              icon,
              size: 16,
              color: danger ? fg : theme.colors.textSecondary,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (trailingText != null) ...<Widget>[
            Text(
              trailingText!,
              style: KitSettingsType.caption(context),
            ),
            const SizedBox(width: 6),
          ],
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colors.textTertiary,
          ),
        ],
      ),
    );
  }
}

/// Selectable chip pill with optional leading color dots (for palettes/looks)
/// or leading icon.
class KitSettingsChip extends StatelessWidget {
  const KitSettingsChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.swatches,
    this.enabled = true,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final List<Color>? swatches;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(style.corner(8));

    return Opacity(
      opacity: enabled ? 1 : 0.42,
      child: Pressable(
        onTap: enabled ? onTap : null,
        scale: 0.96,
        shape: radius,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent
                : ink.withValues(
                    alpha: hovered && enabled
                        ? (dark ? 0.14 : 0.10)
                        : (dark ? 0.07 : 0.055),
                  ),
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? accent
                  : ink.withValues(alpha: dark ? 0.09 : 0.10),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (swatches != null && swatches!.isNotEmpty) ...<Widget>[
                for (var i = 0; i < swatches!.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: EdgeInsets.only(
                      right: i == swatches!.length - 1 ? 6 : 2,
                    ),
                    decoration: BoxDecoration(
                      color: swatches![i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (selected ? style.onAccent(theme) : ink)
                            .withValues(alpha: 0.30),
                        width: 0.6,
                      ),
                    ),
                  ),
              ] else if (icon != null) ...<Widget>[
                Icon(
                  icon,
                  size: 13,
                  color: selected ? style.onAccent(theme) : ink,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: KitSettingsType.button(
                  context,
                  color: selected ? style.onAccent(theme) : ink,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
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

/// Unified color swatch dot used in accent and tint pickers.
class KitSettingsSwatch extends StatelessWidget {
  const KitSettingsSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
    this.size = 22,
    this.tooltip,
    super.key,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final shape = style.disc(size);
    return Pressable(
      onTap: onTap,
      scale: 0.9,
      shape: shape,
      child: AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fade),
        width: size,
        height: size,
        padding: EdgeInsets.all(selected ? 2 : 0),
        decoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(
            color: selected
                ? theme.colors.textPrimary
                : theme.colors.textPrimary.withValues(alpha: 0.22),
            width: selected ? 1.8 : 0.8,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: style.disc(math.max(4, size - 4)),
          ),
        ),
      ),
    );
  }
}

/// Clean single-line text input styled for Shell Settings.
class KitSettingsTextField extends StatefulWidget {
  const KitSettingsTextField({
    required this.controller,
    required this.hint,
    required this.onSubmitted,
    this.autofocus = true,
    this.maxLength = 40,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onSubmitted;
  final bool autofocus;
  final int maxLength;

  @override
  State<KitSettingsTextField> createState() => _KitSettingsTextFieldState();
}

class _KitSettingsTextFieldState extends State<KitSettingsTextField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    return Container(
      height: 30,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.08 : 0.06),
        borderRadius: BorderRadius.circular(style.corner(8)),
        border: Border.all(
          color: _focus.hasFocus
              ? style.accent(theme).withValues(alpha: 0.85)
              : ink.withValues(alpha: dark ? 0.10 : 0.12),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            maxLength: widget.maxLength,
            maxLines: 1,
            style: KitSettingsType.rowLabel(context),
            cursorColor: style.accent(theme),
            onSubmitted: (_) => widget.onSubmitted(),
            decoration: InputDecoration(
              isDense: true,
              isCollapsed: true,
              counterText: '',
              border: InputBorder.none,
              hintText: widget.hint,
              hintStyle: KitSettingsType.caption(
                context,
                color: ink.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
