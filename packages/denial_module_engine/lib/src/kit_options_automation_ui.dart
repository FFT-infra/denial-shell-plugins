import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_context_menu_actions.dart';
import 'package:denial_services/kit_event_hooks.dart';
import 'package:denial_services/kit_event_hooks_store.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../kit_options_ui.dart';
import '../shell_preset.dart';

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
              ? '按需向右键菜单追加全局快捷动作（控制中心、工作区总览、防休眠、勿扰等）。'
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
          KitOptionChipGroupRow(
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
          KitOptionTextRow(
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
        deviceFilter:
            _draftTrigger.supportsDeviceFilter && _draftFilter.trim().isNotEmpty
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
          KitOptionChipGroupRow(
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
                    binding: KitActionBinding(
                      actionId: 'system.power_balanced',
                    ),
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
          KitOptionChipGroupRow(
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
            KitOptionTextRow(
              label: zh ? '设备/网络名称过滤（可选）' : 'Device / SSID filter (optional)',
              placeholder: zh
                  ? '留空匹配全部，如 AirPods'
                  : 'Empty matches all, e.g. AirPods',
              value: _draftFilter,
              maxLength: 48,
              onChanged: (v) => setState(() => _draftFilter = v),
            ),
          KitOptionChipGroupRow(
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
            KitOptionTextRow(
              label: zh ? 'Shell 命令' : 'Shell command',
              placeholder: zh
                  ? '例：notify-send "已连接耳机"'
                  : 'e.g. notify-send "Connected"',
              value: _draftCommand,
              maxLength: 160,
              onChanged: (v) => setState(() => _draftCommand = v),
            ),
          if (_draftActionId == 'shell.preset')
            KitOptionChipGroupRow(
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
