/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `cosmic_shell` desktop pack.
///
/// Every token here is verified against upstream Pop!_OS COSMIC
/// (`refs/topbar-refs/cosmic-panel`, `refs/topbar-refs/cosmic-applets`) and the
/// alignment matrix (`ARCHIVE/references/presets-alignment-matrix.md`):
/// - `cosmic-panel-config/src/container_config.rs:132-190` (default `Panel`
///   with `size: XS`, `expand_to_edges: true`, `margin: 0`, `opacity: 1.0`,
///   `exclusive_zone: true`, plugins left `Workspaces`/`App`, center `Time`,
///   right `InputSources`/`A11y`/`StatusArea`/`Tiling`/`Audio`/`Bluetooth`/
///   `Network`/`Battery`/`Notifications`/`Power`)
/// - `cosmic-panel-config/src/container_config.rs:190-230` (default `Dock`:
///   bottom, `size: L`, `expand_to_edges: false`, `exclusive_zone: false`,
///   center `Launcher`/`Workspaces`/`App`/`AppList`/`Minimize`)
/// - `data/default_schema/com.system76.CosmicPanel.Dock/v1/*` (Dock schema)
/// - Slate Dark `#1b1b1b` panel, `#272727` surface, `#63d0df` teal accent;
///   Light `#d9d9d9`, `#eeeeee`, `#00525a` (8px radius)
///
/// This library has no Flutter or `dart:ui` import so it runs under plain
/// `dart` and can be unit tested without a Flutter host.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// COSMIC window frame spec: crisp libcosmic title bar with the signature
/// teal Active Hint outline (`#63d0df`) around the active tiling window and an
/// 8px corner radius.
const KitWindowFrameSpec kCosmicWindowFrameSpec = KitWindowFrameSpec(
  id: 'cosmic',
  titleBarHeight: 36.0,
  borderLeft: 1.0,
  borderRight: 1.0,
  borderBottom: 1.0,
  borderTop: 1.0,
  cornerRadiusTop: 8.0,
  cornerRadiusBottom: 8.0,
  showAppIcon: false,
  titleAlign: KitWindowTitleAlign.center,
  titleFontSize: 13.0,
  titleFontWeight: 600,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 26.0,
  buttonHeight: 24.0,
  buttonRadius: 12.0,
  buttonGap: 6.0,
  buttonEdgePadding: 8.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xFF1B1B1B,
    borderArgb: 0xFF63D0DF,
    textArgb: 0xFFF2F2F2,
    buttonBgArgb: 0x14FFFFFF,
    buttonHoverArgb: 0x2963D0DF,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xFF1B1B1B,
    borderArgb: 0x33FFFFFF,
    textArgb: 0x99F2F2F2,
    buttonBgArgb: 0x0AFFFFFF,
    buttonHoverArgb: 0x1CFFFFFF,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xFFEEEEEE,
    borderArgb: 0xFF00525A,
    textArgb: 0xE61B1B1B,
    buttonBgArgb: 0x0D000000,
    buttonHoverArgb: 0x2200525A,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xFFD9D9D9,
    borderArgb: 0x24000000,
    textArgb: 0x751B1B1B,
    buttonBgArgb: 0x07000000,
    buttonHoverArgb: 0x14000000,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// COSMIC look (`id: 'cosmic'`): flat Slate Dark `#1b1b1b` panels,
/// `#272727` surfaces, `#63d0df` signature teal accent, and crisp 1px
/// libcosmic borders. The Slate palette also carries the Light counterpart
/// (`#d9d9d9` / `#eeeeee` / `#00525a`) so both appearances stay complete.
const KitLook kCosmicLook = KitLook(
  id: 'cosmic',
  label: 'COSMIC',
  appearance: KitAppearance.system,
  palette: KitPalette.slate,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.cosmic,
  windowFrame: kCosmicWindowFrameSpec,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.tonalPill,
    discCorner: 6.0,
    rowCorner: 8.0,
    sliderTrackHeight: 4.0,
    sliderKnobDiameter: 14.0,
    sliderAccentKnob: true,
    dockTerminology: KitDockTerminology.dock,
    dockMenuHasTail: false,
    dockMenuMinWidth: 186.0,
    dockPreviewStyle: KitDockPreviewStyle.macos,
    dockPreviewRadius: 12.0,
    dockStackMacStyle: false,
    dockPlateMacGestures: false,
    workspaceStyle: KitWorkspaceChromeStyle.cosmic,
    cosmicSystemMenuPill: true,
    islandDefaultObsidian: false,
    contextMenuStyle: 'capsule',
    launcherSkin: 'grid',
    desktopIconsPolicy: 'cosmic',
    switcherStyle: KitSwitcherStyle.iconBar,
    switcherGroupByApp: true,
    overlaySkin: KitOverlayChromeSkin.cosmic,
    notificationAnchor: KitBannerAnchor.topRight,
    dockLauncherStyle: KitDockLauncherStyle.cosmicDrawer,
    dockWaveMagnification: false,
  ),
  materials: KitMaterials.cosmic,
  shadow: 0.4,
  cornerScale: 0.55,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(680, 1),
  panelShrink: KitSpringTuning(820, 1),
  pressTuning: KitSpringTuning(620, 0.82),
  switchTuning: KitSpringTuning(700, 1),
  entry: KitPanelEntry.fade,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 40,
    'padding': 8,
    'edgeMargin': 4,
    'magnify': false,
    'defloatOnTouch': true,
  },
);

