import 'package:flutter/widgets.dart';

import 'kit_l10n_locales.dart';
import 'kit_store.dart';

/// Supported built-in shell UI language codes (`en` is the source fallback).
const List<String> kitSupportedLocaleCodes = <String>[
  'en',
  'zh',
  'ja',
  'ko',
  'de',
  'fr',
  'es',
];

/// Optional user locale override (`''` = follow system locale, or an ISO-639-1
/// language code such as `'en'`, `'zh'`, `'ja'`, `'ko'`, `'de'`, `'fr'`, `'es'`).
final ValueNotifier<String> kitLocaleOverride = ValueNotifier<String>(
  KitStore.textOf(kitStore.read(), 'localeOverride')?.trim().toLowerCase() ??
      '',
);

/// Updates and persists [kitLocaleOverride].
void setKitLocaleOverride(String code) {
  final clean = code.trim().toLowerCase();
  kitLocaleOverride.value = clean;
  kitStore.put('localeOverride', clean.isEmpty ? null : clean);
}

final Map<String, Map<String, String>> _extraTables =
    <String, Map<String, String>>{};

/// Registers or merges custom translation entries for [langCode] at runtime
/// (used by compiled native extensions or community locale packs).
void registerKitL10nTable(String langCode, Map<String, String> entries) {
  final code = langCode.trim().toLowerCase();
  if (code.isEmpty || entries.isEmpty) return;
  final bucket = _extraTables.putIfAbsent(code, () => <String, String>{});
  bucket.addAll(entries);
}

const Map<String, Map<String, String>> _builtinTables =
    <String, Map<String, String>>{
      'zh': _zh,
      'ja': kitL10nJa,
      'ko': kitL10nKo,
      'de': kitL10nDe,
      'fr': kitL10nFr,
      'es': kitL10nEs,
    };

/// Pure-Dart translation lookup for [langCode] and English source [text].
String kitLookupTranslation(String langCode, String text, [String? arg]) {
  final code = langCode.trim().toLowerCase();
  final resolved = code == 'en' || code.isEmpty
      ? text
      : (_extraTables[code]?[text] ?? _builtinTables[code]?[text] ?? text);
  return arg == null ? resolved : resolved.replaceFirst('{}', arg);
}

/// Active shell UI language code respecting [kitLocaleOverride] before the
/// ambient Flutter [Localizations] locale.
String kitLanguageCode(BuildContext context) {
  final override = kitLocaleOverride.value.trim().toLowerCase();
  if (override.isNotEmpty) return override;
  return Localizations.maybeLocaleOf(context)?.languageCode.toLowerCase() ??
      'en';
}

/// Whether the active locale is Chinese.
bool kitIsChinese(BuildContext context) => kitLanguageCode(context) == 'zh';

/// Shared multi-language lookup for shell-wide concepts (looks, palettes,
/// settings chrome, and canonical terms) across `en`, `zh`, `ja`, `ko`, `de`,
/// `fr`, `es`, plus plugin-registered locale tables.
String kitTr(BuildContext context, String text, [String? arg]) =>
    kitLookupTranslation(kitLanguageCode(context), text, arg);

