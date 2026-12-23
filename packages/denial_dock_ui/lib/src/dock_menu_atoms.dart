import 'dart:async';

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_context_menu_actions.dart';
import 'package:denial_services/system_launchers.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'dock_look.dart' show DockShape;
import 'dock_menu.dart';
import 'dock_settings.dart' show DockPosition;

/// Live contextual data & callbacks for the declarative Dock system / divider
/// menu (`panel.dock_menu.<arch>`).
class DockSystemMenuData {
  const DockSystemMenuData({
    required this.fromLauncher,
    required this.autoHideOn,
    required this.magnificationOn,
    required this.position,
    required this.arranging,
    required this.dockShape,
    required this.monitorId,
    required this.onCloseMenu,
    required this.onOpenAbout,
    required this.onOpenSystemSettings,
    required this.onOpenDesktopSettings,
    required this.onToggleAutoHide,
    required this.onToggleMagnification,
    required this.onSetPosition,
    required this.onToggleArrange,
    required this.onPickFolder,
    required this.onPickFile,
    required this.onToggleEditMode,
    required this.onOpenDockSettings,
    this.aboutSupported = true,
  });

  final bool fromLauncher;
  final bool autoHideOn;
  final bool magnificationOn;
  final DockPosition position;
  final bool arranging;
  final DockShape dockShape;
  final int monitorId;
  final bool aboutSupported;
  final VoidCallback onCloseMenu;
  final VoidCallback onOpenAbout;
  final VoidCallback onOpenSystemSettings;
  final VoidCallback onOpenDesktopSettings;
  final VoidCallback onToggleAutoHide;
  final VoidCallback onToggleMagnification;
  final ValueChanged<DockPosition> onSetPosition;
  final VoidCallback onToggleArrange;
  final VoidCallback onPickFolder;
  final VoidCallback onPickFile;
  final VoidCallback onToggleEditMode;
  final VoidCallback onOpenDockSettings;

  factory DockSystemMenuData.previewSample({required bool chinese}) =>
      DockSystemMenuData(
        fromLauncher: false,
        autoHideOn: false,
        magnificationOn: true,
        position: DockPosition.bottom,
        arranging: false,
        dockShape: DockShape.floating,
        monitorId: 0,
        aboutSupported: true,
        onCloseMenu: () {},
        onOpenAbout: () {},
        onOpenSystemSettings: () {},
        onOpenDesktopSettings: () {},
        onToggleAutoHide: () {},
        onToggleMagnification: () {},
        onSetPosition: (_) {},
        onToggleArrange: () {},
        onPickFolder: () {},
        onPickFile: () {},
        onToggleEditMode: () {},
        onOpenDockSettings: () {},
      );
}

/// Inherited scope distributing [DockSystemMenuData] and smart separator
/// visibility to `dock.menu.*` atoms.
class DockSystemMenuScope extends InheritedWidget {
  const DockSystemMenuScope({
    required this.data,
    required this.leadingDividerAtoms,
    required super.child,
    super.key,
  });

  final DockSystemMenuData data;
  final Set<String> leadingDividerAtoms;

  static DockSystemMenuScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockSystemMenuScope>();

  @override
  bool updateShouldNotify(DockSystemMenuScope oldWidget) =>
      data != oldWidget.data ||
      leadingDividerAtoms.length != oldWidget.leadingDividerAtoms.length ||
      !leadingDividerAtoms.containsAll(oldWidget.leadingDividerAtoms);
}

Map<String, Object?> _dockMenuEvalContext(DockSystemMenuData data) =>
    <String, Object?>{
      'dock': <String, Object?>{
        'fromLauncher': data.fromLauncher,
        'autoHide': data.autoHideOn,
        'magnification': data.magnificationOn,
        'arranging': data.arranging,
        'position': data.position.name,
      },
    };

String _settingsLabel(BuildContext context, DockSystemMenuData data, bool zh) {
  final term = KitStyle.of(context).chrome.dockTerminology;
  if (term == KitDockTerminology.taskbar) {
    return zh ? '任务栏设置' : 'Taskbar settings';
  }
  if (data.dockShape == DockShape.bar) {
    return zh ? '任务栏设置…' : 'Taskbar Settings…';
  }
  if (term == KitDockTerminology.panel) {
    return zh ? '面板设置…' : 'Panel Settings…';
  }
  return zh ? '程序坞设置…' : 'Dock Settings…';
}

