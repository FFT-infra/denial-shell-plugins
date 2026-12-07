import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'kit_control_math.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

/// Canonical shell switch used across Topbar, Control Centre, and Settings.
///
/// Geometry, track, border, and knob adapt declaratively from
/// `KitStyle.of(context).archetype.switchVariant`. Supports tap, drag, flick,
/// and keyboard Enter/Space activation with spring choreography.
class KitSwitch extends StatefulWidget {
  const KitSwitch({
    required this.value,
    required this.onChanged,
    this.busy = false,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool busy;

  @override
  State<KitSwitch> createState() => _KitSwitchState();
}

class _KitSwitchState extends State<KitSwitch>
    with SingleTickerProviderStateMixin {
  static const double _capsuleWidth = 46;
  static const double _capsulePad = 2;
  static const double _swell = 4;
  static const Duration _patience = Duration(milliseconds: 1200);

  late final KitSpring _at = KitSpring(
    widget.value ? 1 : -1,
    kitStyle.value.toggle,
  );
  late final KitSpring _held = KitSpring(0, kitStyle.value.pressTuning);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_at, _held]);

  double? _drag;
  bool? _wanted;
  Timer? _giveUp;
  bool _focused = false;

  bool get _ring => _focused && keyboardInput.value;
  bool get _target => _wanted ?? widget.value;
  bool get _enabled => widget.onChanged != null && !widget.busy;

  void _inputChanged() {
    if (_focused && mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    keyboardInput.addListener(_inputChanged);
  }

  void _kick() => _springs.kick(reduceMotion: KitMotion.reduced(context));

  void _head() {
    _at.target = _drag ?? (_target ? 1 : -1);
    _kick();
  }

  void _hold(bool held) {
    _held.target = held ? 1 : 0;
    _kick();
  }

  void _choose(bool next) {
    _giveUp?.cancel();
    if (next == widget.value) {
      setState(() => _wanted = null);
    } else {
      setState(() => _wanted = next);
      _giveUp = Timer(_patience, () {
        if (!mounted) return;
        setState(() => _wanted = null);
        _head();
      });
      widget.onChanged?.call(next);
    }
    _head();
  }

  @override
  void didUpdateWidget(KitSwitch old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _wanted = null;
      _giveUp?.cancel();
    }
    if (_drag == null) _head();
  }

