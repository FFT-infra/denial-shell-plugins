import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show
        Icons,
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        RawScrollbar,
        TextField;
import 'package:flutter/widgets.dart';

import 'kit_controls.dart';
import 'kit_l10n.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_style.dart';

/// Shared typography and spacing grammar for every page inside Shell Settings
/// (Shell, Menu Bar, and Dock).
abstract final class KitSettingsType {
  static const List<String> _cjkFallback = <String>[
    'Source Han Sans CN',
    'Noto Sans CJK SC',
  ];

  static TextStyle _base(
    BuildContext context, {
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.25,
    double letterSpacing = 0,
    bool tabular = false,
  }) {
    final style = KitStyle.of(context);
    return TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontFamilyFallback: _cjkFallback,
      fontSize: size * style.fontScale,
      fontWeight: style.weight(weight),
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      decoration: TextDecoration.none,
      fontFeatures: tabular
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
    );
  }

  static TextStyle pageTitle(BuildContext context) => _base(
    context,
    size: 17,
    weight: FontWeight.w700,
    color: context.shellTheme.colors.textPrimary,
    height: 1.2,
  );

  static TextStyle pageSubtitle(BuildContext context) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w400,
    color: context.shellTheme.colors.textSecondary,
    height: 1.35,
  );

  static TextStyle sectionTitle(BuildContext context) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w600,
    color: context.shellTheme.colors.textSecondary,
    letterSpacing: 0.15,
  );

  static TextStyle rowLabel(BuildContext context, {Color? color}) => _base(
    context,
    size: 13.5,
    weight: FontWeight.w500,
    color: color ?? context.shellTheme.colors.textPrimary,
  );

  static TextStyle caption(BuildContext context, {Color? color}) => _base(
    context,
    size: 12,
    weight: FontWeight.w400,
    color: color ?? context.shellTheme.colors.textSecondary,
    height: 1.38,
  );

  static TextStyle note(BuildContext context, {Color? color}) => _base(
    context,
    size: 11.5,
    weight: FontWeight.w400,
    color: color ?? context.shellTheme.colors.textTertiary,
    height: 1.4,
  );

  static TextStyle value(BuildContext context, {Color? color}) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w500,
    color: color ?? context.shellTheme.colors.textSecondary,
    tabular: true,
  );

  static TextStyle button(
    BuildContext context, {
    required Color color,
    FontWeight weight = FontWeight.w500,
  }) => _base(
    context,
    size: 12.5,
    weight: weight,
    color: color,
    height: 1.15,
  );
}

/// Consistent scrollable container for every settings page: uniform padding,
/// crisp wheel response, and unobtrusive scrollbar.
class KitSettingsScrollView extends StatefulWidget {
  const KitSettingsScrollView({
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(22, 16, 22, 28),
    this.controller,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;

  @override
  State<KitSettingsScrollView> createState() => _KitSettingsScrollViewState();
}

class _KitSettingsScrollViewState extends State<KitSettingsScrollView> {
  ScrollController? _owned;

  ScrollController get _controller =>
      widget.controller ?? (_owned ??= ScrollController());

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.shellTheme.colors;
    return RawScrollbar(
      controller: _controller,
      thickness: 5,
      radius: const Radius.circular(3),
      thumbColor: colors.textPrimary.withValues(alpha: 0.20),
      crossAxisMargin: 3,
      mainAxisMargin: 6,
      child: Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent || !_controller.hasClients) return;
          final pos = _controller.position;
          if (pos.maxScrollExtent <= 0) return;
          final next = (pos.pixels + event.scrollDelta.dy).clamp(
            pos.minScrollExtent,
            pos.maxScrollExtent,
          );
          if (next != pos.pixels) {
            _controller.jumpTo(next.toDouble());
          }
        },
        child: SingleChildScrollView(
          controller: _controller,
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.children,
          ),
        ),
      ),
    );
  }
}

/// Unified titled card group for settings rows with crisp inset dividers,
/// optional header action/reset link, and optional explanatory footer note.
class KitSettingsSection extends StatelessWidget {
  const KitSettingsSection({
    required this.children,
    this.title,
    this.note,
    this.onReset,
    this.resetLabel,
    this.trailing,
    this.bottomGap = 18,
    super.key,
  });