bool _isAtomVisible(
  KitModNode node,
  DockSystemMenuData data, {
  required int customActionCount,
}) {
  if (node.kind != KitModNodeKind.atom || !node.atomId.startsWith('dock.menu.')) {
    return false;
  }
  if (node.visibleWhen.trim().isNotEmpty &&
      !evalKitModBool(node.visibleWhen, _dockMenuEvalContext(data))) {
    return false;
  }
  return switch (node.atomId) {
    'dock.menu.launcher_system' =>
      data.fromLauncher || node.atomOptions['alwaysShow'] == true,
    'dock.menu.custom_actions' => customActionCount > 0,
    _ => true,
  };
}

/// Computes which `dock.menu.*` sections require a single leading separator
/// without double-dividers when optional sections collapse.
Set<String> computeDockSystemMenuLeadingDividers(
  KitModSpec spec,
  DockSystemMenuData data, {
  required int customActionCount,
}) {
  final ordered = <KitModNode>[];
  void walk(KitModNode node) {
    if (node.visibleWhen.trim().isNotEmpty &&
        !evalKitModBool(node.visibleWhen, _dockMenuEvalContext(data))) {
      return;
    }
    if (node.kind == KitModNodeKind.atom &&
        node.atomId.startsWith('dock.menu.')) {
      ordered.add(node);
      return;
    }
    for (final c in node.children) {
      walk(c);
    }
  }

  walk(spec.root);
  final result = <String>{};
  var seenVisible = false;
  for (final node in ordered) {
    final visible = _isAtomVisible(
      node,
      data,
      customActionCount: customActionCount,
    );
    if (!visible) continue;
    final wantsDivider =
        node.atomOptions['noLeadingDivider'] != true &&
        switch (node.atomId) {
          'dock.menu.autohide' => seenVisible,
          'dock.menu.position' => seenVisible,
          'dock.menu.arrange' => seenVisible,
          'dock.menu.add_items' => seenVisible,
          'dock.menu.custom_actions' => seenVisible,
          'dock.menu.settings' => seenVisible,
          _ => false,
        };
    if (wantsDivider) {
      result.add(node.atomId);
    }
    seenVisible = true;
  }
  return result;
}

/// Measures a compact shrink-to-content width for a declarative Dock system
/// menu before anchoring.
double measureDockSystemMenuWidth(
  BuildContext context, {
  required KitModSpec spec,
  required DockSystemMenuData data,
  double minWidth = 148,
  double maxWidth = 264,
}) {
  final zh = kitIsChinese(context);
  final customActions = kitContextMenuActions.forSurface('dock');
  final rows = <({String text, double extraWidth})>[];
  const baseChrome = 36.0;
  const iconExtra = 23.0;
  const chevronExtra = 20.0;

  void visit(KitModNode node) {
    if (node.visibleWhen.trim().isNotEmpty &&
        !evalKitModBool(node.visibleWhen, _dockMenuEvalContext(data))) {
      return;
    }
    if (node.kind == KitModNodeKind.atom &&
        node.atomId.startsWith('dock.menu.')) {
      final opts = node.atomOptions;
      final extra = baseChrome + (opts['showIcons'] == true ? iconExtra : 0.0);
      switch (node.atomId) {
        case 'dock.menu.launcher_system':
          if (data.fromLauncher || opts['alwaysShow'] == true) {
            if (data.aboutSupported) {
              rows.add((
                text: zh ? '关于本机' : 'About This System',
                extraWidth: extra,
              ));
            }
            rows.add((
              text: zh ? '系统设置…' : 'System Settings…',
              extraWidth: extra,
            ));
            rows.add((
              text: zh ? '桌面设置…' : 'Desktop Settings…',
              extraWidth: extra,
            ));
          }
        case 'dock.menu.autohide':
          rows.add((
            text: data.autoHideOn
                ? (zh ? '关闭自动隐藏' : 'Turn Hiding Off')
                : (zh ? '启用自动隐藏' : 'Turn Hiding On'),
            extraWidth: extra,
          ));
        case 'dock.menu.magnification':
          if (KitStyle.of(context).chrome.dockWaveMagnification) {
            rows.add((
              text: data.magnificationOn
                  ? (zh ? '关闭放大' : 'Turn Magnification Off')
                  : (zh ? '开启放大' : 'Turn Magnification On'),
              extraWidth: extra,
            ));
          }
        case 'dock.menu.position':
          rows.add((
            text: zh ? '屏幕上的位置' : 'Position on Screen',
            extraWidth: extra + chevronExtra,
          ));
        case 'dock.menu.arrange':
          rows.add((
            text: data.arranging
                ? (zh ? '完成图标排列' : 'Done Arranging')
                : (zh ? '排列图标' : 'Arrange Icons'),
            extraWidth: extra,
          ));
        case 'dock.menu.add_items':
          rows.add((
            text: zh ? '添加文件夹到程序坞…' : 'Add Folder to Dock…',
            extraWidth: extra,
          ));
          rows.add((
            text: zh ? '添加文件到程序坞…' : 'Add File to Dock…',
            extraWidth: extra,
          ));
        case 'dock.menu.custom_actions':
          for (final b in customActions) {
            final parsed =
                b.actionId == 'custom.command' && (b.arg?.trim().isNotEmpty ?? false)
                ? parseKitContextMenuCommand(b.arg!)
                : null;
            final spec = kitActions.byId(b.actionId);
            final label = parsed != null
                ? parsed.label
                : (spec != null ? spec.label(chinese: zh) : (b.arg ?? b.actionId));
            rows.add((text: label, extraWidth: extra));
          }
        case 'dock.menu.task_manager':
          rows.add((
            text: zh ? '任务管理器' : 'Task Manager',
            extraWidth: extra,
          ));
        case 'dock.menu.settings':
          if (opts['showEditLayout'] != false) {
            rows.add((
              text: kitDesktopEditMode.value
                  ? (zh ? '退出桌面编辑模式' : 'Exit Edit Mode')
                  : (zh ? '编辑桌面布局…' : 'Edit Desktop Layout…'),
              extraWidth: extra,
            ));
          }
          rows.add((
            text: _settingsLabel(context, data, zh),
            extraWidth: extra,
          ));
      }
      return;
    }
    for (final c in node.children) {
      visit(c);
    }
  }

  visit(spec.root);
  if (rows.isEmpty) return minWidth;
  return measureDockMenuWidth(
    context,
    rows: rows,
    minWidth: minWidth,
    maxWidth: maxWidth,
  );
}

