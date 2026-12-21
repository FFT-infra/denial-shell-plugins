import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dbus/dbus.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_context_menu_actions.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:flutter/widgets.dart';

import 'dock_desktop_actions.dart';
import 'dock_extras.dart';
import 'dock_look.dart' show DockShape;
import 'dock_look_style.dart';
import 'dock_menu.dart';
import 'dock_recent_docs.dart';

/// Live contextual data & callbacks for a Dock application's right-click menu.
class DockAppMenuData {
  const DockAppMenuData({
    required this.appId,
    required this.launchId,
    required this.name,
    required this.pinned,
    required this.windows,
    required this.shownWindows,
    required this.desktopActions,
    required this.recentDocs,
    required this.desktopFilePath,
    required this.workspaceStatus,
    required this.workspaceByWindowId,
    required this.outputs,
    required this.monitorId,
    required this.dockShape,
    required this.showDesktopActions,
    required this.altPressed,
    required this.offWorkspaceOf,
    required this.onCloseMenu,
    required this.onActivateWindow,
    required this.onMinimizeWindow,
    required this.onMinimizeAll,
    this.onHideOthers,
    required this.onShowAll,
    required this.onCloseWindows,
    required this.onForceQuit,
    required this.onLaunch,
    required this.onTogglePin,
    this.audioMuted,
    this.onToggleAudioMute,
    required this.onShowPreviews,
    required this.onMoveToWorkspace,
    required this.onMoveToOutput,
    required this.onOpenRecentDoc,
    required this.onRunDesktopAction,
    required this.onShowInFiles,
    this.autostartEnabled = false,
    this.onToggleAutostart,
    this.appIconBuilder,
    this.isPreviewMock = false,
  });

  final String appId;
  final String? launchId;
  final String name;
  final bool pinned;
  final List<ApplicationWindow> windows;
  final List<ApplicationWindow> shownWindows;
  final List<DesktopAction> desktopActions;
  final List<DockRecentDocument> recentDocs;
  final String? desktopFilePath;
  final WorkspaceStatus workspaceStatus;
  final Map<int, int> workspaceByWindowId;
  final List<({int monitorId, String name})> outputs;
  final int monitorId;
  final DockShape dockShape;
  final bool showDesktopActions;
  final bool altPressed;
  final int? Function(ApplicationWindow window) offWorkspaceOf;
  final VoidCallback onCloseMenu;
  final ValueChanged<int> onActivateWindow;
  final ValueChanged<int> onMinimizeWindow;
  final VoidCallback onMinimizeAll;
  final VoidCallback? onHideOthers;
  final VoidCallback onShowAll;
  final ValueChanged<List<int>> onCloseWindows;
  final Future<void> Function()? onForceQuit;
  final VoidCallback onLaunch;
  final VoidCallback onTogglePin;
  final bool? audioMuted;
  final VoidCallback? onToggleAudioMute;
  final VoidCallback onShowPreviews;
  final void Function(int windowId, int workspace)? onMoveToWorkspace;
  final void Function(int windowId, int monitorId)? onMoveToOutput;
  final ValueChanged<DockRecentDocument> onOpenRecentDoc;
  final ValueChanged<DesktopAction> onRunDesktopAction;
  final VoidCallback onShowInFiles;
  final bool autostartEnabled;
  final VoidCallback? onToggleAutostart;
  final WidgetBuilder? appIconBuilder;
  final bool isPreviewMock;

  ApplicationWindow? get targetWindow {
    if (windows.isEmpty) return null;
    for (final window in windows) {
      if (window.active) return window;
    }
    return windows.first;
  }

  bool get allMinimized =>
      windows.isNotEmpty && windows.every((w) => w.minimized);

  bool get canMoveWorkspace =>
      targetWindow != null &&
      workspaceStatus.count > 1 &&
      onMoveToWorkspace != null;

  bool get canMoveOutput =>
      targetWindow != null && outputs.length > 1 && onMoveToOutput != null;

  /// Realistic sample data used when rendering a Dock App Menu spec inside
  /// Module Studio's live preview canvas.
  static DockAppMenuData previewSample({required bool chinese}) {
    const sampleWindows = <ApplicationWindow>[
      ApplicationWindow(
        id: 101,
        appId: 'org.denial.Terminal',
        title: 'Terminal — zsh',
        active: true,
        minimized: false,
      ),
      ApplicationWindow(
        id: 102,
        appId: 'org.denial.Terminal',
        title: 'shell_config.dart — nvim',
        active: false,
        minimized: true,
      ),
    ];
    return DockAppMenuData(
      appId: 'org.denial.Terminal',
      launchId: 'org.denial.Terminal.desktop',
      name: chinese ? '终端' : 'Terminal',
      pinned: true,
      windows: sampleWindows,
      shownWindows: sampleWindows,
      desktopActions: <DesktopAction>[
        DesktopAction(
          id: 'new-window',
          name: chinese ? '新建窗口' : 'New Window',
          argv: const <String>['foot'],
        ),
      ],
      recentDocs: const <DockRecentDocument>[],
      desktopFilePath: '/usr/share/applications/org.denial.Terminal.desktop',
      workspaceStatus: WorkspaceStatus(
        count: 3,
        active: 1,
        occupied: const <int>{1},
      ),
      workspaceByWindowId: const <int, int>{101: 1, 102: 1},
      outputs: const <({int monitorId, String name})>[],
      monitorId: 0,
      dockShape: DockShape.floating,
      showDesktopActions: true,
      altPressed: false,
      offWorkspaceOf: (_) => null,
      onCloseMenu: () {},
      onActivateWindow: (_) {},
      onMinimizeWindow: (_) {},
      onMinimizeAll: () {},
      onShowAll: () {},
      onCloseWindows: (_) {},
      onForceQuit: () async {},
      onLaunch: () {},
      onTogglePin: () {},
      onShowPreviews: () {},
      onMoveToWorkspace: (_, _) {},
      onMoveToOutput: (_, _) {},
      onOpenRecentDoc: (_) {},
      onRunDesktopAction: (_) {},
      onShowInFiles: () {},
      isPreviewMock: true,
    );
  }
}

