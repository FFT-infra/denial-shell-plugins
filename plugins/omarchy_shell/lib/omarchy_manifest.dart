/// Pure-Dart look, window frame, preset, settings blueprint, and surface
/// manifest definitions for the standalone `omarchy_shell` native desktop
/// pack.
///
/// Every structural token is verified against upstream Omarchy
/// (`refs/topbar-refs/omarchy`):
/// - `default/themed/shell.toml.tpl` (`[bar] size-horizontal = 26`,
///   `background-alpha = 1.0`, `[font] base-size = 12`, `[controls]`
///   normal/hover/selected/pressed/selection fill alphas 0.04/0.08/0.18/
///   0.22/0.35, normal border 1 at alpha 0.4, hover border 1 at alpha 0.25,
///   `[popups] background-alpha = 1.0` with a 2px border)
/// - `shell/Commons/Style.qml` (`fontFamily = "monospace"`,
///   `cornerRadius`, `spacing.md = 6`, `spacing.xl = 10`,
///   `spacing.panelPadding = 18`, `spacing.popupPadding = 14`)
/// - `config/omarchy/shell.json` (`bar.layout` order, clock `dddd HH:mm`)
/// - `shell/Ui/PopupCard.qml` (zero-radius card, 2px border, 0.97 grow)
/// - `shell/plugins/osd/Osd.qml` (`pad = 16`, `gap = 16`, `barWidth = 142`,
///   `anchors.bottomMargin = 67`, empty input region)
///
/// This library has no Flutter or `dart:ui` import so it runs under plain
/// `dart` and can be unit tested without a Flutter host.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

/// Omarchy window frame spec: crisp 0px tiling frame with a 2px accent stroke
/// on the active window and a square title bar.
const KitWindowFrameSpec kOmarchyWindowFrameSpec = KitWindowFrameSpec.omarchy;

/// Omarchy look (`id: 'omarchy'`).
///
/// Tokyo Night is the default palette (`#1a1b26` background, `#a9b1d6`
/// foreground, `#7aa2f7` accent) and the Light appearance resolves Tokyo
/// Night Day through the same palette table. Corners are square, borders are
/// 2px hairlines, panels are opaque with no shadow, and the type is
/// JetBrains Mono at the upstream 12px base.
const KitLook kOmarchyLook = KitLook(
  id: 'omarchy',
  label: 'Omarchy',
  appearance: KitAppearance.system,
  palette: KitPalette.tokyoNight,
  accentSource: KitAccentSource.palette,
  fontFamily: 'JetBrainsMono',
  fontPackage: 'denial_flutter_sdk',
  fontScale: 0.93,
  scaleCorners: false,
  cornerScale: 0,
  borderWidth: 2,
  borderTone: KitBorderTone.hairline,
  opaque: true,
  surfaceMode: KitSurfaceMode.solid,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.omarchy,
  windowFrame: kOmarchyWindowFrameSpec,
  materials: KitMaterials.omarchy,
  shadow: 0,
  accentMenuRows: false,
  entry: KitPanelEntry.zoom,
  beadWidth: 0.97,
  beadHeight: 0.97,
  panelGrow: KitSpringTuning(760, 1),
  panelShrink: KitSpringTuning(1100, 1),
  pressTuning: KitSpringTuning(900, 1),
  switchTuning: KitSpringTuning(900, 1),
  pace: 1.25,
  dockKin: 'terminal',
  dock: <String, Object?>{
    'radius': 0,
    'indicator': 'none',
    'iconSize': 40,
    'magnify': false,
    'opacity': 1.0,
  },
);

