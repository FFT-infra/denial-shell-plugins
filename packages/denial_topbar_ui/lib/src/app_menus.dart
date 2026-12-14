import 'dart:async';

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_menu.dart';
import 'bar_settings.dart';
import 'l10n.dart';

void closeApplication(WidgetRef ref, String appId) {
  final controller = ref.read(shellControllerProvider.notifier);
  final windows = ref
      .read(shellControllerProvider)
      .openAppWindows
      .where((window) => window.appId == appId)
      .toList();
  for (final window in windows) {
    controller.closeWindow(window);
  }
}

Rect _monitorRectFor(WidgetRef ref, int monitorId) {
  final layout = ref.read(displayLayoutProvider);
  if (layout != null) {
    for (final out in layout.outputs) {
      if (out.monitorId == monitorId) return out.logicalRect;
    }
    if (layout.mainOutput != null) return layout.mainOutput!.logicalRect;
  }
  return const Rect.fromLTWH(0, 0, 1920, 1080);
}

/// Focused application menu entries in the top menu bar, enriched with macOS
/// window management controls (Hide / Hide Others / Show All, Minimize, Zoom,
/// Full Screen, Move & Resize, Move to Workspace, Close, Quit, Force Quit).
List<BarMenuEntry> appMenuEntries(
  BuildContext context,
  WidgetRef ref, {
  required DenialWindow window,
  required String appName,
  required ShellServices services,
}) {
  final zh = kitIsChinese(context);
  final bridge = ref.read(denialBridgeProvider);
  final state = ref.read(shellControllerProvider);
  final otherVisible = state.openAppWindows
      .where(
        (w) =>
            w.isUserApp &&
            !w.minimized &&
            w.monitorId == window.monitorId &&
            w.appId != window.appId,
      )
      .toList(growable: false);
  final minimizedOnMonitor = state.openAppWindows
      .where((w) => w.isUserApp && w.minimized && w.monitorId == window.monitorId)
      .toList(growable: false);
  final rect = _monitorRectFor(ref, window.monitorId);
  final halfW = (rect.width / 2).roundToDouble();
  final usableH = (rect.height - 34).clamp(240.0, rect.height);

  return <BarMenuEntry>[
    BarMenuItem(
      label: context.tr('Hide {}', appName),
      shortcut: '⌘H',
      onSelected: () => services.minimizeWindow(window.windowId),
    ),
    BarMenuItem(
      label: zh ? '隐藏其他应用' : 'Hide Others',
      shortcut: '⌥⌘H',
      enabled: otherVisible.isNotEmpty,
      onSelected: otherVisible.isEmpty
          ? null
          : () {
              for (final w in otherVisible) {
                services.minimizeWindow(w.windowId);
              }
            },
    ),
    BarMenuItem(
      label: zh ? '全部显示' : 'Show All',
      enabled: minimizedOnMonitor.isNotEmpty,
      onSelected: minimizedOnMonitor.isEmpty
          ? null
          : () {
              for (final w in minimizedOnMonitor) {
                services.activateWindow(w.objectId);
              }
            },
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: zh ? '最小化' : 'Minimize',
      shortcut: '⌘M',
      onSelected: () => services.minimizeWindow(window.windowId),
    ),
    BarMenuItem(
      label: window.maximized
          ? (zh ? '还原窗口大小' : 'Restore')
          : (zh ? '缩放 (最大化)' : 'Zoom'),
      onSelected: () => unawaited(
        bridge.placeWindow(
          window,
          window.maximized
              ? const DenialWindowPlace.restore()
              : const DenialWindowPlace.maximized(),
        ),
      ),
    ),
    BarMenuItem(
      label: window.fullscreen
          ? (zh ? '退出全屏' : 'Exit Full Screen')
          : (zh ? '进入全屏' : 'Enter Full Screen'),
      shortcut: '⌃⌘F',
      onSelected: () => unawaited(
        bridge.placeWindow(
          window,
          window.fullscreen
              ? const DenialWindowPlace.restore()
              : const DenialWindowPlace.fullscreen(),
        ),
      ),
    ),
    BarMenuItem(
      label: zh ? '移动并调整大小' : 'Move & Resize',
      submenu: <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '拼贴到左侧' : 'Tile Left',
          onSelected: () => unawaited(
            bridge.placeWindow(
              window,
              DenialWindowPlace.free(
                Rect.fromLTWH(rect.left, rect.top + 32, halfW, usableH),
              ),
            ),
          ),
        ),
        BarMenuItem(
          label: zh ? '拼贴到右侧' : 'Tile Right',
          onSelected: () => unawaited(
            bridge.placeWindow(
              window,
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
          label: zh ? '居中' : 'Center',
          onSelected: () {
            final w = (rect.width * 0.68).roundToDouble();
            final h = (usableH * 0.74).roundToDouble();
            unawaited(
              bridge.placeWindow(
                window,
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
    BarMenuItem(
      label: zh ? '移动到工作区' : 'Move to Workspace',
      submenu: <BarMenuEntry>[
        for (var slot = 1; slot <= 5; slot++)
          BarMenuItem(
            label: zh ? '工作区 $slot' : 'Workspace $slot',
            checked: window.workspaceId == slot,
            enabled: window.workspaceId != slot,
            onSelected: () => bridge.moveWindowToWorkspace(
              window,
              monitorId: window.monitorId,
              workspaceId: slot,
              follow: false,
            ),
          ),
      ],
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('Close Window'),
      shortcut: '⌘W',
      onSelected: () =>
          ref.read(shellControllerProvider.notifier).closeWindow(window),
    ),
    BarMenuItem(
      label: context.tr('Quit {}', appName),
      shortcut: '⌘Q',
      onSelected: () => closeApplication(ref, window.appId),
    ),
    BarMenuItem(
      label: zh ? '强制退出...' : 'Force Quit...',
      shortcut: '⌥⌘⎋',
      onSelected: () => KitRequests.send(
        BarRequests.forceQuit,
        monitorId: window.monitorId,
      ),
    ),
  ];
}
