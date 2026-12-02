import 'dart:io';

import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_controls.dart';
import 'package:denial_shell_kit/kit_l10n.dart';
import 'package:denial_shell_kit/kit_material.dart' show KitTier;
import 'package:denial_shell_kit/kit_options_ui.dart'
    show KitContextMenuActionsEditor, KitMonitorOverridesEditor;
import 'package:denial_shell_kit/kit_palette.dart';
import 'package:denial_shell_kit/kit_part.dart';
import 'package:denial_shell_kit/kit_pressable.dart';
import 'package:denial_shell_kit/kit_settings.dart';
import 'package:denial_shell_kit/kit_settings_ui.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_extras.dart';
import 'dock_extras_item.dart' show dockShortcutIcon;
import 'dock_file_picker.dart';
import 'dock_look.dart';
import 'dock_look_style.dart';
import 'dock_metrics.dart';
import 'dock_preferences.dart';
import 'dock_stack_view.dart' show stackFileColor, stackFileIcon;

/// The Dock's 3 cohesive pages inside Shell Settings (consolidated from 8
/// fragmented pages; legacy page ids resolve transparently via
/// `kitSettingsPageAliases`).
const List<
  ({
    String id,
    String en,
    String zh,
    String subEn,
    String subZh,
    IconData icon,
    Color colour,
    List<String> keywords,
  })
>
dockSettingsPageInfo = [
  (
    id: 'dock.behavior',
    en: 'Position & Behavior',
    zh: '位置与交互',
    subEn:
        'Choose screen edge, auto-hide delays, click actions, wheel scrolling and window previews.',
    subZh: '设置程序坞屏幕位置、自动隐藏延迟、点击与滚轮手势以及窗口预览。',
    icon: Icons.visibility_outlined,
    colour: Color(0xff0a84ff),
    keywords: [
      'autohide',
      'touch',
      'swipe',
      '触控',
      '滑动',
      '长按',
      'volume',
      'shortcut',
      'command',
      'url',
      'indicator',
      'attention',
      '音量',
      '快捷方式',
      '命令',
      'show',
      'delay',
      'hide',
      'edge',
      'bottom',
      'left',
      'right',
      'top',
      'click',
      'scroll',
      'wheel',
      'minimize',
      'preview',
      'menu',
      'shift',
      'ctrl',
      'empty',
      'double click',
      'follow cursor',
      'hotkey',
      'shortcut',
      'dwell',
      'tooltip',
      'columns',
      'monitor',
      '自动隐藏',
      '延迟',
      '位置',
      '底部',
      '点击',
      '双击',
      '滚轮',
      '预览',
      '最小化',
      '快捷键',
      '显示器',
      '跟随光标',
      '列数',
    ],
  ),
  (
    id: 'dock.style',
    en: 'Style, Icons & Markers',
    zh: '样式、图标与标记',
    subEn:
        'Tune capsule backplate, glass blur, icon size, magnification, tinting and running markers.',
    subZh: '调整程序坞底板形状、玻璃材质、图标大小与放大效果以及运行状态标记。',
    icon: Icons.palette_outlined,
    colour: Color(0xffbf5af2),
    keywords: [
      'size',
      'icon',
      'magnification',
      'scale',
      'lift',
      'hover',
      'hop',
      'pulse',
      'spacing',
      'blur',
      'glass',
      'border',
      'radius',
      'margin',
      'shadow',
      'opacity',
      'defloat',
      'badge',
      'dot',
      'running',
      'indicator',
      'focused',
      'progress',
      '图标',
      '放大',
      '底板',
      '模糊',
      '圆角',
      '阴影',
      '角标',
      '运行标记',
      '悬停动画',
    ],
  ),
  (
    id: 'dock.content',
    en: 'Parts, Recents & Folders',
    zh: '部件、最近与文件夹',
    subEn:
        'Arrange launcher, dividers, spacers, trash, recent apps and pinned folder stacks on the Dock.',
    subZh: '管理启动台、分隔线、留白、废纸篓、最近使用应用以及固定在程序坞上的文件夹堆栈。',
    icon: Icons.folder_outlined,
    colour: Color(0xff30a46c),
    keywords: [
      'launcher',
      'folder',
      'stack',
      'fan',
      'grid',
      'list',
      'sort',
      'stacked',
      'hidden',
      'fan',
      'grid',
      'columns',
      'presets',
      'downloads',
      'documents',
      'trash',
      'recent',
      'unpinned',
      'alignment',
      'lock',
      'parts',
      'zones',
      'divider',
      'spacer',
      '启动台',
      '文件夹',
      '堆栈',
      '排序',
      '废纸篓',
      '最近',
      '布局',
      '锁定',
      '分隔线',
      '留白',
    ],
  ),
];

List<KitSettingsPage>? _dockPages;

/// Registers the Dock's pages in the shared Shell Settings window.
/// Safe to call repeatedly (idempotent).
void registerDockSettingsPages() {
  final pages = _dockPages ??= [
    for (final (index, info) in dockSettingsPageInfo.indexed)
      KitSettingsPage(
        id: info.id,
        title: (context) => kitIsChinese(context) ? info.zh : info.en,
        group: (context) => kitTr(context, 'Dock'),
        subtitle: (context) => kitIsChinese(context) ? info.subZh : info.subEn,
        keywords: info.keywords,
        icon: info.icon,
        colour: info.colour,
        order: 300 + index * 10,
        builder: (context) => DockSettingsPanel(pageIndex: index),
      ),
  ];
  kitSettingsPages.register(pages);
}

/// Embedded Dock settings page rendered inside [showKitSettings].
class DockSettingsPanel extends ConsumerStatefulWidget {
  const DockSettingsPanel({required this.pageIndex, super.key});

  final int pageIndex;

  @override
  ConsumerState<DockSettingsPanel> createState() => _DockSettingsPanelState();
}

class _DockSettingsPanelState extends ConsumerState<DockSettingsPanel> {
  String? _browsePath;
  bool _showHidden = false;
  (int zone, int index)? _pickedPart;
  int _addZoneTarget = 1;
  final TextEditingController _shortcutLabelController = TextEditingController();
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

  bool get _zh => kitIsChinese(context);

  String _t(String en, String zh) => _zh ? zh : en;

  DockSettingsController get _controller =>
      ref.read(dockSettingsProvider.notifier);