/// Inherited scope distributing [DockAppMenuData], smart divider placement, and
/// leading checkmark gutter alignment to all `dock.app.*` atoms.
class DockAppMenuScope extends InheritedWidget {
  const DockAppMenuScope({
    required this.data,
    required this.leadingDividerAtoms,
    required this.reserveLeadingGutter,
    required super.child,
    super.key,
  });

  final DockAppMenuData data;

  /// Set of `atomId`s that should draw a single leading hairline separator
  /// based on the active declarative tree's visible sections.
  final Set<String> leadingDividerAtoms;

  /// True in iconless macOS mode when open windows carry leading `✓`/`♦` marks,
  /// ensuring every menu row aligns along the same crisp vertical text column.
  final bool reserveLeadingGutter;

  static DockAppMenuScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockAppMenuScope>();

  @override
  bool updateShouldNotify(DockAppMenuScope oldWidget) =>
      data != oldWidget.data ||
      reserveLeadingGutter != oldWidget.reserveLeadingGutter ||
      leadingDividerAtoms.length != oldWidget.leadingDividerAtoms.length ||
      !leadingDividerAtoms.containsAll(oldWidget.leadingDividerAtoms);
}

Map<String, Object?> _appEvalContext(DockAppMenuData data) => <String, Object?>{
  'app': <String, Object?>{
    'id': data.appId,
    'name': data.name,
    'running': data.windows.isNotEmpty,
    'pinned': data.pinned,
    'windowCount': data.windows.length,
    'allMinimized': data.allMinimized,
    'altPressed': data.altPressed,
  },
};

/// Measures the compact shrink-to-content width of a declarative Dock app menu
/// for [data] before anchoring, so a 2-row closed app menu shrinks neatly like
/// macOS while longer window titles expand naturally up to [maxWidth].
double measureDockAppMenuWidth(
  BuildContext context, {
  required KitModSpec spec,
  required DockAppMenuData data,
  double minWidth = 102,
  double maxWidth = 268,
}) {
  final chinese = kitIsChinese(context);
  final term = KitStyle.of(context).chrome.dockTerminology;
  final isTaskbarBar = data.dockShape == DockShape.bar;
  final evalCtx = _appEvalContext(data);
  final customActions = kitContextMenuActions.forSurface('dock_app');
  final rows = <({String text, double extraWidth})>[];

  // Base horizontal chrome: margin 5*2 + padding 9*2 = 28, plus 8px breathing room.
  const baseChrome = 36.0;
  const iconExtra = 23.0;
  const chevronExtra = 20.0;
  const gutterExtra = 18.0;

  void visit(KitModNode node) {
    if (node.visibleWhen.trim().isNotEmpty &&
        !evalKitModBool(node.visibleWhen, evalCtx)) {
      return;
    }
    if (node.kind == KitModNodeKind.atom &&
        node.atomId.startsWith('dock.app.')) {
      final opts = node.atomOptions;
      final showIcons = opts['showIcons'] == true;
      final extra = baseChrome + (showIcons ? iconExtra : 0.0);
      switch (node.atomId) {
        case 'dock.app.header':
          if (data.name.trim().isNotEmpty) {
            rows.add((text: data.name, extraWidth: 32));
          }
        case 'dock.app.windows':
          final maxRaw = opts['maxWindows'];
          final maxWin = maxRaw is num ? maxRaw.round().clamp(1, 20) : 8;
          final shown = data.shownWindows.take(maxWin).toList();
          final winGutter =
              !showIcons && shown.any((w) => w.active || w.minimized);
          final inlineExtra = opts['showInlineActions'] == true ? 44.0 : 0.0;
          for (final w in shown) {
            final label = w.title.trim().isEmpty
                ? (chinese ? '未命名窗口' : 'Untitled window')
                : w.title;
            final wsExtra = data.offWorkspaceOf(w) != null ? 24.0 : 0.0;
            rows.add((
              text: label,
              extraWidth:
                  extra +
                  (winGutter ? gutterExtra : 0.0) +
                  inlineExtra +
                  wsExtra,
            ));
          }
        case 'dock.app.recent':
          final maxRaw = opts['maxItems'];
          final maxItems = maxRaw is num ? maxRaw.round().clamp(1, 10) : 5;
          for (final doc in data.recentDocs.take(maxItems)) {
            rows.add((text: doc.name, extraWidth: extra));
          }
        case 'dock.app.actions':
          final winJump = opts['windowsJumpList'] == true;
          rows.add((
            text: winJump
                ? data.name
                : data.windows.isEmpty
                ? (chinese ? '打开' : 'Open')
                : (chinese ? '新建窗口' : 'New Window'),
            extraWidth: extra + (winJump ? 24.0 : 0.0),
          ));
          if (data.showDesktopActions) {
            for (final action in data.desktopActions) {
              rows.add((text: action.name, extraWidth: extra));
            }
          }
        case 'dock.app.options':
          final flat = opts['flat'] == true || isTaskbarBar;
          if (flat) {
            final pinText = term == KitDockTerminology.taskbar || isTaskbarBar
                ? (data.pinned
                      ? (chinese ? '从任务栏取消固定' : 'Unpin from taskbar')
                      : (chinese ? '固定到任务栏' : 'Pin to taskbar'))
                : term == KitDockTerminology.panel
                ? (data.pinned
                      ? (chinese ? '从任务管理器取消固定' : 'Unpin from Task Manager')
                      : (chinese ? '固定到任务管理器' : 'Pin to Task Manager'))
                : (data.pinned
                      ? (chinese ? '取消固定' : 'Unpin')
                      : (chinese ? '固定到常用栏' : 'Pin to Dash'));
            rows.add((text: pinText, extraWidth: extra));
            if (data.canMoveWorkspace) {
              rows.add((
                text: chinese ? '移动到工作区' : 'Move to Workspace',
                extraWidth: extra + chevronExtra,
              ));
            }
            if (data.canMoveOutput) {
              rows.add((
                text: chinese ? '移动到显示器' : 'Move to Display',
                extraWidth: extra + chevronExtra,
              ));
            }
          } else {
            rows.add((
              text: chinese ? '选项' : 'Options',
              extraWidth: extra + chevronExtra,
            ));
          }
        case 'dock.app.window_ops':
          if (data.windows.isNotEmpty) {
            if (opts['showAllWindows'] != false) {
              rows.add((
                text: chinese ? '显示所有窗口' : 'Show All Windows',
                extraWidth: extra,
              ));
            }
            if (opts['showHide'] != false) {
              rows.add((
                text: opts['hideAsMinimize'] == true
                    ? (data.windows.length > 1
                          ? (chinese ? '最小化全部窗口' : 'Minimize All')
                          : (chinese ? '最小化' : 'Minimize'))
                    : data.allMinimized
                    ? (chinese ? '显示' : 'Show')
                    : (chinese ? '隐藏' : 'Hide'),
                extraWidth: extra,
              ));
            }
          }
        case 'dock.app.custom_actions':
          for (final b in customActions) {
            final isCmd =
                b.actionId == 'custom.command' &&
                b.arg != null &&
                b.arg!.trim().isNotEmpty;
            final label = isCmd
                ? parseKitContextMenuCommand(b.arg!).label
                : (kitActions.byId(b.actionId)?.label(chinese: chinese) ??
                      (b.arg ?? b.actionId));
            rows.add((text: label, extraWidth: extra));
          }
        case 'dock.app.quit':
          if (data.windows.isNotEmpty) {
            rows.add((
              text: chinese ? '强制退出' : 'Force Quit',
              extraWidth: extra,
            ));
          }
      }
      return;
    }
    if (node.text.isNotEmpty) {
      rows.add((
        text: evalKitModTemplate(node.text, evalCtx),
        extraWidth: baseChrome,
      ));
    }
    for (final child in node.children) {
      visit(child);
    }
  }

  visit(spec.root);
  return measureDockMenuWidth(
    context,
    rows: rows,
    minWidth: minWidth,
    maxWidth: maxWidth,
  );
}

