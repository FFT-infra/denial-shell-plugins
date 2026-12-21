/// Bilingual (`en` + `zh`) [ShellSettingsBlueprint] definitions for the core
/// built-in `mac` and `denial` shell profiles.
///
/// Standalone desktop pack plugins (`taskbar_shell`, `gnome_shell`,
/// `plasma_shell`, `cosmic_shell`, `omarchy_shell`, `capsule_shell`,
/// `material_shell`, etc.) define their own blueprints inside their plugin
/// packages.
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

/// Authentic macOS Liquid Glass settings layout naming (`菜单栏与灵动岛`, `程序坞`).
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

/// Lookup map of canonical built-in [ShellSettingsBlueprint]s for core presets.
final Map<String, ShellSettingsBlueprint> kBuiltinPresetSettingsBlueprints =
    Map<String, ShellSettingsBlueprint>.unmodifiable(
      <String, ShellSettingsBlueprint>{
        'mac': kMacSettingsBlueprint,
        'denial': kDenialSettingsBlueprint,
      },
    );
