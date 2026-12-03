@Plugin()
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/actions.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_sdk/composition.dart';
import 'package:denial_shell_kit/kit_requests.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/widgets.dart';

import 'src/bar_reserve.dart';
import 'src/bar_settings.dart' show BarRequests;
import 'src/bar_surface.dart';
import 'src/island/island.dart' show islandReach;
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';

/// A macOS 27 menu bar with an optional Dynamic Island.
///
/// The bar is the sole work-area provider, so the built-in `denial_top_bar`
/// must be disabled before this plugin is activated.
///
/// The surface stays placed while the bar draws only its island or nothing
/// at all: it is what offers the bar's parts to other hosts and keeps the
/// shell's reservation in step.
@Provides(ShellSurface)
final class TopBarPlugin implements ShellSurface {
  const TopBarPlugin();

  @override
  String get id => 'denial_topbar.panel';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    final layout = environment.settings.layout;
    final side = effectiveTopBarSide(layout);
    if (side == PanelEdge.hidden ||
        !environment.outputSelected(layout.systemBarOutputNames)) {
      return null;
    }
    final rel =
        resolveKitScale(environment.shellScale, kitShellScale.value) /
        (environment.shellScale > 0 ? environment.shellScale : 1.0);
    final scalePad = rel > 1.0 ? rel : 1.0;
    return ShellSurfacePlacement(
      bounds: ShellSurfacePlacement.edgeBounds(
        environment.output.logicalRect,
        side,
        (math.max(layout.systemBarThickness, 48.0) +
                barShadowExtent +
                (side == PanelEdge.top ? islandReach : 0)) *
            scalePad,
      ),
      visible:
          !environment.locked &&
          !environment.wallpaperSelectorVisible &&
          (!environment.fullscreen ||
              environment.overview ||
              environment.desktopVisible),
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    return KitThemed(
      key: ValueKey(surface.environment.output.monitorId),
      child: TopBarSurface(
        monitorId: surface.environment.output.monitorId,
        environment: surface.environment,
        services: surface.services,
      ),
    );
  }
}

@Provides(ShellWorkArea)
final class TopBarWorkArea implements ShellWorkArea {
  const TopBarWorkArea();

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) =>
      barReservation(settings);
}

