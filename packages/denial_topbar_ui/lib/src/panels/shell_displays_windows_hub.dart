import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart' show KitStyle, kitHotCorners;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show displayLayoutProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_window_rules_store.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_toast_host.dart';
import '../surface/window_switcher_overlay.dart';
import 'shell_displays_color_tabs.dart';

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
    'windows',
    'switcher',
  ];

  static const List<({String id, String key})> _cornerActions =
      <({String id, String key})>[
        (id: '', key: 'Off'),
        (id: 'workspace.overview', key: 'Overview'),
        (id: 'omni_launcher.toggle', key: 'Launcher'),
        (id: 'panel.control_center', key: 'Control Center'),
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
    final active = kitSettingsActiveTab('shell.displays_windows');
    return active != null && _validTabs.contains(active) ? active : null;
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
    final activeCorners = kitHotCorners.value.values
        .where((v) => v != null && v.toString().isNotEmpty)
        .length;
    final rulesCount = shellWindowRulesStore.rules.length;
    final displayCount =
        ref.watch(displayLayoutProvider)?.outputs.where((o) => !o.inputOnly).length ??
        1;

    return KitSettingsHubDrilldown(
      hubTitle: kitTr(context, 'Displays & Windows'),
      activeSubId: _activeSub,
      onOpenSub: (id) => setState(() => _activeSub = id),
      onBackToRoot: () => setState(() => _activeSub = null),
      entries: <KitSettingsHubEntry>[
        KitSettingsHubEntry(
          id: 'layout',
          icon: Icons.monitor_rounded,
          title: kitTr(context, 'Displays'),
          summary:
              '${kitTr(context, 'Monitors')}: $displayCount  /  ${kitTr(context, 'Resolution')}, ${kitTr(context, 'Display Scale')}',
          builder: (_) => const ShellVisualDisplaysTab(),
        ),
        KitSettingsHubEntry(
          id: 'color',
          icon: Icons.tonality_rounded,
          title: '${kitTr(context, 'Color')} / ${kitTr(context, 'Gamma')}',
          summary:
              '${kitTr(context, 'Temperature')}, ${kitTr(context, 'Gamma')}, .cube LUT',
          builder: (_) => const ShellColorGradeTab(),
        ),
        KitSettingsHubEntry(
          id: 'corners',
          icon: Icons.crop_free_rounded,
          title: kitTr(context, 'Hot Corners'),
          summary: '${kitTr(context, 'Active')}: $activeCorners / 4',
          builder: _buildHotCornersTab,
        ),
        KitSettingsHubEntry(
          id: 'windows',
          icon: Icons.web_asset_rounded,
          title: kitTr(context, 'Window Rules'),
          summary: '${kitTr(context, 'Rules')}: $rulesCount',
          builder: _buildWindowRulesTab,
        ),
        KitSettingsHubEntry(
          id: 'switcher',
          icon: Icons.view_carousel_outlined,
          title: kitTr(context, 'Switcher'),
          summary: 'Alt+Tab / ${kitTr(context, 'Preview')}',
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
      ],
    );
  }

  Widget _buildWindowRulesTab(BuildContext context) {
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
            title: '${kitTr(context, 'Window Rules')}: ${kitTr(context, 'Empty')}',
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
