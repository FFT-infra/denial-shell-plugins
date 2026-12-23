/// Pure-Dart, JSON-serializable chrome and interaction token table replacing
/// scattered `KitShellArchetype` UI branching across `denial_design`,
/// `denial_dock_ui`, and `denial_topbar_ui`.
///
/// Built-in looks and external desktop packs (`look.json -> "chrome"`) both
/// configure shell chrome exclusively through [KitChromeSpec].
library;

import 'kit_panel_style.dart' show KitShellArchetype;

/// Terminology family used in Dock / Taskbar / Panel menus and labels.
enum KitDockTerminology {
  dock,
  taskbar,
  panel,
  dash;

  static KitDockTerminology parse(
    Object? raw, {
    KitDockTerminology fallback = KitDockTerminology.dock,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Visual layout family for Dock / Taskbar live window preview cards.
enum KitDockPreviewStyle {
  macos,
  windows,
  plasma,
  gnome;

  static KitDockPreviewStyle parse(
    Object? raw, {
    KitDockPreviewStyle fallback = KitDockPreviewStyle.macos,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Visual layout family for the global Alt-Tab / Cmd-Tab window switcher.
enum KitSwitcherStyle {
  iconBar,
  thumbnailGrid,
  compactList;

  static KitSwitcherStyle parse(
    Object? raw, {
    KitSwitcherStyle fallback = KitSwitcherStyle.thumbnailGrid,
  }) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'icon_bar' || norm == 'iconbar' || norm == 'macos') {
        return KitSwitcherStyle.iconBar;
      }
      if (norm == 'thumbnail_grid' ||
          norm == 'thumbnailgrid' ||
          norm == 'win11' ||
          norm == 'windows') {
        return KitSwitcherStyle.thumbnailGrid;
      }
      if (norm == 'compact_list' || norm == 'compactlist' || norm == 'list') {
        return KitSwitcherStyle.compactList;
      }
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Workspace indicator chrome variant on bars.
enum KitWorkspaceChromeStyle {
  standard,
  gnome,
  cosmic,
  tilingPill,
  omarchy;

  static KitWorkspaceChromeStyle parse(
    Object? raw, {
    KitWorkspaceChromeStyle fallback = KitWorkspaceChromeStyle.standard,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Visual skin family for transient system overlays (Window Switcher,
/// Notification Banners, IME Switch HUD).
enum KitOverlayChromeSkin {
  liquidGlass,
  fluent,
  adwaita,
  breeze,
  omarchy,
  cosmic,
  frosted;

  static KitOverlayChromeSkin parse(
    Object? raw, {
    KitOverlayChromeSkin fallback = KitOverlayChromeSkin.liquidGlass,
  }) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final item in values) {
        if (item.name.toLowerCase() == norm) return item;
      }
      if (norm == 'liquid_glass' || norm == 'macos' || norm == 'mac') {
        return KitOverlayChromeSkin.liquidGlass;
      }
      if (norm == 'windows' || norm == 'win11') {
        return KitOverlayChromeSkin.fluent;
      }
      if (norm == 'gnome') return KitOverlayChromeSkin.adwaita;
      if (norm == 'plasma' || norm == 'kde') return KitOverlayChromeSkin.breeze;
    }
    return fallback;
  }
}

/// Screen anchor used by the shared desktop notification banner host.
enum KitBannerAnchor {
  topRight,
  bottomRight,
  topCenter;

  static KitBannerAnchor parse(
    Object? raw, {
    KitBannerAnchor fallback = KitBannerAnchor.topRight,
  }) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final item in values) {
        if (item.name.toLowerCase() == norm) return item;
      }
      if (norm == 'top_right') return KitBannerAnchor.topRight;
      if (norm == 'bottom_right') return KitBannerAnchor.bottomRight;
      if (norm == 'top_center') return KitBannerAnchor.topCenter;
    }
    return fallback;
  }
}

/// Semantic launcher button identity on a Dock / Dash / Taskbar surface.
enum KitDockLauncherStyle {
  launchpad,
  startMenu,
  appGrid,
  cosmicDrawer,
  launcher;

  static KitDockLauncherStyle parse(
    Object? raw, {
    KitDockLauncherStyle fallback = KitDockLauncherStyle.launcher,
  }) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final item in values) {
        if (item.name.toLowerCase() == norm) return item;
      }
      if (norm == 'start_menu' || norm == 'start') {
        return KitDockLauncherStyle.startMenu;
      }
      if (norm == 'app_grid' || norm == 'gnome') {
        return KitDockLauncherStyle.appGrid;
      }
      if (norm == 'cosmic_drawer' || norm == 'cosmic') {
        return KitDockLauncherStyle.cosmicDrawer;
      }
    }
    return fallback;
  }
}

/// Settings window visual style token (`macos`, `fluent`, `tonalPill`, `omarchy`).
enum KitSettingsSkin {
  macos,
  fluent,
  tonalPill,
  omarchy;

