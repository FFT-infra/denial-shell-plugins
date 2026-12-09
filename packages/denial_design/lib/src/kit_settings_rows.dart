import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_controls.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_ui.dart';
import '../kit_style.dart';

/// Standard settings row with optional leading icon, subtitle note, per-row
/// reset link, trailing control, and optional whole-row tap/hover feedback.
///
/// Never uses `FittedBox(BoxFit.scaleDown)` ant-text shrinking; switches to a
/// crisp two-line vertical stack when [stacked] is true or width is narrow.
class KitSettingsRow extends StatelessWidget {
  const KitSettingsRow({
    required this.label,
    required this.trailing,
    this.leading,
    this.note,
    this.onReset,
    this.resetLabel,
    this.onTap,
    this.enabled = true,
    this.stacked = false,
    super.key,
  });

  final String label;
  final Widget trailing;
  final Widget? leading;
  final String? note;
  final VoidCallback? onReset;
  final String? resetLabel;
  final VoidCallback? onTap;
  final bool enabled;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);

    Widget resetLink() => Pressable(
      onTap: onReset,
      scale: 0.96,
      child: Text(
        resetLabel ?? kitTr(context, 'Reset'),
        style: KitSettingsType.caption(
          context,
          color: p.accent,
        ).copyWith(fontWeight: FontWeight.w500),
      ),
    );

    Widget labelBlock() => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: KitSettingsType.rowLabel(context, color: p.textPrimary),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              note!,
              style: KitSettingsType.caption(context, color: p.textSecondary),
            ),
          ),
      ],
    );

    Widget content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: p.rowVerticalPadding * 2 + 24),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: p.cardPadding + 2,
          vertical: p.rowVerticalPadding,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useStack = stacked || constraints.maxWidth < 400;
            if (useStack) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (leading != null) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: leading!,
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(child: labelBlock()),
                      if (onReset != null) ...<Widget>[
                        const SizedBox(width: 10),
                        resetLink(),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: trailing,
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: 10),
                ],
                Expanded(child: labelBlock()),
                const SizedBox(width: 12),
                if (onReset != null) ...<Widget>[
                  resetLink(),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.62,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: trailing,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    if (onTap != null && enabled) {
      content = _RowHoverTap(onTap: onTap!, child: content);
    }

    return IgnorePointer(
      ignoring: !enabled,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: enabled ? 1 : 0.42,
        child: content,
      ),
    );
  }
}