/// Renders a declarative Dock divider / surface menu from [spec] and [data].
class DeclarativeDockSystemMenu extends StatefulWidget {
  const DeclarativeDockSystemMenu({
    required this.spec,
    required this.data,
    super.key,
  });

  final KitModSpec spec;
  final DockSystemMenuData data;

  @override
  State<DeclarativeDockSystemMenu> createState() =>
      _DeclarativeDockSystemMenuState();
}

class _DeclarativeDockSystemMenuState extends State<DeclarativeDockSystemMenu> {
  @override
  void initState() {
    super.initState();
    registerDockMenuAtoms();
  }

  @override
  Widget build(BuildContext context) {
    final customCount = kitContextMenuActions.forSurface('dock').length;
    final dividers = computeDockSystemMenuLeadingDividers(
      widget.spec,
      widget.data,
      customActionCount: customCount,
    );
    return DockSystemMenuScope(
      data: widget.data,
      leadingDividerAtoms: dividers,
      child: KitModRenderer(
        spec: widget.spec,
        host: KitModHost.dock,
        extraContext: _dockMenuEvalContext(widget.data),
      ),
    );
  }
}

bool _dockMenuAtomsRegistered = false;

/// Registers all declarative Dock divider / surface menu atoms (`dock.menu.*`)
/// in [kitModAtoms]. Safe to call multiple times.
void registerDockMenuAtoms() {
  if (_dockMenuAtomsRegistered) return;
  _dockMenuAtomsRegistered = true;
  kitModAtoms.registerAll(const <KitModAtomSpec>[
    KitModAtomSpec(
      id: 'dock.menu.launcher_system',
      label: 'Dock Menu: System Shortcuts',
      zhLabel: 'Dock 菜单：系统快捷项',
      icon: 'info.circle',
      description: 'About This System, System Settings, and Desktop Settings.',
      builder: _buildLauncherSystemAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.autohide',
      label: 'Dock Menu: Auto-Hide Toggle',
      zhLabel: 'Dock 菜单：自动隐藏开关',
      icon: 'eye.slash',
      description: 'Turn Dock Hiding On or Off.',
      builder: _buildAutoHideAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.magnification',
      label: 'Dock Menu: Magnification Toggle',
      zhLabel: 'Dock 菜单：放大开关',
      icon: 'plus.magnifyingglass',
      description: 'Turn Dock Magnification On or Off.',
      builder: _buildMagnificationAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.position',
      label: 'Dock Menu: Screen Position',
      zhLabel: 'Dock 菜单：屏幕位置',
      icon: 'arrow.up.and.down.and.arrow.left.and.right',
      description: 'Left, Bottom, Top, or Right screen-edge submenu.',
      builder: _buildPositionAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.arrange',
      label: 'Dock Menu: Arrange Icons',
      zhLabel: 'Dock 菜单：排列图标',
      icon: 'rectangle.grid.2x2',
      description: 'Enter or exit inline Dock icon rearrangement mode.',
      builder: _buildArrangeAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.add_items',
      label: 'Dock Menu: Pin Folder & File',
      zhLabel: 'Dock 菜单：添加文件夹与文件',
      icon: 'folder.badge.plus',
      description: 'Add a folder stack or file shortcut directly to the Dock.',
      builder: _buildAddItemsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.custom_actions',
      label: 'Dock Menu: Custom Quick Actions',
      zhLabel: 'Dock 菜单：自定义快捷动作',
      icon: 'bolt.fill',
      description: 'User-configured actions bound to the Dock surface.',
      builder: _buildCustomActionsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.task_manager',
      label: 'Dock Menu: Task Manager',
      zhLabel: 'Dock 菜单：任务管理器',
      icon: 'cpu',
      description: 'Open system monitor / Task Manager.',
      builder: _buildTaskManagerAtom,
    ),
    KitModAtomSpec(
      id: 'dock.menu.settings',
      label: 'Dock Menu: Edit & Dock Settings',
      zhLabel: 'Dock 菜单：编辑布局与设置',
      icon: 'slider.horizontal.3',
      description: 'Edit Desktop Layout and Dock/Taskbar Settings.',
      builder: _buildSettingsAtom,
    ),
  ]);
}

