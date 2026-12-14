import 'dart:io';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_dock_minimize_prefs.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellSurfaceInstanceConfig,
        ShellSurfaceInstanceKind,
        shellSurfaceInstances;
import 'package:denial_module_engine/kit_options_ui.dart'
    show KitMonitorOverridesEditor, KitPartGesturesEditor;
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_extras.dart';
import 'dock_extras_item.dart' show dockShortcutIcon;
import 'dock_file_picker.dart';
import 'dock_finder_icon.dart';
import 'dock_look.dart';
import 'dock_look_style.dart';
import 'dock_metrics.dart';
import 'dock_preferences.dart';
import 'dock_stack_view.dart' show stackFileColor, stackFileIcon;

part 'dock_behavior_page.dart';
part 'dock_behavior_sections.dart';
part 'dock_style_page.dart';
part 'dock_content_page.dart';
part 'dock_content_extras.dart';

/// The Dock's 3 sub-tabs inside the unified `shell.dock` hub (legacy page ids
/// `dock.behavior`, `dock.style`, `dock.content`, `dock.visibility`, etc.
/// resolve directly to the matching sub-tab via `kitSettingsPageAliases`).
const List<({String id, String tab, String en, String zh, IconData icon})>
dockSettingsPageInfo = [
  (
    id: 'dock.behavior',
    tab: 'behavior',
    en: 'Position & Interaction',
    zh: '位置与交互',
    icon: Icons.visibility_outlined,
  ),
  (
    id: 'dock.style',
    tab: 'style',
    en: 'Style & Markers',
    zh: '样式与标记',
    icon: Icons.palette_outlined,
  ),
  (
    id: 'dock',
    tab: 'content',
    en: 'Content & Zones',
    zh: '内容与分区',
    icon: Icons.folder_outlined,
  ),
];

KitSettingsPage? _dockHubPage;

