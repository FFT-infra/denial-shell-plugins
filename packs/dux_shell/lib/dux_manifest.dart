/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `dux_shell` native desktop pack.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Dux Shell window frame spec: borderless Niri tiling frame with 5px
/// yellow-to-cyan gradient focus ring.
const KitWindowFrameSpec kDuxWindowFrameSpec = KitWindowFrameSpec.niri;

/// Dux Shell look (`id: 'dux'`): dark frosted M3 surfaces, pastel accent,
/// `KitSettingsSkin.tonalPill`, and Niri gradient focus window chrome.
const KitLook kDuxLook = KitLook(
  id: 'dux',
  label: 'Dux Shell',
  appearance: KitAppearance.system,
  palette: KitPalette.catppuccin,
  accentSource: KitAccentSource.fixed,
  accentRgb: 0xFFA6E3A1,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.floating,
  archetype: KitShellArchetype.dms,
  windowFrame: kDuxWindowFrameSpec,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.tonalPill,
    tintedTitles: true,
    m3Surface: true,
    rowCorner: 14.0,
    dockTerminology: KitDockTerminology.dock,
    dockPreviewStyle: KitDockPreviewStyle.macos,
    dockPreviewRadius: 14.0,
    dockStackMacStyle: false,
    dockPlateMacGestures: false,
    wideActiveWorkspaceDot: true,
    workspaceStyle: KitWorkspaceChromeStyle.tilingPill,
    darkBarPlateRgb: 0x141820,
    contextMenuStyle: 'capsule',
    launcherSkin: 'material',
    desktopIconsPolicy: 'dux',
    desktopIconCornerRadius: 16.0,
    overlaySkin: KitOverlayChromeSkin.frosted,
    notificationAnchor: KitBannerAnchor.topRight,
    dockLauncherStyle: KitDockLauncherStyle.launcher,
    dockWaveMagnification: false,
  ),
  materials: KitMaterials.dms,
  shadow: 0.6,
  cornerScale: 0.95,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(540, 0.86),
  panelShrink: KitSpringTuning(760, 1),
  pressTuning: KitSpringTuning(580, 0.78),
  switchTuning: KitSpringTuning(600, 0.85),
  entry: KitPanelEntry.zoom,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 42,
    'magnify': false,
    'opacity': 0.80,
  },
);

/// Settings hub blueprint for Dux Shell (`DBar`, hidden Dock by default,
/// dark frosted M3 appearance tab).
const ShellSettingsBlueprint kDuxSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'Dux Shell & Material Palette',
      zhTitle: 'Dux 暗色磨砂与配色',
      subtitle:
          'Tune dark frosted pills, pastel accent, and gradient window focus border.',
      zhSubtitle: '自定义暗色磨砂药丸、浅绿强调色与黄青渐变聚焦边框。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'Dux Pill Bar (DBar)',
      zhTitle: 'Dux 胶囊顶栏',
      subtitle:
          'Configure Dux independent dark frosted pills, workspace switcher, seconds clock, notepad, telemetry, and power menu.',
      zhSubtitle:
          '自定义 Dux 独立暗色磨砂胶囊、工作区药丸、秒级时钟、便签、系统监控与电源菜单。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dock',
      zhTitle: '程序坞',
      subtitle: 'Dock is hidden by default for full-height Dux workspace.',
      zhSubtitle: '默认隐藏底坞以保留完整纵向空间，可按需开启。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
      hidden: true,
    ),
    'desktop': ShellSettingsHubOverride(
      hiddenSections: <String>['stageManager', 'hotCorners', 'desktopReveal'],
    ),
    'launcher': ShellSettingsHubOverride(
      hiddenSections: <String>['launchpad'],
    ),
  },
);