  static KitSettingsSkin parse(
    Object? raw, {
    KitSettingsSkin fallback = KitSettingsSkin.macos,
  }) {
    if (raw is String) {
      // Backwards compatibility with persisted settings using the old name.
      if (raw == 'dux') return KitSettingsSkin.tonalPill;
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Pure-Dart chrome specification resolved from [KitLook.chrome] or derived
/// cleanly from [KitShellArchetype] for legacy looks.
class KitChromeSpec {
  const KitChromeSpec({
    this.settingsSkin = KitSettingsSkin.macos,
    this.squareCorners = false,
    this.sharpHeader = false,
    this.tintedTitles = false,
    this.m3Surface = false,
    this.macDarkHover = false,
    this.macFloatingCapable = false,
    this.discCorner,
    this.rowCorner = 12.0,
    this.rowPressScale = 0.985,
    this.sliderTrackHeight = 6.0,
    this.sliderKnobDiameter = 14.0,
    this.sliderAccentKnob = false,
    this.sliderAccentRing = false,
    this.sliderDenialCapsule = false,
    this.sliderMacGlassHold = true,
    this.dockTerminology = KitDockTerminology.dock,
    this.dockMenuHasTail = true,
    this.dockMenuMinWidth = 156.0,
    this.dockPreviewStyle = KitDockPreviewStyle.macos,
    this.dockPreviewRadius = 14.0,
    this.dockPreviewCloseDangerRed = false,
    this.dockPreviewCloseRadius = 3.0,
    this.dockStackMacStyle = true,
    this.dockPlateMacGestures = true,
    this.dockWindowsTaskbarLayout = false,
    this.dockHoverLabelCompact = false,
    this.darkBarPlateRgb,
    this.wideActiveWorkspaceDot = false,
    this.workspaceStyle = KitWorkspaceChromeStyle.standard,
    this.hyprpanelStatusCell = false,
    this.cosmicSystemMenuPill = false,
    this.windowsStatusCluster = false,
    this.macHudLayout = false,
    this.islandMacMotion = false,
    this.islandDefaultObsidian = true,
    this.usesSystemGlassByDefault = false,
    this.contextMenuStyle = 'desktop',
    this.launcherSkin = 'spotlight',
    this.desktopIconsPolicy = 'mac',
    this.desktopIconCornerRadius,
    this.barFontSize,
    this.barMenuCompact = false,
    this.popoverWidth,
    this.popoverPadding,
    this.switchWideCapsule = false,
    this.switcherStyle = KitSwitcherStyle.thumbnailGrid,
    this.switcherGroupByApp = false,
    this.overlaySkin = KitOverlayChromeSkin.liquidGlass,
    this.notificationAnchor = KitBannerAnchor.topRight,
    this.dockLauncherStyle = KitDockLauncherStyle.launcher,
    this.dockWaveMagnification = false,
    this.macWidgetGrid = false,
    this.spotlightSoftSelection = false,
  });

  final KitSettingsSkin settingsSkin;
  final bool squareCorners;
  final bool sharpHeader;
  final bool tintedTitles;
  final bool m3Surface;
  final bool macDarkHover;
  final bool macFloatingCapable;
  final double? discCorner;
  final double rowCorner;
  final double rowPressScale;

  final double sliderTrackHeight;
  final double sliderKnobDiameter;
  final bool sliderAccentKnob;
  final bool sliderAccentRing;
  final bool sliderDenialCapsule;
  final bool sliderMacGlassHold;

  final KitDockTerminology dockTerminology;
  final bool dockMenuHasTail;
  final double dockMenuMinWidth;
  final KitDockPreviewStyle dockPreviewStyle;
  final double dockPreviewRadius;
  final bool dockPreviewCloseDangerRed;
  final double dockPreviewCloseRadius;
  final bool dockStackMacStyle;
  final bool dockPlateMacGestures;
  final bool dockWindowsTaskbarLayout;
  final bool dockHoverLabelCompact;

  final int? darkBarPlateRgb;
  final bool wideActiveWorkspaceDot;
  final KitWorkspaceChromeStyle workspaceStyle;
  final bool hyprpanelStatusCell;
  final bool cosmicSystemMenuPill;
  final bool windowsStatusCluster;
  final bool macHudLayout;
  final bool islandMacMotion;
  final bool islandDefaultObsidian;
  final bool usesSystemGlassByDefault;
  final String contextMenuStyle;
  final String launcherSkin;
  final String desktopIconsPolicy;
  final double? desktopIconCornerRadius;
  final double? barFontSize;
  final bool barMenuCompact;
  final double? popoverWidth;
  final double? popoverPadding;
  final bool switchWideCapsule;
  final KitSwitcherStyle switcherStyle;
  final bool switcherGroupByApp;
  bool get switcherIconBar => switcherStyle == KitSwitcherStyle.iconBar;
  final KitOverlayChromeSkin overlaySkin;
  final KitBannerAnchor notificationAnchor;
  final KitDockLauncherStyle dockLauncherStyle;
  final bool dockWaveMagnification;
  final bool macWidgetGrid;
  final bool spotlightSoftSelection;

  /// Canonical pure-data chrome table for each legacy [KitShellArchetype].
  static KitChromeSpec forArchetype(KitShellArchetype arch) => switch (arch) {
    KitShellArchetype.macos => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.macos,
      macDarkHover: true,
      macFloatingCapable: true,
      rowCorner: 12.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: true,
      dockMenuMinWidth: 156.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 14.0,
      dockStackMacStyle: true,
      dockPlateMacGestures: true,
      macHudLayout: true,
      islandMacMotion: true,
      islandDefaultObsidian: true,
      barFontSize: 13.0,
      barMenuCompact: true,
      popoverWidth: 308.0,
      popoverPadding: 14.0,
      switchWideCapsule: true,
      switcherStyle: KitSwitcherStyle.iconBar,
      switcherGroupByApp: true,
      overlaySkin: KitOverlayChromeSkin.liquidGlass,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launchpad,
      dockWaveMagnification: true,
      macWidgetGrid: true,
      spotlightSoftSelection: true,
    ),
    KitShellArchetype.denial => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.macos,
      rowCorner: 12.0,
      sliderDenialCapsule: true,
      sliderMacGlassHold: false,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: true,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 14.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      islandDefaultObsidian: true,
      usesSystemGlassByDefault: true,
      overlaySkin: KitOverlayChromeSkin.liquidGlass,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launchpad,
      dockWaveMagnification: true,
    ),
    KitShellArchetype.windows => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.fluent,
      discCorner: 6.0,
      rowCorner: 6.0,
      dockTerminology: KitDockTerminology.taskbar,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.windows,
      dockPreviewRadius: 8.0,
      dockPreviewCloseDangerRed: true,
      dockPreviewCloseRadius: 4.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      dockWindowsTaskbarLayout: true,
      dockHoverLabelCompact: true,
      windowsStatusCluster: true,
      islandDefaultObsidian: false,
      contextMenuStyle: 'taskbar',
      launcherSkin: 'fluent',
      desktopIconsPolicy: 'taskbar',
      desktopIconCornerRadius: 8.0,
      overlaySkin: KitOverlayChromeSkin.fluent,
      notificationAnchor: KitBannerAnchor.bottomRight,
      dockLauncherStyle: KitDockLauncherStyle.startMenu,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.plasma => const KitChromeSpec(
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
    KitShellArchetype.omarchy => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.omarchy,
      squareCorners: true,
      sharpHeader: true,
      discCorner: 0.0,
      rowCorner: 0.0,
      rowPressScale: 1.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 0.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      workspaceStyle: KitWorkspaceChromeStyle.omarchy,
      islandDefaultObsidian: false,
      contextMenuStyle: 'omarchy',
      launcherSkin: 'terminal',
      desktopIconsPolicy: 'omarchy',
      desktopIconCornerRadius: 2.0,
      switcherStyle: KitSwitcherStyle.compactList,
      overlaySkin: KitOverlayChromeSkin.omarchy,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launcher,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.gnome => const KitChromeSpec(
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
      desktopIconsPolicy: 'capsule',
      switcherStyle: KitSwitcherStyle.iconBar,
      switcherGroupByApp: true,
      overlaySkin: KitOverlayChromeSkin.adwaita,
      notificationAnchor: KitBannerAnchor.topCenter,
      dockLauncherStyle: KitDockLauncherStyle.appGrid,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.cosmic => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.tonalPill,
      discCorner: 6.0,
      rowCorner: 8.0,
      sliderTrackHeight: 4.0,
      sliderKnobDiameter: 14.0,
      sliderAccentKnob: true,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      switcherStyle: KitSwitcherStyle.iconBar,
      switcherGroupByApp: true,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 12.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      workspaceStyle: KitWorkspaceChromeStyle.cosmic,
      cosmicSystemMenuPill: true,
      islandDefaultObsidian: false,
      contextMenuStyle: 'capsule',
      launcherSkin: 'grid',
      desktopIconsPolicy: 'capsule',
      overlaySkin: KitOverlayChromeSkin.cosmic,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.cosmicDrawer,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.hyprpanel => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.tonalPill,
      tintedTitles: true,
      discCorner: 7.0,
      rowCorner: 6.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 12.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      darkBarPlateRgb: 0x11111b,
      hyprpanelStatusCell: true,
      islandDefaultObsidian: false,
      contextMenuStyle: 'capsule',
      launcherSkin: 'terminal',
      desktopIconsPolicy: 'capsule',
      overlaySkin: KitOverlayChromeSkin.frosted,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launcher,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.material ||
    KitShellArchetype.caelestia ||
    KitShellArchetype.axshell => KitChromeSpec(
      settingsSkin: KitSettingsSkin.tonalPill,
      m3Surface: true,
      discCorner: arch == KitShellArchetype.axshell ? null : 11.0,
      rowCorner: 14.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 14.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      darkBarPlateRgb: arch == KitShellArchetype.axshell ? 0x000000 : null,
      workspaceStyle:
          arch == KitShellArchetype.caelestia ||
              arch == KitShellArchetype.axshell
          ? KitWorkspaceChromeStyle.tilingPill
          : KitWorkspaceChromeStyle.standard,
      islandDefaultObsidian: false,
      contextMenuStyle: arch == KitShellArchetype.material
          ? 'material'
          : 'capsule',
      launcherSkin: arch == KitShellArchetype.axshell ? 'spotlight' : 'bento',
      desktopIconsPolicy: arch == KitShellArchetype.material
          ? 'material'
          : 'capsule',
      desktopIconCornerRadius: arch == KitShellArchetype.material ? 16.0 : null,
      overlaySkin: KitOverlayChromeSkin.frosted,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launcher,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.noctalia ||
    KitShellArchetype.clavis ||
    KitShellArchetype.dms => KitChromeSpec(
      settingsSkin: KitSettingsSkin.tonalPill,
      rowCorner: 12.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: false,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 14.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      islandDefaultObsidian: false,
      contextMenuStyle: arch == KitShellArchetype.dms ? 'material' : 'capsule',
      launcherSkin: arch == KitShellArchetype.clavis ? 'terminal' : 'bento',
      desktopIconsPolicy: arch == KitShellArchetype.dms
          ? 'material'
          : 'capsule',
      desktopIconCornerRadius: arch == KitShellArchetype.dms ? 16.0 : null,
      overlaySkin: KitOverlayChromeSkin.frosted,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launcher,
      dockWaveMagnification: false,
    ),
    KitShellArchetype.cutefish => const KitChromeSpec(
      settingsSkin: KitSettingsSkin.macos,
      rowCorner: 12.0,
      dockTerminology: KitDockTerminology.dock,
      dockMenuHasTail: true,
      dockMenuMinWidth: 186.0,
      dockPreviewStyle: KitDockPreviewStyle.macos,
      dockPreviewRadius: 14.0,
      dockStackMacStyle: false,
      dockPlateMacGestures: false,
      islandDefaultObsidian: false,
      contextMenuStyle: 'desktop',
      launcherSkin: 'grid',
      desktopIconsPolicy: 'mac',
      overlaySkin: KitOverlayChromeSkin.frosted,
      notificationAnchor: KitBannerAnchor.topRight,
      dockLauncherStyle: KitDockLauncherStyle.launcher,
      dockWaveMagnification: true,
    ),
  };

  Map<String, Object?> toJson() => <String, Object?>{
    'settingsSkin': settingsSkin.name,
    'squareCorners': squareCorners,
    'sharpHeader': sharpHeader,
    'tintedTitles': tintedTitles,
    'm3Surface': m3Surface,
    'macDarkHover': macDarkHover,
    'macFloatingCapable': macFloatingCapable,
    'discCorner': discCorner,
    'rowCorner': rowCorner,
    'rowPressScale': rowPressScale,
    'sliderTrackHeight': sliderTrackHeight,
    'sliderKnobDiameter': sliderKnobDiameter,
    'sliderAccentKnob': sliderAccentKnob,
    'sliderAccentRing': sliderAccentRing,
    'sliderDenialCapsule': sliderDenialCapsule,
    'sliderMacGlassHold': sliderMacGlassHold,
    'dockTerminology': dockTerminology.name,
    'dockMenuHasTail': dockMenuHasTail,
    'dockMenuMinWidth': dockMenuMinWidth,
    'dockPreviewStyle': dockPreviewStyle.name,
    'dockPreviewRadius': dockPreviewRadius,
    'dockPreviewCloseDangerRed': dockPreviewCloseDangerRed,
    'dockPreviewCloseRadius': dockPreviewCloseRadius,
    'dockStackMacStyle': dockStackMacStyle,
    'dockPlateMacGestures': dockPlateMacGestures,
    'dockWindowsTaskbarLayout': dockWindowsTaskbarLayout,
    'dockHoverLabelCompact': dockHoverLabelCompact,
    'darkBarPlateRgb': darkBarPlateRgb,
    'wideActiveWorkspaceDot': wideActiveWorkspaceDot,
    'workspaceStyle': workspaceStyle.name,
    'hyprpanelStatusCell': hyprpanelStatusCell,
    'cosmicSystemMenuPill': cosmicSystemMenuPill,
    'windowsStatusCluster': windowsStatusCluster,
    'macHudLayout': macHudLayout,
    'islandMacMotion': islandMacMotion,
    'islandDefaultObsidian': islandDefaultObsidian,
    'usesSystemGlassByDefault': usesSystemGlassByDefault,
    'contextMenuStyle': contextMenuStyle,
    'launcherSkin': launcherSkin,
    'desktopIconsPolicy': desktopIconsPolicy,
    'desktopIconCornerRadius': desktopIconCornerRadius,
    'barFontSize': barFontSize,
    'barMenuCompact': barMenuCompact,
    'popoverWidth': popoverWidth,
    'popoverPadding': popoverPadding,
    'switchWideCapsule': switchWideCapsule,
    'switcherStyle': switcherStyle.name,
    'switcherGroupByApp': switcherGroupByApp,
    'switcherIconBar': switcherIconBar,
    'overlaySkin': overlaySkin.name,
    'notificationAnchor': notificationAnchor.name,
    'dockLauncherStyle': dockLauncherStyle.name,
    'dockWaveMagnification': dockWaveMagnification,
    'macWidgetGrid': macWidgetGrid,
    'spotlightSoftSelection': spotlightSoftSelection,
  };

  static KitChromeSpec? fromJson(
    Object? raw, {
    KitChromeSpec? fallback,
  }) {
    if (raw is! Map) return fallback;
    final b = fallback ?? const KitChromeSpec();
    bool bVal(String k, bool d) => raw[k] is bool ? raw[k] as bool : d;
    double dVal(String k, double min, double max, double d) =>
        raw[k] is num && (raw[k] as num).isFinite
        ? (raw[k] as num).toDouble().clamp(min, max).toDouble()
        : d;
    return KitChromeSpec(
      settingsSkin: KitSettingsSkin.parse(
        raw['settingsSkin'],
        fallback: b.settingsSkin,
      ),
      squareCorners: bVal('squareCorners', b.squareCorners),
      sharpHeader: bVal('sharpHeader', b.sharpHeader),
      tintedTitles: bVal('tintedTitles', b.tintedTitles),
      m3Surface: bVal('m3Surface', b.m3Surface),
      macDarkHover: bVal('macDarkHover', b.macDarkHover),
      macFloatingCapable: bVal('macFloatingCapable', b.macFloatingCapable),
      discCorner: raw.containsKey('discCorner')
          ? (raw['discCorner'] is num
                ? (raw['discCorner'] as num).toDouble().clamp(0.0, 32.0)
                : null)
          : b.discCorner,
      rowCorner: dVal('rowCorner', 0.0, 32.0, b.rowCorner),
      rowPressScale: dVal('rowPressScale', 0.9, 1.0, b.rowPressScale),
      sliderTrackHeight: dVal('sliderTrackHeight', 2.0, 20.0, b.sliderTrackHeight),
      sliderKnobDiameter: dVal('sliderKnobDiameter', 8.0, 28.0, b.sliderKnobDiameter),
      sliderAccentKnob: bVal('sliderAccentKnob', b.sliderAccentKnob),
      sliderAccentRing: bVal('sliderAccentRing', b.sliderAccentRing),
      sliderDenialCapsule: bVal('sliderDenialCapsule', b.sliderDenialCapsule),
      sliderMacGlassHold: bVal('sliderMacGlassHold', b.sliderMacGlassHold),
      dockTerminology: KitDockTerminology.parse(
        raw['dockTerminology'],
        fallback: b.dockTerminology,
      ),
      dockMenuHasTail: bVal('dockMenuHasTail', b.dockMenuHasTail),
      dockMenuMinWidth: dVal('dockMenuMinWidth', 120.0, 320.0, b.dockMenuMinWidth),
      dockPreviewStyle: KitDockPreviewStyle.parse(
        raw['dockPreviewStyle'],
        fallback: b.dockPreviewStyle,
      ),
      dockPreviewRadius: dVal('dockPreviewRadius', 0.0, 32.0, b.dockPreviewRadius),
      dockPreviewCloseDangerRed: bVal(
        'dockPreviewCloseDangerRed',
        b.dockPreviewCloseDangerRed,
      ),
      dockPreviewCloseRadius: dVal(
        'dockPreviewCloseRadius',
        0.0,
        16.0,
        b.dockPreviewCloseRadius,
      ),
      dockStackMacStyle: bVal('dockStackMacStyle', b.dockStackMacStyle),
      dockPlateMacGestures: bVal('dockPlateMacGestures', b.dockPlateMacGestures),
      dockWindowsTaskbarLayout: bVal(
        'dockWindowsTaskbarLayout',
        b.dockWindowsTaskbarLayout,
      ),
      dockHoverLabelCompact: bVal(
        'dockHoverLabelCompact',
        b.dockHoverLabelCompact,
      ),
      darkBarPlateRgb: raw.containsKey('darkBarPlateRgb')
          ? (raw['darkBarPlateRgb'] is num
                ? (raw['darkBarPlateRgb'] as num).toInt() & 0x00FFFFFF
                : null)
          : b.darkBarPlateRgb,
      wideActiveWorkspaceDot: bVal(
        'wideActiveWorkspaceDot',
        b.wideActiveWorkspaceDot,
      ),
      workspaceStyle: KitWorkspaceChromeStyle.parse(
        raw['workspaceStyle'],
        fallback: b.workspaceStyle,
      ),
      hyprpanelStatusCell: bVal('hyprpanelStatusCell', b.hyprpanelStatusCell),
      cosmicSystemMenuPill: bVal('cosmicSystemMenuPill', b.cosmicSystemMenuPill),
      windowsStatusCluster: bVal('windowsStatusCluster', b.windowsStatusCluster),
      macHudLayout: bVal('macHudLayout', b.macHudLayout),
      islandMacMotion: bVal('islandMacMotion', b.islandMacMotion),
      islandDefaultObsidian: bVal('islandDefaultObsidian', b.islandDefaultObsidian),
      usesSystemGlassByDefault: bVal(
        'usesSystemGlassByDefault',
        b.usesSystemGlassByDefault,
      ),
      contextMenuStyle:
          raw['contextMenuStyle'] is String &&
                  (raw['contextMenuStyle'] as String).trim().isNotEmpty
              ? (raw['contextMenuStyle'] as String).trim().toLowerCase()
              : b.contextMenuStyle,
      launcherSkin:
          raw['launcherSkin'] is String &&
                  (raw['launcherSkin'] as String).trim().isNotEmpty
              ? (raw['launcherSkin'] as String).trim().toLowerCase()
              : b.launcherSkin,
      desktopIconsPolicy:
          raw['desktopIconsPolicy'] is String &&
                  (raw['desktopIconsPolicy'] as String).trim().isNotEmpty
              ? (raw['desktopIconsPolicy'] as String).trim().toLowerCase()
              : b.desktopIconsPolicy,
      desktopIconCornerRadius: raw.containsKey('desktopIconCornerRadius')
          ? (raw['desktopIconCornerRadius'] is num &&
                    (raw['desktopIconCornerRadius'] as num).isFinite
                ? (raw['desktopIconCornerRadius'] as num)
                      .toDouble()
                      .clamp(0.0, 48.0)
                : null)
          : b.desktopIconCornerRadius,
      barFontSize: raw.containsKey('barFontSize')
          ? (raw['barFontSize'] is num &&
                    (raw['barFontSize'] as num).isFinite
                ? (raw['barFontSize'] as num).toDouble().clamp(11.0, 20.0)
                : null)
          : b.barFontSize,
      barMenuCompact: bVal('barMenuCompact', b.barMenuCompact),
      popoverWidth: raw.containsKey('popoverWidth')
          ? (raw['popoverWidth'] is num &&
                    (raw['popoverWidth'] as num).isFinite
                ? (raw['popoverWidth'] as num).toDouble().clamp(240.0, 440.0)
                : null)
          : b.popoverWidth,
      popoverPadding: raw.containsKey('popoverPadding')
          ? (raw['popoverPadding'] is num &&
                    (raw['popoverPadding'] as num).isFinite
                ? (raw['popoverPadding'] as num).toDouble().clamp(6.0, 24.0)
                : null)
          : b.popoverPadding,
      switchWideCapsule: bVal('switchWideCapsule', b.switchWideCapsule),
      switcherStyle: raw.containsKey('switcherStyle')
          ? KitSwitcherStyle.parse(
              raw['switcherStyle'],
              fallback: b.switcherStyle,
            )
          : (raw['switcherIconBar'] is bool
                ? ((raw['switcherIconBar'] as bool)
                      ? KitSwitcherStyle.iconBar
                      : KitSwitcherStyle.thumbnailGrid)
                : b.switcherStyle),
      switcherGroupByApp: bVal('switcherGroupByApp', b.switcherGroupByApp),
      overlaySkin: KitOverlayChromeSkin.parse(
        raw['overlaySkin'],
        fallback: b.overlaySkin,
      ),
      notificationAnchor: KitBannerAnchor.parse(
        raw['notificationAnchor'],
        fallback: b.notificationAnchor,
      ),
      dockLauncherStyle: KitDockLauncherStyle.parse(
        raw['dockLauncherStyle'],
        fallback: b.dockLauncherStyle,
      ),
      dockWaveMagnification: bVal(
        'dockWaveMagnification',
        b.dockWaveMagnification,
      ),
      macWidgetGrid: bVal('macWidgetGrid', b.macWidgetGrid),
      spotlightSoftSelection: bVal(
        'spotlightSoftSelection',
        b.spotlightSoftSelection,
      ),
    );
  }
}