/// Registers the canonical `shell.dock` hub in Shell Settings.
/// Safe to call repeatedly (idempotent).
void registerDockSettingsPages() {
  final hub = _dockHubPage ??= KitSettingsPage(
    id: 'dock',
    groupId: 'main',
    order: 30,
    icon: Icons.dock_rounded,
    colour: const Color(0xff0a84ff),
    title: (context) => kitTr(context, 'Dock'),
    group: (_) => '',
    subtitle: (context) => kitIsChinese(context)
        ? '调整程序坞位置与自动隐藏、悬停放大、底板样式，以及应用分区与文件夹堆栈。'
        : 'Tune Dock position, auto-hide, wave magnification, backplate style, and folder stacks.',
    sidebarChildrenBuilder: (context) {
      final zh = kitIsChinese(context);
      final docks = shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.dock);
      if (docks.length <= 1) return const <KitSettingsSidebarChild>[];
      return <KitSettingsSidebarChild>[
        for (final inst in docks)
          KitSettingsSidebarChild(
            label: inst.name.isNotEmpty
                ? inst.name
                : (zh ? '程序坞实例' : 'Dock'),
            icon: Icons.dock_rounded,
            // The per-instance editor is the shared Surface Instances manager
            // in Bar > Desktop Canvas & Multi-Display, so this row opens it
            // focused on the instance instead of a dead anchor on this page.
            onTap: () => openKitSettingsPage(
              'bar',
              tab: 'surfaces',
              focusId: 'instance.${inst.surfaceId}',
            ),
          ),
      ];
    },
    onAddSidebarChild: () {
      final id = shellSurfaceInstances.freshId(ShellSurfaceInstanceKind.dock);
      shellSurfaceInstances.upsert(
        ShellSurfaceInstanceConfig(
          surfaceId: id,
          kind: ShellSurfaceInstanceKind.dock,
          name: 'Dock $id',
        ),
      );
      openKitSettingsPage(
        'bar',
        tab: 'surfaces',
        focusId: 'instance.$id',
      );
    },
    keywords: const <String>[
      'dock',
      'autohide',
      'edge',
      'click',
      'scroll',
      'preview',
      'magnification',
      'wave',
      'blur',
      'glass',
      'marker',
      'badge',
      'zones',
      'launcher',
      'trash',
      'folder',
      'stack',
      'recent',
      'divider',
      'spacer',
      '程序坞',
      '自动隐藏',
      '悬停放大',
      '波浪',
      '底板',
      '运行标记',
      '角标',
      '分区',
      '启动台',
      '废纸篓',
      '文件夹',
      '堆栈',
      '最近',
    ],
    searchItems: const <KitSettingsSearchItem>[
      KitSettingsSearchItem(
        label: 'Position, Edge & Auto-Hide',
        zhLabel: '停靠位置与自动隐藏延迟',
        section: 'Position & Interaction',
        zhSection: '位置与交互',
        tabId: 'behavior',
        keywords: <String>['bottom', 'left', 'right', 'autohide', 'delay', 'edge', '自动隐藏', '位置'],
      ),
      KitSettingsSearchItem(
        label: 'Click Actions, Wheel & Window Previews',
        zhLabel: '点击手势、滚轮与窗口预览',
        section: 'Position & Interaction',
        zhSection: '位置与交互',
        tabId: 'behavior',
        keywords: <String>['click', 'scroll', 'preview', 'minimize', 'touch', '预览', '点击', '触控'],
      ),
      KitSettingsSearchItem(
        label: 'Per-Monitor Dock Overrides',
        zhLabel: '程序坞单屏独立配置',
        section: 'Position & Interaction',
        zhSection: '位置与交互',
        tabId: 'behavior',
        keywords: <String>['monitor', 'display', 'multi-display', '显示器', '单屏'],
      ),
      KitSettingsSearchItem(
        label: 'Backplate Shape, Blur & Edge Margin',
        zhLabel: '底板形状、模糊与离屏边距',
        section: 'Style & Markers',
        zhSection: '样式与标记',
        tabId: 'style',
        focusId: 'dock.style',
        keywords: <String>['floating', 'edge bar', 'blur', 'opacity', 'radius', 'margin', '底板', '圆角'],
      ),
      KitSettingsSearchItem(
        label: 'Wave Magnification & Icon Frame Style',
        zhLabel: '波浪放大与图标外框风格',
        section: 'Style & Markers',
        zhSection: '样式与标记',
        tabId: 'style',
        keywords: <String>['magnification', 'icon size', 'hover', 'frame', 'tint', '放大', '图标'],
      ),
      KitSettingsSearchItem(
        label: 'Running Markers, Badges & Audio Indicator',
        zhLabel: '运行标记、通知角标与发声提示',
        section: 'Style & Markers',
        zhSection: '样式与标记',
        tabId: 'style',
        keywords: <String>['dot', 'line', 'pill', 'badge', 'progress', 'audio', '标记', '角标'],
      ),
      KitSettingsSearchItem(
        label: 'Drag-and-Drop Dock Zones & Parts',
        zhLabel: '拖拽排序程序坞分区与部件',
        section: 'Content & Zones',
        zhSection: '内容与分区',
        tabId: 'content',
        focusId: 'dock.zones',
        keywords: <String>['zones', 'parts', 'reorder', 'drag', 'launcher', 'trash', 'divider', 'spacer', '分区', '拖拽', '废纸篓'],
      ),
      KitSettingsSearchItem(
        label: 'Recent Apps, Folder Stacks & App Groups',
        zhLabel: '最近应用、文件夹堆栈与应用分组',
        section: 'Content & Zones',
        zhSection: '内容与分区',
        tabId: 'content',
        keywords: <String>['folder', 'stack', 'fan', 'grid', 'recent', 'downloads', 'shortcut', 'group', '文件夹', '最近'],
      ),
      KitSettingsSearchItem(
        label: 'Custom Shortcuts & Lock the Dock',
        zhLabel: '自定义快捷方式与锁定程序坞',
        section: 'Content & Zones',
        zhSection: '内容与分区',
        tabId: 'content',
        keywords: <String>['custom shortcuts', 'lock the dock', 'lock', 'pin', 'shortcut', '自定义快捷方式', '锁定程序坞', '锁定'],
      ),
    ],
    builder: (context) => const DockSettingsPanel(),
  );
  kitSettingsPages.register(<KitSettingsPage>[hub]);
}

/// Embedded unified Dock settings hub (`shell.dock`) with 3 sub-tabs:
/// `behavior`, `style`, and `content`.
class DockSettingsPanel extends ConsumerStatefulWidget {
  const DockSettingsPanel({this.initialTab, super.key});

  final String? initialTab;

  @override
  ConsumerState<DockSettingsPanel> createState() => _DockSettingsPanelState();
}

class _DockSettingsPanelState extends ConsumerState<DockSettingsPanel> {
  static const List<String> _validTabs = <String>[
    'behavior',
    'style',
    'content',
  ];