/// Dux Shell preset (`id: 'dux'`): independent dark frosted pill islands top
/// bar, Dock hidden by default, and Niri gradient focus borders.
final ShellPreset kDuxPreset = ShellPreset(
  id: 'dux',
  label: 'Dux Shell',
  look: 'dux',
  dockVisible: false,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'islands',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 10,
    'contentPadding': 8,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 18,
    'clockCustomFormat': 'HH:mm:ss  EEEE dd MM月 yyyy',
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'power',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock', 'media'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>[],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Complete Dux Shell surface manifest (`id: 'dux'`) referencing the native
/// 120Hz Flutter atoms registered by `DuxShellNativeExtension`.
final ShellManifest duxShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'dux',
  name: 'Dux Shell',
  zhName: 'Dux Shell',
  look: 'dux',
  fallbackManifestId: 'mac',
  settingsBlueprint: kDuxSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'dux',
    defaultEnabled: false,
    defaultFlow: DesktopIconsFlow.topLeftVertical,
    defaultSize: DesktopIconsSizePreset.medium,
    visualStyle: DesktopIconsVisualStyle.materialTonal,
    defaultShowHome: false,
    defaultShowTrash: false,
    defaultShowVolumes: false,
    defaultUseStacks: false,
    defaultAutoArrange: false,
    defaultSnapToGrid: true,
    macKeybindings: false,
    gridGapX: 10,
    gridGapY: 10,
    edgePadding: 16,
  ),
  defaults: const <String, Object?>{
    'paletteSource': 'fixed',
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'dux.topbar',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.top,
        order: 0,
        thickness: 40,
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
        edgeAttachment: ShellEdgeAttachment.topEdge,
        motion: 'subtle',
      ),
      root: const KitModNode(
        id: 'dux_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'bar.pills',
        atomOptions: <String, Object?>{
          'style': 'pills',
          'pillHeight': 28.0,
          'topMargin': 8.0,
          'horizontalMargin': 10.0,
          'pillGap': 8.0,
          'borderless': true,
          'frostOpacity': 0.78,
          'blurSigma': 12.0,
          'launcherIcon': 'distro',
          'workspaceStyle': 'pills',
          'focusedShowIcon': true,
          'focusedShowChevron': false,
          'clockShowSeconds': true,
          'clockShowDate': true,
          'leftWidgets': <String>['launcher', 'workspaces', 'focusedWindow'],
          'centerWidgets': <String>['clock', 'notepad'],
          'rightWidgets': <String>[
            'tray',
            'clipboard',
            'systemMonitor',
            'notifications',
            'battery',
            'controlCenter',
            'power',
          ],
        },
      ),
    ),
    ...standardChromeSurfaces(
      'dux',
      barMaterial: ShellSurfaceMaterial.blur,
      barRadius: 18,
    ).where(
      (s) =>
          s.slot != 'primaryBar' &&
          s.slot != 'primaryOsd' &&
          s.slot != 'notificationBanner' &&
          s.slot != 'primaryDock' &&
          s.slot != 'launchpad' &&
          s.slot != 'omniLauncher',
    ),
    // Authentic Dux floating capsule dock (hidden until the user enables
    // Dock; `kDuxPreset.dockVisible` stays false).
    ShellSurfaceSpec(
      id: 'dux.dock',
      slot: 'primaryDock',
      role: ShellSurfaceRole.dock,
      enabled: false,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.bottom,
        order: 0,
        thickness: 68,
        lengthMode: ShellSurfaceLengthMode.content,
        align: 'center',
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: false,
        autoHide: ShellAutoHideMode.smart,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        motion: 'springPop',
      ),
      root: const KitModNode(
        id: 'dux_dock_root',
        kind: KitModNodeKind.atom,
        atomId: 'dux.dock',
      ),
    ),
    // Dux App Drawer bound to the launcher panel slot, matching upstream
    // `AppDrawerPopout.qml` and the archive `app_drawer.js` geometry.
    ShellSurfaceSpec(
      id: 'dux.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topLeading,
        width: 540,
        maxHeight: 580,
        insets: ShellSurfaceInsets(top: 6, left: 8, right: 12, bottom: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: false,
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'dux_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'dux.launcher',
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 560,
        maxHeight: 580,
        insets: ShellSurfaceInsets(top: 52, left: 16, right: 16, bottom: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: false,
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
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
        id: 'dux_omni_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'dux.launcher',
      ),
    ),
    // DDash as a first-class top-center panel, so `surface.toggle` on
    // `dux.dash` works in addition to the clock popout.
    ShellSurfaceSpec(
      id: 'dux.dash',
      slot: 'dashboard',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 780,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 6, right: 14, bottom: 14, left: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: false,
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'dux_dash_root',
        kind: KitModNodeKind.atom,
        atomId: 'dux.dash',
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.osd',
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
        id: 'dux_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'osd.capsule',
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.notification_banner',
      slot: 'notificationBanner',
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
        id: 'dux_notification_banner_root',
        kind: KitModNodeKind.atom,
        atomId: 'dux.notification_banner',
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 520,
        maxHeight: 720,
        insets: ShellSurfaceInsets(top: 6, left: 12, right: 8, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      subpages: standardShellSubpages('dux'),
      root: const KitModNode(
        id: 'dux_cc_root',
        kind: KitModNodeKind.atom,
        atomId: 'panel.tile_grid_2d',
        atomOptions: <String, Object?>{
          'columns': 7,
          'tiles': <String>[
            'wifi',
            'bluetooth',
            'audioOutput',
            'audioInput',
            'airplaneMode',
            'diskUsage',
            'doNotDisturb',
            'idleInhibitor',
            'nightMode',
            'darkMode',
          ],
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'dux.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 400,
        maxHeight: 620,
        insets: ShellSurfaceInsets(top: 6, left: 12, right: 8, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 22,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'dux_nc_root',
        kind: KitModNodeKind.atom,
        atomId: 'panel.notifications_grouped',
      ),
    ),
  ],
);
