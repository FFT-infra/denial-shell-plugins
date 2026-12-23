/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `gnome_shell` native desktop pack.
///
/// Every token here follows upstream GNOME Shell 46/47/48 Adwaita:
/// - `gnome-shell-sass/widgets/_panel.scss`: `$panel_height: 2.2em` (32px at
///   the default 16px font), Activities `workspace-dot` at half an icon,
///   `panel-button` horizontal padding of two base paddings, and the panel
///   foreground painted on a solid plate
/// - `gnome-shell-sass/widgets/_quick-settings.scss`: `$base_padding: 6px`,
///   quick toggles `border-radius: $forced_circular_radius` with
///   `min-height: $scalable_icon_size * 3` (48px), split `quick-toggle-has-menu`
///   radii, and `slider-bin` with a 4px bar level
/// - `gnome-shell-sass/widgets/_calendar.scss`: `calendar-day` 3em square with
///   a circular today highlight, and `calendar-month-header` arrows
/// - `gnome-shell-sass/widgets/_osd.scss`: `$osd_levelbar_height: 6px`,
///   `min-width: 160px` level bar, `border-radius: $modal_radius`
/// - `_palette.scss`: blue_3 `#3584e4`, dark_5 `#000000`, light_1 `#ffffff`,
///   red_4 `#c01c28`; `_default-colors.scss`: base dark `#222226`, light
///   `#fafafb`
///
/// This library has no Flutter or `dart:ui` import so it runs under plain
/// `dart` and can be unit tested without a Flutter host.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Adwaita Dark and Adwaita Light tones for the GNOME shell chrome.
///
/// Dark: window `#1d1d20`, popover `#2a2a2e`, blue_3 `#3584e4`. Light: window
/// `#ebebed`, popover `#fafafb`, blue_3 `#3584e4`. The accent is fixed to the
/// Adwaita blue rather than following the wallpaper, matching the stock shell.
const KitPalette kGnomePalette = KitPalette(
  id: 'gnome-adwaita',
  label: 'GNOME Adwaita',
  dark: KitTones(
    background: 0x1d1d20,
    surface: 0x2a2a2e,
    raised: 0x303030,
    text: 0xffffff,
    subtext: 0xc0bfbc,
    faint: 0x9a9996,
    outline: 0x454549,
    accent: 0x3584e4,
    onAccent: 0xffffff,
  ),
  light: KitTones(
    background: 0xebebed,
    surface: 0xfafafb,
    raised: 0xebebed,
    text: 0x1f1f23,
    subtext: 0x5e5c64,
    faint: 0x77767b,
    outline: 0xd4d3d9,
    accent: 0x3584e4,
    onAccent: 0xffffff,
  ),
);