({DockSystemMenuData data, bool leadingDivider, bool zh}) _scopeOf(
  BuildContext context,
  String atomId,
) {
  final zh = kitIsChinese(context);
  final scope = DockSystemMenuScope.maybeOf(context);
  if (scope != null) {
    return (
      data: scope.data,
      leadingDivider: scope.leadingDividerAtoms.contains(atomId),
      zh: zh,
    );
  }
  return (
    data: DockSystemMenuData.previewSample(chinese: zh),
    leadingDivider: atomId == 'dock.menu.position' || atomId == 'dock.menu.settings',
    zh: zh,
  );
}

Widget _section(bool leadingDivider, List<Widget> children) {
  if (children.isEmpty) return const SizedBox.shrink();
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[if (leadingDivider) const DockMenuSeparator(), ...children],
  );
}

Widget _buildLauncherSystemAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.launcher_system');
  if (!s.data.fromLauncher && options['alwaysShow'] != true) {
    return const SizedBox.shrink();
  }
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    if (s.data.aboutSupported)
      DockMenuRow(
        icon: icons ? Icons.info_outline : null,
        label: s.zh ? '关于本机' : 'About This System',
        onTap: s.data.onOpenAbout,
      ),
    DockMenuRow(
      icon: icons ? Icons.settings_outlined : null,
      label: s.zh ? '系统设置…' : 'System Settings…',
      onTap: s.data.onOpenSystemSettings,
    ),
    DockMenuRow(
      icon: icons ? Icons.dashboard_customize_outlined : null,
      label: s.zh ? '桌面设置…' : 'Desktop Settings…',
      onTap: s.data.onOpenDesktopSettings,
    ),
  ]);
}

Widget _buildAutoHideAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.autohide');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    DockMenuRow(
      icon: icons
          ? (s.data.autoHideOn
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined)
          : null,
      label: s.data.autoHideOn
          ? (s.zh ? '关闭自动隐藏' : 'Turn Hiding Off')
          : (s.zh ? '启用自动隐藏' : 'Turn Hiding On'),
      onTap: s.data.onToggleAutoHide,
    ),
  ]);
}

Widget _buildMagnificationAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  if (!KitStyle.of(context).chrome.dockWaveMagnification) {
    return const SizedBox.shrink();
  }
  final s = _scopeOf(context, 'dock.menu.magnification');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    DockMenuRow(
      icon: icons
          ? (s.data.magnificationOn ? Icons.zoom_out : Icons.zoom_in)
          : null,
      label: s.data.magnificationOn
          ? (s.zh ? '关闭放大' : 'Turn Magnification Off')
          : (s.zh ? '开启放大' : 'Turn Magnification On'),
      onTap: s.data.onToggleMagnification,
    ),
  ]);
}

