import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'kit_controls.dart';
import 'kit_l10n.dart';
import 'kit_options.dart';
import 'kit_pressable.dart';
import 'kit_settings_ui.dart';
import 'kit_style.dart';

/// Dynamically renders any declarative [KitPartOption] schema using canonical
/// shell kit controls (`KitSwitch`, `KitSlider`, `KitSegmentedControl`,
/// `KitSettingsChip`, and themed text input).
class KitOptionsEditor extends StatelessWidget {
  const KitOptionsEditor({
    required this.schema,
    required this.values,
    required this.onChanged,
    this.defaults = const <String, Object?>{},
    this.title,
    this.onReset,
    this.note,
    super.key,
  });

  final List<KitPartOption> schema;
  final Map<String, Object?> values;
  final Map<String, Object?> defaults;
  final ValueChanged<Map<String, Object?>> onChanged;
  final String? title;
  final VoidCallback? onReset;
  final String? note;

  @override
  Widget build(BuildContext context) {
    if (schema.isEmpty) return const SizedBox.shrink();
    final effective = resolveKitOptions(schema, defaults, values);

    void updateOption(String key, Object? nextValue) {
      final updated = Map<String, Object?>.of(effective)..[key] = nextValue;
      onChanged(updated);
    }

    Object? defaultFor(KitPartOption opt) {
      final raw = defaults.containsKey(opt.key)
          ? defaults[opt.key]
          : opt.defaultValue;
      return opt.sanitize(raw);
    }

    return KitSettingsSection(
      title: title,
      note: note,
      onReset: onReset,
      children: <Widget>[
        for (final opt in schema)
          _buildOptionRow(
            context,
            opt: opt,
            current: effective[opt.key],
            fallback: defaultFor(opt),
            onUpdate: (next) => updateOption(opt.key, next),
          ),
      ],
    );
  }