/// GNOME Adwaita window frame: a 38px HeaderBar with a crisp 1px Adwaita
/// border, 12px corners, a centered bold title, and the circular subtle
/// minimize / maximize / close buttons on the right. Close hovers red_4
/// `#c01c28`, exactly like `kAdwaitaWindowFrameSpec`.
const KitWindowFrameSpec kGnomeWindowFrameSpec = KitWindowFrameSpec(
  id: 'gnome',
  titleBarHeight: 38.0,
  borderLeft: 1.0,
  borderRight: 1.0,
  borderBottom: 1.0,
  borderTop: 1.0,
  cornerRadiusTop: 12.0,
  cornerRadiusBottom: 12.0,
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
  buttonWidth: 24.0,
  buttonHeight: 24.0,
  buttonRadius: 12.0,
  buttonGap: 8.0,
  buttonEdgePadding: 10.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xFF303030,
    borderArgb: 0x29FFFFFF,
    textArgb: 0xF5FFFFFF,
    buttonBgArgb: 0x18FFFFFF,
    buttonHoverArgb: 0x2EFFFFFF,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xFF242424,
    borderArgb: 0x18FFFFFF,
    textArgb: 0x80FFFFFF,
    buttonBgArgb: 0x0EFFFFFF,
    buttonHoverArgb: 0x20FFFFFF,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xFFEBEBEB,
    borderArgb: 0x22000000,
    textArgb: 0xE6000000,
    buttonBgArgb: 0x12000000,
    buttonHoverArgb: 0x22000000,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xFFF5F5F5,
    borderArgb: 0x14000000,
    textArgb: 0x7A000000,
    buttonBgArgb: 0x0A000000,
    buttonHoverArgb: 0x18000000,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// GNOME Adwaita look (`id: 'gnome'`): an always-black solid top bar, opaque
/// Adwaita popovers, `#3584e4` blue accent, the Adwaita HeaderBar frame, and
/// GNOME chrome (tonal pill settings rows, Dash terminology, a 22px floating
/// Dash with a dot indicator).
const KitLook kGnomeLook = KitLook(
  id: 'gnome',
  label: 'GNOME Adwaita',
  appearance: KitAppearance.system,
  palette: kGnomePalette,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  opaque: true,
  surfaceMode: KitSurfaceMode.solid,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.gnome,
  windowFrame: kGnomeWindowFrameSpec,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.tonalPill,
    rowCorner: 12.0,
    sliderTrackHeight: 4.0,
    sliderKnobDiameter: 16.0,
    dockTerminology: KitDockTerminology.dash,
    dockMenuHasTail: false,
    dockMenuMinWidth: 186.0,
    dockPreviewStyle: KitDockPreviewStyle.gnome,
    dockPreviewRadius: 14.0,
    dockStackMacStyle: false,
    dockPlateMacGestures: false,
    darkBarPlateRgb: 0x000000,
    wideActiveWorkspaceDot: true,
    workspaceStyle: KitWorkspaceChromeStyle.gnome,
    islandDefaultObsidian: false,
    contextMenuStyle: 'capsule',
    launcherSkin: 'grid',
    desktopIconsPolicy: 'gnome',
    switcherStyle: KitSwitcherStyle.iconBar,
    switcherGroupByApp: true,
    overlaySkin: KitOverlayChromeSkin.adwaita,
    notificationAnchor: KitBannerAnchor.topCenter,
    dockLauncherStyle: KitDockLauncherStyle.appGrid,
    dockWaveMagnification: false,
  ),
  materials: KitMaterials.gnome,
  shadow: 0.6,
  cornerScale: 0.95,
  borderWidth: 1,
  accentMenuRows: false,
  panelGrow: KitSpringTuning(600, 1),
  panelShrink: KitSpringTuning(820, 1),
  beadWidth: 0.9,
  beadHeight: 0.9,
  pressTuning: KitSpringTuning(620, 0.86),
  switchTuning: KitSpringTuning(620, 1),
  entry: KitPanelEntry.zoom,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 22,
    'indicator': 'dot',
    'iconSize': 44,
    'padding': 6,
    'edgeMargin': 6,
    'magnify': false,
  },
);

