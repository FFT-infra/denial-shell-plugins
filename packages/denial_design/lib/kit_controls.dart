import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'kit_control_math.dart';
import 'kit_control_motion_helpers.dart';
import 'kit_form_controls.dart';
import 'kit_haptics.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_slider_painter.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

export 'kit_form_controls.dart' show KitCheckbox, KitTextField;
export 'kit_segmented_control.dart' show KitSegmentOption, KitSegmentedControl;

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
    this.compact = false,
    this.semanticLabel,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool busy;

  /// Integer-pixel compact geometry for dense settings rows, avoiding
  /// fractional `Transform.scale` anti-aliasing blur and jagged strokes.
  final bool compact;
  final String? semanticLabel;

  @override
  State<KitSwitch> createState() => _KitSwitchState();
}

class _KitSwitchState extends State<KitSwitch>
    with SingleTickerProviderStateMixin {
  static const double _capsuleWidth = 46;
  static const double _capsulePad = 2;
  static const double _swell = 4;
  static const Duration _patience = Duration(milliseconds: 1200);
  static const KitSpringTuning _travelGlassTuning = KitSpringTuning(420, 0.85);

  late final KitSpring _at = KitSpring(
    widget.value ? 1 : -1,
    kitStyle.value.toggle,
  );
  late final KitSpring _held = KitSpring(0, kitStyle.value.pressTuning);
  late final KitSpring _travelGlass = KitSpring(0, _travelGlassTuning);
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[_at, _held, _travelGlass],
  );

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
    _springs.before = (_) {
      _travelGlass.target = kitSwitchTravelGlassActive(
        position: _at.value,
        target: _at.target,
        dragging: _drag != null,
      )
          ? 1.0
          : 0.0;
    };
  }

  void _kick() => _springs.kick(reduceMotion: KitMotion.reduced(context));

  void _head() {
    _at.target = _drag ?? (_target ? 1 : -1);
    _travelGlass.target = kitSwitchTravelGlassActive(
      position: _at.value,
      target: _at.target,
      dragging: _drag != null,
    )
        ? 1.0
        : 0.0;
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
      KitHaptics.click();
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

    final compact = widget.compact;
    final double trackW = switch (variant) {
      KitSwitchVariant.omarchy => compact ? 32.0 : 36.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => compact ? 36.0 : 40.0,
      KitSwitchVariant.material3 => compact ? 40.0 : 44.0,
      KitSwitchVariant.capsule => compact ? 40.0 : _capsuleWidth,
    };
    final double trackH = switch (variant) {
      KitSwitchVariant.omarchy => compact ? 16.0 : 18.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => compact ? 18.0 : 20.0,
      KitSwitchVariant.material3 => compact ? 22.0 : 24.0,
      KitSwitchVariant.capsule => compact ? 22.0 : 26.0,
    };
    final double pad = switch (variant) {
      KitSwitchVariant.omarchy => 2.0,
      KitSwitchVariant.fluent || KitSwitchVariant.cosmic => compact ? 2.0 : 3.0,
      KitSwitchVariant.material3 => on ? 3.0 : 5.0,
      KitSwitchVariant.capsule => _capsulePad,
    };
    final double knobW = switch (variant) {
      KitSwitchVariant.omarchy => compact ? 10.0 : 12.0,
      KitSwitchVariant.fluent ||
      KitSwitchVariant.cosmic => 12.0,
      KitSwitchVariant.material3 => on ? (compact ? 16.0 : 18.0) : 12.0,
      KitSwitchVariant.capsule =>
        compact ? (inked ? 18.0 : 22.0) : (inked ? 22.0 : 28.0),
    };
    final double knobH = switch (variant) {
      KitSwitchVariant.omarchy => compact ? 10.0 : 12.0,
      KitSwitchVariant.fluent ||
      KitSwitchVariant.cosmic => 12.0,
      KitSwitchVariant.material3 => on ? (compact ? 16.0 : 18.0) : 12.0,
      KitSwitchVariant.capsule => compact ? 18.0 : 22.0,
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
    final Border? trackBorder = switch (variant) {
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

    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      label: widget.semanticLabel,
      child: Opacity(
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
                child: AnimatedBuilder(
                  animation: _springs,
                  builder: (context, _) {
                    final settled =
                        !_springs.moving &&
                        drag == null &&
                        _held.value < 0.001 &&
                        _travelGlass.value < 0.001 &&
                        (_at.value - (_target ? 1.0 : -1.0)).abs() < 0.002;
                    if (settled) {
                      return KitSwitchSettledVisual(
                        on: on,
                        trackWidth: trackW,
                        trackHeight: trackH,
                        pad: pad,
                        knobWidth: knobW,
                        knobHeight: knobH,
                        trackRadius: trackRadius,
                        knobRadius: variant == KitSwitchVariant.omarchy
                            ? 0.0
                            : style.pill(knobH),
                        trackColor: on ? activeTrack : idleTrack,
                        borderColor: trackBorder?.top.color,
                        borderWidth: trackBorder?.top.width ?? 0.0,
                        knobColor: knobColor,
                        shadowAlpha: castShadow
                            ? (0.20 * style.shadow).clamp(0.0, 1.0)
                            : 0.0,
                      );
                    }
                    return _buildMovingSwitch(
                      style: style,
                      variant: variant,
                      inked: inked,
                      drag: drag,
                      trackH: trackH,
                      pad: pad,
                      knobW: knobW,
                      knobH: knobH,
                      trackRadius: trackRadius,
                      activeTrack: activeTrack,
                      idleTrack: idleTrack,
                      trackBorder: trackBorder,
                      knobColor: knobColor,
                      castShadow: castShadow,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildMovingSwitch({
    required KitStyle style,
    required KitSwitchVariant variant,
    required bool inked,
    required double? drag,
    required double trackH,
    required double pad,
    required double knobW,
    required double knobH,
    required double trackRadius,
    required Color activeTrack,
    required Color idleTrack,
    required Border? trackBorder,
    required Color knobColor,
    required bool castShadow,
  }) {
    final double travelGlass = variant == KitSwitchVariant.capsule && !inked
        ? _travelGlass.value.clamp(0.0, 1.0)
        : 0.0;
    final double holdSwell = math.max(
      0,
      math.max(_held.value, travelGlass * 0.92),
    );
    final double glass = variant == KitSwitchVariant.capsule && !inked
        ? kitSwitchBlendedGlass(held: _held.value, travelGlass: travelGlass)
        : 0.0;
    final double currentW =
        knobW +
        (variant == KitSwitchVariant.omarchy ? 0 : _swell * 0.95) * holdSwell;
    final double currentH =
        knobH + (variant == KitSwitchVariant.capsule ? 2.6 : 0) * holdSwell;
    final currentRadius = variant == KitSwitchVariant.omarchy
        ? 0.0
        : style.pill(currentH);
    final Widget knob = KitSwitchGlassKnob(
      width: currentW,
      height: currentH,
      radius: currentRadius,
      knobColor: knobColor,
      glass: glass,
      atValue: _at.value,
      activeTrack: activeTrack,
      idleTrack: idleTrack,
      trackHeight: trackH,
      castShadow: castShadow,
      shadows: castShadow
          ? style.cast(<BoxShadow>[
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.20 + 0.10 * glass),
                blurRadius: 4 + 3.5 * glass,
                offset: Offset(0, 1 + 0.9 * glass),
              ),
            ])
          : null,
    );
    return LiquidFill(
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
        child: Align(
          alignment: Alignment(_at.value, 0),
          child: SizedBox(
            width: knobW,
            height: knobH,
            child: OverflowBox(
              maxWidth: knobW + 14,
              maxHeight: knobH + 14,
              child: knob,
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
    this.loading = false,
    this.done = false,
    this.height = 28,
    this.minWidth = 76,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool destructive;
  final bool loading;
  final bool done;
  final double height;
  final double minWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final enabled = onTap != null && !loading;
    final ink = theme.colors.textPrimary;
    final shape = BorderRadius.circular(style.pill(height));
    final accent = destructive ? const Color(0xffff3b30) : style.accent(theme);
    final fg = !enabled && !loading
        ? ink.withValues(alpha: dark ? 0.34 : 0.36)
        : primary
        ? style.onAccent(theme)
        : ink;

    return Pressable(
      onTap: enabled ? onTap : null,
      disabled: !enabled,
      semanticLabel: label,
      wash: primary && enabled,
      shape: shape,
      ringContrastRim: primary && enabled && !destructive,
      builder: (context, hovered, pressed) {
        final fill = !enabled && !loading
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (loading || done) ...<Widget>[
                KitPushButtonStatusIcon(
                  loading: loading,
                  done: done,
                  color: fg,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: kitControlTextStyle(
                  style,
                  color: fg,
                  weight: primary && (enabled || loading)
                      ? FontWeight.w600
                      : FontWeight.w500,
                  height: 1.15,
                ),
              ),
            ],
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
  static const KitSpringTuning _velStretchTuning = KitSpringTuning(380, 0.88);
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
  late final KitSpring _velStretch = KitSpring(0, _velStretchTuning);
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[
      _shown,
      _held,
      _knobReveal,
      _ringProgress,
      _stepPulse,
      _overdrag,
      _velStretch,
    ],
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
  double? _lastGrabDx;
  int _lastGrabUs = 0;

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
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final next = sliderValueAt(dx, _width, _knob);
    if (_pending == null) {
      _finishSteps();
      _echoEnd?.cancel();
      _echo = null;
      widget.onChangeStart?.call();
      _held.target = 1;
      _velStretch.target = 0;
      _kick();
    } else if (_lastGrabDx != null && _lastGrabUs > 0) {
      final dtSec = (nowUs - _lastGrabUs) / 1000000.0;
      if (dtSec > 0.001 && dtSec < 0.25) {
        final speed = ((dx - _lastGrabDx!) / dtSec).abs();
        _velStretch.target = kitSliderVelocityStretchTarget(speed);
        _kick();
      }
    }
    _lastGrabDx = dx;
    _lastGrabUs = nowUs;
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
    _lastGrabDx = null;
    _lastGrabUs = 0;
    _expectEcho(value);
    _held.target = 0;
    _overdrag.target = 0;
    _velStretch.target = 0;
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
      painter: KitSliderPainter(
        repaint: Listenable.merge(<Listenable>[_springs, _poke]),
        shown: _shown,
        held: _held,
        knobReveal: _knobReveal,
        ringProgress: _ringProgress,
        stepPulse: _stepPulse,
        overdrag: _overdrag,
        velStretch: _velStretch,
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
            // The surface has a fixed height, so give the intrinsic-height
            // pass a concrete size. A bare LayoutBuilder reports 0 intrinsic
            // height, which collapsed sliders inside KitSettingsPair rows and
            // let them paint over the row beneath.
            child: SizedBox(
              height: widget.height + 14,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _width = constraints.maxWidth;
                  return _surface(context);
                },
              ),
            ),
          ),
        ),
        ?widget.trailingWidget,
      ],
    );
    return Semantics(
      slider: true,
      enabled: widget.enabled,
      value: '${(widget.value.clamp(0.0, 1.0) * 100).round()}%',
      child: IgnorePointer(
        ignoring: !widget.enabled,
        child: AnimatedOpacity(
          opacity: widget.enabled ? 1 : 0.4,
          duration: KitMotion.duration(context, KitMotion.tap),
          child: row,
        ),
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

