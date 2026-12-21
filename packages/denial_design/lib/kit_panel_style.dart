/// Panel layout archetypes, control visual variants, and widget card styling
/// shared across presets.
///
/// Pure Dart (no Flutter import) so preset/style serialization and tests run
/// directly under `dart`.
library;

/// How Control Centre and shell flyout panels are framed and positioned.
enum KitPanelStyle {
  /// Independent floating glass modules with no outer slab (macOS 26 Tahoe).
  floating,

  /// Single framed panel slab housing the full grid (Denial / Plasma / Cutefish).
  framed,

  /// Compact quick-settings flyout anchored to the trigger (GNOME / Win11 / Omarchy / COSMIC).
  anchored,

  /// Edge-fused / concave-attached drawer panel (Noctalia / Ax-Shell / Caelestia).
  attached;

  static KitPanelStyle? tryParse(Object? value) {
    if (value is! String) return null;
    for (final style in values) {
      if (style.name == value) return style;
    }
    return null;
  }
}

/// Visual card treatment for Notification Centre / desktop widgets.
enum KitWidgetStyle {
  /// Unified translucent glass cards following the active [KitSurfaceMode].
  glass,

  /// Distinct per-widget signature colour/artwork plates (paper calendar, night clock).
  color;

  static KitWidgetStyle? tryParse(Object? value) {
    if (value is! String) return null;
    for (final style in values) {
      if (style.name == value) return style;
    }
    return null;
  }
}

/// Native switch geometry variant selected declaratively by [KitShellArchetype].
enum KitSwitchVariant {
  /// 36×18 0-radius bordered track with square knob (Omarchy).
  omarchy,

  /// 40×20 outlined pill track with accent fill when on (Windows 11 Fluent).
  fluent,

  /// 40×20 subtle pill track with accent fill and onAccent knob (COSMIC).
  cosmic,

  /// 44×24 outlined M3 track with growing dot -> circle thumb (Material / Caelestia).
  material3,

  /// 46×26 full capsule track with sliding pill/circle knob (macOS / Denial / GNOME / others).
  capsule,
}

/// Native slider geometry variant selected declaratively by [KitShellArchetype].
enum KitSliderVariant {
  /// 4px thin foreground rail + 12px circular knob (Omarchy).
  omarchy,

  /// 4px rounded rail + 18px circular ring thumb with inner accent dot (Windows 11).
  fluent,

  /// 8px pill track + 4px vertical handle separated by clean gap (Material / Caelestia).
  m3Expressive,

  /// 14px thick pill track + 4px tall haloed vertical handle (Ax-Shell).
  axExpressive,

  /// Clean 4–6px thin track + circular thumb (GNOME / Plasma / HyprPanel / Noctalia / COSMIC / Cutefish).
  thinTrack,

  /// macOS 26 Tahoe / Denial capsule + Liquid Glass lens slider.
  capsuleGlass,
}

/// Launcher icon family shown on the Dock when matching an OS archetype.
enum KitDockLauncherIcon { denial, windows, plasma, gnome, cutefish, cosmic }

/// Notification Centre presentation layout (explicitly overrideable per look).
enum KitNcLayout {
  floatingColumn('Floating column'),
  framedPanel('Framed panel'),
  dualPane('Dual pane'),
  bottomCard('Bottom card'),
  sideDrawer('Side drawer');

  const KitNcLayout(this.label);
  final String label;

  static KitNcLayout? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// Optional explicit Dynamic Island surface treatment override.
enum KitIslandSkinMode {
  /// Hardware obsidian black cutout with white ink in both light and dark modes.
  obsidian('Obsidian'),

  /// Theme-matched panel surface using active foreground ink.
  surface('Surface'),

  /// Accent-tinted obsidian pill with luminous accent rim.
  tinted('Tinted');

  const KitIslandSkinMode(this.label);
  final String label;

  static KitIslandSkinMode? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// Optional explicit Control Centre horizontal placement override.
enum KitCcPlacement {
  /// Pin to the trailing screen edge (or under trigger when away from edge).
  trailing('Trailing'),

  /// Always center directly beneath the Control Centre trigger.
  trigger('Under trigger'),

  /// Drop centered from the top/bottom scene midline (notch-style).
  centered('Centered');

  const KitCcPlacement(this.label);
  final String label;

  static KitCcPlacement? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// Optional explicit Notification Centre placement override.
enum KitNcPlacement {
  /// Pin to the trailing screen edge.
  trailing('Trailing'),

  /// Anchor directly beneath the clock/date trigger.
  clock('Under clock'),

  /// Center horizontally beneath the bar.
  centered('Centered'),

  /// Full-height trailing side drawer.
  sideDrawer('Side drawer');

  const KitNcPlacement(this.label);
  final String label;

  static KitNcPlacement? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// Shell-wide Control Centre, Notification Centre, and popover layout archetype.
enum KitShellArchetype {
  denial,
  macos,
  cutefish,
  gnome,
  windows,
  plasma,
  material,
  noctalia,
  hyprpanel,
  caelestia,
  axshell,
  omarchy,
  cosmic,
  clavis,
  dms;

  static KitShellArchetype? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }

  /// Human-readable display label (English; localized via `kitTr` where needed).
  String get label => switch (this) {
    denial => 'Denial',
    macos => 'macOS',
    cutefish => 'Cutefish',
    gnome => 'GNOME',
    windows => 'Windows 11',
    plasma => 'KDE Plasma',
    material => 'Material',
    noctalia => 'Noctalia',
    hyprpanel => 'HyprPanel',
    caelestia => 'Caelestia',
    axshell => 'Ambxst',
    omarchy => 'Omarchy',
    cosmic => 'COSMIC',
    clavis => 'Clavis',
    dms => 'DMS',
  };

