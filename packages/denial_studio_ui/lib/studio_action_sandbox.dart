import 'dart:convert';

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'studio_databus_helpers.dart';

/// Action Sandbox Console card allowing Studio 2.0 users to pick/search
/// registered actions, pass JSON params & target coordinates, test `ui` vs
/// `script` sandbox permission checks (dry-run or live dispatch), and view
/// structured `ShellActionResult` logs.
class StudioActionSandboxSection extends StatefulWidget {
  const StudioActionSandboxSection({super.key});

  @override
  State<StudioActionSandboxSection> createState() =>
      _StudioActionSandboxSectionState();
}

class _StudioActionSandboxSectionState
    extends State<StudioActionSandboxSection> {
  final TextEditingController _filterCtrl = TextEditingController();
  final TextEditingController _actionIdCtrl = TextEditingController(
    text: 'media.play_pause',
  );
  final TextEditingController _paramsCtrl = TextEditingController();
  final TextEditingController _outputCtrl = TextEditingController();
  final TextEditingController _surfaceCtrl = TextEditingController();

  KitActionCategory? _categoryFilter;
  ShellActionCaller _callerMode = ShellActionCaller.ui;
  bool _scriptDryRunOnly = true;
  String? _sandboxPackId;
  String? _sandboxError;
  final List<StudioActionLogEntry> _actionLog = <StudioActionLogEntry>[];

  @override
  void initState() {
    super.initState();
    kitActions.addListener(_onChanged);
    shellScriptManager.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitActions.removeListener(_onChanged);
    shellScriptManager.removeListener(_onChanged);
    _filterCtrl.dispose();
    _actionIdCtrl.dispose();
    _paramsCtrl.dispose();
    _outputCtrl.dispose();
    _surfaceCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _runSandboxAction(bool zh) async {
    final rawId = _actionIdCtrl.text.trim();
    if (rawId.isEmpty) {
      setState(
        () => _sandboxError = zh ? '请输入动作 ID' : 'Action ID cannot be empty',
      );
      return;
    }
    final parsedParams = parseSandboxParamsJson(_paramsCtrl.text, chinese: zh);
    if (parsedParams.params == null) {
      setState(() => _sandboxError = parsedParams.error);
      return;
    }
    final params = parsedParams.params!;
    final out = _outputCtrl.text.trim();
    final surf = _surfaceCtrl.text.trim();
    final env = ShellActionEnvelope(
      id: rawId,
      params: params,
      target: (out.isNotEmpty || surf.isNotEmpty)
          ? ShellActionTarget(
              outputName: out.isEmpty ? null : out,
              surfaceId: surf.isEmpty ? null : surf,
            )
          : null,
    );
    final granted = _sandboxPackId == null
        ? const <String>{}
        : shellScriptManager.effectivePermissionsForPack(_sandboxPackId!);
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}';

    final ShellActionResult res;
    final String callerTag;
    if (_callerMode == ShellActionCaller.script && _scriptDryRunOnly) {
      final canonical = env.canonicalId;
      final allowed = ShellActionDispatcher.isAllowedForScript(
        canonical,
        granted,
        callerPackId: _sandboxPackId,
        params: params,
      );
      callerTag = _sandboxPackId == null
          ? 'script(dry-run, 0 perms)'
          : 'script(dry-run, $_sandboxPackId)';
      res = allowed
          ? ShellActionResult.ok(<String, Object?>{
              'dryRun': true,
              'canonicalId': canonical,
              'packId': _sandboxPackId,
            })
          : ShellActionResult.denied('Script lacks permission for "$canonical"');
    } else {
      callerTag = _callerMode == ShellActionCaller.script
          ? 'script(${_sandboxPackId ?? 'sandbox'})'
          : 'ui';
      res = await shellActions.dispatch(
        env,
        caller: _callerMode,
        grantedPermissions: granted,
        callerPackId: _sandboxPackId,
      );
    }

    if (!mounted) return;
    setState(() {
      _sandboxError = null;
      _actionLog.insert(
        0,
        StudioActionLogEntry(
          timestamp: ts,
          actionId: env.canonicalId,
          callerLabel: callerTag,
          status: res.status,
          message: res.message,
          dataJson: res.data == null ? null : jsonEncode(res.data),
        ),
      );
      if (_actionLog.length > 25) _actionLog.removeRange(25, _actionLog.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final filtered = filterSandboxActions(
      allSpecs: kitActions.specs,
      registeredIds: shellActions.registeredIds,
      category: _categoryFilter,
      query: _filterCtrl.text,
    );
    final packs = shellScriptManager.discoveredPacks();

    return KitSettingsSection(
      title: zh ? '动作沙箱调试台' : 'ACTION SANDBOX CONSOLE',
      note: zh
          ? '筛选并执行任意系统动作、面板切换或脚本动作，验证 script 权限检查与结构化返回结果。'
          : 'Inspect and dispatch registered actions, JSON params, targets, and script sandbox permission checks.',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _filterCtrl,
                      autofocus: false,
                      maxLength: 50,
                      hint: zh ? '搜索动作 ID 或名称' : 'Search actions...',
                      onSubmitted: () => setState(() {}),
                    ),
                  ),
                  KitSettingsChip(
                    label: zh ? '全部分类' : 'All',
                    selected: _categoryFilter == null,
                    onTap: () => setState(() => _categoryFilter = null),
                  ),
                  for (final cat in KitActionCategory.values)
                    KitSettingsChip(
                      label: cat.name,
                      selected: _categoryFilter == cat,
                      onTap: () => setState(() => _categoryFilter = cat),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final s in filtered.specs.take(24))
                    KitSettingsChip(
                      label: '${s.label(chinese: zh)} (${s.id})',
                      selected: _actionIdCtrl.text.trim() == s.id,
                      onTap: () => setState(() => _actionIdCtrl.text = s.id),
                    ),
                  for (final id in filtered.extraIds.take(16))
                    KitSettingsChip(
                      label: id,
                      selected: _actionIdCtrl.text.trim() == id,
                      onTap: () => setState(() => _actionIdCtrl.text = id),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              KitSettingsSegmentedRow<ShellActionCaller>(
                label: zh ? '调用身份 (Caller)' : 'Caller Mode',
                value: _callerMode,
                options: <KitSegmentOption<ShellActionCaller>>[
                  KitSegmentOption<ShellActionCaller>(
                    value: ShellActionCaller.ui,
                    label: zh ? 'UI 主控身份' : 'UI Caller',
                  ),
                  KitSegmentOption<ShellActionCaller>(
                    value: ShellActionCaller.script,
                    label: zh ? '脚本沙箱 (Script)' : 'Script Sandbox',
                  ),
                ],
                onChanged: (next) => setState(() => _callerMode = next),
              ),
              if (_callerMode == ShellActionCaller.script) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    KitSettingsChip(
                      label: zh ? '仅预检权限 (Dry-Run)' : 'Dry-Run Permission Check',
                      icon: Icons.verified_user_outlined,
                      selected: _scriptDryRunOnly,
                      onTap: () =>
                          setState(() => _scriptDryRunOnly = !_scriptDryRunOnly),
                    ),
                    KitSettingsChip(
                      label: zh ? '无额外权限 (默认安全集)' : 'Zero Perms (Safe Default)',
                      selected: _sandboxPackId == null,
                      onTap: () => setState(() => _sandboxPackId = null),
                    ),
                    for (final p in packs)
                      KitSettingsChip(
                        label: '${p.id} (${p.permissions.length})',
                        selected: _sandboxPackId == p.id,
                        onTap: () => setState(() => _sandboxPackId = p.id),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  SizedBox(
                    width: 220,
                    child: KitSettingsTextField(
                      controller: _actionIdCtrl,
                      autofocus: false,
                      maxLength: 80,
                      hint: 'Action ID (e.g. panel.control_center)',
                      onSubmitted: () => _runSandboxAction(zh),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: KitSettingsTextField(
                      controller: _outputCtrl,
                      autofocus: false,
                      maxLength: 40,
                      hint: 'target.outputName',
                      onSubmitted: () {},
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: KitSettingsTextField(
                      controller: _surfaceCtrl,
                      autofocus: false,
                      maxLength: 60,
                      hint: 'target.surfaceId',
                      onSubmitted: () {},
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colors.textPrimary.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.07 : 0.04,
                  ),
                  borderRadius: BorderRadius.circular(style.corner(8)),
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.12),
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    controller: _paramsCtrl,
                    maxLines: 3,
                    minLines: 2,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: theme.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: zh
                          ? '可选 JSON 参数，例如 {"delta": 5}'
                          : 'Optional JSON params, e.g. {"delta": 5}',
                      hintStyle: KitSettingsType.note(context),
                    ),
                  ),
                ),
              ),
              if (_sandboxError != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _sandboxError!,
                  style: KitSettingsType.note(
                    context,
                    color: const Color(0xffff453a),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '执行动作' : 'Run Action',
                    icon: Icons.play_arrow_rounded,
                    primary: true,
                    onTap: () => _runSandboxAction(zh),
                  ),
                  const Spacer(),
                  if (_actionLog.isNotEmpty)
                    KitSettingsButton(
                      label: zh ? '清空日志' : 'Clear Log',
                      onTap: () => setState(() => _actionLog.clear()),
                    ),
                ],
              ),
              if (_actionLog.isNotEmpty) _buildLogList(theme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLogList(ShellThemeData theme) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 190),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final item in _actionLog)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.colors.textPrimary.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _statusColor(item.status, theme)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '[${item.timestamp}] [${item.status.name}] '
                    '${item.callerLabel} -> ${item.actionId}'
                    '${item.message.isNotEmpty ? ' | ${item.message}' : ''}'
                    '${item.dataJson != null ? '\n${item.dataJson}' : ''}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: _statusColor(item.status, theme),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Color _statusColor(ShellActionStatus s, ShellThemeData theme) => switch (s) {
    ShellActionStatus.ok => const Color(0xff30d158),
    ShellActionStatus.denied => const Color(0xffff9f0a),
    ShellActionStatus.error => const Color(0xffff453a),
    ShellActionStatus.unhandled => theme.colors.textSecondary,
  };
}
