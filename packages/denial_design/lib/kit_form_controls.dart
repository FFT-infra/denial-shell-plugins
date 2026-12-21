import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'kit_control_motion_helpers.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_style.dart';

TextStyle kitControlTextStyle(
  KitStyle style, {
  required Color color,
  double fontSize = 13,
  FontWeight weight = FontWeight.w400,
  double height = 1.2,
}) => TextStyle(
  fontFamily: style.fontFamily,
  package: style.fontFamily == null ? null : style.fontPackage,
  fontFamilyFallback: const <String>[
    'Source Han Sans CN',
    'Noto Sans CJK SC',
  ],
  fontSize: fontSize * style.fontScale,
  fontWeight: style.weight(weight),
  height: height,
  color: color,
  decoration: TextDecoration.none,
);

/// Shell checkbox following macOS Tahoe rounded-square geometry and accent tick.
///
/// The keyboard focus ring hugs only the checkbox square itself (never the
/// adjacent label text), matching native macOS AppKit dialogs.
class KitCheckbox extends StatefulWidget {
  const KitCheckbox({
    required this.value,
    required this.onChanged,
    this.label,
    this.size = 16,
    this.labelStyle,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final double size;
  final TextStyle? labelStyle;

  @override
  State<KitCheckbox> createState() => _KitCheckboxState();
}

class _KitCheckboxState extends State<KitCheckbox> {
  bool _ring = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final enabled = widget.onChanged != null;
    final checked = widget.value;
    final radius = BorderRadius.circular(style.corner(4.5));
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return Semantics(
      checked: checked,
      enabled: enabled,
      label: widget.label,
      child: Pressable(
        onTap: enabled ? () => widget.onChanged!(!checked) : null,
        disabled: !enabled,
        semanticLabel: widget.label,
        scale: 0.96,
      shape: radius,
      showRing: false,
      onRingChanged: (active) {
        if (active != _ring) setState(() => _ring = active);
      },
      builder: (context, hovered, pressed) {
        final boxFill = checked
            ? accent.withValues(alpha: enabled ? 1.0 : 0.45)
            : ink.withValues(
                alpha: KitFeedback.plate(
                  dark ? 0.14 : 0.08,
                  hovered: hovered,
                  pressed: pressed,
                  enabled: enabled,
                ),
              );
        final borderColor = checked
            ? const Color(0x00000000)
            : ink.withValues(alpha: dark ? 0.22 : 0.14);

        final box = KitFocusRing(
          active: _ring,
          radius: radius,
          outset: checked ? 0.8 : 0.0,
          contrastRim: checked,
          child: AnimatedContainer(
            duration: KitMotion.duration(context, KitMotion.turn),
            curve: KitMotion.outCubic,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: boxFill,
              borderRadius: radius,
              border: Border.all(color: borderColor, width: 0.75),
            ),
            child: checked
                ? CustomPaint(
                    painter: KitCheckmarkPainter(color: style.onAccent(theme)),
                  )
                : null,
          ),
        );

        final text = widget.label;
        if (text == null) return box;
        final resolvedStyle =
            widget.labelStyle ??
            kitControlTextStyle(
              style,
              color: enabled ? ink : ink.withValues(alpha: 0.45),
            );
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            box,
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: resolvedStyle,
              ),
            ),
          ],
        );
      },
      child: const SizedBox.shrink(),
      ),
    );
  }
}

