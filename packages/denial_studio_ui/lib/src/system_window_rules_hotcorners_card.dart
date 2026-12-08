import 'dart:async';

import 'package:denial_design/kit_controls.dart'
    show KitSegmentOption, KitTextField;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart' show kitHotCorners;
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_window_rules_store.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Canonical hot-corner action options offered in Settings. Every non-empty
/// value maps to a registered [kitActions] handler.
const List<({String id, String en, String zh})> kHotCornerActionSpecs =
    <({String id, String en, String zh})>[
      (id: '', en: 'Off', zh: '无'),
      (id: 'workspace.overview', en: 'Overview', zh: '总览'),
      (id: 'omni_launcher.toggle', en: 'Launcher', zh: '启动器'),
      (id: 'panel.control_center', en: 'Control', zh: '控制中心'),
      (id: 'system.lock', en: 'Lock', zh: '锁屏'),
    ];

/// Settings sections for persistent [ShellWindowRules] (`denial_window_rules.json`)
/// and interactive 4-corner hot-corners (`kitHotCorners`).
class SystemWindowRulesAndHotCornersSections extends StatefulWidget {
  const SystemWindowRulesAndHotCornersSections({super.key});

  @override
  State<SystemWindowRulesAndHotCornersSections> createState() =>
      _SystemWindowRulesAndHotCornersSectionsState();
}