  @override
  void dispose() {
    keyboardInput.removeListener(_inputChanged);
    _giveUp?.cancel();
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final enabled = _enabled;
    final variant = style.switchVariant;
    _at.tune(style.toggle);
    _held.tune(style.pressTuning);
    final drag = _drag;
    final on = drag != null ? drag > 0 : _target;
    final inked = style.liquid || style.flat;

    final double trackW = switch (variant) {
      KitSwitchVariant.omarchy => 36.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => 40.0,
      KitSwitchVariant.material3 => 44.0,
      KitSwitchVariant.capsule => _capsuleWidth,
    };
    final double trackH = switch (variant) {
      KitSwitchVariant.omarchy => 18.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => 20.0,
      KitSwitchVariant.material3 => 24.0,
      KitSwitchVariant.capsule => 26.0,
    };
    final double pad = switch (variant) {
      KitSwitchVariant.omarchy => 2.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => 3.0,
      KitSwitchVariant.material3 => on ? 3.0 : 5.0,
      KitSwitchVariant.capsule => _capsulePad,
    };
    final double knobW = switch (variant) {
      KitSwitchVariant.omarchy ||
      KitSwitchVariant.fluent ||
      KitSwitchVariant.cosmic => 12.0,
      KitSwitchVariant.material3 => on ? 18.0 : 12.0,
      KitSwitchVariant.capsule => inked ? 22.0 : 28.0,
    };
    final double knobH = switch (variant) {
      KitSwitchVariant.omarchy ||
      KitSwitchVariant.fluent ||
      KitSwitchVariant.cosmic => 12.0,
      KitSwitchVariant.material3 => on ? 18.0 : 12.0,
      KitSwitchVariant.capsule => 22.0,
    };
    final double trackRadius = variant == KitSwitchVariant.omarchy
        ? 0.0
        : style.pill(trackH);
    final travel = math.max(1.0, trackW - pad * 2 - knobW);

    final Color activeTrack = variant == KitSwitchVariant.omarchy
        ? theme.colors.textPrimary.withValues(alpha: 0.18)
        : style.accent(theme);
    final Color idleTrack = switch (variant) {
      KitSwitchVariant.omarchy => theme.colors.textPrimary.withValues(
        alpha: 0.04,
      ),
      KitSwitchVariant.fluent => const Color(0x00000000),
      KitSwitchVariant.cosmic => theme.colors.textPrimary.withValues(
        alpha: 0.14,
      ),
      KitSwitchVariant.material3 => theme.colors.surfaceContainerHigh,
      KitSwitchVariant.capsule => theme.colors.textPrimary.withValues(
        alpha: 0.18,
      ),
    };
    final BoxBorder? trackBorder = switch (variant) {
      KitSwitchVariant.omarchy => Border.all(
        color: theme.colors.textPrimary.withValues(alpha: on ? 0.65 : 0.40),
        width: 1,
      ),
      KitSwitchVariant.fluent => Border.all(
        color: on
            ? style.accent(theme)
            : theme.colors.textSecondary.withValues(alpha: 0.72),
        width: 1.2,
      ),
      KitSwitchVariant.cosmic => Border.all(
        color: on ? style.accent(theme) : theme.colors.hairline,
        width: 1,
      ),
      KitSwitchVariant.material3 => Border.all(
        color: on ? style.accent(theme) : theme.colors.hairline,
        width: 1.5,
      ),
      KitSwitchVariant.capsule => style.controlLine(theme),
    };
    final Color knobColor = switch (variant) {
      KitSwitchVariant.omarchy => theme.colors.textPrimary.withValues(
        alpha: on ? 1.0 : 0.65,
      ),
      KitSwitchVariant.fluent ||
      KitSwitchVariant.cosmic ||
      KitSwitchVariant.material3 =>
        on ? style.onAccent(theme) : theme.colors.textSecondary,
      KitSwitchVariant.capsule =>
        !inked
            ? const Color(0xffffffff)
            : on
            ? style.onAccent(theme)
            : theme.colors.textPrimary.withValues(alpha: 0.82),
    };
    final bool castShadow =
        variant == KitSwitchVariant.capsule && !inked;

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        shortcuts: kitActivateKeys,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _choose(!_target);
              return null;
            },
          ),
        },
        onFocusChange: (value) {
          if (value != _focused) setState(() => _focused = value);
          if (value && keyboardInput.value) kitEnsureFocusedVisible(context);
        },
        child: Listener(
          onPointerDown: enabled ? (_) => _hold(true) : null,
          onPointerUp: (_) => _hold(false),
          onPointerCancel: (_) => _hold(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? () => _choose(!_target) : null,
            onHorizontalDragStart: enabled
                ? (_) => setState(
                    () => _drag = _at.value.clamp(-1.0, 1.0).toDouble(),
                  )
                : null,
            onHorizontalDragUpdate: enabled
                ? (details) {
                    final next = switchDragTo(
                      _drag ?? _at.value,
                      details.delta.dx,
                      travel,
                    );
                    _at
                      ..value = next
                      ..target = next
                      ..velocity = 0;
                    setState(() => _drag = next);
                  }
                : null,
            onHorizontalDragEnd: enabled
                ? (details) {
                    final at = _drag ?? _at.value;
                    _drag = null;
                    _choose(
                      switchRelease(
                        at: at,
                        velocity: details.primaryVelocity ?? 0,
                      ),
                    );
                  }
                : null,
            onHorizontalDragCancel: () {
              if (_drag == null) return;
              setState(() => _drag = null);
              _head();
            },
            child: KitFocusRing(
              active: _ring,
              radius: BorderRadius.circular(trackRadius),
              outset: on ? 0.9 : 0.0,
              contrastRim: on,
              child: SizedBox(
                width: trackW,
                height: trackH,
                child: LiquidFill(
                  level: drag != null ? (drag + 1) / 2 : (_target ? 1 : 0),
                  sideways: true,
                  color: activeTrack,
                  base: idleTrack,
                  radius: BorderRadius.circular(trackRadius),
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(trackRadius),
                      border: trackBorder,
                    ),
                    padding: EdgeInsets.all(pad),
                    child: AnimatedBuilder(
                      animation: _springs,
                      builder: (context, _) {
                        final double holdSwell = math.max(0, _held.value);
                        final double glass = variant == KitSwitchVariant.capsule && !inked
                            ? _held.value.clamp(0.0, 1.0)
                            : 0.0;
                        final double currentW =
                            knobW +
                            (variant == KitSwitchVariant.omarchy
                                    ? 0
                                    : _swell * 0.85) *
                                holdSwell;
                        final double currentH =
                            knobH +
                            (variant == KitSwitchVariant.capsule ? 2.4 : 0) *
                                holdSwell;
                        final currentRadius = variant == KitSwitchVariant.omarchy
                            ? 0.0
                            : style.pill(currentH);
                        final Widget knob = Container(
                          width: currentW,
                          height: currentH,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(currentRadius),
                            color: glass > 0
                                ? Color.lerp(
                                    knobColor,
                                    const Color(0x14000000),
                                    glass,
                                  )
                                : knobColor,
                            border: glass > 0.01
                                ? Border.all(
                                    color: Color.fromRGBO(0, 0, 0, 0.24 * glass),
                                    width: 0.85,
                                  )
                                : null,
                            boxShadow: castShadow
                                ? style.cast(<BoxShadow>[
                                    BoxShadow(
                                      color: Color.fromRGBO(
                                        0,
                                        0,
                                        0,
                                        0.20 + 0.10 * glass,
                                      ),
                                      blurRadius: 4 + 3.5 * glass,
                                      offset: Offset(0, 1 + 0.9 * glass),
                                    ),
                                  ])
                                : null,
                          ),
                          foregroundDecoration: glass > 0.01
                              ? BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    math.max(0, currentRadius - 0.8),
                                  ),
                                  border: Border.all(
                                    color: Color.fromRGBO(
                                      255,
                                      255,
                                      255,
                                      0.94 * glass,
                                    ),
                                    width: 1.0,
                                  ),
                                )
                              : null,
                          child: glass > 0.01
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    currentRadius,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: <Widget>[
                                      // Magnified interior track lens stand-in
                                      // (zero extra BackdropFilter cost):
                                      // amplifies track colour slightly inside
                                      // the lifted glass dome.
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: RadialGradient(
                                            center: Alignment.center,
                                            radius: 0.88,
                                            colors: <Color>[
                                              (on ? activeTrack : idleTrack)
                                                  .withValues(
                                                    alpha:
                                                        (on ? 0.34 : 0.18) *
                                                        glass,
                                                  ),
                                              (on ? activeTrack : idleTrack)
                                                  .withValues(
                                                    alpha:
                                                        (on ? 0.14 : 0.06) *
                                                        glass,
                                                  ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // Top & bottom optical meniscus sheen.
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            stops: const <double>[
                                              0.0,
                                              0.42,
                                              0.62,
                                              1.0,
                                            ],
                                            colors: <Color>[
                                              Color.fromRGBO(
                                                255,
                                                255,
                                                255,
                                                0.62 * glass,
                                              ),
                                              Color.fromRGBO(
                                                255,
                                                255,
                                                255,
                                                0.04 * glass,
                                              ),
                                              Color.fromRGBO(
                                                255,
                                                255,
                                                255,
                                                0.02 * glass,
                                              ),
                                              Color.fromRGBO(
                                                255,
                                                255,
                                                255,
                                                0.34 * glass,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : null,
                        );
                        return Align(
                          alignment: Alignment(_at.value, 0),
                          child: SizedBox(
                            width: knobW,
                            height: knobH,
                            child: OverflowBox(
                              maxWidth: knobW + 10,
                              maxHeight: knobH + 10,
                              child: knob,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle _kitControlTextStyle(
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

    return Pressable(
      onTap: enabled ? () => widget.onChanged!(!checked) : null,
      disabled: !enabled,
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
                    painter: _KitCheckmarkPainter(color: style.onAccent(theme)),
                  )
                : null,
          ),
        );

        final text = widget.label;
        if (text == null) return box;
        final resolvedStyle =
            widget.labelStyle ??
            _kitControlTextStyle(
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
    );
  }
}

class _KitCheckmarkPainter extends CustomPainter {
  const _KitCheckmarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.7, size.width * 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.24, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.71)
      ..lineTo(size.width * 0.76, size.height * 0.31);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_KitCheckmarkPainter old) => old.color != color;
}

/// Shell single-line text input with a Tahoe rounded rect and accent focus halo.
class KitTextField extends StatefulWidget {
  const KitTextField({
    required this.controller,
    this.focusNode,
    this.hintText,
    this.leading,
    this.trailing,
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
                      style: _kitControlTextStyle(style, color: ink, height: 1.25),
                      cursorColor: accent,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        hintText: widget.hintText,
                        hintStyle: _kitControlTextStyle(
                          style,
                          color: ink.withValues(alpha: 0.42),
                        ),
                      ),
                    ),
                  ),
                  if (widget.trailing != null) ...<Widget>[
                    const SizedBox(width: 6),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Capsule push button shared across dialogs and alerts.
class KitPushButton extends StatelessWidget {
  const KitPushButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
    this.height = 28,
    this.minWidth = 76,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool destructive;
  final double height;
  final double minWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final enabled = onTap != null;
    final ink = theme.colors.textPrimary;
    final shape = BorderRadius.circular(style.pill(height));
    final accent = destructive ? const Color(0xffff3b30) : style.accent(theme);
    final fg = !enabled
        ? ink.withValues(alpha: dark ? 0.34 : 0.36)
        : primary
        ? style.onAccent(theme)
        : ink;

    return Pressable(
      onTap: onTap,
      disabled: !enabled,
      wash: primary && enabled,
      shape: shape,
      ringContrastRim: primary && enabled && !destructive,
      builder: (context, hovered, pressed) {
        final fill = !enabled
            ? ink.withValues(alpha: dark ? 0.08 : 0.055)
            : primary
            ? accent
            : ink.withValues(
                alpha: KitFeedback.plate(
                  dark ? 0.14 : 0.075,
                  hovered: hovered,
                  pressed: pressed,
                  enabled: true,
                ),
              );
        return AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          height: height,
          constraints: BoxConstraints(minWidth: minWidth),
          padding: padding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: shape,
            border: primary || !style.flat ? null : style.controlLine(theme),
          ),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: _kitControlTextStyle(
              style,
              color: fg,
              weight: primary && enabled ? FontWeight.w600 : FontWeight.w500,
              height: 1.15,
            ),
          ),
        );
      },
      child: const SizedBox.shrink(),
    );
  }
}

/// Canonical archetype-aware slider shared across Topbar, Control Centre,
/// and Shell Settings.
class KitSlider extends StatefulWidget {
  const KitSlider({
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.onActivate,
    this.leadingWidget,
    this.trailingWidget,
    this.height = 18,
    this.inList = false,
    this.enabled = true,
    this.showKnob = true,
    super.key,
  });

  final double value;
  final bool enabled;

  /// Whether the capsule knob is shown at rest. Floating Control Centre tiles
  /// keep it hidden until the pointer enters the tile or drags it, matching
  /// macOS Tahoe.
  final bool showKnob;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  /// Optional Enter/Space handler while keyboard-focused (for example opening
  /// the Display or Sound detail page from Control Centre).
  final VoidCallback? onActivate;
  final Widget? leadingWidget;
  final Widget? trailingWidget;
  final double height;
  final bool inList;

  @override
  State<KitSlider> createState() => _KitSliderState();
}

class _KitSliderState extends State<KitSlider>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _follow = KitSpringTuning(420, 1);
  static const KitSpringTuning _macGlassHold = KitSpringTuning(440, 0.76);
  static const KitSpringTuning _knobRevealTuning = KitSpringTuning(460, 0.92);
  static const KitSpringTuning _ringEnterTuning = KitSpringTuning(560, 0.84);
  static const KitSpringTuning _ringExitTuning = KitSpringTuning(820, 1.0);
  static const KitSpringTuning _pulseTuning = KitSpringTuning(520, 0.72);
  static const Duration _echoWait = Duration(milliseconds: 400);
  static const Duration _stepWait = Duration(milliseconds: 300);

  late final KitSpring _shown = KitSpring(
    widget.value.clamp(0.0, 1.0).toDouble(),
    _follow,
  );
  late final KitSpring _held = KitSpring(0, kitStyle.value.pressTuning);
  late final KitSpring _knobReveal = KitSpring(
    widget.showKnob ? 1 : 0,
    _knobRevealTuning,
  );
  late final KitSpring _ringProgress = KitSpring(0, _ringEnterTuning);
  late final KitSpring _stepPulse = KitSpring(0, _pulseTuning);
  late final KitSpring _overdrag = KitSpring(0, _macGlassHold);
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[_shown, _held, _knobReveal, _ringProgress, _stepPulse, _overdrag],
  );
  final ValueNotifier<int> _poke = ValueNotifier<int>(0);

  double? _pending;
  double? _stepping;
  Timer? _stepEnd;
  Timer? _pulseEnd;
  double? _echo;
  Timer? _echoEnd;
  bool _dragging = false;
  bool _focused = false;
  bool _ringEntering = true;
  double _width = 0;

  bool get _ring => _focused && keyboardInput.value;
  double get _knob => widget.height * 1.5;
  bool get _wantKnob =>
      widget.showKnob || _pending != null || _stepping != null || _focused;

  void _syncRing() {
    final active = _ring;
    final next = active ? 1.0 : 0.0;
    if (_ringProgress.target == next) return;
    _ringEntering = active;
    _ringProgress
      ..tune(active ? _ringEnterTuning : _ringExitTuning)
      ..target = next;
    _kick();
  }

  void _nudgePulse() {
    _stepPulse.target = 1.0;
    _kick();
    _pulseEnd?.cancel();
    _pulseEnd = Timer(const Duration(milliseconds: 110), () {
      if (!mounted) return;
      _stepPulse.target = 0.0;
      _kick();
    });
  }

  void _syncKnobReveal() {
    final next = _wantKnob ? 1.0 : 0.0;
    if (_knobReveal.target == next) return;
    _knobReveal.target = next;
    _kick();
  }

  void _inputChanged() {
    if (_focused && mounted) {
      _syncRing();
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    keyboardInput.addListener(_inputChanged);
  }

  void _kick() => _springs.kick(reduceMotion: KitMotion.reduced(context));

  void _followTo(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if (_shown.target == next) return;
    _shown.target = next;
    _kick();
  }

  void _put(double value) {
    _shown
      ..value = value
      ..target = value
      ..velocity = 0;
    _poke.value++;
  }

  void _expectEcho(double value) {
    _echo = value;
    _echoEnd?.cancel();
    _echoEnd = Timer(_echoWait, () {
      _echo = null;
      if (mounted) _followTo(widget.value);
    });
  }

  void _grab(double dx) {
    final next = sliderValueAt(dx, _width, _knob);
    if (_pending == null) {
      _finishSteps();
      _echoEnd?.cancel();
      _echo = null;
      widget.onChangeStart?.call();
      _held.target = 1;
      _kick();
    }
    final halfKnob = _knob / 2;
    final double excess;
    if (dx < halfKnob) {
      excess = dx - halfKnob;
    } else if (_width > halfKnob && dx > _width - halfKnob) {
      excess = dx - (_width - halfKnob);
    } else {
      excess = 0.0;
    }
    final double elastic = excess == 0.0
        ? 0.0
        : (excess.sign * 5.0 * (1.0 - 1.0 / (1.0 + excess.abs() / 42.0)));
    _overdrag
      ..value = elastic
      ..target = elastic
      ..velocity = 0;
    _pending = next;
    _put(next);
    _syncKnobReveal();
    widget.onChanged(next);
  }

  void _release() {
    final value = _pending;
    if (value == null) return;
    _pending = null;
    _expectEcho(value);
    _held.target = 0;
    _overdrag.target = 0;
    _syncKnobReveal();
    _kick();
    widget.onChangeEnd?.call(value);
  }

  void _step(double delta) {
    if (_pending != null || delta == 0) return;
    final from = _stepping ?? _echo ?? widget.value;
    final next = sliderNudge(from, delta);
    if (_stepping == null) {
      _echoEnd?.cancel();
      _echo = null;
      widget.onChangeStart?.call();
    }
    _stepping = next;
    _syncKnobReveal();
    _followTo(next);
    widget.onChanged(next);
    _stepEnd?.cancel();
    _stepEnd = Timer(_stepWait, _finishSteps);
  }

  void _finishSteps() {
    final value = _stepping;
    _stepEnd?.cancel();
    if (value == null) return;
    _stepping = null;
    if (mounted) {
      _syncKnobReveal();
      _expectEcho(value);
    }
    widget.onChangeEnd?.call(value);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final fine = HardwareKeyboard.instance.isShiftPressed;
    final delta = fine ? 0.01 : sliderKeyStep;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _nudgePulse();
      _step(-delta);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _nudgePulse();
      _step(delta);
    } else if (key == LogicalKeyboardKey.home) {
      _nudgePulse();
      _step(-1);
    } else if (key == LogicalKeyboardKey.end) {
      _nudgePulse();
      _step(1);
    } else if (widget.onActivate != null &&
        event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      widget.onActivate!.call();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = (event as PointerScrollEvent).scrollDelta;
      _step(sliderWheelDelta(scroll.dx, scroll.dy));
    });
  }

  @override
  void didUpdateWidget(KitSlider old) {
    super.didUpdateWidget(old);
    if (old.showKnob != widget.showKnob) {
      _syncKnobReveal();
    }
    if (_pending != null || _stepping != null) return;
    final echo = _echo;
    if (echo != null) {
      if ((widget.value - echo).abs() > 0.015) return;
      _echo = null;
      _echoEnd?.cancel();
    }
    _followTo(widget.value);
  }

  @override
  void dispose() {
    keyboardInput.removeListener(_inputChanged);
    _echoEnd?.cancel();
    _stepEnd?.cancel();
    _pulseEnd?.cancel();
    final open = _stepping ?? _pending;
    final end = widget.onChangeEnd;
    if (open != null && end != null) scheduleMicrotask(() => end(open));
    _springs.dispose();
    _poke.dispose();
    super.dispose();
  }

  Widget _surface(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final paint = CustomPaint(
      painter: _KitSliderPainter(
        repaint: Listenable.merge(<Listenable>[_springs, _poke]),
        shown: _shown,
        held: _held,
        knobReveal: _knobReveal,
        ringProgress: _ringProgress,
        stepPulse: _stepPulse,
        overdrag: _overdrag,
        ringEntering: _ringEntering,
        knobHeight: widget.height,
        accent: style.accent(theme),
        ink: theme.colors.textPrimary,
        panelBg: theme.colors.surfaceContainer,
        archetype: style.archetype,
        variant: style.sliderVariant,
        square: style.square,
        flat: style.flat,
        shade: style.shadow,
        capsuleTrack:
            !widget.inList &&
            !style.square &&
            !style.flat &&
            style.sliderVariant == KitSliderVariant.capsuleGlass,
        dark: theme.brightness == Brightness.dark,
      ),
      child: SizedBox(height: widget.height + 14, width: double.infinity),
    );
    if (widget.inList) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _grab(d.localPosition.dx),
        onTapUp: (_) => _release(),
        onTapCancel: () {
          if (!_dragging) _release();
        },
        onHorizontalDragStart: (d) {
          _dragging = true;
          _grab(d.localPosition.dx);
        },
        onHorizontalDragUpdate: (d) => _grab(d.localPosition.dx),
        onHorizontalDragEnd: (_) {
          _dragging = false;
          _release();
        },
        onHorizontalDragCancel: () {
          _dragging = false;
          _release();
        },
        child: paint,
      );
    }
    return Listener(
      onPointerSignal: _onSignal,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          _KitEagerSlide: GestureRecognizerFactoryWithHandlers<_KitEagerSlide>(
            _KitEagerSlide.new,
            (recognizer) {
              recognizer
                ..onDown = ((d) => _grab(d.localPosition.dx))
                ..onUpdate = ((d) => _grab(d.localPosition.dx))
                ..onEnd = ((_) => _release())
                ..onCancel = _release;
            },
          ),
        },
        child: paint,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    _held.tune(
      style.sliderVariant == KitSliderVariant.capsuleGlass &&
              style.archetype != KitShellArchetype.denial &&
              !style.flat &&
              !style.square
          ? _macGlassHold
          : style.pressTuning,
    );
    final row = Row(
      children: <Widget>[
        ?widget.leadingWidget,
        Expanded(
          child: Focus(
            canRequestFocus: widget.enabled,
            onKeyEvent: _onKey,
            onFocusChange: (focused) {
              if (focused != _focused) {
                setState(() => _focused = focused);
                _syncKnobReveal();
                _syncRing();
              }
              if (focused && keyboardInput.value) {
                kitEnsureFocusedVisible(context);
              }
            },
            child: LayoutBuilder(
              builder: (context, constraints) {
                _width = constraints.maxWidth;
                return _surface(context);
              },
            ),
          ),
        ),
        ?widget.trailingWidget,
      ],
    );
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: AnimatedOpacity(
        opacity: widget.enabled ? 1 : 0.4,
        duration: KitMotion.duration(context, KitMotion.tap),
        child: row,
      ),
    );
  }
}

