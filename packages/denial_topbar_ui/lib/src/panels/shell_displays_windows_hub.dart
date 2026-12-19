import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_stage_manager_prefs.dart';
import 'package:denial_design/kit_style.dart' show KitStyle, kitHotCorners;
import 'package:denial_flutter_sdk/models.dart'
    show DisplayLayout, DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show displayLayoutProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/shell_window_rules_store.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../desktop/desktop_icons_prefs.dart' show effectiveDesktopIconsEnabled;
import '../surface/desktop_reveal_controller.dart';
import '../surface/shell_toast_host.dart';
import '../surface/window_switcher_overlay.dart';
import 'desktop_icons_settings_section.dart';
import 'shell_displays_color_tabs.dart';
import 'shell_stage_manager_tab.dart';

/// Canonical Hub 5 (`shell.displays_windows`): DMS-style drill-down hub for
/// Visual Multi-Monitor Arrangement, Color Grading & Gamma, Visual 4-Corner
/// Hot Corners, Window Rules (with Calico-style open-window/app chips + Undo
/// Toast), and Alt-Tab Window Switcher.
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
    'layout',
    'color',
    'corners',
    'desktop_icons',
    'stage',
    'windows',
    'switcher',
  ];

  static const List<({String id, String key})> _cornerActions =
      <({String id, String key})>[
        (id: '', key: 'Off'),
        (id: 'workspace.overview', key: 'Overview'),
        (id: 'omni_launcher.toggle', key: 'Launcher'),
        (id: 'launchpad.toggle', key: 'Launchpad'),
        (id: 'panel.control_center', key: 'Control Center'),
        (id: 'panel.notifications', key: 'Notifications'),
        (id: 'desktop.reveal', key: 'Show Desktop'),
        (id: 'stage_manager.toggle', key: 'Stage Manager'),
        (id: 'system.lock', key: 'Lock Screen'),
      ];

  late String? _activeSub = _initialTab();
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

  static String? _initialTab() {
    final active = kitSettingsActiveTab('desktop');
    return active != null && _validTabs.contains(active) ? active : null;
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitHotCorners.addListener(_changed);
    kitClickWallpaperRevealDesktop.addListener(_changed);
    kitStageManagerEnabled.addListener(_changed);
    kitStageManagerSource.addListener(_changed);
    shellWindowRulesStore.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitHotCorners.removeListener(_changed);
    kitClickWallpaperRevealDesktop.removeListener(_changed);
    kitStageManagerEnabled.removeListener(_changed);
    kitStageManagerSource.removeListener(_changed);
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
        route.pageId != 'desktop' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (mounted) {
      setState(() {
        _activeSub =
            route.tabId != null && _validTabs.contains(route.tabId)
                ? route.tabId
                : null;
      });
    }
  }

  void _setCornerAction(BuildContext context, String corner, String actionId) {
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
        title: '${kitTr(context, 'Hot Corners')}: ${kitTr(context, 'Off')}',
        icon: 'corners',
        actionLabel: kitTr(context, 'Undo'),
        onAction: () => kitHotCorners.value = prev,
      );
    }
  }

  void _addWindowRule(BuildContext context) {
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
        title: kitTr(context, 'Failed'),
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
      title: '${kitTr(context, 'Window Rules')}: $id',
      tone: 'success',
      actionLabel: kitTr(context, 'Undo'),
      onAction: () => shellWindowRulesStore.save(prev),
    );
  }

  void _removeWindowRule(BuildContext context, int index) {
    final prev = List<ShellWindowRuleEntry>.of(shellWindowRulesStore.rules);
    final removed = prev[index];
    final next = List<ShellWindowRuleEntry>.of(prev)..removeAt(index);
    if (!shellWindowRulesStore.save(next)) {
      shellToastStore.show(
        title: kitTr(context, 'Failed'),
        tone: 'error',
        icon: 'exclamationmark.triangle',
      );
      return;
    }
    shellToastStore.show(
      title: '${kitTr(context, 'Remove')}: ${removed.appId}',
      actionLabel: kitTr(context, 'Undo'),
      onAction: () => shellWindowRulesStore.save(prev),
    );
  }

  String _actionLabel(BuildContext context, String actionId) {
    for (final spec in _cornerActions) {
      if (spec.id == actionId) return kitTr(context, spec.key);
    }
    return kitTr(context, 'Off');
  }

  @override
  Widget build(BuildContext context) {
    const cornerKeys = <String>[
      'topLeft',
      'topRight',
      'bottomLeft',
      'bottomRight',
    ];
    final hotMap = kitHotCorners.value;
    final activeCorners = cornerKeys
        .where((k) {
          final v = hotMap[k];
          return v is String && v.trim().isNotEmpty;
        })
        .length;
    final rulesCount = shellWindowRulesStore.rules.length;
    final displayCount =
        ref.watch(displayLayoutProvider)?.outputs.where((o) => !o.inputOnly).length ??
        1;

    final zh = kitIsChinese(context);
    final layout = ref.watch(displayLayoutProvider);
    return KitSettingsHubDrilldown(
      hubTitle: zh ? '桌面与窗口' : 'Desktop & Windows',
      rootTitle: zh ? '更多窗口设置' : 'More Window Settings',
      hero: layout == null
          ? null
          : _MonitorTopologyHero(
              layout: layout,
              label: zh ? '显示器排布' : 'Display Arrangement',
              emptyLabel: zh ? '暂无已连接的显示器' : 'No connected displays',
              onTap: () => setState(() => _activeSub = 'layout'),
            ),
      activeSubId: _activeSub,
      onOpenSub: (id) => setState(() => _activeSub = id),
      onBackToRoot: () => setState(() => _activeSub = null),
      entries: <KitSettingsHubEntry>[
        KitSettingsHubEntry(
          id: 'layout',
          icon: Icons.monitor_rounded,
          title: zh ? '显示器' : 'Displays',
          summary: zh
              ? '显示器数量: $displayCount  /  分辨率、缩放比例'
              : 'Monitors: $displayCount  /  Resolution, Display Scale',
          builder: (_) => const ShellVisualDisplaysTab(),
        ),
        KitSettingsHubEntry(
          id: 'color',
          icon: Icons.tonality_rounded,
          title: zh ? '色彩与伽马' : 'Color & Gamma',
          summary: zh
              ? '色温、伽马、.cube 色彩配置'
              : 'Temperature, Gamma, .cube LUT',
          builder: (_) => const ShellColorGradeTab(),
        ),
        KitSettingsHubEntry(
          id: 'corners',
          icon: Icons.crop_free_rounded,
          title: zh ? '触发角与壁纸交互' : 'Hot Corners & Desktop Click',
          summary: zh
              ? '触发角: $activeCorners / 4  /  点壁纸显示桌面'
              : 'Corners: $activeCorners / 4  /  Click Wallpaper to Reveal',
          builder: _buildHotCornersTab,
        ),
        KitSettingsHubEntry(
          id: 'desktop_icons',
          icon: Icons.apps_rounded,
          title: zh ? '桌面文件图标' : 'Desktop File Icons',
          summary: effectiveDesktopIconsEnabled(kitPreset.value)
              ? (zh
                    ? '已开启 / 排列方向、图标尺寸、叠放与系统图标'
                    : 'On / Flow, Size, Stacks & System Icons')
              : (zh ? '已关闭' : 'Off'),
          builder: (_) => const ShellDesktopIconsTab(),
        ),
        KitSettingsHubEntry(
          id: 'stage',
          icon: Icons.view_sidebar_rounded,
          title: zh ? '台前调度' : 'Stage Manager',
          summary: kitStageManagerEnabled.value &&
                  kitStageManagerSource.value != StageManagerSourceMode.off
              ? (zh
                    ? '已开启 / 3D 叠牌与多应用工作组'
                    : 'On / 3D Piles & Multi-App Groups')
              : (zh ? '已关闭 (默认)' : 'Off (Default)'),
          builder: (_) => const ShellStageManagerTab(),
        ),
        KitSettingsHubEntry(
          id: 'windows',
          icon: Icons.web_asset_rounded,
          title: kitTr(context, 'Window Rules'),
          summary: zh ? '规则数: $rulesCount' : 'Rules: $rulesCount',
          builder: _buildWindowRulesTab,
        ),
        KitSettingsHubEntry(
          id: 'switcher',
          icon: Icons.view_carousel_outlined,
          title: kitTr(context, 'Switcher'),
          summary: zh ? 'Alt+Tab / 预览' : 'Alt+Tab / Preview',
          builder: _buildSwitcherTab,
        ),
      ],
    );
  }

  Widget _buildHotCornersTab(BuildContext context) {
    final hot = kitHotCorners.value;
    final activeAction = hot[_selectedCorner]?.toString() ?? '';
    final cornerName = switch (_selectedCorner) {
      'topLeft' => kitTr(context, 'Top Left'),
      'topRight' => kitTr(context, 'Top Right'),
      'bottomLeft' => kitTr(context, 'Bottom Left'),
      _ => kitTr(context, 'Bottom Right'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: kitTr(context, 'Hot Corners'),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: _VisualHotCornerDiagram(
                hotCorners: hot,
                selectedCorner: _selectedCorner,
                labelOf: (action) => _actionLabel(context, action),
                onSelectCorner: (c) => setState(() => _selectedCorner = c),
              ),
            ),
            KitSettingsSegmentedRow<String>(
              label: cornerName,
              value: _cornerActions.any((s) => s.id == activeAction)
                  ? activeAction
                  : '',
              options: <KitSegmentOption<String>>[
                for (final spec in _cornerActions)
                  KitSegmentOption<String>(
                    value: spec.id,
                    label: kitTr(context, spec.key),
                  ),
              ],
              onChanged: (val) =>
                  _setCornerAction(context, _selectedCorner, val),
            ),
          ],
        ),
        KitSettingsSection(
          title: kitIsChinese(context)
              ? '点按壁纸以显示桌面'
              : 'Click Wallpaper to Reveal Desktop',
          note: kitIsChinese(context)
              ? '点击空白壁纸一键收起当前显示器所有窗口，再次点击空白壁纸恢复原状（桌面小组件与编辑模式不受影响）。'
              : 'Click empty wallpaper to hide visible windows on the active display; click again to restore them.',
          children: <Widget>[
            KitSettingsSegmentedRow<String>(
              label: kitIsChinese(context) ? '触发方式' : 'Trigger',
              value: kitClickWallpaperRevealDesktop.value,
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: DesktopRevealMode.singleClick,
                  label: kitIsChinese(context) ? '单击壁纸' : 'Single Click',
                ),
                KitSegmentOption<String>(
                  value: DesktopRevealMode.doubleClick,
                  label: kitIsChinese(context) ? '双击壁纸' : 'Double Click',
                ),
                KitSegmentOption<String>(
                  value: DesktopRevealMode.off,
                  label: kitIsChinese(context) ? '关闭' : 'Off',
                ),
              ],
              onChanged: setKitClickWallpaperRevealDesktop,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWindowRulesTab(BuildContext context) {
    final zh = kitIsChinese(context);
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
          title: kitTr(context, 'Window Rules'),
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
                label: kitTr(context, 'Window Mode'),
                value: _pickedFloating,
                options: <KitSegmentOption<bool>>[
                  KitSegmentOption<bool>(
                    value: true,
                    label: kitTr(context, 'Floating'),
                  ),
                  KitSegmentOption<bool>(
                    value: false,
                    label: kitTr(context, 'Tiled'),
                  ),
                ],
                onChanged: (v) => setState(() => _pickedFloating = v),
              ),
              KitSettingsSegmentedRow<int>(
                label: kitTr(context, 'Target Workspace'),
                value: _pickedWorkspace,
                options: <KitSegmentOption<int>>[
                  KitSegmentOption<int>(
                    value: 0,
                    label: kitTr(context, 'Auto'),
                  ),
                  for (var ws = 1; ws <= 5; ws++)
                    KitSegmentOption<int>(value: ws, label: '$ws'),
                ],
                onChanged: (v) => setState(() => _pickedWorkspace = v),
              ),
              KitSettingsAdvancedSection(
                title: kitTr(context, 'Advanced'),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _titleCtrl,
                            hint: kitTr(context, 'Window Title'),
                            autofocus: false,
                            maxLength: 80,
                            onSubmitted: () {},
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _outputCtrl,
                            hint: kitTr(context, 'Monitor'),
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
                            hint: '${kitTr(context, 'Width')} (px)',
                            autofocus: false,
                            maxLength: 8,
                            onSubmitted: () {},
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: KitSettingsTextField(
                            controller: _heightCtrl,
                            hint: '${kitTr(context, 'Height')} (px)',
                            autofocus: false,
                            maxLength: 8,
                            onSubmitted: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                  KitSettingsToggle(
                    label: kitTr(context, 'Move to Workspace'),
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
                      label: '${kitTr(context, 'Add')} ($_pickedAppId)',
                      icon: Icons.add_rounded,
                      primary: true,
                      onTap: () => _addWindowRule(context),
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
            title: zh ? '还没有窗口规则' : 'No window rules yet',
            description: zh
                ? '选中上方已安装应用或打开中的窗口，指定浮动 / 平铺与目标工作区后添加。'
                : 'Pick an installed app or open window above, choose floating or tiled and a target workspace, then add.',
            compact: true,
          )
        else
          KitSettingsSection(
            title: '${kitTr(context, 'Rules')} (${rules.length})',
            children: <Widget>[
              for (var i = 0; i < rules.length; i++)
                KitSettingsRow(
                  label: rules[i].appId,
                  note: <String>[
                    if (rules[i].floating) kitTr(context, 'Floating'),
                    if (!rules[i].floating) kitTr(context, 'Tiled'),
                    if (rules[i].workspace != null)
                      '${kitTr(context, 'Workspace')} ${rules[i].workspace}',
                    if (rules[i].output != null && rules[i].output!.isNotEmpty)
                      rules[i].output!,
                  ].join(' / '),
                  trailing: KitSettingsButton(
                    label: kitTr(context, 'Remove'),
                    icon: Icons.delete_outline_rounded,
                    onTap: () => _removeWindowRule(context, i),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSwitcherTab(BuildContext context) {
    return KitSettingsSection(
      title: kitTr(context, 'Switcher'),
      children: <Widget>[
        KitSettingsRow(
          label: kitTr(context, 'Preview'),
          note: 'Tab / Arrows / Enter / Esc',
          trailing: KitSettingsButton(
            label: kitTr(context, 'Preview'),
            primary: true,
            onTap: () {
              final windows = ref
                  .read(shellControllerProvider)
                  .openAppWindows
                  .where((w) => w.isUserApp)
                  .toList(growable: false);
              if (windows.isEmpty) {
                shellToastStore.show(
                  title: kitTr(context, 'No Open Applications'),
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

/// Live miniature of the actual monitor topology: each output drawn to scale
/// at its real logical position, the primary marked, and a tap opens the
/// arrangement tab.
class _MonitorTopologyHero extends StatelessWidget {
  const _MonitorTopologyHero({
    required this.layout,
    required this.label,
    required this.emptyLabel,
    required this.onTap,
  });

  final DisplayLayout layout;
  final String label;
  final String emptyLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final p = KitSettingsThemePalette.of(context);
    final accent = style.accent(theme);
    final outputs = layout.outputs
        .where((o) => !o.inputOnly)
        .toList(growable: false);
    if (outputs.isEmpty) {
      return KitSettingsSection(
        title: label,
        children: <Widget>[
          KitSettingsRow(
            label: emptyLabel,
            leading: Icon(
              Icons.monitor_rounded,
              size: 16,
              color: p.textSecondary,
            ),
            trailing: const SizedBox.shrink(),
          ),
        ],
      );
    }
    var minX = outputs.first.logicalRect.left;
    var minY = outputs.first.logicalRect.top;
    var maxX = outputs.first.logicalRect.right;
    var maxY = outputs.first.logicalRect.bottom;
    for (final o in outputs) {
      if (o.logicalRect.left < minX) minX = o.logicalRect.left;
      if (o.logicalRect.top < minY) minY = o.logicalRect.top;
      if (o.logicalRect.right > maxX) maxX = o.logicalRect.right;
      if (o.logicalRect.bottom > maxY) maxY = o.logicalRect.bottom;
    }
    final spanW = (maxX - minX).clamp(1.0, double.infinity);
    final spanH = (maxY - minY).clamp(1.0, double.infinity);

    return KitSettingsSection(
      title: label,
      note: outputs.length > 1
          ? (kitIsChinese(context)
                ? '点按打开排布页，可拖动屏幕位置与分辨率。'
                : 'Tap to open arrangement and drag positions or resolutions.')
          : null,
      children: <Widget>[
        Pressable(
          onTap: onTap,
          scale: 0.995,
          wash: true,
          semanticLabel: label,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: SizedBox(
              height: 132,
              child: LayoutBuilder(
                builder: (context, box) {
                  final scale = (box.maxWidth / spanW) < (132 / spanH)
                      ? box.maxWidth / spanW
                      : 132 / spanH;
                  final offX = (box.maxWidth - spanW * scale) / 2;
                  final offY = (132 - spanH * scale) / 2;
                  return Stack(
                    children: <Widget>[
                      for (final o in outputs)
                        Positioned(
                          left: offX + (o.logicalRect.left - minX) * scale,
                          top: offY + (o.logicalRect.top - minY) * scale,
                          width: (o.logicalRect.width * scale).clamp(
                            54.0,
                            double.infinity,
                          ),
                          height: (o.logicalRect.height * scale).clamp(
                            36.0,
                            double.infinity,
                          ),
                          child: _MonitorTile(
                            output: o,
                            primary: o.monitorId == layout.systemBarMonitorId,
                            accent: accent,
                            ink: theme.colors.textPrimary,
                            hairline: theme.colors.hairline,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MonitorTile extends StatelessWidget {
  const _MonitorTile({
    required this.output,
    required this.primary,
    required this.accent,
    required this.ink,
    required this.hairline,
  });

  final DisplayOutput output;
  final bool primary;
  final Color accent;
  final Color ink;
  final Color hairline;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: primary ? accent.withValues(alpha: 0.16) : ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(style.corner(7)),
        border: Border.all(
          color: primary ? accent.withValues(alpha: 0.55) : hairline,
          width: primary ? 1.2 : 0.9,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            output.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitSettingsType.caption(
              context,
              color: primary ? accent : ink,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 1),
          Text(
            '${output.pixelSize.width.round()}x${output.pixelSize.height.round()}'
            '  ${output.scale.toStringAsFixed(2)}x',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitSettingsType.caption(context),
          ),
        ],
      ),
    );
  }
}
