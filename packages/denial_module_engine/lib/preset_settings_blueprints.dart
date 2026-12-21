/// Authentic bilingual (`en` + `zh`) [ShellSettingsBlueprint] definitions for
/// all 15 built-in shell presets (`mac`, `denial`, `windows`, `dms`,
/// `noctalia`, `caelestia`, `plasma`, `gnome`, `cosmic`, `cutefish`,
/// `hyprpanel`, `omarchy`, `axshell`, `clavis`, `material`).
library;

import 'shell_settings_blueprint.dart';

ShellSettingsBlueprint _presetBlueprint({
  required String barTitle,
  required String barZhTitle,
  required String barSubtitle,
  required String barZhSubtitle,
  required String dockTitle,
  required String dockZhTitle,
  required String dockSubtitle,
  required String dockZhSubtitle,
  List<String> barHiddenTabs = const <String>[],
  String barPreferredTab = 'surfaces',
  List<String> dockHiddenSections = const <String>[],
  String dockPreferredTab = 'behavior',
  bool hideBarHub = false,
  bool hideDockHub = false,
  ShellSettingsHubOverride? appearanceOverride,
}) => ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    if (appearanceOverride != null) 'appearance': appearanceOverride,
    'bar': ShellSettingsHubOverride(
      title: barTitle,
      zhTitle: barZhTitle,
      subtitle: barSubtitle,
      zhSubtitle: barZhSubtitle,
      hidden: hideBarHub,
      hiddenTabs: barHiddenTabs,
      preferredTab: barPreferredTab,
    ),
    'dock': ShellSettingsHubOverride(
      title: dockTitle,
      zhTitle: dockZhTitle,
      subtitle: dockSubtitle,
      zhSubtitle: dockZhSubtitle,
      hidden: hideDockHub,
      hiddenSections: dockHiddenSections,
      preferredTab: dockPreferredTab,
    ),
  },
);

/// Authentic macOS Liquid Glass settings layout naming (`菜单栏与桌面`, `程序坞`).
final ShellSettingsBlueprint kMacSettingsBlueprint = _presetBlueprint(
  barTitle: 'Menu Bar & Dynamic Island',
  barZhTitle: '菜单栏与灵动岛',
  barSubtitle: 'Configure macOS menu bar items, Dynamic Island, glass, and desktop widgets.',
  barZhSubtitle: '调整 macOS 菜单栏状态项、灵动岛、液态玻璃质感与桌面小组件。',
  dockTitle: 'Dock',
  dockZhTitle: '程序坞',
  dockSubtitle: 'Customize Dock magnification, auto-hide, Genie motion, and pinned apps.',
  dockZhSubtitle: '设置程序坞波浪放大、自动隐藏、缩放动效与常驻应用。',
  barPreferredTab: 'surfaces',
);

/// Denial flagship blueprint showcasing top bar, Dynamic Island, and Dock.
final ShellSettingsBlueprint kDenialSettingsBlueprint = _presetBlueprint(
  barTitle: 'Top Bar & Dynamic Island',
  barZhTitle: '顶部栏与灵动岛',
  barSubtitle: 'Customize the floating bar, Dynamic Island activities, and desktop widgets.',
  barZhSubtitle: '定制顶部浮动栏、灵动岛实时活动与桌面小组件布局。',
  dockTitle: 'Dock',
  dockZhTitle: '程序坞',
  dockSubtitle: 'Tune Dock glass material, magnification curve, and stacks.',
  dockZhSubtitle: '调整程序坞玻璃质感、磁贴放大曲线与堆栈叠放。',
  barPreferredTab: 'surfaces',
);

