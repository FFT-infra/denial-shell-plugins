/// Looks made after other desktop shells, as data.
///
/// Each one is this shell's own components set to resemble what the named
/// project draws by default: its colours, its corners, its materials and the
/// way its panels come on. Nothing of those projects is used here, neither
/// code nor artwork, and none of these is a port: the labels say "style".
/// What a look cannot reproduce is written above it.
///
/// The arrangement of the bar and the dock that goes with each look is the
/// preset of the same id in `shell_preset.dart`.
library;

import 'kit_look.dart';
import 'kit_material.dart';
import 'kit_palette.dart';

/// Noctalia frosted floating-capsule look: deep midnight translucent glass
/// with wallpaper-extracted accents, smooth rounded pods, and crisp focus rings.
const KitLook _noctalia = KitLook(
  id: 'noctalia',
  label: 'Noctalia style',
  palette: KitPalette.midnight,
  accentSource: KitAccentSource.wallpaper,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.floating,
  archetype: KitShellArchetype.noctalia,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.noctalia,
  shadow: 0.55,
  cornerScale: 0.9,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(560, 0.92),
  beadWidth: 0.9,
  beadHeight: 0.9,
  entry: KitPanelEntry.zoom,
  switchTuning: KitSpringTuning(620, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'dot',
    'iconSize': 48,
    'opacity': 0.80,
    'magnify': false,
  },
);

/// Niri Pills look: dark frosted independent pill islands, pastel-green active
/// workspace pill (`#A6E3A1`), telemetry readouts, and yellow-to-cyan gradient
/// focus border (`KitWindowFrameSpec.niri`).
const KitLook _niri = KitLook(
  id: 'niri',
  label: 'Niri Pills style',
  appearance: KitAppearance.dark,
  palette: KitPalette.catppuccin,
  accentSource: KitAccentSource.fixed,
  accentRgb: 0xFFA6E3A1,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.floating,
  archetype: KitShellArchetype.noctalia,
  windowFrame: KitWindowFrameSpec.niri,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.dux,
    tintedTitles: true,
    m3Surface: true,
    rowCorner: 14.0,
    dockTerminology: KitDockTerminology.dock,
    dockPreviewStyle: KitDockPreviewStyle.macos,
    dockPreviewRadius: 14.0,
    wideActiveWorkspaceDot: true,
    workspaceStyle: KitWorkspaceChromeStyle.tilingPill,
    darkBarPlateRgb: 0x161922,
    contextMenuStyle: 'capsule',
    launcherSkin: 'noctalia',
    desktopIconsPolicy: 'capsule',
  ),
  materials: KitMaterials.dms,
  shadow: 0.55,
  cornerScale: 0.95,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(540, 0.88),
  panelShrink: KitSpringTuning(760, 1),
  pressTuning: KitSpringTuning(580, 0.78),
  switchTuning: KitSpringTuning(600, 0.88),
  entry: KitPanelEntry.zoom,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'pill',
    'iconSize': 42,
    'opacity': 0.82,
    'magnify': false,
  },
);

/// Material 3 desktop look:
/// tones with the baseline purple, large corners, filled accent rows, lively
/// springs.
const KitLook _material = KitLook(
  id: 'material',
  label: 'Material style',
  palette: KitPalette.material,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.material,
  windowFrame: KitWindowFrameSpec.materialTonal,
  materials: KitMaterials.material,
  shadow: 0.7,
  cornerScale: 1.35,
  borderWidth: 0,
  accentMenuRows: true,
  liquid: true,
  panelGrow: KitSpringTuning(480, 0.78),
  panelShrink: KitSpringTuning(760, 1),
  pressTuning: KitSpringTuning(560, 0.7),
  switchTuning: KitSpringTuning(520, 0.75),
  beadWidth: 0.86,
  beadHeight: 0.86,
  entry: KitPanelEntry.zoom,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 16,
    'indicator': 'pill',
    'iconSize': 42,
    'gap': 8,
    'padding': 8,
    'edgeMargin': 8,
    'magnify': false,
  },
);

/// HyprPanel default look: Catppuccin Mocha
/// dark, flat and solid, heavier type, panels that fade in.
const KitLook _hyprpanel = KitLook(
  id: 'hyprpanel',
  label: 'HyprPanel style',
  palette: KitPalette.catppuccin,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.hyprpanel,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.hyprpanel,
  shadow: 0.3,
  cornerScale: 0.6,
  weightShift: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(700, 1),
  entry: KitPanelEntry.fade,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{'radius': 12, 'indicator': 'line', 'magnify': false},
);