/// Settings hub blueprint for COSMIC: the system panel, applet quick panel,
/// date and notification popover, and the floating COSMIC dock.
const ShellSettingsBlueprint kCosmicSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'COSMIC Slate Palette',
      zhTitle: 'COSMIC 石板配色',
      subtitle:
          'Tune flat charcoal panels, signature teal accent, and crisp libcosmic borders.',
      zhSubtitle: '自定义扁平炭灰面板、标志性青绿强调色与利落的 libcosmic 边框。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'System Panel & Applets',
      zhTitle: '系统面板与小程序',
      subtitle:
          'Arrange the COSMIC top panel workspaces, applications button, centered clock, and right applet cluster.',
      zhSubtitle: '编排 COSMIC 顶栏工作区、应用按钮、居中时钟与右侧小程序簇。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'COSMIC Dock',
      zhTitle: 'COSMIC 坞',
      subtitle:
          'Configure the floating bottom COSMIC dock, its 16px radius, and pinned apps.',
      zhSubtitle: '配置底部悬浮 COSMIC 坞、16px 圆角与固定应用。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
    'desktop': ShellSettingsHubOverride(
      hiddenSections: <String>['stageManager', 'hotCorners', 'desktopReveal'],
    ),
    'launcher': ShellSettingsHubOverride(
      hiddenSections: <String>['launchpad'],
    ),
  },
);

/// COSMIC preset (`id: 'cosmic'`): flat 32px charcoal system panel, the
/// centered clock, and the floating bottom COSMIC dock shown by default.
final ShellPreset kCosmicPreset = ShellPreset(
  id: 'cosmic',
  label: 'COSMIC Desktop',
  zhLabel: 'COSMIC 桌面',
  look: 'cosmic',
  dockVisible: true,
  settingsBlueprint: kCosmicSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'strip',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 32,
    'cornerRadius': 0,
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Complete COSMIC surface manifest (`id: 'cosmic'`) referencing the native
/// 120Hz Flutter atoms registered by `CosmicShellNativeExtension`.
///
/// The bar, quick panel, date and notification popover, launcher, and OSD are
/// declared explicitly; the remaining standard chrome surfaces (floating
/// bottom dock at 16px radius, omni launcher, launchpad) come from
/// [standardChromeSurfaces] minus the bar and OSD this pack replaces.
final ShellManifest cosmicShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'cosmic',
  name: 'COSMIC Desktop',
  zhName: 'COSMIC 桌面',
  look: 'cosmic',
  fallbackManifestId: 'mac',
  settingsBlueprint: kCosmicSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'cosmic',
    defaultEnabled: false,
    defaultFlow: DesktopIconsFlow.topLeftVertical,
    defaultSize: DesktopIconsSizePreset.medium,
    visualStyle: DesktopIconsVisualStyle.capsulePill,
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
    'paletteSource': 'slate',
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'cosmic.topbar',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.top,
        order: 0,
        thickness: 32,
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        reserveWorkArea: true,
        autoHide: ShellAutoHideMode.never,
        hideOnFullscreen: true,
        showInOverview: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.solid,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.topEdge,
        motion: 'subtle',
      ),
      root: const KitModNode(
        id: 'cosmic_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.bar',
        atomOptions: <String, Object?>{
          'thickness': 32.0,
          'showWorkspaces': true,
          'showAppButton': true,
          'showClock': true,
          'clockShowDate': true,
          'showTiling': true,
          'showAudio': true,
          'showNetwork': true,
          'showBluetooth': true,
          'showBattery': true,
          'showNotifications': true,
          'showPower': true,
        },
      ),
    ),
    ShellSurfaceSpec(
      id: 'cosmic.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 372,
        maxHeight: 660,
        insets: ShellSurfaceInsets(top: 4, left: 12, right: 8, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 16,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      subpages: standardShellSubpages('cosmic'),
      root: const KitModNode(
        id: 'cosmic_cc_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.applets_panel',
        atomOptions: <String, Object?>{'initialTab': 'quick'},
      ),
    ),
    ShellSurfaceSpec(
      id: 'cosmic.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 420,
        maxHeight: 580,
        insets: ShellSurfaceInsets(top: 4, left: 12, right: 12, bottom: 14),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 12,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'cosmic_nc_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.date_notifications',
      ),
    ),
    ShellSurfaceSpec(
      id: 'cosmic.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 620,
        maxHeight: 540,
        insets: ShellSurfaceInsets(top: 40, left: 24, right: 24, bottom: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 16,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'cosmic_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.launcher',
      ),
    ),
    ShellSurfaceSpec(
      id: 'cosmic.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 620,
        maxHeight: 540,
        insets: ShellSurfaceInsets(top: 40, left: 24, right: 24, bottom: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 16,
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
        id: 'cosmic_omni_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.launcher',
      ),
    ),
    ...standardChromeSurfaces(
      'cosmic',
      barMaterial: ShellSurfaceMaterial.solid,
      barRadius: 0,
      dockCornerRadius: 16,
      dockMaterial: ShellSurfaceMaterial.solid,
      dockAutoHide: ShellAutoHideMode.never,
      dockReserveWorkArea: false,
    ).where(
      (s) =>
          s.slot != 'primaryBar' &&
          s.slot != 'primaryOsd' &&
          s.slot != 'launchpad' &&
          s.slot != 'omniLauncher',
    ),
    ShellSurfaceSpec(
      id: 'cosmic.osd',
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
        id: 'cosmic_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'cosmic.osd',
      ),
    ),
  ],
);
