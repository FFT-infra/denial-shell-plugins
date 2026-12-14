import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellScreenCornersSpec,
        ShellSurfaceRole,
        shellManifestRegistry,
        shellSurfaceInstances;
import 'package:denial_module_engine/kit_options_ui.dart'
    show KitMonitorOverridesEditor;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/manifest_settings_form.dart'
    show ShellBlueprintCustomSections;
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_mac_menu_strip.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../island/island.dart'
    show kitIslandHideWhenIdle, setKitIslandHideWhenIdle;
import '../l10n.dart';
import '../surface/shell_desktop_widgets_store.dart';
import '../surface/shell_toast_host.dart';
import 'bar_interactive_preview_editor.dart';
import 'bar_settings_panel.dart';
import 'desktop_edit_profile_bar.dart';
import 'settings_mini_desktop_canvas.dart';
import 'surface_instances_manager_card.dart';
import 'widgets.dart' show widgetIconFor;

/// Canonical Hub 3 (`shell.bar` — "Bar & Desktop" / "顶栏与桌面"):
/// - Tab 1 (`surfaces`): Top bar mode / Dock toggle / Screen Corners /
///   Desktop Layer Widgets manager + Per-Monitor Overrides
/// - Tab 2 (`layout`): Multi-bar surface overview + Top bar zone layout editor
///   (with Dock zone editor, Bar context menu duplicate, and Custom Modules clutter removed)
/// - Tab 3 (`items`): Status items, Clock, Notification Center & collapsible
///   24-item Bartender tray folding
/// - Tab 4 (`island`): Dynamic Island + Workspaces & Overview
class ShellBarHubPage extends ConsumerStatefulWidget {
  const ShellBarHubPage({this.services, super.key});

  final ShellServices? services;

  @override
  ConsumerState<ShellBarHubPage> createState() => _ShellBarHubPageState();
}

class _ShellBarHubPageState extends ConsumerState<ShellBarHubPage> {
  static const List<String> _validTabs = <String>[
    'surfaces',
    'layout',
    'items',
    'island',
  ];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String _initialTab() {
    final active = kitSettingsActiveTab('bar');
    return active != null && _validTabs.contains(active) ? active : 'surfaces';
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'bar' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitSettingsBlueprint.addListener(_changed);
    shellSurfaceRuntime.barModeState.addListener(_changed);
    kitDockEnabled.addListener(_changed);
    userDesktopWidgets.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
    shellSurfaceInstances.addListener(_changed);
    kitMonitorSyncEnabled.addListener(_changed);
    kitBarMonitorOverrides.addListener(_changed);
    kitDockMonitorOverrides.addListener(_changed);
    kitIslandMonitorOverrides.addListener(_changed);
    kitMacHorizontalMenuBar.addListener(_changed);
    kitIslandHideWhenIdle.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitSettingsBlueprint.removeListener(_changed);
    shellSurfaceRuntime.barModeState.removeListener(_changed);
    kitDockEnabled.removeListener(_changed);
    userDesktopWidgets.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    shellSurfaceInstances.removeListener(_changed);
    kitMonitorSyncEnabled.removeListener(_changed);
    kitBarMonitorOverrides.removeListener(_changed);
    kitDockMonitorOverrides.removeListener(_changed);
    kitIslandMonitorOverrides.removeListener(_changed);
    kitMacHorizontalMenuBar.removeListener(_changed);
    kitIslandHideWhenIdle.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final isTaskbar = kitSettingsContext.isTaskbarMode;
    final overrideCount = kitBarMonitorOverrides.value.length +
        kitDockMonitorOverrides.value.length +
        kitIslandMonitorOverrides.value.length;

    return KitSettingsScrollView(
      children: <Widget>[
        if (isTaskbar)
          KitSettingsBanner(
            accentTone: true,
            icon: Icons.info_outline_rounded,
            message: zh
                ? '当前处于「紧凑底部任务栏」模式，顶部状态栏与灵动岛默认隐藏。'
                : 'Compact Taskbar profile is active; top bar and Dynamic Island are hidden by default.',
            actionLabel: zh ? '临时显示顶栏' : 'Show Top Bar',
            onAction: () => shellSurfaceRuntime.setBarMode(KitBarMode.shown),
          ),
        const BarInteractivePreviewEditor(),
        _buildMacTopbarQuickSection(context, zh),
        const KitSchemaSectionView(sectionId: 'bar'),
        KitProgressiveDrawer(
          title: zh ? '顶栏位置、高度与自动隐藏' : 'Position, Height & Auto-Hide',
          subtitle: zh
              ? '调整停靠边、悬浮胶囊形态、高度、边距与自动隐藏延迟'
              : 'Configure bar edge, floating shape, height, padding, and auto-hide',
          icon: Icons.view_quilt_outlined,
          initiallyExpanded: _tab == 'layout',
          routePageId: 'bar',
          routeTabId: 'layout',
          children: <Widget>[
            BarSettingsPanel(services: widget.services, pageIndex: 1),
          ],
        ),
        KitProgressiveDrawer(
          title: zh ? '托盘收纳与状态图标细则' : 'Tray Folding & Status Items',
          subtitle: zh
              ? '配置系统托盘折叠方式、时钟细节、系统菜单图标与顶栏手势'
              : 'Configure tray collapse rules, clock details, system menu icon, and gestures',
          icon: Icons.widgets_outlined,
          initiallyExpanded: _tab == 'items',
          revealAnchorIds: const <String>['bar.tray_studio', 'bar.clock'],
          routePageId: 'bar',
          routeTabId: 'items',
          children: <Widget>[
            BarSettingsPanel(services: widget.services, pageIndex: 2),
          ],
        ),
        if (!isTaskbar)
          KitProgressiveDrawer(
            title: zh ? '灵动岛与工作区高级行为' : 'Dynamic Island & Workspaces',
            subtitle: zh
                ? '实时活动、同步歌词、滚动动作与工作区总览预览'
                : 'Live activities, synced lyrics, scroll actions, and workspace overview',
            icon: Icons.space_dashboard_outlined,
            initiallyExpanded: _tab == 'island',
            revealAnchorIds: const <String>['bar.island'],
            routePageId: 'bar',
            routeTabId: 'island',
            children: <Widget>[
              BarSettingsPanel(services: widget.services, pageIndex: 3),
            ],
          ),
        KitProgressiveDrawer(
          title: zh ? '桌面画布、多屏覆盖与多实例' : 'Desktop Canvas & Multi-Display',
          subtitle: zh
              ? '管理桌面小组件、屏幕圆角、独立多屏规则与额外顶栏实例'
              : 'Manage desktop widgets, screen corners, per-display rules, and extra bar instances',
          icon: Icons.desktop_windows_outlined,
          badgeText: overrideCount > 0
              ? (zh ? '$overrideCount 项覆盖' : '$overrideCount overrides')
              : null,
          // Sidebar instance shortcuts target `instance.<surfaceId>` anchors
          // inside the Surface Instances card below, so a deep link opens this
          // drawer before the anchor scrolls.
          revealAnchorIds: <String>[
            'bar.desktop_widgets',
            for (final inst in shellSurfaceInstances.instances)
              'instance.${inst.surfaceId}',
          ],
          children: <Widget>[
            _buildSurfacesExtras(context),
          ],
        ),
      ],
    );
  }