  void _shellChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitStyle.addListener(_shellChanged);
    kitDockEnabled.addListener(_shellChanged);
    kitParts.addListener(_shellChanged);
    kitGlassRefraction.addListener(_shellChanged);
    kitDockGlassRefraction.addListener(_shellChanged);
    kitGlassSurfaces.addListener(_shellChanged);
  }

  @override
  void dispose() {
    _shortcutLabelController.dispose();
    _shortcutCommandController.dispose();
    _groupNameController.dispose();
    kitStyle.removeListener(_shellChanged);
    kitDockEnabled.removeListener(_shellChanged);
    kitParts.removeListener(_shellChanged);
    kitGlassRefraction.removeListener(_shellChanged);
    kitDockGlassRefraction.removeListener(_shellChanged);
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
            'The Dock is currently hidden by the active preset or Shell settings.',
            '当前预设或外壳设置已隐藏程序坞。开启后即可在屏幕上显示并实时预览更改。',
          ),
          accentTone: true,
          actionLabel: _t('Enable Dock', '开启程序坞'),
          onAction: () => kitDockEnabled.value = true,
        ),
      ...switch (widget.pageIndex) {
        0 => _behaviorPage(context, settings),
        1 => _stylePage(context, settings),
        _ => _contentPage(context, settings),
      },
    ];

    return KitSettingsScrollView(children: sections);
  }

  List<Widget> _behaviorPage(BuildContext context, DockSettings settings) {
    final hides = settings.visibility != DockVisibilityMode.always;
    return <Widget>[
      KitSettingsSection(
        title: _t('Position & Visibility', '位置与显示方式'),
        note: _t(
          'Smart hide retracts only when a window reaches the Dock; auto-hide stays away until the pointer touches the screen edge.',
          '智能隐藏仅在窗口遮挡程序坞时收起；自动隐藏则常驻收起，指针触碰屏幕边缘时滑出。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockPosition>(
            label: _t('Screen edge', '屏幕位置'),
            expanded: true,
            value: settings.position,
            options: <KitSegmentOption<DockPosition>>[
              KitSegmentOption<DockPosition>(
                value: DockPosition.left,
                label: _t('Left', '左边'),
                icon: Icons.align_horizontal_left,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.bottom,
                label: _t('Bottom', '底部'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.top,
                label: _t('Top', '顶部'),
                icon: Icons.vertical_align_top,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.right,
                label: _t('Right', '右边'),
                icon: Icons.align_horizontal_right,
              ),
            ],
            onChanged: (v) => _controller.setPosition(v),
          ),
          KitSettingsSegmentedRow<DockVisibilityMode>(
            label: _t('Visibility', '显示方式'),
            expanded: true,
            value: settings.visibility,
            options: <KitSegmentOption<DockVisibilityMode>>[
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.smart,
                label: _t('Smart hide', '智能隐藏'),
                icon: Icons.visibility_off_outlined,
              ),
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.always,
                label: _t('Always show', '始终显示'),
                icon: Icons.visibility_outlined,
              ),
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.persistent,
                label: _t('Auto-hide', '自动隐藏'),
                icon: Icons.vertical_align_bottom,
              ),
            ],
            onChanged: (v) => _controller.setVisibility(v),
          ),
          KitSettingsSegmentedRow<DockHideScope>(
            label: _t('Windows that hide the Dock', '触发收起的窗口'),
            expanded: true,
            enabled: settings.visibility == DockVisibilityMode.smart,
            note: settings.visibility == DockVisibilityMode.smart
                ? null
                : _t(
                    'Only applies under Smart hide.',
                    '仅在「智能隐藏」模式下生效。',
                  ),
            value: settings.hideScope,
            options: <KitSegmentOption<DockHideScope>>[
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.all,
                label: _t('Any window', '所有窗口'),
                icon: Icons.select_all,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.active,
                label: _t('Focused window', '当前窗口'),
                icon: Icons.filter_center_focus,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.maximized,
                label: _t('Maximized', '最大化窗口'),
                icon: Icons.crop_square,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.workspace,
                label: _t('Workspace', '工作区有窗'),
                icon: Icons.layers_outlined,
              ),
            ],
            onChanged: (v) => _controller.setHideScope(v),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Delay before showing', '出现前等待'),
              note: hides
                  ? null
                  : _t(
                      'Smart hide or Auto-hide only.',
                      '仅智能隐藏或自动隐藏可用。',
                    ),
              value: settings.revealDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxRevealDelayMs.toDouble(),
              step: DockSettings.delayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              enabled: hides,
              onChanged: (v) => _controller.setRevealDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Delay before hiding', '收起前等待'),
              note: hides
                  ? null
                  : _t(
                      'Smart hide or Auto-hide only.',
                      '仅智能隐藏或自动隐藏可用。',
                    ),
              value: settings.hideDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxHideDelayMs.toDouble(),
              step: DockSettings.delayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              enabled: hides,
              onChanged: (v) => _controller.setHideDelayMs(v.round()),
            ),
          ),
          KitSettingsToggle(
            label: _t('Show a handle while hidden', '收起时显示边缘提示条'),
            note: hides
                ? null
                : _t(
                    'Only applies while Smart hide or Auto-hide is active.',
                    '仅在自动或智能隐藏时显示边缘提示条。',
                  ),
            enabled: hides,
            value: settings.revealIndicator,
            onChanged: (v) => _controller.setRevealIndicator(show: v),
          ),
          KitSettingsSlider(
            label: _t('Auto-hide overlap depth', '触发隐藏重叠深度'),
            note: hides
                ? _t(
                    'How far a window must enter the Dock area before hiding.',
                    '窗口需要覆盖程序坞边缘多少像素才触发自动收起。',
                  )
                : _t(
                    'Only applies while Smart hide or Auto-hide is active.',
                    '仅在智能隐藏或自动隐藏时生效。',
                  ),
            value: settings.autoHideEdgeDepth,
            min: DockSettings.minAutoHideEdgeDepth,
            max: DockSettings.maxAutoHideEdgeDepth,
            step: DockSettings.autoHideEdgeDepthStep,
            enabled: hides,
            text: (v) => '${v.round()} px',
            onReset:
                settings.autoHideEdgeDepth !=
                    DockSettings.defaultAutoHideEdgeDepth
                ? () => _controller.setAutoHideEdgeDepth(
                    DockSettings.defaultAutoHideEdgeDepth,
                  )
                : null,
            onChanged: (v) => _controller.setAutoHideEdgeDepth(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Keep clear of a bar on the same edge',
              '避开同一边上的顶栏',
            ),
            note: _t(
              'When a bar holds the same edge, the Dock sits inside it.',
              '顶栏或其他面板占用同一条边时，程序坞让到其内侧。',
            ),
            value: settings.avoidReservedEdge,
            onChanged: (v) => _controller.setAvoidReservedEdge(avoid: v),
          ),
          KitSettingsSegmentedRow<DockMonitorMode>(
            label: _t('Monitor mode', '显示器显示模式'),
            note: _t(
              'Choose all monitors, primary monitor only, or follow the active pointer.',
              '选择在所有显示器、仅主显示器或随光标所在显示器显示程序坞。',
            ),
            expanded: true,
            value: settings.monitorMode,
            options: <KitSegmentOption<DockMonitorMode>>[
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.all,
                label: _t('All Monitors', '所有显示器'),
                icon: Icons.monitor_outlined,
              ),
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.primaryOnly,
                label: _t('Primary Only', '仅主显示器'),
                icon: Icons.desktop_windows_outlined,
              ),
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.followCursor,
                label: _t('Follow Cursor', '跟随光标'),
                icon: Icons.mouse_outlined,
              ),
            ],
            onChanged: (v) => _controller.setMonitorMode(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Only windows on this monitor',
              '仅显示当前显示器的窗口',
            ),
            note: _t(
              'Filter running apps and windows to the monitor hosting each Dock.',
              '每个程序坞仅显示所属显示器上的运行应用与窗口。',
            ),
            value: settings.currentMonitorOnly,
            onChanged: (v) => _controller.setCurrentMonitorOnly(only: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Only windows on this workspace',
              '仅显示当前工作区的窗口',
            ),
            value: settings.currentWorkspaceOnly,
            onChanged: (v) => _controller.setCurrentWorkspaceOnly(only: v),
          ),
        ],
      ),
      KitMonitorOverridesEditor(
        surface: 'dock',
        outputs: <({String name, bool isMain})>[
          for (final out
              in ref.watch(displayLayoutProvider)?.outputs ?? const [])
            if (!out.inputOnly)
              (
                name: out.name,
                isMain:
                    ref.read(displayLayoutProvider)?.mainOutput?.monitorId ==
                    out.monitorId,
              ),
        ],
      ),
      KitSettingsSection(
        title: _t('Clicks, Modifiers & Wheel', '点击、修饰键与滚轮'),
        note: _t(
          'System shortcuts list "Activate Dock application 1–9"; configure what they do below.',
          '系统快捷键提供「激活 Dock 第 1–9 个应用」，可在下方自定义触发行为。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockClickAction>(
            label: _t('Clicking an open application', '左键点击已打开的应用'),
            expanded: true,
            value: settings.clickAction,
            options: <KitSegmentOption<DockClickAction>>[
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.minimize,
                label: _t('Minimize', '最小化'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.cycle,
                label: _t('Cycle windows', '切换窗口'),
                icon: Icons.swap_horiz,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.previews,
                label: _t('Previews', '窗口预览'),
                icon: Icons.view_carousel_outlined,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.raise,
                label: _t('Raise only', '仅前置'),
                icon: Icons.flip_to_front,
              ),
            ],
            onChanged: (v) => _controller.setClickAction(v),
          ),
          KitSettingsSegmentedRow<DockMiddleClickAction>(
            label: _t(
              'Middle-clicking an open application',
              '中键点击已打开的应用',
            ),
            expanded: true,
            value: settings.middleClickAction,
            options: <KitSegmentOption<DockMiddleClickAction>>[
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.newWindow,
                label: _t('New window', '新窗口'),
                icon: Icons.open_in_new,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.close,
                label: _t('Close', '关闭窗口'),
                icon: Icons.close,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.minimize,
                label: _t('Minimize', '最小化'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.nothing,
                label: _t('Nothing', '不操作'),
                icon: Icons.block,
              ),
            ],
            onChanged: (v) => _controller.setMiddleClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Shift + Click on application', 'Shift + 左键点击应用'),
            expanded: true,
            value: settings.shiftClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setShiftClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Ctrl + Click on application', 'Ctrl + 左键点击应用'),
            expanded: true,
            value: settings.ctrlClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setCtrlClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Alt + Click on application', 'Alt + 左键点击应用'),
            expanded: true,
            value: settings.altClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setAltClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyClickAction>(
            label: _t('Clicking empty Dock space', '点击程序坞空白处'),
            expanded: true,
            value: settings.emptyClickAction,
            options: <KitSegmentOption<DockEmptyClickAction>>[
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.none,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.launcher,
                label: _t('Launcher', '启动台'),
                icon: Icons.apps_rounded,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.overview,
                label: _t('Overview', '总览'),
                icon: Icons.dashboard_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyClickAction>(
            label: _t('Double-clicking empty Dock space', '双击程序坞空白处'),
            expanded: true,
            value: settings.emptyDoubleClickAction,
            options: <KitSegmentOption<DockEmptyClickAction>>[
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.none,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.launcher,
                label: _t('Launcher', '启动台'),
                icon: Icons.apps_rounded,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.overview,
                label: _t('Overview', '总览'),
                icon: Icons.dashboard_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyDoubleClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyScrollAction>(
            label: _t('Scrolling empty Dock space', '在程序坞空白处滚轮'),
            expanded: true,
            value: settings.emptyScrollAction,
            options: <KitSegmentOption<DockEmptyScrollAction>>[
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.none,
                label: _t('Follow Dock setting', '跟随程序坞设置'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.switchWorkspace,
                label: _t('Switch workspace', '切换工作区'),
                icon: Icons.swap_vert,
              ),
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.volume,
                label: _t('Adjust volume', '调节音量'),
                icon: Icons.volume_up_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyScrollAction(v),
          ),
          KitSettingsSegmentedRow<DockHotkeyAction>(
            label: _t('Shortcut 1–9 action', '快捷键 1–9 行为'),
            expanded: true,
            value: settings.hotkeyAction,
            options: <KitSegmentOption<DockHotkeyAction>>[
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.activate,
                label: _t('Activate', '激活/切换'),
                icon: Icons.touch_app_outlined,
              ),
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.previews,
                label: _t('Previews', '窗口预览'),
                icon: Icons.view_carousel_outlined,
              ),
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.newWindow,
                label: _t('New window', '新窗口'),
                icon: Icons.open_in_new,
              ),
            ],
            onChanged: (v) => _controller.setHotkeyAction(v),
          ),
          KitSettingsSegmentedRow<DockScrollAction>(
            label: _t('Scrolling over the Dock', '在程序坞上滚动滚轮'),
            expanded: true,
            value: settings.scrollAction,
            options: <KitSegmentOption<DockScrollAction>>[
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.nothing,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.cycleWindows,
                label: _t('Cycle windows', '切换窗口'),
                icon: Icons.swap_vert,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.switchWorkspace,
                label: _t('Switch workspace', '切换工作区'),
                icon: Icons.space_dashboard_outlined,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.volume,
                label: _t('Volume', '调节音量'),
                icon: Icons.volume_up_outlined,
              ),
            ],
            onChanged: (v) => _controller.setScrollAction(v),
          ),
          KitSettingsToggle(
            label: _t('Reverse scroll direction', '反向滚动'),
            note: settings.scrollAction != DockScrollAction.nothing
                ? null
                : _t(
                    'Choose a scroll action above first.',
                    '请先在上方启用滚轮操作。',
                  ),
            enabled: settings.scrollAction != DockScrollAction.nothing,
            value: settings.scrollReversed,
            onChanged: (v) => _controller.setScrollReversed(reversed: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Wrap around at the last workspace',
              '滚到尽头时循环到另一端',
            ),
            note: settings.scrollAction == DockScrollAction.switchWorkspace
                ? null
                : _t(
                    'Only applies when scrolling switches workspaces.',
                    '仅在滚轮设为「切换工作区」时生效。',
                  ),
            enabled: settings.scrollAction == DockScrollAction.switchWorkspace,
            value: settings.scrollWraps,
            onChanged: (v) => _controller.setScrollWraps(wraps: v),
          ),
        ],
      ),
      const KitContextMenuActionsEditor(surface: 'dock'),
      KitSettingsSection(
        title: _t('Window Previews & Menus', '窗口预览与菜单'),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show window previews on hover', '悬停时显示窗口预览'),
            note: _t(
              'Open multi-window previews when resting the cursor on a Dock icon.',
              '鼠标悬停在多窗口应用图标上时自动展开窗口预览卡片。',
            ),
            value: settings.hoverPreviews,
            onReset: !settings.hoverPreviews
                ? () => _controller.setHoverPreviews(enabled: true)
                : null,
            onChanged: (v) => _controller.setHoverPreviews(enabled: v),
          ),
          KitSettingsSegmentedRow<DockPreviewStyle>(
            label: _t('Preview layout', '预览样式'),
            value: settings.previewStyle,
            options: <KitSegmentOption<DockPreviewStyle>>[
              KitSegmentOption<DockPreviewStyle>(
                value: DockPreviewStyle.cards,
                label: _t('Card row', '横排卡片'),
              ),
              KitSegmentOption<DockPreviewStyle>(
                value: DockPreviewStyle.stack,
                label: _t('Stacked list', '竖排列表'),
              ),
            ],
            onChanged: (v) => _controller.setPreviewStyle(v),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Delay before previews', '停留多久后弹出预览'),
              value: settings.previewDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxPreviewDelayMs.toDouble(),
              step: DockSettings.previewDelayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onChanged: (v) => _controller.setPreviewDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Tooltip label delay', '图标名称提示延迟'),
              value: settings.labelDwellMs.toDouble(),
              min: DockSettings.minLabelDwellMs.toDouble(),
              max: DockSettings.maxLabelDwellMs.toDouble(),
              step: DockSettings.labelDwellStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onReset: settings.labelDwellMs != DockSettings.defaultLabelDwellMs
                  ? () => _controller.setLabelDwellMs(
                      DockSettings.defaultLabelDwellMs,
                    )
                  : null,
              onChanged: (v) => _controller.setLabelDwellMs(v.round()),
            ),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Preview hover focus delay', '预览悬停切换延迟'),
              value: settings.previewHoverDelayMs.toDouble(),
              min: DockSettings.minPreviewHoverDelayMs.toDouble(),
              max: DockSettings.maxPreviewHoverDelayMs.toDouble(),
              step: DockSettings.previewHoverDelayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onReset:
                  settings.previewHoverDelayMs !=
                      DockSettings.defaultPreviewHoverDelayMs
                  ? () => _controller.setPreviewHoverDelayMs(
                      DockSettings.defaultPreviewHoverDelayMs,
                    )
                  : null,
              onChanged: (v) => _controller.setPreviewHoverDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Preview thumbnail width', '预览缩略图宽度'),
              value: settings.previewThumbSize,
              min: DockSettings.minPreviewThumbSize,
              max: DockSettings.maxPreviewThumbSize,
              step: DockSettings.previewThumbSizeStep,
              text: (v) => '${v.round()} px',
              onReset:
                  settings.previewThumbSize !=
                      DockSettings.defaultPreviewThumbSize
                  ? () => _controller.setPreviewThumbSize(
                      DockSettings.defaultPreviewThumbSize,
                    )
                  : null,
              onChanged: (v) => _controller.setPreviewThumbSize(v),
            ),
          ),
          KitSettingsRow(
            label: _t('Max cards per preview row', '每行最大预览卡片数'),
            note: settings.previewStyle == DockPreviewStyle.cards
                ? null
                : _t('Applies to Card row preview layout.', '仅在「横排卡片」预览样式下生效。'),
            enabled: settings.previewStyle == DockPreviewStyle.cards,
            trailing: KitSettingsStepper(
              value: settings.previewMaxColumns,
              min: DockSettings.minPreviewMaxColumns,
              max: DockSettings.maxPreviewMaxColumns,
              onChanged: (v) => _controller.setPreviewMaxColumns(v),
            ),
          ),
          KitSettingsToggle(
            label: _t('Show close button on previews', '在窗口预览上显示关闭按钮'),
            value: settings.previewShowCloseButton,
            onChanged: (v) => _controller.setPreviewShowCloseButton(show: v),
          ),
          KitSettingsSegmentedRow<DockPreviewHover>(
            label: _t('Resting on a preview', '指针停在预览上'),
            value: settings.previewHover,
            options: <KitSegmentOption<DockPreviewHover>>[
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.highlight,
                label: _t('Highlight', '突出显示'),
              ),
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.focus,
                label: _t('Switch', '切换窗口'),
              ),
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.nothing,
                label: _t('Nothing', '不操作'),
              ),
            ],
            onChanged: (v) => _controller.setPreviewHover(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Middle-click a preview to close window',
              '中键点击预览关闭窗口',
            ),
            value: settings.previewMiddleClose,
            onChanged: (v) => _controller.setPreviewMiddleClose(close: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show minimized window thumbnails',
              '末端显示最小化窗口缩略图',
            ),
            note: _t(
              'Keep live thumbnails of minimized windows at the trailing end.',
              '像 macOS 一样在程序坞末端显示已最小化窗口的实时缩略图。',
            ),
            value: settings.showMinimizedWindows,
            onChanged: (v) => _controller.setShowMinimizedWindows(show: v),
          ),
          KitSettingsToggle(
            label: _t(
              'List application actions in the menu',
              '右键菜单中显示应用快捷操作',
            ),
            value: settings.showDesktopActions,
            onChanged: (v) => _controller.setShowDesktopActions(show: v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Touch & Tablet', '触控与平板交互'),
        note: _t(
          'Tune edge swipes, touch scrubbing, long-press behavior and finger hit targets.',
          '自定义边缘滑动呼出、指尖滑过放大、长按菜单与小按钮触控热区。',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: _t(
              'Swipe from screen edge to reveal or hide Dock',
              '从屏幕边缘内滑呼出 / 外滑收起程序坞',
            ),
            value: settings.touchEdgeSwipeReveal,
            onChanged: (v) => _controller.setTouchEdgeSwipeReveal(reveal: v),
          ),
          KitSettingsSlider(
            label: _t('Edge swipe distance', '边缘滑动触发距离'),
            value: settings.touchEdgeSwipeThreshold,
            min: DockSettings.minTouchEdgeSwipeThreshold,
            max: DockSettings.maxTouchEdgeSwipeThreshold,
            step: DockSettings.touchEdgeSwipeThresholdStep,
            enabled: settings.touchEdgeSwipeReveal,
            text: (v) => '${v.round()} px',
            onReset:
                settings.touchEdgeSwipeThreshold !=
                    DockSettings.defaultTouchEdgeSwipeThreshold
                ? () => _controller.setTouchEdgeSwipeThreshold(
                    DockSettings.defaultTouchEdgeSwipeThreshold,
                  )
                : null,
            onChanged: (v) => _controller.setTouchEdgeSwipeThreshold(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Magnify & clear label while scrubbing with finger',
              '指尖划过时放大并上移名称提示',
            ),
            value: settings.touchMagnify,
            onChanged: (v) => _controller.setTouchMagnify(magnify: v),
          ),
          KitSettingsSlider(
            label: _t('Touch long-press delay', '长按触发时间'),
            value: settings.touchLongPressMs.toDouble(),
            min: DockSettings.minTouchLongPressMs.toDouble(),
            max: DockSettings.maxTouchLongPressMs.toDouble(),
            step: DockSettings.touchLongPressStepMs.toDouble(),
            text: (v) => _delayText(v.round()),
            onReset:
                settings.touchLongPressMs != DockSettings.defaultTouchLongPressMs
                ? () => _controller.setTouchLongPressMs(
                    DockSettings.defaultTouchLongPressMs,
                  )
                : null,
            onChanged: (v) => _controller.setTouchLongPressMs(v.round()),
          ),
          KitSettingsSegmentedRow<DockTouchLongPressAction>(
            label: _t('Touch long-press action', '长按应用图标行为'),
            expanded: true,
            value: settings.touchLongPressAction,
            options: <KitSegmentOption<DockTouchLongPressAction>>[
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.menuAndDrag,
                label: _t('Menu & Drag', '菜单与拖动'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.dragOnly,
                label: _t('Drag only', '仅拖动'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.menuOnly,
                label: _t('Menu only', '仅菜单'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.previews,
                label: _t('Previews', '窗口预览'),
              ),
            ],
            onChanged: (v) => _controller.setTouchLongPressAction(v),
          ),
          KitSettingsSegmentedRow<DockTouchSwipeAction>(
            label: _t('Swipe inward on app icon', '从应用图标向屏幕内滑动'),
            expanded: true,
            value: settings.touchSwipeInwardAction,
            options: <KitSegmentOption<DockTouchSwipeAction>>[
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.previews,
                label: _t('Previews', '窗口预览'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.newWindow,
                label: _t('New window', '新窗口'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.menu,
                label: _t('Menu', '菜单'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.none,
                label: _t('Off', '关闭'),
              ),
            ],
            onChanged: (v) => _controller.setTouchSwipeInwardAction(v),
          ),
          KitSettingsSlider(
            label: _t('Touch target padding', '小按钮触控热区扩展'),
            note: _t(
              'Expands touch hit targets on preview close buttons and the resize divider.',
              '扩大预览关闭按钮与尺寸分隔线的触控点击范围。',
            ),
            value: settings.touchHitSlop,
            min: DockSettings.minTouchHitSlop,
            max: DockSettings.maxTouchHitSlop,
            step: DockSettings.touchHitSlopStep,
            text: (v) => '${v.round()} px',
            onReset: settings.touchHitSlop != DockSettings.defaultTouchHitSlop
                ? () => _controller.setTouchHitSlop(
                    DockSettings.defaultTouchHitSlop,
                  )
                : null,
            onChanged: (v) => _controller.setTouchHitSlop(v),
          ),
        ],
      ),
    ];
  }

  List<KitSegmentOption<DockModifierClickAction>> _modifierClickOptions() =>
      <KitSegmentOption<DockModifierClickAction>>[
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.newWindow,
          label: _t('New window', '新窗口'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.minimize,
          label: _t('Minimize', '最小化'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.cycle,
          label: _t('Cycle', '切换'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.raise,
          label: _t('Raise', '仅前置'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.close,
          label: _t('Close', '关闭'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.previews,
          label: _t('Previews', '预览'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.none,
          label: _t('Normal', '常规'),
        ),
      ];

  List<Widget> _stylePage(BuildContext context, DockSettings settings) {
    final theme = context.shellTheme;
    final activeStyle = KitStyle.of(context);
    final look = dockLookNow(settings);
    final fit = dockMetricsNow(settings, look.shape);
    final effectiveIconMode = dockIconModeNow(settings);
    final floating = look.shape == DockShape.floating;
    final radiusLive = floating || look.defloatOnTouch;
    final followLabel = kitTr(context, 'Follow Look');

    String px(double v) => '${v.round()} px';
    String percent(double v) => '${(v * 100).round()}%';

    Widget lookSlider({
      required String label,
      required String keyName,
      required double value,
      required double min,
      required double max,
      required double step,
      required String Function(double v) text,
      String? note,
      bool enabled = true,
    }) {
      final overridden =
          settings.look.containsKey(keyName) ||
          (settings.lookByStyle[activeStyle.id]?.containsKey(keyName) ?? false);
      return KitSettingsSlider(
        label: label,
        note: note,
        value: value,
        min: min,
        max: max,
        step: step,
        text: text,
        enabled: enabled,
        commitOnRelease: false,
        resetLabel: followLabel,
        onReset: overridden ? () => _controller.setLook(keyName, null) : null,
        onChanged: (next) => _controller.setLook(keyName, next),
      );
    }

    return <Widget>[
      KitSettingsSection(
        title: _t('Shell Look', '外壳外观'),
        children: <Widget>[
          KitSettingsActionRow(
            icon: Icons.auto_awesome_outlined,
            label: _t('Active look', '当前外壳外观'),
            note: _t(
              'Dock colours, corners and blur follow the shared Shell Look unless overridden below.',
              '程序坞的配色、圆角与模糊默认跟随外壳外观，下方仅需按需微调。',
            ),
            trailingText: activeStyle.custom
                ? activeStyle.label
                : kitTr(context, activeStyle.label),
            onTap: () => openKitSettingsPage('bar.appearance'),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Shape & Backplate', '底板形状与材质'),
        resetLabel: followLabel,
        onReset: () {
          _controller.resetLook();
          kitGlassSurfaces.clearTier(KitTier.dock);
        },
        note: _t(
          'Unmodified sliders follow the active look. Blur is visible while Denial system transparency is on.',
          '未改动的项自动跟随当前外壳外观；模糊效果仅在系统开启透明效果时可见。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockShape>(
            label: _t('Shape', '底板形状'),
            expanded: true,
            value: look.shape,
            options: <KitSegmentOption<DockShape>>[
              KitSegmentOption<DockShape>(
                value: DockShape.floating,
                label: _t('Floating', '悬浮胶囊'),
                icon: Icons.crop_7_5,
              ),
              KitSegmentOption<DockShape>(
                value: DockShape.bar,
                label: _t('Edge bar', '贴边通栏'),
                icon: Icons.horizontal_rule,
              ),
            ],
            onChanged: (v) => _controller.setLook(DockLook.shapeKey, v.name),
          ),
          KitSettingsToggle(
            label: _t('Snap flush when a window touches', '触窗贴边变形'),
            note: _t(
              'Floats with rounded corners on the desktop and flattens into an edge bar when a window touches it.',
              '桌面空闲时以悬浮圆角显示，有窗口贴近边缘时自动平铺贴边。',
            ),
            value: look.defloatOnTouch,
            onChanged: (v) =>
                _controller.setLook(DockLook.defloatOnTouchKey, v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show window titles on an edge bar',
              '通栏上显示窗口标题',
            ),
            note: look.shape == DockShape.bar
                ? null
                : _t(
                    'Switch Shape to Edge bar first.',
                    '将底板形状切换为「贴边通栏」后可用。',
                  ),
            enabled: look.shape == DockShape.bar,
            value: fit.taskTitles,
            onChanged: (v) =>
                _controller.setLook(DockMetrics.taskTitlesKey, v),
          ),
          KitSettingsPair(
            first: lookSlider(
              label: _t('Blur', '模糊强度'),
              keyName: DockLook.blurKey,
              value: look.blur,
              min: DockLook.minBlur,
              max: DockLook.maxBlur,
              step: DockLook.blurStep,
              text: percent,
            ),
            second: lookSlider(
              label: _t('Opacity', '不透明度'),
              keyName: DockLook.opacityKey,
              value: look.opacity ?? theme.effectivePanelOpacity,
              min: DockLook.minOpacity,
              max: DockLook.maxOpacity,
              step: DockLook.opacityStep,
              text: (v) =>
                  look.opacity == null ? _t('System', '跟随系统') : percent(v),
            ),
          ),
          KitSettingsSegmentedRow<DockTint>(
            label: _t('Tint', '底板着色'),
            value: look.tint,
            options: <KitSegmentOption<DockTint>>[
              KitSegmentOption<DockTint>(
                value: DockTint.theme,
                label: _t('Theme', '跟随主题'),
              ),
              KitSegmentOption<DockTint>(
                value: DockTint.accent,
                label: _t('Accent', '壁纸强调色'),
              ),
              KitSegmentOption<DockTint>(
                value: DockTint.custom,
                label: _t('Custom', '自定深浅'),
              ),
            ],
            onChanged: (v) => _controller.setLook(DockLook.tintKey, v.name),
          ),
          if (look.tint == DockTint.custom)
            lookSlider(
              label: _t('Shade', '自定深浅'),
              keyName: DockLook.tintShadeKey,
              value: look.tintShade,
              min: DockLook.minShade,
              max: DockLook.maxShade,
              step: DockLook.shadeStep,
              text: percent,
            ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Corner radius', '圆角半径'),
              note: radiusLive
                  ? null
                  : _t('Floating or snap-flush only.', '仅悬浮或触窗变形可用。'),
              value: settings.cornerRadiusOverride ?? look.radius,
              min: DockSettings.minOverrideRadius,
              max: DockSettings.maxOverrideRadius,
              step: DockLook.radiusStep,
              text: px,
              enabled: radiusLive,
              commitOnRelease: false,
              resetLabel: followLabel,
              onReset: settings.cornerRadiusOverride != null
                  ? () => _controller.setCornerRadiusOverride(null)
                  : null,
              onChanged: (v) => _controller.setCornerRadiusOverride(v),
            ),
            second: lookSlider(
              label: _t('Shadow', '阴影强度'),
              keyName: DockLook.shadowKey,
              value: look.shadow,
              min: DockLook.minShadow,
              max: DockLook.maxShadow,
              step: DockLook.shadowStep,
              text: (v) => v == 0 ? _t('Off', '关闭') : percent(v),
            ),
          ),
          KitSettingsToggle(
            label: _t('Border', '底板描边'),
            value: look.border,
            onChanged: (v) => _controller.setLook(DockLook.borderKey, v),
          ),
          if (look.border)
            lookSlider(
              label: _t('Border width', '描边粗细'),
              keyName: DockLook.borderWidthKey,
              value: look.borderWidth,
              min: DockLook.minBorderWidth,
              max: DockLook.maxBorderWidth,
              step: DockLook.borderWidthStep,
              text: (v) => '${v.toStringAsFixed(1)} px',
            ),
          if (activeStyle.surfaceMode == KitSurfaceMode.liquidGlass &&
              !activeStyle.usesSystemGlass)
            Builder(
              builder: (context) {
                final dockOverride =
                    kitGlassSurfaces.of(KitTier.dock).refraction ??
                    kitDockGlassRefraction.value;
                return KitSettingsSlider(
                  label: _t('Dock edge refraction', '程序坞边缘折射'),
                  note: _t(
                    'Lower values keep Dock edges flat and distortion-free over bright windows.',
                    '数值越低，程序坞压在浅色窗口上时边缘越平展、无暗角畸变；重设则跟随外观全局设置。',
                  ),
                  value: dockOverride ?? kitGlassRefraction.value,
                  min: 0.0,
                  max: 1.5,
                  step: 0.1,
                  commitOnRelease: false,
                  text: (v) => dockOverride == null
                      ? _t('Follow global', '跟随全局')
                      : percent(v),
                  resetLabel: _t('Follow global', '跟随全局'),
                  onReset: dockOverride != null
                      ? () => kitGlassSurfaces.updateTier(
                          KitTier.dock,
                          (cur) => cur.copyWith(refraction: () => null),
                        )
                      : null,
                  onChanged: (v) => kitGlassSurfaces.updateTier(
                    KitTier.dock,
                    (cur) => cur.copyWith(refraction: () => v),
                  ),
                );
              },
            ),
          KitSettingsPair(
            first: lookSlider(
              label: _t('Padding', '底板内边距'),
              keyName: DockLook.paddingKey,
              value: look.padding,
              min: DockLook.minPadding,
              max: DockLook.maxPadding,
              step: DockLook.paddingStep,
              text: px,
            ),
            second: lookSlider(
              label: _t('Icon spacing', '图标间距'),
              keyName: DockLook.gapKey,
              value: look.gap,
              min: DockLook.minGap,
              max: DockLook.maxGap,
              step: DockLook.gapStep,
              text: px,
            ),
          ),
          KitSettingsSlider(
            label: _t('Distance from the edge', '离屏幕边缘距离'),
            note: radiusLive
                ? null
                : _t(
                    'Floating shape or snap-flush only.',
                    '仅悬浮胶囊或触窗贴边变形时生效。',
                  ),
            value: settings.floatingMarginOverride ?? look.edgeMargin,
            min: DockSettings.minOverrideMargin,
            max: DockSettings.maxOverrideMargin,
            step: DockLook.edgeMarginStep,
            text: px,
            enabled: radiusLive,
            commitOnRelease: false,
            resetLabel: followLabel,
            onReset: settings.floatingMarginOverride != null
                ? () => _controller.setFloatingMarginOverride(null)
                : null,
            onChanged: (v) => _controller.setFloatingMarginOverride(v),
          ),
          KitSettingsSlider(
            label: _t('Base edge inset', '默认边缘留距'),
            note: _t(
              'Baseline screen-edge inset when no look-specific margin override is active.',
              '未设置上方覆盖边距时的默认边缘基准距离。',
            ),
            value: settings.baseInset,
            min: DockSettings.minBaseInset,
            max: DockSettings.maxBaseInset,
            step: DockSettings.baseInsetStep,
            text: px,
            commitOnRelease: false,
            onReset: settings.baseInset != DockSettings.defaultBaseInset
                ? () => _controller.setBaseInset(DockSettings.defaultBaseInset)
                : null,
            onChanged: (v) => _controller.setBaseInset(v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Icons & Magnification', '图标与悬停放大'),
        resetLabel: followLabel,
        onReset: () => _controller.followLook(const [
          DockMetrics.iconSizeKey,
          DockMetrics.magnifyKey,
          DockMetrics.magnifyAmountKey,
          DockMetrics.highlightKey,
        ]),
        children: <Widget>[
          KitSettingsSlider(
            label: _t('Icon size', '图标大小'),
            value: fit.iconSize,
            min: DockSettings.minIconSize,
            max: DockSettings.maxIconSize,
            step: DockSettings.iconSizeStep,
            commitOnRelease: false,
            text: px,
            resetLabel: followLabel,
            onReset: settings.chosen.contains(DockMetrics.iconSizeKey)
                ? () => _controller.followLook(const [DockMetrics.iconSizeKey])
                : null,
            onChanged: (v) => _controller.setIconSize(v),
          ),
          KitSettingsSegmentedRow<DockHoverAnimationStyle>(
            label: _t('Hover animation', '悬停动画效果'),
            expanded: true,
            note: look.shape == DockShape.bar &&
                    settings.hoverAnimationStyle ==
                        DockHoverAnimationStyle.magnify
                ? _t(
                    'An edge bar disables wave magnification; Hop/Pulse or floating capsule remain active.',
                    '贴边通栏不放大图标；可切换跳动/呼吸效果或在悬浮胶囊下启用放大。',
                  )
                : null,
            value: settings.hoverAnimationStyle,
            options: <KitSegmentOption<DockHoverAnimationStyle>>[
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.magnify,
                label: _t('Magnify', '放大'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.hop,
                label: _t('Hop', '跳动'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.pulse,
                label: _t('Pulse', '呼吸'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setHoverAnimationStyle(v),
          ),
          KitSettingsToggle(
            label: _t('Highlight hovered icon cell', '悬停时高亮图标底色'),
            value: fit.highlight,
            onChanged: (v) =>
                _controller.setLook(DockMetrics.highlightKey, v),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Magnification amount', '放大程度'),
              note: settings.hoverAnimationStyle ==
                          DockHoverAnimationStyle.magnify &&
                      fit.magnify
                  ? null
                  : _t('Magnify animation on floating Dock only.', '需选择「放大」动画。'),
              value: fit.magnifyAmount,
              min: DockSettings.minMagnificationAmount,
              max: DockSettings.maxMagnificationAmount,
              step: DockSettings.magnificationAmountStep,
              commitOnRelease: false,
              text: (v) => v == 0 ? _t('Off', '关闭') : percent(v),
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              resetLabel: followLabel,
              onReset: settings.chosen.contains(DockMetrics.magnifyAmountKey)
                  ? () => _controller.followLook(const [
                      DockMetrics.magnifyAmountKey,
                    ])
                  : null,
              onChanged: (v) => _controller.setMagnificationAmount(v),
            ),
            second: KitSettingsSlider(
              label: _t('Magnification radius', '放大波及半径'),
              note: settings.hoverAnimationStyle ==
                          DockHoverAnimationStyle.magnify &&
                      fit.magnify
                  ? null
                  : _t('Magnify mode only.', '开启图标放大后可调。'),
              value: settings.magnificationRadius,
              min: DockSettings.minMagnificationRadius,
              max: DockSettings.maxMagnificationRadius,
              step: DockSettings.magnificationRadiusStep,
              commitOnRelease: false,
              text: px,
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.magnificationRadius !=
                      DockSettings.defaultMagnificationRadius
                  ? () => _controller.setMagnificationRadius(
                      DockSettings.defaultMagnificationRadius,
                    )
                  : null,
              onChanged: (v) => _controller.setMagnificationRadius(v),
            ),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Max magnification scale', '最大放大倍率'),
              value: settings.maxScale,
              min: DockSettings.minMaxScale,
              max: DockSettings.maxMaxScale,
              step: DockSettings.maxScaleStep,
              commitOnRelease: false,
              text: (v) => '${v.toStringAsFixed(1)}×',
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.maxScale != DockSettings.defaultMaxScale
                  ? () => _controller.setMaxScale(DockSettings.defaultMaxScale)
                  : null,
              onChanged: (v) => _controller.setMaxScale(v),
            ),
            second: KitSettingsSlider(
              label: _t('Hover lift ratio', '悬停上浮比例'),
              value: settings.liftRatio,
              min: DockSettings.minLiftRatio,
              max: DockSettings.maxLiftRatio,
              step: DockSettings.liftRatioStep,
              commitOnRelease: false,
              text: percent,
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.liftRatio != DockSettings.defaultLiftRatio
                  ? () =>
                        _controller.setLiftRatio(DockSettings.defaultLiftRatio)
                  : null,
              onChanged: (v) => _controller.setLiftRatio(v),
            ),
          ),
          KitSettingsSegmentedRow<DockAppearance>(
            label: _t('Icon style', '图标样式'),
            value: settings.appearance,
            options: const <KitSegmentOption<DockAppearance>>[
              KitSegmentOption<DockAppearance>(
                value: DockAppearance.macos,
                label: 'macOS',
              ),
              KitSegmentOption<DockAppearance>(
                value: DockAppearance.denial,
                label: 'Denial',
              ),
            ],
            onChanged: (v) => _controller.setAppearance(v),
          ),
          KitSettingsSegmentedRow<DockIconMode>(
            label: _t('Icon color mode', '图标色彩模式'),
            note: settings.iconMode == DockIconMode.color &&
                    effectiveIconMode != DockIconMode.color
                ? _t(
                    'Currently tinted by the active Shell Look.',
                    '当前由外壳外观接管着色效果。',
                  )
                : null,
            value: effectiveIconMode,
            options: <KitSegmentOption<DockIconMode>>[
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.color,
                label: _t('Color', '彩色'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.grayscale,
                label: _t('Grayscale', '灰度'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.tinted,
                label: _t('Tinted', '着色'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.glass,
                label: _t('Glass', '玻璃'),
              ),
            ],
            onChanged: (v) => _controller.setIconMode(v),
          ),
          if (effectiveIconMode != DockIconMode.color)
            KitSettingsSlider(
              label: effectiveIconMode == DockIconMode.glass
                  ? _t('Glass opacity', '玻璃不透明度')
                  : _t('Icon strength', '着色强度'),
              value: settings.iconOpacity,
              min: DockSettings.minIconOpacity,
              max: 1.0,
              step: DockSettings.iconOpacityStep,
              commitOnRelease: false,
              text: percent,
              onChanged: (v) => _controller.setIconOpacity(v),
            ),
          if (effectiveIconMode == DockIconMode.tinted)
            KitSettingsRow(
              label: _t('Tint color', '着色颜色'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsChip(
                    label: _t('Accent', '强调色'),
                    selected: settings.tintColor == null,
                    swatches: <Color>[activeStyle.accent(theme)],
                    onTap: () => _controller.setTintColor(null),
                  ),
                  const SizedBox(width: 8),
                  for (final hex in _tintPalette)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: KitSettingsSwatch(
                        color: Color(0xff000000 | (kitParseRgb(hex) ?? 0x0a84ff)),
                        selected: settings.tintColor == hex,
                        onTap: () => _controller.setTintColor(hex),
                      ),
                    ),
                ],
              ),
            ),
          KitSettingsSegmentedRow<DockLaunchFeedback>(
            label: _t('While an app starts', '应用启动动效'),
            value: settings.launchFeedback,
            options: <KitSegmentOption<DockLaunchFeedback>>[
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.hop,
                label: _t('Hop', '跳动'),
              ),
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.pulse,
                label: _t('Pulse', '呼吸'),
              ),
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setLaunchFeedback(v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Running Markers & Badges', '运行标记与状态角标'),
        resetLabel: settings.chosen.contains(DockMetrics.indicatorKey)
            ? followLabel
            : null,
        onReset: settings.chosen.contains(DockMetrics.indicatorKey)
            ? () => _controller.followLook(const [DockMetrics.indicatorKey])
            : null,
        note: _t(
          'Progress bars and attention bounce use Unity LauncherEntry signals; the sound indicator checks the audio mixer.',
          '进度条与提醒跳动来自应用发布的 LauncherEntry 信号；发声标记定时查询混音器。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockIndicatorStyle>(
            label: _t('Running marker', '运行标记样式'),
            expanded: true,
            value: fit.indicator,
            options: <KitSegmentOption<DockIndicatorStyle>>[
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.dot,
                label: _t('Dots', '圆点'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.line,
                label: _t('Line', '横条'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.pill,
                label: _t('Pill', '胶囊'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.dashes,
                label: _t('Dashes', '短线'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.segments,
                label: _t('Segments', '分段'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setIndicatorStyle(v),
          ),
          KitSettingsSegmentedRow<DockMarkerColor>(
            label: _t('Marker color', '标记颜色'),
            value: look.markerColor,
            options: <KitSegmentOption<DockMarkerColor>>[
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.auto,
                label: _t('Auto', '自动'),
              ),
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.accent,
                label: _t('Accent', '强调色'),
              ),
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.ink,
                label: _t('Ink', '文字色'),
              ),
            ],
            onChanged: (v) =>
                _controller.setLook(DockLook.markerColorKey, v.name),
          ),
          KitSettingsSegmentedRow<DockIndicatorPosition>(
            label: _t('Indicator position', '运行标记位置'),
            value: settings.indicatorPosition,
            options: <KitSegmentOption<DockIndicatorPosition>>[
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.edge,
                label: _t('Screen edge', '贴近屏幕边'),
              ),
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.underIcon,
                label: _t('Under icon', '紧贴图标'),
              ),
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.opposite,
                label: _t('Opposite side', '图标对侧'),
              ),
            ],
            onChanged: (v) => _controller.setIndicatorPosition(v),
          ),
          KitSettingsSlider(
            label: _t('Indicator scale', '运行标记大小'),
            value: settings.indicatorSize,
            min: DockSettings.minIndicatorSize,
            max: DockSettings.maxIndicatorSize,
            step: DockSettings.indicatorSizeStep,
            commitOnRelease: false,
            text: percent,
            onReset: settings.indicatorSize != DockSettings.defaultIndicatorSize
                ? () => _controller.setIndicatorSize(
                    DockSettings.defaultIndicatorSize,
                  )
                : null,
            onChanged: (v) => _controller.setIndicatorSize(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Highlight focused application marker',
              '突出显示当前焦点应用标记',
            ),
            value: settings.distinctFocusedIndicator,
            onChanged: (v) =>
                _controller.setDistinctFocusedIndicator(distinct: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Fade pinned apps that are not running',
              '淡出未运行的固定应用',
            ),
            value: settings.dimInactivePinned,
            onChanged: (v) => _controller.setDimInactivePinned(dim: v),
          ),
          KitSettingsToggle(
            label: _t('Show notification badges', '显示通知角标'),
            value: settings.showBadges,
            onChanged: (v) => _controller.setShowBadges(show: v),
          ),
          KitSettingsToggle(
            label: _t('Show progress on icons', '在图标上显示进度条'),
            value: settings.showProgress,
            onChanged: (v) => _controller.setShowProgress(show: v),
          ),
          KitSettingsToggle(
            label: _t('Urgent application cue', '应用请求注意时提醒'),
            value: settings.showAttention,
            onChanged: (v) => _controller.setShowAttention(show: v),
          ),
          KitSettingsSegmentedRow<DockAttentionStyle>(
            label: _t('Attention cue style', '注意提醒效果'),
            enabled: settings.showAttention,
            value: settings.attentionStyle,
            options: <KitSegmentOption<DockAttentionStyle>>[
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.bounce,
                label: _t('Bounce', '跳动'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.glow,
                label: _t('Glow', '呼吸光环'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.badge,
                label: _t('Badge', '角标提示'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setAttentionStyle(v),
          ),
          KitSettingsToggle(
            label: _t('Mark apps playing audio', '正在发声的应用显示喇叭'),
            value: settings.showAudioIndicator,
            onChanged: (v) => _controller.setShowAudioIndicator(show: v),
          ),
        ],
      ),
    ];
  }

  (String, IconData) _dockPartLabel(String id) => switch (id) {
    DockPart.launcher => (_t('Launcher', '启动台'), Icons.apps_rounded),
    DockPart.stacks => (
      _t('Folders & files', '文件夹与文件'),
      Icons.folder_outlined,
    ),
    DockPart.trash => (_t('Trash', '废纸篓'), Icons.delete_outline_rounded),
    DockPart.divider => (_t('Divider', '分隔线'), Icons.vertical_align_center),
    DockPart.spacer => (_t('Spacer', '留白'), Icons.space_bar_rounded),
    _ => (
      kitTr(context, kitParts[id]?.label ?? id),
      Icons.extension_outlined,
    ),
  };

  void _movePickedPart(DockZones zones, int by) {
    final picked = _pickedPart;
    if (picked == null) return;
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    final (zone, at) = picked;
    if (zone < 0 || zone > 1 || at < 0 || at >= lists[zone].length) return;
    final to = at + by;
    if (to >= 0 && to < lists[zone].length) {
      final item = lists[zone].removeAt(at);
      lists[zone].insert(to, item);
      setState(() => _pickedPart = (zone, to));
    } else {
      final targetZone = zone + by;
      if (targetZone < 0 || targetZone > 1) return;
      final item = lists[zone].removeAt(at);
      final place = by > 0 ? 0 : lists[targetZone].length;
      lists[targetZone].insert(place, item);
      setState(() => _pickedPart = (targetZone, place));
    }
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  void _removePickedPart(DockZones zones) {
    final picked = _pickedPart;
    if (picked == null) return;
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    if (picked.$1 < 0 ||
        picked.$1 > 1 ||
        picked.$2 < 0 ||
        picked.$2 >= lists[picked.$1].length) {
      return;
    }
    lists[picked.$1].removeAt(picked.$2);
    setState(() => _pickedPart = null);
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  void _addDockPart(DockZones zones, String id) {
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    final single = !DockPart.repeats(id) && (kitParts[id]?.single ?? true);
    if (single) {
      for (final list in lists) {
        list.remove(id);
      }
    }
    final target = _addZoneTarget.clamp(0, 1);
    lists[target].add(id);
    setState(() => _pickedPart = (target, lists[target].length - 1));
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  List<Widget> _contentPage(BuildContext context, DockSettings settings) {
    final look = dockLookNow(settings);
    final floating = look.shape == DockShape.floating;
    final theme = context.shellTheme;
    final zones = settings.zones;
    final zoneLists = <List<String>>[zones.leading, zones.trailing];
    var picked = _pickedPart;
    if (picked != null &&
        (picked.$1 < 0 ||
            picked.$1 > 1 ||
            picked.$2 < 0 ||
            picked.$2 >= zoneLists[picked.$1].length)) {
      picked = null;
    }
    final pickedId =
        picked == null ? null : zoneLists[picked.$1][picked.$2];
    final availableParts = <String>[
      for (final id in <String>[
        ...DockPart.all,
        ...kitParts.idsFor(KitHostKind.dock),
      ])
        if (DockPart.repeats(id) ||
            ((kitParts[id]?.single ?? true) && !zones.contains(id)))
          id,
    ];
    // Deduplicate while preserving order.
    final seenPalette = <String>{};
    final palette = <String>[
      for (final id in availableParts)
        if (seenPalette.add(id)) id,
    ];
    final presetFolders = DockExtras.presetFolders();

    return <Widget>[
      KitSettingsSection(
        title: _t('Dock Parts & Zones', '部件与区域布局'),
        note: _t(
          'Choose sides or arrange parts, dividers and spacers before and after your apps. A locked Dock ignores drags on the bar itself.',
          '可快速切换两侧，或在「前置 / 后置」区域中自由排序、添加分隔线、留白及插件部件；锁定后将禁止直接拖拽程序坞。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockSide>(
            label: _t('Launcher', '启动台'),
            value: settings.launcherSide,
            options: <KitSegmentOption<DockSide>>[
              KitSegmentOption<DockSide>(
                value: DockSide.left,
                label: _t('Left', '左侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.right,
                label: _t('Right', '右侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.hidden,
                label: _t('Hidden', '隐藏'),
              ),
            ],
            onChanged: (v) => _controller.setLauncherSide(v),
          ),
          KitSettingsSegmentedRow<DockSide>(
            label: _t('Folders & Trash', '文件夹与废纸篓'),
            value: settings.extrasSide,
            options: <KitSegmentOption<DockSide>>[
              KitSegmentOption<DockSide>(
                value: DockSide.left,
                label: _t('Left', '左侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.right,
                label: _t('Right', '右侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.hidden,
                label: _t('Hidden', '隐藏'),
              ),
            ],
            onChanged: (v) => _controller.setExtrasSide(v),
          ),
          KitSettingsToggle(
            label: _t('Show Trash', '显示废纸篓'),
            value: settings.showTrash,
            onChanged: (v) => _controller.setShowTrash(show: v),
          ),
          for (var z = 0; z < 2; z++)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 68,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        z == 0 ? _t('Before', '前置区域') : _t('After', '后置区域'),
                        style: KitSettingsType.caption(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: zoneLists[z].isEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              _t('Empty', '空'),
                              style: KitSettingsType.note(context),
                            ),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: <Widget>[
                              for (var at = 0; at < zoneLists[z].length; at++)
                                () {
                                  final (label, icon) =
                                      _dockPartLabel(zoneLists[z][at]);
                                  return KitSettingsChip(
                                    label: label,
                                    icon: icon,
                                    selected: picked == (z, at),
                                    onTap: () => setState(
                                      () => _pickedPart = picked == (z, at)
                                          ? null
                                          : (z, at),
                                    ),
                                  );
                                }(),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          KitSettingsRow(
            label: pickedId == null
                ? _t('Select a part above to reorder', '点选上方部件以调整顺序')
                : _dockPartLabel(pickedId).$1,
            enabled: pickedId != null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Left', '左移'),
                  icon: Icons.chevron_left_rounded,
                  onTap: picked == null ? null : () => _movePickedPart(zones, -1),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Right', '右移'),
                  icon: Icons.chevron_right_rounded,
                  onTap: picked == null ? null : () => _movePickedPart(zones, 1),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: picked == null ? null : () => _removePickedPart(zones),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _t('Add part, divider or spacer to', '添加部件、分隔线或留白到'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<int>(
                      value: _addZoneTarget,
                      options: <KitSegmentOption<int>>[
                        KitSegmentOption<int>(
                          value: 0,
                          label: _t('Before', '前置'),
                        ),
                        KitSegmentOption<int>(
                          value: 1,
                          label: _t('After', '后置'),
                        ),
                      ],
                      onChanged: (z) => setState(() => _addZoneTarget = z),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final id in palette)
                      () {
                        final (label, _) = _dockPartLabel(id);
                        return KitSettingsChip(
                          label: label,
                          icon: Icons.add_rounded,
                          selected: false,
                          onTap: () => _addDockPart(zones, id),
                        );
                      }(),
                  ],
                ),
              ],
            ),
          ),
          if (settings.explicitZones != null)
            KitSettingsRow(
              label: _t(
                'Follow quick side switches',
                '恢复跟随上方快捷位置开关',
              ),
              trailing: KitSettingsButton(
                label: _t('Reset', '还原'),
                onTap: () {
                  setState(() => _pickedPart = null);
                  _controller.clearExplicitZones();
                },
              ),
            ),
          if (!floating)
            KitSettingsSegmentedRow<DockAlign>(
              label: _t('Edge bar alignment', '贴边通栏对齐方式'),
              expanded: true,
              value: settings.align,
              options: <KitSegmentOption<DockAlign>>[
                KitSegmentOption<DockAlign>(
                  value: DockAlign.packed,
                  label: _t('One group', '整体居中'),
                  icon: Icons.align_horizontal_center,
                ),
                KitSegmentOption<DockAlign>(
                  value: DockAlign.center,
                  label: _t('Centered', '两端分开，居中'),
                  icon: Icons.format_align_center,
                ),
                KitSegmentOption<DockAlign>(
                  value: DockAlign.start,
                  label: _t('At the start', '两端分开，靠起始'),
                  icon: Icons.format_align_left,
                ),
              ],
              onChanged: (v) => _controller.applyLayout({'align': v.key}),
            ),
          KitSettingsToggle(
            label: _t('Lock the Dock', '锁定程序坞内容'),
            value: settings.lockItems,
            onChanged: (v) => _controller.setLockItems(locked: v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Running Apps, Suggestions & Recents', '运行应用、建议与最近使用'),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show unpinned running apps', '显示未固定的运行中应用'),
            note: _t(
              'When off, only pinned applications appear on the Dock.',
              '关闭后程序坞仅显示已固定的应用图标。',
            ),
            value: settings.showUnpinnedRunning,
            onChanged: (v) => _controller.setShowUnpinnedRunning(show: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show suggested and recent apps',
              '显示建议与最近使用的应用',
            ),
            value: settings.showSuggestions,
            onChanged: (v) => _controller.setShowSuggestions(show: v),
          ),
          KitSettingsSlider(
            label: _t('Recent app count', '最近应用数量'),
            note: settings.showSuggestions
                ? null
                : _t(
                    'Enable suggested and recent apps above first.',
                    '开启「显示建议与最近使用的应用」后生效。',
                  ),
            value: settings.recentCount.toDouble(),
            min: DockSettings.minRecentCount.toDouble(),
            max: DockSettings.maxRecentCount.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            enabled: settings.showSuggestions,
            onChanged: (v) => _controller.setRecentCount(v.round()),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Folders & Files', '文件夹与文件堆栈'),
        note: _t(
          'Clicking a folder fans out its contents; customize each folder view, sort order and stack icon below.',
          '点按文件夹图标展开堆栈内容；可在下方为每个文件夹单独设置展开方式、排序和叠放样式。',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show hidden files in stacks', '在文件夹叠放中显示隐藏文件'),
            note: _t(
              'Include dotfiles when opening pinned folder fans, grids, lists, and submenus.',
              '在文件夹扇形、网格、列表及子菜单中显示以圆点开头的隐藏文件。',
            ),
            value: settings.folderShowHiddenFiles,
            onChanged: (v) => _controller.setFolderShowHiddenFiles(show: v),
          ),
          KitSettingsSlider(
            label: _t('Max fan items', '扇形展开最大项数'),
            note: _t(
              'Auto folder stacks switch to Grid when more items exist than this limit.',
              '设为自动视图时，超过该数量的文件夹将自动切换为网格展开。',
            ),
            value: settings.folderMaxFanItems.toDouble(),
            min: DockSettings.minFolderMaxFanItems.toDouble(),
            max: DockSettings.maxFolderMaxFanItems.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            onReset:
                settings.folderMaxFanItems !=
                    DockSettings.defaultFolderMaxFanItems
                ? () => _controller.setFolderMaxFanItems(
                    DockSettings.defaultFolderMaxFanItems,
                  )
                : null,
            onChanged: (v) => _controller.setFolderMaxFanItems(v.round()),
          ),
          KitSettingsSlider(
            label: _t('Grid columns', '网格列数'),
            value: settings.folderGridColumns.toDouble(),
            min: DockSettings.minFolderGridColumns.toDouble(),
            max: DockSettings.maxFolderGridColumns.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            onReset:
                settings.folderGridColumns !=
                    DockSettings.defaultFolderGridColumns
                ? () => _controller.setFolderGridColumns(
                    DockSettings.defaultFolderGridColumns,
                  )
                : null,
            onChanged: (v) => _controller.setFolderGridColumns(v.round()),
          ),
          if (presetFolders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _t('Quick-add preset folders', '快速添加常用文件夹'),
                    style: KitSettingsType.caption(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final preset in presetFolders)
                        () {
                          final pinned = settings.folders.any(
                            (f) =>
                                normalizeFolderPath(f.path) ==
                                normalizeFolderPath(preset.path),
                          );
                          final label = _t(preset.en, preset.zh);
                          return KitSettingsChip(
                            label: label,
                            icon: pinned
                                ? Icons.check_rounded
                                : Icons.create_new_folder_outlined,
                            selected: pinned,
                            onTap: () {
                              if (pinned) {
                                _controller.removeFolder(preset.path);
                              } else {
                                _controller.addFolder(
                                  DockFolder(path: preset.path, label: label),
                                );
                              }
                            },
                          );
                        }(),
                    ],
                  ),
                ],
              ),
            ),
          if (settings.folders.isEmpty && settings.files.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Text(
                _t('Nothing added yet.', '还没有添加文件夹或文件。'),
                style: KitSettingsType.caption(context),
              ),
            ),
          for (final folder in settings.folders) ...<Widget>[
            KitSettingsRow(
              leading: Icon(
                Icons.folder_rounded,
                size: 18,
                color: KitStyle.of(context).accent(theme),
              ),
              label: folder.label,
              note: folder.path,
              trailing: KitSettingsButton(
                label: _t('Remove', '移除'),
                danger: true,
                onTap: () => _controller.removeFolder(folder.path),
              ),
            ),
            KitSettingsSegmentedRow<DockStackMode>(
              label: _t('${folder.label} · View as', '${folder.label} · 展开方式'),
              value: folder.view,
              options: <KitSegmentOption<DockStackMode>>[
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.auto,
                  label: _t('Auto', '自动'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.fan,
                  label: _t('Fan', '扇状'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.grid,
                  label: _t('Grid', '网格'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.list,
                  label: _t('List', '列表'),
                ),
              ],
              onChanged: (v) => _controller.setFolderView(folder.path, v),
            ),
            KitSettingsSegmentedRow<DockStackSortMode>(
              label: _t('${folder.label} · Sort by', '${folder.label} · 排序方式'),
              value: folder.sort,
              options: <KitSegmentOption<DockStackSortMode>>[
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.name,
                  label: _t('Name', '名称'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.added,
                  label: _t('Added', '添加'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.modified,
                  label: _t('Modified', '修改'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.kind,
                  label: _t('Kind', '种类'),
                ),
                if (folder.sort == DockStackSortMode.manual)
                  KitSegmentOption<DockStackSortMode>(
                    value: DockStackSortMode.manual,
                    label: _t('Custom', '自定'),
                  ),
              ],
              onChanged: (v) => _controller.setFolderSort(folder.path, v),
            ),
            KitSettingsToggle(
              label: _t('${folder.label} · Display as stack', '${folder.label} · 显示为叠放'),
              value: folder.stacked,
              onChanged: (v) => _controller.setFolderStacked(folder.path, v),
            ),
          ],
          for (final file in settings.files)
            KitSettingsRow(
              leading: Icon(
                stackFileIcon(file.path),
                size: 18,
                color: stackFileColor(file.path),
              ),
              label: file.label,
              note: file.path,
              trailing: KitSettingsButton(
                label: _t('Remove', '移除'),
                danger: true,
                onTap: () => _controller.removeFile(file.path),
              ),
            ),
          KitSettingsActionRow(
            icon: Icons.create_new_folder_outlined,
            label: _t('Choose folder with system dialog…', '通过系统对话框选择文件夹…'),
            onTap: () async {
              final picked = await DockFilePicker.pickFolder(
                chinese: _zh,
                initialDirectory: _home(),
              );
              if (!mounted) return;
              if (picked != null) {
                await _controller.addFolder(
                  DockFolder(
                    path: picked,
                    label: DockFilePicker.displayLabel(picked),
                  ),
                );
              } else {
                setState(() {
                  _browsePath = _home();
                  _showHidden = false;
                });
              }
            },
          ),
          KitSettingsActionRow(
            icon: Icons.note_add_outlined,
            label: _t('Choose file with system dialog…', '通过系统对话框选择文件…'),
            onTap: () async {
              final picked = await DockFilePicker.pickFile(
                chinese: _zh,
                initialDirectory: _home(),
              );
              if (!mounted) return;
              if (picked != null) {
                await _controller.addFile(
                  DockFile(
                    path: picked,
                    label: DockFilePicker.displayLabel(picked),
                  ),
                );
              } else {
                setState(() {
                  _browsePath = _home();
                  _showHidden = false;
                });
              }
            },
          ),
          KitSettingsActionRow(
            icon: Icons.folder_open_outlined,
            label: _t('Browse folders & files inline…', '在设置内浏览文件夹与文件…'),
            onTap: () => setState(() {
              _browsePath = _home();
              _showHidden = false;
            }),
          ),
        ],
      ),
      _buildAppGroupsSection(context, settings),
      _buildCustomShortcutsSection(context, settings),
      KitSettingsSection(
        title: _t('Reset', '重置'),
        note: _t(
          'Restores Dock visibility, clicks, style and layout to defaults while keeping your pinned apps and folders.',
          '将程序坞的显示、交互、样式与布局恢复默认，同时保留你固定的应用与文件夹。',
        ),
        children: <Widget>[
          KitSettingsRow(
            label: _t('Restore Dock Defaults', '恢复程序坞默认设置'),
            trailing: KitSettingsButton(
              label: _t('Restore Defaults', '恢复默认'),
              danger: true,
              onTap: () => _controller.resetAllDefaults(),
            ),
          ),
        ],
      ),
    ];
  }

  void _openGroupComposer([DockAppGroup? existing]) {
    setState(() {
      _editingGroupId = existing?.id;
      _groupNameController.text = existing?.name ?? '';
      _groupDraftApps
        ..clear()
        ..addAll(existing?.appIds ?? const <String>[]);
      _groupComposerOpen = true;
    });
  }

  void _saveGroupComposer() {
    final name = _groupNameController.text.trim();
    if (name.isEmpty) return;
    final id =
        _editingGroupId ??
        'group_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    _controller.upsertAppGroup(
      DockAppGroup(
        id: id,
        name: name,
        appIds: _groupDraftApps.toList(growable: false),
      ),
    );
    setState(() {
      _groupComposerOpen = false;
      _editingGroupId = null;
      _groupNameController.clear();
      _groupDraftApps.clear();
    });
  }

  Widget _buildAppGroupsSection(BuildContext context, DockSettings settings) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    return KitSettingsSection(
      title: _t('App Folders', '应用分组文件夹'),
      note: _t(
        'Group multiple apps into a single 2×2 Dock folder tile that expands into a grid on tap.',
        '将多个应用归拢为一个 2×2 缩略图标分组，点击展开应用网格。',
      ),
      children: <Widget>[
        if (settings.appGroups.isEmpty && !_groupComposerOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(
              _t('No app folders yet.', '还没有应用分组文件夹。'),
              style: KitSettingsType.caption(context),
            ),
          ),
        for (final group in settings.appGroups)
          KitSettingsRow(
            leading: Icon(Icons.apps_rounded, size: 18, color: accent),
            label: group.name,
            note: _t(
              '${group.appIds.length} apps',
              '${group.appIds.length} 个应用',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Edit', '编辑'),
                  onTap: () => _openGroupComposer(group),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: () {
                    if (_editingGroupId == group.id) {
                      setState(() {
                        _groupComposerOpen = false;
                        _editingGroupId = null;
                      });
                    }
                    _controller.removeAppGroup(group.id);
                  },
                ),
              ],
            ),
          ),
        if (_groupComposerOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _editingGroupId == null
                      ? _t('New App Folder', '新建应用分组')
                      : _t('Edit App Folder', '编辑应用分组'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _groupNameController,
                  hint: _t('Folder name (e.g. Productivity)', '分组名称（如 效率工具）'),
                  autofocus: true,
                  maxLength: 40,
                  onSubmitted: _saveGroupComposer,
                ),
                const SizedBox(height: 10),
                Text(
                  _t('Select pinned apps to include:', '选择要放入分组的已固定应用：'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final pin in settings.pinned)
                      KitSettingsChip(
                        label: pin.name,
                        selected: _groupDraftApps.contains(pin.id),
                        onTap: () => setState(() {
                          if (!_groupDraftApps.remove(pin.id)) {
                            _groupDraftApps.add(pin.id);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: _t('Cancel', '取消'),
                      onTap: () => setState(() {
                        _groupComposerOpen = false;
                        _editingGroupId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: _editingGroupId == null
                          ? _t('Create Folder', '创建分组')
                          : _t('Save', '保存'),
                      primary: true,
                      onTap: _saveGroupComposer,
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          KitSettingsActionRow(
            icon: Icons.create_new_folder_outlined,
            label: _t('Create app folder…', '新建应用分组文件夹…'),
            onTap: () => _openGroupComposer(),
          ),
      ],
    );
  }

  void _openShortcutComposer([DockCustomShortcut? existing]) {
    setState(() {
      _editingShortcutId = existing?.id;
      _shortcutLabelController.text = existing?.label ?? '';
      _shortcutCommandController.text = existing?.command ?? '';
      _shortcutIcon = existing?.iconName ?? 'terminal';
      _shortcutIsUrl = existing?.isUrl ?? false;
      _shortcutComposerOpen = true;
    });
  }

  void _saveShortcutComposer() {
    final cmd = _shortcutCommandController.text.trim();
    if (cmd.isEmpty) return;
    final label = _shortcutLabelController.text.trim().isEmpty
        ? cmd
        : _shortcutLabelController.text.trim();
    final id =
        _editingShortcutId ??
        'shortcut_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    _controller.addCustomShortcut(
      DockCustomShortcut(
        id: id,
        label: label,
        command: cmd,
        iconName: _shortcutIcon,
        isUrl: _shortcutIsUrl,
      ),
    );
    setState(() {
      _shortcutComposerOpen = false;
      _editingShortcutId = null;
      _shortcutLabelController.clear();
      _shortcutCommandController.clear();
    });
  }

  Widget _buildCustomShortcutsSection(
    BuildContext context,
    DockSettings settings,
  ) {
    final theme = context.shellTheme;
    const iconOptions = <(String id, String en, String zh)>[
      ('terminal', 'Terminal', '终端'),
      ('globe', 'Web / URL', '网页'),
      ('code', 'Code', '代码'),
      ('bolt', 'Script', '脚本'),
      ('folder', 'Folder', '目录'),
      ('play', 'Run', '运行'),
      ('settings', 'Tool', '工具'),
      ('screenshot', 'Capture', '截图'),
      ('music', 'Media', '媒体'),
      ('search', 'Search', '搜索'),
    ];
    return KitSettingsSection(
      title: _t('Custom Shortcuts', '自定义快捷方式'),
      note: _t(
        'Pin shell commands, scripts, or web URLs directly onto the Dock.',
        '将终端命令、脚本或网页链接直接固定到程序坞。',
      ),
      children: <Widget>[
        if (settings.customShortcuts.isEmpty && !_shortcutComposerOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(
              _t('No custom shortcuts yet.', '还没有自定义快捷方式。'),
              style: KitSettingsType.caption(context),
            ),
          ),
        for (final shortcut in settings.customShortcuts)
          KitSettingsRow(
            leading: Icon(
              shortcut.isUrl && shortcut.iconName == 'terminal'
                  ? Icons.public_rounded
                  : dockShortcutIcon(shortcut.iconName),
              size: 18,
              color: KitStyle.of(context).accent(theme),
            ),
            label: shortcut.label,
            note: shortcut.isUrl
                ? 'URL · ${shortcut.command}'
                : shortcut.command,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Edit', '编辑'),
                  onTap: () => _openShortcutComposer(shortcut),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: () {
                    if (_editingShortcutId == shortcut.id) {
                      setState(() {
                        _shortcutComposerOpen = false;
                        _editingShortcutId = null;
                      });
                    }
                    _controller.removeCustomShortcut(shortcut.id);
                  },
                ),
              ],
            ),
          ),
        if (_shortcutComposerOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _editingShortcutId == null
                      ? _t('New Shortcut', '新建快捷方式')
                      : _t('Edit Shortcut', '编辑快捷方式'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _shortcutLabelController,
                  hint: _t('Label (e.g. Terminal)', '名称（如 终端）'),
                  autofocus: true,
                  maxLength: 60,
                  onSubmitted: _saveShortcutComposer,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _shortcutCommandController,
                  hint: _t(
                    'Command or URL (e.g. foot, https://...)',
                    '命令或网址（如 foot、https://…）',
                  ),
                  autofocus: false,
                  maxLength: 240,
                  onSubmitted: _saveShortcutComposer,
                ),
                const SizedBox(height: 8),
                KitSettingsToggle(
                  label: _t('Open as web URL / path', '作为网址或路径打开'),
                  value: _shortcutIsUrl,
                  onChanged: (v) => setState(() {
                    _shortcutIsUrl = v;
                    if (v && _shortcutIcon == 'terminal') {
                      _shortcutIcon = 'globe';
                    }
                  }),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final entry in iconOptions)
                      KitSettingsChip(
                        label: _t(entry.$2, entry.$3),
                        icon: dockShortcutIcon(entry.$1),
                        selected: _shortcutIcon == entry.$1,
                        onTap: () => setState(() => _shortcutIcon = entry.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: _t('Cancel', '取消'),
                      onTap: () => setState(() {
                        _shortcutComposerOpen = false;
                        _editingShortcutId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: _editingShortcutId == null
                          ? _t('Add Shortcut', '添加快捷方式')
                          : _t('Save', '保存'),
                      primary: true,
                      onTap: _saveShortcutComposer,
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          KitSettingsActionRow(
            icon: Icons.add_circle_outline_rounded,
            label: _t('Add custom command or URL…', '添加自定义命令或网址…'),
            onTap: () => _openShortcutComposer(),
          ),
      ],
    );
  }

  Widget _buildBrowser(BuildContext context) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final path = _browsePath ?? _home();
    final directories = DockExtras.listDirectories(path);
    final visible = <String>[
      for (final directory in directories)
        if (_showHidden || !_basename(directory).startsWith('.')) directory,
    ];
    final files = DockExtras.listFiles(path, hidden: _showHidden);
    final parent = _parentOf(path);
    final browserPresets = DockExtras.presetFolders();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 10),
          child: Row(
            children: <Widget>[
              KitSettingsButton(
                label: _t('Back', '返回'),
                icon: Icons.arrow_back_rounded,
                onTap: () => setState(() => _browsePath = null),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.caption(context),
                ),
              ),
              const SizedBox(width: 12),
              KitSettingsButton(
                label: _t('Add this folder', '添加此文件夹'),
                icon: Icons.add_rounded,
                primary: true,
                onTap: () {
                  final label = folderLabel(
                    path,
                    home: _home(),
                    homeLabel: _t('Home', '主目录'),
                  );
                  _controller.addFolder(DockFolder(path: path, label: label));
                  setState(() => _browsePath = null);
                },
              ),
            ],
          ),
        ),
        SizedBox(height: 1, child: ColoredBox(color: colors.hairline)),
        Expanded(
          child: KitSettingsScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
            children: <Widget>[
              if (browserPresets.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final preset in browserPresets)
                        KitSettingsChip(
                          label: _t(preset.en, preset.zh),
                          icon: Icons.folder_special_outlined,
                          selected:
                              normalizeFolderPath(path) ==
                              normalizeFolderPath(preset.path),
                          onTap: () => setState(() => _browsePath = preset.path),
                        ),
                    ],
                  ),
                ),
              KitSettingsSection(
                children: <Widget>[
                  KitSettingsToggle(
                    label: _t('Show hidden items', '显示隐藏项'),
                    value: _showHidden,
                    onChanged: (v) => setState(() => _showHidden = v),
                  ),
                  if (parent != null)
                    KitSettingsActionRow(
                      icon: Icons.drive_file_move_outline,
                      label: '..',
                      onTap: () => setState(() => _browsePath = parent),
                    ),
                  for (final directory in visible)
                    KitSettingsActionRow(
                      icon: Icons.folder_outlined,
                      label: _basename(directory),
                      onTap: () => setState(() => _browsePath = directory),
                    ),
                  for (final file in files)
                    KitSettingsRow(
                      leading: Icon(
                        stackFileIcon(file),
                        size: 16,
                        color: stackFileColor(file),
                      ),
                      label: _basename(file),
                      onTap: () {
                        _controller.addFile(
                          DockFile(path: file, label: _basename(file)),
                        );
                        setState(() => _browsePath = null);
                      },
                      trailing: Pressable(
                        onTap: () {
                          _controller.addFile(
                            DockFile(path: file, label: _basename(file)),
                          );
                          setState(() => _browsePath = null);
                        },
                        child: Text(
                          _t('Add', '添加'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(theme),
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  if (visible.isEmpty && files.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 28,
                      ),
                      child: Text(
                        _t(
                          'No folders or files here.',
                          '这里没有可添加的子文件夹或文件。',
                        ),
                        textAlign: TextAlign.center,
                        style: KitSettingsType.caption(context),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _basename(String path) {
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final index = trimmed.lastIndexOf('/');
    if (index < 0) return trimmed;
    final name = trimmed.substring(index + 1);
    return name.isEmpty ? '/' : name;
  }

  static String? _parentOf(String path) {
    if (path == '/' || path.isEmpty) return null;
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final index = trimmed.lastIndexOf('/');
    if (index <= 0) return '/';
    return trimmed.substring(0, index);
  }
}
