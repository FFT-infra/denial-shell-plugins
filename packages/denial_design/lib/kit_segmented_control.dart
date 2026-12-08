import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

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
      semanticLabel: label,
      semanticSelected: selected,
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
      semanticLabel: label,
      semanticSelected: selected,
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