class _KitEagerSlide extends HorizontalDragGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _KitSliderPainter extends CustomPainter {
  _KitSliderPainter({
    required Listenable repaint,
    required this.shown,
    required this.held,
    required this.knobReveal,
    required this.ringProgress,
    required this.stepPulse,
    required this.overdrag,
    required this.ringEntering,
    required this.knobHeight,
    required this.accent,
    required this.ink,
    required this.panelBg,
    required this.archetype,
    required this.variant,
    required this.square,
    required this.flat,
    required this.shade,
    this.capsuleTrack = false,
    this.dark = false,
  }) : super(repaint: repaint);

  final KitSpring shown;
  final KitSpring held;
  final KitSpring knobReveal;
  final KitSpring ringProgress;
  final KitSpring stepPulse;
  final KitSpring overdrag;
  final bool ringEntering;
  final double knobHeight;
  final Color accent;
  final Color ink;
  final Color panelBg;
  final KitShellArchetype archetype;
  final KitSliderVariant variant;
  final bool square;
  final bool flat;
  final double shade;
  final bool capsuleTrack;
  final bool dark;

  bool get _hasRing => ringProgress.value > 0.004;

  static const Color _white = Color(0xffffffff);
  static const Color _black = Color(0xff000000);

  @override
  void paint(Canvas canvas, Size size) {
    final h = knobHeight;
    final swell = held.value;
    final glass = swell.clamp(0.0, 1.0).toDouble();
    final cy = size.height / 2;

    switch (variant) {
      case KitSliderVariant.omarchy:
        _paintOmarchy(canvas, size, cy, glass);
      case KitSliderVariant.fluent:
        _paintFluent(canvas, size, cy, glass);
      case KitSliderVariant.m3Expressive:
        _paintExpressive(canvas, size, cy, glass, isAx: false);
      case KitSliderVariant.axExpressive:
        _paintExpressive(canvas, size, cy, glass, isAx: true);
      case KitSliderVariant.thinTrack:
        _paintThinTrack(canvas, size, cy, glass);
      case KitSliderVariant.capsuleGlass:
        _paintCapsuleGlass(canvas, size, cy, h, swell, glass);
    }
  }

