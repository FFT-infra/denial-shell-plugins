import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/mac_kit.dart' show macBlue, macPurple;
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_module_engine/manifest_settings_form.dart'
    show bindShellSettingsBlueprintSync;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart' show KitPartGestures;
import 'package:denial_services/tray_names.dart';
import 'package:flutter/material.dart' show Colors, Icons, Material;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_segments.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../island/island.dart'
    show
        islandHomeActionCatalog,
        islandHomeActions,
        islandHomeModuleId,
        setIslandHomeActions,
        setIslandHomeModuleId;
import '../island/island_options.dart';
import '../l10n.dart';
import '../surface/shell_manifest_work_area.dart';
import '../system_menu_icon.dart';
import '../tray_fold_bar.dart'
    show canonicalTrayItemKey, showTrayItemTierMenu, trayFoldModeLabel;
import 'part_drop.dart';
import 'settings_tray_studio_card.dart';
import 'shell_appearance_hub.dart';
import 'shell_bar_hub.dart';
import 'shell_displays_windows_hub.dart';
import 'shell_home_hub.dart';
import 'shell_notifications_hub.dart';

part 'bar_layout_page.dart';
part 'bar_layout_sections.dart';
part 'bar_layout_sketch.dart';
part 'bar_island_workspaces_page.dart';
part 'bar_workspaces_page.dart';
part 'bar_items_page.dart';
part 'bar_items_tray_tiers.dart';
part 'bar_items_tray_collapse.dart';
part 'bar_items_extras_section.dart';
part 'bar_settings_parts.dart';
part 'bar_settings_preview_card.dart';

/// Canonical Desktop hubs registered by `denial_topbar_ui` inside Shell
/// Settings (all legacy `bar.*`, `bar.look`, `shell.presets`, and `shell.scripts`
/// deep links resolve transparently via `kitSettingsPageAliases`).
const List<String> barSettingsPageIds = <String>[
  'shell.home',
  'shell.appearance',
  'shell.bar',
];

List<KitSettingsPage>? _barPages;
ShellServices? _registeredBarServices;

