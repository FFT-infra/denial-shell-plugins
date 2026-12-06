import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_services/kit_event_hooks.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_design/kit_l10n.dart';
import 'kit_options.dart';
import 'shell_preset.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_services/kit_context_menu_actions.dart';
import 'package:denial_services/kit_event_hooks_store.dart';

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
      case KitPartOptionKind.color:
      case KitPartOptionKind.icon:
      case KitPartOptionKind.secret:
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

      case KitPartOptionKind.stringList:
        final items = current is List
            ? <String>[for (final v in current) '$v']
            : (fallback is List ? <String>[for (final v in fallback) '$v'] : const <String>[]);
        return _OptionTextRow(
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

/// Compact collapsible editor for Noctalia-style per-widget mouse & scroll
/// gesture actions bound to [KitActionRegistry].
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
  int _slot = 0; // 0=middle, 1=right, 2=scrollUp, 3=scrollDown, 4=tap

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
          _OptionChipGroupRow(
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

/// Shared editor for modular customizable right-click context menu items
/// (`'bar'`, `'dock'`, or `'dock_app'`) backed by [kitContextMenuActions] &
/// [kitActions].
class KitContextMenuActionsEditor extends StatefulWidget {
  const KitContextMenuActionsEditor({
    required this.surface,
    this.title,
    this.note,
    this.customCommandHint,
    super.key,
  });

  final String surface;
  final String? title;
  final String? note;
  final String? customCommandHint;

  @override
  State<KitContextMenuActionsEditor> createState() =>
      _KitContextMenuActionsEditorState();
}

class _KitContextMenuActionsEditorState
    extends State<KitContextMenuActionsEditor> {
  bool _expanded = false;
  String _draftCommand = '';

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitContextMenuActions.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitContextMenuActions.removeListener(_onChanged);
    super.dispose();
  }

  void _addCustomCommand() {
    final trimmed = _draftCommand.trim();
    if (trimmed.isEmpty) return;
    kitContextMenuActions.addAction(
      widget.surface,
      KitActionBinding(actionId: 'custom.command', arg: trimmed),
    );
    setState(() => _draftCommand = '');
  }

  String _bindingLabel(KitActionBinding binding, {required bool zh}) {
    if (binding.actionId == 'custom.command' &&
        binding.arg != null &&
        binding.arg!.trim().isNotEmpty) {
      final parsed = parseKitContextMenuCommand(binding.arg!);
      return parsed.label;
    }
    return kitActions.byId(binding.actionId)?.label(chinese: zh) ??
        binding.actionId;
  }

  String? _bindingSubtitle(KitActionBinding binding) {
    if (binding.actionId == 'custom.command' &&
        binding.arg != null &&
        binding.arg!.trim().isNotEmpty) {
      final parsed = parseKitContextMenuCommand(binding.arg!);
      if (parsed.command != parsed.label) return parsed.command;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final items = kitContextMenuActions.forSurface(widget.surface);
    final activeIds = <String>{for (final b in items) b.actionId};
    final specs = <KitActionSpec>[
      for (final s in kitActions.specs)
        if (!s.requiresArg && s.id != 'system.edit_mode') s,
    ];
    final cmdPlaceholder = widget.customCommandHint ??
        (widget.surface == 'dock_app'
            ? (zh
                  ? '名称::命令，例如 复制ID::wl-copy "{appId}"'
                  : 'Label::command, e.g. Copy ID::wl-copy "{appId}"')
            : (zh
                  ? '名称::命令，例如 打开终端::foot'
                  : 'Label::command, e.g. Terminal::foot'));
    return KitSettingsSection(
      title: widget.title ??
          (zh ? '右键菜单快捷动作' : 'Context Menu Quick Actions'),
      note: widget.note ??
          (zh
              ? '按需向右键菜单追加全局快捷动作（控制中心、工作区概览、防休眠、勿扰等）。'
              : 'Append modular shell actions to the right-click context menu.'),
      onReset: items.isNotEmpty
          ? () => kitContextMenuActions.clearSurface(widget.surface)
          : null,
      children: <Widget>[
        KitSettingsActionRow(
          icon: Icons.menu_open_rounded,
          label: zh ? '配置右键菜单项' : 'Configure menu items',
          trailingText: items.isEmpty
              ? (zh ? '默认' : 'Default')
              : (zh ? '已添加 ${items.length} 项' : '${items.length} added'),
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded) ...<Widget>[
          for (var i = 0; i < items.length; i++)
            KitSettingsRow(
              label: _bindingLabel(items[i], zh: zh),
              note: _bindingSubtitle(items[i]),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (i > 0)
                    KitSettingsButton(
                      label: '↑',
                      onTap: () =>
                          kitContextMenuActions.move(widget.surface, i, i - 1),
                    ),
                  if (i + 1 < items.length) ...<Widget>[
                    const SizedBox(width: 4),
                    KitSettingsButton(
                      label: '↓',
                      onTap: () =>
                          kitContextMenuActions.move(widget.surface, i, i + 1),
                    ),
                  ],
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '移除' : 'Remove',
                    onTap: () =>
                        kitContextMenuActions.removeAt(widget.surface, i),
                  ),
                ],
              ),
            ),
          _OptionChipGroupRow(
            label: zh ? '点击添加快捷动作' : 'Tap to add action',
            children: <Widget>[
              for (final spec in specs)
                KitSettingsChip(
                  label: spec.label(chinese: zh),
                  selected: activeIds.contains(spec.id),
                  onTap: () {
                    final idx = items.indexWhere((b) => b.actionId == spec.id);
                    if (idx >= 0) {
                      kitContextMenuActions.removeAt(widget.surface, idx);
                    } else {
                      kitContextMenuActions.addAction(
                        widget.surface,
                        KitActionBinding(actionId: spec.id),
                      );
                    }
                  },
                ),
            ],
          ),
          _OptionTextRow(
            label: zh ? '追加自定义 Shell 命令' : 'Add Custom Shell Command',
            note: widget.surface == 'dock_app'
                ? (zh
                      ? '支持占位符 {appId}、{appName}、{launchId}，格式「显示名::命令」。'
                      : 'Supports {appId}, {appName}, {launchId} placeholders. Format: "Label::command".')
                : (zh
                      ? '格式「显示名::命令」，输入后点击右侧添加。'
                      : 'Format: "Label::command", then tap Add.'),
            value: _draftCommand,
            placeholder: cmdPlaceholder,
            maxLength: 240,
            onChanged: (next) => setState(() => _draftCommand = next),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: KitSettingsButton(
                label: zh ? '添加自定义命令' : 'Add Command',
                icon: Icons.add_rounded,
                primary: _draftCommand.trim().isNotEmpty,
                onTap: _addCustomCommand,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact collapsible editor for Event Automation Hooks (power, battery,
/// theme, Wi-Fi, and Bluetooth triggers bound to [KitActionRegistry]) plus a
/// quick reference for the local IPC command socket.
class KitEventHooksEditor extends StatefulWidget {
  const KitEventHooksEditor({super.key});

  @override
  State<KitEventHooksEditor> createState() => _KitEventHooksEditorState();
}

class _KitEventHooksEditorState extends State<KitEventHooksEditor> {
  bool _expanded = false;
  KitEventTrigger _draftTrigger = KitEventTrigger.acPlugged;
  String _draftActionId = 'system.power_performance';
  int _draftThreshold = KitEventHookRule.defaultLowBatteryThreshold;
  String _draftFilter = '';
  String _draftCommand = '';
  String _draftPresetId = ShellPreset.mac.id;

  @override
  void initState() {
    super.initState();
    kitEventHooks.addListener(_changed);
  }

  @override
  void dispose() {
    kitEventHooks.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _addDraft() {
    final isCmd = _draftActionId == 'custom.command';
    final isPreset = _draftActionId == 'shell.preset';
    final cmd = _draftCommand.trim();
    if (isCmd && cmd.isEmpty) return;
    if (isPreset && _draftPresetId.trim().isEmpty) return;
    final id = 'hook_${DateTime.now().microsecondsSinceEpoch}';
    kitEventHooks.addRule(
      KitEventHookRule(
        id: id,
        trigger: _draftTrigger,
        binding: KitActionBinding(
          actionId: _draftActionId,
          arg: isCmd
              ? cmd
              : isPreset
              ? _draftPresetId
              : null,
        ),
        threshold: _draftTrigger.supportsThreshold ? _draftThreshold : null,
        deviceFilter: _draftTrigger.supportsDeviceFilter && _draftFilter.trim().isNotEmpty
            ? _draftFilter.trim()
            : null,
      ),
    );
    if (isCmd) setState(() => _draftCommand = '');
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final rules = kitEventHooks.value;
    final specs = <KitActionSpec>[
      for (final s in kitActions.specs)
        if (!s.requiresArg ||
            s.id == 'custom.command' ||
            s.id == 'shell.preset')
          s,
    ];
    final activeCount = rules.where((r) => r.enabled).length;

    return KitSettingsSection(
      title: zh ? '事件自动化与本地 IPC' : 'Event Automation & Local IPC',
      note: zh
          ? '系统状态变化时自动执行动作（默认零后台监听）；同时提供本地 Unix 套接字供快捷键或脚本调用：${kitIpcSocketPath()}'
          : 'Run shell actions on power, theme, Wi-Fi, or Bluetooth events (zero listeners when empty). Local IPC socket: ${kitIpcSocketPath()}',
      onReset: rules.isNotEmpty ? kitEventHooks.clearAll : null,
      children: <Widget>[
        KitSettingsActionRow(
          icon: Icons.bolt_rounded,
          label: zh ? '事件自动化钩子' : 'Event Automation Hooks',
          trailingText: rules.isEmpty
              ? (zh ? '未配置' : 'None')
              : (zh
                  ? '$activeCount/${rules.length} 启用'
                  : '$activeCount/${rules.length} active'),
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded) ...<Widget>[
          _OptionChipGroupRow(
            label: zh ? '一键常用规则' : 'Quick Templates',
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '接电 → 高性能' : 'AC → High Power',
                selected: rules.any(
                  (r) =>
                      r.trigger == KitEventTrigger.acPlugged &&
                      r.binding.actionId == 'system.power_performance',
                ),
                onTap: () => kitEventHooks.addRule(
                  const KitEventHookRule(
                    id: 'tpl_ac_perf',
                    trigger: KitEventTrigger.acPlugged,
                    binding: KitActionBinding(
                      actionId: 'system.power_performance',
                    ),
                  ),
                ),
              ),
              KitSettingsChip(
                label: zh ? '低电 ≤25% → 省电' : 'Low Battery ≤25% → Power Saver',
                selected: rules.any(
                  (r) =>
                      r.trigger == KitEventTrigger.lowBattery &&
                      r.binding.actionId == 'system.power_saver',
                ),
                onTap: () => kitEventHooks.addRule(
                  const KitEventHookRule(
                    id: 'tpl_low_bat_saver',
                    trigger: KitEventTrigger.lowBattery,
                    threshold: 25,
                    binding: KitActionBinding(actionId: 'system.power_saver'),
                  ),
                ),
              ),
              KitSettingsChip(
                label: zh ? '拔电 → 平衡模式' : 'Unplug → Balanced',
                selected: rules.any(
                  (r) =>
                      r.trigger == KitEventTrigger.acUnplugged &&
                      r.binding.actionId == 'system.power_balanced',
                ),
                onTap: () => kitEventHooks.addRule(
                  const KitEventHookRule(
                    id: 'tpl_unplug_balanced',
                    trigger: KitEventTrigger.acUnplugged,
                    binding: KitActionBinding(actionId: 'system.power_balanced'),
                  ),
                ),
              ),
            ],
          ),
          for (final rule in rules)
            KitSettingsRow(
              label:
                  '${rule.trigger.label(chinese: zh)}'
                  '${rule.trigger.supportsThreshold ? ' (≤${rule.effectiveThreshold}%)' : ''}'
                  '${rule.normalizedFilter != null ? ' [${rule.normalizedFilter}]' : ''}',
              note:
                  '→ ${kitActions.byId(rule.binding.actionId)?.label(chinese: zh) ?? rule.binding.actionId}'
                  '${rule.binding.arg != null ? ': ${rule.binding.arg}' : ''}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '测试' : 'Test',
                    onTap: () => kitActions.invokeBinding(rule.binding),
                  ),
                  const SizedBox(width: 6),
                  KitSwitch(
                    value: rule.enabled,
                    onChanged: (v) => kitEventHooks.setEnabled(rule.id, v),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '删除' : 'Delete',
                    onTap: () => kitEventHooks.removeById(rule.id),
                  ),
                ],
              ),
            ),
          _OptionChipGroupRow(
            label: zh ? '新建规则：触发条件' : 'New Rule: Trigger',
            children: <Widget>[
              for (final t in KitEventTrigger.values)
                KitSettingsChip(
                  label: t.label(chinese: zh),
                  selected: _draftTrigger == t,
                  onTap: () => setState(() => _draftTrigger = t),
                ),
            ],
          ),
          if (_draftTrigger.supportsThreshold)
            KitSettingsSlider(
              label: zh ? '低电触发阈值' : 'Low battery threshold',
              value: _draftThreshold.toDouble(),
              min: 5,
              max: 80,
              step: 5,
              text: (v) => '${v.round()}%',
              onChanged: (v) => setState(() => _draftThreshold = v.round()),
            ),
          if (_draftTrigger.supportsDeviceFilter)
            _OptionTextRow(
              label: zh ? '设备/网络名称过滤（可选）' : 'Device / SSID filter (optional)',
              placeholder: zh ? '留空匹配全部，如 AirPods' : 'Empty matches all, e.g. AirPods',
              value: _draftFilter,
              maxLength: 48,
              onChanged: (v) => setState(() => _draftFilter = v),
            ),
          _OptionChipGroupRow(
            label: zh ? '执行动作' : 'Action',
            children: <Widget>[
              for (final spec in specs)
                KitSettingsChip(
                  label: spec.label(chinese: zh),
                  selected: _draftActionId == spec.id,
                  onTap: () => setState(() => _draftActionId = spec.id),
                ),
            ],
          ),
          if (_draftActionId == 'custom.command')
            _OptionTextRow(
              label: zh ? 'Shell 命令' : 'Shell command',
              placeholder: zh ? '例：notify-send "已连接耳机"' : 'e.g. notify-send "Connected"',
              value: _draftCommand,
              maxLength: 160,
              onChanged: (v) => setState(() => _draftCommand = v),
            ),
          if (_draftActionId == 'shell.preset')
            _OptionChipGroupRow(
              label: zh ? '目标预设' : 'Target preset',
              children: <Widget>[
                for (final preset in ShellPreset.everything)
                  KitSettingsChip(
                    label: preset.label,
                    selected: _draftPresetId == preset.id,
                    onTap: () => setState(() => _draftPresetId = preset.id),
                  ),
              ],
            ),
          KitSettingsRow(
            label: zh ? '添加到自动化列表' : 'Add rule to automation list',
            trailing: KitSettingsButton(
              label: zh ? '添加规则' : 'Add Rule',
              onTap: _addDraft,
            ),
          ),
        ],
      ],
    );
  }
}

/// Shared collapsible multi-monitor scope and per-display override editor for
/// Top Bar (`surface: 'bar'`) and Dock (`surface: 'dock'`).
class KitMonitorOverridesEditor extends StatefulWidget {
  const KitMonitorOverridesEditor({
    required this.surface,
    required this.outputs,
    super.key,
  });

  final String surface;
  final List<({String name, bool isMain})> outputs;

  @override
  State<KitMonitorOverridesEditor> createState() =>
      _KitMonitorOverridesEditorState();
}

class _KitMonitorOverridesEditorState extends State<KitMonitorOverridesEditor> {
  bool _expanded = false;
  String? _selectedOutput;

  bool get _isBar => widget.surface == 'bar';

  @override
  void initState() {
    super.initState();
    kitBarMonitorScope.addListener(_changed);
    kitBarMonitorOverrides.addListener(_changed);
    kitDockMonitorOverrides.addListener(_changed);
  }

  @override
  void dispose() {
    kitBarMonitorScope.removeListener(_changed);
    kitBarMonitorOverrides.removeListener(_changed);
    kitDockMonitorOverrides.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  List<String> _allOutputNames() {
    final names = <String>{
      for (final o in widget.outputs)
        if (o.name.trim().isNotEmpty) o.name.trim(),
      ...(_isBar
          ? kitBarMonitorOverrides.value.keys
          : kitDockMonitorOverrides.value.keys),
    };
    return names.toList();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final names = _allOutputNames();
    final selected =
        (_selectedOutput != null && names.contains(_selectedOutput))
            ? _selectedOutput!
            : (names.isNotEmpty ? names.first : null);
    final overrideCount = _isBar
        ? kitBarMonitorOverrides.value.length
        : kitDockMonitorOverrides.value.length;

    return KitSettingsSection(
      title: _isBar
          ? (zh ? '多显示器与单屏独立配置' : 'Multi-Display & Per-Monitor Overrides')
          : (zh ? '程序坞单屏独立配置' : 'Per-Monitor Dock Overrides'),
      note: _isBar
          ? (zh
              ? '控制顶栏在多屏下的可见范围，并可为每个显示器单独覆盖高度、字号、停靠边或隐藏状态。'
              : 'Choose which displays show the bar and optionally override height, text scale, edge, or visibility per display.')
          : (zh
              ? '为特定显示器单独覆盖程序坞的可见性、图标尺寸或停靠位置。'
              : 'Override Dock visibility, icon size, or edge independently per display.'),
      onReset: (_isBar && kitBarMonitorScope.value != KitMonitorScope.all) ||
              overrideCount > 0
          ? () {
              if (_isBar) {
                kitBarMonitorScope.value = KitMonitorScope.all;
                kitBarMonitorOverrides.clearAll();
              } else {
                kitDockMonitorOverrides.clearAll();
              }
            }
          : null,
      children: <Widget>[
        if (_isBar)
          KitSettingsSegmentedRow<KitMonitorScope>(
            label: zh ? '显示范围' : 'Display Scope',
            expanded: true,
            value: kitBarMonitorScope.value,
            options: <KitSegmentOption<KitMonitorScope>>[
              for (final scope in KitMonitorScope.values)
                KitSegmentOption<KitMonitorScope>(
                  value: scope,
                  label: scope.label(chinese: zh),
                ),
            ],
            onChanged: (next) => kitBarMonitorScope.value = next,
          ),
        KitSettingsActionRow(
          icon: Icons.monitor_outlined,
          label: zh ? '按显示器独立覆盖' : 'Per-display overrides',
          trailingText: overrideCount == 0
              ? (zh ? '跟随全局' : 'Global')
              : (zh ? '已定制 $overrideCount 块屏' : '$overrideCount customized'),
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded && selected != null) ...<Widget>[
          _OptionChipGroupRow(
            label: zh ? '选择显示器' : 'Select Display',
            children: <Widget>[
              for (final name in names)
                KitSettingsChip(
                  label: widget.outputs.any((o) => o.name == name && o.isMain)
                      ? '$name (${zh ? '主屏' : 'Primary'})'
                      : name,
                  selected: selected == name,
                  onTap: () => setState(() => _selectedOutput = name),
                ),
            ],
          ),
          if (_isBar)
            ..._buildBarMonitorControls(context, selected, zh)
          else
            ..._buildDockMonitorControls(context, selected, zh),
        ],
      ],
    );
  }

  List<Widget> _buildBarMonitorControls(
    BuildContext context,
    String output,
    bool zh,
  ) {
    final ov = kitBarMonitorOverrides.of(output);
    return <Widget>[
      KitSettingsToggle(
        label: zh ? '在此显示器隐藏顶栏' : 'Hide menu bar on this display',
        value: ov.hidden,
        onChanged: (v) => kitBarMonitorOverrides.updateOutput(
          output,
          (c) => c.copyWith(hidden: v),
        ),
      ),
      if (!ov.hidden) ...<Widget>[
        KitSettingsSlider(
          label: zh ? '独立栏高' : 'Custom bar height',
          value: ov.barHeight ?? 30.0,
          min: 22,
          max: 56,
          step: 1,
          text: (v) => ov.barHeight == null
              ? (zh ? '全局' : 'Global')
              : '${v.round()} px',
          onReset: ov.barHeight != null
              ? () => kitBarMonitorOverrides.updateOutput(
                  output,
                  (c) => c.copyWith(barHeight: () => null),
                )
              : null,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(barHeight: () => v.roundToDouble()),
          ),
        ),
        KitSettingsSlider(
          label: zh ? '独立文字缩放' : 'Custom text scale',
          value: ov.textScale ?? 1.0,
          min: 0.75,
          max: 1.50,
          step: 0.05,
          text: (v) => ov.textScale == null
              ? (zh ? '全局' : 'Global')
              : '${(v * 100).round()}%',
          onReset: ov.textScale != null
              ? () => kitBarMonitorOverrides.updateOutput(
                  output,
                  (c) => c.copyWith(textScale: () => null),
                )
              : null,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(textScale: () => v),
          ),
        ),
        KitSettingsToggle(
          label: zh ? '在此显示器隐藏灵动岛' : 'Hide Dynamic Island on this display',
          value: ov.hideIsland,
          onChanged: (v) => kitBarMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(hideIsland: v),
          ),
        ),
      ],
      if (ov.hasOverrides)
        KitSettingsRow(
          label: zh ? '恢复 $output 跟随全局设置' : 'Reset $output to global',
          trailing: KitSettingsButton(
            label: zh ? '重置此屏' : 'Reset Display',
            onTap: () => kitBarMonitorOverrides.clearOutput(output),
          ),
        ),
    ];
  }

  List<Widget> _buildDockMonitorControls(
    BuildContext context,
    String output,
    bool zh,
  ) {
    final ov = kitDockMonitorOverrides.of(output);
    return <Widget>[
      KitSettingsToggle(
        label: zh ? '在此显示器隐藏程序坞' : 'Hide Dock on this display',
        value: ov.hidden,
        onChanged: (v) => kitDockMonitorOverrides.updateOutput(
          output,
          (c) => c.copyWith(hidden: v),
        ),
      ),
      if (!ov.hidden) ...<Widget>[
        KitSettingsSlider(
          label: zh ? '独立图标尺寸' : 'Custom icon size',
          value: ov.iconSize ?? 42.0,
          min: 24,
          max: 88,
          step: 2,
          text: (v) => ov.iconSize == null
              ? (zh ? '全局' : 'Global')
              : '${v.round()} px',
          onReset: ov.iconSize != null
              ? () => kitDockMonitorOverrides.updateOutput(
                  output,
                  (c) => c.copyWith(iconSize: () => null),
                )
              : null,
          onChanged: (v) => kitDockMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(iconSize: () => v.roundToDouble()),
          ),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '独立停靠边' : 'Custom edge',
          expanded: true,
          value: ov.position ?? 'global',
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(
              value: 'global',
              label: zh ? '全局' : 'Global',
            ),
            KitSegmentOption<String>(
              value: 'bottom',
              label: zh ? '底边' : 'Bottom',
            ),
            KitSegmentOption<String>(
              value: 'left',
              label: zh ? '左侧' : 'Left',
            ),
            KitSegmentOption<String>(
              value: 'right',
              label: zh ? '右侧' : 'Right',
            ),
          ],
          onChanged: (next) => kitDockMonitorOverrides.updateOutput(
            output,
            (c) => c.copyWith(position: () => next == 'global' ? null : next),
          ),
        ),
      ],
      if (ov.hasOverrides)
        KitSettingsRow(
          label: zh ? '恢复 $output 跟随全局设置' : 'Reset $output to global',
          trailing: KitSettingsButton(
            label: zh ? '重置此屏' : 'Reset Display',
            onTap: () => kitDockMonitorOverrides.clearOutput(output),
          ),
        ),
    ];
  }
}