/// Caelestia dark preset look:
/// minimal rounded fused bar and drawer in Material-tinted deep plum-rose dark.
const KitLook _caelestia = KitLook(
  id: 'caelestia',
  label: 'Caelestia style',
  palette: KitPalette.caelestia,
  accentSource: KitAccentSource.wallpaper,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.attached,
  archetype: KitShellArchetype.caelestia,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.caelestia,
  shadow: 0.45,
  cornerScale: 1.1,
  borderWidth: 1,
  accentMenuRows: true,
  liquid: true,
  panelGrow: KitSpringTuning(520, 0.84),
  panelShrink: KitSpringTuning(780, 1),
  pressTuning: KitSpringTuning(580, 0.76),
  switchTuning: KitSpringTuning(560, 0.82),
  beadWidth: 0.9,
  beadHeight: 0.9,
  entry: KitPanelEntry.slide,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 18,
    'indicator': 'pill',
    'iconSize': 44,
    'magnify': false,
  },
);

/// Ax-Shell default look: dark
/// solid pills coloured from the wallpaper + black top-edge notch, round
/// corners, panels that slide out with an overshoot.
const KitLook _axShell = KitLook(
  id: 'axshell',
  label: 'Ambxst style',
  palette: KitPalette.graphite,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.attached,
  archetype: KitShellArchetype.axshell,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.axshell,
  shadow: 0.5,
  cornerScale: 1.15,
  borderWidth: 0,
  panelGrow: KitSpringTuning(620, 0.68),
  panelShrink: KitSpringTuning(900, 1),
  pressTuning: KitSpringTuning(620, 0.7),
  entry: KitPanelEntry.slide,
  pace: 0.9,
  dockKin: 'soft',
  dock: <String, Object?>{'radius': 18, 'indicator': 'dot'},
);

/// After KDE Plasma's default panel: Breeze greys and blue, translucent
/// and blurred, small corners, a hairline around every surface, panels
/// that slide out of the panel.
const KitLook _plasma = KitLook(
  id: 'plasma',
  label: 'Plasma style',
  palette: KitPalette.breeze,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.plasma,
  windowFrame: KitWindowFrameSpec.breeze,
  materials: KitMaterials.plasma,
  shadow: 0.7,
  cornerScale: 0.55,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(640, 1),
  entry: KitPanelEntry.slide,
  pace: 0.85,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 14,
    'indicator': 'line',
    'iconSize': 38,
    'magnify': false,
    'opacity': 0.82,
    'edgeMargin': 8,
    'defloatOnTouch': true,
  },
);

/// After GNOME Shell's default (`gnome-shell`): always-dark Adwaita shell
/// chrome (pure black top bar, dark rounded popovers and dash) even when
/// desktop apps run in light mode.
const KitLook _gnome = KitLook(
  id: 'gnome',
  label: 'GNOME style',
  palette: KitPalette.adwaita,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  opaque: true,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.gnome,
  windowFrame: KitWindowFrameSpec.adwaita,
  materials: KitMaterials.gnome,
  shadow: 0.6,
  cornerScale: 0.95,
  borderWidth: 0,
  accentMenuRows: false,
  panelGrow: KitSpringTuning(600, 1),
  beadWidth: 0.9,
  beadHeight: 0.9,
  entry: KitPanelEntry.zoom,
  switchTuning: KitSpringTuning(620, 1),
  dockKin: 'soft',
  dock: <String, Object?>{'radius': 22, 'indicator': 'dot', 'magnify': false},
);

/// After the Windows 11 taskbar: Fluent greys and blue, translucent and
/// blurred, 8 px corners, a hairline, flyouts that slide up, a short
/// underline under a running application.
const KitLook _windows = KitLook(
  id: 'windows',
  label: 'Windows 11 style',
  palette: KitPalette.fluent,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.windows,
  windowFrame: KitWindowFrameSpec.windows,
  materials: KitMaterials.windows,
  shadow: 0.8,
  cornerScale: 0.55,
  panelGrow: KitSpringTuning(600, 1),
  entry: KitPanelEntry.slide,
  pace: 0.85,
  switchTuning: KitSpringTuning(700, 1),
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 0,
    'indicator': 'line',
    'iconSize': 30,
    'padding': 9,
    'gap': 4,
    'magnify': false,
    'opacity': 0.85,
    'highlight': true,
  },
);