/// Settings hub blueprint for Omarchy: square terminal settings chrome, the
/// sharp Waybar strip, and a Dock that stays hidden by default.
const ShellSettingsBlueprint kOmarchySettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'appearance': ShellSettingsHubOverride(
      title: 'Omarchy Themes',
      zhTitle: 'Omarchy 主题',
      subtitle:
          'Switch between the ten official Omarchy themes and tune the Tokyo Night surface tones.',
      zhSubtitle: '在十套官方 Omarchy 主题间切换，并调整 Tokyo Night 表面色阶。',
      preferredTab: 'material',
    ),
    'bar': ShellSettingsHubOverride(
      title: 'Omarchy Waybar Strip',
      zhTitle: 'Omarchy 状态栏',
      subtitle:
          'Configure the sharp 26px strip, numbered workspaces, centered clock, and telemetry readouts.',
      zhSubtitle: '配置 26px 锐利状态栏、数字工作区、居中时钟与系统遥测读数。',
      hiddenTabs: <String>['island'],
      preferredTab: 'layout',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Dock',
      zhTitle: '程序坞',
      subtitle:
          'Dock is hidden by default so Omarchy keeps the full tiling canvas.',
      zhSubtitle: '默认隐藏程序坞，以保留 Omarchy 完整平铺画布。',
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

/// Omarchy preset (`id: 'omarchy'`, look `'omarchy'`): opaque edge-to-edge
/// 26px strip, numbered workspaces, `EEEE HH:mm` clock, and a hidden Dock.
final ShellPreset kOmarchyPreset = ShellPreset(
  id: 'omarchy',
  label: 'Omarchy',
  zhLabel: 'Omarchy 极简平铺',
  look: 'omarchy',
  dockVisible: false,
  settingsBlueprint: kOmarchySettingsBlueprint,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'strip',
    'cap': 'square',
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'barHeight': 26,
    'endInset': 8,
    'contentPadding': 8,
    'cornerRadius': 0,
    'partPill': 'none',
    'clockCustomFormat': 'EEEE HH:mm',
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'terminal',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock', 'indicators'],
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

/// Complete Omarchy surface manifest (`id: 'omarchy'`) referencing the native
/// 120Hz Flutter atoms registered by `OmarchyShellNativeExtension`.
final ShellManifest omarchyShellManifest = ShellManifest(
  schemaVersion: kSupportedShellManifestSchemaVersion,
  minEngineVersion: '0.6.14',
  id: 'omarchy',
  name: 'Omarchy Shell',
  zhName: 'Omarchy 极简平铺',
  look: 'omarchy',
  fallbackManifestId: 'mac',
  settingsBlueprint: kOmarchySettingsBlueprint,
  capabilities: ShellManifestCapabilities.nonMacDefaults,
  desktopIconsPolicy: const DesktopIconsPresetPolicy(
    presetId: 'omarchy',
    defaultEnabled: false,
    defaultFlow: DesktopIconsFlow.topLeftVertical,
    defaultSize: DesktopIconsSizePreset.medium,
    visualStyle: DesktopIconsVisualStyle.omarchyMono,
    defaultShowHome: false,
    defaultShowTrash: false,
    defaultShowVolumes: false,
    defaultUseStacks: false,
    defaultAutoArrange: true,
    defaultSnapToGrid: true,
    macKeybindings: false,
    gridGapX: 8,
    gridGapY: 8,
    edgePadding: 12,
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
      id: 'omarchy.topbar',
      slot: 'primaryBar',
      role: ShellSurfaceRole.bar,
      enabled: true,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      placement: const ShellSurfacePlacementSpec.edge(
        edge: ShellSurfaceEdge.top,
        order: 0,
        thickness: 28,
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
        id: 'omarchy_bar_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.bar',
        atomOptions: <String, Object?>{
          'thickness': 28.0,
          'stripHeight': 26.0,
          'endInset': 8.0,
          'contentPadding': 8.0,
          'clockShowSeconds': false,
          'clockShowDate': true,
          'leftWidgets': <String>['menu', 'workspaces', 'focusedWindow'],
          'centerWidgets': <String>['clock'],
          'rightWidgets': <String>[
            'telemetry',
            'network',
            'audio',
            'battery',
            'tray',
            'system',
          ],
        },
      ),
    ),
    ...standardChromeSurfaces(
      'omarchy',
      barMaterial: ShellSurfaceMaterial.solid,
      barRadius: 0,
      dockEnabled: false,
      dockMaterial: ShellSurfaceMaterial.solid,
      dockCornerRadius: 0,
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
      id: 'omarchy.control_center',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topTrailing,
        width: 360,
        maxHeight: 680,
        insets: ShellSurfaceInsets(top: 33, right: 5, bottom: 5, left: 5),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      subpages: standardShellSubpages('omarchy'),
      root: const KitModNode(
        id: 'omarchy_cc_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.control_center',
      ),
    ),
    ShellSurfaceSpec(
      id: 'omarchy.notifications',
      slot: 'notificationPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.topCenter,
        width: 380,
        maxHeight: 560,
        insets: ShellSurfaceInsets(top: 33, right: 12, bottom: 12, left: 12),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{'exclusiveGroup': 'primary'},
      root: const KitModNode(
        id: 'omarchy_notifications_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.notifications',
      ),
    ),
    ShellSurfaceSpec(
      id: 'omarchy.launcher',
      slot: 'launcherPanel',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.center,
        width: 560,
        maxHeight: 520,
        insets: ShellSurfaceInsets(top: 24, right: 24, bottom: 24, left: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'omarchy_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.menu',
      ),
    ),
    ShellSurfaceSpec(
      id: 'omarchy.omni_launcher',
      slot: 'omniLauncher',
      role: ShellSurfaceRole.panel,
      layer: ShellSurfaceLayerSpec.overlay,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
      placement: const ShellSurfacePlacementSpec.anchor(
        anchor: ShellSurfaceAnchor.center,
        width: 560,
        maxHeight: 520,
        insets: ShellSurfaceInsets(top: 24, right: 24, bottom: 24, left: 24),
      ),
      lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
      chrome: const ShellSurfaceChromeSpec(
        material: ShellSurfaceMaterial.frameless,
        cornerRadius: 0,
        padding: 0,
        edgeAttachment: ShellEdgeAttachment.none,
        motion: 'subtle',
      ),
      config: const <String, Object?>{
        'fixedAnchor': true,
        'disableEditContextMenu': true,
      },
      root: const KitModNode(
        id: 'omarchy_omni_launcher_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.menu',
      ),
    ),
    ShellSurfaceSpec(
      id: 'omarchy.osd',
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
        id: 'omarchy_osd_root',
        kind: KitModNodeKind.atom,
        atomId: 'omarchy.osd',
      ),
    ),
  ],
);