  late String _tab = _resolveInitialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  String? _browsePath;
  bool _showHidden = false;
  (int zone, int index)? _pickedPart;
  int _addZoneTarget = 1;
  final TextEditingController _shortcutLabelController =
      TextEditingController();
  final TextEditingController _shortcutCommandController =
      TextEditingController();
  String _shortcutIcon = 'terminal';
  bool _shortcutIsUrl = false;
  String? _editingShortcutId;
  bool _shortcutComposerOpen = false;
  final TextEditingController _groupNameController = TextEditingController();
  String? _editingGroupId;
  bool _groupComposerOpen = false;
  final Set<String> _groupDraftApps = <String>{};

  String _resolveInitialTab() {
    final explicit = widget.initialTab;
    if (explicit != null && _validTabs.contains(explicit)) return explicit;
    final fromRoute = kitSettingsActiveTab('dock');
    if (fromRoute != null && _validTabs.contains(fromRoute)) return fromRoute;
    return 'behavior';
  }

  bool get _zh => kitIsChinese(context);

  String _t(String en, String zh) => _zh ? zh : en;

  DockSettingsController get _controller =>
      ref.read(dockSettingsProvider.notifier);

  void _shellChanged() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'dock' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() {
        _browsePath = null;
        _tab = route.tabId!;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitSettingsBlueprint.addListener(_shellChanged);
    kitStyle.addListener(_shellChanged);
    kitDockEnabled.addListener(_shellChanged);
    kitParts.addListener(_shellChanged);
    kitGlassSurfaces.addListener(_shellChanged);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitSettingsBlueprint.removeListener(_shellChanged);
    _shortcutLabelController.dispose();
    _shortcutCommandController.dispose();
    _groupNameController.dispose();
    kitStyle.removeListener(_shellChanged);
    kitDockEnabled.removeListener(_shellChanged);
    kitParts.removeListener(_shellChanged);
    kitGlassSurfaces.removeListener(_shellChanged);
    super.dispose();
  }

  String _home() {
    final home = Platform.environment['HOME'];
    return home != null && home.startsWith('/') ? home : '/';
  }

  String _delayText(int ms) =>
      ms == 0 ? _t('At once', '立即') : _t('$ms ms', '$ms 毫秒');

  static const List<String> _tintPalette = <String>[
    '#0a84ff',
    '#a855f7',
    '#ec4899',
    '#10b981',
    '#f59e0b',
    '#ef4444',
  ];

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(dockSettingsProvider).value ?? DockSettings.defaults;
    if (_browsePath != null) {
      return _buildBrowser(context);
    }

    final dockDisabled = !kitDockEnabled.value;
    final sections = <Widget>[
      if (dockDisabled)
        KitSettingsBanner(
          message: _t(
            'The Dock is currently hidden by the active profile. Enable it anytime to preview changes live.',
            '当前配置档默认隐藏程序坞，随时可一键开启并实时预览调整效果。',
          ),
          accentTone: true,
          actionLabel: _t('Enable Dock', '开启程序坞'),
          onAction: () => kitSettingSchema.setValueWithUndo(
            'dock.enabled',
            true,
            showBanner: true,
          ),
        ),
      ..._behaviorPage(context, settings),
      KitProgressiveDrawer(
        title: _t('Style, Magnification & Markers', '外观样式、波浪放大与运行标记'),
        subtitle: _t(
          'Backplate material, icon size, hover magnification, and running indicators',
          '底板材质、图标大小、悬停波浪放大曲线与运行指示点',
        ),
        icon: Icons.palette_outlined,
        initiallyExpanded: _tab == 'style',
        revealAnchorIds: const <String>['dock.style'],
        routePageId: 'dock',
        routeTabId: 'style',
        children: _stylePage(context, settings),
      ),
      KitProgressiveDrawer(
        title: _t('Zones, Folder Stacks & Shortcuts', '应用分区、文件夹堆栈与自定义快捷方式'),
        subtitle: _t(
          'Drag-and-drop zones, recent apps, download/folder fans, and lock state',
          '拖拽分区排布、最近应用、文件夹扇形堆栈与锁定程序坞',
        ),
        icon: Icons.folder_outlined,
        initiallyExpanded: _tab == 'content',
        revealAnchorIds: const <String>['dock.zones'],
        routePageId: 'dock',
        routeTabId: 'content',
        children: _contentPage(context, settings),
      ),
      const KitSettingsShowAllUnderlyingBar(hubId: 'dock'),
    ];

    return KitSettingsScrollView(children: sections);
  }

  void _rebuild(VoidCallback fn) {
    if (mounted) setState(fn);
  }
}
