import 'dart:async';
import 'dart:ui' as ui;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import 'launchpad_model.dart';
import 'launchpad_prefs.dart';

/// Builds right-click menu actions for a Launchpad application tile.
List<LaunchpadMenuAction> buildLaunchpadAppMenuActions({
  required String appId,
  required bool zh,
  required bool batchMode,
  required VoidCallback onLaunch,
  required VoidCallback onShowInLayout,
  required VoidCallback onToggleBatch,
  required VoidCallback onOpenSettings,
  VoidCallback? onPinToDock,
  VoidCallback? onRevealDesktopFile,
  String? desktopFilePath,
  String? insideFolderId,
  bool isPinnedInFolder = false,
  VoidCallback? onTogglePinInFolder,
  bool showInLayoutOption = false,
}) {
  final hidden = shellLaunchpadLayout.isHidden(appId);
  return <LaunchpadMenuAction>[
    LaunchpadMenuAction(
      label: zh ? '打开' : 'Open',
      icon: Icons.open_in_new_rounded,
      onSelected: onLaunch,
    ),
    if (onPinToDock != null)
      LaunchpadMenuAction(
        label: zh ? '在程序坞中固定 / 取消固定' : 'Pin / Unpin in Dock',
        icon: Icons.push_pin_rounded,
        onSelected: onPinToDock,
      ),
    if (showInLayoutOption && !hidden)
      LaunchpadMenuAction(
        label: zh ? '在布局中显示' : 'Show in Layout',
        icon: Icons.my_location_rounded,
        onSelected: onShowInLayout,
      ),
    if (onRevealDesktopFile != null)
      LaunchpadMenuAction(
        label: zh ? '在文件管理器中显示' : 'Show in Files',
        icon: Icons.folder_open_rounded,
        onSelected: onRevealDesktopFile,
      ),
    LaunchpadMenuAction(
      label: desktopFilePath != null
          ? (zh ? '复制应用路径' : 'Copy App Path')
          : (zh ? '复制应用 ID' : 'Copy App ID'),
      icon: Icons.copy_rounded,
      onSelected: () => unawaited(
        Clipboard.setData(ClipboardData(text: desktopFilePath ?? appId)),
      ),
    ),
    if (insideFolderId != null && onTogglePinInFolder != null)
      LaunchpadMenuAction(
        label: isPinnedInFolder
            ? (zh ? '取消快速启动置顶' : 'Unpin from Quick Launch')
            : (zh ? '置顶到文件夹快速启动' : 'Pin to Quick Launch Top'),
        icon: isPinnedInFolder ? Icons.star_border_rounded : Icons.star_rounded,
        dividerBefore: true,
        onSelected: onTogglePinInFolder,
      ),
    if (insideFolderId != null)
      LaunchpadMenuAction(
        label: zh ? '移出文件夹' : 'Remove from Folder',
        icon: Icons.drive_file_move_rtl_rounded,
        dividerBefore: onTogglePinInFolder == null,
        onSelected: () => shellLaunchpadLayout.removeAppFromFolder(
          insideFolderId,
          appId,
          perPage: shellLaunchpadPrefs.perPage,
        ),
      ),
    if (insideFolderId == null && !showInLayoutOption)
      LaunchpadMenuAction(
        label: batchMode
            ? (zh ? '结束批量选择' : 'Finish Batch Selection')
            : (zh ? '批量选择应用' : 'Batch Select Apps'),
        icon: Icons.checklist_rounded,
        dividerBefore: true,
        onSelected: onToggleBatch,
      ),
    LaunchpadMenuAction(
      label: hidden
          ? (zh ? '取消隐藏' : 'Unhide App')
          : (zh ? '隐藏应用' : 'Hide App'),
      icon: hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
      dividerBefore: insideFolderId == null && showInLayoutOption,
      onSelected: () => hidden
          ? shellLaunchpadLayout.unhideApp(appId)
          : shellLaunchpadLayout.hideApp(appId),
    ),
    LaunchpadMenuAction(
      label: zh ? 'Launchpad 设置...' : 'Launchpad Settings...',
      icon: Icons.tune_rounded,
      dividerBefore: true,
      onSelected: onOpenSettings,
    ),
  ];
}

/// Builds right-click menu actions for a Launchpad folder tile, including
/// optional one-click quick-launch entries for apps inside the folder.
List<LaunchpadMenuAction> buildLaunchpadFolderMenuActions({
  required String folderId,
  required bool zh,
  required VoidCallback onOpen,
  required VoidCallback onRename,
  VoidCallback? onDissolve,
  List<({String label, bool pinned, VoidCallback onLaunch})> quickLaunchApps =
      const <({String label, bool pinned, VoidCallback onLaunch})>[],
}) => <LaunchpadMenuAction>[
  if (quickLaunchApps.isNotEmpty) ...<LaunchpadMenuAction>[
    for (final app in quickLaunchApps.take(8))
      LaunchpadMenuAction(
        label: app.label,
        icon: app.pinned ? Icons.star_rounded : Icons.play_arrow_rounded,
        onSelected: app.onLaunch,
      ),
  ],
  LaunchpadMenuAction(
    label: zh ? '打开文件夹' : 'Open Folder',
    icon: Icons.folder_open_rounded,
    dividerBefore: quickLaunchApps.isNotEmpty,
    onSelected: onOpen,
  ),
  LaunchpadMenuAction(
    label: zh ? '重命名文件夹' : 'Rename Folder',
    icon: Icons.edit_rounded,
    onSelected: onRename,
  ),
  LaunchpadMenuAction(
    label: zh ? '解散文件夹' : 'Dissolve Folder',
    icon: Icons.unarchive_rounded,
    destructive: true,
    dividerBefore: true,
    onSelected:
        onDissolve ??
        () => shellLaunchpadLayout.dissolveFolder(
          folderId,
          perPage: shellLaunchpadPrefs.perPage,
        ),
  ),
];

