import 'package:denial_design/kit_icons.dart' show BarGlyph;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';

import 'cosmic_theme.dart';

/// Rounded libcosmic container: 16px outer panel, 12px elevated card, or the
/// 1px crisp bordered row. A single primitive keeps every COSMIC surface on
/// the same border, radius, and fill rhythm.
class CosmicSurfaceCard extends StatelessWidget {
  const CosmicSurfaceCard({
    required this.child,
    required this.colors,
    this.radius = CosmicMetrics.panelRadius,
    this.padding = const EdgeInsets.all(CosmicMetrics.spaceM),
    this.fill,
    this.border,
    this.elevated = false,
    super.key,
  });

  final Widget child;
  final CosmicColors colors;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final Color? border;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill ?? (elevated ? colors.card : colors.surface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: border ?? (elevated ? colors.outline : colors.hairline),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Flat applet button drawn in the system panel: a compact pill that fills on
/// hover and takes the teal accent while active. Wheel scrolling is forwarded
/// so the audio applet can adjust volume without opening a panel.
class CosmicAppletButton extends StatefulWidget {
  const CosmicAppletButton({
    required this.colors,
    this.child,
    this.icon,
    this.label,
    this.active = false,
    this.onTap,
    this.onSecondaryTap,
    this.onWheel,
    this.semanticLabel,
    this.minWidth = CosmicMetrics.appletButtonMinWidth,
    this.height = CosmicMetrics.appletButtonHeight,
    this.horizontalPadding = CosmicMetrics.spaceS,
    super.key,
  });

  final CosmicColors colors;
  final Widget? child;
  final IconData? icon;
  final String? label;
  final bool active;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<double>? onWheel;
  final String? semanticLabel;
  final double minWidth;
  final double height;
  final double horizontalPadding;

  @override
  State<CosmicAppletButton> createState() => _CosmicAppletButtonState();
}

class _CosmicAppletButtonState extends State<CosmicAppletButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = widget.active
        ? c.selected
        : (_pressed
              ? c.pressed
              : (_hovered ? c.hover : const Color(0x00000000)));
    final ink = widget.active ? c.accent : c.text;
    final content = widget.child ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (widget.icon != null)
              BarGlyph(widget.icon!, size: CosmicMetrics.iconSize, color: ink),
            if (widget.icon != null && widget.label != null)
              const SizedBox(width: 6),
            if (widget.label != null)
              Text(
                widget.label!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontSize,
                  fontWeight: FontWeight.w600,
                  color: ink,
                  decoration: TextDecoration.none,
                ),
              ),
          ],
        );

    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.semanticLabel ?? widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerSignal: (signal) {
            final onWheel = widget.onWheel;
            if (onWheel == null || signal is! PointerScrollEvent) return;
            if (signal.scrollDelta.dy == 0) return;
            onWheel(signal.scrollDelta.dy < 0 ? 1 : -1);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onSecondaryTap: widget.onSecondaryTap,
            onTapDown: widget.onTap == null
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: widget.onTap == null
                ? null
                : (_) => setState(() => _pressed = false),
            onTapCancel: widget.onTap == null
                ? null
                : () => setState(() => _pressed = false),
            child: AnimatedContainer(
              duration: CosmicMetrics.fast,
              curve: CosmicMetrics.easeOut,
              height: widget.height,
              constraints: BoxConstraints(minWidth: widget.minWidth),
              padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(CosmicMetrics.pillRadius),
              ),
              child: Center(widthFactor: 1, heightFactor: 1, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

/// libcosmic toggle switch: teal track with a sliding white knob.
class CosmicToggleSwitch extends StatelessWidget {
  const CosmicToggleSwitch({
    required this.value,
    required this.colors,
    this.onChanged,
    this.enabled = true,
    super.key,
  });

  final bool value;
  final CosmicColors colors;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final track = !enabled
        ? c.hairline
        : (value ? c.accent : c.outline.withValues(alpha: 0.55));
    final knob = !enabled
        ? c.textFaint
        : (value ? c.onAccent : c.textMuted);
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled && onChanged != null ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          width: CosmicMetrics.switchWidth,
          height: CosmicMetrics.switchHeight,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: track,
            borderRadius: BorderRadius.circular(CosmicMetrics.switchHeight / 2),
          ),
          child: AnimatedAlign(
            duration: CosmicMetrics.fast,
            curve: CosmicMetrics.easeOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: CosmicMetrics.switchKnob,
              height: CosmicMetrics.switchKnob,
              decoration: BoxDecoration(
                color: knob,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// libcosmic slider: 4px track, teal filled portion, 14px knob, wheel support,
/// and drag-to-set with a commit callback on release.
class CosmicSlider extends StatefulWidget {
  const CosmicSlider({
    required this.value,
    required this.colors,
    this.onChanged,
    this.onCommit,
    this.leading,
    this.trailing,
    this.enabled = true,
    super.key,
  });

  final double value;
  final CosmicColors colors;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onCommit;
  final Widget? leading;
  final Widget? trailing;
  final bool enabled;

  @override
  State<CosmicSlider> createState() => _CosmicSliderState();
}

class _CosmicSliderState extends State<CosmicSlider> {
  double _dragValue = 0;

  double get _effective => widget.enabled ? widget.value.clamp(0.0, 1.0) : 0.0;

  void _applyFromDx(double dx, double width) {
    if (!widget.enabled || widget.onChanged == null || width <= 0) return;
    final next = (dx / width).clamp(0.0, 1.0);
    _dragValue = next;
    widget.onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final value = _effective;
    return Row(
      children: <Widget>[
        if (widget.leading != null) ...<Widget>[
          widget.leading!,
          const SizedBox(width: CosmicMetrics.spaceS),
        ],
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Listener(
                onPointerSignal: (signal) {
                  if (!widget.enabled || signal is! PointerScrollEvent) return;
                  if (signal.scrollDelta.dy == 0) return;
                  final delta = signal.scrollDelta.dy < 0 ? 0.04 : -0.04;
                  final next = (widget.value + delta).clamp(0.0, 1.0);
                  widget.onChanged?.call(next);
                  widget.onCommit?.call(next);
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _applyFromDx(details.localPosition.dx, width),
                  onHorizontalDragStart: (details) =>
                      _applyFromDx(details.localPosition.dx, width),
                  onHorizontalDragUpdate: (details) =>
                      _applyFromDx(details.localPosition.dx, width),
                  onHorizontalDragEnd: (_) =>
                      widget.onCommit?.call(_dragValue),
                  onTapUp: (_) => widget.onCommit?.call(_dragValue),
                  child: SizedBox(
                    height: 24,
                    child: Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.centerLeft,
                        children: <Widget>[
                          Container(
                            height: CosmicMetrics.sliderTrackHeight,
                            decoration: BoxDecoration(
                              color: c.outline.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: value,
                            child: Container(
                              height: CosmicMetrics.sliderTrackHeight,
                              decoration: BoxDecoration(
                                color: widget.enabled ? c.accent : c.textFaint,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Positioned(
                            left: (value * width) - (CosmicMetrics.sliderKnob / 2),
                            child: Container(
                              width: CosmicMetrics.sliderKnob,
                              height: CosmicMetrics.sliderKnob,
                              decoration: BoxDecoration(
                                color: widget.enabled ? c.accent : c.textFaint,
                                shape: BoxShape.circle,
                                border: Border.all(color: c.panel, width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.trailing != null) ...<Widget>[
          const SizedBox(width: CosmicMetrics.spaceS),
          widget.trailing!,
        ],
      ],
    );
  }
}

/// A full-width 8px rounded list row: leading glyph, title, optional subtitle,
/// and a trailing widget. Fills with the teal accent while active.
class CosmicListRow extends StatefulWidget {
  const CosmicListRow({
    required this.colors,
    required this.title,
    this.subtitle = '',
    this.leading,
    this.trailing,
    this.active = false,
    this.enabled = true,
    this.onTap,
    super.key,
  });

  final CosmicColors colors;
  final String title;
  final String subtitle;
  final Widget? leading;
  final Widget? trailing;
  final bool active;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  State<CosmicListRow> createState() => _CosmicListRowState();
}

class _CosmicListRowState extends State<CosmicListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = widget.active
        ? c.selected
        : (_hovered && widget.enabled ? c.hover : const Color(0x00000000));
    final ink = widget.active ? c.accent : (widget.enabled ? c.text : c.textFaint);
    return MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          padding: const EdgeInsets.symmetric(
            horizontal: CosmicMetrics.spaceM,
            vertical: CosmicMetrics.spaceS,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
          ),
          child: Row(
            children: <Widget>[
              if (widget.leading != null) ...<Widget>[
                widget.leading!,
                const SizedBox(width: CosmicMetrics.spaceM),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontSize,
                        fontWeight: FontWeight.w600,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (widget.subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: CosmicMetrics.fontCaption,
                            color: widget.active ? c.accent : c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.trailing != null) ...<Widget>[
                const SizedBox(width: CosmicMetrics.spaceS),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Segmented category tabs along the top of the applet panel. Rounded 8px
/// pills; the active one fills with the teal accent.
class CosmicSegmentedTabs<T> extends StatelessWidget {
  const CosmicSegmentedTabs({
    required this.tabs,
    required this.selected,
    required this.colors,
    required this.onSelect,
    super.key,
  });

  final List<({T value, String label})> tabs;
  final T selected;
  final CosmicColors colors;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius + 2),
      ),
      child: Row(
        children: <Widget>[
          for (final tab in tabs)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(tab.value),
                child: AnimatedContainer(
                  duration: CosmicMetrics.fast,
                  curve: CosmicMetrics.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: tab.value == selected ? c.accent : null,
                    borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
                  ),
                  child: Center(
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontCaption + 0.5,
                        fontWeight: FontWeight.w600,
                        color: tab.value == selected ? c.onAccent : c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small section label inside a panel (`Output`, `Networks`, `Session`).
class CosmicSectionLabel extends StatelessWidget {
  const CosmicSectionLabel({
    required this.text,
    required this.colors,
    this.trailing,
    super.key,
  });

  final String text;
  final CosmicColors colors;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CosmicMetrics.spaceXS,
        CosmicMetrics.spaceS,
        CosmicMetrics.spaceXS,
        CosmicMetrics.spaceXS,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: colors.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Thin 1px divider matching libcosmic's crisp hairline separators.
class CosmicDivider extends StatelessWidget {
  const CosmicDivider({required this.colors, this.vertical = false, super.key});

  final CosmicColors colors;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: vertical ? 1 : null,
      height: vertical ? null : 1,
      color: colors.hairline,
    );
  }
}

/// Small teal action chip (`Turn Off`, `Rescan`) used by applet detail rows.
class CosmicActionChip extends StatelessWidget {
  const CosmicActionChip({
    required this.label,
    required this.colors,
    this.active = false,
    this.onTap,
    super.key,
  });

  final String label;
  final CosmicColors colors;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: CosmicMetrics.spaceM,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: active ? c.accent : c.surface,
          borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
          border: Border.all(color: active ? c.accent : c.outline),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: CosmicMetrics.fontCaption + 0.5,
            fontWeight: FontWeight.w600,
            color: active ? c.onAccent : c.text,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// A slim 4px progress bar (battery, signal, volume) drawn in the teal accent.
class CosmicMiniBar extends StatelessWidget {
  const CosmicMiniBar({
    required this.value,
    required this.colors,
    this.width = 64,
    this.height = 4,
    this.color,
    super.key,
  });

  final double value;
  final CosmicColors colors;
  final double width;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.outline.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
          FractionallySizedBox(
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color ?? colors.accent,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Convenience: a leading glyph sized for a [CosmicListRow].
Widget cosmicRowGlyph(IconData icon, CosmicColors colors, {bool active = false}) {
  return BarGlyph(
    icon,
    size: CosmicMetrics.iconSize,
    color: active ? colors.accent : colors.text,
  );
}