class _RowHoverTap extends StatefulWidget {
  const _RowHoverTap({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_RowHoverTap> createState() => _RowHoverTapState();
}

class _RowHoverTapState extends State<_RowHoverTap> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ink = context.shellTheme.colors.textPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          color: ink.withValues(
            alpha: _pressed ? 0.08 : (_hovered ? 0.045 : 0.0),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Whole-row clickable toggle using canonical [KitSwitch].
class KitSettingsToggle extends StatelessWidget {
  const KitSettingsToggle({
    required this.label,
    required this.value,
    required this.onChanged,
    this.leading,
    this.note,
    this.onReset,
    this.enabled = true,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? leading;
  final String? note;
  final VoidCallback? onReset;
  final bool enabled;

  @override
  Widget build(BuildContext context) => KitSettingsRow(
    label: label,
    leading: leading,
    note: note,
    onReset: onReset,
    enabled: enabled,
    onTap: enabled ? () => onChanged(!value) : null,
    trailing: Transform.scale(
      scale: 0.88,
      alignment: Alignment.centerRight,
      child: KitSwitch(
        value: value,
        semanticLabel: label,
        onChanged: enabled ? onChanged : null,
      ),
    ),
  );
}

/// Segmented choice row inside a [KitSettingsSection] card.
///
/// Automatically stacks vertically when [expanded] is true, when 3+ options
/// are present, or on narrow widths so option labels stay crisp and legible.
class KitSettingsSegmentedRow<T> extends StatelessWidget {
  const KitSettingsSegmentedRow({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.note,
    this.onReset,
    this.expanded = false,
    this.enabled = true,
    super.key,
  });

  final String label;
  final T value;
  final List<KitSegmentOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? note;
  final VoidCallback? onReset;
  final bool expanded;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final shouldStack =
            expanded || options.length >= 4 || constraints.maxWidth < 500;
        if (!shouldStack) {
          return KitSettingsRow(
            label: label,
            note: note,
            onReset: onReset,
            enabled: enabled,
            trailing: KitSegmentedControl<T>(
              value: value,
              options: options,
              onChanged: onChanged,
              enabled: enabled,
            ),
          );
        }
        return IgnorePointer(
          ignoring: !enabled,
          child: AnimatedOpacity(
            duration: KitMotion.duration(context, KitMotion.fill),
            opacity: enabled ? 1 : 0.42,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          label,
                          style: KitSettingsType.rowLabel(context),
                        ),
                      ),
                      if (onReset != null)
                        Pressable(
                          onTap: onReset,
                          scale: 0.96,
                          child: Text(
                            kitTr(context, 'Reset'),
                            style: KitSettingsType.caption(
                              context,
                              color: style.accent(theme),
                            ).copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                    ],
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(note!, style: KitSettingsType.caption(context)),
                    ),
                  const SizedBox(height: 8),
                  KitSegmentedControl<T>(
                    value: value,
                    options: options,
                    onChanged: onChanged,
                    expanded: true,
                    enabled: enabled,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Unified slider row with non-truncating tabular readout, optional reset chip,
/// live drag preview ([onPreviewChanged]), and single disk persist on release
/// ([commitOnRelease]).
class KitSettingsSlider extends StatefulWidget {
  const KitSettingsSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onPreviewChanged,
    this.step = 1,
    this.text,
    this.note,
    this.minLabel,
    this.maxLabel,
    this.enabled = true,
    this.commitOnRelease = true,
    this.onReset,
    this.resetLabel,
    super.key,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double step;

  /// Fired once when the user releases the slider (when [commitOnRelease] is
  /// true) or continuously when [commitOnRelease] is false.
  final ValueChanged<double> onChanged;

  /// Optional live in-memory preview callback invoked during drag without
  /// persisting to disk; pair with [onChanged] for persistence on release.
  final ValueChanged<double>? onPreviewChanged;

  final String Function(double value)? text;
  final String? note;
  final String? minLabel;
  final String? maxLabel;
  final bool enabled;
  final bool commitOnRelease;
  final VoidCallback? onReset;
  final String? resetLabel;

  static String number(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

  @override
  State<KitSettingsSlider> createState() => _KitSettingsSliderState();
}

class _KitSettingsSliderState extends State<KitSettingsSlider> {
  double? _preview;

  @override
  void didUpdateWidget(covariant KitSettingsSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.commitOnRelease ||
        (widget.onPreviewChanged == null && oldWidget.value != widget.value)) {
      _preview = null;
    }
  }

  double _snap(double fraction) {
    final raw = widget.min + fraction * (widget.max - widget.min);
    final stepped = widget.step > 0
        ? (raw / widget.step).round() * widget.step
        : raw;
    return stepped.clamp(widget.min, widget.max).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final shown = (_preview ?? widget.value)
        .clamp(widget.min, widget.max)
        .toDouble();
    final span = widget.max - widget.min;
    final norm = span <= 0
        ? 0.0
        : ((shown - widget.min) / span).clamp(0.0, 1.0).toDouble();
    final readout = widget.text?.call(shown) ?? KitSettingsSlider.number(shown);

    return IgnorePointer(
      ignoring: !widget.enabled,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: widget.enabled ? 1 : 0.42,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.rowLabel(context),
                    ),
                  ),
                  if (widget.onReset != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, right: 10),
                      child: Pressable(
                        onTap: widget.onReset,
                        scale: 0.96,
                        child: Text(
                          widget.resetLabel ?? kitTr(context, 'Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: style.accent(theme),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  Text(
                    readout,
                    maxLines: 1,
                    softWrap: false,
                    style: KitSettingsType.value(
                      context,
                      color: _preview != null
                          ? style.accent(theme)
                          : theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
              if (widget.note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    widget.note!,
                    style: KitSettingsType.caption(context),
                  ),
                ),
              const SizedBox(height: 4),
              KitSlider(
                inList: true,
                enabled: widget.enabled,
                value: norm,
                onChanged: (v) {
                  final next = _snap(v);
                  if (widget.onPreviewChanged != null) {
                    if (next != _preview) {
                      setState(() => _preview = next);
                      widget.onPreviewChanged!(next);
                    }
                  } else if (widget.commitOnRelease) {
                    if (next != _preview) setState(() => _preview = next);
                  } else if ((next - widget.value).abs() > 1e-6) {
                    widget.onChanged(next);
                  }
                },
                onChangeEnd: (widget.commitOnRelease ||
                        widget.onPreviewChanged != null)
                    ? (v) {
                        final next = _snap(v);
                        final hadPreview = _preview != null;
                        setState(() => _preview = null);
                        if (hadPreview || (next - widget.value).abs() > 1e-6) {
                          widget.onChanged(next);
                        }
                      }
                    : null,
              ),
              if (widget.minLabel != null || widget.maxLabel != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: <Widget>[
                      if (widget.minLabel != null)
                        Text(
                          widget.minLabel!,
                          style: KitSettingsType.note(context),
                        ),
                      const Spacer(),
                      if (widget.maxLabel != null)
                        Text(
                          widget.maxLabel!,
                          style: KitSettingsType.note(context),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Safe side-by-side pair of cells inside a [KitSettingsSection] card.
///
/// Automatically stacks vertically below 480px width and never uses unbounded
/// vertical `Expanded`, avoiding Flutter flex-assertion bugs.
class KitSettingsPair extends StatelessWidget {
  const KitSettingsPair({
    required this.first,
    required this.second,
    super.key,
  });

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    final ink = context.shellTheme.colors.textPrimary;
    final dark = context.shellTheme.brightness == Brightness.dark;
    final dividerColor = ink.withValues(alpha: dark ? 0.07 : 0.08);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              first,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 1,
                  child: ColoredBox(color: dividerColor),
                ),
              ),
              second,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: first),
              SizedBox(
                width: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: ColoredBox(color: dividerColor),
                ),
              ),
              Expanded(child: second),
            ],
          ),
        );
      },
    );
  }
}

/// Compact stacked field cell for use inside [KitSettingsPair] (label + right
/// status/reset + control underneath) without ant-text scaling.
class KitSettingsFieldCell extends StatelessWidget {
  const KitSettingsFieldCell({
    required this.label,
    required this.child,
    this.meta,
    this.enabled = true,
    super.key,
  });

  final String label;
  final Widget child;
  final String? meta;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !enabled,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: enabled ? 1 : 0.42,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.rowLabel(context),
                    ),
                  ),
                  if (meta != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Text(
                      meta!,
                      maxLines: 1,
                      softWrap: false,
                      style: KitSettingsType.note(context),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