/// Builds right-click menu actions for blank Launchpad wallpaper area.
List<LaunchpadMenuAction> buildLaunchpadBlankMenuActions({
  required bool zh,
  required bool jiggleMode,
  required VoidCallback onToggleEdit,
  required VoidCallback onSortAZ,
  required VoidCallback onOpenSettings,
}) {
  final locked = shellLaunchpadPrefs.lockLayout;
  final windowed = shellLaunchpadPrefs.isWindowed;
  return <LaunchpadMenuAction>[
    LaunchpadMenuAction(
      label: jiggleMode
          ? (zh ? '退出编辑模式' : 'Done Editing')
          : (zh ? '整理与批量选择' : 'Edit & Batch Select'),
      icon: Icons.apps_rounded,
      onSelected: onToggleEdit,
    ),
    LaunchpadMenuAction(
      label: windowed
          ? (zh ? '切换全屏启动台' : 'Switch to Full-Screen')
          : (zh ? '切换窗口启动台' : 'Switch to Windowed Card'),
      icon: windowed
          ? Icons.fullscreen_rounded
          : Icons.picture_in_picture_alt_rounded,
      onSelected: () => shellLaunchpadPrefs.displayMode = windowed
          ? LaunchpadDisplayMode.fullscreen
          : LaunchpadDisplayMode.windowed,
    ),
    LaunchpadMenuAction(
      label: zh ? '按默认文件夹重排' : 'Reset to Default Folders',
      icon: Icons.folder_copy_rounded,
      dividerBefore: true,
      onSelected: () => shellLaunchpadLayout.resetLayout(),
    ),
    LaunchpadMenuAction(
      label: zh ? '按名称 A-Z 排序' : 'Sort A-Z',
      icon: Icons.sort_by_alpha_rounded,
      onSelected: onSortAZ,
    ),
    LaunchpadMenuAction(
      label: locked
          ? (zh ? '解锁布局' : 'Unlock Layout')
          : (zh ? '锁定布局' : 'Lock Layout'),
      icon: locked ? Icons.lock_open_rounded : Icons.lock_rounded,
      onSelected: () => shellLaunchpadPrefs.lockLayout = !locked,
    ),
    LaunchpadMenuAction(
      label: zh ? 'Launchpad 设置...' : 'Launchpad Settings...',
      icon: Icons.tune_rounded,
      dividerBefore: true,
      onSelected: onOpenSettings,
    ),
  ];
}

/// A single actionable item in a Launchpad right-click context menu.
class LaunchpadMenuAction {
  const LaunchpadMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.destructive = false,
    this.dividerBefore = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool destructive;
  final bool dividerBefore;
}

/// Classic macOS matte-frosted floating context menu overlay for Launchpad
/// items, folders, and empty canvas right-clicks.
class LaunchpadContextMenuOverlay extends StatelessWidget {
  const LaunchpadContextMenuOverlay({
    required this.anchor,
    required this.actions,
    required this.onDismiss,
    super.key,
  });

  final Offset anchor;
  final List<LaunchpadMenuAction> actions;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    const menuWidth = 212.0;
    final estimatedHeight = actions.length * 34.0 + 20.0;
    final left = anchor.dx.clamp(12.0, (screen.width - menuWidth - 12.0).clamp(12.0, screen.width));
    final top = anchor.dy.clamp(12.0, (screen.height - estimatedHeight - 12.0).clamp(12.0, screen.height));

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onDismiss,
          onSecondaryTap: onDismiss,
          child: const SizedBox.expand(),
        ),
        Positioned(
          left: left,
          top: top,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.94, end: 1.0),
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            builder: (context, scale, child) => Transform.scale(
              scale: scale,
              alignment: Alignment.topLeft,
              child: child,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: 28,
                  sigmaY: 28,
                  tileMode: ui.TileMode.clamp,
                ),
                child: Container(
                  width: menuWidth,
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xD91E2028),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFFFFFF).withValues(alpha: 0.20),
                      width: 0.75,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x70000000),
                        blurRadius: 26,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final action in actions) ...<Widget>[
                        if (action.dividerBefore)
                          Container(
                            height: 0.75,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            color: const Color(0xFFFFFFFF).withValues(alpha: 0.14),
                          ),
                        _MenuRow(
                          action: action,
                          onTap: () {
                            KitHaptics.tick();
                            onDismiss();
                            action.onSelected();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.action, required this.onTap});

  final LaunchpadMenuAction action;
  final VoidCallback onTap;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final fg = widget.action.destructive
        ? (_hovered ? const Color(0xFFFFFFFF) : const Color(0xFFFF6961))
        : const Color(0xFFFFFFFF);
    final hoverBg = widget.action.destructive
        ? const Color(0xFFD93B32)
        : const Color(0xFF0A84FF);

    return Semantics(
      button: true,
      label: widget.action.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : const Color(0x00000000),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  widget.action.icon,
                  size: 15,
                  color: fg.withValues(alpha: _hovered ? 1.0 : 0.86),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: style.fontFamily,
                      package: style.fontFamily == null
                          ? null
                          : style.fontPackage,
                      fontFamilyFallback: const <String>[
                        'Source Han Sans CN',
                        'Noto Sans CJK SC',
                      ],
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
