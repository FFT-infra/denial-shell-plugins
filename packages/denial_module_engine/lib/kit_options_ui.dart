import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:material_ui/material_ui.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'kit_options.dart';

export 'src/kit_options_automation_ui.dart';
export 'src/kit_options_monitor_ui.dart';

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
        return KitOptionChipGroupRow(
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
        return KitOptionChipGroupRow(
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
      case KitPartOptionKind.color:
      case KitPartOptionKind.icon:
      case KitPartOptionKind.secret:
        final text = current is String
            ? current
            : (fallback is String ? fallback : '');
        return KitOptionTextRow(
          label: label,
          note: desc,
          value: text,
          placeholder: opt.placeholder,
          maxLength: opt.maxLength,
          onReset: reset,
          onChanged: onUpdate,
        );

      case KitPartOptionKind.stringList:
        final items = current is List
            ? <String>[for (final v in current) '$v']
            : (fallback is List
                  ? <String>[for (final v in fallback) '$v']
                  : const <String>[]);
        return KitOptionTextRow(
          label: label,
          note: desc,
          value: items.join(', '),
          placeholder: opt.placeholder.isEmpty ? 'a, b, c' : opt.placeholder,
          maxLength: null,
          onReset: reset,
          onChanged: (raw) => onUpdate(<String>[
            for (final s in raw.split(','))
              if (s.trim().isNotEmpty) s.trim(),
          ]),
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

/// Stacked label + wrap chip-group row shared across option, gesture, and
/// automation editors.
class KitOptionChipGroupRow extends StatelessWidget {
  const KitOptionChipGroupRow({
    required this.label,
    required this.children,
    this.note,
    this.onReset,
    super.key,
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

/// Stacked label + single-line text input row shared across option and
/// automation editors.
class KitOptionTextRow extends StatefulWidget {
  const KitOptionTextRow({
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onChanged,
    this.note,
    this.maxLength,
    this.onReset,
    super.key,
  });

  final String label;
  final String value;
  final String placeholder;
  final String? note;
  final int? maxLength;
  final VoidCallback? onReset;
  final ValueChanged<String> onChanged;

  @override
  State<KitOptionTextRow> createState() => _KitOptionTextRowState();
}

class _KitOptionTextRowState extends State<KitOptionTextRow> {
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
  void didUpdateWidget(covariant KitOptionTextRow oldWidget) {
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

/// Compact collapsible editor for per-widget mouse & scroll gesture actions
/// bound to [KitActionRegistry].
class KitPartGesturesEditor extends StatefulWidget {
  const KitPartGesturesEditor({
    required this.partLabel,
    required this.gestures,
    required this.onChanged,
    super.key,
  });

  final String partLabel;
  final KitPartGestures gestures;
  final ValueChanged<KitPartGestures> onChanged;

  @override
  State<KitPartGesturesEditor> createState() => _KitPartGesturesEditorState();
}

class _KitPartGesturesEditorState extends State<KitPartGesturesEditor> {
  bool _expanded = false;
  int _slot = 0;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final g = widget.gestures;
    final specs = <KitActionSpec>[
      for (final s in kitActions.specs)
        if (!s.requiresArg) s,
    ];
    KitActionBinding currentFor(int idx) => switch (idx) {
      0 => g.onMiddleClick,
      1 => g.onRightClick,
      2 => g.onScrollUp,
      3 => g.onScrollDown,
      4 => g.onDoubleClick,
      _ => g.onTap,
    };
    void setFor(int idx, KitActionBinding next) {
      widget.onChanged(switch (idx) {
        0 => g.copyWith(onMiddleClick: next),
        1 => g.copyWith(onRightClick: next),
        2 => g.copyWith(onScrollUp: next),
        3 => g.copyWith(onScrollDown: next),
        4 => g.copyWith(onDoubleClick: next),
        _ => g.copyWith(onTap: next),
      });
    }

    final current = currentFor(_slot);
    return KitSettingsSection(
      title: zh
          ? '模块手势：${widget.partLabel}'
          : 'Widget Gestures: ${widget.partLabel}',
      onReset: g.hasAny ? () => widget.onChanged(KitPartGestures.empty) : null,
      children: <Widget>[
        KitSettingsActionRow(
          icon: Icons.touch_app_outlined,
          label: zh ? '自定义点击与滚轮动作' : 'Custom click & scroll actions',
          note: zh
              ? '为该组件绑定右键、双击、中键、滚轮上下或左键触发的全局动作。'
              : 'Bind right-click, double-click, middle-click, scroll, or tap actions.',
          trailingText: g.hasAny
              ? (zh ? '已配置' : 'Active')
              : (zh ? '默认' : 'Default'),
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded) ...<Widget>[
          KitSettingsSegmentedRow<int>(
            label: zh ? '触发方式' : 'Trigger',
            expanded: true,
            value: _slot,
            options: <KitSegmentOption<int>>[
              KitSegmentOption<int>(value: 1, label: zh ? '右键' : 'Right'),
              KitSegmentOption<int>(value: 4, label: zh ? '双击' : 'Double'),
              KitSegmentOption<int>(value: 0, label: zh ? '中键' : 'Middle'),
              KitSegmentOption<int>(value: 2, label: zh ? '上滚' : 'Up'),
              KitSegmentOption<int>(value: 3, label: zh ? '下滚' : 'Down'),
              KitSegmentOption<int>(value: 5, label: zh ? '左键' : 'Tap'),
            ],
            onChanged: (next) => setState(() => _slot = next),
          ),
          KitOptionChipGroupRow(
            label: zh ? '执行动作' : 'Action',
            onReset: !current.isNone
                ? () => setFor(_slot, KitActionBinding.none)
                : null,
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '默认 / 无' : 'Default / None',
                selected: current.isNone,
                onTap: () => setFor(_slot, KitActionBinding.none),
              ),
              for (final spec in specs)
                KitSettingsChip(
                  label: spec.label(chinese: zh),
                  selected: current.actionId == spec.id,
                  onTap: () => setFor(_slot, KitActionBinding(actionId: spec.id)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