  Widget _buildOptionRow(
    BuildContext context, {
    required KitPartOption opt,
    required Object? current,
    required Object? fallback,
    required ValueChanged<Object?> onUpdate,
  }) {
    final label = kitTr(context, opt.label);
    final desc = opt.description.isEmpty
        ? null
        : kitTr(context, opt.description);
    final changed = !_optionValuesEqual(current, fallback);
    final reset = changed ? () => onUpdate(fallback) : null;

    switch (opt.kind) {
      case KitPartOptionKind.toggle:
        final val = current is bool ? current : (fallback is bool && fallback);
        return KitSettingsToggle(
          label: label,
          note: desc,
          value: val,
          onReset: reset,
          onChanged: onUpdate,
        );

      case KitPartOptionKind.intRange:
        final min = (opt.min ?? 0).toDouble();
        final max = (opt.max ?? 100).toDouble();
        final step = (opt.step ?? 1).toDouble();
        final val = current is num
            ? current.round().toDouble()
            : (fallback is num ? fallback.round().toDouble() : min);
        final unit = opt.unit.isEmpty ? '' : ' ${kitTr(context, opt.unit)}';
        return KitSettingsSlider(
          label: label,
          note: desc,
          value: val,
          min: min,
          max: max,
          step: step,
          text: (v) => '${v.round()}$unit',
          onReset: reset,
          onChanged: (v) => onUpdate(v.round()),
        );

      case KitPartOptionKind.doubleRange:
        final min = (opt.min ?? 0.0).toDouble();
        final max = (opt.max ?? 1.0).toDouble();
        final step = (opt.step ?? 0.05).toDouble();
        final val = current is num
            ? current.toDouble()
            : (fallback is num ? fallback.toDouble() : min);
        final unit = opt.unit.isEmpty ? '' : ' ${kitTr(context, opt.unit)}';
        return KitSettingsSlider(
          label: label,
          note: desc,
          value: val,
          min: min,
          max: max,
          step: step,
          text: (v) => '${KitSettingsSlider.number(v)}$unit',
          onReset: reset,
          onChanged: onUpdate,
        );

      case KitPartOptionKind.choice:
        final val = current is String
            ? current
            : (fallback is String ? fallback : '');
        if (opt.choices.length <= 4 && opt.choices.isNotEmpty) {
          return KitSettingsSegmentedRow<String>(
            label: label,
            note: desc,
            value: val,
            expanded: opt.choices.length > 2,
            options: <KitSegmentOption<String>>[
              for (final choice in opt.choices)
                KitSegmentOption<String>(
                  value: choice.value,
                  label: kitTr(context, choice.label),
                ),
            ],
            onReset: reset,
            onChanged: onUpdate,
          );
        }
        return _OptionChipGroupRow(
          label: label,
          note: desc,
          onReset: reset,
          children: <Widget>[
            for (final choice in opt.choices)
              KitSettingsChip(
                label: kitTr(context, choice.label),
                selected: val == choice.value,
                onTap: () => onUpdate(choice.value),
              ),
          ],
        );

      case KitPartOptionKind.multiChoice:
        final selected = current is List<String>
            ? current
            : (fallback is List<String> ? fallback : const <String>[]);
        return _OptionChipGroupRow(
          label: label,
          note: desc,
          onReset: reset,
          children: <Widget>[
            for (final choice in opt.choices)
              KitSettingsChip(
                label: kitTr(context, choice.label),
                selected: selected.contains(choice.value),
                onTap: () {
                  final nextSet = selected.toSet();
                  if (nextSet.contains(choice.value)) {
                    nextSet.remove(choice.value);
                  } else {
                    nextSet.add(choice.value);
                  }
                  final ordered = <String>[
                    for (final c in opt.choices)
                      if (nextSet.contains(c.value)) c.value,
                  ];
                  onUpdate(ordered);
                },
              ),
          ],
        );

      case KitPartOptionKind.text:
        final text = current is String
            ? current
            : (fallback is String ? fallback : '');
        return _OptionTextRow(
          label: label,
          note: desc,
          value: text,
          placeholder: opt.placeholder,
          maxLength: opt.maxLength,
          onReset: reset,
          onChanged: onUpdate,
        );
    }
  }
}

bool _optionValuesEqual(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
  return a == b;
}

class _OptionChipGroupRow extends StatelessWidget {
  const _OptionChipGroupRow({
    required this.label,
    required this.children,
    this.note,
    this.onReset,
  });

  final String label;
  final String? note;
  final VoidCallback? onReset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Padding(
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
          Wrap(spacing: 6, runSpacing: 6, children: children),
        ],
      ),
    );
  }
}

class _OptionTextRow extends StatefulWidget {
  const _OptionTextRow({
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onChanged,
    this.note,
    this.maxLength,
    this.onReset,
  });

  final String label;
  final String value;
  final String placeholder;
  final String? note;
  final int? maxLength;
  final VoidCallback? onReset;
  final ValueChanged<String> onChanged;

  @override
  State<_OptionTextRow> createState() => _OptionTextRowState();
}

class _OptionTextRowState extends State<_OptionTextRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _OptionTextRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  widget.label,
                  style: KitSettingsType.rowLabel(context),
                ),
              ),
              if (widget.onReset != null)
                Pressable(
                  onTap: widget.onReset,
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
          if (widget.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(widget.note!, style: KitSettingsType.caption(context)),
            ),
          const SizedBox(height: 8),
          Container(
            height: 32,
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
                  controller: _controller,
                  focusNode: _focus,
                  maxLength: widget.maxLength,
                  maxLines: 1,
                  style: KitSettingsType.rowLabel(context),
                  cursorColor: style.accent(theme),
                  onChanged: widget.onChanged,
                  decoration: InputDecoration(
                    isDense: true,
                    isCollapsed: true,
                    counterText: '',
                    border: InputBorder.none,
                    hintText: widget.placeholder,
                    hintStyle: KitSettingsType.caption(
                      context,
                      color: ink.withValues(alpha: 0.45),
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
