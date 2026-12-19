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
import '../desktop/desktop_icons_prefs.dart';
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
import 'shell_notifications_hub.dart';
import 'shell_profiles_and_advanced_pages.dart';
import 'shell_settings_schema_entries.dart';
import 'shell_system_page.dart';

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

/// Canonical flat entity-oriented Settings sections registered by
/// `denial_topbar_ui` (paired with `dock` from `denial_dock_ui` to form the
/// 9-section flat sidebar).
const List<String> barSettingsPageIds = <String>[
  'appearance',
  'bar',
  'control_center',
  'desktop',
  'launcher',
  'system',
  'profiles',
  'advanced',
];

List<KitSettingsPage>? _barPages;
ShellServices? _registeredBarServices;

/// Registers the flat entity-oriented Settings sections and single-schema
/// entries owned by `denial_topbar_ui`.
void registerBarSettingsPages(ShellServices services) {
  if (identical(_registeredBarServices, services)) return;
  _registeredBarServices = services;
  bindShellSettingsBlueprintSync();
  registerShellSettingSchemaEntries();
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
      label: 'Switch to macOS Liquid Glass',
      zhLabel: '切换为 macOS 液态玻璃',
      subtitle: 'Top menu bar, Dynamic Island and floating wave Dock',
      zhSubtitle: '顶部液态玻璃状态栏、灵动岛与波浪悬浮程序坞',
      iconName: 'laptopcomputer',
      keywords: const <String>['mac', 'macos', 'preset', 'profile', '苹果', '预设'],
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
      id: 'quick.preset_taskbar',
      label: 'Switch to Compact Taskbar',
      zhLabel: '切换为紧凑底部任务栏',
      subtitle: 'Bottom taskbar, Start menu and overflow tray grid',
      zhSubtitle: '底部紧凑任务栏、开始菜单与折叠托盘方格',
      iconName: 'rectangle.3.group',
      keywords: const <String>['taskbar', 'windows', 'preset', '任务栏'],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(
            id: 'shell.apply_manifest',
            params: <String, Object?>{'manifestId': 'taskbar'},
          ),
        ),
      ),
    ),
    KitSettingsQuickCommand(
      id: 'quick.edit_mode',
      label: 'Edit Desktop Layout',
      zhLabel: '实时编辑桌面布局',
      subtitle: 'Drag and arrange bars, dock, and desktop widgets live',
      zhSubtitle: '直接拖拽排列顶栏、程序坞与桌面小组件',
      iconName: 'paintbrush.fill',
      keywords: const <String>['edit', 'desktop', 'widgets', 'layout', '编辑', '布局', '小组件'],
      onExecute: () {
        closeKitSettings();
        kitDesktopEditMode.value = true;
      },
    ),
  ]);
  kitSettingsToggles.registerAll(<KitSettingsToggleEntry>[
    KitSettingsToggleEntry(
      id: 'toggle.dynamic_wallpaper',
      pageId: 'appearance',
      tabId: 'wallpaper',
      label: 'Dynamic Wallpaper Color Sync',
      zhLabel: '壁纸动态取色联动',
      keywords: const <String>['video', 'wallpaper', '动态壁纸', '壁纸'],
      read: () => kitDynamicWallpaperEnabled.value,
      write: (v) => kitDynamicWallpaperEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.monitor_sync',
      pageId: 'bar',
      tabId: 'surfaces',
      label: 'Sync Bar Across Displays',
      zhLabel: '多屏同步顶栏配置',
      keywords: const <String>['monitor', 'display', 'sync', '多屏', '同步'],
      read: () => kitMonitorSyncEnabled.value,
      write: (v) => kitMonitorSyncEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.dock_enabled',
      pageId: 'dock',
      tabId: 'behavior',
      label: 'Show Dock',
      zhLabel: '显示程序坞',
      keywords: const <String>['dock', 'taskbar', '程序坞', '任务栏'],
      read: () => kitDockEnabled.value,
      write: (v) => kitDockEnabled.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.glass_battery_saver',
      pageId: 'appearance',
      tabId: 'motion',
      label: 'Glass Battery Saver',
      zhLabel: '低电量降级玻璃效果',
      keywords: const <String>['battery', 'glass', 'blur', '省电', '模糊'],
      read: () => kitGlassBatterySaver.value,
      write: (v) => kitGlassBatterySaver.value = v,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.desktop_icons',
      pageId: 'displays_windows',
      tabId: 'desktop_icons',
      label: 'Show Desktop Icons',
      zhLabel: '显示桌面图标',
      keywords: const <String>['desktop', 'icons', 'files', '桌面图标', '桌面文件'],
      read: () => effectiveDesktopIconsEnabled(kitPreset.value),
      write: setKitDesktopIconsEnabled,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.desktop_trash',
      pageId: 'displays_windows',
      tabId: 'desktop_icons',
      label: 'Show Desktop Trash',
      zhLabel: '显示桌面废纸篓',
      keywords: const <String>['trash', 'recycle', '废纸篓', '回收站', '垃圾桶', '废纸框'],
      read: () => effectiveDesktopIconsShowTrash(kitPreset.value),
      write: setKitDesktopIconsShowTrash,
    ),
    KitSettingsToggleEntry(
      id: 'toggle.desktop_spring_load',
      pageId: 'displays_windows',
      tabId: 'desktop_icons',
      label: 'Spring-Loaded Desktop Folders',
      zhLabel: '悬停文件夹自动打开',
      keywords: const <String>[
        'spring',
        'folder',
        'hover',
        '悬停打开',
        '弹性文件夹',
        '倒计时',
      ],
      read: () => kitDesktopIconsSpringLoadFolders.value,
      write: setKitDesktopIconsSpringLoadFolders,
    ),
  ]);
  final pages = _barPages ??= <KitSettingsPage>[
    // 1. Appearance & Wallpaper
    KitSettingsPage(
      id: 'appearance',
      groupId: 'main',
      order: 10,
      icon: Icons.palette_rounded,
      colour: macPurple,
      title: (context) => kitIsChinese(context) ? '外观与壁纸' : 'Appearance & Wallpaper',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '调整壁纸动态取色、液态玻璃材质与圆角、动效缩放以及外部应用换肤。'
          : 'Tune wallpaper HCT palette, Liquid Glass material, motion pace, scale, and app themes.',
      keywords: const <String>[
        'appearance',
        'wallpaper',
        'theme',
        'glass',
        'blur',
        'hct',
        'motion',
        'scale',
        '外观',
        '壁纸',
        '玻璃',
        '主题',
        '动效',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Wallpaper & HCT Dynamic Color',
          zhLabel: '壁纸与 HCT 动态取色',
          section: 'Wallpaper',
          zhSection: '壁纸',
          tabId: 'wallpaper',
          focusId: 'appearance.wallpaper',
          keywords: <String>[
            'wallpaper',
            'hct',
            'palette',
            'color',
            '壁纸',
            '取色',
            '配色',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Look Presets & Glass Material',
          zhLabel: '主题预设与玻璃材质',
          section: 'Material',
          zhSection: '材质',
          tabId: 'material',
          focusId: 'appearance.material',
          keywords: <String>[
            'look',
            'preset',
            'glass',
            'blur',
            'frost',
            '材质',
            '玻璃',
            '模糊',
            '主题',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Motion Springs & Shell Scale',
          zhLabel: '动效弹簧与界面缩放',
          section: 'Motion',
          zhSection: '动效',
          tabId: 'motion',
          focusId: 'appearance.motion_speed',
          keywords: <String>[
            'motion',
            'animation',
            'spring',
            'scale',
            '动效',
            '动画',
            '缩放',
          ],
        ),
        KitSettingsSearchItem(
          label: 'External App Theme Sync (GTK / Kitty / VSCode)',
          zhLabel: '外部应用联动换肤',
          section: 'Templates',
          zhSection: '模板',
          tabId: 'templates',
          focusId: 'appearance.templates',
          keywords: <String>[
            'gtk',
            'kitty',
            'vscode',
            'template',
            'theme sync',
            '模板',
            '换肤',
          ],
        ),
      ],
      builder: (_) => const ShellAppearanceHubPage(),
    ),
    // 2. Top Bar & Dynamic Island
    KitSettingsPage(
      id: 'bar',
      groupId: 'main',
      order: 20,
      icon: BarIcons.rectangle3,
      colour: const Color(0xff30a46c),
      title: (context) => kitIsChinese(context) ? '顶栏与灵动岛' : 'Top Bar & Island',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '所见即所得调整顶栏模块排布、时钟与托盘收纳，以及灵动岛交互。'
          : 'Arrange top bar modules visually, tune clock and tray folding, and configure Dynamic Island.',
      sidebarChildrenBuilder: (context) {
        final zh = kitIsChinese(context);
        final bars = shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.bar);
        final islands = shellSurfaceInstances.ofKind(
          ShellSurfaceInstanceKind.island,
        );
        final combined = <ShellSurfaceInstanceConfig>[...bars, ...islands];
        if (combined.length <= 1) return const <KitSettingsSidebarChild>[];
        return <KitSettingsSidebarChild>[
          for (final inst in combined)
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
                'bar',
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
        openKitSettingsPage(
          'bar',
          tab: 'surfaces',
          focusId: 'instance.$id',
        );
      },
      keywords: const <String>[
        'bar',
        'topbar',
        'clock',
        'tray',
        'island',
        'workspaces',
        '顶栏',
        '状态栏',
        '时钟',
        '托盘',
        '灵动岛',
        '工作区',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Bar Position, Height & Auto-Hide',
          zhLabel: '顶栏位置、高度与自动隐藏',
          section: 'Layout',
          zhSection: '布局',
          tabId: 'layout',
          keywords: <String>[
            'position',
            'edge',
            'height',
            'padding',
            'autohide',
            '位置',
            '高度',
            '自动隐藏',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Tray Folding, Clock & Status Items',
          zhLabel: '托盘收纳、时钟与状态图标',
          section: 'Items',
          zhSection: '项目',
          tabId: 'items',
          focusId: 'bar.tray_studio',
          keywords: <String>[
            'tray',
            'clock',
            'status item',
            'menu bar',
            '托盘',
            '时钟',
            '状态图标',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Dynamic Island & Workspaces',
          zhLabel: '灵动岛与工作区',
          section: 'Island',
          zhSection: '灵动岛',
          tabId: 'island',
          focusId: 'bar.island',
          keywords: <String>[
            'island',
            'live activity',
            'workspace',
            '灵动岛',
            '实时活动',
            '工作区',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Bar Instances, Desktop Widgets & Per-Display Overrides',
          zhLabel: '顶栏实例、桌面小组件与单屏覆盖',
          section: 'Surfaces',
          zhSection: '表面',
          tabId: 'surfaces',
          focusId: 'bar.desktop_widgets',
          keywords: <String>[
            'instance',
            'desktop widget',
            'monitor override',
            '实例',
            '小组件',
            '单屏',
          ],
        ),
      ],
      builder: (_) => ShellBarHubPage(services: services),
    ),
    // 4. Control Center & Notifications (macOS CC appearance preserved)
    KitSettingsPage(
      id: 'control_center',
      groupId: 'main',
      order: 40,
      icon: Icons.notifications_active_rounded,
      colour: const Color(0xffff375f),
      title: (context) =>
          kitIsChinese(context) ? '控制中心与通知' : 'Control Center & Notifications',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '管理控制中心磁贴排布、免打扰、通知规则与历史以及日历日程提醒。'
          : 'Configure Control Center tile grid, Do Not Disturb, notification rules, and calendar reminders.',
      keywords: const <String>[
        'control center',
        'tiles',
        'notification',
        'dnd',
        'calendar',
        '控制中心',
        '磁贴',
        '通知',
        '免打扰',
        '日历',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Control Center Tile Grid & Sizes',
          zhLabel: '控制中心磁贴排布与尺寸',
          section: 'Tiles',
          zhSection: '快捷磁贴',
          tabId: 'tiles',
          focusId: 'control_center.tiles',
          keywords: <String>[
            'tiles',
            'grid',
            'layout',
            'size',
            'custom tile',
            '磁贴',
            '排布',
            '尺寸',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Do Not Disturb, History & Filter Rules',
          zhLabel: '免打扰、通知历史与过滤规则',
          section: 'Notifications',
          zhSection: '通知',
          tabId: 'notifications',
          keywords: <String>[
            'dnd',
            'do not disturb',
            'history',
            'rules',
            'banner',
            '免打扰',
            '通知历史',
            '规则',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Calendar Subscriptions & Reminders',
          zhLabel: '日历订阅与提醒',
          section: 'Calendar',
          zhSection: '日历',
          tabId: 'calendar',
          keywords: <String>[
            'calendar',
            'ics',
            'caldav',
            'reminder',
            '日历',
            '订阅',
            '提醒',
          ],
        ),
      ],
      builder: (_) => const ShellNotificationsHubPage(),
    ),
    // 5. Desktop & Windows
    KitSettingsPage(
      id: 'desktop',
      groupId: 'main',
      order: 50,
      icon: Icons.monitor_rounded,
      colour: const Color(0xff0a84ff),
      title: (context) => kitIsChinese(context) ? '桌面与窗口' : 'Desktop & Windows',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '管理多显示器排布、色彩与伽马、窗口规则与屏幕热角。'
          : 'Configure multi-display layout, color grading, window rules, and screen hot corners.',
      keywords: const <String>[
        'desktop',
        'display',
        'monitor',
        'window',
        'rules',
        'hot corner',
        '桌面',
        '显示器',
        '窗口',
        '规则',
        '热角',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Display Arrangement, Resolution & Scale',
          zhLabel: '显示器排布、分辨率与缩放',
          section: 'Displays',
          zhSection: '显示器',
          tabId: 'layout',
          keywords: <String>[
            'display',
            'monitor',
            'resolution',
            'scale',
            'arrangement',
            '显示器',
            '分辨率',
            '缩放',
            '排布',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Color Temperature, Gamma & LUT',
          zhLabel: '色温、伽马与色彩配置',
          section: 'Color',
          zhSection: '色彩',
          tabId: 'color',
          keywords: <String>[
            'color',
            'gamma',
            'temperature',
            'lut',
            'icc',
            '色彩',
            '伽马',
            '色温',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Hot Corners',
          zhLabel: '屏幕热角',
          section: 'Interaction',
          zhSection: '交互',
          tabId: 'corners',
          keywords: <String>['hot corner', 'corner', 'gesture', '热角', '手势'],
        ),
        KitSettingsSearchItem(
          label: 'Window Rules',
          zhLabel: '窗口规则',
          section: 'Windows',
          zhSection: '窗口',
          tabId: 'windows',
          keywords: <String>[
            'window rule',
            'float',
            'tile',
            'workspace',
            '窗口规则',
            '浮动',
            '平铺',
          ],
        ),
      ],
      builder: (_) => ShellDisplaysWindowsHubPage(services: services),
    ),
    // 6. Launcher & Shortcuts
    KitSettingsPage(
      id: 'launcher',
      groupId: 'main',
      order: 60,
      icon: Icons.keyboard_command_key_rounded,
      colour: const Color(0xff5e5ce6),
      title: (context) =>
          kitIsChinese(context) ? '启动器与快捷键' : 'Launcher & Shortcuts',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '配置启动器、全局快捷键与顶栏/程序坞右键快捷动作。'
          : 'Configure launcher behavior, global keybindings, and Bar/Dock context menu actions.',
      keywords: const <String>[
        'launcher',
        'shortcut',
        'keybinding',
        'context menu',
        '启动器',
        '快捷键',
        '右键',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Use Built-in Omni Launcher',
          zhLabel: '使用内置全能启动器',
          section: 'Launcher',
          zhSection: '启动器',
          focusId: 'launcher.use_builtin',
          keywords: <String>[
            'omni launcher',
            'builtin',
            'spotlight',
            '启动器',
            '内置',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Launcher Skin & Layout',
          zhLabel: '启动器皮肤与布局',
          section: 'Launcher',
          zhSection: '启动器',
          focusId: 'launcher.skin',
          keywords: <String>[
            'skin',
            'spotlight',
            'bento',
            'grid',
            '皮肤',
            '便当',
            '网格',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Global Shortcuts & Keybindings',
          zhLabel: '全局快捷键与键位绑定',
          section: 'Shortcuts',
          zhSection: '快捷键',
          keywords: <String>[
            'shortcut',
            'keybinding',
            'hotkey',
            '快捷键',
            '键位',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Bar & Dock Right-Click Actions',
          zhLabel: '顶栏与程序坞右键动作',
          section: 'Context Menu',
          zhSection: '右键菜单',
          focusId: 'launcher.bar_menu',
          keywords: <String>[
            'context menu',
            'right click',
            'action',
            '右键',
            '菜单',
          ],
        ),
      ],
      builder: (_) => const ShellLauncherShortcutsPage(),
    ),
    // 7. Display & System
    KitSettingsPage(
      id: 'system',
      groupId: 'main',
      order: 70,
      icon: KitIcons.boltFill,
      colour: const Color(0xffff9f0a),
      title: (context) => kitIsChinese(context) ? '显示与系统' : 'Display & System',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '管理护眼夜览与色温、界面语言、网络/蓝牙/VPN 快捷状态与防休眠。'
          : 'Manage Night Light, color temperature, language, network/VPN/IME indicators, and power.',
      keywords: const <String>[
        'system',
        'night light',
        'kelvin',
        'vpn',
        'wifi',
        'bluetooth',
        'audio',
        'language',
        'caffeine',
        '显示',
        '系统',
        '夜览',
        '色温',
        '网络',
        '语言',
        '防休眠',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Night Light, Kelvin, Gamma & Contrast',
          zhLabel: '护眼夜览、色温、伽马与对比度',
          section: 'Display & Night Light',
          zhSection: '护眼与显示',
          tabId: 'display',
          focusId: 'system.night_light',
          keywords: <String>[
            'night light',
            'kelvin',
            'gamma',
            'contrast',
            'lut',
            '夜览',
            '色温',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Night Light Schedule',
          zhLabel: '护眼夜览定时计划',
          section: 'Display & Night Light',
          zhSection: '护眼与显示',
          tabId: 'display',
          focusId: 'system.night_light',
          keywords: <String>['schedule', 'sunset', 'sunrise', '定时', '计划'],
        ),
        KitSettingsSearchItem(
          label: 'VPN, Tailscale & WireGuard Tunnels',
          zhLabel: 'VPN、Tailscale 与 WireGuard 隧道',
          section: 'Network & Input',
          zhSection: '网络与输入法',
          tabId: 'network',
          focusId: 'system.vpn_ime',
          keywords: <String>[
            'vpn',
            'tailscale',
            'wireguard',
            'networkmanager',
            '隧道',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Input Method (Fcitx5 / IBus) & Lock LEDs',
          zhLabel: '输入法 (Fcitx5 / IBus) 与大小写锁定指示',
          section: 'Network & Input',
          zhSection: '网络与输入法',
          tabId: 'network',
          focusId: 'system.vpn_ime',
          keywords: <String>[
            'fcitx5',
            'ibus',
            'capslock',
            'numlock',
            'osd',
            '输入法',
            '大写',
          ],
        ),
      ],
      builder: (_) => const ShellSystemHubPage(),
    ),
    // 8. Profiles & Backup
    KitSettingsPage(
      id: 'profiles',
      groupId: 'main',
      order: 80,
      icon: Icons.auto_awesome_mosaic_rounded,
      colour: macBlue,
      title: (context) => kitIsChinese(context) ? '配置与备份' : 'Profiles & Backup',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '切换 ${ShellPreset.all.length} 套官方精选配置档，导出或导入单文件 JSON 配置档，或恢复默认。'
          : 'Switch among the ${ShellPreset.all.length} curated profiles, export or import a single JSON profile, or reset defaults.',
      keywords: const <String>[
        'profile',
        'preset',
        'backup',
        'export',
        'import',
        'reset',
        'mac',
        'omarchy',
        'capsule',
        'material',
        'taskbar',
        '配置',
        '预设',
        '备份',
        '导出',
        '导入',
        '恢复默认',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Curated Flagship Profiles',
          zhLabel: '官方精选配置档',
          section: 'Profiles',
          zhSection: '配置档',
          keywords: <String>[
            'preset',
            'macos',
            'capsule',
            'material',
            'taskbar',
            '精选',
            '预设',
            '切换',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Save Current Style as Profile',
          zhLabel: '保存当前风格为配置档',
          section: 'Profiles',
          zhSection: '配置档',
          keywords: <String>['save', 'custom profile', '保存', '自定义'],
        ),
        KitSettingsSearchItem(
          label: 'Export, Import & Share Single-File Profile',
          zhLabel: '导出、导入与分享单文件配置档',
          section: 'Backup',
          zhSection: '备份',
          keywords: <String>[
            'export',
            'import',
            'json',
            'clipboard',
            'dotfiles',
            '备份',
            '导出',
            '导入',
            '剪贴板',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Reset All Customized Settings',
          zhLabel: '恢复全部自定义设置',
          section: 'Reset',
          zhSection: '恢复',
          keywords: <String>['reset', 'restore', 'default', '恢复', '重置', '默认'],
        ),
      ],
      builder: (_) => const ShellProfilesBackupPage(),
    ),
    // 9. Advanced (quiet bottom section below divider)
    KitSettingsPage(
      id: 'advanced',
      groupId: 'advanced',
      order: 900,
      icon: Icons.tune_rounded,
      colour: const Color(0xff8e8e93),
      title: (context) => kitIsChinese(context) ? '高级' : 'Advanced',
      group: (_) => '',
      subtitle: (context) => kitIsChinese(context)
          ? '自定义脚本小组件目录、本地 IPC 接口、宿主插件管理器入口与诊断信息。'
          : 'Custom scripts folder, local IPC server, host plugin manager link, and diagnostics.',
      keywords: const <String>[
        'advanced',
        'script',
        'quickjs',
        'ipc',
        'socket',
        'hook',
        'diagnostic',
        '高级',
        '脚本',
        '诊断',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Custom Scripts Folder & QuickJS',
          zhLabel: '自定义脚本目录与 QuickJS',
          section: 'Scripts',
          zhSection: '脚本',
          keywords: <String>[
            'script',
            'quickjs',
            'javascript',
            'js',
            '脚本',
            '沙箱',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Local IPC Socket & Diagnostics',
          zhLabel: '本地 IPC Socket 与诊断',
          section: 'IPC',
          zhSection: 'IPC',
          keywords: <String>[
            'ipc',
            'socket',
            'diagnostics',
            'control',
            '诊断',
            '接口',
          ],
        ),
        KitSettingsSearchItem(
          label: 'Event Automation Hooks',
          zhLabel: '事件自动化钩子',
          section: 'Automation',
          zhSection: '自动化',
          focusId: 'advanced.hooks',
          keywords: <String>['hook', 'event', 'automation', '钩子', '事件', '自动化'],
        ),
      ],
      builder: (_) => const ShellAdvancedPage(),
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
        'display': ('Display', BarIcons.display),
        'battery': ('Battery', BarIcons.batteryFull),
        'keyboard': ('Keyboard layout', BarIcons.globe),
        'focus': ('Focus', BarIcons.moonFill),
        'search': ('Search', BarIcons.search),
        'clipboard': ('Clipboard History', BarIcons.clipboard),
        'notifications': ('Notifications', BarIcons.bellFill),
        'controlcenter': ('Control Center', BarIcons.sliderHorizontal3),
        'settings': ('Menu Bar Settings', BarIcons.gear),
      };

  void _refreshState(VoidCallback fn) => setState(fn);
}