/// Computes which `dock.app.*` section atoms need a leading separator given
/// the declarative [spec] order, `visibleWhen` conditions, and which sections
/// are currently non-empty.
Set<String> computeDockAppMenuLeadingDividers(
  KitModSpec spec,
  DockAppMenuData data, {
  required List<KitActionBinding> customActions,
}) {
  final evalCtx = _appEvalContext(data);
  final orderedAtoms = <KitModNode>[];
  void visit(KitModNode node) {
    if (node.visibleWhen.trim().isNotEmpty &&
        !evalKitModBool(node.visibleWhen, evalCtx)) {
      return;
    }
    if (node.kind == KitModNodeKind.atom &&
        node.atomId.startsWith('dock.app.')) {
      orderedAtoms.add(node);
      return;
    }
    for (final child in node.children) {
      visit(child);
    }
  }

  visit(spec.root);
  final result = <String>{};
  KitModNode? prevVisible;
  for (final node in orderedAtoms) {
    if (!_isAtomNonEmpty(node, data, customActions: customActions)) continue;
    if (prevVisible != null) {
      final prevGroupsNext =
          prevVisible.atomOptions['groupWithFollowing'] == true;
      final prevIsHeader = prevVisible.atomId == 'dock.app.header';
      if (!prevGroupsNext && !prevIsHeader) {
        result.add(node.atomId);
      }
    }
    prevVisible = node;
  }
  return result;
}

bool _isAtomNonEmpty(
  KitModNode node,
  DockAppMenuData data, {
  required List<KitActionBinding> customActions,
}) {
  switch (node.atomId) {
    case 'dock.app.header':
      return data.name.trim().isNotEmpty;
    case 'dock.app.windows':
      return data.windows.isNotEmpty;
    case 'dock.app.recent':
      return data.recentDocs.isNotEmpty;
    case 'dock.app.actions':
      return true;
    case 'dock.app.options':
      return true;
    case 'dock.app.window_ops':
      final showAll = node.atomOptions['showAllWindows'] != false;
      final showHide = node.atomOptions['showHide'] != false;
      return data.windows.isNotEmpty && (showAll || showHide);
    case 'dock.app.custom_actions':
      return customActions.isNotEmpty;
    case 'dock.app.quit':
      return data.windows.isNotEmpty;
    default:
      return false;
  }
}

/// Stateful host that renders any declarative Dock App Menu [KitModSpec] while
/// tracking live `Alt`/`Option` modifier state (for authentic macOS
/// `Quit` <-> `Force Quit` swapping) and custom `dock_app` menu actions.
class DeclarativeDockAppMenu extends StatefulWidget {
  const DeclarativeDockAppMenu({
    required this.spec,
    required this.data,
    super.key,
  });

  final KitModSpec spec;
  final DockAppMenuData data;

  @override
  State<DeclarativeDockAppMenu> createState() => _DeclarativeDockAppMenuState();
}

class _DeclarativeDockAppMenuState extends State<DeclarativeDockAppMenu> {
  bool _altPressed = HardwareKeyboard.instance.isAltPressed;

