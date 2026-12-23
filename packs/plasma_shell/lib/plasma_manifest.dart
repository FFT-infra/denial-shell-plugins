/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `plasma_shell` native desktop pack.
///
/// Every token here follows upstream KDE Plasma 6 Breeze:
/// - `plasma-workspace/shell/panelview.cpp` (`defaultFloating() == true`,
///   default thickness 30 grid units, floating padding around the panel)
/// - `plasma-desktop/containments/panel/main.qml` (floating panel background,
///   panel alignment, and applet margins)
/// - `plasma-workspace/shell/qml/Osd.qml` and `OsdItem.qml` (bottom-center
///   OSD card, `timeout: 1800`, `Kirigami.Units.gridUnit * 15` minimum width)
/// - Breeze Dark `#1b1e20` / `#2a2e32` / `#3daee9` and Breeze Light
///   `#dee0e2` / `#eff1f1` / `#3daee9`
///
/// This library has no Flutter or `dart:ui` import so it runs under plain
/// `dart` and can be unit tested without a Flutter host.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// KDE Plasma 6 Breeze window frame: crisp 1px rim, 6px corners, centered
/// title, and the classic Breeze round minimize / maximize / close buttons
/// with a `#3daee9` active accent line.
const KitWindowFrameSpec kPlasmaWindowFrameSpec = KitWindowFrameSpec(
  id: 'breeze',
  titleBarHeight: 34.0,
  maximizedTitleBarHeight: 30.0,
  borderLeft: 1.0,
  borderRight: 1.0,
  borderBottom: 1.0,
  borderTop: 1.0,
  cornerRadiusTop: 6.0,
  cornerRadiusBottom: 6.0,
  showAppIcon: true,
  appIconSize: 16.0,
  titleAlign: KitWindowTitleAlign.center,
  titleFontSize: 13.0,
  titleFontWeight: 500,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 26.0,
  buttonHeight: 26.0,
  buttonRadius: 13.0,
  buttonGap: 4.0,
  buttonEdgePadding: 8.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xF531363B,
    borderArgb: 0xFF3DAEE9,
    textArgb: 0xFFEFF0F1,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x333DAEE9,
    buttonPressedArgb: 0x4D3DAEE9,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
    useAccentBorder: true,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xF02A2E32,
    borderArgb: 0x1FFFFFFF,
    textArgb: 0x80EFF0F1,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x1AFFFFFF,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xFFEFF0F1,
    borderArgb: 0xFF3DAEE9,
    textArgb: 0xFF232629,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x263DAEE9,
    buttonPressedArgb: 0x403DAEE9,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
    useAccentBorder: true,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xFFE3E5E7,
    borderArgb: 0x1F000000,
    textArgb: 0x7A232629,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x14000000,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// Breeze look (`id: 'plasma'`): blurred Breeze panels with a crisp 1px rim,
/// `#3daee9` accent, Plasma archetype chrome, and the Breeze window frame.
/// The Breeze palette carries both the Dark (`#1b1e20` / `#2a2e32`) and Light
/// (`#dee0e2` / `#eff1f1`) sets so both appearances stay complete.
const KitLook kPlasmaLook = KitLook(
  id: 'plasma',
  label: 'KDE Plasma Breeze',
  appearance: KitAppearance.system,
  palette: KitPalette.breeze,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.plasma,
  windowFrame: kPlasmaWindowFrameSpec,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.fluent,
    discCorner: 6.0,
    rowCorner: 6.0,
    sliderTrackHeight: 4.0,
    sliderKnobDiameter: 16.0,
    sliderAccentRing: true,
    dockTerminology: KitDockTerminology.panel,
    dockMenuHasTail: false,
    dockMenuMinWidth: 186.0,
    dockPreviewStyle: KitDockPreviewStyle.plasma,
    dockPreviewRadius: 10.0,
    dockStackMacStyle: false,
    dockPlateMacGestures: false,
    dockHoverLabelCompact: true,
    islandDefaultObsidian: false,
    contextMenuStyle: 'taskbar',
    launcherSkin: 'fluent',
    desktopIconsPolicy: 'taskbar',
    overlaySkin: KitOverlayChromeSkin.breeze,
    notificationAnchor: KitBannerAnchor.bottomRight,
    dockLauncherStyle: KitDockLauncherStyle.launcher,
    dockWaveMagnification: false,
  ),
  materials: KitMaterials.plasma,
  shadow: 0.6,
  cornerScale: 0.55,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(640, 1),
  panelShrink: KitSpringTuning(820, 1),
  pressTuning: KitSpringTuning(620, 0.86),
  switchTuning: KitSpringTuning(700, 1),
  entry: KitPanelEntry.slide,
  pace: 0.9,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 14,
    'indicator': 'line',
    'iconSize': 38,
    'padding': 4,
    'edgeMargin': 6,
    'magnify': false,
    'opacity': 0.82,
    'defloatOnTouch': true,
  },
);