Widget _buildPositionAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.position');
  final icons = options['showIcons'] == true;
  Widget buildOptionRows() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final option in DockPosition.values)
        DockMenuRow(
          icon: icons
              ? switch (option) {
                  DockPosition.left => Icons.align_horizontal_left,
                  DockPosition.bottom => Icons.vertical_align_bottom,
                  DockPosition.top => Icons.vertical_align_top,
                  DockPosition.right => Icons.align_horizontal_right,
                }
              : null,
          label: switch (option) {
            DockPosition.left => s.zh ? '左边' : 'Left',
            DockPosition.bottom => s.zh ? '底部' : 'Bottom',
            DockPosition.top => s.zh ? '顶部' : 'Top',
            DockPosition.right => s.zh ? '右边' : 'Right',
          },
          selected: s.data.position == option,
          leadingCheck: !icons,
          reserveLeadingGutter: !icons,
          onTap: () => s.data.onSetPosition(option),
        ),
    ],
  );
  if (options['inline'] == true) {
    return _section(s.leadingDivider, <Widget>[buildOptionRows()]);
  }
  return _section(s.leadingDivider, <Widget>[
    DockMenuSubmenuRow(
      icon: icons ? Icons.open_with : null,
      label: s.zh ? '屏幕上的位置' : 'Position on Screen',
      submenu: (_) => buildOptionRows(),
    ),
  ]);
}

Widget _buildArrangeAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.arrange');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    DockMenuRow(
      icon: icons
          ? (s.data.arranging
                ? Icons.check_rounded
                : Icons.drag_indicator_rounded)
          : null,
      label: s.data.arranging
          ? (s.zh ? '完成图标排列' : 'Done Arranging')
          : (s.zh ? '排列图标' : 'Arrange Icons'),
      onTap: s.data.onToggleArrange,
    ),
  ]);
}

Widget _buildAddItemsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.add_items');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    DockMenuRow(
      icon: icons ? Icons.create_new_folder_outlined : null,
      label: s.zh ? '添加文件夹到程序坞…' : 'Add Folder to Dock…',
      onTap: s.data.onPickFolder,
    ),
    DockMenuRow(
      icon: icons ? Icons.note_add_outlined : null,
      label: s.zh ? '添加文件到程序坞…' : 'Add File to Dock…',
      onTap: s.data.onPickFile,
    ),
  ]);
}

Widget _buildCustomActionsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.custom_actions');
  final icons = options['showIcons'] == true;
  final bindings = kitContextMenuActions.forSurface('dock');
  if (bindings.isEmpty) return const SizedBox.shrink();
  return _section(s.leadingDivider, <Widget>[
    for (final binding in bindings)
      Builder(
        builder: (context) {
          final isCustomCmd =
              binding.actionId == 'custom.command' &&
              (binding.arg?.trim().isNotEmpty ?? false);
          final parsed = isCustomCmd
              ? parseKitContextMenuCommand(binding.arg!)
              : null;
          final spec = kitActions.byId(binding.actionId);
          final label = parsed != null
              ? parsed.label
              : (spec != null
                    ? spec.label(chinese: s.zh)
                    : (binding.arg ?? binding.actionId));
          return DockMenuRow(
            icon: icons ? Icons.bolt_outlined : null,
            label: label,
            onTap: () {
              s.data.onCloseMenu();
              unawaited(
                parsed != null && parsed.command.isNotEmpty
                    ? runDetached('sh', <String>['-c', parsed.command])
                    : kitActions.invokeBinding(
                        binding,
                        monitorId: s.data.monitorId,
                      ),
              );
            },
          );
        },
      ),
  ]);
}

Widget _buildTaskManagerAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.task_manager');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    DockMenuRow(
      icon: icons ? Icons.monitor_heart_outlined : null,
      label: s.zh ? '任务管理器' : 'Task Manager',
      onTap: () {
        s.data.onCloseMenu();
        unawaited(launchSystemTaskManager(monitorId: s.data.monitorId));
      },
    ),
  ]);
}

Widget _buildSettingsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final s = _scopeOf(context, 'dock.menu.settings');
  final icons = options['showIcons'] == true;
  return _section(s.leadingDivider, <Widget>[
    if (options['showEditLayout'] != false)
      DockMenuRow(
        icon: icons ? Icons.edit_outlined : null,
        label: kitDesktopEditMode.value
            ? (s.zh ? '退出桌面编辑模式' : 'Exit Edit Mode')
            : (s.zh ? '编辑桌面布局…' : 'Edit Desktop Layout…'),
        onTap: s.data.onToggleEditMode,
      ),
    DockMenuRow(
      icon: icons ? Icons.tune : null,
      label: _settingsLabel(context, s.data, s.zh),
      onTap: s.data.onOpenDockSettings,
    ),
  ]);
}