  @override
  void initState() {
    super.initState();
    registerDockAppMenuAtoms();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    kitContextMenuActions.addListener(_onChanged);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    kitContextMenuActions.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  bool _onHardwareKey(KeyEvent event) {
    final next = HardwareKeyboard.instance.isAltPressed;
    if (next != _altPressed && mounted) {
      setState(() => _altPressed = next);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final customActions = kitContextMenuActions.forSurface('dock_app');
    final liveData = _altPressed == widget.data.altPressed
        ? widget.data
        : DockAppMenuData(
            appId: widget.data.appId,
            launchId: widget.data.launchId,
            name: widget.data.name,
            pinned: widget.data.pinned,
            windows: widget.data.windows,
            shownWindows: widget.data.shownWindows,
            desktopActions: widget.data.desktopActions,
            recentDocs: widget.data.recentDocs,
            desktopFilePath: widget.data.desktopFilePath,
            workspaceStatus: widget.data.workspaceStatus,
            workspaceByWindowId: widget.data.workspaceByWindowId,
            outputs: widget.data.outputs,
            monitorId: widget.data.monitorId,
            dockShape: widget.data.dockShape,
            showDesktopActions: widget.data.showDesktopActions,
            altPressed: _altPressed,
            offWorkspaceOf: widget.data.offWorkspaceOf,
            onCloseMenu: widget.data.onCloseMenu,
            onActivateWindow: widget.data.onActivateWindow,
            onMinimizeWindow: widget.data.onMinimizeWindow,
            onMinimizeAll: widget.data.onMinimizeAll,
            onHideOthers: widget.data.onHideOthers,
            onShowAll: widget.data.onShowAll,
            onCloseWindows: widget.data.onCloseWindows,
            onForceQuit: widget.data.onForceQuit,
            onLaunch: widget.data.onLaunch,
            onTogglePin: widget.data.onTogglePin,
            onShowPreviews: widget.data.onShowPreviews,
            onMoveToWorkspace: widget.data.onMoveToWorkspace,
            onMoveToOutput: widget.data.onMoveToOutput,
            onOpenRecentDoc: widget.data.onOpenRecentDoc,
            onRunDesktopAction: widget.data.onRunDesktopAction,
            onShowInFiles: widget.data.onShowInFiles,
            autostartEnabled: widget.data.autostartEnabled,
            onToggleAutostart: widget.data.onToggleAutostart,
            appIconBuilder: widget.data.appIconBuilder,
            isPreviewMock: widget.data.isPreviewMock,
          );
    final leadingDividers = computeDockAppMenuLeadingDividers(
      widget.spec,
      liveData,
      customActions: customActions,
    );

    return DockAppMenuScope(
      data: liveData,
      leadingDividerAtoms: leadingDividers,
      reserveLeadingGutter: false,
      child: KitModRenderer(
        spec: widget.spec,
        host: KitModHost.dock,
        extraContext: _appEvalContext(liveData),
      ),
    );
  }
}

bool _dockAppAtomsRegistered = false;

/// Registers all 8 declarative Dock Application Context Menu atoms in
/// [kitModAtoms]. Safe to call multiple times.
void registerDockAppMenuAtoms() {
  if (_dockAppAtomsRegistered) return;
  _dockAppAtomsRegistered = true;
  kitModAtoms.registerAll(const <KitModAtomSpec>[
    KitModAtomSpec(
      id: 'dock.app.header',
      label: 'Dock App: Title Header',
      zhLabel: 'Dock 应用菜单：标题头',
      icon: 'textformat',
      description: 'Optional application title caption at the top of the menu.',
      builder: _buildHeaderAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.windows',
      label: 'Dock App: Open Windows',
      zhLabel: 'Dock 应用菜单：窗口列表',
      icon: 'macwindow',
      description:
          'Active and minimized windows with macOS ✓/♦ markers or inline actions.',
      builder: _buildWindowsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.recent',
      label: 'Dock App: Recent Documents',
      zhLabel: 'Dock 应用菜单：最近文档',
      icon: 'doc',
      description: 'Recently opened files associated with this application.',
      builder: _buildRecentAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.actions',
      label: 'Dock App: Launch & Desktop Actions',
      zhLabel: 'Dock 应用菜单：打开与应用动作',
      icon: 'plus.square',
      description: 'Open / New Window plus .desktop Jump List actions.',
      builder: _buildActionsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.options',
      label: 'Dock App: Options & Assignment',
      zhLabel: 'Dock 应用菜单：选项与固定',
      icon: 'slider.horizontal.3',
      description:
          'macOS Options submenu (Keep in Dock, Show in Files, Assign To) or flat pin controls.',
      builder: _buildOptionsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.window_ops',
      label: 'Dock App: Show All & Hide',
      zhLabel: 'Dock 应用菜单：显示全部与隐藏',
      icon: 'eye.slash',
      description: 'Show All Windows exposé and Hide / Show (or Minimize).',
      builder: _buildWindowOpsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.custom_actions',
      label: 'Dock App: Custom Quick Actions',
      zhLabel: 'Dock 应用菜单：自定义右键动作',
      icon: 'bolt.fill',
      description:
          'User-configured dock_app actions from Actions & Automation.',
      builder: _buildCustomActionsAtom,
    ),
    KitModAtomSpec(
      id: 'dock.app.quit',
      label: 'Dock App: Quit / Force Quit',
      zhLabel: 'Dock 应用菜单：退出与强制退出',
      icon: 'power',
      description:
          'Quit / Close Window with live Alt/Option Force Quit swap on macOS.',
      builder: _buildQuitAtom,
    ),
  ]);
}

({
  DockAppMenuData data,
  bool leadingDivider,
  bool reserveGutter,
  bool chinese,
}) _resolveScope(BuildContext context, String atomId) {
  final chinese = kitIsChinese(context);
  final scope = DockAppMenuScope.maybeOf(context);
  if (scope != null) {
    return (
      data: scope.data,
      leadingDivider: scope.leadingDividerAtoms.contains(atomId),
      reserveGutter: scope.reserveLeadingGutter,
      chinese: chinese,
    );
  }
  // Module Studio preview fallback when rendered outside a live Dock overlay.
  final sample = DockAppMenuData.previewSample(chinese: chinese);
  final defaultDividers = <String>{
    'dock.app.actions',
    'dock.app.options',
    'dock.app.window_ops',
    'dock.app.custom_actions',
  };
  return (
    data: sample,
    leadingDivider: defaultDividers.contains(atomId),
    reserveGutter: false,
    chinese: chinese,
  );
}

Widget _wrapSection({
  required bool leadingDivider,
  required List<Widget> children,
}) {
  if (children.isEmpty) return const SizedBox.shrink();
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (leadingDivider) const DockMenuSeparator(),
      ...children,
    ],
  );
}

