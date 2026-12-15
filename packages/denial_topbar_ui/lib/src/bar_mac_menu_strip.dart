import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart' show kitDockEnabled;
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialBridge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/detached_run.dart' show runDetached;
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_menu.dart';
import 'bar_settings.dart';
import 'surface/desktop_reveal_controller.dart' show toggleDesktopReveal;
import 'surface/shell_dialog_router.dart';

const String _macHorizontalMenuBarStoreKey = 'macHorizontalMenuBar';

/// Optional classic macOS horizontal menu bar strip (`文件 / 编辑 / 显示 / 前往 /
/// 窗口 / 帮助`) rendered beside the focused application name in the top bar.
///
/// Defaults to `false` to keep the compact Denial topbar clean unless opted in.
final ValueNotifier<bool> kitMacHorizontalMenuBar = ValueNotifier<bool>(
  kitStore.read()[_macHorizontalMenuBarStoreKey] == true,
);

void setKitMacHorizontalMenuBar(bool enabled) {
  if (kitMacHorizontalMenuBar.value == enabled) return;
  kitMacHorizontalMenuBar.value = enabled;
  kitStore.put(_macHorizontalMenuBarStoreKey, enabled);
}

enum _MacTopMenuKind { file, edit, view, go, window, help }

/// Classic macOS top-level menu items (`File / Edit / View / Go / Window / Help`)
/// with hover-scrub switching when any top-level menu dropdown is open.
class BarMacMenuStrip extends ConsumerStatefulWidget {
  const BarMacMenuStrip({
    required this.services,
    required this.monitorId,
    required this.side,
    required this.ink,
    required this.compact,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final PanelEdge side;
  final Color ink;
  final bool compact;

  @override
  ConsumerState<BarMacMenuStrip> createState() => _BarMacMenuStripState();
}

class _BarMacMenuStripState extends ConsumerState<BarMacMenuStrip> {
  final Map<_MacTopMenuKind, GlobalKey> _keys = <_MacTopMenuKind, GlobalKey>{
    for (final k in _MacTopMenuKind.values) k: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    kitOpenPanel.addListener(_onPanelChanged);
  }

  @override
  void dispose() {
    kitOpenPanel.removeListener(_onPanelChanged);
    super.dispose();
  }

  void _onPanelChanged() {
    if (mounted) setState(() {});
  }

  String _panelIdFor(_MacTopMenuKind kind) => 'macmenu.${kind.name}';

  bool _isTopBarMenuOpen() {
    final open = kitOpenPanel.value;
    if (open == null) return false;
    return open == 'app' || open == 'system' || open.startsWith('macmenu.');
  }

  String _labelFor(BuildContext context, _MacTopMenuKind kind) {
    final zh = kitIsChinese(context);
    return switch (kind) {
      _MacTopMenuKind.file => zh ? '文件' : 'File',
      _MacTopMenuKind.edit => zh ? '编辑' : 'Edit',
      _MacTopMenuKind.view => zh ? '显示' : 'View',
      _MacTopMenuKind.go => zh ? '前往' : 'Go',
      _MacTopMenuKind.window => zh ? '窗口' : 'Window',
      _MacTopMenuKind.help => zh ? '帮助' : 'Help',
    };
  }

  void _openDirectory(String relativeOrHome) {
    final home = Platform.environment['HOME'] ?? '/';
    final target = relativeOrHome.isEmpty ? home : '$home/$relativeOrHome';
    unawaited(runDetached('xdg-open', <String>[target]));
  }

  DenialWindow? _activeWindow() {
    final state = ref.read(shellControllerProvider);
    final fg = state.foregroundWindow;
    if (fg != null && fg.isUserApp && !fg.minimized) return fg;
    for (final w in state.openAppWindows) {
      if (w.monitorId == widget.monitorId && w.isUserApp && !w.minimized) {
        return w;
      }
    }
    return null;
  }

  Rect _monitorWorkRect() {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null) {
      for (final out in layout.outputs) {
        if (out.monitorId == widget.monitorId) return out.logicalRect;
      }
      if (layout.mainOutput != null) return layout.mainOutput!.logicalRect;
    }
    return const Rect.fromLTWH(0, 0, 1920, 1080);
  }

  List<BarMenuEntry> _entriesFor(BuildContext context, _MacTopMenuKind kind) {
    final zh = kitIsChinese(context);
    final win = _activeWindow();
    final bridge = ref.read(denialBridgeProvider);
    final router = ShellDialogRouter(
      ref: ref,
      services: widget.services,
      monitorId: widget.monitorId,
    );

    return switch (kind) {
      _MacTopMenuKind.file => <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '新建访达窗口' : 'New Finder Window',
          icon: BarIcons.folder,
          shortcut: '⌘N',
          onSelected: () => _openDirectory(''),
        ),
        BarMenuItem(
          label: zh ? '快速搜索 (聚焦)' : 'Spotlight Search',
          icon: BarIcons.search,
          shortcut: '⌘Space',
          onSelected: () => KitRequests.triggerSearch(
            fallback: widget.services.toggleLauncher,
            monitorId: widget.monitorId,
          ),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '关闭当前窗口' : 'Close Window',
          icon: BarIcons.xmark,
          shortcut: '⌘W',
          enabled: win != null,
          onSelected: win == null
              ? null
              : () => ref.read(shellControllerProvider.notifier).closeWindow(win),
        ),
      ],
      _MacTopMenuKind.edit => <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '剪贴板历史' : 'Clipboard History',
          icon: BarIcons.clipboard,
          shortcut: '⌃4',
          onSelected: () => KitRequests.send(
            BarRequests.clipboard,
            monitorId: widget.monitorId,
          ),
        ),
        BarMenuItem(
          label: zh ? '复制当前窗口标题' : 'Copy Window Title',
          enabled: win != null && win.title.trim().isNotEmpty,
          onSelected: win == null
              ? null
              : () => unawaited(
                  Clipboard.setData(ClipboardData(text: win.title.trim())),
                ),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '区域截屏' : 'Capture Selection',
          icon: BarIcons.camera,
          shortcut: '⇧⌘4',
          onSelected: () => KitRequests.send(
            BarRequests.takeScreenshot,
            monitorId: widget.monitorId,
          ),
        ),
        BarMenuItem(
          label: zh ? '屏幕取色器' : 'Color Picker',
          icon: BarIcons.paintbrushFill,
          onSelected: () => KitRequests.send(
            BarRequests.pickColor,
            monitorId: widget.monitorId,
          ),
        ),
      ],
      _MacTopMenuKind.view => <BarMenuEntry>[
        BarMenuItem(
          label: win?.fullscreen == true
              ? (zh ? '退出全屏' : 'Exit Full Screen')
              : (zh ? '进入全屏' : 'Enter Full Screen'),
          shortcut: '⌃⌘F',
          enabled: win != null,
          onSelected: win == null
              ? null
              : () => unawaited(
                  bridge.placeWindow(
                    win,
                    win.fullscreen
                        ? const DenialWindowPlace.restore()
                        : const DenialWindowPlace.fullscreen(),
                  ),
                ),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '切换顶栏自动隐藏' : 'Toggle Menu Bar Auto-Hide',
          onSelected: () => KitRequests.send(
            BarRequests.toggleBarAutoHide,
            monitorId: widget.monitorId,
          ),
        ),
        BarMenuItem(
          label: kitDockEnabled.value
              ? (zh ? '隐藏程序坞' : 'Hide Dock')
              : (zh ? '显示程序坞' : 'Show Dock'),
          onSelected: () => kitDockEnabled.value = !kitDockEnabled.value,
        ),
        BarMenuItem(
          label: zh ? '显示桌面' : 'Reveal Desktop',
          onSelected: () => toggleDesktopReveal(
            ref: ref,
            services: widget.services,
            monitorId: widget.monitorId,
          ),
        ),
      ],
      _MacTopMenuKind.go => <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '个人文件夹' : 'Home',
          icon: BarIcons.house,
          shortcut: '⇧⌘H',
          onSelected: () => _openDirectory(''),
        ),
        BarMenuItem(
          label: zh ? '桌面' : 'Desktop',
          shortcut: '⇧⌘D',
          onSelected: () => _openDirectory('Desktop'),
        ),
        BarMenuItem(
          label: zh ? '文稿' : 'Documents',
          shortcut: '⇧⌘O',
          onSelected: () => _openDirectory('Documents'),
        ),
        BarMenuItem(
          label: zh ? '下载' : 'Downloads',
          shortcut: '⌥⌘L',
          onSelected: () => _openDirectory('Downloads'),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '应用程序 (启动台)' : 'Applications (Launchpad)',
          shortcut: '⇧⌘A',
          onSelected: () => unawaited(
            shellActions.dispatch(const ShellActionEnvelope(id: 'launchpad.toggle')),
          ),
        ),
      ],
      _MacTopMenuKind.window => _windowEntries(context, zh, win, bridge),
      _MacTopMenuKind.help => <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '搜索全部功能' : 'Search Everything',
          icon: BarIcons.search,
          shortcut: '⌘Space',
          onSelected: () => KitRequests.triggerSearch(
            fallback: widget.services.toggleLauncher,
            monitorId: widget.monitorId,
          ),
        ),
        BarMenuItem(
          label: zh ? '桌面设置…' : 'Desktop Settings…',
          icon: BarIcons.gear,
          onSelected: () => showKitSettings(ref: ref, page: 'desktop'),
        ),
        BarMenuItem(
          label: zh ? '菜单栏设置…' : 'Menu Bar Settings…',
          icon: BarIcons.sliderHorizontal3,
          onSelected: () => showKitSettings(ref: ref, page: 'bar'),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '关于本机' : 'About This System',
          onSelected: router.openAbout,
        ),
      ],
    };
  }

  List<BarMenuEntry> _windowEntries(
    BuildContext context,
    bool zh,
    DenialWindow? win,
    DenialBridge bridge,
  ) {
    final rect = _monitorWorkRect();
    final halfW = (rect.width / 2).roundToDouble();
    final usableH = (rect.height - 34).clamp(240.0, rect.height);
    final openWindows = ref.read(shellControllerProvider).openAppWindows;
    return <BarMenuEntry>[
      BarMenuItem(
        label: zh ? '最小化' : 'Minimize',
        shortcut: '⌘M',
        enabled: win != null,
        onSelected: win == null
            ? null
            : () => widget.services.minimizeWindow(win.windowId),
      ),
      BarMenuItem(
        label: win?.maximized == true
            ? (zh ? '还原窗口大小' : 'Restore')
            : (zh ? '缩放 (最大化)' : 'Zoom'),
        enabled: win != null,
        onSelected: win == null
            ? null
            : () => unawaited(
                bridge.placeWindow(
                  win,
                  win.maximized
                      ? const DenialWindowPlace.restore()
                      : const DenialWindowPlace.maximized(),
                ),
              ),
      ),
      BarMenuItem(
        label: zh ? '移动并调整大小' : 'Move & Resize',
        enabled: win != null,
        submenu: win == null
            ? null
            : <BarMenuEntry>[
                BarMenuItem(
                  label: zh ? '拼贴到屏幕左侧' : 'Tile Window to Left of Screen',
                  onSelected: () => unawaited(
                    bridge.placeWindow(
                      win,
                      DenialWindowPlace.free(
                        Rect.fromLTWH(rect.left, rect.top + 32, halfW, usableH),
                      ),
                    ),
                  ),
                ),
                BarMenuItem(
                  label: zh ? '拼贴到屏幕右侧' : 'Tile Window to Right of Screen',
                  onSelected: () => unawaited(
                    bridge.placeWindow(
                      win,
                      DenialWindowPlace.free(
                        Rect.fromLTWH(
                          rect.left + halfW,
                          rect.top + 32,
                          rect.width - halfW,
                          usableH,
                        ),
                      ),
                    ),
                  ),
                ),
                BarMenuItem(
                  label: zh ? '居中显示' : 'Center',
                  onSelected: () {
                    final w = (rect.width * 0.68).roundToDouble();
                    final h = (usableH * 0.74).roundToDouble();
                    unawaited(
                      bridge.placeWindow(
                        win,
                        DenialWindowPlace.free(
                          Rect.fromLTWH(
                            rect.left + (rect.width - w) / 2,
                            rect.top + 32 + (usableH - h) / 2,
                            w,
                            h,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: zh ? '全部窗口总览' : 'Mission Control',
        onSelected: () => KitRequests.send(
          BarRequests.workspaceOverview,
          monitorId: widget.monitorId,
        ),
      ),
      if (openWindows.isNotEmpty) const BarMenuSeparator(),
      for (final w in openWindows.take(8))
        BarMenuItem(
          label: w.title.trim().isNotEmpty ? w.title.trim() : w.appId,
          checked: win?.objectId == w.objectId,
          onSelected: () => widget.services.activateWindow(w.objectId),
        ),
    ];
  }

  void _openMenu(_MacTopMenuKind kind) {
    final panelId = _panelIdFor(kind);
    showBarMenu(
      ref: ref,
      panelId: panelId,
      anchor: _keys[kind],
      fromRight: widget.side == PanelEdge.right,
      entries: (context) => _entriesFor(context, kind),
    );
  }

  @override
  Widget build(BuildContext context) {
    final openId = kitOpenPanel.value;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final kind in _MacTopMenuKind.values)
          MouseRegion(
            onEnter: (_) {
              final targetId = _panelIdFor(kind);
              if (_isTopBarMenuOpen() && openId != targetId) {
                _openMenu(kind);
              }
            },
            child: KeyedSubtree(
              key: _keys[kind],
              child: BarButton(
                open: openId == _panelIdFor(kind),
                ink: widget.ink,
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 6 : 8,
                ),
                onTap: () => _openMenu(kind),
                child: Text(
                  _labelFor(context, kind),
                  maxLines: 1,
                  style: BarType.item.copyWith(color: widget.ink),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
