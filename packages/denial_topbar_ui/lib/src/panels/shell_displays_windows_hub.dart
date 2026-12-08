import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart' show KitStyle, kitHotCorners;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_window_rules_store.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_toast_host.dart';
import '../surface/window_switcher_overlay.dart';
import 'shell_displays_color_tabs.dart';

/// Canonical Hub 5 (`shell.displays_windows`): Displays, Window Rules (with
/// Calico-style open-window/app class chips + Undo Toast), Visual 4-Corner
/// Hot-Corner screen diagram, and Alt-Tab switcher.
class ShellDisplaysWindowsHubPage extends ConsumerStatefulWidget {
  const ShellDisplaysWindowsHubPage({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<ShellDisplaysWindowsHubPage> createState() =>
      _ShellDisplaysWindowsHubPageState();
}

class _ShellDisplaysWindowsHubPageState
    extends ConsumerState<ShellDisplaysWindowsHubPage> {
  static const List<String> _validTabs = <String>[
    'corners',
    'windows',
    'layout',
    'color',
    'switcher',
  ];

  static const List<({String id, String en, String zh})> _cornerActions =
      <({String id, String en, String zh})>[
        (id: '', en: 'Off', zh: '关闭'),
        (id: 'workspace.overview', en: 'Overview', zh: '工作区总览'),
        (id: 'omni_launcher.toggle', en: 'Launcher', zh: '启动器'),
        (id: 'panel.control_center', en: 'Control Center', zh: '控制中心'),
        (id: 'system.lock', en: 'Lock Screen', zh: '锁定屏幕'),
      ];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;
  String _selectedCorner = 'topLeft';
  String _pickedAppId = '';
  int _pickedWorkspace = 0; // 0 = follow current
  bool _pickedFloating = true;
  bool _pickedFollow = false;
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _outputCtrl = TextEditingController();
  final TextEditingController _widthCtrl = TextEditingController();
  final TextEditingController _heightCtrl = TextEditingController();

  static String _initialTab() {
    final active = kitSettingsActiveTab('shell.displays_windows');
    return active != null && _validTabs.contains(active) ? active : 'corners';
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitHotCorners.addListener(_changed);
    shellWindowRulesStore.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitHotCorners.removeListener(_changed);
    shellWindowRulesStore.removeListener(_changed);
    _titleCtrl.dispose();
    _outputCtrl.dispose();
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'shell.displays_windows' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  void _setCornerAction(String corner, String actionId, bool zh) {
    final prev = Map<String, Object?>.from(kitHotCorners.value);
    final next = Map<String, Object?>.from(prev);
    if (actionId.isEmpty) {
      next.remove(corner);
    } else {
      next[corner] = actionId;
    }
    kitHotCorners.value = next;
    if (actionId.isEmpty && prev.containsKey(corner)) {
      shellToastStore.show(
        title: zh ? '已关闭该屏幕热角' : 'Hot corner cleared',
        icon: 'corners',
        actionLabel: zh ? '撤销' : 'Undo',
        onAction: () => kitHotCorners.value = prev,
      );
    }
  }

  void _addWindowRule(bool zh) {
    final id = _pickedAppId.trim();
    if (id.isEmpty) return;
    final title = _titleCtrl.text.trim();
    final output = _outputCtrl.text.trim();
    final w = double.tryParse(_widthCtrl.text.trim());
    final h = double.tryParse(_heightCtrl.text.trim());
    final prev = List<ShellWindowRuleEntry>.of(shellWindowRulesStore.rules);
    final next = <ShellWindowRuleEntry>[
      ...prev,
      ShellWindowRuleEntry(
        appId: id,
        title: title.isEmpty ? null : title,
        output: output.isEmpty ? null : output,
        workspace: _pickedWorkspace >= 1 ? _pickedWorkspace : null,
        floating: _pickedFloating,
        follow: _pickedFollow,
        width: w != null && w >= 120 ? w : null,
        height: h != null && h >= 100 ? h : null,
      ),
    ];
    if (!shellWindowRulesStore.save(next)) {
      shellToastStore.show(
        title: zh ? '无法保存窗口规则' : 'Could not save window rule',
        tone: 'error',
        icon: 'exclamationmark.triangle',
      );
      return;
    }
    setState(() {
      _pickedAppId = '';
      _pickedWorkspace = 0;
      _pickedFollow = false;
      _titleCtrl.clear();
      _outputCtrl.clear();
      _widthCtrl.clear();
      _heightCtrl.clear();
    });
    shellToastStore.show(
      title: zh ? '已为 $id 添加规则' : 'Added window rule for $id',
      tone: 'success',
      actionLabel: zh ? '撤销' : 'Undo',
      onAction: () => shellWindowRulesStore.save(prev),
    );
  }

  void _removeWindowRule(int index, bool zh) {
    final prev = List<ShellWindowRuleEntry>.of(shellWindowRulesStore.rules);
    final removed = prev[index];
    final next = List<ShellWindowRuleEntry>.of(prev)..removeAt(index);
    if (!shellWindowRulesStore.save(next)) {
      shellToastStore.show(
        title: zh ? '删除规则失败' : 'Could not remove window rule',
        tone: 'error',
        icon: 'exclamationmark.triangle',
      );
      return;
    }
    shellToastStore.show(
      title: zh ? '已移除 ${removed.appId} 规则' : 'Removed rule for ${removed.appId}',
      actionLabel: zh ? '撤销' : 'Undo',
      onAction: () => shellWindowRulesStore.save(prev),
    );
  }

  String _actionLabel(String actionId, bool zh) {
    for (final spec in _cornerActions) {
      if (spec.id == actionId) return zh ? spec.zh : spec.en;
    }
    return zh ? '关闭' : 'Off';
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
          child: KitSettingsSubTabs<String>(
            active: _tab,
            onChanged: (next) => setState(() => _tab = next),
            tabs: <KitSettingsSubTab<String>>[
              KitSettingsSubTab<String>(
                id: 'corners',
                label: zh ? '屏幕热角' : 'Hot Corners',
              ),
              KitSettingsSubTab<String>(
                id: 'windows',
                label: zh ? '窗口规则' : 'Window Rules',
              ),
              KitSettingsSubTab<String>(
                id: 'layout',
                label: zh ? '显示器' : 'Displays',
              ),
              KitSettingsSubTab<String>(
                id: 'color',
                label: zh ? '色彩与 Gamma' : 'Color',
              ),
              KitSettingsSubTab<String>(
                id: 'switcher',
                label: zh ? '窗口切换' : 'Switcher',
              ),
            ],
          ),
        ),
        Expanded(
          child: KitSettingsScrollView(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 28),
            children: <Widget>[
              if (_tab == 'corners') _buildHotCornersTab(context, zh),
              if (_tab == 'windows') _buildWindowRulesTab(context, zh),
              if (_tab == 'layout') const ShellVisualDisplaysTab(),
              if (_tab == 'color') const ShellColorGradeTab(),
              if (_tab == 'switcher') _buildSwitcherTab(context, zh),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHotCornersTab(BuildContext context, bool zh) {
    final hot = kitHotCorners.value;
    final activeAction = hot[_selectedCorner]?.toString() ?? '';
    final cornerName = switch (_selectedCorner) {
      'topLeft' => zh ? '左上角' : 'Top Left',
      'topRight' => zh ? '右上角' : 'Top Right',
      'bottomLeft' => zh ? '左下角' : 'Bottom Left',
      _ => zh ? '右下角' : 'Bottom Right',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '点击屏幕任意角落进行配置' : 'Pick a Screen Corner',
          note: zh
              ? '将指针移到已启用的屏幕角落并稍作停留即可触发对应动作。'
              : 'Move the pointer into an active screen corner to trigger its action.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: _VisualHotCornerDiagram(
                hotCorners: hot,
                selectedCorner: _selectedCorner,
                labelOf: (action) => _actionLabel(action, zh),
                onSelectCorner: (c) => setState(() => _selectedCorner = c),
              ),
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '$cornerName动作' : '$cornerName Action',
              value: _cornerActions.any((s) => s.id == activeAction)
                  ? activeAction
                  : '',
              options: <KitSegmentOption<String>>[
                for (final spec in _cornerActions)
                  KitSegmentOption<String>(
                    value: spec.id,
                    label: zh ? spec.zh : spec.en,
                  ),
              ],
              onChanged: (val) => _setCornerAction(_selectedCorner, val, zh),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWindowRulesTab(BuildContext context, bool zh) {
    final rules = shellWindowRulesStore.rules;
    final openWindows = ref
        .watch(shellControllerProvider.select((s) => s.openAppWindows))
        .where((w) => w.isUserApp && w.appId.trim().isNotEmpty)
        .toList(growable: false);
    final seenOpen = <String>{};
    final openOptions = <KitAppClassOption>[
      for (final w in openWindows)
        if (seenOpen.add(w.appId.toLowerCase()))
          KitAppClassOption(
            appId: w.appId,
            label: w.title.trim().isNotEmpty ? w.title.trim() : w.appId,
            isOpenWindow: true,
          ),
    ];
    final apps = ref.watch(widget.services.applications);
    final appOptions = <KitAppClassOption>[
      for (final app in apps)
        if (app.appId.trim().isNotEmpty)
          KitAppClassOption(appId: app.appId, label: app.name),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '按应用记住窗口状态' : 'Remember Window Placement',
          note: zh
              ? '点选当前打开的窗口或搜索应用，指定它默认浮动或固定在某个工作区。'
              : 'Pick an open window or installed app to float it or send it to a workspace automatically.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: KitAppClassPicker(
                openWindows: openOptions,
                installedApps: appOptions,
                selectedAppId: _pickedAppId,
                onSelected: (opt) => setState(() => _pickedAppId = opt.appId),
              ),
            ),
            if (_pickedAppId.isNotEmpty) ...<Widget>[
              KitSettingsSegmentedRow<bool>(
                label: zh ? '窗口形态' : 'Window Mode',
                value: _pickedFloating,
                options: <KitSegmentOption<bool>>[
                  KitSegmentOption<bool>(
                    value: true,
                    label: zh ? '浮动窗口' : 'Floating',
                  ),
                  KitSegmentOption<bool>(
                    value: false,
                    label: zh ? '跟随平铺' : 'Tiled',
                  ),
                ],
                onChanged: (v) => setState(() => _pickedFloating = v),
              ),
              KitSettingsSegmentedRow<int>(
                label: zh ? '目标工作区' : 'Target Workspace',
                value: _pickedWorkspace,
                options: <KitSegmentOption<int>>[
                  KitSegmentOption<int>(value: 0, label: zh ? '当前' : 'Any'),
                  for (var ws = 1; ws <= 5; ws++)
                    KitSegmentOption<int>(value: ws, label: '$ws'),
                ],
                onChanged: (v) => setState(() => _pickedWorkspace = v),
              ),
              KitSettingsAdvancedSection(
                title: zh ? '更多匹配与尺寸选项（标题、屏幕、宽高）' : 'Advanced Matching & Geometry',
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _titleCtrl,
                            hint: zh ? '标题关键字（可选）' : 'Title filter (optional)',
                            autofocus: false,
                            maxLength: 80,
                            onSubmitted: () {},
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _outputCtrl,
                            hint: zh ? '指定显示器（如 eDP-2）' : 'Output (e.g. eDP-2)',
                            autofocus: false,
                            maxLength: 40,
                            onSubmitted: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _widthCtrl,
                            hint: zh ? '默认宽度 px' : 'Width px',
                            autofocus: false,
                            maxLength: 8,
                            onSubmitted: () {},
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _heightCtrl,
                            hint: zh ? '默认高度 px' : 'Height px',
                            autofocus: false,
                            maxLength: 8,
                            onSubmitted: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                  KitSettingsToggle(
                    label: zh ? '打开后自动切到该工作区' : 'Follow window to workspace',
                    value: _pickedFollow,
                    onChanged: (v) => setState(() => _pickedFollow = v),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: zh ? '添加规则 ($_pickedAppId)' : 'Add Rule ($_pickedAppId)',
                      icon: Icons.add_rounded,
                      primary: true,
                      onTap: () => _addWindowRule(zh),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        if (rules.isEmpty)
          KitEmptyState(
            icon: Icons.web_asset_rounded,
            title: zh ? '还没有自定义窗口规则' : 'No custom window rules yet',
            description: zh
                ? '在上方点选任意应用筹码，即可让它在每次打开时自动浮动或进入指定工作区。'
                : 'Select any app chip above to automatically float it or assign a workspace on launch.',
            compact: true,
          )
        else
          KitSettingsSection(
            title: zh ? '已生效规则 (${rules.length})' : 'Active Rules (${rules.length})',
            children: <Widget>[
              for (var i = 0; i < rules.length; i++)
                KitSettingsRow(
                  label: rules[i].appId,
                  note: <String>[
                    if (rules[i].floating) (zh ? '浮动窗口' : 'Floating'),
                    if (!rules[i].floating) (zh ? '平铺窗口' : 'Tiled'),
                    if (rules[i].workspace != null)
                      (zh
                          ? '工作区 ${rules[i].workspace}'
                          : 'Workspace ${rules[i].workspace}'),
                    if (rules[i].output != null && rules[i].output!.isNotEmpty)
                      rules[i].output!,
                  ].join(' / '),
                  trailing: KitSettingsButton(
                    label: zh ? '移除' : 'Remove',
                    icon: Icons.delete_outline_rounded,
                    onTap: () => _removeWindowRule(i, zh),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSwitcherTab(BuildContext context, bool zh) {
    return KitSettingsSection(
      title: zh ? '玻璃窗口切换器' : 'Glass Window Switcher',
      note: zh
          ? '支持快捷轮换当前打开的应用窗口；与系统内置切换器相互独立，建议绑定独立热键。'
          : 'Cycles open application windows in a glass overlay; runs alongside the built-in switcher.',
      children: <Widget>[
        KitSettingsRow(
          label: zh ? '立即预览窗口切换器' : 'Preview Window Switcher',
          note: zh
              ? '使用 Tab / 方向键切换，Enter 确认，Esc 取消'
              : 'Use Tab or arrows to select, Enter to focus, Esc to dismiss',
          trailing: KitSettingsButton(
            label: zh ? '打开预览' : 'Preview',
            primary: true,
            onTap: () {
              final windows = ref
                  .read(shellControllerProvider)
                  .openAppWindows
                  .where((w) => w.isUserApp)
                  .toList(growable: false);
              if (windows.isEmpty) {
                shellToastStore.show(
                  title: zh ? '当前没有可切换的应用窗口' : 'No open application windows',
                );
                return;
              }
              closeKitSettings();
              shellWindowSwitcher.step(1);
            },
          ),
        ),
      ],
    );
  }
}

class _VisualHotCornerDiagram extends StatelessWidget {
  const _VisualHotCornerDiagram({
    required this.hotCorners,
    required this.selectedCorner,
    required this.labelOf,
    required this.onSelectCorner,
  });

  final Map<String, Object?> hotCorners;
  final String selectedCorner;
  final String Function(String actionId) labelOf;
  final ValueChanged<String> onSelectCorner;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget cornerPill(String key, Alignment align) {
      final actionId = hotCorners[key]?.toString() ?? '';
      final active = actionId.isNotEmpty;
      final selected = selectedCorner == key;
      return Align(
        alignment: align,
        child: Pressable(
          onTap: () => onSelectCorner(key),
          scale: 0.96,
          semanticLabel: '$key: ${labelOf(actionId)}',
          semanticSelected: selected,
          shape: BorderRadius.circular(style.corner(8)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? accent
                  : active
                  ? accent.withValues(alpha: 0.16)
                  : ink.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(style.corner(8)),
              border: Border.all(
                color: selected
                    ? accent
                    : active
                    ? accent.withValues(alpha: 0.45)
                    : theme.colors.hairlineSoft,
                width: selected ? 1.2 : 0.8,
              ),
            ),
            child: Text(
              labelOf(actionId),
              style: KitSettingsType.caption(
                context,
                color: selected
                    ? style.onAccent(theme)
                    : active
                    ? accent
                    : theme.colors.textSecondary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(style.corner(12)),
              border: Border.all(color: theme.colors.hairline, width: 1),
            ),
            child: Stack(
              children: <Widget>[
                Center(
                  child: Icon(
                    Icons.desktop_windows_rounded,
                    size: 28,
                    color: ink.withValues(alpha: 0.14),
                  ),
                ),
                cornerPill('topLeft', Alignment.topLeft),
                cornerPill('topRight', Alignment.topRight),
                cornerPill('bottomLeft', Alignment.bottomLeft),
                cornerPill('bottomRight', Alignment.bottomRight),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