/// After COSMIC's default: frosted charcoal with signature cyan-teal Active
/// Hint window borders, 10px corners, and crisp fade-in applets.
const KitLook _cosmic = KitLook(
  id: 'cosmic',
  label: 'COSMIC style',
  palette: KitPalette.slate,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.anchored,
  archetype: KitShellArchetype.cosmic,
  windowFrame: KitWindowFrameSpec.cosmic,
  materials: KitMaterials.cosmic,
  shadow: 0.4,
  cornerScale: 0.55,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(680, 1),
  entry: KitPanelEntry.fade,
  switchTuning: KitSpringTuning(700, 1),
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

/// After Cutefish OS: clean translucent top bar and rounded floating dock,
/// blue accent, soft rounded geometry and zoom panels.
const KitLook _cutefish = KitLook(
  id: 'cutefish',
  label: 'Cutefish style',
  palette: KitPalette.cutefish,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.glass,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.cutefish,
  windowFrame: KitWindowFrameSpec.macos,
  materials: KitMaterials.cutefish,
  shadow: 0.75,
  cornerScale: 0.85,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(560, 1),
  entry: KitPanelEntry.zoom,
  switchTuning: KitSpringTuning(640, 1),
  dockKin: 'mac',
  dock: <String, Object?>{
    'radius': 18,
    'indicator': 'dot',
    'iconSize': 44,
    'magnify': false,
    'opacity': 0.44,
  },
);

/// Clavis Quickshell look: translucent wallpaper-clean bar with slate-indigo
/// Material tonal cards and attached/side popovers.
const KitLook _clavis = KitLook(
  id: 'clavis',
  label: 'Clavis style',
  palette: KitPalette.clavis,
  accentSource: KitAccentSource.palette,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.framed,
  archetype: KitShellArchetype.clavis,
  windowFrame: KitWindowFrameSpec.capsule,
  materials: KitMaterials.clavis,
  shadow: 0.55,
  cornerScale: 0.85,
  borderWidth: 1,
  accentMenuRows: true,
  panelGrow: KitSpringTuning(560, 0.88),
  panelShrink: KitSpringTuning(780, 1),
  pressTuning: KitSpringTuning(600, 0.78),
  switchTuning: KitSpringTuning(600, 0.86),
  entry: KitPanelEntry.slide,
  dockKin: 'soft',
  dock: <String, Object?>{
    'radius': 14,
    'indicator': 'pill',
    'iconSize': 42,
    'magnify': false,
    'opacity': 0.84,
  },
);

/// Dux Shell (DankMaterialShell) look: dark translucent frosted pill surfaces,
/// pastel-green workspace accent (`#A6E3A1`), and signature yellow-to-cyan
/// gradient focus border (`KitWindowFrameSpec.niri`).
const KitLook _dms = KitLook(
  id: 'dms',
  label: 'Dux Shell',
  appearance: KitAppearance.dark,
  palette: KitPalette.catppuccin,
  accentSource: KitAccentSource.fixed,
  accentRgb: 0xFFA6E3A1,
  scaleCorners: false,
  surfaceMode: KitSurfaceMode.blur,
  panelStyle: KitPanelStyle.floating,
  archetype: KitShellArchetype.dms,
  windowFrame: KitWindowFrameSpec.niri,
  chrome: KitChromeSpec(
    settingsSkin: KitSettingsSkin.dux,
    tintedTitles: true,
    m3Surface: true,
    rowCorner: 14.0,
    dockTerminology: KitDockTerminology.dock,
    dockPreviewStyle: KitDockPreviewStyle.macos,
    dockPreviewRadius: 14.0,
    wideActiveWorkspaceDot: true,
    workspaceStyle: KitWorkspaceChromeStyle.tilingPill,
    darkBarPlateRgb: 0x141820,
    contextMenuStyle: 'capsule',
    launcherSkin: 'material',
    desktopIconsPolicy: 'material',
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

const List<KitLook> kitReferenceLooks = <KitLook>[
  _clavis,
  _dms,
  _noctalia,
  _niri,
  _material,
  _hyprpanel,
  _caelestia,
  _axShell,
  _plasma,
  _gnome,
  _windows,
  _cosmic,
  _cutefish,
];
