import 'package:denial_design/kit_chrome_spec.dart'
    show
        KitBannerAnchor,
        KitChromeSpec,
        KitDockLauncherStyle,
        KitOverlayChromeSkin,
        KitSwitcherStyle;
import 'package:denial_design/kit_panel_style.dart' show KitShellArchetype;
import 'package:denial_topbar_ui/src/surface/window_switcher_policy.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('FAIL: $msg');
}

void main() {
  final mac = KitChromeSpec.forArchetype(KitShellArchetype.macos);
  final win = KitChromeSpec.forArchetype(KitShellArchetype.windows);
  final omarchy = KitChromeSpec.forArchetype(KitShellArchetype.omarchy);

  // Preset defaults follow each desktop archetype.
  final macAuto = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    macAuto.style == KitSwitcherStyle.iconBar && macAuto.groupByApp,
    'mac preset defaults to iconBar grouped by app',
  );

  final winAuto = resolveSwitcherPresentation(
    chrome: win,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    winAuto.style == KitSwitcherStyle.thumbnailGrid && !winAuto.groupByApp,
    'windows preset defaults to thumbnailGrid showing all windows',
  );

  final omarchyAuto = resolveSwitcherPresentation(
    chrome: omarchy,
    styleOverride: WindowSwitcherStyleOverride.auto,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    omarchyAuto.style == KitSwitcherStyle.compactList && !omarchyAuto.groupByApp,
    'omarchy preset defaults to compactList showing all windows',
  );

  // User on mac can switch to Win11 cards and auto-group follows Win11 convention.
  final macWin11 = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.thumbnailGrid,
    groupOverride: WindowSwitcherGroupOverride.auto,
  );
  _expect(
    macWin11.style == KitSwitcherStyle.thumbnailGrid && !macWin11.groupByApp,
    'explicit Win11 override defaults grouping off when groupOverride is auto',
  );

  // Explicit group override always wins.
  final macWin11Grouped = resolveSwitcherPresentation(
    chrome: mac,
    styleOverride: WindowSwitcherStyleOverride.thumbnailGrid,
    groupOverride: WindowSwitcherGroupOverride.grouped,
  );
  _expect(
    macWin11Grouped.groupByApp,
    'explicit grouped override enables grouping on Win11 style',
  );

  // Grouping collapses duplicate app windows while preserving MRU order.
  final windows = <({String id, String app})>[
    (id: 'w1', app: 'foot'),
    (id: 'w2', app: 'Foot'),
    (id: 'w3', app: 'firefox'),
    (id: 'w4', app: 'foot'),
  ];
  final grouped = groupSwitcherEntries(
    windows,
    appKeyOf: (w) => normalizeSwitcherAppKey(w.app, w.id),
    groupByApp: true,
  );
  _expect(
    grouped.length == 2 &&
        grouped[0].primary.id == 'w1' &&
        grouped[0].count == 3 &&
        grouped[1].primary.id == 'w3' &&
        grouped[1].count == 1,
    'grouping collapses 3 foot windows into 1 MRU entry + 1 firefox entry',
  );

  final ungrouped = groupSwitcherEntries(
    windows,
    appKeyOf: (w) => normalizeSwitcherAppKey(w.app, w.id),
    groupByApp: false,
  );
  _expect(
    ungrouped.length == 4,
    'ungrouped mode keeps all 4 windows intact',
  );

  // MRU ordering reverses bottom-to-top compositor stacking order and places
  // the currently focused window at index 0 so single-tap Alt+Tab (index 1)
  // always switches to the previous window — even with only 2 open windows!
  final twoWindows = <({int id, String name, bool active})>[
    (id: 57, name: 'StarNote', active: false),
    (id: 31, name: 'Settings', active: true),
  ];
  final mruTwo = orderSwitcherWindowsMru(
    twoWindows,
    idOf: (w) => w.id,
    foregroundId: 31,
    isActiveOf: (w) => w.active,
  );
  _expect(
    mruTwo[0].id == 31 && mruTwo[1].id == 57,
    '2-window MRU puts focused Settings at 0 and StarNote at 1',
  );

  final threeWindows = <({int id, String name, bool active})>[
    (id: 31, name: 'Settings', active: false),
    (id: 51, name: 'Alacritty', active: false),
    (id: 52, name: 'Luciole', active: true),
  ];
  final mruThree = orderSwitcherWindowsMru(
    threeWindows,
    idOf: (w) => w.id,
    foregroundId: 52,
    isActiveOf: (w) => w.active,
  );
  _expect(
    mruThree[0].id == 52 && mruThree[1].id == 51 && mruThree[2].id == 31,
    '3-window MRU puts focused Luciole at 0, previous Alacritty at 1, oldest Settings at 2',
  );

  // Foreground window in middle still gets promoted to index 0.
  final mruMid = orderSwitcherWindowsMru(
    threeWindows,
    idOf: (w) => w.id,
    foregroundId: 51,
  );
  _expect(
    mruMid[0].id == 51 && mruMid[1].id == 52 && mruMid[2].id == 31,
    'explicit foregroundId is promoted to index 0 while preserving remaining MRU order',
  );

  // Parse aliases cleanly.
  _expect(
    WindowSwitcherStyleOverride.parse('win11') ==
            WindowSwitcherStyleOverride.thumbnailGrid &&
        WindowSwitcherStyleOverride.parse('macos') ==
            WindowSwitcherStyleOverride.iconBar &&
        WindowSwitcherGroupOverride.parse('all') ==
            WindowSwitcherGroupOverride.allWindows,
    'override enum parsers handle aliases',
  );

  // Modifier key release detection covers both Left/Right Alt and Super/Meta.
  _expect(
    isSwitcherCommitModifierPhysicalKey(kSwitcherPhysicalAltLeft) &&
        isSwitcherCommitModifierPhysicalKey(kSwitcherPhysicalAltRight) &&
        isSwitcherCommitModifierPhysicalKey(kSwitcherPhysicalMetaLeft) &&
        isSwitcherCommitModifierPhysicalKey(kSwitcherPhysicalMetaRight) &&
        !isSwitcherCommitModifierPhysicalKey(0x0007002b), // Tab
    'commit modifier detection matches Alt and Super physical HID keys only',
  );

  // Preview aspect ratio preserves real window proportions within safe clamps.
  _expect(
    (computeSwitcherPreviewAspectRatio(null, null) - 1.6).abs() < 0.001 &&
        (computeSwitcherPreviewAspectRatio(1920, 1080) - (16 / 9)).abs() <
            0.01 &&
        (computeSwitcherPreviewAspectRatio(400, 1200) - 0.65).abs() < 0.001 &&
        (computeSwitcherPreviewAspectRatio(3440, 800) - 2.15).abs() < 0.001,
    'window preview aspect ratio clamps portrait and ultrawide ratios cleanly',
  );

  final portraitW = computeSwitcherThumbnailWidth(
    aspectRatio: 0.7,
    previewHeight: 132,
  );
  final wideW = computeSwitcherThumbnailWidth(
    aspectRatio: 1.8,
    previewHeight: 132,
  );
  _expect(
    portraitW >= 112 && wideW > portraitW + 80 && wideW <= 264,
    'thumbnail card width scales proportionally with window aspect ratio',
  );

  // App label prefers desktop entry name, then humanized appId, then title.
  _expect(
    resolveSwitcherAppLabel(
          appName: 'Firefox',
          windowTitle: 'Issue #123 - GitHub',
          appId: 'org.mozilla.firefox',
        ) ==
        'Firefox',
    'prefers localized desktop application name over raw window title',
  );
  _expect(
    resolveSwitcherAppLabel(
          appName: null,
          windowTitle: 'user@host: ~',
          appId: 'com.mitchellh.ghostty',
        ) ==
        'Ghostty',
    'humanizes reverse-DNS appId when desktop entry is missing',
  );

  // KitChromeSpec per-desktop overlay skins, banner anchors, and dock controls.
  final gnome = KitChromeSpec.forArchetype(KitShellArchetype.gnome);
  final plasma = KitChromeSpec.forArchetype(KitShellArchetype.plasma);
  final cosmic = KitChromeSpec.forArchetype(KitShellArchetype.cosmic);
  _expect(
    mac.overlaySkin == KitOverlayChromeSkin.liquidGlass &&
        mac.notificationAnchor == KitBannerAnchor.topRight &&
        mac.dockLauncherStyle == KitDockLauncherStyle.launchpad &&
        mac.dockWaveMagnification == true,
    'mac chrome spec keeps Liquid Glass, topRight banners, Launchpad, and wave magnify',
  );
  _expect(
    win.overlaySkin == KitOverlayChromeSkin.fluent &&
        win.notificationAnchor == KitBannerAnchor.bottomRight &&
        win.dockLauncherStyle == KitDockLauncherStyle.startMenu &&
        !win.dockWaveMagnification,
    'windows chrome spec uses Fluent skin, bottomRight banners, Start menu, no wave magnify',
  );
  _expect(
    plasma.overlaySkin == KitOverlayChromeSkin.breeze &&
        plasma.notificationAnchor == KitBannerAnchor.bottomRight &&
        !plasma.dockWaveMagnification,
    'plasma chrome spec uses Breeze skin and bottomRight banners',
  );
  _expect(
    gnome.overlaySkin == KitOverlayChromeSkin.adwaita &&
        gnome.notificationAnchor == KitBannerAnchor.topCenter &&
        gnome.dockLauncherStyle == KitDockLauncherStyle.appGrid &&
        !gnome.dockWaveMagnification,
    'gnome chrome spec uses Adwaita skin, topCenter banners, Show Apps, no wave magnify',
  );
  _expect(
    cosmic.overlaySkin == KitOverlayChromeSkin.cosmic &&
        cosmic.dockLauncherStyle == KitDockLauncherStyle.cosmicDrawer &&
        !cosmic.dockWaveMagnification,
    'cosmic chrome spec uses COSMIC skin, App Library, no wave magnify',
  );
  _expect(
    omarchy.overlaySkin == KitOverlayChromeSkin.omarchy &&
        omarchy.notificationAnchor == KitBannerAnchor.topRight &&
        !omarchy.dockWaveMagnification,
    'omarchy chrome spec uses sharp Omarchy skin and topRight banners',
  );

  // JSON round-trip preserves all new KitChromeSpec fields.
  final rtGnome = KitChromeSpec.fromJson(gnome.toJson());
  _expect(
    rtGnome != null &&
        rtGnome.overlaySkin == KitOverlayChromeSkin.adwaita &&
        rtGnome.notificationAnchor == KitBannerAnchor.topCenter &&
        rtGnome.dockLauncherStyle == KitDockLauncherStyle.appGrid &&
        rtGnome.dockWaveMagnification == false,
    'KitChromeSpec JSON round-trip preserves overlaySkin, notificationAnchor, and dock flags',
  );

  print('window_switcher_policy_test: PASS');
}