  Widget _buildMacTopbarQuickSection(BuildContext context, bool zh) {
    final s = ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final notifier = ref.read(barSettingsProvider.notifier);
    final showWorkspaces = s.hasPart(BarPart.workspaces);
    final islandMode = !s.showsIsland
        ? 'off'
        : (kitIslandHideWhenIdle.value ? 'activityOnly' : 'always');

    return KitSettingsSection(
      title: zh ? 'macOS 顶栏与输入法' : 'macOS Menu Bar & Input',
      note: zh
          ? '默认保留工作区编号与灵动岛，随时可一键切换为纯 macOS 菜单栏形态。'
          : 'Keeps workspace numbers and Dynamic Island by default; switch to pure macOS menu bar anytime.',
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '显示工作区编号 (1 2 3 4 5)' : 'Show Workspace Numbers',
          note: zh
              ? '关闭后顶栏左侧仅保留苹果菜单与应用菜单，贴近原生 macOS。'
              : 'Turn off for a clean macOS-style left menu bar.',
          value: showWorkspaces,
          onChanged: (v) => notifier.save(
            (cur) => cur.withPart(BarPart.workspaces, v),
          ),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '灵动岛显示模式' : 'Dynamic Island Visibility',
          value: islandMode,
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(
              value: 'always',
              label: zh ? '始终显示' : 'Always',
            ),
            KitSegmentOption<String>(
              value: 'activityOnly',
              label: zh ? '仅活动时' : 'Activity Only',
            ),
            KitSegmentOption<String>(
              value: 'off',
              label: zh ? '关闭' : 'Off',
            ),
          ],
          onChanged: (mode) {
            if (mode == 'off') {
              setKitIslandHideWhenIdle(false);
              notifier.save((cur) => cur.withPart(BarPart.island, false));
            } else if (mode == 'activityOnly') {
              setKitIslandHideWhenIdle(true);
              if (!s.showsIsland) {
                notifier.save((cur) => cur.withPart(BarPart.island, true));
              }
            } else {
              setKitIslandHideWhenIdle(false);
              if (!s.showsIsland) {
                notifier.save((cur) => cur.withPart(BarPart.island, true));
              }
            }
          },
        ),
        KitSettingsToggle(
          label: zh
              ? '横向经典菜单栏 (文件 / 编辑 / 显示 / 前往 / 窗口 / 帮助)'
              : 'Classic Horizontal Menu Bar (File / Edit / View / Go / Window / Help)',
          note: zh
              ? '开启后在应用名称右侧显示横向顶级菜单，支持悬停划过切换。'
              : 'Shows top-level macOS menus beside the app name with hover-scrub switching.',
          value: kitMacHorizontalMenuBar.value,
          onChanged: setKitMacHorizontalMenuBar,
        ),
        KitSettingsSegmentedRow<BarStatusVisibility>(
          label: zh ? '输入法指示器 (拼 / ABC)' : 'Input Source Indicator',
          value: s.keyboardVisibility,
          options: <KitSegmentOption<BarStatusVisibility>>[
            KitSegmentOption<BarStatusVisibility>(
              value: BarStatusVisibility.always,
              label: zh ? '始终显示' : 'Always',
            ),
            KitSegmentOption<BarStatusVisibility>(
              value: BarStatusVisibility.whenActive,
              label: zh ? '自动 (Fcitx5)' : 'Auto',
            ),
            KitSegmentOption<BarStatusVisibility>(
              value: BarStatusVisibility.never,
              label: zh ? '隐藏' : 'Hidden',
            ),
          ],
          onChanged: (mode) =>
              notifier.save((cur) => cur.withKeyboardVisibility(mode)),
        ),
      ],
    );
  }

  Widget _buildSurfacesExtras(BuildContext context) {
    final zh = kitIsChinese(context);
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final corners = manifest?.screenCorners ?? const ShellScreenCornersSpec();
    final barSurfaces =
        manifest?.surfaces
            .where((s) => s.role == ShellSurfaceRole.bar)
            .toList(growable: false) ??
        const [];
    final freeIslands =
        manifest?.surfaces
            .where((s) => s.role == ShellSurfaceRole.island)
            .toList(growable: false) ??
        const [];
    final desktopItems = userDesktopWidgets.value;
    final layout = ref.watch(displayLayoutProvider);
    final outputs = <({String name, bool isMain})>[
      for (final out in layout?.outputs ?? const [])
        if (!out.inputOnly)
          (
            name: out.name,
            isMain: layout?.mainOutput?.monitorId == out.monitorId,
          ),
    ];

    void updateScreenCorners(ShellScreenCornersSpec nextCorners) {
      if (manifest == null) return;
      shellManifestRegistry.setActiveOverride(
        manifest.copyWith(screenCorners: nextCorners),
        persist: true,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SurfaceInstancesManagerCard(compactInLayout: true),
        const SettingsMiniDesktopCanvas(),
        KitSettingsSection(
          title: zh ? '状态栏与程序坞可见性' : 'Shell Surfaces Visibility',
          note: context.tr(
            'With the bar hidden or reduced to its island, a Dock that always shows keeps its edge free of windows. Presets set their recommended Dock default, and you can override it anytime.',
          ),
          children: <Widget>[
            KitSettingsSegmentedRow<KitBarMode>(
              label: context.tr('Top bar'),
              value: shellSurfaceRuntime.barMode,
              options: <KitSegmentOption<KitBarMode>>[
                KitSegmentOption<KitBarMode>(
                  value: KitBarMode.shown,
                  label: context.tr('Shown'),
                ),
                KitSegmentOption<KitBarMode>(
                  value: KitBarMode.islandOnly,
                  label: context.tr('Island only'),
                ),
                KitSegmentOption<KitBarMode>(
                  value: KitBarMode.hidden,
                  label: context.tr('Hidden'),
                ),
              ],
              onChanged: shellSurfaceRuntime.setBarMode,
            ),
            KitSettingsToggle(
              label: context.tr('Show the Dock'),
              value: kitDockEnabled.value,
              onChanged: (v) => kitDockEnabled.value = v,
            ),
            KitSettingsRow(
              label: zh ? '当前桌面元素' : 'Current Desktop Elements',
              note: zh
                  ? '状态栏 ${barSurfaces.length} 处 | 独立灵动岛 ${freeIslands.length} 处 | 屏幕内圆角 ${corners.enabled ? '${corners.radius.round()} px' : '关闭'}'
                  : '${barSurfaces.length} status bars | ${freeIslands.length} free islands | Screen corners ${corners.enabled ? '${corners.radius.round()} px' : 'off'}',
              trailing: KitSettingsButton(
                label: corners.enabled
                    ? (zh ? '关闭屏幕圆角' : 'Disable Corners')
                    : (zh ? '启用屏幕圆角' : 'Enable Corners'),
                onTap: () => updateScreenCorners(
                  ShellScreenCornersSpec(
                    enabled: !corners.enabled,
                    radius: corners.radius > 0 ? corners.radius : 18,
                    colorArgb: corners.colorArgb,
                    opacity: corners.opacity,
                    outputs: corners.outputs,
                  ),
                ),
              ),
            ),
          ],
        ),
        const ShellLayoutProfilesCard(),
        KitSettingsAnchor(
          anchorId: 'bar.desktop_widgets',
          child: KitSettingsSection(
            title: zh ? '桌面层小组件管理' : 'Desktop Layer Widgets',
          note: zh
              ? '一等公民桌面层小组件独立位于窗口之下；进入桌面编辑模式即可自由拖拽定位与缩放。'
              : 'First-class desktop layer widgets sit cleanly beneath windows; drag or resize them anytime in Desktop Edit Mode.',
          trailing: desktopItems.isNotEmpty
              ? KitSettingsButton(
                  label: zh ? '复位位置与尺寸' : 'Reset Geometry',
                  onTap: () => restoreAllDesktopSurfaceGeo(
                    const <String, Object?>{},
                  ),
                )
              : null,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    zh ? '添加桌面小组件' : 'Add Desktop Widget',
                    style: KitSettingsType.caption(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final kind in KitDesktopWidgetKind.values)
                        KitSettingsButton(
                          label: zh ? kind.zhLabel : kind.label,
                          icon: kitIconForName(kind.iconName),
                          onTap: () => addUserDesktopWidget(kind),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (desktopItems.isEmpty)
              KitSettingsRow(
                label: zh ? '当前无桌面小组件' : 'No active desktop widgets',
                note: zh
                    ? '点按上方任意按钮即可立即添加到桌面。'
                    : 'Click any widget button above to place one on the desktop.',
                trailing: Text('0', style: KitSettingsType.value(context)),
              )
            else ...<Widget>[
              for (final item in desktopItems)
                KitSettingsRow(
                  leading: Icon(
                    item.widgetId.isNotEmpty
                        ? widgetIconFor(item.widgetId)
                        : kitIconForName(item.kind.iconName),
                    size: 16,
                    color: KitStyle.of(context).accent(
                      context.shellTheme,
                    ),
                  ),
                  label: item.title.isNotEmpty
                      ? item.title
                      : (zh ? item.kind.zhLabel : item.kind.label),
                  note: <String>[
                    if (item.outputName.isNotEmpty) item.outputName,
                    if (item.widgetId.isNotEmpty) item.widgetId else item.kind.id,
                    item.normalizedSizePreset,
                    if (item.normalizedRotationDeg.abs() > 0.1)
                      '${item.normalizedRotationDeg.round()}°',
                  ].join(' | '),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      KitSettingsButton(
                        label: zh ? '编辑' : 'Edit',
                        onTap: () {
                          selectDesktopWidget(item.id);
                          activeDesktopInlineEditorId.value = item.id;
                          kitDesktopEditSelected.value = 'widgets';
                          kitDesktopEditMode.value = true;
                        },
                      ),
                      const SizedBox(width: 6),
                      KitSettingsButton(
                        label: zh ? '移除' : 'Remove',
                        danger: true,
                        onTap: () => removeUserDesktopWidget(item.id),
                      ),
                    ],
                  ),
                ),
              KitSettingsRow(
                label: zh ? '清空全部桌面小组件' : 'Clear all desktop widgets',
                trailing: KitSettingsButton(
                  label: kitTr(context, 'Clear All'),
                  danger: true,
                  onTap: () {
                    final prevJson = <Map<String, Object?>>[
                      for (final w in userDesktopWidgets.value) w.toJson(),
                    ];
                    clearAllUserDesktopWidgets();
                    if (prevJson.isNotEmpty) {
                      shellToastStore.show(
                        title: kitTr(context, 'Clear All'),
                        body: '${kitTr(context, 'Widgets')} (${prevJson.length})',
                        actionLabel: kitTr(context, 'Undo'),
                        onAction: () => restoreUserDesktopWidgetsJson(prevJson),
                      );
                    }
                  },
                ),
              ),
            ],
          ],
        ),
        ),
        KitMonitorOverridesEditor(surface: 'bar', outputs: outputs),
        const ShellBlueprintCustomSections(hubId: 'bar', tabId: 'surfaces'),
        const KitSettingsShowAllUnderlyingBar(hubId: 'bar'),
      ],
    );
  }
}
