@Plugin()
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_style.dart';
import 'package:denial_dock_ui/denial_dock_ui.dart';
import 'package:denial_flutter_sdk/actions.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_module_engine/kit_host.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart'
    show registerCoreShellManifests;
import 'package:denial_sdk/composition.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:denial_studio_ui/denial_studio_ui.dart';
import 'package:denial_topbar_ui/denial_topbar_ui.dart';
import 'package:flutter/widgets.dart';

bool _studioBootstrapped = false;

void _ensureShellStudioReady() {
  if (!_studioBootstrapped) {
    _studioBootstrapped = true;
    registerCoreShellManifests();
    registerDockAppMenuAtoms();
    registerDockMenuAtoms();
    registerShellStudioPages();
    registerDockSettingsPages();
  }
  syncKitDeclarativeModules();
}

/// Top menu bar, Dynamic Island, Control Centre, Notification Centre, Widgets,
/// and Workspace Overview surface.
@Provides(ShellSurface)
final class DenialTopBarSurface implements ShellSurface {
  const DenialTopBarSurface();

  @override
  String get id => 'denial_shell.topbar';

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
    _ensureShellStudioReady();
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

/// Floating wave Dock / taskbar surface.
@Provides(ShellSurface)
final class DenialDockSurface implements ShellSurface {
  const DenialDockSurface();

