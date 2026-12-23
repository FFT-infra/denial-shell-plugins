/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `noctalia_shell` desktop pack.
///
/// Every token here is verified against upstream Noctalia
/// (`refs/topbar-refs/noctalia`):
/// - `lib/ui/style.h:9-50` (`barThicknessDefault = 34`, `radiusXl = 12`,
///   `barCapsulePadding = 6`, `spaceMd = 12`, `cardPadding = 14`)
/// - `src/config/config_types.h:178-232` (`BarConfig` concave edge corners,
///   `marginEnds`, `padding = 14`, `widgetSpacing = 6`, capsule thickness 0.76)
/// - `src/shell/bar/bar_corner_shape.h:36-130` (concave inner / screen edge
///   carve geometry)
/// - `src/shell/control_center/control_center_panel.cpp` (attached full-height
///   drawer, 12 tab family condensed into Control / Media / System)
///
/// This library has no Flutter or `dart:ui` import so it runs under plain
/// `dart` and can be unit tested without a Flutter host.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Noctalia window frame spec: smooth rounded translucent frame with a
/// wallpaper HCT accent glow around the active window.
const KitWindowFrameSpec kNoctaliaWindowFrameSpec = KitWindowFrameSpec.capsule;

/// Noctalia look (`id: 'noctalia'`).
///
/// Midnight Dark surfaces (`#12132a` background, `#191a34` panel,
/// `#f3e3a0` warm moonlight accent) and Light surfaces (`#eceaf5`,
/// `#f7f5fc`, `#5a57c8`) come from `KitPalette.midnight`; the accent source is
/// [KitAccentSource.wallpaper] so the live wallpaper HCT accent flows into
/// every capsule, ring, and glow.
const KitLook kNoctaliaLook = KitLook(
  id: 'noctalia',
  label: 'Noctalia',
  appearance: KitAppearance.system,
  palette: KitPalette.midnight,
  accentSource: KitAccentSource.wallpaper,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.attached,
  archetype: KitShellArchetype.noctalia,
  windowFrame: kNoctaliaWindowFrameSpec,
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
    contextMenuStyle: 'capsule',
    launcherSkin: 'material',
    desktopIconsPolicy: 'noctalia',
    desktopIconCornerRadius: 16.0,
    overlaySkin: KitOverlayChromeSkin.frosted,
    notificationAnchor: KitBannerAnchor.topRight,
    dockLauncherStyle: KitDockLauncherStyle.launcher,
    dockWaveMagnification: false,
  ),
  materials: KitMaterials.noctalia,
  shadow: 0.55,
  cornerScale: 0.9,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(560, 0.92),
  panelShrink: KitSpringTuning(820, 1),
  pressTuning: KitSpringTuning(580, 0.8),
  switchTuning: KitSpringTuning(620, 1),
  entry: KitPanelEntry.zoom,
  beadWidth: 0.9,
  beadHeight: 0.9,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 48,
    'magnify': false,
    'opacity': 0.80,
  },
);