/// What a shortcut can ask of the bar. A bar hidden or reduced to its
/// island has nothing to click, so its panels and actions stay within reach
/// this way.
abstract base class _BarAction implements ShellAction {
  const _BarAction(
    this.request,
    this._en,
    this._zh,
    this._enNote,
    this._zhNote, {
    this.actionId,
  });

  final String request;
  final String? actionId;
  final String _en;
  final String _zh;
  final String _enNote;
  final String _zhNote;

  @override
  String get id => 'denial_topbar.${actionId ?? request}';

  @override
  String get provider => 'Top bar';

  bool _chinese(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';

  @override
  String label(BuildContext context) => _chinese(context) ? _zh : _en;

  @override
  String description(BuildContext context) =>
      _chinese(context) ? _zhNote : _enNote;

  @override
  FutureOr<void> invoke(ShellActionContext context) {
    KitRequests.send(request, monitorId: context.monitorId);
  }
}

@Provides(ShellAction)
final class ToggleControlCentre extends _BarAction {
  const ToggleControlCentre()
    : super(
        KitRequests.controlCentre,
        'Control Centre',
        '控制中心',
        'Opens or closes Control Centre',
        '打开或关闭控制中心',
      );
}

@Provides(ShellAction)
final class ToggleNotificationCentre extends _BarAction {
  const ToggleNotificationCentre()
    : super(
        KitRequests.notificationCentre,
        'Notification Centre',
        '通知中心',
        'Opens or closes Notification Centre',
        '打开或关闭通知中心',
      );
}

@Provides(ShellAction)
final class OpenShellSettings extends _BarAction {
  const OpenShellSettings()
    : super(
        KitRequests.settings,
        'Shell Settings',
        '外壳设置',
        'Opens the settings of the bar and the Dock',
        '打开顶栏与 Dock 的设置',
      );
}

@Provides(ShellAction)
final class ToggleWorkspaceOverview extends _BarAction {
  const ToggleWorkspaceOverview()
    : super(
        BarRequests.workspaceOverview,
        'Toggle Workspace Overview',
        '切换工作区总览',
        'Opens or closes the workspace overview',
        '打开或关闭工作区总览',
        actionId: 'toggleWorkspaceOverview',
      );
}

@Provides(ShellAction)
final class NextWorkspace extends _BarAction {
  const NextWorkspace()
    : super(
        BarRequests.nextWorkspace,
        'Next Workspace',
        '下一个工作区',
        'Switches to the next workspace on the active display',
        '切换到当前屏幕的下一个工作区',
      );
}

@Provides(ShellAction)
final class PrevWorkspace extends _BarAction {
  const PrevWorkspace()
    : super(
        BarRequests.prevWorkspace,
        'Previous Workspace',
        '上一个工作区',
        'Switches to the previous workspace on the active display',
        '切换到当前屏幕的上一个工作区',
      );
}

abstract base class _SwitchWorkspaceAction implements ShellAction {
  const _SwitchWorkspaceAction(this.slot);

  final int slot;

  @override
  String get id => 'denial_topbar.workspace$slot';

  @override
  String get provider => 'Top bar';

  bool _chinese(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';

  @override
  String label(BuildContext context) =>
      _chinese(context) ? '切换到工作区 $slot' : 'Switch to Workspace $slot';

  @override
  String description(BuildContext context) => _chinese(context)
      ? '直接切换到当前屏幕的第 $slot 个工作区'
      : 'Switches directly to workspace $slot on the active display';

  @override
  void invoke(ShellActionContext context) {
    final monitorId = context.monitorId;
    if (monitorId != null) {
      context.services.switchWorkspace(monitorId: monitorId, workspaceId: slot);
    } else {
      KitRequests.send('${BarRequests.workspacePrefix}$slot');
    }
  }
}

@Provides(ShellAction)
final class SwitchWorkspaceOne extends _SwitchWorkspaceAction {
  const SwitchWorkspaceOne() : super(1);
}

@Provides(ShellAction)
final class SwitchWorkspaceTwo extends _SwitchWorkspaceAction {
  const SwitchWorkspaceTwo() : super(2);
}

@Provides(ShellAction)
final class SwitchWorkspaceThree extends _SwitchWorkspaceAction {
  const SwitchWorkspaceThree() : super(3);
}

@Provides(ShellAction)
final class SwitchWorkspaceFour extends _SwitchWorkspaceAction {
  const SwitchWorkspaceFour() : super(4);
}

@Provides(ShellAction)
final class SwitchWorkspaceFive extends _SwitchWorkspaceAction {
  const SwitchWorkspaceFive() : super(5);
}

@Provides(ShellAction)
final class SwitchWorkspaceSix extends _SwitchWorkspaceAction {
  const SwitchWorkspaceSix() : super(6);
}

@Provides(ShellAction)
final class SwitchWorkspaceSeven extends _SwitchWorkspaceAction {
  const SwitchWorkspaceSeven() : super(7);
}

@Provides(ShellAction)
final class SwitchWorkspaceEight extends _SwitchWorkspaceAction {
  const SwitchWorkspaceEight() : super(8);
}

@Provides(ShellAction)
final class SwitchWorkspaceNine extends _SwitchWorkspaceAction {
  const SwitchWorkspaceNine() : super(9);
}

@Provides(ShellAction)
final class ToggleIsland extends _BarAction {
  const ToggleIsland()
    : super(
        BarRequests.toggleIsland,
        'Toggle Dynamic Island',
        '展开/收起灵动岛',
        'Expands or collapses the Dynamic Island',
        '展开或收起灵动岛面板',
      );
}

@Provides(ShellAction)
final class ToggleClipboard extends _BarAction {
  const ToggleClipboard()
    : super(
        BarRequests.clipboard,
        'Toggle Clipboard History',
        '打开/关闭剪贴板历史',
        'Opens or closes the clipboard history popover',
        '打开或关闭剪贴板历史弹层',
        actionId: 'toggleClipboard',
      );
}

@Provides(ShellAction)
final class ToggleCaffeine extends _BarAction {
  const ToggleCaffeine()
    : super(
        BarRequests.caffeine,
        'Toggle Caffeine',
        '切换防休眠 (Caffeine)',
        'Toggles Caffeine idle and sleep inhibition',
        '开启或关闭防休眠抑制',
        actionId: 'toggleCaffeine',
      );
}

@Provides(ShellAction)
final class ToggleDnd extends _BarAction {
  const ToggleDnd()
    : super(
        BarRequests.dnd,
        'Toggle Do Not Disturb',
        '切换勿扰模式',
        'Toggles Focus / Do Not Disturb mode',
        '开启或关闭专注/勿扰模式',
        actionId: 'toggleDnd',
      );
}

@Provides(ShellAction)
final class ToggleBarAutoHide extends _BarAction {
  const ToggleBarAutoHide()
    : super(
        BarRequests.toggleBarAutoHide,
        'Toggle Menu Bar Auto-Hide',
        '切换顶栏自动隐藏',
        'Switches the menu bar between always shown and auto-hiding',
        '在始终显示与自动隐藏之间切换顶栏',
      );
}

@Provides(ShellAction)
final class ToggleNightLight extends _BarAction {
  const ToggleNightLight()
    : super(
        BarRequests.toggleNightLight,
        'Toggle Night Light',
        '切换夜览护眼',
        'Toggles the Night Light display colour tint',
        '开启或关闭夜览护眼色温',
      );

  @override
  Future<void> invoke(ShellActionContext context) async {
    try {
      await NightLight.toggle();
    } on Object {
      // Safe fallback when denialctl or cache directory is unavailable.
    }
  }
}

@Provides(ShellAction)
final class OpenWidgetGallery extends _BarAction {
  const OpenWidgetGallery()
    : super(
        BarRequests.widgetGallery,
        'Open Widget Gallery',
        '打开小组件画廊',
        'Opens the Notification Centre widget gallery',
        '打开通知中心小组件画廊',
        actionId: 'openWidgetGallery',
      );
}

@Provides(ShellAction)
final class PickColor extends _BarAction {
  const PickColor()
    : super(
        BarRequests.pickColor,
        'Pick Screen Colour',
        '屏幕取色器',
        'Picks a pixel colour from the screen and copies its hex code',
        '从屏幕选取像素颜色并复制十六进制色值',
      );

  @override
  Future<void> invoke(ShellActionContext context) async {
    try {
      await ScreenTools.pickColor();
    } on Object {
      // Safe fallback when slurp/grim/wl-copy are unavailable.
    }
  }
}

@Provides(ShellAction)
final class TakeScreenshot extends _BarAction {
  const TakeScreenshot()
    : super(
        BarRequests.takeScreenshot,
        'Take Screenshot',
        '屏幕截图',
        'Starts the compositor screenshot capture flow',
        '启动合成器屏幕截图流程',
      );
}

@Provides(ShellAction)
final class ToggleTrayFold extends _BarAction {
  const ToggleTrayFold()
    : super(
        BarRequests.toggleTrayFold,
        'Toggle Overflow Tray',
        '展开/收起隐藏托盘',
        'Expands or collapses hidden menu bar and tray icons',
        '展开或收起菜单栏与系统托盘隐藏图标',
      );
}

@Provides(ShellAction)
final class ToggleTrayAlwaysHidden extends _BarAction {
  const ToggleTrayAlwaysHidden()
    : super(
        BarRequests.toggleTrayAlwaysHidden,
        'Reveal Always-Hidden Tray Icons',
        '显示始终隐藏图标',
        'Temporarily reveals always-hidden menu bar and tray icons',
        '临时显示设为“始终隐藏”的菜单栏与托盘图标',
      );
}

@Provides(ShellAction)
final class SearchTrayItems extends _BarAction {
  const SearchTrayItems()
    : super(
        BarRequests.searchTrayItems,
        'Search Menu Bar Icons',
        '搜索菜单栏图标',
        'Opens quick search across visible and collapsed tray/status icons',
        '打开快捷搜索框以检索并激活常驻或已收纳的托盘图标',
      );
}

@Provides(ShellAction)
final class ToggleTrayAutoRehide extends _BarAction {
  const ToggleTrayAutoRehide()
    : super(
        BarRequests.toggleTrayAutoRehide,
        'Toggle Tray Auto-Rehide',
        '切换托盘自动收起',
        'Toggles automatic re-hiding after revealing hidden menu bar items',
        '切换展开隐藏菜单栏图标后的自动收起开关',
      );
}