/// Settings hub blueprint for GNOME: the top bar and Activities overview, the
/// Dash dock, Adwaita appearance, and Quick Settings plus notifications.
const ShellSettingsBlueprint kGnomeSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'Adwaita Dark & Light',
      zhTitle: 'Adwaita 深色与浅色',
      subtitle:
          'Tune Adwaita greys, the #3584e4 blue accent, 12px popovers, and crisp 1px borders.',
      zhSubtitle: '自定义 Adwaita 灰阶、#3584e4 蓝色强调色、12px 弹出层与 1px 描边。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'Top Bar & Overview',
      zhTitle: '顶栏与概览',
      subtitle:
          'Customize the Activities workspace dots, centered clock, system indicators, and the Activities overview.',
      zhSubtitle: '配置活动工作区圆点、居中时钟、系统指示器与活动概览。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dash Dock',
      zhTitle: 'Dash 扩展坞',
      subtitle:
          'Adjust the floating Adwaita Dash, its 22px radius, dot indicators, and launcher trigger.',
      zhSubtitle: '调整悬浮 Adwaita Dash、22px 圆角、圆点指示器与启动器入口。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
    'control_center': ShellSettingsHubOverride(
      title: 'Quick Settings & Notifications',
      zhTitle: '快捷设置与通知',
      subtitle:
          'Configure the Quick Settings toggles, inline submenus, and the dual-pane notifications and calendar popover.',
      zhSubtitle: '配置快捷设置开关、行内子菜单，以及通知与日历双栏弹出层。',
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

/// GNOME Shell Adwaita preset (`id: 'gnome'`): a pure black 32px solid top
/// bar with Activities workspace dots, a centered clock, system indicators,
/// and the floating Dash shown by default.
final ShellPreset kGnomePreset = ShellPreset(
  id: 'gnome',
  label: 'GNOME Adwaita',
  zhLabel: 'GNOME Adwaita 桌面',
  look: 'gnome',
  dockVisible: true,
  settingsBlueprint: kGnomeSettingsBlueprint,
  bar: shellPresetBarWith(<String, Object?>{
    ...kShellPresetSolidStrip,
    'barHeight': 32,
    'cornerRadius': 0,
    'workspaceStyle': 'dots',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.divider', 'dock.launcher'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Complete GNOME Shell Adwaita surface manifest (`id: 'gnome'`) referencing
/// the native 120Hz Flutter atoms registered by
/// `GnomeShellNativeExtension`.
///
/// The top bar is the primary bar; the standard chrome surfaces contribute
/// the floating Dash (`primaryDock`), the omni launcher, and the launchpad,
/// while Quick Settings, the dual-pane notifications and calendar popover, the
/// Activities overview, and the OSD are declared explicitly.
final ShellManifest gnomeShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'gnome',
  name: 'GNOME Adwaita',
  zhName: 'GNOME Adwaita 桌面',
  look: 'gnome',
  fallbackManifestId: 'mac',
  settingsBlueprint: kGnomeSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'gnome',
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
    'paletteSource': 'gnome-adwaita',
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'gnome.topbar',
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
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.topEdge,
        motion: 'subtle',
      ),
      root: const KitModNode(
        id: 'gnome_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.bar',
        atomOptions: <String, Object?>{
          'thickness': 32.0,
          'showActivities': true,
          'showClock': true,
          'showIndicators': true,
        },
      ),
    ),
    ...standardChromeSurfaces(
      'gnome',
      barEnabled: false,
      dockEnabled: true,
      dockEdge: ShellSurfaceEdge.bottom,
      dockThickness: 72,
      dockLengthMode: ShellSurfaceLengthMode.content,
      dockReserveWorkArea: false,
      dockAutoHide: ShellAutoHideMode.smart,
      dockMaterial: ShellSurfaceMaterial.solid,
      dockCornerRadius: 22,
      dockPadding: 4,
    ).where(
      (s) =>
          s.slot != 'primaryBar' &&
          s.slot != 'primaryOsd' &&
          s.slot != 'launchpad' &&
          s.slot != 'omniLauncher',
    ),
    ShellSurfaceSpec(
      id: 'gnome.quick_settings',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 380,
        maxHeight: 700,
        insets: ShellSurfaceInsets(top: 4, right: 6, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'fixedAnchor': true,
      },
      root: const KitModNode(
        id: 'gnome_quick_settings_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.quick_settings',
        atomOptions: <String, Object?>{'initialSection': ''},
      ),
    ),
    ShellSurfaceSpec(
      id: 'gnome.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 640,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 4, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 24,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'fixedAnchor': true,
      },
      root: const KitModNode(
        id: 'gnome_date_menu_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.date_menu',
      ),
    ),
    ShellSurfaceSpec(
      id: 'gnome.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.fullScreen,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 0),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'edgeToEdge': true,
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'gnome_overview_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.overview',
      ),
    ),
    ShellSurfaceSpec(
      id: 'gnome.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.fullScreen,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 0),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'edgeToEdge': true,
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'gnome_omni_overview_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.overview',
      ),
    ),
    ShellSurfaceSpec(
      id: 'gnome.osd',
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
        id: 'gnome_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'gnome.osd',
      ),
    ),
  ],
);
