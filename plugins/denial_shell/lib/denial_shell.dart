@Plugin()
library;

import 'dart:async';

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_dock_ui/denial_dock_ui.dart';
import 'package:denial_flutter_sdk/actions.dart';
import 'package:denial_flutter_sdk/launcher.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        ShellNativeExtension,
        ShellSurfaceLayerSpec,
        registerCoreShellManifests,
        shellActions;
import 'package:denial_module_engine/shell_native_ui_extensions.dart'
    show applyCompiledNativeUiExtensions;
import 'src/native_extension_bootstrap.dart' show bootstrapNativeExtensionsData;
import 'package:denial_module_engine/manifest_settings_form.dart'
    show bindShellSettingsBlueprintSync;
import 'package:denial_module_engine/shell_script_runtime.dart'
    show shellScriptManager;
import 'package:denial_sdk/composition.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:denial_topbar_ui/denial_topbar_ui.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

bool _studioBootstrapped = false;

void _configureImageCacheBudget() {
  final cache = PaintingBinding.instance.imageCache;
  // Cap decoded image retention (icons, media art, thumbnails) to avoid
  // unbounded 100 MiB default heap growth on long-lived desktop sessions.
  const maxEntries = 250;
  const maxBytes = 32 * 1024 * 1024;
  if (cache.maximumSize > maxEntries) cache.maximumSize = maxEntries;
  if (cache.maximumSizeBytes > maxBytes) cache.maximumSizeBytes = maxBytes;
}

void _ensureShellStudioReady(
  ShellServices services, [
  List<ShellNativeExtension> injectedExtensions = const <ShellNativeExtension>[],
]) {
  if (!_studioBootstrapped) {
    _studioBootstrapped = true;
    _configureImageCacheBudget();
    registerCoreShellManifests();
    bindShellSettingsBlueprintSync();
    registerDockAppMenuAtoms();
    registerDockMenuAtoms();
    registerDockSurfaceAtom();
    registerShellAtoms(services);
    registerDockSettingsPages();
  }
  bootstrapNativeExtensionsData(injectedExtensions);
  applyCompiledNativeUiExtensions(services);
  syncKitDeclarativeModules();
}