const Map<String, String> _zh = <String, String>{
  // Settings window chrome & groups
  'Desktop Settings': '桌面设置',
  'Shell Settings': '桌面设置',
  'Search settings': '搜索设置',
  'No matching settings': '没有匹配的设置项',
  'Matching Items': '匹配设置项',
  'Edit Desktop Layout': '实时编辑桌面布局',
  'Exit Desktop Edit': '退出桌面编辑',
  'Desktop': '桌面',
  'Extensions & System': '扩展与系统',
  'Desktop Style': '桌面风格',
  'Shells & Presets': '桌面风格',
  'Appearance & Theme': '外观与主题',
  'Status Bar & Desktop': '状态栏与桌面',
  'Taskbar & Desktop': '任务栏与桌面',
  'Taskbar & Start Menu': '任务栏与开始菜单',
  'Bar & Desktop': '状态栏与桌面',
  'Extensions & Custom': '插件与定制',
  'Extensions & Studio': '插件与定制',
  'System & Shortcuts': '系统与快捷',
  'System & Automation': '系统与快捷',
  'Actions & Automation': '动作与自动化',
  'Customize Panel': '自定义面板',
  'Clone Built-in Panel': '克隆内置预设面板',
  'Lock': '锁屏',
  'Shell': '外壳',
  'Top Bar': '顶栏',
  'Menu Bar': '顶栏',
  'Dock': '程序坞',
  'Extensions': '扩展',
  'Plugins': '插件',
  'General': '通用',
  'Appearance': '外观',
  'Behavior': '行为',
  'Layout': '布局',
  'Reset': '还原',
  'Auto': '自动',
  'Enable': '启用',
  'Add': '添加',
  'Add item': '添加项',
  'Edit Look…': '编辑外观…',
  'Open Look Studio': '前往外观编辑',
  'Follow Look': '跟随外观',
  'Restore Defaults': '恢复默认',
  'Back': '返回',
  'Done': '完成',
  'Cancel': '取消',
  'Edit': '编辑',
  'Clear All': '全部清空',
  'No Notifications': '暂无通知',
  'Filter notifications': '筛选通知',
  'Close': '关闭',
  'Configure': '配置',
  'Options': '选项',
  'ms': '毫秒',
  'px': 'px',

  // Built-in looks (shared across Topbar & Dock)
  'Denial': 'Denial',
  'macOS': 'macOS',
  'Tablet': '平板触控',
  'Blank': '空白自定义',
  'Soft': '柔和',
  'Terminal': '终端',
  'Omarchy style': 'Omarchy 风格',
  'Noctalia style': 'Noctalia 风格',
  'Material style': 'Material 风格',
  'HyprPanel style': 'HyprPanel 风格',
  'Caelestia style': 'Caelestia 风格',
  'Ambxst style': 'Ambxst 风格',
  'Ax-Shell style': 'Ax-Shell 风格',
  'Clavis style': 'Clavis 风格',
  'DMS style': 'DMS 风格',
  'Plasma style': 'Plasma 风格',
  'GNOME style': 'GNOME 风格',
  'Windows 11': 'Windows 11',
  'Windows 11 style': 'Windows 11 风格',
  'COSMIC style': 'COSMIC 风格',
  'Cutefish style': 'Cutefish 风格',

  // Built-in palettes
  'Shell colours': '外壳配色',
  'Shell colors': '外壳配色',
  'Graphite': '石墨',
  'Catppuccin': 'Catppuccin',
  'Gruvbox': 'Gruvbox',
  'Tokyo Night': 'Tokyo Night',
  'Solitude': 'Solitude',
  'Jade Horse': '翡翠',
  'Nord': 'Nord',
  'Everforest': 'Everforest',
  'Rosé Pine': 'Rosé Pine',
  'Material': 'Material',
  'Midnight': '午夜',
  'Breeze': 'Breeze',
  'Adwaita': 'Adwaita',
  'Fluent': 'Fluent',
  'Slate': '板岩',
  'Cutefish': 'Cutefish',
  'Caelestia': 'Caelestia',
  'Clavis': 'Clavis',
  'DMS': 'DMS',
  'Ambxst': 'Ambxst',

  // Canonical terms
  'Trash': '废纸篓',
  'Audio Spectrum': '音频频谱',
  'Workspaces': '工作区',
  'Workspace Preview': '工作区预览',
  'Workspace Overview': '工作区总览',
  'Hover Delay': '悬停延迟',
  'Leave Grace': '离开缓冲',
  'Reveal Delay': '显示延迟',
  'Hide Delay': '隐藏延迟',
  'Auto-hide': '自动隐藏',
  'Auto-Hide': '自动隐藏',
  'Window Title': '窗口标题',
  'Taskbar': '任务栏',
  'Privacy': '隐私指示',
  'Dynamic Island': '灵动岛',
  'Control Center': '控制中心',
  'Control Centre': '控制中心',
  'Notification Center': '通知中心',
  'Notification Centre': '通知中心',
  'Widget Gallery': '小组件库',
  'Quick Settings': '快捷设置',
  'Custom Modules': '自定义模块',
  'Clipboard (Status)': '剪贴板（顶栏状态）',
  'System menu': '系统菜单',
  'Clock': '时钟',
  'Status items': '状态图标',
  'System tray': '系统托盘',
  'Sound': '声音',
  'Battery': '电池',
  'Input source': '输入法',
  'Search': '搜索',
  'Notifications': '通知',
  'Flexible space': '弹性留白',
  'Separator': '分隔线',
  'Gap': '间距',

  // Widgets, Tiles & Shell features
  'Caffeine': '防休眠',
  'Keep Awake': '保持唤醒',
  'System Vitals': '系统监测',
  'System Monitor': '系统监视器',
  'Storage': '存储',
  'Network': '网络',
  'Notes': '便签',
  'Scratchpad': '随手记',
  'Pomodoro': '番茄钟',
  'Audio Mixer': '混音器',
  'Shortcuts': '快捷键',
  'Wallpaper': '壁纸',
  'App Launcher': '应用启动器',
  'Calculator': '计算器',
  'Show History': '显示历史记录',
  'Power Mode': '电源模式',
  'Power Profile': '电源配置',
  'Color Picker': '取色器',
  'Clipboard': '剪贴板',
  'Clipboard History': '剪贴板历史',
  'Rotation Lock': '旋转锁定',
  'Touchpad': '触控板',
  'Do Not Disturb': '勿扰模式',
  'Focus': '专注模式',
  'Night Light': '夜览',
  'Dark Mode': '深色模式',
  'Lock Screen': '锁屏',
  'Log Out': '注销',
  'Show Desktop': '显示桌面',
  'Screen Recording': '屏幕录制',
  'Screenshot': '截图',
  'Custom Command': '自定义命令',
  'Custom Tile': '自定义磁贴',
  'Custom Widget': '自定义小组件',
  'Custom Bar Modules': '自定义栏模块',
  'Custom Bar Module': '自定义栏模块',
  'Waybar JSON': 'Waybar JSON',
  'Plain Text': '纯文本',
  'Interval': '刷新间隔',
  'Prefix': '前缀',
  'Suffix': '后缀',
  'Max Length': '最大长度',
  'Show Icon': '显示图标',
  'Hide When Empty': '为空时隐藏',
  'Click Command': '点击命令',
  'Middle-Click Command': '中键命令',
  'Right-Click Command': '右键命令',
  'Scroll Up Command': '上滚命令',
  'Scroll Down Command': '下滚命令',
  'Export Preset Bundle': '导出预设包',
  'Import Preset Bundle': '导入预设包',
  'Preset Bundle': '预设配置包',
  'Extras': '扩展配置',

  // Wave 3 widgets & options
  'System Updates': '系统更新',
  'Top Processes': '进程排行',
  'System Info': '系统信息',
  'Stopwatch': '秒表',
  'Wi-Fi': '无线网络',
  'Bluetooth': '蓝牙',
  'Default Format': '默认格式',
  'Include Flatpak': '包含 Flatpak',
  'Sort By': '排序方式',
  'CPU': '处理器',
  'Memory': '内存',
  'Max Rows': '最大行数',
  'Show Kernel': '显示内核',
  'Show Laps': '显示计次',
  'Show IP Address': '显示 IP 地址',
  'Show Battery': '显示电量',

  // Categories & custom formatting
  'Essentials': '基础',
  'Connectivity': '连接',
  'System': '系统',
  'Media': '媒体',
  'Utilities': '实用工具',
  'Productivity': '效率',
  'Power': '电源',
  'Custom': '自定义',
  'Format': '格式',
  'Text': '文本',
  'Gauge': '仪表盘',
  'Badge': '徽章',
  'Progress': '进度条',
  'Show Header': '显示标题栏',
  'Unit': '单位',
  'Max Value': '最大值',

  // Tray collapse & visibility modes
  'macOS 27 Inline': 'macOS 27 内联折叠',
  'Floating Shelf': '浮动托盘条',
  'Windows Grid': 'Windows 网格弹出',
  'KDE Labeled Drawer': 'KDE 标签抽屉',
  'Waybar Hover Pill': 'Waybar 悬停胶囊',
  'Always Shown': '始终显示',
  'Hidden': '已隐藏',
  'Always Hidden': '始终隐藏',
  'Arrange Icons': '排列图标',
  'Show Divider': '显示分隔线',
  'Highlight Hidden Zone': '高亮隐藏区域',
  'Expand on Hover': '悬停展开',
  'Expand on Scroll': '滚轮展开',
  'Re-hide on Outside Click': '点击外部自动收起',

  // Wave 5 productivity/gestures
  'Todo List': '待办清单',
  'Countdown': '倒数日',
  'VPN & Tailscale': 'VPN 与 Tailscale',
  'Counters': '计数器',
  'Device Batteries': '设备电量',
  'Bar Gestures': '顶栏手势',
  'Empty-Space Actions': '空白区操作',
  'Show Hidden Files': '显示隐藏文件',
  'Monitor Mode': '多显示器模式',
  'All Monitors': '全部显示器',
  'Primary Monitor Only': '仅主显示器',
  'Follow Cursor': '跟随光标所在屏',
  'Show Completed': '显示已完成',
  'Show Hours': '显示小时',
  'Show Watts': '显示功率',
  'Default Goal': '默认目标值',
  'Connect Command': '连接命令',
  'Disconnect Command': '断开命令',
};