class _SystemWindowRulesAndHotCornersSectionsState
    extends State<SystemWindowRulesAndHotCornersSections> {
  final TextEditingController _appIdCtrl = TextEditingController();
  final TextEditingController _wsCtrl = TextEditingController();
  bool _newFloating = true;

  @override
  void initState() {
    super.initState();
    shellWindowRulesStore.addListener(_changed);
    kitHotCorners.addListener(_changed);
    kitLocaleOverride.addListener(_changed);
  }

  @override
  void dispose() {
    shellWindowRulesStore.removeListener(_changed);
    kitHotCorners.removeListener(_changed);
    kitLocaleOverride.removeListener(_changed);
    _appIdCtrl.dispose();
    _wsCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _notifySaveError(bool zh) {
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'toast.show',
          params: <String, Object?>{
            'title': zh ? '无法保存窗口规则' : 'Could not save window rules',
            'body': zh
                ? '请检查配置目录写入权限后重试。'
                : 'Check write permissions for the config directory and try again.',
            'tone': 'error',
            'icon': 'exclamationmark.triangle',
          },
        ),
      ),
    );
  }

  void _addRule(bool zh) {
    final appId = _appIdCtrl.text.trim();
    if (appId.isEmpty) return;
    final ws = int.tryParse(_wsCtrl.text.trim());
    final next = <ShellWindowRuleEntry>[
      ...shellWindowRulesStore.rules,
      ShellWindowRuleEntry(
        appId: appId,
        workspace: ws != null && ws >= 1 ? ws : null,
        floating: _newFloating,
      ),
    ];
    if (!shellWindowRulesStore.save(next)) {
      _notifySaveError(zh);
      return;
    }
    _appIdCtrl.clear();
    _wsCtrl.clear();
  }

  void _removeRule(int index, bool zh) {
    final next = List<ShellWindowRuleEntry>.of(shellWindowRulesStore.rules)
      ..removeAt(index);
    if (!shellWindowRulesStore.save(next)) {
      _notifySaveError(zh);
    }
  }

  void _setCornerAction(String corner, String actionId) {
    final next = Map<String, Object?>.from(kitHotCorners.value);
    if (actionId.isEmpty) {
      next.remove(corner);
    } else {
      next[corner] = actionId;
    }
    kitHotCorners.value = next;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final rules = shellWindowRulesStore.rules;
    final hot = kitHotCorners.value;
    final cornerOptions = <KitSegmentOption<String>>[
      for (final spec in kHotCornerActionSpecs)
        KitSegmentOption<String>(
          value: spec.id,
          label: zh ? spec.zh : spec.en,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: kitTr(context, 'Language'),
          note: zh
              ? '覆盖桌面外壳界面语言（内置 7 种语言并支持扩展注册更多语种），留空则跟随系统语言。'
              : 'Override shell UI language (7 built-in locales plus plugin-extensible tables); Auto follows system locale.',
          children: <Widget>[
            KitSettingsSegmentedRow<String>(
              label: kitTr(context, 'Language'),
              value: const <String>{'', 'en', 'zh', 'ja', 'ko', 'de', 'fr', 'es'}
                      .contains(kitLocaleOverride.value)
                  ? kitLocaleOverride.value
                  : '',
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: '',
                  label: kitTr(context, 'Auto'),
                ),
                const KitSegmentOption<String>(value: 'en', label: 'EN'),
                const KitSegmentOption<String>(value: 'zh', label: '中文'),
                const KitSegmentOption<String>(value: 'ja', label: '日本語'),
                const KitSegmentOption<String>(value: 'ko', label: '한국어'),
                const KitSegmentOption<String>(value: 'de', label: 'DE'),
                const KitSegmentOption<String>(value: 'fr', label: 'FR'),
                const KitSegmentOption<String>(value: 'es', label: 'ES'),
              ],
              onChanged: setKitLocaleOverride,
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '窗口规则 (ShellWindowRules)' : 'Window Rules (ShellWindowRules)',
          note: zh
              ? '按应用 appId 指定默认浮动或打开工作区，写入 denial_window_rules.json 并实时同步给合成器。'
              : 'Assign floating mode or target workspace by appId; persisted to denial_window_rules.json and applied live by the compositor.',
          trailing: KitSettingsButton(
            label: zh ? '重新加载' : 'Reload',
            icon: Icons.refresh_rounded,
            onTap: shellWindowRulesStore.reload,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: KitTextField(
                      controller: _appIdCtrl,
                      hintText: zh
                          ? '应用 ID（如 org.mozilla.firefox）'
                          : 'App ID (e.g. org.mozilla.firefox)',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: KitTextField(
                      controller: _wsCtrl,
                      hintText: zh ? '工作区' : 'WS',
                    ),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: _newFloating
                        ? (zh ? '浮动' : 'Float')
                        : (zh ? '平铺' : 'Tile'),
                    onTap: () => setState(() => _newFloating = !_newFloating),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '添加' : 'Add',
                    icon: Icons.add_rounded,
                    onTap: () => _addRule(zh),
                  ),
                ],
              ),
            ),
            if (rules.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                child: Text(
                  zh
                      ? '暂无自定义窗口规则，添加后将立即生效。'
                      : 'No custom window rules configured yet.',
                  style: KitSettingsType.note(context),
                ),
              )
            else
              for (var i = 0; i < rules.length; i++)
                KitSettingsRow(
                  label: rules[i].appId,
                  note: <String>[
                    if (rules[i].floating) (zh ? '浮动窗口' : 'Floating'),
                    if (rules[i].workspace != null)
                      (zh
                          ? '工作区 ${rules[i].workspace}'
                          : 'Workspace ${rules[i].workspace}'),
                    if (rules[i].output != null && rules[i].output!.isNotEmpty)
                      rules[i].output!,
                  ].join(' / '),
                  trailing: KitSettingsButton(
                    label: zh ? '删除' : 'Remove',
                    icon: Icons.delete_outline_rounded,
                    onTap: () => _removeRule(i, zh),
                  ),
                ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '屏幕四角热区' : 'Screen Hot Corners',
          note: zh
              ? '未配置热角时零输入区域占用；开启任意角落后指针停留即可触发对应动作并即时生效。'
              : 'Mounts zero input regions when unconfigured; hover dwell in any enabled corner triggers the bound action immediately.',
          children: <Widget>[
            for (final corner in <({String key, String en, String zhLabel})>[
              (key: 'topLeft', en: 'Top Left', zhLabel: '左上角'),
              (key: 'topRight', en: 'Top Right', zhLabel: '右上角'),
              (key: 'bottomLeft', en: 'Bottom Left', zhLabel: '左下角'),
              (key: 'bottomRight', en: 'Bottom Right', zhLabel: '右下角'),
            ])
              KitSettingsSegmentedRow<String>(
                label: zh ? corner.zhLabel : corner.en,
                value: cornerOptions.any(
                  (o) => o.value == (hot[corner.key]?.toString() ?? ''),
                )
                    ? (hot[corner.key]?.toString() ?? '')
                    : '',
                options: cornerOptions,
                onChanged: (val) => _setCornerAction(corner.key, val),
              ),
          ],
        ),
      ],
    );
  }
}