  @override
  String get id => 'denial_shell.dock';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    if (environment.output.inputOnly) return null;
    return ShellSurfacePlacement(
      bounds: environment.output.logicalRect,
      fade: ShellSurfaceFade.custom,
      occupiesDesktop: false,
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
    _ensureShellStudioReady();
    return ValueListenableBuilder<bool>(
      key: ValueKey(surface.environment.output.monitorId),
      valueListenable: kitDockEnabled,
      builder: (context, shown, _) => shown
          ? KitThemed(
              child: DockContainer(
                monitorId: surface.environment.output.monitorId,
                services: surface.services,
                environment: surface.environment,
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Passive ScreenCorners inner-rounded bezel overlay driven generically by the
/// active [ShellManifest.screenCorners]. Strictly click-through (zero
/// `ShellInputRegion`) so windows and bars remain unobstructed.
@Provides(ShellSurface)
final class DenialScreenCornersSurface implements ShellSurface {
  const DenialScreenCornersSurface();

  @override
  String get id => 'denial_shell.screen_corners';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    if (environment.output.inputOnly) return null;
    return ShellSurfacePlacement(
      bounds: environment.output.logicalRect,
      occupiesDesktop: false,
      visible: !environment.locked && !environment.fullscreen,
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    _ensureShellStudioReady();
    final env = surface.environment;
    return ScreenCornersOverlay(
      outputName: env.output.name,
      isPrimary: env.isMainOutput,
      isActive: env.isMainOutput,
    );
  }
}

/// Top Bar exclusive work-area reservation.
@Provides(ShellWorkArea)
final class DenialTopBarWorkArea implements ShellWorkArea {
  const DenialTopBarWorkArea();

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) =>
      barReservation(settings);
}

/// Dock independent work-area reservation for multi-edge Denial 0.6.11+ hosts.
@Provides(ShellWorkArea)
final class DenialDockWorkArea implements ShellWorkArea {
  const DenialDockWorkArea();

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) {
    final dock = kitDockReservation();
    if (dock == null) return null;
    return ShellWorkAreaReservation(
      edge: switch (dock.edge) {
        KitEdge.top => PanelEdge.top,
        KitEdge.bottom => PanelEdge.bottom,
        KitEdge.left => PanelEdge.left,
        KitEdge.right => PanelEdge.right,
      },
      thickness: dock.thickness,
      outputNames: settings.systemBarOutputNames,
    );
  }
}

// ── Top Bar & Shell Actions ─────────────────────────────────────────────────

abstract base class _ShellBarAction implements ShellAction {
  const _ShellBarAction(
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
  String get id => 'denial_shell.${actionId ?? request}';

  @override
  String get provider => 'Denial Shell';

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
final class ToggleControlCentre extends _ShellBarAction {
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
final class ToggleNotificationCentre extends _ShellBarAction {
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
final class OpenShellSettings extends _ShellBarAction {
  const OpenShellSettings()
    : super(
        KitRequests.settings,
        'Desktop Settings',
        '桌面设置',
        'Opens unified Desktop Settings for Top Bar, Dock, Presets, and Modules',
        '打开统一的桌面设置（顶栏、程序坞、预设与自定义模块）',
      );
}

@Provides(ShellAction)
final class ToggleWorkspaceOverview extends _ShellBarAction {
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
final class NextWorkspace extends _ShellBarAction {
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
final class PrevWorkspace extends _ShellBarAction {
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
  String get id => 'denial_shell.workspace$slot';

  @override
  String get provider => 'Denial Shell';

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
final class ToggleIsland extends _ShellBarAction {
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
final class ToggleClipboard extends _ShellBarAction {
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
final class ToggleCaffeine extends _ShellBarAction {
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
final class ToggleDnd extends _ShellBarAction {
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
final class ToggleBarAutoHide extends _ShellBarAction {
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
final class ToggleNightLight extends _ShellBarAction {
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
final class OpenWidgetGallery extends _ShellBarAction {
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
final class PickColor extends _ShellBarAction {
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
final class TakeScreenshot extends _ShellBarAction {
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
final class ToggleTrayFold extends _ShellBarAction {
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
final class ToggleTrayAlwaysHidden extends _ShellBarAction {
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
final class SearchTrayItems extends _ShellBarAction {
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
final class ToggleTrayAutoRehide extends _ShellBarAction {
  const ToggleTrayAutoRehide()
    : super(
        BarRequests.toggleTrayAutoRehide,
        'Toggle Tray Auto-Rehide',
        '切换托盘自动收起',
        'Toggles automatic re-hiding after revealing hidden menu bar items',
        '切换展开隐藏菜单栏图标后的自动收起开关',
      );
}

// ── Dock Actions ────────────────────────────────────────────────────────────

abstract base class _ActivateDockApp implements ShellAction {
  const _ActivateDockApp(this.slot);

  final int slot;

  @override
  String get id => 'denial_shell.dock_activate_$slot';

  @override
  String get provider => 'Denial Shell';

  bool _chinese(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';

  @override
  String label(BuildContext context) => _chinese(context)
      ? '激活 Dock 第 $slot 个应用'
      : 'Activate Dock application $slot';

  @override
  String description(BuildContext context) => _chinese(context)
      ? '相当于点击 Dock 上从头数第 $slot 个应用图标'
      : 'Acts as a click on application icon $slot of the Dock';

  @override
  void invoke(ShellActionContext context) =>
      DockHotkeys.activate(slot, monitorId: context.monitorId);
}

@Provides(ShellAction)
final class ActivateDockAppOne extends _ActivateDockApp {
  const ActivateDockAppOne() : super(1);
}

@Provides(ShellAction)
final class ActivateDockAppTwo extends _ActivateDockApp {
  const ActivateDockAppTwo() : super(2);
}

@Provides(ShellAction)
final class ActivateDockAppThree extends _ActivateDockApp {
  const ActivateDockAppThree() : super(3);
}

@Provides(ShellAction)
final class ActivateDockAppFour extends _ActivateDockApp {
  const ActivateDockAppFour() : super(4);
}

@Provides(ShellAction)
final class ActivateDockAppFive extends _ActivateDockApp {
  const ActivateDockAppFive() : super(5);
}

@Provides(ShellAction)
final class ActivateDockAppSix extends _ActivateDockApp {
  const ActivateDockAppSix() : super(6);
}

@Provides(ShellAction)
final class ActivateDockAppSeven extends _ActivateDockApp {
  const ActivateDockAppSeven() : super(7);
}

@Provides(ShellAction)
final class ActivateDockAppEight extends _ActivateDockApp {
  const ActivateDockAppEight() : super(8);
}

@Provides(ShellAction)
final class ActivateDockAppNine extends _ActivateDockApp {
  const ActivateDockAppNine() : super(9);
}

@Provides(ShellAction)
final class ToggleDockVisibility implements ShellAction {
  const ToggleDockVisibility();

  @override
  String get id => 'denial_shell.toggleDockVisibility';

  @override
  String get provider => 'Denial Shell';

  bool _chinese(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';

  @override
  String label(BuildContext context) =>
      _chinese(context) ? '显示或隐藏 Dock' : 'Toggle Dock Visibility';

  @override
  String description(BuildContext context) => _chinese(context)
      ? '开启或关闭屏幕上的程序坞显示'
      : 'Show or hide the Dock on screen';

  @override
  void invoke(ShellActionContext context) {
    kitDockEnabled.value = !kitDockEnabled.value;
    DockHotkeys.toggleVisibility(monitorId: context.monitorId);
  }
}

@Provides(ShellAction)
final class ToggleDockAutoHide implements ShellAction {
  const ToggleDockAutoHide();

  @override
  String get id => 'denial_shell.toggleDockAutoHide';

  @override
  String get provider => 'Denial Shell';

  bool _chinese(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';

  @override
  String label(BuildContext context) =>
      _chinese(context) ? '切换 Dock 自动隐藏' : 'Toggle Dock Auto-Hide';

  @override
  String description(BuildContext context) => _chinese(context)
      ? '在始终显示与智能/自动隐藏之间切换程序坞'
      : 'Switch the Dock between always shown and hiding';

  @override
  void invoke(ShellActionContext context) =>
      DockHotkeys.toggleAutoHide(monitorId: context.monitorId);
}