/// Registers the 3 canonical Desktop hubs owned by `denial_topbar_ui`:
/// 1. `shell.home` ("Desktop Style" / "桌面风格")
/// 2. `shell.appearance` ("Appearance & Theme" / "外观与主题")
/// 3. `shell.bar` ("Status Bar & Desktop" / "状态栏与桌面")
void registerBarSettingsPages(ShellServices services) {
  if (identical(_registeredBarServices, services)) return;
  _registeredBarServices = services;
  bindShellSettingsBlueprintSync();
  kitSettingsCommands.register(<KitSettingsQuickCommand>[
    KitSettingsQuickCommand(
      id: 'quick.theme_toggle',
      label: 'Toggle Dark / Light Mode',
      zhLabel: '切换深色 / 浅色模式',
      subtitle: 'Switch system color scheme immediately',
      zhSubtitle: '立即切换系统深浅色外观',
      iconName: 'moon.fill',
      keywords: const <String>['dark', 'light', 'theme', '深色', '浅色', '暗黑'],
      onExecute: () => unawaited(
        shellActions.dispatch(const ShellActionEnvelope(id: 'theme.toggle')),
      ),
    ),
    KitSettingsQuickCommand(
      id: 'quick.night_light',
      label: 'Toggle Night Light',
      zhLabel: '开关护眼夜览',
      subtitle: 'Warm color temperature filter',
      zhSubtitle: '立即开关护眼暖色温滤镜',
      iconName: 'sun.max.fill',
      keywords: const <String>['night light', 'kelvin', 'warm', '夜览', '护眼', '色温'],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(id: 'display.toggle_night_light'),
        ),
      ),
    ),
    KitSettingsQuickCommand(
      id: 'quick.preset_mac',
      label: 'Switch to macOS Style',
      zhLabel: '切换为 macOS 风格',
      subtitle: 'Top menu bar, Dynamic Island & floating Dock',
      zhSubtitle: '顶部状态栏、灵动岛与悬浮程序坞',
      iconName: 'laptopcomputer',
      keywords: const <String>['mac', 'macos', 'preset', 'style', '苹果', '预设'],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(
            id: 'shell.apply_manifest',
            params: <String, Object?>{'manifestId': 'mac'},
          ),
        ),
      ),
    ),
    KitSettingsQuickCommand(
      id: 'quick.preset_windows',
      label: 'Switch to Windows 11 Style',
      zhLabel: '切换为 Windows 11 风格',
      subtitle: 'Bottom taskbar, Start menu & overflow tray grid',
      zhSubtitle: '底部任务栏、开始菜单与溢出托盘方格',
      iconName: 'rectangle.3.group',
      keywords: const <String>['windows', 'win11', 'taskbar', 'preset', '任务栏'],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(
            id: 'shell.apply_manifest',
            params: <String, Object?>{'manifestId': 'windows'},
          ),
        ),
      ),
    ),
    KitSettingsQuickCommand(
      id: 'quick.edit_mode',
      label: 'Enter Live Desktop Studio',
      zhLabel: '进入实时桌面工坊',
      subtitle: 'Drag & arrange bars, dock, and desktop widgets live',
      zhSubtitle: '直接拖拽排列顶栏、程序坞与桌面小组件',
      iconName: 'paintbrush.fill',
      keywords: const <String>['edit', 'desktop', 'widgets', 'layout', 'studio', '编辑', '工坊', '小组件'],
      onExecute: () {
        closeKitSettings();
        kitDesktopEditMode.value = true;
      },
    ),
  ]);
  kitSettingsToggles.registerAll(<KitSettingsToggleEntry>[
    KitSettingsToggleEntry(
      id: 'toggle.dynamic_wallpaper',
      pageId: 'shell.appearance',
      tabId: 'wallpaper',
      label: 'Dynamic Wallpaper Protocol',
      zhLabel: '动态壁纸联动',
      keywords: const <String>['video', 'wallpaper', '动态壁纸', '壁纸'],
      read: () => kitDynamicWallpaperEnabled.value,
      write: (v) => kitDynamicWallpaperEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.monitor_sync',
      pageId: 'shell.bar',
      tabId: 'surfaces',
      label: 'Sync Bar Across Displays',
      zhLabel: '多屏同步状态栏',
      keywords: const <String>['monitor', 'display', 'sync', '多屏', '同步'],
      read: () => kitMonitorSyncEnabled.value,
      write: (v) => kitMonitorSyncEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.dock_enabled',
      pageId: 'shell.dock',
      tabId: 'behavior',
      label: 'Show Dock',
      zhLabel: '显示程序坞',
      keywords: const <String>['dock', 'taskbar', '程序坞', '任务栏'],
      read: () => kitDockEnabled.value,
      write: (v) => kitDockEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.glass_battery_saver',
      pageId: 'shell.appearance',
      tabId: 'motion',
      label: 'Glass Battery Saver',
      zhLabel: '低电量降级玻璃效果',
      keywords: const <String>['battery', 'glass', 'blur', '省电', '模糊'],
      read: () => kitGlassBatterySaver.value,
      write: (v) => kitGlassBatterySaver.value = v,
    ),
  ]);
  final pages = _barPages ??= <KitSettingsPage>[
    KitSettingsPage(
      id: 'shell.home',
      groupId: 'appearance',
      order: 100,
      icon: Icons.auto_awesome_mosaic_rounded,
      colour: macBlue,
      title: (context) => kitTr(context, 'Desktop Style'),
      group: (context) => kitIsChinese(context) ? '外观与桌面' : 'Appearance & Desktop',
      subtitle: (context) => kitIsChinese(context)
          ? '一键切换桌面风格并支持 15 秒安全试穿，也可备份或还原配置快照。'
          : 'Switch desktop styles with 15-second Try-On preview, or back up and restore snapshots.',
      keywords: const <String>[
        'preset',
        'presets',
        'shell',
        'shells',
        'gallery',
        'tryon',
        'clone',
        'snapshot',
        'import',
        'export',
        'backup',
        'reset',
        'mac',
        'denial',
        'caelestia',
        'dms',
        'noctalia',
        '预设',
        '壳包',
        '画廊',
        '试穿',
        '克隆',
        '快照',
        '导入',
        '导出',
        '重置',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Built-in Desktop Styles & Presets',
          zhLabel: '内置桌面风格与预设画廊',
          section: 'Style Gallery',
          zhSection: '桌面风格画廊',
          tabId: 'gallery',
          focusId: 'home.presets',
          keywords: <String>['mac', 'denial', 'noctalia', 'dms', 'caelestia', 'plasma', 'gnome', 'windows', '预设', '风格', '壳包'],
        ),
        KitSettingsSearchItem(
          label: 'Save as My Style & Custom Packs',
          zhLabel: '另存为我的风格与自定义风格包',
          section: 'Style Gallery',
          zhSection: '桌面风格画廊',
          tabId: 'gallery',
          focusId: 'home.style_status',
          keywords: <String>['tryon', 'clone', 'quickjs', 'shells', 'save', 'style', '试穿', '克隆', '另存为', '微调'],
        ),
        KitSettingsSearchItem(
          label: 'Import, Export & Reset Snapshots',
          zhLabel: '导入导出配置包与恢复默认',
          section: 'Snapshots & Backup',
          zhSection: '快照与备份',
          tabId: 'snapshots',
          focusId: 'home.snapshots',
          keywords: <String>['import', 'export', 'bundle', 'reset', 'snapshot', '导入', '导出', '备份'],
        ),
      ],
      builder: (_) => const ShellHomeHubPage(),
    ),
    KitSettingsPage(
      id: 'shell.appearance',
      groupId: 'appearance',
      order: 110,
      icon: BarIcons.paintbrushFill,
      colour: macPurple,
      title: (context) => kitTr(context, 'Appearance & Theme'),
      group: (context) => kitIsChinese(context) ? '外观与桌面' : 'Appearance & Desktop',
      subtitle: (context) => kitIsChinese(context)
          ? '调整壁纸与自动取色、玻璃通透质感、字体缩放，以及常用应用联动配色。'
          : 'Tune wallpapers, dynamic colors, glass surfaces, typography, and app color sync.',
      keywords: const <String>[
        'appearance',
        'look',
        'theme',
        'wallpaper',
        'hct',
        'palette',
        'dark',
        'light',
        'accent',
        'font',
        'glass',
        'liquid glass',
        'frost',
        'refraction',
        'blur',
        'material',
        'motion',
        'scale',
        'spring',
        'corner',
        'templates',
        'kitty',
        'alacritty',
        'ghostty',
        'gtk',
        'qt',
        'gsettings',
        'omni',
        'launcher',
        'spotlight',
        'bento',
        '外观',
        '主题',
        '壁纸',
        '配色',
        '深色',
        '浅色',
        '强调色',
        '字体',
        '材质',
        '液态玻璃',
        '模糊',
        '动效',
        '缩放',
        '圆角',
        '模板',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Wallpaper Gallery & 26-Role HCT Palette',
          zhLabel: '壁纸选择器与 26 色阶 HCT 色卡',
          section: 'Wallpaper & Colors',
          zhSection: '壁纸与配色',
          tabId: 'wallpaper',
          focusId: 'appearance.wallpaper',
          keywords: <String>['wallpaper', 'hct', 'cam16', 'dark', 'light', 'accent', 'font', '壁纸', '配色', '字体'],
        ),
        KitSettingsSearchItem(
          label: 'Visual Look & Liquid Glass Material',
          zhLabel: '视觉外观、表面材质与液态玻璃光学',
          section: 'Visuals & Material',
          zhSection: '视觉与材质',
          tabId: 'material',
          focusId: 'appearance.material',
          keywords: <String>['look', 'glass', 'frost', 'refraction', 'rim', 'blur', 'control center', 'widget cards', '外观', '玻璃', '材质'],
        ),
        KitSettingsSearchItem(
          label: 'Backdrop Saturation & Battery Saver',
          zhLabel: '背景饱和度与低电量玻璃省电模式',
          section: 'Visuals & Material',
          zhSection: '视觉与材质',
          tabId: 'material',
          focusId: 'appearance.material',
          keywords: <String>['saturation', 'saturation behind', 'battery saver', 'low battery', 'power saving', 'blur', '饱和度', '省电', '低电量'],
        ),
        KitSettingsSearchItem(
          label: 'Built-in Omni Launcher & Skin',
          zhLabel: '内置全能启动器与布局皮肤',
          section: 'Visuals & Material',
          zhSection: '视觉与材质',
          tabId: 'material',
          focusId: 'appearance.omni',
          keywords: <String>['omni', 'launcher', 'spotlight', 'bento', 'grid', '启动器', '搜索'],
        ),
        KitSettingsSearchItem(
          label: 'Shell Scale, Motion Speed & Screen Corners',
          zhLabel: '全局界面缩放、动效节奏与屏幕圆角',
          section: 'Motion & Scale',
          zhSection: '动效与缩放',
          tabId: 'motion',
          keywords: <String>['scale', 'speed', 'spring', 'screen corners', 'radius', '缩放', '动效', '屏幕圆角'],
        ),
        KitSettingsSearchItem(
          label: '13-App System Theming & gsettings Sync',
          zhLabel: '13 款常用应用一键换肤与备份恢复',
          section: 'App Theming',
          zhSection: '应用换肤',
          tabId: 'templates',
          focusId: 'appearance.templates',
          keywords: <String>['kitty', 'alacritty', 'ghostty', 'foot', 'wezterm', 'gtk3', 'gtk4', 'qt', 'btop', 'fuzzel', 'rofi', 'hyprland', 'niri', 'symlink', 'gsettings', 'backup', '模板', '换肤', '回滚'],
        ),
      ],
      builder: (_) => const ShellAppearanceHubPage(),
    ),
    KitSettingsPage(
      id: 'shell.bar',
      groupId: 'appearance',
      order: 120,
      icon: BarIcons.rectangle3,
      colour: const Color(0xff30a46c),
      title: (context) => kitTr(context, 'Status Bar & Desktop'),
      group: (context) => kitIsChinese(context) ? '外观与桌面' : 'Appearance & Desktop',
      subtitle: (context) => kitIsChinese(context)
          ? '调整顶栏位置、状态项排布、托盘收纳、灵动岛与桌面小组件。'
          : 'Arrange bar position, status items, tray folding, Dynamic Island, and desktop widgets.',
      sidebarChildrenBuilder: (context) {
        final zh = kitIsChinese(context);
        final bars = shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.bar);
        final islands = shellSurfaceInstances.ofKind(
          ShellSurfaceInstanceKind.island,
        );
        return <KitSettingsSidebarChild>[
          for (final inst in <ShellSurfaceInstanceConfig>[...bars, ...islands])
            KitSettingsSidebarChild(
              label: inst.name.isNotEmpty
                  ? inst.name
                  : (inst.kind == ShellSurfaceInstanceKind.island
                        ? (zh ? '独立灵动岛' : 'Island')
                        : (zh ? '顶栏实例' : 'Bar')),
              icon: inst.kind == ShellSurfaceInstanceKind.island
                  ? Icons.lens_blur_rounded
                  : Icons.view_stream_rounded,
              onTap: () => openKitSettingsPage(
                'shell.bar',
                tab: 'surfaces',
                focusId: 'instance.${inst.surfaceId}',
              ),
            ),
        ];
      },
      onAddSidebarChild: () {
        final id = shellSurfaceInstances.freshId(ShellSurfaceInstanceKind.bar);
        shellSurfaceInstances.upsert(
          ShellSurfaceInstanceConfig(
            surfaceId: id,
            kind: ShellSurfaceInstanceKind.bar,
            name: 'Bar $id',
          ),
        );
        openKitSettingsPage('shell.bar', tab: 'surfaces');
      },
      keywords: const <String>[
        'bar',
        'topbar',
        'menu bar',
        'surfaces',
        'desktop widget',
        'monitor',
        'layout',
        'edge',
        'autohide',
        'shape',
        'zones',
        'items',
        'clock',
        'tray',
        'bartender',
        'fold',
        'island',
        'lyrics',
        'workspaces',
        'overview',
        '顶栏',
        '桌面小组件',
        '多屏',
        '布局',
        '自动隐藏',
        '状态图标',
        '时钟',
        '托盘',
        '收纳',
        '灵动岛',
        '工作区',
        '总览',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Desktop Layer Widgets & Multi-Monitor Overrides',
          zhLabel: '桌面小组件管理与多屏独立配置',
          section: 'Desktop & Displays',
          zhSection: '桌面与多屏',
          tabId: 'surfaces',
          focusId: 'bar.desktop_widgets',
          keywords: <String>['desktop widget', 'clock', 'weather', 'media', 'note', 'monitor', 'top bar mode', '桌面小组件', '多屏'],
        ),
        KitSettingsSearchItem(
          label: 'Bar Edge, Auto-Hide & Zone Layout',
          zhLabel: '状态栏停靠边、自动隐藏与三区部件布局',
          section: 'Layout & Parts',
          zhSection: '布局与部件',
          tabId: 'layout',
          keywords: <String>['edge', 'autohide', 'zones', 'shape', 'strip', 'floating', 'islands', 'height', '布局', '自动隐藏', '高度'],
        ),
        KitSettingsSearchItem(
          label: 'Visual Tray Studio, Clock & Folding',
          zhLabel: '可视化托盘收纳工坊、时钟与状态项',
          section: 'Items & Folding',
          zhSection: '状态项与收纳',
          tabId: 'items',
          focusId: 'bar.tray_studio',
          keywords: <String>['clock', '24h', 'seconds', 'tray', 'fold', 'collapse', 'bartender', 'notification', '时钟', '托盘', '收纳', '工坊'],
        ),
        KitSettingsSearchItem(
          label: 'System Menu & About This System (Fastfetch)',
          zhLabel: '系统菜单图标与关于本机 (Fastfetch)',
          section: 'Items & Folding',
          zhSection: '状态项与收纳',
          tabId: 'items',
          keywords: <String>['system menu', 'about this system', 'about', 'fastfetch', 'hardware', 'logo', '系统菜单', '关于本机', '硬件信息'],
        ),
        KitSettingsSearchItem(
          label: 'Window Title, System Vitals & Clipboard',
          zhLabel: '窗口标题、系统监测与剪贴板状态项',
          section: 'Items & Folding',
          zhSection: '状态项与收纳',
          tabId: 'items',
          keywords: <String>['window title', 'vitals', 'system vitals', 'cpu', 'memory', 'clipboard', '窗口标题', '系统监测', '剪贴板'],
        ),
        KitSettingsSearchItem(
          label: 'Bar Gestures',
          zhLabel: '顶栏空白处手势',
          section: 'Items & Folding',
          zhSection: '状态项与收纳',
          tabId: 'items',
          keywords: <String>['bar gestures', 'gesture', 'double click', 'middle click', 'scroll', '手势', '双击', '滚轮'],
        ),
        KitSettingsSearchItem(
          label: 'Dynamic Island, Live Activities & Workspaces',
          zhLabel: '灵动岛实时活动与工作区总览',
          section: 'Island & Workspaces',
          zhSection: '灵动岛与工作区',
          tabId: 'island',
          keywords: <String>['island', 'lyrics', 'timer', 'notch', 'workspace', 'overview', '灵动岛', '歌词', '工作区', '总览'],
        ),
      ],
      builder: (_) => ShellBarHubPage(services: services),
    ),
    KitSettingsPage(
      id: 'shell.displays_windows',
      groupId: 'interaction',
      order: 140,
      icon: Icons.desktop_windows_rounded,
      colour: const Color(0xff32ade6),
      title: (context) => kitIsChinese(context) ? '显示与窗口' : 'Displays & Windows',
      group: (context) => kitIsChinese(context) ? '显示与交互' : 'Displays & Interaction',
      subtitle: (context) => kitIsChinese(context)
          ? '配置屏幕四角热区、按应用记住窗口浮动与工作区、多屏排布与窗口切换器。'
          : 'Configure screen hot corners, per-app window placement, multi-display layout, and window switcher.',
      keywords: const <String>[
        'display',
        'monitor',
        'window',
        'rules',
        'floating',
        'hot corner',
        'corners',
        'alt tab',
        'switcher',
        '显示',
        '多屏',
        '窗口',
        '规则',
        '热角',
        '切换器',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Screen Hot Corners',
          zhLabel: '屏幕四角热区触发',
          section: 'Hot Corners',
          zhSection: '屏幕热角',
          tabId: 'corners',
          keywords: <String>['hot corner', 'corner', '热角', '角落'],
        ),
        KitSettingsSearchItem(
          label: 'Per-App Window Placement Rules',
          zhLabel: '按应用记住窗口浮动与工作区',
          section: 'Window Rules',
          zhSection: '窗口规则',
          tabId: 'windows',
          keywords: <String>['window', 'float', 'workspace', 'rule', '窗口', '浮动', '规则'],
        ),
        KitSettingsSearchItem(
          label: 'Multi-Display Layout & Scale',
          zhLabel: '多显示器排布与缩放',
          section: 'Displays',
          zhSection: '显示器',
          tabId: 'layout',
          keywords: <String>['display', 'monitor', 'scale', '显示器', '多屏'],
        ),
        KitSettingsSearchItem(
          label: 'Glass Window Switcher (Alt-Tab)',
          zhLabel: '玻璃窗口切换器',
          section: 'Switcher',
          zhSection: '窗口切换',
          tabId: 'switcher',
          keywords: <String>['switcher', 'alt tab', 'preview', '窗口切换'],
        ),
      ],
      builder: (_) => ShellDisplaysWindowsHubPage(services: services),
    ),
    KitSettingsPage(
      id: 'shell.notifications',
      groupId: 'interaction',
      order: 150,
      icon: Icons.notifications_active_rounded,
      colour: const Color(0xffff375f),
      title: (context) => kitIsChinese(context) ? '控制中心与通知' : 'Notifications & Control',
      group: (context) => kitIsChinese(context) ? '显示与交互' : 'Displays & Interaction',
      subtitle: (context) => kitIsChinese(context)
          ? '管理免打扰、通知过滤与历史、日历日程提醒以及控制中心磁贴。'
          : 'Manage Do Not Disturb, notification rules & history, calendar reminders, and Control Center tiles.',
      keywords: const <String>[
        'notification',
        'dnd',
        'do not disturb',
        'calendar',
        'ics',
        'reminder',
        'control center',
        '通知',
        '免打扰',
        '日历',
        '提醒',
        '控制中心',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Do Not Disturb & Notification Rules',
          zhLabel: '免打扰与通知过滤规则',
          section: 'Notifications',
          zhSection: '通知与免打扰',
          tabId: 'rules',
          keywords: <String>['dnd', 'mute', 'history', '免打扰', '通知'],
        ),
        KitSettingsSearchItem(
          label: 'Calendar Subscriptions & Reminders',
          zhLabel: '日历订阅与日程提醒',
          section: 'Calendar',
          zhSection: '日历与提醒',
          tabId: 'calendar',
          keywords: <String>['calendar', 'ics', 'valarm', '日历', '提醒'],
        ),
      ],
      builder: (_) => const ShellNotificationsHubPage(),
    ),
  ];
  kitSettingsPages.register(pages);
}