Widget _buildHeaderAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.header');
  if (resolved.data.name.trim().isEmpty) return const SizedBox.shrink();
  final theme = context.shellTheme;
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 5),
    child: Text(
      resolved.data.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.text.systemBarCaption.inLook.copyWith(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: theme.colors.textTertiary,
      ),
    ),
  );
}

Widget _buildWindowsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.windows');
  final data = resolved.data;
  if (data.windows.isEmpty) return const SizedBox.shrink();
  final chinese = resolved.chinese;
  final theme = context.shellTheme;
  final colors = theme.colors;
  final showIcons = options['showIcons'] == true;
  final showInlineActions = options['showInlineActions'] == true;
  final showHeader = options['showHeader'] == true;
  final maxRaw = options['maxWindows'];
  final maxWindows = maxRaw is num ? maxRaw.round().clamp(1, 20) : 8;
  final shown = data.shownWindows.take(maxWindows).toList();
  final gutter =
      !showIcons && shown.any((w) => w.active || w.minimized);

  final rows = <Widget>[
    if (showHeader)
      DockMenuSectionLabel(
        chinese ? '打开的窗口' : 'Open Windows',
        reserveLeadingGutter: gutter,
      ),
    for (final window in shown)
      DockMenuRow(
        icon: showIcons
            ? (window.minimized
                  ? KitIcons.minus
                  : window.active
                  ? KitIcons.checkmark
                  : KitIcons.rectangleStack)
            : null,
        leading: !showIcons
            ? (window.minimized
                  ? const _MinimizedDiamond()
                  : window.active
                  ? const Icon(KitIcons.checkmark, size: 12.5)
                  : null)
            : null,
        reserveLeadingGutter: gutter,
        label: window.title.trim().isEmpty
            ? (chinese ? '未命名窗口' : 'Untitled window')
            : window.title,
        onMiddleTap: () {
          if (data.windows.length <= 1) data.onCloseMenu();
          data.onCloseWindows(<int>[window.id]);
        },
        trailing: _buildWindowTrailing(
          data: data,
          window: window,
          colors: colors,
          showInlineActions: showInlineActions,
        ),
        onTap: () => data.onActivateWindow(window.id),
      ),
    if (data.windows.length > maxWindows && showInlineActions)
      DockMenuRow(
        icon: showIcons ? KitIcons.rectangleStack : null,
        reserveLeadingGutter: gutter,
        label: chinese ? '显示所有窗口' : 'Show All Windows',
        onTap: data.onShowPreviews,
      ),
  ];

  return _wrapSection(leadingDivider: resolved.leadingDivider, children: rows);
}

Widget? _buildWindowTrailing({
  required DockAppMenuData data,
  required ApplicationWindow window,
  required ShellColorScheme colors,
  required bool showInlineActions,
}) {
  final ws = data.offWorkspaceOf(window);
  if (ws == null && !showInlineActions) return null;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (ws != null)
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            'W$ws',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: colors.textTertiary,
            ),
          ),
        ),
      if (showInlineActions) ...<Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (window.minimized) {
              data.onActivateWindow(window.id);
            } else {
              data.onMinimizeWindow(window.id);
              data.onCloseMenu();
            }
          },
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Icon(
              window.minimized ? KitIcons.resize : KitIcons.minus,
              size: 13.5,
              color: colors.textSecondary,
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (data.windows.length <= 1) data.onCloseMenu();
            data.onCloseWindows(<int>[window.id]);
          },
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Icon(
              KitIcons.xmark,
              size: 13.5,
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    ],
  );
}

class _MinimizedDiamond extends StatelessWidget {
  const _MinimizedDiamond();

  @override
  Widget build(BuildContext context) {
    final ink = IconTheme.of(context).color ?? context.shellTheme.colors.textSecondary;
    return Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 5.5,
        height: 5.5,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

Widget _buildRecentAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.recent');
  final data = resolved.data;
  if (data.recentDocs.isEmpty) return const SizedBox.shrink();
  final chinese = resolved.chinese;
  final showIcons = options['showIcons'] == true;
  final showHeader = options['showHeader'] != false;
  final maxRaw = options['maxItems'];
  final maxItems = maxRaw is num ? maxRaw.round().clamp(1, 10) : 5;
  final gutter = !showIcons && resolved.reserveGutter;
  final term = KitStyle.of(context).chrome.dockTerminology;

  return _wrapSection(
    leadingDivider: resolved.leadingDivider,
    children: <Widget>[
      if (showHeader)
        DockMenuSectionLabel(
          term == KitDockTerminology.taskbar
              ? (chinese ? '最近' : 'Recent')
              : (chinese ? '最近文档' : 'Recent Documents'),
          reserveLeadingGutter: gutter,
        ),
      for (final doc in data.recentDocs.take(maxItems))
        DockMenuRow(
          icon: showIcons ? KitIcons.doc : null,
          reserveLeadingGutter: gutter,
          label: doc.name,
          onTap: () {
            data.onCloseMenu();
            data.onOpenRecentDoc(doc);
          },
        ),
    ],
  );
}

IconData _desktopActionIcon(DesktopAction action) {
  final hint = '${action.icon ?? ''} ${action.id}'.toLowerCase();
  if (hint.contains('trash') ||
      hint.contains('delete') ||
      hint.contains('uninstall') ||
      hint.contains('remove')) {
    return KitIcons.trash;
  }
  if (hint.contains('private') ||
      hint.contains('incognito') ||
      hint.contains('secret')) {
    return KitIcons.eyeSlash;
  }
  if (hint.contains('new-window') ||
      hint.contains('window-new') ||
      hint.contains('window')) {
    return KitIcons.plus;
  }
  if (hint.contains('pref') ||
      hint.contains('setting') ||
      hint.contains('config')) {
    return KitIcons.gear;
  }
  return KitIcons.bolt;
}

bool _isDuplicateNewWindowAction(DesktopAction action) {
  final id = action.id.toLowerCase();
  final name = action.name.trim().toLowerCase();
  return id == 'new-window' ||
      id == 'window-new' ||
      id == 'newwindow' ||
      name == 'new window' ||
      name == '新建窗口' ||
      name == '新窗口';
}

Widget _buildActionsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.actions');
  final data = resolved.data;
  final chinese = resolved.chinese;
  final showIcons = options['showIcons'] == true;
  final desktopActionsFirst = options['desktopActionsFirst'] == true;
  final showHeader = options['showHeader'] == true;
  final windowsJumpList = options['windowsJumpList'] == true;
  final gutter = !showIcons && resolved.reserveGutter;
  final desktopList = data.showDesktopActions
      ? data.desktopActions
      : const <DesktopAction>[];
  final hasNewWindowAction = desktopList.any(_isDuplicateNewWindowAction);