  void _paintOmarchy(Canvas canvas, Size size, double cy, double glass) {
    const trackH = 4.0;
    final knobD = 12.0 + 1.8 * glass;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    const r = Radius.circular(2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = ink,
    );
    final center = Offset(cx, cy);
    canvas.drawCircle(center, knobD / 2 + 1.5, Paint()..color = panelBg);
    canvas.drawCircle(center, knobD / 2, Paint()..color = ink);
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintFluent(Canvas canvas, Size size, double cy, double glass) {
    const trackH = 4.0;
    const knobD = 18.0;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    const r = Radius.circular(2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: dark ? 0.22 : 0.18),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = accent,
    );
    final center = Offset(cx, cy);
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()..color = dark ? const Color(0xff454545) : _white,
    );
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = (dark ? _white : _black).withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, 4.5 + 1.5 * glass, Paint()..color = accent);
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          const Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintExpressive(
    Canvas canvas,
    Size size,
    double cy,
    double glass, {
    required bool isAx,
  }) {
    final trackH = isAx ? 14.0 : 8.0;
    const handleW = 4.0;
    final handleH = (isAx ? 22.0 : 20.0) + 2.0 * glass;
    final cx = sliderCentreFor(shown.value, size.width, handleW + 8);
    const gap = 4.0;
    final r = Radius.circular(isAx ? 7 : 4);
    if (cx + gap < size.width) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          math.min(size.width, cx + gap),
          cy - trackH / 2,
          size.width,
          cy + trackH / 2,
          r,
        ),
        Paint()
          ..color = isAx
              ? ink.withValues(alpha: dark ? 0.14 : 0.12)
              : accent.withValues(alpha: dark ? 0.22 : 0.20),
      );
    }
    if (cx - gap > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          cy - trackH / 2,
          math.max(0, cx - gap),
          cy + trackH / 2,
          r,
        ),
        Paint()..color = accent,
      );
    }
    final handle = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: handleW, height: handleH),
      const Radius.circular(2),
    );
    if (isAx) {
      canvas.drawRRect(
        handle.inflate(2),
        Paint()..color = dark ? _black : _white,
      );
    }
    canvas.drawRRect(handle, Paint()..color = accent);
    if (_hasRing) _drawRing(canvas, handle);
  }

  void _paintThinTrack(Canvas canvas, Size size, double cy, double glass) {
    final isGnome = archetype == KitShellArchetype.gnome;
    final isPlasma = archetype == KitShellArchetype.plasma;
    final isCosmic = archetype == KitShellArchetype.cosmic;
    final trackH = (isGnome || isPlasma || isCosmic) ? 4.0 : 6.0;
    final knobD = ((isGnome || isPlasma) ? 16.0 : 14.0) + 2.0 * glass;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    final r = Radius.circular(trackH / 2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: dark ? 0.18 : 0.16),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = accent,
    );
    final center = Offset(cx, cy);
    if (shade > 0 && !isCosmic) {
      canvas.drawCircle(
        center + const Offset(0, 1),
        knobD / 2,
        Paint()
          ..color = _black.withValues(alpha: 0.22 * shade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()..color = isCosmic ? accent : _white,
    );
    if (!isCosmic && (isPlasma || !dark)) {
      canvas.drawCircle(
        center,
        knobD / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isPlasma ? 1.4 : 0.8
          ..color = isPlasma ? accent : _black.withValues(alpha: 0.16),
      );
    }
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintCapsuleGlass(
    Canvas canvas,
    Size size,
    double cy,
    double h,
    double swell,
    double glass,
  ) {
    final denialCapsule = archetype == KitShellArchetype.denial;
    final macCapsule = capsuleTrack && !denialCapsule;
    final macSettings = !capsuleTrack && !denialCapsule;
    final baseTrack = macCapsule
        ? (h * 0.20)
        : macSettings
        ? (h * 0.28)
        : (capsuleTrack ? (h * 0.44) : (h / 3));
    // Fluid vertical micro-expansion while actively dragging (continuity-craft).
    final track = macCapsule
        ? baseTrack * (1.0 + 0.34 * glass)
        : baseTrack;
    final double stretch = macCapsule ? overdrag.value : 0.0;
    final double leftEdge = stretch < 0 ? stretch : 0.0;
    final double rightEdge = size.width + (stretch > 0 ? stretch : 0.0);
    final knobRestW = macCapsule
        ? h * 1.24
        : macSettings
        ? h * 1.625
        : (capsuleTrack ? h * 1.32 : h * 1.5);
    final knobRestH = macCapsule
        ? h * 0.74
        : macSettings
        ? h * 0.94
        : (capsuleTrack ? h * 0.88 : h);
    final centre =
        sliderCentreFor(shown.value, size.width, knobRestW) + stretch * 0.65;
    final fill = macCapsule
        ? _white
        : capsuleTrack
        ? Color.lerp(_white, accent, 0.10 * glass)!
        : macSettings
        ? accent
        : Color.lerp(accent, _black, 0.24 * glass)!;
    final groove = ink.withValues(
      alpha: macCapsule
          ? (dark ? 0.26 : 0.18)
          : macSettings
          ? (dark ? 0.26 : 0.18)
          : (capsuleTrack ? (dark ? 0.20 : 0.15) : 0.16),
    );
    final radius = Radius.circular(square ? 0 : track / 2);

    final double reveal = macCapsule
        ? knobReveal.value.clamp(0.0, 1.0).toDouble()
        : 1.0;
    final trackRect = RRect.fromLTRBR(
      leftEdge,
      cy - track / 2,
      rightEdge,
      cy + track / 2,
      radius,
    );
    canvas.drawRRect(trackRect, Paint()..color = groove);
    // When the capsule knob is hidden at rest (macOS HUD / Control Centre),
    // span the fill cleanly from true 0% (zero leftover stub) to true 100%
    // (flush to the right edge), morphing smoothly to knob `centre` on hover.
    final double rawEnd =
        shown.value.clamp(0.0, 1.0) * size.width + (stretch > 0 ? stretch : 0.0);
    final double fillEnd = macCapsule
        ? (rawEnd + (centre - rawEnd) * reveal)
        : centre;
    if (fillEnd - leftEdge > 0.5) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          leftEdge,
          cy - track / 2,
          fillEnd,
          cy + track / 2,
          radius,
        ),
        Paint()..color = fill,
      );
    }
    if (capsuleTrack && !macCapsule) {
      canvas.drawRRect(
        trackRect.deflate(0.35),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = (dark ? _white : _black).withValues(
            alpha: dark ? 0.18 : 0.08,
          ),
      );
    }
    if (reveal <= 0.005) {
      if (_hasRing) {
        _drawRing(
          canvas,
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(centre, cy),
              width: knobRestW,
              height: knobRestH,
            ),
            Radius.circular(square ? 0 : knobRestH / 2),
          ),
        );
      }
      return;
    }

    final double rScale = 0.68 + 0.32 * reveal;
    final double holdExpand = math.max(0.0, swell);
    final double knobHeightNow =
        knobRestH * (1.0 + 0.52 * holdExpand) * rScale;
    final double knobWidthNow =
        knobRestW * (1.0 + 0.42 * holdExpand) * rScale;
    final box = Rect.fromCenter(
      center: Offset(centre, cy),
      width: knobWidthNow,
      height: knobHeightNow,
    );
    final knob = RRect.fromRectAndRadius(
      box,
      Radius.circular(square ? 0 : knobHeightNow / 2),
    );

    if (flat) {
      canvas.drawRRect(
        knob,
        Paint()
          ..color = Color.lerp(ink, accent, glass)!.withValues(alpha: reveal),
      );
      if (_hasRing) _drawRing(canvas, knob);
      return;
    }

    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(box.inflate(24)),
          Path()..addRRect(knob),
        ),
      )
      ..drawRRect(
        knob.shift(Offset(0, 1 + 0.8 * glass)),
        Paint()
          ..color = _black.withValues(
            alpha: (0.22 - 0.06 * glass) * shade * reveal,
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            2.2 + 2.6 * glass,
          ),
      )
      ..restore();

    canvas
      ..save()
      ..clipRRect(knob);
    if (glass > 0) {
      // Optical dome magnification inside the lifted glass capsule (inspired
      // by iOS/macOS 26 & glisse): magnify the underlying track 1.34x with
      // subtle edge refraction flare at the left/right bevels, zero extra
      // BackdropFilter passes.
      final thick = track * (1.0 + 0.34 * glass);
      final flare = track * (1.0 + 0.48 * glass);
      final lensFill = macCapsule
          ? _white
          : Color.lerp(fill, _white, 0.14 * glass)!;
      final lensGroove = groove.withValues(
        alpha: (groove.a * (1.0 + 0.28 * glass)).clamp(0.0, 1.0),
      );
      final leftEdgeW = math.min(box.width * 0.16, 4.5);
      canvas
        ..drawRect(
          Rect.fromLTRB(centre, cy - thick / 2, box.right, cy + thick / 2),
          Paint()..color = lensGroove,
        )
        ..drawRect(
          Rect.fromLTRB(box.left, cy - thick / 2, centre, cy + thick / 2),
          Paint()..color = lensFill,
        )
        // Subtle bevel magnification pinch near the left & right curved rims.
        ..drawRect(
          Rect.fromLTRB(
            box.left,
            cy - flare / 2,
            math.min(centre, box.left + leftEdgeW),
            cy + flare / 2,
          ),
          Paint()..color = lensFill.withValues(alpha: lensFill.a * 0.45 * glass),
        )
        ..drawRect(
          Rect.fromLTRB(
            math.max(centre, box.right - leftEdgeW),
            cy - flare / 2,
            box.right,
            cy + flare / 2,
          ),
          Paint()
            ..color = lensGroove.withValues(alpha: lensGroove.a * 0.45 * glass),
        );
    }
    canvas.drawRect(
      box,
      Paint()..color = _white.withValues(alpha: (1.0 - 0.88 * glass) * reveal),
    );
    if (glass > 0) {
      canvas
        ..drawRect(
          box,
          Paint()..color = _black.withValues(alpha: 0.05 * glass * reveal),
        )
        ..drawRect(
          Rect.fromLTRB(box.left, box.top, box.right, cy),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                _white.withValues(alpha: 0.52 * glass * reveal),
                _white.withValues(alpha: 0),
              ],
            ).createShader(box),
        )
        ..drawRect(
          Rect.fromLTRB(box.left, cy, box.right, box.bottom),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: <Color>[
                _white.withValues(alpha: 0.26 * glass * reveal),
                _white.withValues(alpha: 0),
              ],
            ).createShader(box),
        );
    }
    canvas.restore();

    if (glass > 0) {
      canvas
        ..drawRRect(
          knob,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85
            ..color = _black.withValues(alpha: 0.30 * glass * reveal),
        )
        ..drawRRect(
          knob.deflate(0.7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                _white.withValues(alpha: 0.94 * glass * reveal),
                _white.withValues(alpha: 0.45 * glass * reveal),
              ],
            ).createShader(box),
        );
    } else if (!dark) {
      canvas.drawRRect(
        knob,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = _black.withValues(alpha: 0.08 * reveal),
      );
    }
    if (_hasRing) _drawRing(canvas, knob);
  }

  void _drawRing(Canvas canvas, RRect knob) => kitPaintFocusHalo(
    canvas,
    knob,
    accent: accent,
    progress: ringProgress.value,
    dark: dark,
    flat: flat,
    square: square,
    entering: ringEntering,
    outset: 0.0,
    pulse: stepPulse.value,
  );

  @override
  bool shouldRepaint(_KitSliderPainter old) =>
      old.knobReveal != knobReveal ||
      old.ringEntering != ringEntering ||
      old.knobHeight != knobHeight ||
      old.accent != accent ||
      old.ink != ink ||
      old.panelBg != panelBg ||
      old.archetype != archetype ||
      old.variant != variant ||
      old.square != square ||
      old.flat != flat ||
      old.shade != shade ||
      old.capsuleTrack != capsuleTrack ||
      old.dark != dark;
}

