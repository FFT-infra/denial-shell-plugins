import 'dart:io';

import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_module_engine/kit_options_ui.dart'
    show
        KitContextMenuActionsEditor,
        KitMonitorOverridesEditor,
        KitPartGesturesEditor;
import 'package:denial_design/kit_palette.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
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

part 'dock_behavior_page.dart';
part 'dock_style_page.dart';
part 'dock_content_page.dart';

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
            '当前预设或桌面设置已隐藏程序坞。开启后即可在屏幕上显示并实时预览更改。',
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

  void _rebuild(VoidCallback fn) {
    if (mounted) setState(fn);
  }
}