  final launchRow = DockMenuRow(
    icon: showIcons && !windowsJumpList ? KitIcons.plus : null,
    leading: windowsJumpList && data.appIconBuilder != null
        ? SizedBox(
            width: 16,
            height: 16,
            child: data.appIconBuilder!(context),
          )
        : null,
    reserveLeadingGutter: gutter,
    label: windowsJumpList
        ? (data.windows.isNotEmpty
              ? (chinese ? '打开新窗口' : 'Open new window')
              : data.name)
        : data.windows.isEmpty
        ? (chinese ? '打开' : 'Open')
        : (chinese ? '新建窗口' : 'New Window'),
    onTap: () {
      data.onCloseMenu();
      data.onLaunch();
    },
  );

  final actionRows = <Widget>[
    for (final action in desktopList)
      DockMenuRow(
        icon: showIcons ? _desktopActionIcon(action) : null,
        reserveLeadingGutter: gutter,
        label: action.name,
        onTap: () {
          data.onCloseMenu();
          data.onRunDesktopAction(action);
        },
      ),
  ];

  final children = <Widget>[];
  if (windowsJumpList) {
    if (actionRows.isNotEmpty) {
      if (showHeader) {
        children.add(
          DockMenuSectionLabel(
            chinese ? '任务' : 'Tasks',
            reserveLeadingGutter: gutter,
          ),
        );
      }
      children.addAll(actionRows);
      children.add(const DockMenuSeparator());
    }
    children.add(launchRow);
  } else if (desktopActionsFirst) {
    children.addAll(actionRows);
    if (!hasNewWindowAction || data.windows.isEmpty) {
      children.add(launchRow);
    }
  } else {
    // macOS natural order: New Window / Open, followed by distinct app actions.
    if (data.windows.isEmpty || !hasNewWindowAction) {
      children.add(launchRow);
    }
    children.addAll(actionRows);
  }

  return _wrapSection(
    leadingDivider: resolved.leadingDivider,
    children: children,
  );
}