/// Dux Shell (DankMaterialShell) blueprint highlighting independent pill bar
/// (`DBar`), 7-column Control Center, DDash dashboard, and gradient focus ring.
final ShellSettingsBlueprint kDmsSettingsBlueprint = _presetBlueprint(
  barTitle: 'Dux Pill Bar (DBar)',
  barZhTitle: 'Dux 胶囊顶栏',
  barSubtitle: 'Configure Dux independent dark frosted pills, workspace switcher, seconds clock, notepad, telemetry, and power menu.',
  barZhSubtitle: '自定义 Dux 独立暗色磨砂胶囊、工作区药丸、秒级时钟、便签、系统监控与电源菜单。',
  dockTitle: 'Dock',
  dockZhTitle: '程序坞',
  dockSubtitle: 'Dock is hidden by default for full-height Dux workspace.',
  dockZhSubtitle: '默认隐藏底坞以保留完整纵向空间，可按需开启。',
  barHiddenTabs: const <String>['island'],
  barPreferredTab: 'layout',
  hideDockHub: true,
  appearanceOverride: const ShellSettingsHubOverride(
    title: 'Dux Shell & Material Palette',
    zhTitle: 'Dux 暗色磨砂与配色',
    subtitle: 'Tune dark frosted pills, pastel accent, and gradient window focus border.',
    zhSubtitle: '自定义暗色磨砂药丸、浅绿强调色与黄青渐变聚焦边框。',
    preferredTab: 'material',
  ),
);

/// Noctalia blueprint highlighting capsule groups, sidebar tray, and bottom dock.
final ShellSettingsBlueprint kNoctaliaSettingsBlueprint = _presetBlueprint(
  barTitle: 'Pill Bar & Desktop',
  barZhTitle: '顶部胶囊栏与桌面',
  barSubtitle: 'Manage capsule groups, screen-corner bezel, status cluster, and widgets.',
  barZhSubtitle: '配置顶部胶囊分组、屏幕圆角边框、状态图标组与桌面小组件。',
  dockTitle: 'Bottom Dock',
  dockZhTitle: '底坞',
  dockSubtitle: 'Control Noctalia bottom dock appearance and visibility.',
  dockZhSubtitle: '设置 Noctalia 底坞的外观圆角与停靠显示方式。',
  barHiddenTabs: const <String>['island'],
  barPreferredTab: 'items',
  dockHiddenSections: const <String>['waveMagnification'],
  hideDockHub: true,
);

/// Caelestia left-rail + dashboard blueprint keeping Dynamic Island available.
final ShellSettingsBlueprint kCaelestiaSettingsBlueprint = _presetBlueprint(
  barTitle: 'Top Rail & Dashboard',
  barZhTitle: '顶栏与仪表盘',
  barSubtitle: 'Configure left rail edge, dashboard drawer, and active modules.',
  barZhSubtitle: '调整侧边栏停靠方向、仪表盘抽屉与活动胶囊模块。',
  dockTitle: 'Caelestia Dock',
  dockZhTitle: '扩展坞',
  dockSubtitle: 'Configure dock edge behavior and icon presentation.',
  dockZhSubtitle: '配置扩展坞的边缘避让与图标展示方式。',
  barPreferredTab: 'layout',
  dockHiddenSections: const <String>['waveMagnification'],
);

/// KDE Plasma 6 blueprint (`面板与桌面`, `任务管理器`).
final ShellSettingsBlueprint kPlasmaSettingsBlueprint = _presetBlueprint(
  barTitle: 'Top Panel (Hidden)',
  barZhTitle: '顶部面板（已隐藏）',
  barSubtitle: 'Optional top strip; Plasma Breeze uses the bottom panel by default.',
  barZhSubtitle: '可选顶部面板条，Plasma Breeze 默认仅使用底部任务面板。',
  dockTitle: 'Panel & Task Manager',
  dockZhTitle: '面板与任务管理器',
  dockSubtitle: 'Configure bottom panel launcher, workspace switcher, and system tray.',
  dockZhSubtitle: '配置底部任务管理器的启动器、工作区切换与系统托盘区。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
  hideBarHub: true,
);