/// Option item for [KitSegmentedControl].
@immutable
class KitSegmentOption<T> {
  const KitSegmentOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Canonical segmented control shared across Topbar and Dock settings.
///
/// Supports both compact inline pills (`expanded: false`) and full-width
/// spring-sliding plates with icons (`expanded: true`), live horizontal
/// drag-to-select with rubber-band edge resistance and lift swell, plus
/// arrow-key stepping via [KitKeyStop].
class KitSegmentedControl<T> extends StatefulWidget {
  const KitSegmentedControl({
    required this.value,
    required this.options,
    required this.onChanged,
    this.expanded = false,
    this.enabled = true,
    super.key,
  });

  final T value;
  final List<KitSegmentOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool expanded;
  final bool enabled;

  @override
  State<KitSegmentedControl<T>> createState() => _KitSegmentedControlState<T>();
}

class _KitSegmentedControlState<T> extends State<KitSegmentedControl<T>>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _restSlide = KitSpringTuning(680, 0.88);
  static const KitSpringTuning _dragSlide = KitSpringTuning(1200, 0.92);
  static const KitSpringTuning _liftTuning = KitSpringTuning(520, 0.84);

  late final KitSpring _slide = KitSpring(_activeIndex.toDouble(), _restSlide);
  late final KitSpring _lift = KitSpring(0.0, _liftTuning);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_slide, _lift]);

  bool _dragging = false;
  double? _dragIndex;
  int? _previewIndex;

  int get _activeIndex => math.max(
    0,
    widget.options.indexWhere((o) => o.value == widget.value),
  );

  void _kick() => _springs.kick(reduceMotion: KitMotion.reduced(context));

  @override
  void didUpdateWidget(KitSegmentedControl<T> old) {
    super.didUpdateWidget(old);
    if (!_dragging) {
      final idx = _activeIndex.toDouble();
      if ((_slide.target - idx).abs() > 1e-4) {
        _slide
          ..tune(_restSlide)
          ..target = idx;
        _kick();
      }
    }
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  /// Rubber-bands [raw] gently past `0 .. maxIdx` when dragging past an edge.
  double _rubberBand(double raw, double maxIdx) {
    if (raw < 0) return raw / 4.5;
    if (raw > maxIdx) return maxIdx + (raw - maxIdx) / 4.5;
    return raw;
  }

  void _startDrag(double localDx, double innerW) {
    if (!widget.enabled || widget.options.length < 2 || innerW <= 0) return;
    final n = widget.options.length;
    final segW = innerW / n;
    final raw = ((localDx / segW) - 0.5).clamp(0.0, (n - 1).toDouble());
    setState(() {
      _dragging = true;
      _dragIndex = raw;
      _previewIndex = raw.round().clamp(0, n - 1);
    });
    _slide
      ..tune(_dragSlide)
      ..target = raw;
    _lift.target = 1.0;
    _kick();
  }

  void _updateDrag(double localDx, double innerW) {
    if (!_dragging || innerW <= 0) return;
    final n = widget.options.length;
    final segW = innerW / n;
    final maxIdx = (n - 1).toDouble();
    final raw = (localDx / segW) - 0.5;
    final band = _rubberBand(raw, maxIdx);
    final preview = raw.round().clamp(0, n - 1);
    if (preview != _previewIndex) {
      setState(() => _previewIndex = preview);
    }
    _dragIndex = band;
    _slide
      ..tune(_dragSlide)
      ..target = band;
    _kick();
  }

  void _endDrag() {
    if (!_dragging) return;
    final n = widget.options.length;
    final chosen = (_previewIndex ?? _dragIndex?.round() ?? _activeIndex)
        .clamp(0, n - 1);
    setState(() {
      _dragging = false;
      _dragIndex = null;
      _previewIndex = null;
    });
    _slide
      ..tune(_restSlide)
      ..target = chosen.toDouble();
    _lift.target = 0.0;
    _kick();
    if (chosen != _activeIndex) {
      widget.onChanged(widget.options[chosen].value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    if (options.isEmpty) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final activeIndex = _activeIndex;
    final highlightedIndex = _previewIndex ?? activeIndex;
    final outerRadius = BorderRadius.circular(style.corner(8));
    final innerRadius = BorderRadius.circular(style.corner(6));

    void stepBy(int delta) {
      if (!widget.enabled || options.length < 2) return;
      final next = (activeIndex + delta).clamp(0, options.length - 1);
      if (next != activeIndex) widget.onChanged(options[next].value);
    }

    if (!widget.expanded) {
      return KitKeyStop(
        enabled: widget.enabled,
        shape: outerRadius,
        onStep: stepBy,
        child: Container(
          height: 30,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: dark ? 0.08 : 0.06),
            borderRadius: outerRadius,
            border: Border.all(
              color: ink.withValues(alpha: dark ? 0.08 : 0.09),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final option in options)
                _CompactSegmentButton(
                  label: option.label,
                  icon: option.icon,
                  selected: option.value == widget.value,
                  enabled: widget.enabled,
                  radius: innerRadius,
                  onTap: () => widget.onChanged(option.value),
                ),
            ],
          ),
        ),
      );
    }

    // Expanded full-width variant with spring-sliding active plate + live
    // pointer drag-to-select with lift swell and rubber-band edge damping.
    return KitKeyStop(
      enabled: widget.enabled,
      shape: outerRadius,
      onStep: stepBy,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : options.length * 100.0;
          const pad = 3.0;
          final innerW = math.max(0.0, width - pad * 2);
          final segW = innerW / options.length;
          final showIcon = segW >= 78;
          final activeFill = style.flat
              ? style.accent(theme).withValues(alpha: dark ? 0.24 : 0.16)
              : dark
              ? ink.withValues(alpha: 0.16)
              : const Color(0xffffffff);
          final activeBorder = style.flat
              ? style.accent(theme).withValues(alpha: 0.65)
              : dark
              ? ink.withValues(alpha: 0.16)
              : ink.withValues(alpha: 0.12);

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: widget.enabled
                ? (d) => _startDrag(d.localPosition.dx - pad, innerW)
                : null,
            onHorizontalDragUpdate: widget.enabled
                ? (d) => _updateDrag(d.localPosition.dx - pad, innerW)
                : null,
            onHorizontalDragEnd: widget.enabled ? (_) => _endDrag() : null,
            onHorizontalDragCancel: _endDrag,
            child: Container(
              height: 36,
              padding: const EdgeInsets.all(pad),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: dark ? 0.07 : 0.055),
                borderRadius: outerRadius,
                border: Border.all(
                  color: ink.withValues(alpha: dark ? 0.08 : 0.09),
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _springs,
                    builder: (context, _) {
                      final lift = _lift.value.clamp(0.0, 1.0);
                      final sx = 1.0 + 0.03 * lift;
                      final sy = 1.0 + 0.06 * lift;
                      return Positioned(
                        left: _slide.value * segW,
                        top: 0,
                        bottom: 0,
                        width: segW,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(sx, sy, 1),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: lift > 0.01 && !style.flat
                                  ? Color.lerp(
                                      activeFill,
                                      dark
                                          ? const Color(0x38ffffff)
                                          : const Color(0xf4ffffff),
                                      lift * 0.55,
                                    )
                                  : activeFill,
                              borderRadius: innerRadius,
                              border: Border.all(
                                color: lift > 0.01 && !style.flat
                                    ? Color.lerp(
                                        activeBorder,
                                        const Color(0x66ffffff),
                                        lift * 0.6,
                                      )!
                                    : activeBorder,
                                width: 0.9,
                              ),
                              boxShadow: dark || style.flat
                                  ? null
                                  : <BoxShadow>[
                                      BoxShadow(
                                        color: Color.fromRGBO(
                                          0,
                                          0,
                                          0,
                                          0.08 + 0.08 * lift,
                                        ),
                                        blurRadius: 4 + 4 * lift,
                                        offset: Offset(0, 1 + 1.2 * lift),
                                      ),
                                    ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < options.length; i++)
                        Expanded(
                          child: _ExpandedSegmentButton(
                            label: options[i].label,
                            icon: showIcon ? options[i].icon : null,
                            selected: i == highlightedIndex,
                            enabled: widget.enabled,
                            radius: innerRadius,
                            onTap: () => widget.onChanged(options[i].value),
                          ),
                        ),
                    ],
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

class _CompactSegmentButton extends StatelessWidget {
  const _CompactSegmentButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.radius,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final BorderRadius radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final bg = !selected
        ? const Color(0x00000000)
        : style.flat
        ? style.accent(theme).withValues(alpha: dark ? 0.26 : 0.16)
        : dark
        ? ink.withValues(alpha: 0.18)
        : const Color(0xffffffff);
    final fg = selected ? ink : theme.colors.textSecondary;

    return Pressable(
      onTap: !enabled || selected ? null : onTap,
      scale: 0.96,
      shape: radius,
      child: AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.turn),
        curve: KitMotion.outCubic,
        height: 24,
        constraints: const BoxConstraints(minWidth: 42),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: selected && style.flat
              ? Border.all(
                  color: style.accent(theme).withValues(alpha: 0.6),
                  width: 0.8,
                )
              : null,
          boxShadow: selected && !dark && !style.flat
              ? const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: style.fontFamily,
                package: style.fontFamily == null ? null : style.fontPackage,
                fontFamilyFallback: const <String>[
                  'Source Han Sans CN',
                  'Noto Sans CJK SC',
                ],
                fontSize: 12 * style.fontScale,
                fontWeight: style.weight(
                  selected ? FontWeight.w600 : FontWeight.w400,
                ),
                height: 1.2,
                color: fg,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpandedSegmentButton extends StatelessWidget {
  const _ExpandedSegmentButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.radius,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final BorderRadius radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final fg = selected
        ? theme.colors.textPrimary
        : theme.colors.textSecondary;
    return Pressable(
      onTap: !enabled || selected ? null : onTap,
      scale: 0.98,
      wash: !selected,
      shape: radius,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? style.accent(theme) : fg,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: style.fontFamily,
                    package:
                        style.fontFamily == null ? null : style.fontPackage,
                    fontFamilyFallback: const <String>[
                      'Source Han Sans CN',
                      'Noto Sans CJK SC',
                    ],
                    fontSize: 12.5 * style.fontScale,
                    fontWeight: style.weight(
                      selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    height: 1.2,
                    color: fg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