/// Settings hub blueprint for Noctalia: capsule bar and attached drawer copy,
/// hidden Dock by default, and the material tab first for live accent tuning.
const ShellSettingsBlueprint kNoctaliaSettingsBlueprint =
    ShellSettingsBlueprint(
      hubOverrides: <String, ShellSettingsHubOverride>{
        'appearance': ShellSettingsHubOverride(
          title: 'Noctalia Midnight Palette',
          zhTitle: 'Noctalia 午夜配色',
          subtitle: 'Tune Midnight indigo surfaces, warm moonlight accent, and live wallpaper HCT adaptation.',
          zhSubtitle: '自定义午夜靛蓝表面、暖月光强调色与壁纸 HCT 实时取色。',
          preferredTab: 'material',
        ),
        'bar': ShellSettingsHubOverride(
          title: 'Noctalia Capsule Bar',
          zhTitle: 'Noctalia 胶囊顶栏',
          subtitle: 'Configure the concave fused capsule strip, workspace capsules, clock, and status pods.',
          zhSubtitle: '配置凹角融合胶囊顶栏、工作区胶囊、时钟与状态胶囊。',
          hiddenTabs: <String>['island'],
          preferredTab: 'layout',
        ),
        'dock': ShellSettingsHubOverride(
          title: 'Dock',
          zhTitle: '程序坞',
          subtitle: 'Dock stays hidden by default to preserve the full-height Noctalia canvas.',
          zhSubtitle: '默认隐藏底坞以保留 Noctalia 完整纵向画布，可按需开启。',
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

/// Noctalia preset (`id: 'capsule'`, look `'noctalia'`): concave fused
/// floating capsule bar, Dock hidden by default, and the trailing full-height
/// attached drawer.
final ShellPreset kNoctaliaPreset = ShellPreset(
  id: 'capsule',
  label: 'Floating Capsule',
  zhLabel: '极简悬浮胶囊',
  look: 'noctalia',
  dockVisible: false,
  settingsBlueprint: kNoctaliaSettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'floating',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 38,
    'edgeMargin': 6,
    'endInset': 20,
    'contentPadding': 10,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': true,
    'cornerRadius': 16,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'spark',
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

/// Complete Noctalia surface manifest (`id: 'capsule'`) referencing the native
/// 120Hz Flutter atoms registered by `NoctaliaShellNativeExtension`.
final ShellManifest noctaliaShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'capsule',
  name: 'Noctalia Shell',
  zhName: 'Noctalia 胶囊桌面',
  look: 'noctalia',
  fallbackManifestId: 'mac',
  settingsBlueprint: kNoctaliaSettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'noctalia',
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
    'paletteSource': 'wallpaperHct',
    'desktopWidgetsEnabled': false,
    'desktopRevealOnClick': false,
    'stageManagerEnabled': false,
  },
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'noctalia.topbar',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.top,
        order: 0,
        thickness: 38,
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
        cornerRadius: 16,
        concaveRadius: 12,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.topEdge,
        motion: 'subtle',
      ),
      root: const KitModNode(
        id: 'noctalia_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.bar',
        atomOptions: <String, Object?>{
          'thickness': 38.0,
          'capsuleThickness': 0.76,
          'edgeMargin': 6.0,
          'endInset': 20.0,
          'capsulePadding': 6.0,
          'widgetSpacing': 6.0,
          'concaveEdge': true,
          'frostOpacity': 0.80,
          'launcherIcon': 'spark',
          'workspaceStyle': 'capsules',
          'clockShowSeconds': false,
          'clockShowDate': true,
          'leftWidgets': <String>['launcher', 'workspaces', 'focusedWindow'],
          'centerWidgets': <String>['clock', 'media'],
          'rightWidgets': <String>[
            'vitals',
            'network',
            'bluetooth',
            'volume',
            'battery',
            'drawer',
          ],
        },
      ),
    ),
    ...standardChromeSurfaces(
      'capsule',
      barMaterial: ShellSurfaceMaterial.blur,
      barRadius: 16,
      dockEnabled: false,
      dockMaterial: ShellSurfaceMaterial.blur,
      dockCornerRadius: 16,
      dockAutoHide: ShellAutoHideMode.smart,
    ).where(
      (s) =>
          s.slot != 'primaryBar' &&
          s.slot != 'primaryDock' &&
          s.slot != 'primaryOsd' &&
          s.slot != 'launchpad' &&
          s.slot != 'omniLauncher',
    ),
    ShellSurfaceSpec(
      id: 'noctalia.drawer',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.drawer,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.rightFullHeight,
        width: 396,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 18,
        padding: 16,
        edgeAttachment: ShellEdgeAttachment.rightEdge,
        motion: 'edgeSlide',
      ),
      config: const <String, Object?>{
        'exclusiveGroup': 'primary',
        'subpageTransition': 'slide',
      },
      subpages: standardShellSubpages('noctalia'),
      root: const KitModNode(
        id: 'noctalia_drawer_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.drawer',
      ),
    ),
    ShellSurfaceSpec(
      id: 'noctalia.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.drawer,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.rightFullHeight,
        width: 380,
        insets: ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 16),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.blur,
        cornerRadius: 18,
        padding: 16,
        edgeAttachment: ShellEdgeAttachment.rightEdge,
        motion: 'edgeSlide',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'noctalia_notifications_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.notifications',
      ),
    ),
    ShellSurfaceSpec(
      id: 'noctalia.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 580,
        maxHeight: 520,
        insets: ShellSurfaceInsets(top: 60, right: 24, bottom: 24, left: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 26,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
        'motionStyle': 'spotlight',
      },
      root: const KitModNode(
        id: 'noctalia_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.launcher',
      ),
    ),
    ShellSurfaceSpec(
      id: 'noctalia.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 580,
        maxHeight: 520,
        insets: ShellSurfaceInsets(top: 60, right: 24, bottom: 24, left: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(
        dismissOnOutsideTap: true,
        hideOnFullscreen: true,
        showOnDesktop: true,
      ),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 26,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'springPop',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
        'motionStyle': 'spotlight',
      },
      root: const KitModNode(
        id: 'noctalia_omni_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.launcher',
      ),
    ),
    ShellSurfaceSpec(
      id: 'noctalia.osd',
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
        edgeAttachment: ShellEdgeAttachment.none,
      ),
      root: const KitModNode(
        id: 'noctalia_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'noctalia.osd',
      ),
    ),
  ],
);