abstract base class _DeclarativeLayerSurface implements ShellSurface {
  const _DeclarativeLayerSurface(
    this.manifestLayer, {
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final ShellSurfaceLayerSpec manifestLayer;
  final List<ShellNativeExtension> nativeExtensions;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    if (environment.output.inputOnly) return null;
    return ShellSurfacePlacement(
      bounds: environment.output.logicalRect,
      fade: ShellSurfaceFade.custom,
      occupiesDesktop: false,
      visible:
          !environment.locked && !environment.wallpaperSelectorVisible,
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    _ensureShellStudioReady(surface.services, nativeExtensions);
    return ShellLayerHost(
      layer: manifestLayer,
      environment: surface.environment,
      services: surface.services,
    );
  }
}

/// Unified desktop-layer canvas beneath all windows (`desktop` layer).
@Provides(ShellSurface)
final class DenialDesktopLayerSurface extends _DeclarativeLayerSurface {
  const DenialDesktopLayerSurface({
    super.nativeExtensions = const <ShellNativeExtension>[],
  }) : super(ShellSurfaceLayerSpec.desktop);

  @override
  String get id => 'denial_shell.desktop_layer';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.desktop;
}

/// Interactive desktop-layer widgets above wallpaper overview barrier and below
/// application windows (`desktopControls` layer).
@Provides(ShellSurface)
final class DenialDesktopControlsLayerSurface extends _DeclarativeLayerSurface {
  const DenialDesktopControlsLayerSurface({
    super.nativeExtensions = const <ShellNativeExtension>[],
  }) : super(ShellSurfaceLayerSpec.desktopControls);

  @override
  String get id => 'denial_shell.desktop_controls_layer';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.desktopControls;
}

/// Unified above-windows surface host rendering multi-instance Bars, Docks,
/// free/notch Dynamic Islands, and click-through ScreenCorners.
@Provides(ShellSurface)
final class DenialAboveWindowsLayerSurface extends _DeclarativeLayerSurface {
  const DenialAboveWindowsLayerSurface({
    super.nativeExtensions = const <ShellNativeExtension>[],
  }) : super(ShellSurfaceLayerSpec.aboveWindows);

  @override
  String get id => 'denial_shell.above_windows_layer';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;
}

/// Top edge work-area delegate reading unified `resolveManifestReservations`.
@Provides(ShellWorkArea)
final class DenialWorkAreaTop implements ShellWorkArea {
  const DenialWorkAreaTop({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) {
    bootstrapNativeExtensionsData(nativeExtensions);
    return shellManifestWorkArea.reserveEdge(PanelEdge.top, settings);
  }
}

/// Bottom edge work-area delegate reading unified `resolveManifestReservations`.
@Provides(ShellWorkArea)
final class DenialWorkAreaBottom implements ShellWorkArea {
  const DenialWorkAreaBottom({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) {
    bootstrapNativeExtensionsData(nativeExtensions);
    return shellManifestWorkArea.reserveEdge(PanelEdge.bottom, settings);
  }
}

/// Left edge work-area delegate reading unified `resolveManifestReservations`.
@Provides(ShellWorkArea)
final class DenialWorkAreaLeft implements ShellWorkArea {
  const DenialWorkAreaLeft({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) {
    bootstrapNativeExtensionsData(nativeExtensions);
    return shellManifestWorkArea.reserveEdge(PanelEdge.left, settings);
  }
}

/// Right edge work-area delegate reading unified `resolveManifestReservations`.
@Provides(ShellWorkArea)
final class DenialWorkAreaRight implements ShellWorkArea {
  const DenialWorkAreaRight({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  @override
  ShellWorkAreaReservation? reserve(ShellLayoutSettings settings) {
    bootstrapNativeExtensionsData(nativeExtensions);
    return shellManifestWorkArea.reserveEdge(PanelEdge.right, settings);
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

  bool _chinese(BuildContext context) => kitIsChinese(context);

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

  bool _chinese(BuildContext context) => kitIsChinese(context);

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
final class ToggleOmniLauncherAction extends _ShellBarAction {
  const ToggleOmniLauncherAction()
    : super(
        KitRequests.search,
        'Toggle Omni Launcher',
        '打开/关闭全域启动器',
        'Toggles the built-in Omni Launcher / Spotlight overlay (or host launcher when disabled)',
        '打开或关闭内置全域启动器 / Spotlight 搜索面板',
        actionId: 'omni_launcher.toggle',
      );

  @override
  FutureOr<void> invoke(ShellActionContext context) {
    KitRequests.triggerSearch(
      fallback: context.services.toggleLauncher,
      monitorId: context.monitorId,
    );
  }
}

@Provides(ShellAction)
final class ToggleLaunchpadAction extends _ShellBarAction {
  const ToggleLaunchpadAction()
    : super(
        'launchpad.toggle',
        'Toggle Classic Launchpad',
        '打开/关闭经典全屏启动台',
        'Toggles the classic full-screen Launchpad grid overlay',
        '打开或关闭经典 macOS 风格全屏启动台',
        actionId: 'launchpad.toggle',
      );

  @override
  FutureOr<void> invoke(ShellActionContext context) {
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'launchpad.toggle',
          target: context.monitorId == null
              ? null
              : ShellActionTarget(monitorId: context.monitorId),
        ),
      ),
    );
  }
}

@Provides(ShellAction)
final class ForceQuitAction extends _ShellBarAction {
  const ForceQuitAction()
    : super(
        BarRequests.forceQuit,
        'Force Quit Applications',
        '强制退出应用程序',
        'Opens the macOS-style Force Quit Applications dialog',
        '打开 macOS 风格强制退出应用程序对话框',
        actionId: 'force_quit',
      );
}

@Provides(ShellAction)
final class ToggleStageManagerAction extends _ShellBarAction {
  const ToggleStageManagerAction()
    : super(
        BarRequests.stageManagerToggle,
        'Toggle Stage Manager',
        '开启/关闭台前调度',
        'Toggles built-in macOS Stage Manager (or external denial_stage)',
        '开启或关闭内置 macOS 台前调度（默认关闭）',
        actionId: 'stage_manager.toggle',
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

  bool _chinese(BuildContext context) => kitIsChinese(context);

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

  bool _chinese(BuildContext context) => kitIsChinese(context);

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

  bool _chinese(BuildContext context) => kitIsChinese(context);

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

@Provides(ShellLauncherSource)
final class DenialScriptLauncherSource implements ShellLauncherSource {
  const DenialScriptLauncherSource();

  @override
  String get id => 'denial_shell.scripts';

  @override
  FutureOr<List<LauncherResult>> search(String query) async {
    if (!shellScriptManager.hasLauncherSources) {
      return const <LauncherResult>[];
    }
    final items = await shellScriptManager.searchLauncher(query);
    if (items.isEmpty) return const <LauncherResult>[];
    return <LauncherResult>[
      for (final item in items)
        LauncherResult(
          id: 'script:${item.packId}:${item.id}',
          name: item.subtitle.isEmpty
              ? item.name
              : '${item.name} - ${item.subtitle}',
          buildIcon: (context) => Icon(
            _launcherIconFor(item.iconName),
            size: 22,
          ),
          onActivate: () {
            unawaited(shellScriptManager.activateLauncherItem(item));
          },
        ),
    ];
  }

  static IconData _launcherIconFor(String name) {
    switch (name.trim().toLowerCase()) {
      case 'terminal':
        return Icons.terminal;
      case 'bolt':
        return Icons.bolt;
      case 'cloud':
        return Icons.cloud;
      case 'code':
        return Icons.code;
      case 'music':
      case 'music_note':
        return Icons.music_note;
      default:
        return Icons.extension;
    }
  }
}