typedef _Save = void Function(BarSettings Function(BarSettings) change);

/// Public preset gallery wrapper used by `shell.home#gallery`.
class ShellPresetShelfView extends StatelessWidget {
  const ShellPresetShelfView({
    required this.settings,
    this.showTools = true,
    super.key,
  });

  final BarSettings settings;
  final bool showTools;

  @override
  Widget build(BuildContext context) =>
      _PresetShelf(settings: settings, showTools: showTools);
}

/// Public look tile wrapper used by `shell.appearance#material`.
class ShellLookCardTile extends StatelessWidget {
  const ShellLookCardTile({
    required this.look,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final KitStyle look;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _LookCard(
    look: look,
    label: label,
    selected: selected,
    onTap: onTap,
  );
}

/// Public Liquid Glass preview card wrapper used by `shell.appearance#material`.
class ShellLiquidGlassPreviewCard extends StatelessWidget {
  const ShellLiquidGlassPreviewCard({
    required this.frost,
    required this.useSystemGlass,
    super.key,
  });

  final double frost;
  final bool useSystemGlass;

  @override
  Widget build(BuildContext context) => _LiquidGlassPreviewCard(
    frost: frost,
    useSystemGlass: useSystemGlass,
  );
}

/// Embedded sub-view of Top Bar settings rendered inside `ShellBarHubPage`:
/// - `pageIndex == 1`: Layout & Parts (`_LayoutPage`)
/// - `pageIndex == 2`: Status Items, Clock & Collapsible Tray Folding
/// - `pageIndex == 3`: Dynamic Island + Workspaces & Overview
class BarSettingsPanel extends ConsumerStatefulWidget {
  const BarSettingsPanel({
    required this.pageIndex,
    this.services,
    super.key,
  });

  final ShellServices? services;
  final int pageIndex;

  @override
  ConsumerState<BarSettingsPanel> createState() => _BarSettingsPanelState();
}

class _BarSettingsPanelState extends ConsumerState<BarSettingsPanel> {
  final TextEditingController _trayFilterCtrl = TextEditingController();
  String _trayFilter = '';
  bool _trayFoldExpanded = false;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    trayNames.addListener(_changed);
    trayUsage.addListener(_changed);
    shellSurfaceRuntime.barModeState.addListener(_changed);
    shellSurfaceRuntime.trayState().addListener(_changed);
    kitDockEnabled.addListener(_changed);
  }

  @override
  void dispose() {
    _trayFilterCtrl.dispose();
    trayNames.removeListener(_changed);
    trayUsage.removeListener(_changed);
    shellSurfaceRuntime.barModeState.removeListener(_changed);
    shellSurfaceRuntime.trayState().removeListener(_changed);
    kitDockEnabled.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    void save(BarSettings Function(BarSettings) change) =>
        ref.read(barSettingsProvider.notifier).save(change);

    final body = switch (widget.pageIndex) {
      1 => <Widget>[_LayoutPage(settings: settings, save: save)],
      2 => _itemsAndClock(context, settings, save),
      _ => <Widget>[
        ..._island(context, settings, save),
        ..._workspaces(context, settings, save),
      ],
    };

    return KitSettingsScrollView(children: body);
  }

  static const Map<String, (String, IconData)> _statusItems =
      <String, (String, IconData)>{
        'tray': ('System tray', BarIcons.squareGrid),
        'wifi': ('Wi-Fi', BarIcons.wifi),
        'bluetooth': ('Bluetooth', BarIcons.bluetooth),
        'volume': ('Sound', BarIcons.speaker3Fill),
        'battery': ('Battery', BarIcons.batteryFull),
        'keyboard': ('Keyboard layout', BarIcons.globe),
        'search': ('Search', BarIcons.search),
        'clipboard': ('Clipboard History', BarIcons.clipboard),
        'notifications': ('Notifications', BarIcons.bellFill),
        'controlcenter': ('Control Center', BarIcons.sliderHorizontal3),
        'settings': ('Menu Bar Settings', BarIcons.gear),
      };

  void _refreshState(VoidCallback fn) => setState(fn);
}