  /// Canonical native switch geometry for this archetype.
  KitSwitchVariant get switchVariant => switch (this) {
    omarchy => KitSwitchVariant.omarchy,
    windows => KitSwitchVariant.fluent,
    cosmic => KitSwitchVariant.cosmic,
    material || caelestia || clavis => KitSwitchVariant.material3,
    _ => KitSwitchVariant.capsule,
  };

  /// Canonical native slider geometry for this archetype.
  KitSliderVariant get sliderVariant => switch (this) {
    omarchy => KitSliderVariant.omarchy,
    windows => KitSliderVariant.fluent,
    material || caelestia || clavis => KitSliderVariant.m3Expressive,
    axshell => KitSliderVariant.axExpressive,
    gnome ||
    plasma ||
    hyprpanel ||
    noctalia ||
    cosmic ||
    cutefish => KitSliderVariant.thinTrack,
    denial || macos || dms => KitSliderVariant.capsuleGlass,
  };

  /// Optional dark-mode top bar plate RGB override (used only in dark mode so
  /// light mode still follows the light theme surface cleanly).
  int? get darkBarPlateRgb => switch (this) {
    gnome || axshell => 0x000000,
    hyprpanel => 0x11111b,
    _ => null,
  };

  /// Launcher glyph family for the Dock's app-drawer button.
  KitDockLauncherIcon get dockLauncherIcon => switch (this) {
    windows => KitDockLauncherIcon.windows,
    plasma => KitDockLauncherIcon.plasma,
    gnome => KitDockLauncherIcon.gnome,
    cutefish => KitDockLauncherIcon.cutefish,
    cosmic => KitDockLauncherIcon.cosmic,
    _ => KitDockLauncherIcon.denial,
  };

  /// Whether Dock context menus prefer flat hairline chrome over glass elevation.
  bool get flatDockMenu =>
      this == omarchy || this == windows || this == plasma || this == cosmic;

  /// Whether Dock context menus draw a small directional pointer tail.
  bool get dockMenuHasTail =>
      this == macos || this == denial || this == cutefish;

  /// Whether Control Centre needs periodic CPU/RAM telemetry polling.
  bool get ccNeedsStatsTimer =>
      this == hyprpanel ||
      this == caelestia ||
      this == axshell ||
      this == clavis ||
      this == dms;

  /// Whether Control Centre fetches weather summary data.
  bool get ccNeedsWeather =>
      this == hyprpanel ||
      this == caelestia ||
      this == noctalia ||
      this == axshell ||
      this == clavis ||
      this == dms;

  /// Whether Control Centre renders a desktop-specific archetype view instead
  /// of the default macOS / Denial Control Centre grid.
  bool get usesCustomControlCenter => this != macos && this != denial;

  /// Whether Control Centre uses frameless independent floating glass tiles.
  bool usesFloatingControlCenter(KitPanelStyle panelStyle) =>
      !usesCustomControlCenter && panelStyle == KitPanelStyle.floating;

  /// Whether an anchored Control Centre aligns directly beneath its trigger
  /// rather than pinning to the trailing screen edge.
  bool anchorsControlCenterAtTrigger(KitPanelStyle panelStyle) =>
      panelStyle == KitPanelStyle.anchored && this != windows;

  /// Whether Control Centre drops centred from the screen's top edge (e.g.
  /// top-edge centre notch drawer).
  bool get centersControlCenter => this == axshell;

  /// Canonical Control Centre panel width in logical pixels.
  double get controlCenterWidth => switch (this) {
    caelestia => 480,
    cutefish => 440,
    noctalia => 436,
    axshell => 430,
    dms => 436,
    plasma => 400,
    clavis => 388,
    material => 384,
    hyprpanel => 372,
    gnome => 368,
    windows => 360,
    omarchy || cosmic => 320,
    denial || macos => 304,
  };

  /// Whether Notification Centre opens as an anchored framed panel rather than
  /// a right-edge sliding column of floating cards.
  bool get usesFramedNotificationCenter =>
      this != macos && this != denial && this != cutefish;

  /// Whether the framed Notification Centre displays a Do Not Disturb switch.
  bool get notificationCenterShowsDnd =>
      this == plasma ||
      this == cosmic ||
      this == hyprpanel ||
      this == material ||
      this == noctalia;

  /// Whether the framed Notification Centre includes the desktop-widget grid.
  bool get notificationCenterShowsWidgets =>
      this == macos || this == denial;

  /// Whether the framed Notification Centre aligns with the clock trigger edge.
  bool get anchorsNotificationCenterAtClock => this == plasma;

  /// Whether the framed Notification Centre drops centred from the top notch.
  bool get centersNotificationCenter => this == axshell;

  /// Canonical Notification Centre layout family for this archetype.
  KitNcLayout get defaultNcLayout => switch (this) {
    gnome => KitNcLayout.dualPane,
    windows => KitNcLayout.bottomCard,
    caelestia || clavis => KitNcLayout.sideDrawer,
    macos || denial => KitNcLayout.floatingColumn,
    _ => KitNcLayout.framedPanel,
  };

  /// Whether dot-style workspace indicators expand the active dot into a wide
  /// horizontal pill.
  bool get usesWideActiveWorkspaceDot => this == gnome;
}