  final String? title;
  final String? note;
  final VoidCallback? onReset;
  final String? resetLabel;
  final Widget? trailing;
  final double bottomGap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(style.corner(11));

    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null || onReset != null || trailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: title != null
                        ? Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitSettingsType.sectionTitle(context),
                          )
                        : const SizedBox.shrink(),
                  ),
                  ?trailing,
                  if (onReset != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Pressable(
                        onTap: onReset,
                        scale: 0.96,
                        child: Text(
                          resetLabel ?? kitTr(context, 'Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: style.accent(theme),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ClipRRect(
            borderRadius: radius,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ink.withValues(alpha: dark ? 0.045 : 0.035),
                borderRadius: radius,
                border: Border.all(
                  color: ink.withValues(alpha: dark ? 0.08 : 0.09),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < children.length; i++) ...<Widget>[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(
                          height: 1,
                          child: ColoredBox(
                            color: ink.withValues(alpha: dark ? 0.07 : 0.08),
                          ),
                        ),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 7, 4, 0),
              child: Text(note!, style: KitSettingsType.note(context)),
            ),
        ],
      ),
    );
  }
}

/// Contextual callout banner inside a settings page (e.g., when a feature is
/// disabled or overridden globally), with optional one-tap action button.
class KitSettingsBanner extends StatelessWidget {
  const KitSettingsBanner({
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.actionLabel,
    this.onAction,
    this.accentTone = false,
    this.bottomGap = 16,
    super.key,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool accentTone;
  final double bottomGap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final bg = accentTone
        ? accent.withValues(alpha: dark ? 0.14 : 0.10)
        : ink.withValues(alpha: dark ? 0.06 : 0.045);
    final border = accentTone
        ? accent.withValues(alpha: 0.35)
        : ink.withValues(alpha: dark ? 0.10 : 0.11);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(style.corner(10)),
          border: Border.all(color: border),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 16,
              color: accentTone ? accent : theme.colors.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: KitSettingsType.caption(
                  context,
                  color: theme.colors.textPrimary.withValues(alpha: 0.9),
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(width: 12),
              KitSettingsButton(
                label: actionLabel!,
                onTap: onAction,
                primary: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard settings row with optional leading icon, subtitle note, per-row
/// reset link, trailing control, and optional whole-row tap/hover feedback.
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final control = onReset == null
        ? trailing
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Pressable(
                  onTap: onReset,
                  scale: 0.96,
                  child: Text(
                    resetLabel ?? kitTr(context, 'Reset'),
                    style: KitSettingsType.caption(
                      context,
                      color: style.accent(theme),
                    ).copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              trailing,
            ],
          );

    Widget content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              if (leading != null) ...<Widget>[
                leading!,
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: KitSettingsType.rowLabel(context)),
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          note!,
                          style: KitSettingsType.caption(context),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0, constraints.maxWidth - 12 - 96),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: control,
                ),
              ),
            ],
          ),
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
        onChanged: enabled ? onChanged : null,
      ),
    ),
  );
}

/// Full-width stacked segmented choice inside a [KitSettingsSection] card.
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
    if (!expanded) {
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
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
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
                    child: Text(label, style: KitSettingsType.rowLabel(context)),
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
  }
}

/// Unified slider row with non-truncating tabular readout, optional reset chip,
/// and smooth local drag preview ([commitOnRelease]).
class KitSettingsSlider extends StatefulWidget {
  const KitSettingsSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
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
  final ValueChanged<double> onChanged;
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
    if (!widget.commitOnRelease || oldWidget.value != widget.value) {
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
    final shown = (_preview ?? widget.value).clamp(widget.min, widget.max).toDouble();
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
                  // Tabular readout never ellipsizes into `...`.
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
                  if (widget.commitOnRelease) {
                    if (next != _preview) setState(() => _preview = next);
                  } else if ((next - widget.value).abs() > 1e-6) {
                    widget.onChanged(next);
                  }
                },
                onChangeEnd: widget.commitOnRelease
                    ? (v) {
                        final next = _snap(v);
                        setState(() => _preview = null);
                        if ((next - widget.value).abs() > 1e-6) {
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
/// Automatically stacks vertically below 460px width and never uses unbounded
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
        if (constraints.maxWidth < 460) {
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
/// status/reset + control underneath), without unbounded flex constraints.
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
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
                    margin: EdgeInsets.only(right: i == swatches!.length - 1 ? 6 : 2),
                    decoration: BoxDecoration(
                      color: swatches![i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (selected
                                ? style.onAccent(theme)
                                : ink)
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
