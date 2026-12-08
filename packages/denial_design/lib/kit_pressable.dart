import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'kit_feedback.dart';
import 'kit_focus_ring.dart';
import 'kit_motion.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

export 'kit_feedback.dart';
export 'kit_focus_ring.dart';

/// Whether the last pointer seen was a finger. A hover hint has to be drawn
/// all the time for a finger, which never hovers.
final ValueNotifier<bool> touchInput = ValueNotifier<bool>(false);

/// Whether the last input was a key rather than a pointer: the only time a
/// focus ring shows, and the only time focus follows into a detail page.
/// The framework's own highlight mode cannot say, since a mouse counts as
/// "traditional" there just as a keyboard does.
final ValueNotifier<bool> keyboardInput = ValueNotifier<bool>(false);

bool _inputWatched = false;

/// Starts telling fingers from pointers and keys from both. Safe to call
/// from every control; only the first call does anything.
void watchKitInput() {
  if (_inputWatched) return;
  _inputWatched = true;
  GestureBinding.instance.pointerRouter.addGlobalRoute((event) {
    if (event is PointerDownEvent) keyboardInput.value = false;
    if (event is! PointerDownEvent && event is! PointerHoverEvent) return;
    touchInput.value =
        event.kind == PointerDeviceKind.touch ||
        event.kind == PointerDeviceKind.stylus;
  });
  HardwareKeyboard.instance.addHandler((event) {
    if (event is KeyDownEvent) keyboardInput.value = true;
    return false;
  });
}

/// The keys that press whatever holds the focus.
const Map<ShortcutActivator, Intent> kitActivateKeys =
    <ShortcutActivator, Intent>{
      SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
      SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
    };

const Map<ShortcutActivator, Intent> _kitEnterKeys =
    <ShortcutActivator, Intent>{
      SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    };

class _SpaceActivateIntent extends Intent {
  const _SpaceActivateIntent();
}

const Map<ShortcutActivator, Intent> _kitDualActivateKeys =
    <ShortcutActivator, Intent>{
      ..._kitEnterKeys,
      SingleActivator(LogicalKeyboardKey.space): _SpaceActivateIntent(),
    };