/// Shell single-line text input with a Tahoe rounded rect and accent focus halo.
class KitTextField extends StatefulWidget {
  const KitTextField({
    required this.controller,
    this.focusNode,
    this.hintText,
    this.leading,
    this.trailing,
    this.showClearButton = false,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.height = 30,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hintText;
  final Widget? leading;
  final Widget? trailing;
  final bool showClearButton;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;
  final double height;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  State<KitTextField> createState() => _KitTextFieldState();
}

class _KitTextFieldState extends State<KitTextField> {
  late FocusNode _node = widget.focusNode ?? FocusNode();
  bool _ownsNode = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _ownsNode = widget.focusNode == null;
    _focused = _node.hasFocus;
    _node.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(KitTextField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      _node.removeListener(_onFocus);
      if (_ownsNode) _node.dispose();
      _ownsNode = widget.focusNode == null;
      _node = widget.focusNode ?? FocusNode();
      _focused = _node.hasFocus;
      _node.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    if (_ownsNode) _node.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() => _focused = _node.hasFocus);
    if (_node.hasFocus && keyboardInput.value) {
      kitEnsureFocusedVisible(context);
    }
  }

  /// Lets Tab / Shift+Tab and vertical arrows leave this single-line input so
  /// dialogs (such as Wi-Fi password prompts) remain 100% keyboard-navigable,
  /// while Left / Right stay reserved for caret movement inside the field.
  KeyEventResult _onFieldKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      keyboardInput.value = true;
      HardwareKeyboard.instance.isShiftPressed
          ? _node.previousFocus()
          : _node.nextFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown && widget.maxLines <= 1) {
      keyboardInput.value = true;
      if (!_node.focusInDirection(TraversalDirection.down)) {
        _node.nextFocus();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp && widget.maxLines <= 1) {
      keyboardInput.value = true;
      if (!_node.focusInDirection(TraversalDirection.up)) {
        _node.previousFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final radius = BorderRadius.circular(style.corner(8));

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onFieldKey,
      child: KitFocusRing(
        active: _focused,
        radius: radius,
        outset: 0.0,
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.turn),
          curve: KitMotion.outCubic,
          height: widget.maxLines > 1 ? null : widget.height,
          constraints: widget.maxLines > 1
              ? BoxConstraints(minHeight: widget.height)
              : null,
          alignment: widget.maxLines > 1 ? Alignment.topLeft : Alignment.center,
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xffffffff).withValues(alpha: 0.08)
                : const Color(0xffffffff),
            borderRadius: radius,
            border: Border.all(
              color: _focused
                  ? accent.withValues(alpha: dark ? 0.45 : 0.35)
                  : ink.withValues(alpha: dark ? 0.18 : 0.14),
              width: 0.75,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: widget.maxLines > 1 ? 8 : 0,
              ),
              child: Row(
                crossAxisAlignment: widget.maxLines > 1
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: <Widget>[
                  if (widget.leading != null) ...<Widget>[
                    widget.leading!,
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _node,
                      autofocus: widget.autofocus,
                      enabled: widget.enabled,
                      obscureText: widget.obscureText,
                      maxLines: widget.maxLines,
                      minLines: widget.minLines,
                      keyboardType: widget.keyboardType,
                      textInputAction: widget.textInputAction,
                      onSubmitted: widget.onSubmitted,
                      onChanged: widget.onChanged,
                      style: kitControlTextStyle(style, color: ink, height: 1.25),
                      cursorColor: accent,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        hintText: widget.hintText,
                        hintStyle: kitControlTextStyle(
                          style,
                          color: ink.withValues(alpha: 0.42),
                        ),
                      ),
                    ),
                  ),
                  if (widget.trailing != null)
                    AnimatedSwitcher(
                      duration: KitMotion.duration(context, KitMotion.turn),
                      switchInCurve: KitMotion.outCubic,
                      switchOutCurve: KitMotion.outCubic,
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Padding(
                        key: const ValueKey<String>('trailing'),
                        padding: const EdgeInsets.only(left: 6),
                        child: widget.trailing!,
                      ),
                    )
                  else if (widget.showClearButton && widget.enabled)
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: widget.controller,
                      builder: (context, textVal, _) =>
                          KitTextFieldClearButton(
                            visible: textVal.text.isNotEmpty,
                            ink: ink,
                            onClear: () {
                              widget.controller.clear();
                              widget.onChanged?.call('');
                            },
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