Widget _buildOptionsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.options');
  final data = resolved.data;
  final chinese = resolved.chinese;
  final term = KitStyle.of(context).chrome.dockTerminology;
  final isTaskbarBar = data.dockShape == DockShape.bar;
  final flat = options['flat'] == true || isTaskbarBar;
  final showIcons = options['showIcons'] == true;
  final showInFiles = options['showInFiles'] != false;
  final gutter = !showIcons && resolved.reserveGutter;
  final target = data.targetWindow;
  final currentWorkspace = target == null
      ? null
      : data.workspaceByWindowId[target.id];

  final pinLabel = term == KitDockTerminology.taskbar || isTaskbarBar
      ? (data.pinned
            ? (chinese ? '从任务栏取消固定' : 'Unpin from taskbar')
            : (chinese ? '固定到任务栏' : 'Pin to taskbar'))
      : term == KitDockTerminology.panel
      ? (data.pinned
            ? (chinese ? '从任务管理器取消固定' : 'Unpin from Task Manager')
            : (chinese ? '固定到任务管理器' : 'Pin to Task Manager'))
      : term == KitDockTerminology.dash
      ? (data.pinned
            ? (chinese ? '取消固定' : 'Unpin')
            : (chinese ? '固定到常用栏' : 'Pin to Dash'))
      : (chinese ? '在程序坞中保留' : 'Keep in Dock');

  if (flat) {
    final rows = <Widget>[
      DockMenuRow(
        icon: showIcons
            ? (data.pinned ? Icons.push_pin : Icons.push_pin_outlined)
            : null,
        reserveLeadingGutter: gutter,
        label: pinLabel,
        onTap: () {
          data.onCloseMenu();
          data.onTogglePin();
        },
      ),
      if (data.audioMuted != null && data.onToggleAudioMute != null)
        DockMenuRow(
          icon: showIcons
              ? (data.audioMuted!
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded)
              : null,
          reserveLeadingGutter: gutter,
          label: data.audioMuted!
              ? (chinese ? '取消静音' : 'Unmute')
              : (chinese ? '静音此应用' : 'Mute'),
          onTap: () {
            data.onCloseMenu();
            data.onToggleAudioMute!();
          },
        ),
      if (data.canMoveWorkspace && target != null)
        DockMenuSubmenuRow(
          icon: showIcons ? KitIcons.grid : null,
          reserveLeadingGutter: gutter,
          label: chinese ? '移动到工作区' : 'Move to Workspace',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var ws = 1; ws <= data.workspaceStatus.count; ws++)
                DockMenuRow(
                  leadingCheck: !showIcons,
                  label: chinese ? '工作区 $ws' : 'Workspace $ws',
                  selected: currentWorkspace == ws,
                  onTap: () {
                    data.onCloseMenu();
                    data.onMoveToWorkspace!(target.id, ws);
                  },
                ),
            ],
          ),
        ),
      if (data.canMoveOutput && target != null)
        DockMenuSubmenuRow(
          icon: showIcons ? KitIcons.desktopcomputer : null,
          reserveLeadingGutter: gutter,
          label: chinese ? '移动到显示器' : 'Move to Display',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final output in data.outputs)
                DockMenuRow(
                  leadingCheck: !showIcons,
                  label: output.name,
                  selected: output.monitorId == data.monitorId,
                  onTap: () {
                    data.onCloseMenu();
                    data.onMoveToOutput!(target.id, output.monitorId);
                  },
                ),
            ],
          ),
        ),
    ];
    return _wrapSection(leadingDivider: resolved.leadingDivider, children: rows);
  }

  // Authentic macOS "Options >" submenu:
  //   Remove from Dock / Keep in Dock
  //   [✓] Open at Login
  //   Show in Files
  //   ───────────────
  //   Assign To (Workspaces / Displays)
  final hasDesktopFile =
      data.desktopFilePath != null && data.desktopFilePath!.isNotEmpty;
  final showAutostart = options['showAutostart'] != false && hasDesktopFile;
  final showFilesRow = showInFiles && hasDesktopFile;
  final hasAssign = data.canMoveWorkspace || data.canMoveOutput;
  final macPinLabel = data.pinned
      ? (chinese ? '从程序坞中移除' : 'Remove from Dock')
      : (chinese ? '在程序坞中保留' : 'Keep in Dock');
  final submenuRows = <({String text, double extraWidth})>[
    (text: macPinLabel, extraWidth: 52),
    if (showAutostart)
      (text: chinese ? '登录时打开' : 'Open at Login', extraWidth: 52),
    if (showFilesRow)
      (
        text: chinese ? '在文件管理器中显示' : 'Show in File Manager',
        extraWidth: 52,
      ),
    if (hasAssign && data.canMoveWorkspace)
      for (var ws = 1; ws <= data.workspaceStatus.count; ws++)
        (text: chinese ? '工作区 $ws' : 'Workspace $ws', extraWidth: 52),
    if (hasAssign && data.canMoveOutput)
      for (final output in data.outputs)
        (text: output.name, extraWidth: 52),
  ];
  final submenuWidth = measureDockMenuWidth(
    context,
    rows: submenuRows,
    minWidth: 132,
    maxWidth: 216,
  );

  return _wrapSection(
    leadingDivider: resolved.leadingDivider,
    children: <Widget>[
      DockMenuSubmenuRow(
        icon: showIcons ? KitIcons.gear : null,
        reserveLeadingGutter: gutter,
        submenuWidth: submenuWidth,
        label: chinese ? '选项' : 'Options',
        submenu: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DockMenuRow(
              reserveLeadingGutter: true,
              label: macPinLabel,
              onTap: () {
                data.onCloseMenu();
                data.onTogglePin();
              },
            ),
            if (data.audioMuted != null && data.onToggleAudioMute != null)
              DockMenuRow(
                reserveLeadingGutter: true,
                label: data.audioMuted!
                    ? (chinese ? '取消静音' : 'Unmute')
                    : (chinese ? '静音此应用' : 'Mute'),
                onTap: () {
                  data.onCloseMenu();
                  data.onToggleAudioMute!();
                },
              ),
            if (showAutostart)
              DockMenuRow(
                leadingCheck: true,
                selected: data.autostartEnabled,
                label: chinese ? '登录时打开' : 'Open at Login',
                onTap: () {
                  data.onCloseMenu();
                  data.onToggleAutostart?.call();
                },
              ),
            if (showFilesRow)
              DockMenuRow(
                reserveLeadingGutter: true,
                label: chinese ? '在文件管理器中显示' : 'Show in File Manager',
                onTap: () {
                  data.onCloseMenu();
                  data.onShowInFiles();
                },
              ),
            if (hasAssign && target != null) ...<Widget>[
              const DockMenuSeparator(),
              if (data.canMoveWorkspace) ...<Widget>[
                DockMenuSectionLabel(
                  chinese ? '分配给' : 'Assign To',
                  reserveLeadingGutter: true,
                ),
                for (var ws = 1; ws <= data.workspaceStatus.count; ws++)
                  DockMenuRow(
                    leadingCheck: true,
                    selected: currentWorkspace == ws,
                    label: chinese ? '工作区 $ws' : 'Workspace $ws',
                    onTap: () {
                      data.onCloseMenu();
                      data.onMoveToWorkspace!(target.id, ws);
                    },
                  ),
              ],
              if (data.canMoveOutput) ...<Widget>[
                if (data.canMoveWorkspace) const DockMenuSeparator(),
                DockMenuSectionLabel(
                  chinese ? '显示器' : 'Display',
                  reserveLeadingGutter: true,
                ),
                for (final output in data.outputs)
                  DockMenuRow(
                    leadingCheck: true,
                    selected: output.monitorId == data.monitorId,
                    label: output.name,
                    onTap: () {
                      data.onCloseMenu();
                      data.onMoveToOutput!(target.id, output.monitorId);
                    },
                  ),
              ],
            ],
          ],
        ),
      ),
    ],
  );
}

Widget _buildWindowOpsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.window_ops');
  final data = resolved.data;
  if (data.windows.isEmpty) return const SizedBox.shrink();
  final chinese = resolved.chinese;
  final showIcons = options['showIcons'] == true;
  final showAllWindows = options['showAllWindows'] != false;
  final showHide = options['showHide'] != false;
  final hideAsMinimize = options['hideAsMinimize'] == true;
  final gutter = !showIcons && resolved.reserveGutter;

  final rows = <Widget>[
    if (showAllWindows)
      DockMenuRow(
        icon: showIcons ? KitIcons.rectangleStack : null,
        reserveLeadingGutter: gutter,
        label: chinese ? '显示所有窗口' : 'Show All Windows',
        onTap: data.onShowPreviews,
      ),
    if (showHide)
      () {
        final swapToHideOthers =
            !hideAsMinimize && data.altPressed && data.onHideOthers != null;
        return DockMenuRow(
          icon: showIcons
              ? (hideAsMinimize ? KitIcons.minus : KitIcons.eyeSlash)
              : null,
          reserveLeadingGutter: gutter,
          label: swapToHideOthers
              ? (chinese ? '隐藏其他' : 'Hide Others')
              : hideAsMinimize
              ? (data.windows.length > 1
                    ? (chinese ? '最小化全部窗口' : 'Minimize All')
                    : (chinese ? '最小化' : 'Minimize'))
              : data.allMinimized
              ? (chinese ? '显示' : 'Show')
              : (chinese ? '隐藏' : 'Hide'),
          onTap: () {
            if (swapToHideOthers) {
              data.onHideOthers!();
            } else if (data.allMinimized && !hideAsMinimize) {
              data.onShowAll();
            } else {
              data.onMinimizeAll();
            }
          },
        );
      }(),
  ];

  return _wrapSection(leadingDivider: resolved.leadingDivider, children: rows);
}