/// Answers a press: its child shrinks a little on the look's spring, and
/// with [wash] dims or lifts a shade as well. It is a keyboard stop too:
/// Enter or Space taps it, and it draws a ring while keys hold the focus.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    this.onTap,
    this.onSpace,
    this.onLongPress,
    this.scale = 0.96,
    this.tuning,
    this.builder,
    this.wash = false,
    this.shape,
    this.onHighlight,
    this.disabled = false,
    this.darken = false,
    this.focusable = true,
    this.ringInside = false,
    this.showRing = true,
    this.ringContrastRim = false,
    this.onRingChanged,
    this.onSecondaryTap,
    this.liquidStretch = false,
    this.semanticLabel,
    this.semanticSelected,
    super.key,
  });

  /// The two sizes of press a panel uses: a whole tile or a row of one
  /// gives a little, a small round control gives more.
  static const double large = 0.97;
  static const double small = 0.88;

  /// Interactive Liquid Glass press-grow scale & underdamped jelly spring
  /// (macOS 26 Tahoe: response ~0.33 s, damping 0.64).
  static const double glassGrow = 1.024;
  static const KitSpringTuning glassPressTuning = KitSpringTuning(362, 0.64);

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool? semanticSelected;

  /// Optional dedicated handler for Space while keyboard-focused (for example
  /// toggling Wi-Fi/Bluetooth directly while Enter opens its detail page).
  /// Falls back to [onTap] when omitted.
  final VoidCallback? onSpace;
  final VoidCallback? onLongPress;
  final double scale;
  final KitSpringTuning? tuning;

  /// Rebuilds the child with the hover and pressed state when given.
  final Widget Function(BuildContext context, bool hovered, bool pressed)?
  builder;

  /// Lays a shade of the ink over the child while hovered and pressed.
  final bool wash;

  /// The outline the wash and the focus ring follow; a row's corners in the
  /// look in force unless given.
  final BorderRadius? shape;

  /// Reports the hover and pressed state to a parent that draws them.
  final void Function(bool hovered, bool pressed)? onHighlight;

  /// Shows the control as unavailable: dimmed, with no answer to a pointer
  /// or a key. A control that merely has nothing to do passes no callbacks
  /// instead, and keeps its full ink.
  final bool disabled;

  /// Lays a darker shade instead of ink wash over the child, for accent-filled
  /// controls that already have high brightness.
  final bool darken;

  /// Whether this control participates in keyboard focus traversal. Set false
  /// for pointer-only sub-targets nested inside an outer focusable control.
  final bool focusable;

  /// Draws the keyboard focus ring inside the control bounds instead of
  /// outside, preventing clipping inside scroll views or reveal containers.
  final bool ringInside;

  /// Whether this control draws its own [KitFocusRing]. Set false when a child
  /// sub-part (such as a checkbox square) renders the focus ring itself.
  final bool showRing;

  /// Adds a crisp separator hairline inside the focus ring for solid-accent
  /// buttons so the blue ring never merges into an identical blue fill.
  final bool ringContrastRim;

  /// Notifies when the keyboard focus-ring active state changes.
  final ValueChanged<bool>? onRingChanged;

  final VoidCallback? onSecondaryTap;

  /// When true, dragging the pointer while pressed applies subtle area-preserving
  /// directional liquid stretch (`scaleX/scaleY` + restrained pointer pull),
  /// suited for large glass tiles without making small desktop controls wobbly.
  final bool liquidStretch;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  bool _lastRing = false;
  Timer? _release;
  final Stopwatch _down = Stopwatch();
  Offset? _downPos;
  late final KitSpring _sx = KitSpring(1.0, Pressable.glassPressTuning);
  late final KitSpring _sy = KitSpring(1.0, Pressable.glassPressTuning);
  late final KitSpring _tx = KitSpring(0.0, Pressable.glassPressTuning);
  late final KitSpring _ty = KitSpring(0.0, Pressable.glassPressTuning);
  late final KitSprings _stretchSprings = KitSprings(
    this,
    <KitSpring>[_sx, _sy, _tx, _ty],
  );

  bool get _ring => _focused && keyboardInput.value;

  void _notifyRing() {
    final next = _ring;
    if (next == _lastRing) return;
    _lastRing = next;
    widget.onRingChanged?.call(next);
  }

  void _inputChanged() {
    if (_focused) {
      setState(() {});
      _notifyRing();
    }
  }

  void _touchChanged() {
    if (touchInput.value && _hovered && mounted) {
      _set(hovered: false);
    }
  }

  static bool _isTouchPointer(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch ||
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus;

  @override
  void initState() {
    super.initState();
    watchKitInput();
    keyboardInput.addListener(_inputChanged);
    touchInput.addListener(_touchChanged);
  }

  @override
  void dispose() {
    keyboardInput.removeListener(_inputChanged);
    touchInput.removeListener(_touchChanged);
    _release?.cancel();
    _stretchSprings.dispose();
    super.dispose();
  }

  void _kickStretch() =>
      _stretchSprings.kick(reduceMotion: KitMotion.reduced(context));

  void _resetStretch() {
    _downPos = null;
    if (!widget.liquidStretch) return;
    const rel = KitSpringTuning(240, 0.78);
    _sx
      ..tune(rel)
      ..target = 1.0;
    _sy
      ..tune(rel)
      ..target = 1.0;
    _tx
      ..tune(rel)
      ..target = 0.0;
    _ty
      ..tune(rel)
      ..target = 0.0;
    _kickStretch();
  }

  void _trackStretch(Offset localPos) {
    if (!widget.liquidStretch || _downPos == null) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final w = math.max(1.0, box.size.width);
    final h = math.max(1.0, box.size.height);
    final base = widget.scale == 1 ? Pressable.glassGrow : widget.scale;
    final aspect = w / h;
    final dx = (localPos.dx - _downPos!.dx) / aspect;
    final dy = localPos.dy - _downPos!.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    const pressTune = KitSpringTuning(418, 0.72);
    if (len < 0.5) {
      _sx
        ..tune(pressTune)
        ..target = base;
      _sy
        ..tune(pressTune)
        ..target = base;
      _tx
        ..tune(pressTune)
        ..target = 0.0;
      _ty
        ..tune(pressTune)
        ..target = 0.0;
      _kickStretch();
      return;
    }
    final nx = dx / len;
    final ny = dy / len;
    final rubber = 1.0 - 1.0 / (1.0 + len / h / (5.0 * aspect));
    final stretch = 1.0 + (4.5 / h) * rubber * (nx.abs() - ny.abs()).abs();
    final horizontal = nx.abs() > ny.abs();
    _sx
      ..tune(pressTune)
      ..target = base * (horizontal ? stretch : 1.0 / stretch);
    _sy
      ..tune(pressTune)
      ..target = base * (horizontal ? 1.0 / stretch : stretch);
    _tx
      ..tune(pressTune)
      ..target = nx * 5.0 * rubber;
    _ty
      ..tune(pressTune)
      ..target = ny * 5.0 * rubber;
    _kickStretch();
  }

  void _set({bool? hovered, bool? pressed}) {
    final h = hovered ?? _hovered;
    final p = pressed ?? _pressed;
    if (h == _hovered && p == _pressed) return;
    setState(() {
      _hovered = h;
      _pressed = p;
    });
    widget.onHighlight?.call(h, p);
  }

  void _press() {
    _release?.cancel();
    _down
      ..reset()
      ..start();
    _set(pressed: true);
  }

  /// A quick tap is over before the spring has moved, so the pressed state
  /// is held for the length of a press's answer.
  void _lift() {
    final hold = KitMotion.duration(context, KitMotion.tap) - _down.elapsed;
    _release?.cancel();
    if (hold <= Duration.zero) {
      _set(pressed: false);
    } else {
      _release = Timer(hold, () {
        if (mounted) _set(pressed: false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        !widget.disabled &&
        (widget.onTap != null ||
            widget.onLongPress != null ||
            widget.onSecondaryTap != null);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final shade = widget.wash
        ? widget.darken
              ? !enabled
                    ? 0.0
                    : _pressed
                    ? 0.16
                    : _hovered
                    ? 0.06
                    : 0.0
              : KitFeedback.wash(
                  hovered: _hovered,
                  pressed: _pressed,
                  enabled: enabled,
                )
        : 0.0;
    final washColor = widget.darken
        ? const Color(0xFF000000)
        : theme.colors.textPrimary;
    // A flat look has no gloss to answer with, so the washed control draws
    // a line as well; the ring of a keyboard focus wins over it.
    final line = widget.wash
        ? KitFeedback.line(
            hovered: _hovered,
            pressed: _pressed,
            enabled: enabled,
            flat: style.flat,
          )
        : 0.0;
    // Always in the tree, so a ring coming or going never rebuilds the child
    // under a new parent.
    final effectiveShape =
        widget.shape ?? BorderRadius.circular(style.corner(9));
    final dark = theme.brightness == Brightness.dark;
    final focusTint =
        widget.showRing && _ring && widget.ringInside && !style.flat
        ? style.accent(theme).withValues(alpha: dark ? 0.10 : 0.065)
        : null;
    final Color overlayColor = focusTint != null
        ? Color.alphaBlend(washColor.withValues(alpha: shade), focusTint)
        : washColor.withValues(alpha: shade);
    final body = KitFocusRing(
      active: widget.showRing && _ring,
      radius: effectiveShape,
      inside: widget.ringInside,
      contrastRim: widget.ringContrastRim,
      child: AnimatedContainer(
        duration: KitMotion.duration(
          context,
          _pressed ? KitMotion.wash : KitMotion.enter,
        ),
        foregroundDecoration: BoxDecoration(
          color: overlayColor,
          borderRadius: effectiveShape,
          border: line > 0
              ? Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: line),
                  width: 1,
                )
              : null,
        ),
        child:
            widget.builder?.call(context, _hovered, _pressed) ?? widget.child,
      ),
    );
    final shown = widget.disabled
        ? Opacity(opacity: KitFeedback.disabledOpacity, child: body)
        : body;
    final hasSeparateSpace = widget.onSpace != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.semanticSelected,
      label: widget.semanticLabel,
      child: ExcludeFocus(
        excluding: !widget.focusable,
        child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        shortcuts: hasSeparateSpace ? _kitDualActivateKeys : kitActivateKeys,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) widget.onTap?.call();
              return null;
            },
          ),
          if (hasSeparateSpace)
            _SpaceActivateIntent: CallbackAction<_SpaceActivateIntent>(
              onInvoke: (_) {
                if (enabled) (widget.onSpace ?? widget.onTap)?.call();
                return null;
              },
            ),
        },
        onFocusChange: (value) {
          if (value != _focused) setState(() => _focused = value);
          _notifyRing();
          if (value && keyboardInput.value) kitEnsureFocusedVisible(context);
        },
        child: MouseRegion(
          opaque: false,
          onEnter: (event) {
            if (enabled && !_isTouchPointer(event.kind)) {
              _set(hovered: true);
            }
          },
          onHover: (event) {
            if (enabled && !_hovered && !_isTouchPointer(event.kind)) {
              _set(hovered: true);
            }
          },
          onExit: (_) => _set(hovered: false),
          child: Listener(
            onPointerDown: enabled && widget.liquidStretch
                ? (e) {
                    _downPos = e.localPosition;
                    _trackStretch(e.localPosition);
                  }
                : null,
            onPointerMove: enabled && widget.liquidStretch
                ? (e) => _trackStretch(e.localPosition)
                : null,
            onPointerUp: widget.liquidStretch ? (_) => _resetStretch() : null,
            onPointerCancel: widget.liquidStretch
                ? (_) => _resetStretch()
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled ? (_) => _press() : null,
              onTapUp: (_) => _lift(),
              onTapCancel: () {
                _release?.cancel();
                _set(pressed: false);
              },
              onTap: enabled ? widget.onTap : null,
              onLongPress: enabled ? widget.onLongPress : null,
              onSecondaryTap: enabled ? widget.onSecondaryTap : null,
              child: widget.liquidStretch
                  ? AnimatedBuilder(
                      animation: _stretchSprings,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(_tx.value, _ty.value),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            _sx.value,
                            _sy.value,
                            1,
                          ),
                          child: child,
                        ),
                      ),
                      child: shown,
                    )
                  : widget.scale == 1
                  ? shown
                  : Sprung(
                      target: _pressed && enabled ? widget.scale : 1,
                      tuning: widget.tuning ?? style.pressTuning,
                      builder: (context, value, child) =>
                          Transform.scale(scale: value, child: child),
                      child: shown,
                    ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// A keyboard stop for a control that handles its own pointer, such as a
/// slider or a row of segments: the arrow keys step it, Enter or Space
/// presses it, and it draws the same ring a [Pressable] does while keys
/// hold the focus.
class KitKeyStop extends StatefulWidget {
  const KitKeyStop({
    required this.child,
    this.onStep,
    this.onActivate,
    this.shape,
    this.enabled = true,
    this.stepAxis = Axis.horizontal,
    super.key,
  });

  final Widget child;

  /// Left (or down for vertical controls) steps by -1; right (or up) by 1.
  final ValueChanged<int>? onStep;
  final VoidCallback? onActivate;

  /// The outline the ring follows; a row's corners in the look in force
  /// unless given.
  final BorderRadius? shape;
  final bool enabled;

  /// Which arrow axis steps this control; perpendicular arrows are left
  /// unhandled so spatial focus navigation never gets trapped.
  final Axis stepAxis;

  @override
  State<KitKeyStop> createState() => _KitKeyStopState();
}

class _KitKeyStopState extends State<KitKeyStop> {
  bool _focused = false;

  void _inputChanged() {
    if (_focused) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    keyboardInput.addListener(_inputChanged);
  }

  @override
  void dispose() {
    keyboardInput.removeListener(_inputChanged);
    super.dispose();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final step = widget.onStep;
    if (step != null) {
      final isDec = widget.stepAxis == Axis.horizontal
          ? key == LogicalKeyboardKey.arrowLeft
          : key == LogicalKeyboardKey.arrowDown;
      final isInc = widget.stepAxis == Axis.horizontal
          ? key == LogicalKeyboardKey.arrowRight
          : key == LogicalKeyboardKey.arrowUp;
      if (isDec) {
        step(-1);
        return KeyEventResult.handled;
      }
      if (isInc) {
        step(1);
        return KeyEventResult.handled;
      }
    }
    final activate = widget.onActivate;
    if (activate != null &&
        event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      activate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final ring = _focused && keyboardInput.value;
    final effectiveShape =
        widget.shape ?? BorderRadius.circular(KitStyle.of(context).corner(9));
    return Focus(
      canRequestFocus: widget.enabled,
      skipTraversal: !widget.enabled,
      onKeyEvent: _key,
      onFocusChange: (value) {
        if (value != _focused) setState(() => _focused = value);
        if (value && keyboardInput.value) kitEnsureFocusedVisible(context);
      },
      child: KitFocusRing(
        active: ring,
        radius: effectiveShape,
        child: widget.child,
      ),
    );
  }
}