/// GNOME Shell blueprint (`顶栏与概览`, `Dash 扩展坞`).
final ShellSettingsBlueprint kGnomeSettingsBlueprint = _presetBlueprint(
  barTitle: 'Top Bar & Overview',
  barZhTitle: '顶栏与概览',
  barSubtitle: 'Customize Activities pill, centered clock, and Quick Settings layout.',
  barZhSubtitle: '配置活动工作区按钮、居中时钟与 Adwaita 快捷设置布局。',
  dockTitle: 'Dash Dock',
  dockZhTitle: 'Dash 扩展坞',
  dockSubtitle: 'Adjust Dash floating dock sizing, auto-hide, and launcher trigger.',
  dockZhSubtitle: '调整 Dash 扩展坞尺寸、智能隐藏与概览应用按钮。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
);

/// COSMIC desktop blueprint (`系统面板与桌面`, `COSMIC 坞`).
final ShellSettingsBlueprint kCosmicSettingsBlueprint = _presetBlueprint(
  barTitle: 'System Panel & Desktop',
  barZhTitle: '系统面板与桌面',
  barSubtitle: 'Arrange COSMIC top system panel items, window title, and desktop tiles.',
  barZhSubtitle: '编排 COSMIC 顶部系统面板模块、活动窗口标题与桌面磁贴。',
  dockTitle: 'COSMIC Dock',
  dockZhTitle: 'COSMIC 坞',
  dockSubtitle: 'Configure sharp-edged COSMIC dock behavior, padding, and apps.',
  dockZhSubtitle: '配置 COSMIC 坞的边距行为、固定应用与交互反馈。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
);

/// CutefishOS blueprint (`全局菜单栏与桌面`, `底坞`).
final ShellSettingsBlueprint kCutefishSettingsBlueprint = _presetBlueprint(
  barTitle: 'Global Menu Bar & Desktop',
  barZhTitle: '全局菜单栏与桌面',
  barSubtitle: 'Manage global app menu bar, system status cluster, and glass cards.',
  barZhSubtitle: '管理全局应用菜单栏、状态图标簇与桌面玻璃卡片。',
  dockTitle: 'Bottom Dock',
  dockZhTitle: '底坞',
  dockSubtitle: 'Tune Cutefish floating bottom dock size, spacing, and magnification.',
  dockZhSubtitle: '调整 Cutefish 悬浮底坞图标尺寸、间距与放大响应。',
  barHiddenTabs: const <String>['island'],
);

/// HyprPanel Wayland dashboard blueprint (`HyprPanel 顶栏与桌面`, `底坞`).
final ShellSettingsBlueprint kHyprpanelSettingsBlueprint = _presetBlueprint(
  barTitle: 'HyprPanel Bar & Desktop',
  barZhTitle: 'HyprPanel 顶栏与桌面',
  barSubtitle: 'Configure split bar pills, Hyprland workspaces, vitals, and dashboard tiles.',
  barZhSubtitle: '配置分段式状态胶囊、工作区编号、系统监控与仪表盘磁贴。',
  dockTitle: 'Bottom Dock',
  dockZhTitle: '底坞',
  dockSubtitle: 'Configure optional companion dock behavior and pinned tools.',
  dockZhSubtitle: '配置辅助底坞的隐藏策略与常用固定工具。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
);

/// Omarchy high-contrast tiling blueprint (`极简状态栏与桌面`, `极简扩展坞`).
final ShellSettingsBlueprint kOmarchySettingsBlueprint = _presetBlueprint(
  barTitle: 'Tiling Bar & Desktop',
  barZhTitle: '平铺状态栏',
  barSubtitle: 'Tune crisp sharp-bordered bar modules, tiling telemetry, and tile grid.',
  barZhSubtitle: '调整高对比度状态栏模块、平铺遥测指示与硬朗磁贴网格。',
  dockTitle: 'Minimal Dock',
  dockZhTitle: '极简扩展坞',
  dockSubtitle: 'Configure compact sharp dock visibility and app slots.',
  dockZhSubtitle: '配置极简扩展坞的显示规则与应用槽位。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
  hideDockHub: true,
);