/// Settings hub blueprint for Plasma: Breeze appearance, the floating bottom
/// panel as the primary surface, and the unused dock hub hidden.
const ShellSettingsBlueprint kPlasmaSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'Breeze Dark & Light',
      zhTitle: 'Breeze 深色与浅色',
      subtitle:
          'Tune Breeze greys, the #3daee9 accent, 1px rims, and crisp Breeze window borders.',
      zhSubtitle: '自定义 Breeze 灰阶、#3daee9 强调色、1px 描边与利落的 Breeze 窗口边框。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'Plasma Panel',
      zhTitle: 'Plasma 面板',
      subtitle:
          'Arrange the floating bottom panel launcher, pager, task manager, system tray, and clock.',
      zhSubtitle: '编排底部悬浮面板的启动器、工作区切换、任务管理器、系统托盘与时钟。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dock (not used)',
      zhTitle: '程序坞（未使用）',
      subtitle:
          'Plasma uses its bottom panel as the primary bar, so the separate dock stays hidden.',
      zhSubtitle: 'Plasma 以底部面板作为主栏，因此独立程序坞保持隐藏。',
      hidden: true,
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
    'control_center': ShellSettingsHubOverride(
      title: 'System Tray & Notifications',
      zhTitle: '系统托盘与通知',
      subtitle:
          'Configure the Breeze system tray flyout tabs, notification feed, and calendar.',
      zhSubtitle: '配置 Breeze 系统托盘弹出页、通知列表与日历。',
      preferredTab: 'layout',
    ),
    'desktop': ShellSettingsHubOverride(
      hiddenSections: <String>['stageManager', 'hotCorners', 'desktopReveal'],
    ),
    'launcher': ShellSettingsHubOverride(
      hiddenSections: <String>['launchpad'],
    ),
  },
);

/// KDE Plasma 6 Breeze preset (`id: 'plasma'`): a floating bottom Breeze panel
/// used as the primary bar, the dock hidden, and Breeze window borders.
final ShellPreset kPlasmaPreset = ShellPreset(
  id: 'plasma',
  label: 'KDE Plasma 6 Breeze',
  zhLabel: 'KDE Plasma Breeze',
  look: 'plasma',
  barMode: 'shown',
  dockVisible: false,
  settingsBlueprint: kPlasmaSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'strip',
    'barSide': 'bottom',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 44,
    'edgeMargin': 6,
    'endInset': 0,
    'contentPadding': 8,
    'cornerRadius': 14,
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'collapseItems': false,
    'trayFold': 'labeledDrawer',
    'systemMenuIcon': 'auto',
    'start': <String>['app', 'workspaces'],
    'center': <String>[],
    'end': <String>['clock', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['status.tray', 'status', 'clock'],
    'shape': 'floating',
    'align': 'start',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Complete KDE Plasma 6 Breeze surface manifest (`id: 'plasma'`) referencing
/// the native 120Hz Flutter atoms registered by
/// `PlasmaShellNativeExtension`.
///
/// The bottom panel is the primary bar, so no separate dock or top bar is
/// mounted. Control Centre, notifications, Kickoff, and the OSD are declared
/// explicitly.
final ShellManifest plasmaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'plasma',
  name: 'KDE Plasma 6 Breeze',
  zhName: 'KDE Plasma Breeze',
  look: 'plasma',
  fallbackManifestId: 'mac',
  settingsBlueprint: kPlasmaSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'plasma',
    defaultEnabled: true,
    defaultFlow: DesktopIconsFlow.topLeftVertical,
    defaultSize: DesktopIconsSizePreset.medium,
    visualStyle: DesktopIconsVisualStyle.fluentBox,
    defaultShowHome: true,
    defaultShowTrash: true,
    defaultShowVolumes: false,
    defaultUseStacks: false,
    defaultAutoArrange: false,
    defaultSnapToGrid: true,
    macKeybindings: false,
    gridGapX: 10,
    gridGapY: 10,
    edgePadding: 14,
  ),
  defaults: const <String, Object?>{
    'paletteSource': 'breeze',
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'plasma.panel',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.bottom,
        order: 0,
        thickness: 54,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: true,
        autoHide: ShellAutoHideMode.never,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'defloatOnTouch': true},
      root: const KitModNode(
        id: 'plasma_panel_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.panel',
        atomOptions: <String, Object?>{
          'thickness': 54.0,
          'floatMargin': 6.0,
          'floatRadius': 14.0,
          'defloatOnTouch': true,
          'showLauncher': true,
          'showPager': true,
          'showTasks': true,
          'showTray': true,
          'showClock': true,
          'showPeek': true,
          'clockShowDate': true,
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'plasma.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomTrailing,
        width: 420,
        maxHeight: 560,
        insets: ShellSurfaceInsets(top: 12, right: 8, bottom: 62, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 8,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      subpages: standardShellSubpages('plasma'),
      root: const KitModNode(
        id: 'plasma_cc_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.system_tray',
        atomOptions: <String, Object?>{'initialTab': 'overview'},
      ),
    ),
    ShellSurfaceSpec(
      id: 'plasma.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomTrailing,
        width: 420,
        maxHeight: 540,
        insets: ShellSurfaceInsets(top: 12, right: 8, bottom: 62, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 8,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'plasma_nc_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.notifications',
      ),
    ),
    ShellSurfaceSpec(
      id: 'plasma.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.bottomLeading,
        width: 620,
        maxHeight: 580,
        insets: ShellSurfaceInsets(top: 12, right: 12, bottom: 62, left: 8),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 8,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'plasma_kickoff_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.kickoff',
      ),
    ),
    ShellSurfaceSpec(
      id: 'plasma.krunner',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 580,
        maxHeight: 460,
        insets: ShellSurfaceInsets(top: 72, right: 16, bottom: 16, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 8,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'plasma_krunner_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.krunner',
      ),
    ),
    ShellSurfaceSpec(
      id: 'plasma.osd',
      slot: 'primaryOsd',
      role: ShellSurfaceRole.osd,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.fullScreen,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        clickThrough: true,
        dismissOnOutsideTap: false,
        hideOnFullscreen: false,
        reserveWorkArea: false,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
      ),
      root: const KitModNode(
        id: 'plasma_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'plasma.osd',
      ),
    ),
  ],
);