Widget _buildCustomActionsAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final bindings = kitContextMenuActions.forSurface('dock_app');
  if (bindings.isEmpty) return const SizedBox.shrink();
  final resolved = _resolveScope(context, 'dock.app.custom_actions');
  final data = resolved.data;
  final chinese = resolved.chinese;
  final showIcons = options['showIcons'] == true;
  final gutter = !showIcons && resolved.reserveGutter;

  return _wrapSection(
    leadingDivider: resolved.leadingDivider,
    children: <Widget>[
      for (final binding in bindings)
        Builder(
          builder: (context) {
            final isCustomCmd =
                binding.actionId == 'custom.command' &&
                binding.arg != null &&
                binding.arg!.trim().isNotEmpty;
            final parsedCmd = isCustomCmd
                ? buildKitContextMenuShellCommand(
                    binding.arg!,
                    appId: data.appId,
                    appName: data.name,
                    launchId: data.launchId ?? data.appId,
                  )
                : null;
            final spec = kitActions.byId(binding.actionId);
            final label = parsedCmd != null
                ? parsedCmd.label
                : (spec != null
                      ? spec.label(chinese: chinese)
                      : (binding.arg ?? binding.actionId));
            return DockMenuRow(
              icon: showIcons ? KitIcons.bolt : null,
              reserveLeadingGutter: gutter,
              label: label,
              onTap: () {
                data.onCloseMenu();
                if (data.isPreviewMock) return;
                if (parsedCmd != null && parsedCmd.command.isNotEmpty) {
                  unawaited(
                    runDetached(
                      'sh',
                      <String>['-c', parsedCmd.command],
                      environment: parsedCmd.environment.isEmpty
                          ? null
                          : parsedCmd.environment,
                      timeout: const Duration(seconds: 30),
                    ),
                  );
                } else {
                  unawaited(
                    kitActions.invokeBinding(
                      binding,
                      monitorId: data.monitorId,
                    ),
                  );
                }
              },
            );
          },
        ),
    ],
  );
}

Widget _buildQuitAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
  required bool compact,
}) {
  final resolved = _resolveScope(context, 'dock.app.quit');
  final data = resolved.data;
  if (data.windows.isEmpty) return const SizedBox.shrink();
  final chinese = resolved.chinese;
  final term = KitStyle.of(context).chrome.dockTerminology;
  final isTaskbarBar = data.dockShape == DockShape.bar;
  final showIcons = options['showIcons'] == true;
  final forceMode = options['forceQuitMode'] is String
      ? options['forceQuitMode'] as String
      : 'altSwap';
  final gutter = !showIcons && resolved.reserveGutter;
  final canForceQuit = data.onForceQuit != null;

  final closeLabel = term == KitDockTerminology.taskbar || isTaskbarBar
      ? (data.windows.length > 1
            ? (chinese ? '关闭所有窗口' : 'Close all windows')
            : (chinese ? '关闭窗口' : 'Close window'))
      : term == KitDockTerminology.panel
      ? (data.windows.length > 1
            ? (chinese ? '关闭全部' : 'Close All')
            : (chinese ? '关闭' : 'Close'))
      : (chinese ? '退出' : 'Quit');

  final swapToForce =
      forceMode == 'altSwap' && data.altPressed && canForceQuit;

  final rows = <Widget>[
    if (swapToForce)
      DockMenuRow(
        icon: showIcons ? KitIcons.xmark : null,
        reserveLeadingGutter: gutter,
        label: chinese ? '强制退出' : 'Force Quit',
        onTap: () {
          data.onCloseMenu();
          unawaited(data.onForceQuit!());
        },
      )
    else
      DockMenuRow(
        icon: showIcons ? KitIcons.power : null,
        reserveLeadingGutter: gutter,
        label: closeLabel,
        onTap: () {
          final ids = <int>[for (final w in data.windows) w.id];
          data.onCloseMenu();
          if (ids.isNotEmpty) data.onCloseWindows(ids);
        },
      ),
    if (forceMode == 'always' && canForceQuit)
      DockMenuRow(
        icon: showIcons ? KitIcons.xmark : null,
        reserveLeadingGutter: gutter,
        label: chinese ? '强制退出' : 'Force Quit',
        onTap: () {
          data.onCloseMenu();
          unawaited(data.onForceQuit!());
        },
      ),
  ];

  return _wrapSection(leadingDivider: resolved.leadingDivider, children: rows);
}

/// Reveals [filePath] in the active file manager, preferring the standard
/// freedesktop DBus `org.freedesktop.FileManager1.ShowItems` call so the file
/// is highlighted directly, and falling back to opening its parent directory.
Future<void> showDockDesktopFileInFiles(String? filePath) async {
  if (filePath == null || filePath.trim().isEmpty) return;
  final fileUri = Uri.file(filePath).toString();
  DBusClient? client;
  try {
    client = DBusClient.session();
    final remote = DBusRemoteObject(
      client,
      name: 'org.freedesktop.FileManager1',
      path: DBusObjectPath('/org/freedesktop/FileManager1'),
    );
    await remote
        .callMethod(
          'org.freedesktop.FileManager1',
          'ShowItems',
          <DBusValue>[
            DBusArray.string(<String>[fileUri]),
            const DBusString(''),
          ],
          replySignature: DBusSignature.empty,
        )
        .timeout(const Duration(seconds: 2));
    return;
  } on Object {
    // Fall back to opening the parent directory via xdg-open when no
    // FileManager1 DBus service responds on the session bus.
  } finally {
    await client?.close();
  }
  final parentDir = File(filePath).parent.path;
  if (parentDir.isEmpty) return;
  await DockExtras.openPath(parentDir);
}