/// Ax-Shell (Ambxst) blueprint preserving Dynamic Island (`island` preferred tab).
final ShellSettingsBlueprint kAxshellSettingsBlueprint = _presetBlueprint(
  barTitle: 'Ambxst Bar & Dynamic Island',
  barZhTitle: 'Ambxst 状态栏与灵动岛',
  barSubtitle: 'Configure segmented Ambxst islands, hardware notch island, and modules.',
  barZhSubtitle: '定制分段式状态岛、硬件刘海灵动岛与工作区模块。',
  dockTitle: 'Ax Dock',
  dockZhTitle: '底坞',
  dockSubtitle: 'Adjust companion bottom dock behavior and spacing.',
  dockZhSubtitle: '调整底部辅助坞的隐藏与图标间距。',
  barPreferredTab: 'island',
  dockHiddenSections: const <String>['waveMagnification'],
);

/// Clavis translucent blueprint (`Clavis 面板与桌面`, `浮动坞`).
final ShellSettingsBlueprint kClavisSettingsBlueprint = _presetBlueprint(
  barTitle: 'Clavis Panel & Desktop',
  barZhTitle: 'Clavis 面板与桌面',
  barSubtitle: 'Customize translucent bar modules, media pills, and workspace labels.',
  barZhSubtitle: '定制高透光状态栏模块、媒体胶囊与数字工作区标签。',
  dockTitle: 'Floating Dock',
  dockZhTitle: '浮动坞',
  dockSubtitle: 'Configure Clavis floating dock layout and visibility.',
  dockZhSubtitle: '配置 Clavis 浮动坞的布局与显示时机。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
);

/// Material You (M3) expressive blueprint highlighting dynamic Material palette.
final ShellSettingsBlueprint kMaterialSettingsBlueprint = _presetBlueprint(
  barTitle: 'Material Bar & Desktop',
  barZhTitle: 'Material 胶囊栏与桌面',
  barSubtitle: 'Arrange Material pill bar items, elevated cards, and quick tiles.',
  barZhSubtitle: '调整 Material 统一胶囊栏项、立体卡片与快捷开关网格。',
  dockTitle: 'Material Dock',
  dockZhTitle: 'Material 坞',
  dockSubtitle: 'Tune Material You dock corners, container tint, and spacing.',
  dockZhSubtitle: '调整 Material You 坞的圆角尺寸、容器色调与图标间距。',
  barHiddenTabs: const <String>['island'],
  dockHiddenSections: const <String>['waveMagnification'],
  appearanceOverride: const ShellSettingsHubOverride(
    title: 'Material You Palette',
    zhTitle: 'Material You 动态调色',
    subtitle: 'Customize wallpaper color extraction and Material tonal contrast.',
    zhSubtitle: '自定义壁纸莫奈取色与 Material 色阶对比度。',
    preferredTab: 'material',
  ),
);

/// Lookup map of canonical built-in [ShellSettingsBlueprint]s for all presets.
final Map<String, ShellSettingsBlueprint> kBuiltinPresetSettingsBlueprints =
    Map<String, ShellSettingsBlueprint>.unmodifiable(
      <String, ShellSettingsBlueprint>{
        'mac': kMacSettingsBlueprint,
        'denial': kDenialSettingsBlueprint,
        'windows': kWindowsSettingsBlueprint,
        'taskbar': kWindowsSettingsBlueprint,
        'dms': kDmsSettingsBlueprint,
        'dux': kDmsSettingsBlueprint,
        'noctalia': kNoctaliaSettingsBlueprint,
        'capsule': kNoctaliaSettingsBlueprint,
        'caelestia': kCaelestiaSettingsBlueprint,
        'plasma': kPlasmaSettingsBlueprint,
        'gnome': kGnomeSettingsBlueprint,
        'cosmic': kCosmicSettingsBlueprint,
        'cutefish': kCutefishSettingsBlueprint,
        'hyprpanel': kHyprpanelSettingsBlueprint,
        'omarchy': kOmarchySettingsBlueprint,
        'axshell': kAxshellSettingsBlueprint,
        'clavis': kClavisSettingsBlueprint,
        'material': kMaterialSettingsBlueprint,
      },
    );
