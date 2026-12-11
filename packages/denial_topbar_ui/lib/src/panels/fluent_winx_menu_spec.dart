/// Pure-Dart specification for the Windows 11 Start button right-click
/// (Win+X) Power User Menu.
///
/// Kept Flutter-free so pure-Dart unit tests can assert group structure,
/// item IDs, localization, and power submenu items directly.
library;

/// Semantic action identifiers for Win+X Power User menu rows.
enum WinXActionId {
  installedApps,
  terminal,
  fileExplorer,
  taskManager,
  settings,
  search,
  run,
  powerSubmenu,
  desktop,
  powerLock,
  powerSleep,
  powerRestart,
  powerShutdown,
}

/// One row inside the Win+X menu or its power submenu.
class WinXMenuItemSpec {
  const WinXMenuItemSpec({
    required this.id,
    required this.enLabel,
    required this.zhLabel,
    required this.iconName,
    this.mnemonic,
    this.children = const <WinXMenuItemSpec>[],
  });

  final WinXActionId id;
  final String enLabel;
  final String zhLabel;
  final String iconName;
  final String? mnemonic;
  final List<WinXMenuItemSpec> children;

  bool get hasSubmenu => children.isNotEmpty;

  String label({required bool zh}) => zh ? zhLabel : enLabel;
}

/// Visual separator group in the Win+X Power User menu.
class WinXMenuGroupSpec {
  const WinXMenuGroupSpec({required this.id, required this.items});

  final String id;
  final List<WinXMenuItemSpec> items;
}

/// Canonical 3-group Windows 11 Win+X Power User menu catalog.
const List<WinXMenuGroupSpec> kFluentWinXMenuGroups = <WinXMenuGroupSpec>[
  WinXMenuGroupSpec(
    id: 'apps_and_tools',
    items: <WinXMenuItemSpec>[
      WinXMenuItemSpec(
        id: WinXActionId.installedApps,
        enLabel: 'Installed apps',
        zhLabel: '已安装的应用',
        iconName: 'square.grid.2x2',
        mnemonic: 'F',
      ),
      WinXMenuItemSpec(
        id: WinXActionId.terminal,
        enLabel: 'Terminal',
        zhLabel: '终端',
        iconName: 'terminal',
        mnemonic: 'I',
      ),
      WinXMenuItemSpec(
        id: WinXActionId.fileExplorer,
        enLabel: 'File Explorer',
        zhLabel: '文件资源管理器',
        iconName: 'folder',
        mnemonic: 'E',
      ),
      WinXMenuItemSpec(
        id: WinXActionId.taskManager,
        enLabel: 'Task Manager',
        zhLabel: '任务管理器',
        iconName: 'gauge',
        mnemonic: 'T',
      ),
    ],
  ),
  WinXMenuGroupSpec(
    id: 'system_and_launch',
    items: <WinXMenuItemSpec>[
      WinXMenuItemSpec(
        id: WinXActionId.settings,
        enLabel: 'Settings',
        zhLabel: '系统设置',
        iconName: 'gear',
        mnemonic: 'N',
      ),
      WinXMenuItemSpec(
        id: WinXActionId.search,
        enLabel: 'Search',
        zhLabel: '搜索',
        iconName: 'search',
        mnemonic: 'S',
      ),
      WinXMenuItemSpec(
        id: WinXActionId.run,
        enLabel: 'Run',
        zhLabel: '运行',
        iconName: 'play',
        mnemonic: 'R',
      ),
    ],
  ),
  WinXMenuGroupSpec(
    id: 'session_and_desktop',
    items: <WinXMenuItemSpec>[
      WinXMenuItemSpec(
        id: WinXActionId.powerSubmenu,
        enLabel: 'Shut down or sign out',
        zhLabel: '关机或注销',
        iconName: 'power',
        mnemonic: 'U',
        children: <WinXMenuItemSpec>[
          WinXMenuItemSpec(
            id: WinXActionId.powerLock,
            enLabel: 'Lock',
            zhLabel: '锁定',
            iconName: 'lock',
          ),
          WinXMenuItemSpec(
            id: WinXActionId.powerSleep,
            enLabel: 'Sleep',
            zhLabel: '睡眠',
            iconName: 'moon',
          ),
          WinXMenuItemSpec(
            id: WinXActionId.powerRestart,
            enLabel: 'Restart',
            zhLabel: '重启',
            iconName: 'refresh',
          ),
          WinXMenuItemSpec(
            id: WinXActionId.powerShutdown,
            enLabel: 'Shut down',
            zhLabel: '关机',
            iconName: 'power',
          ),
        ],
      ),
      WinXMenuItemSpec(
        id: WinXActionId.desktop,
        enLabel: 'Desktop',
        zhLabel: '桌面',
        iconName: 'desktopcomputer',
        mnemonic: 'D',
      ),
    ],
  ),
];

/// Flattens top-level Win+X menu items in visual order.
List<WinXMenuItemSpec> flattenWinXTopLevelItems() => <WinXMenuItemSpec>[
  for (final group in kFluentWinXMenuGroups) ...group.items,
];
