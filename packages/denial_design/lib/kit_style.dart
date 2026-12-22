import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart'
    show DefaultMaterialLocalizations, MaterialLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kit_look.dart';
import 'kit_look_motion.dart';
import 'kit_material.dart';
import 'kit_monitor_overrides.dart';
import 'kit_motion_pace.dart';
import 'kit_palette.dart';
import 'kit_panel_style.dart';
import 'kit_store.dart';
import 'kit_typography.dart' show KitReadableTextScaler;

export 'kit_look.dart'
    show
        KitAccentSource,
        KitAppearance,
        KitBorderTone,
        KitChromeSpec,
        KitDockPreviewStyle,
        KitDockTerminology,
        KitIconTint,
        KitLook,
        KitPanelEntry,
        KitSettingsSkin,
        KitWorkspaceChromeStyle;
export 'kit_look_motion.dart' show KitLookMotion, KitSpringTuning;
export 'kit_material.dart'
    show KitGlassPreset, KitGlassSurfaceOverride, KitSurfaceMode;
export 'kit_monitor_overrides.dart'
    show
        KitBarMonitorOverride,
        KitDockMonitorOverride,
        KitIslandMonitorOverride,
        KitMonitorScope;
export 'kit_panel_style.dart'
    show
        KitCcPlacement,
        KitDockLauncherIcon,
        KitIslandSkinMode,
        KitNcLayout,
        KitNcPlacement,
        KitPanelStyle,
        KitShellArchetype,
        KitSliderVariant,
        KitSwitchVariant,
        KitWidgetStyle;
export 'kit_store.dart' show resolveKitScale;
export 'kit_window_frame_spec.dart'
    show
        KitWindowButtonKind,
        KitWindowButtonStyle,
        KitWindowCaptionSide,
        KitWindowFrameGradient,
        KitWindowFrameMaterial,
        KitWindowFramePalette,
        KitWindowFrameSpec,
        KitWindowFrameStateColors,
        KitWindowFrameStyle,
        KitWindowTitleAlign;

/// One look for the dock and the top bar: where colour, type and corners come
/// from, and how things move. The values are a [KitLook], which is plain
/// data, so a new look is new data and no widget changes; this class turns
/// them into colours and the numbers widgets ask for.
@immutable
class KitStyle {
  const KitStyle(this.look);

  static const KitStyle denial = KitStyle(KitLook.denial);
  static const KitStyle mac = KitStyle(KitLook.mac);
  static const KitStyle soft = KitStyle(KitLook.soft);
  static const KitStyle terminal = KitStyle(KitLook.terminal);

  /// The core shipped look(s), which a short row of choices can hold.
  static const List<KitStyle> presets = <KitStyle>[mac];

  /// Every look that ships in core.
  static final List<KitStyle> builtins = List<KitStyle>.unmodifiable(<KitStyle>[
    for (final look in KitLook.builtins) KitStyle(look),
  ]);

  /// Shipped looks merged with compiled native extension looks.
  static List<KitStyle> get allBuiltins => List<KitStyle>.unmodifiable(<KitStyle>[
    for (final look in KitLook.allBuiltins) KitStyle(look),
  ]);

  /// The looks the user made.
  static List<KitStyle> get user => kitLooks.value;

  /// The look called [id], among those that ship, compiled native looks, and
  /// those the user made; macOS for any other.
  static KitStyle byId(String? id) {
    final nativeOrBuiltin = KitLook.builtin(id);
    if (nativeOrBuiltin != null) {
      for (final style in builtins) {
        if (identical(style.look, nativeOrBuiltin)) return style;
      }
      return KitStyle(nativeOrBuiltin);
    }
    for (final style in kitLooks.value) {
      if (style.id == id) return style;
    }
    return mac;
  }

  /// The look's values.
  final KitLook look;

  String get id => look.id;

  /// The look's name, as its makers write it.
  String get label => look.label;

  /// Whether the user made it.
  bool get custom => look.base != null;

  /// The package that carries [fontFamily].
  String? get fontPackage => look.fontPackage;

  /// Scales type set in [fontFamily], for a family that runs wide.
  double get fontScale => look.fontScale;

  /// Multiplies every corner radius; 0 squares them all.
  double get cornerScale => look.cornerScale;

  /// The line around a panel.
  double get borderWidth => look.borderWidth;

  /// Whether that line takes the accent, or stays a hairline.
  bool get borderFromAccent => look.borderTone == KitBorderTone.accent;

  /// Effective surface material mode (user override wins over look default,
  /// optionally downgraded to grouped blur when low-battery saver is active).
  KitSurfaceMode get surfaceMode => resolveEffectiveSurfaceMode(
    configured: kitSurfaceMode.value ?? look.effectiveSurfaceMode,
    batterySaver: kitGlassBatterySaver.value,
    lowBattery: kitLowBatteryActive.value,
  );

  /// Effective panel layout archetype (user override wins over look default).
  KitPanelStyle get panelStyle =>
      kitPanelStyle.value ?? look.effectivePanelStyle;

  /// Shell-wide archetype for Control Centre, Notification Centre, and popovers.
  KitShellArchetype get archetype => look.archetype;

  /// Resolved native switch geometry variant.
  KitSwitchVariant get switchVariant =>
      look.switchVariant ?? look.archetype.switchVariant;

  /// Resolved native slider geometry variant.
  KitSliderVariant get sliderVariant =>
      look.sliderVariant ?? look.archetype.sliderVariant;

  /// Resolved Dock launcher glyph family.
  KitDockLauncherIcon get dockLauncherIcon =>
      look.dockLauncherIcon ?? look.archetype.dockLauncherIcon;

  /// Resolved Notification Centre presentation layout.
  KitNcLayout get ncLayout => look.ncLayout ?? look.archetype.defaultNcLayout;

  /// Resolved Control Centre logical width (override or archetype default).
  double get controlCenterWidth =>
      look.ccWidth ?? look.archetype.controlCenterWidth;

  /// Resolved Control Centre horizontal placement.
  KitCcPlacement get ccPlacement =>
      look.ccPlacement ??
      (look.archetype.centersControlCenter
          ? KitCcPlacement.centered
          : look.archetype.anchorsControlCenterAtTrigger(panelStyle)
          ? KitCcPlacement.trigger
          : KitCcPlacement.trailing);

  /// Optional explicit Notification Centre placement override (`null` follows archetype/pack).
  KitNcPlacement? get ncPlacement => look.ncPlacement;

  /// Optional explicit Dynamic Island skin override (`null` follows auto rules).
  KitIslandSkinMode? get islandSkinMode => look.islandSkinMode;

  /// Whether Dock context menus use flat hairline chrome without bubble tails.
  bool get flatDockMenu => look.flatDockMenu ?? look.archetype.flatDockMenu;

  /// Pure-data chrome tokens (controls, dock menus, preview cards, workspaces,
  /// bar plate, island motion) resolved from [look.chrome] or legacy archetype.
  KitChromeSpec get chrome =>
      look.chrome ?? KitChromeSpec.forArchetype(look.archetype);

  /// Optional preset-driven corner radius for desktop icon tiles (`null` uses
  /// the desktop icons default).
  double? get desktopIconCornerRadius => chrome.desktopIconCornerRadius;

  /// Whether dot-style workspace indicators expand the active dot into a wide
  /// horizontal pill.
  bool get usesWideActiveWorkspaceDot => chrome.wideActiveWorkspaceDot;

  /// Whether Control Centre shows the session power row unless overridden by BarSettings.
  bool get ccShowPowerRow => look.ccShowPowerRow;

  /// Pure-data window frame specification attached to this look (falls back
  /// cleanly to [KitWindowFrameSpec.forArchetype] for legacy looks).
  KitWindowFrameSpec get windowFrame =>
      look.windowFrame ?? KitWindowFrameSpec.forArchetype(look.archetype);

  /// Active window frame specification after applying any manifest or
  /// single-slot `windowFrame` pack override.
  KitWindowFrameSpec get effectiveWindowFrame =>
      kitWindowFrameOverride.value ?? windowFrame;

  /// Active Liquid Glass optical preset (`system`, `clear`, `tinted`, `custom`).
  KitGlassPreset get glassPreset => kitGlassPreset.value;

  /// Whether Liquid Glass surfaces should follow Denial's native `theme.glass`
  /// directly rather than the plugin's continuous Clear-to-Tinted curve.
  bool get usesSystemGlass =>
      chrome.usesSystemGlassByDefault || kitGlassFollowSystem.value;

  /// Effective Notification Centre widget card style (`glass` or `color`).
  KitWidgetStyle get widgetStyle =>
      kitWidgetStyle.value ?? look.widgetStyleDefault ?? KitWidgetStyle.glass;

  /// Whether panels are filled solid, which also leaves nothing to blur.
  bool get opaque => surfaceMode == KitSurfaceMode.solid;

  /// How much of the usual shadow a panel casts, 0 to 1.
  double get shadow => look.shadow;

  /// How the look moves: its springs, its pace, and whether it may
  /// overshoot at all.
  KitLookMotion get motion => KitLookMotion(
    liquid: look.liquid,
    panelGrow: look.panelGrow,
    panelShrink: look.panelShrink,
    pressTuning: look.pressTuning,
    switchTuning: look.switchTuning,
    pace: look.pace,
  );

  /// A switch's knob crossing over, when the look does not take the usual
  /// one for its kind; see [toggle].
  KitSpringTuning? get switchTuning => look.switchTuning;

  /// How much faster than written this look's timed transitions run. It
  /// multiplies the user's speed for durations only: the springs are tuned
  /// per look already.
  double get pace => motion.pace;

  /// [tuning] as this look may run it: a spring written with an overshoot
  /// is critically damped outside a liquid look.
  KitSpringTuning spring(KitSpringTuning tuning) => motion.settled(tuning);

  /// The resting island's width over its height: a short capsule, or the
  /// long one a camera housing makes.
  double get islandAspect => look.islandAspect;

  /// What the look's surfaces are made of.
  KitMaterials get materials => look.materials;

  /// The accent when the look names one colour; otherwise the palette's or
  /// the shell's.
  Color? get fixedAccent => look.accentSource == KitAccentSource.fixed
      ? Color(0xff000000 | look.accentRgb)
      : null;

  /// The font when the look brings its own; otherwise the shell's.
  String? get fontFamily => look.fontFamily;

  /// Whether corners follow the shell's roundness setting.
  bool get scaleCorners => look.scaleCorners;

  /// Whether fills pour and bodies stretch, as Denial's own controls do.
  bool get liquid => look.liquid;

  /// A popup growing into its shape, and going back.
  KitSpringTuning get panelGrow => motion.panelGrow;
  KitSpringTuning get panelShrink => motion.panelShrink;

  /// The share of its width and height a popup starts from.
  Size get panelBead => Size(look.beadWidth, look.beadHeight);

  /// How a popup comes on screen.
  KitPanelEntry get entry => look.entry;

  /// A control springing back after a press.
  KitSpringTuning get pressTuning => motion.pressTuning;

  /// Whether a menu's hot row takes the accent, or a quiet plate.
  bool get accentMenuRows => look.accentMenuRows;

  /// Multiplies the room between and around things.
  double get density => look.density;

  /// Whether the look is drawn dark under [theme]: as the look insists, or
  /// as the shell is.
  bool dark(ShellThemeData theme) => switch (look.appearance) {
    KitAppearance.system => theme.brightness == Brightness.dark,
    KitAppearance.dark => true,
    KitAppearance.light => false,
  };

  KitTones? _effectiveTones({required bool dark}) {
    final override = kitPaletteOverride.palette;
    if (override != null) return override.of(dark: dark);
    if (look.accentSource == KitAccentSource.wallpaper) {
      final live = kitWallpaperPalette.current?.of(dark: dark);
      if (live != null) return live;
    }
    return look.palette?.of(dark: dark);
  }

  /// The tones of the look's palette under [theme]'s appearance; null for a
  /// look that takes the shell's colours.
  KitTones? tones(ShellThemeData theme) =>
      _effectiveTones(dark: dark(theme));

  static const int _themedCacheMax = 8;
  static final List<
    ({
      ShellThemeData from,
      KitLook look,
      KitPalette? wallpaperPalette,
      KitPalette? overridePalette,
      KitSurfaceMode mode,
      Brightness brightness,
      ShellThemeData result,
    })
  >
  _themedCache = <
    ({
      ShellThemeData from,
      KitLook look,
      KitPalette? wallpaperPalette,
      KitPalette? overridePalette,
      KitSurfaceMode mode,
      Brightness brightness,
      ShellThemeData result,
    })
  >[];

  /// [theme] as this look colours it: the palette's tones in place of the
  /// shell's, and the appearance the look insists on. When [systemBrightness]
  /// is supplied, looks with [KitAppearance.system] follow it even in Denial
  /// Glass mode where the host's [theme.brightness] tracks `glass.appearance`.
  ShellThemeData themed(
    ShellThemeData theme, {
    Brightness? systemBrightness,
  }) {
    final effectiveHostDark =
        (systemBrightness ?? theme.brightness) == Brightness.dark;
    final dark = switch (look.appearance) {
      KitAppearance.system => effectiveHostDark,
      KitAppearance.dark => true,
      KitAppearance.light => false,
    };
    final overridePalette = kitPaletteOverride.palette;
    final wpPalette =
        overridePalette == null && look.accentSource == KitAccentSource.wallpaper
        ? kitWallpaperPalette.current
        : null;
    if (overridePalette == null &&
        wpPalette == null &&
        look.palette == null &&
        look.appearance == KitAppearance.system &&
        dark == (theme.brightness == Brightness.dark)) {
      return theme;
    }
    final activeMode = surfaceMode;
    final desiredBrightness = dark ? Brightness.dark : Brightness.light;
    for (var i = _themedCache.length - 1; i >= 0; i--) {
      final entry = _themedCache[i];
      if (identical(theme, entry.from) &&
          identical(look, entry.look) &&
          identical(wpPalette, entry.wallpaperPalette) &&
          identical(overridePalette, entry.overridePalette) &&
          activeMode == entry.mode &&
          desiredBrightness == entry.brightness) {
        if (i != _themedCache.length - 1) {
          _themedCache.removeAt(i);
          _themedCache.add(entry);
        }
        return entry.result;
      }
    }
    final base = dark == (theme.brightness == Brightness.dark)
        ? theme.colors
        : dark
        ? ShellColorScheme.dark
        : ShellColorScheme.light;
    final tones = _effectiveTones(dark: dark);
    final own = tones == null ? null : _ownFor(dark: dark);
    final glass = theme.transparencyMode == ShellTransparencyMode.glass;
    final solidSurface = activeMode == KitSurfaceMode.solid;
    final keepGlass = activeMode == KitSurfaceMode.liquidGlass;
    final next = theme.copyWith(
      colors: tones == null ? base : _scheme(tones, base),
      accent: own,
      transparencyMode: !glass || tones == null || keepGlass
          ? null
          : solidSurface
          ? ShellTransparencyMode.off
          : ShellTransparencyMode.blur,
      panelOpacity: !glass || tones == null || keepGlass
          ? null
          : solidSurface
          ? 1
          : theme.glass.opacity.clamp(0.72, 1.0).toDouble(),
      cardOpacity: glass && tones != null && solidSurface ? 1 : null,
      glass: theme.glass.copyWith(
        appearance: dark
            ? ShellGlassAppearance.dark
            : ShellGlassAppearance.light,
      ),
    );
    _themedCache.add((
      from: theme,
      look: look,
      wallpaperPalette: wpPalette,
      overridePalette: overridePalette,
      mode: activeMode,
      brightness: desiredBrightness,
      result: next,
    ));
    if (_themedCache.length > _themedCacheMax) {
      _themedCache.removeAt(0);
    }
    return next;
  }

  static ShellColorScheme _scheme(KitTones tones, ShellColorScheme base) {
    Color solid(int rgb, [int alpha = 0xff]) =>
        Color((alpha << 24) | (rgb & 0xffffff));
    final background = solid(tones.background);
    final surface = solid(tones.surface);
    final raised = solid(tones.raised);
    final text = solid(tones.text);
    final highest = Color.lerp(raised, text, 0.08)!;
    final outline = solid(tones.outline);
    return ShellColorScheme(
      brightness: base.brightness,
      background: background,
      surfaceContainerLow: Color.lerp(
        background,
        surface,
        0.5,
      )!.withValues(alpha: 0.95),
      surfaceContainer: surface.withValues(alpha: 0.95),
      surfaceContainerHigh: raised.withValues(alpha: 0.96),
      surfaceContainerHighest: highest.withValues(alpha: 0.965),
      textPrimary: text,
      panelText: text,
      textSecondary: solid(tones.subtext),
      textTertiary: solid(tones.faint),
      panelBackground: surface.withValues(alpha: 0.933),
      panelBackgroundBottom: Color.lerp(
        surface,
        background,
        0.3,
      )!.withValues(alpha: 0.95),
      panelHighlight: base.panelHighlight,
      tileOff: raised.withValues(alpha: 0.96),
      tileIcon: highest.withValues(alpha: 0.965),
      chip: raised.withValues(alpha: 0.96),
      overviewScrim: base.overviewScrim,
      hairline: outline.withValues(alpha: 0.9),
      hairlineSoft: outline.withValues(alpha: 0.5),
      hairlineWindow: base.hairlineWindow,
      windowFrameSurface: surface,
      shadow: base.shadow,
      shadowSoft: base.shadowSoft,
      sliderThumb: base.sliderThumb,
      brightnessTrack: highest.withValues(alpha: 0.965),
      volumeTrack: highest.withValues(alpha: 0.965),
      wallpaperEffectTrack: highest.withValues(alpha: 0.965),
      gestureArmed: base.gestureArmed,
      gesturePill: base.gesturePill,
      launchSurface: base.launchSurface,
      fallbackAppIcon: base.fallbackAppIcon,
      performanceGood: base.performanceGood,
      performanceWarning: base.performanceWarning,
      performanceBad: base.performanceBad,
      glyphInactive: text.withValues(alpha: 0.4),
    );
  }

  /// The accent the look brings under [theme], if it brings one.
  Color? _own(ShellThemeData theme) => _ownFor(dark: dark(theme));

  Color? _ownFor({required bool dark}) {
    final override = kitPaletteOverride.palette;
    if (override != null) {
      return Color(0xff000000 | override.of(dark: dark).accent);
    }
    switch (look.accentSource) {
      case KitAccentSource.fixed:
        return fixedAccent;
      case KitAccentSource.palette:
        final tones = look.palette?.of(dark: dark);
        return tones == null ? null : Color(0xff000000 | tones.accent);
      case KitAccentSource.wallpaper:
        final tones = kitWallpaperPalette.current?.of(dark: dark);
        return tones == null ? null : Color(0xff000000 | tones.accent);
    }
  }

  Color accent(ShellThemeData theme) => _own(theme) ?? theme.accent;

  /// Ink on an accent fill.
  Color onAccent(ShellThemeData theme) {
    final override = kitPaletteOverride.palette;
    if (override != null) {
      return Color(0xff000000 | override.of(dark: dark(theme)).onAccent);
    }
    switch (look.accentSource) {
      case KitAccentSource.fixed:
        // White on a colour dark enough to carry it, as on the system blue.
        return fixedAccent!.computeLuminance() < 0.5
            ? const Color(0xffffffff)
            : const Color(0xff141414);
      case KitAccentSource.palette:
      case KitAccentSource.wallpaper:
        final tones = this.tones(theme);
        if (tones != null) return Color(0xff000000 | tones.onAccent);
    }
    return theme.accentPalette.onPrimary;
  }

  /// The fill of a control that is on. A look with its own palette keeps the
  /// control's own [colour]; Denial pours the one accent into every control,
  /// and keeps a colour only where it carries [meaning] (a warning, a call).
  Color plate(ShellThemeData theme, Color colour, {bool meaning = false}) =>
      fixedAccent != null || meaning ? colour : accent(theme);

  /// Ink on [plate].
  Color onPlate(ShellThemeData theme, {bool meaning = false}) =>
      fixedAccent != null || meaning
      ? const Color(0xffffffff)
      : onAccent(theme);

  /// The plate under a menu row and the ink on it; [hot] is the row under
  /// the pointer or the keyboard. One look fills the hot row with its
  /// accent, the other lays a quiet plate and leaves the ink alone.
  ({Color fill, Color ink, Color dim}) menuRow(
    ShellThemeData theme, {
    required bool hot,
    bool enabled = true,
  }) {
    final filled = hot && enabled && accentMenuRows;
    final on = onAccent(theme);
    return (
      fill: filled
          ? accent(theme)
          : hot && enabled
          ? theme.colors.textPrimary.withValues(alpha: 0.10)
          : const Color(0x00000000),
      ink: !enabled
          ? theme.colors.textTertiary
          : filled
          ? on
          : theme.colors.textPrimary,
      dim: filled ? on.withValues(alpha: 0.8) : theme.colors.textTertiary,
    );
  }

  /// The corner of something inside a surface: a card, a tile, a field.
  /// Where the look follows the shell it takes the shell's interface
  /// roundness.
  double radius(ShellThemeData theme, double base) =>
      (scaleCorners ? theme.scaledRadius(base) : base) * cornerScale;

  /// The corner of a surface that stands on the desktop by itself: a panel,
  /// a menu, a banner, the dock. Where the look follows the shell these take
  /// its window roundness, as the shell's own panels do, so a panel of ours
  /// and one of the shell's share a shape. [base] is drawn against a panel
  /// of [_panelBase]; the shell's is [ShellRadii.panel] at roundness 1.
  double outer(ShellThemeData theme, double base) =>
      (scaleCorners
          ? theme.outerRadius(base * ShellRadii.panel / _panelBase)
          : base) *
      cornerScale;

  static const double _panelBase = 16;

  /// A radius that does not follow the shell's roundness, such as a row's or
  /// a button's, in this look.
  double corner(double base) => base * cornerScale;

  /// Whether every corner is square. Round things then turn square too: a
  /// disc is a block, a pill a bar, a switch a block sliding in a slot.
  bool get square => cornerScale == 0;

  /// The corner radius of a pill [height] tall: half of it, so the ends are
  /// round, or none where the look is square.
  double pill(double height) => square ? 0 : height / 2;

  /// The outline of something round [size] across, such as an icon's plate
  /// or a knob: a circle, or a block where the look is square.
  BorderRadius disc(double size) => BorderRadius.circular(pill(size));

  /// Whether controls are flat fills behind a thin line, with no gloss, no
  /// inner shade and no shadow of their own.
  bool get flat => opaque && shadow == 0;

  /// Whether surfaces are glass: lit from above and blurring what is behind.
  bool get glassy => !opaque;

  /// The thin line around a control in a [flat] look; null where controls
  /// carry no line.
  Border? controlLine(ShellThemeData theme) =>
      flat ? Border.all(color: theme.colors.hairline) : null;

  /// [shadows] as this look casts them: fainter, or none at all.
  List<BoxShadow> cast(List<BoxShadow> shadows) => shadow >= 1
      ? shadows
      : shadow <= 0
      ? const <BoxShadow>[]
      : <BoxShadow>[
          for (final one in shadows)
            one.copyWith(
              color: one.color.withValues(alpha: one.color.a * shadow),
            ),
        ];

  /// A switch's knob crossing over: with a little life where the look has
  /// any, and dead-beat where it asks for that.
  KitSpringTuning get toggle => motion.toggle;

  /// A panel's fill in this look.
  Color panelFill(Color fill) => opaque ? fill.withValues(alpha: 1) : fill;

  /// The colour of the line around a panel.
  Color border(ShellThemeData theme) => switch (look.borderTone) {
    KitBorderTone.hairline => theme.colors.hairline,
    KitBorderTone.accent => accent(theme),
    KitBorderTone.ink => theme.colors.textPrimary.withValues(alpha: 0.85),
  };

  /// [weight] as this look sets it: heavier or lighter by the look's steps.
  FontWeight weight(FontWeight weight) {
    final shift = look.weightShift;
    final at = FontWeight.values.indexOf(weight);
    if (shift == 0 || at < 0) return weight;
    return FontWeight.values[(at + shift).clamp(0, FontWeight.values.length - 1)];
  }

  /// The look in force. Both plugins run in one program, so this one value
  /// serves the dock and the top bar alike, popups included.
  static KitStyle of(BuildContext context) => kitStyle.value;
}

/// Whether the active Denial system settings prefer dark appearance.
///
/// In Denial Glass transparency mode, `appearance.glass.appearance` drives the
/// host's `ShellThemeData.brightness`, whereas `colorSchemePreference` drives
/// apps, portals, and non-glass modes. Reading both through this helper keeps
/// dark-mode indicators consistent with what is actually drawn.
bool kitSystemIsDark(ShellSettings settings) {
  final appearance = settings.appearance;
  if (appearance.transparencyMode == ShellTransparencyMode.glass) {
    return appearance.glass.appearance == ShellGlassAppearance.dark;
  }
  return appearance.colorSchemePreference.effectiveBrightness ==
      Brightness.dark;
}

/// Switches system Dark/Light mode atomically across BOTH
/// `colorSchemePreference` (apps, portals, standard shell theme) AND
/// `glass.appearance` (Denial Glass-mode shell theme & native glass widgets).
///
/// Mirrors Denial's own Settings app (`set_appearance` in `denial-apps`).
/// Only call from explicit user-initiated Dark Mode toggles, never from `build`.
void setKitSystemDarkMode(WidgetRef ref, bool dark) {
  final controller = ref.read(shellSettingsProvider.notifier);
  final appearance = ref.read(shellSettingsProvider).appearance;
  final nextPref = dark
      ? DesktopColorSchemePreference.preferDark
      : DesktopColorSchemePreference.preferLight;
  final nextGlass = dark
      ? ShellGlassAppearance.dark
      : ShellGlassAppearance.light;
  if (appearance.colorSchemePreference != nextPref) {
    controller.setColorSchemePreference(nextPref);
  }
  if (appearance.glass.appearance != nextGlass) {
    controller.setGlassConfiguration(
      appearance.glass.copyWith(appearance: nextGlass),
    );
  }
}

/// Puts the look's colours in force for everything under it: the theme the
/// shell hands down, as [KitStyle.themed] colours it. Each surface and each
/// popup of the plugins is built under one.
///
/// Strictly read-only: Denial's host (`denial_shell.dart`) already resolves
/// `ShellThemeData.brightness` from `glass.appearance` in glass mode and from
/// `colorSchemePreference` otherwise, so following `context.shellTheme` stays
/// in lockstep without writing compositor settings from `build()`.
class _FallbackMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _FallbackMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
        const DefaultMaterialLocalizations(),
      );

  @override
  bool shouldReload(_FallbackMaterialLocalizationsDelegate old) => false;
}

class KitThemed extends StatelessWidget {
  const KitThemed({required this.child, super.key});

  static const LocalizationsDelegate<MaterialLocalizations>
  _fallbackMaterialLocalizations = _FallbackMaterialLocalizationsDelegate();

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final themed = KitStyle.of(context).themed(theme);
    // The same widgets whatever the look, so going from a look with a
    // palette to one without keeps the state of everything below.
    Widget body = ShellTheme(
      data: themed,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: identical(themed, theme) ? null : themed.colors.textPrimary,
        ),
        child: child,
      ),
    );
    final mq = MediaQuery.maybeOf(context);
    if (mq != null) {
      final scopeScale =
          KitScaleScope.maybeEffectiveOf(context) ??
          resolveKitScale(1.0, kitShellScale.value);
      final physScale = mq.devicePixelRatio * scopeScale;
      if (KitReadableTextScaler.isLowDpi(physScale) &&
          mq.textScaler is! KitReadableTextScaler) {
        body = MediaQuery(
          data: mq.copyWith(
            textScaler: KitReadableTextScaler(
              base: mq.textScaler,
              physicalScale: physScale,
            ),
          ),
          child: body,
        );
      }
    }
    // Denial runs a WidgetsApp without MaterialLocalizations, so any TextField
    // inside Settings or popovers would otherwise throw on
    // MaterialLocalizations.of(context) when locale is English or Chinese.
    if (Localizations.maybeLocaleOf(context) != null &&
        Localizations.of<MaterialLocalizations>(
              context,
              MaterialLocalizations,
            ) ==
            null) {
      body = Localizations.override(
        context: context,
        delegates: const <LocalizationsDelegate<dynamic>>[
          _fallbackMaterialLocalizations,
        ],
        child: body,
      );
    }
    return body;
  }
}

/// Optional live color palette override (e.g. Omarchy official theme quick-pick
/// such as `tokyo-night`, `gruvbox`, `everforest`, `matte-black`). `null`
/// follows the active look's default palette / wallpaper HCT extraction.
final KitPaletteOverrideNotifier kitPaletteOverride =
    KitPaletteOverrideNotifier._();

class KitPaletteOverrideNotifier extends ValueNotifier<String?> {
  KitPaletteOverrideNotifier._()
    : super(_sanitize(KitStore.textOf(kitStore.read(), 'paletteOverride')));

  static String? _sanitize(String? id) =>
      id == null || KitPalette.byId(id) == null ? null : id;

  KitPalette? get palette => KitPalette.byId(value);

  void set(String? paletteId) {
    final next = _sanitize(paletteId);
    if (next == value) return;
    value = next;
    _rebuildEverything();
    kitStore.put('paletteOverride', next);
  }
}

/// The chosen look, kept in `denial_shell_kit.json` beside the plugins'
/// preferences.
final KitStyleNotifier kitStyle = KitStyleNotifier._();

/// How fast the shell's motion runs, kept in the same file as the look so a
/// program with both plugins has one value.
final KitSpeedNotifier kitSpeed = KitSpeedNotifier._();

/// Both settings reach most widgets without a subscription, and a switch is
/// rare, so everything is built again.
void _rebuildEverything() {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

class KitStyleNotifier extends ValueNotifier<KitStyle> {
  KitStyleNotifier._()
    : super(KitStyle.byId(KitStore.textOf(kitStore.read(), 'style'))) {
    // Preserve raw persisted look ID on cold boot so late-registered native
    // @Plugin() looks automatically resolve without clobbering user choice.
    final stored = KitStore.textOf(kitStore.read(), 'style');
    _chosen = (stored != null && stored.isNotEmpty) ? stored : value.id;
    kitWallpaperPalette.addListener(() {
      if (value.look.accentSource == KitAccentSource.wallpaper) {
        _rebuildEverything();
      }
    });
    KitLook.addBuiltinChangedListener((id) {
      if (id == _chosen) _syncRegisteredChoice();
    });
  }

  /// The id of the look the user chose, which a manifest override or editor
  /// preview stands in front of.
  late String _chosen;

  /// Ephemeral look override installed by an active custom/JS `ShellManifest`,
  /// isolated from LookPage editor previews so closing the editor never
  /// clobbers an active script shell's appearance.
  KitStyle? _manifestOverride;

  /// Ephemeral live draft preview controlled exclusively by the Look editor.
  KitStyle? _preview;

  /// The id of the look that is kept, whatever is being tried out.
  String get chosen => _chosen;

  /// Active manifest-supplied look override, if any.
  KitStyle? get manifestOverride => _manifestOverride;

  /// Active Look editor preview, if any.
  KitStyle? get activePreview => _preview;

  KitStyle _resolveEffective() =>
      _preview ?? _manifestOverride ?? KitStyle.byId(_chosen);

  void _applyEffective() {
    final next = _resolveEffective();
    if (identical(next, value)) return;
    final same = next.look == value.look;
    value = next;
    if (!same) _rebuildEverything();
  }

  /// Switches the look and remembers it.
  void choose(KitStyle style) {
    final kept = style.id == _chosen;
    _chosen = style.id;
    _preview = null;
    if (!kept) kitStore.put('style', style.id);
    if (_manifestOverride == null) {
      if (kept && identical(style, value)) return;
      value = style;
      _rebuildEverything();
    } else {
      _applyEffective();
    }
  }

  /// Whether a custom, directory-pack, or script manifest look override is active.
  bool get hasManifestOverride => _manifestOverride != null;

  /// Applies or clears an active custom/JS shell manifest look override
  /// independently of editor previews.
  void setManifestOverride(KitStyle? style) {
    if (identical(_manifestOverride, style)) return;
    _manifestOverride = style;
    _applyEffective();
  }

  /// Draws [style] without keeping it, for an editor to show what it holds;
  /// null returns to any active manifest override or the chosen look.
  void preview(KitStyle? style) {
    if (identical(_preview, style)) return;
    _preview = style;
    _applyEffective();
  }

  void _syncRegisteredChoice() {
    final next = _resolveEffective();
    if (identical(next, value) ||
        (next.id == value.id && next.look == value.look)) {
      return;
    }
    value = next;
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildEverything());
    } on Object {
      // Pure-Dart / headless test context without a WidgetsBinding.
    }
  }

  /// Re-reads the persisted style ID from `kitStore` and resolves it against
  /// currently registered looks.
  void rehydrateFromStore() {
    final stored = KitStore.textOf(kitStore.read(), 'style');
    if (stored == null || stored.isEmpty) return;
    _chosen = stored;
    _syncRegisteredChoice();
  }
}

/// The looks the user made, kept under `looks` in `denial_shell_kit.json`
/// as overrides on top of a look that ships.
final KitLooksNotifier kitLooks = KitLooksNotifier._();

class KitLooksNotifier extends ValueNotifier<List<KitStyle>> {
  KitLooksNotifier._() : super(_read());

  static List<KitStyle> _read() {
    final stored = kitStore.read()['looks'];
    return List<KitStyle>.unmodifiable(<KitStyle>[
      if (stored is Map)
        for (final entry in stored.entries)
          if (entry.key is String && KitLook.builtin(entry.key as String) == null)
            KitStyle(KitLook.stored(entry.key as String, entry.value)),
    ]);
  }

  /// An id no look has yet.
  String freshId() {
    final taken = <String>{
      for (final style in KitStyle.allBuiltins) style.id,
      for (final style in value) style.id,
    };
    final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    var id = 'look-$stamp';
    for (var n = 2; taken.contains(id); n++) {
      id = 'look-$stamp-$n';
    }
    return id;
  }

  void _write(List<KitStyle> next) {
    value = List<KitStyle>.unmodifiable(next);
    kitStore.put('looks', <String, Object?>{
      for (final style in next) style.id: style.look.toStored(),
    });
  }

  /// Adds [look], or puts it in place of the one with its id, and returns
  /// it as kept. A look that ships cannot be replaced. The look in force is
  /// drawn again when it was the one changed.
  KitStyle? save(KitLook look) {
    if (KitLook.builtin(look.id) != null) return null;
    // Through the stored form, so what is drawn is what a restart reads.
    final style = KitStyle(KitLook.stored(look.id, look.toStored()));
    final next = <KitStyle>[
      for (final one in value)
        if (one.id == style.id) style else one,
      if (!value.any((one) => one.id == style.id)) style,
    ];
    _write(next);
    if (kitStyle.chosen == style.id) kitStyle.choose(style);
    return style;
  }

  final List<void Function(String removedId, String fallbackId)>
      _removedListeners =
      <void Function(String removedId, String fallbackId)>[];

  /// Registers a callback invoked whenever a user-created look is removed so
  /// higher layers (such as preset stores) can re-point saved presets without
  /// `denial_design` depending on them.
  void addRemovedListener(
    void Function(String removedId, String fallbackId) listener,
  ) {
    if (!_removedListeners.contains(listener)) {
      _removedListeners.add(listener);
    }
  }

  /// Drops the look called [id]. When it was in force the shell goes to the
  /// look it was made from.
  void remove(String id) {
    final gone = value.where((one) => one.id == id).firstOrNull;
    if (gone == null) return;
    _write(<KitStyle>[
      for (final one in value)
        if (one.id != id) one,
    ]);
    final fallback = KitStyle.byId(gone.look.base);
    if (kitStyle.chosen == id) kitStyle.choose(fallback);
    for (final listener in List<void Function(String, String)>.of(
      _removedListeners,
    )) {
      listener(id, fallback.id);
    }
  }
}

/// Generic persisted [ValueNotifier] backed by [kitStore] that normalizes
/// values, skips no-op updates, triggers shell rebuilds, and writes atomically.
class KitStoredValue<T> extends ValueNotifier<T> {
  KitStoredValue({
    required this.storeKey,
    required T initial,
    required this.encode,
    this.normalize,
    this.equals,
    this.rebuildShell = true,
  }) : super(initial);

  final String storeKey;
  final Object? Function(T value) encode;
  final T Function(T value)? normalize;
  final bool Function(T a, T b)? equals;
  final bool rebuildShell;

  @override
  set value(T next) {
    final normalized = normalize != null ? normalize!(next) : next;
    final same = equals != null
        ? equals!(super.value, normalized)
        : super.value == normalized;
    if (same) return;
    super.value = normalized;
    if (rebuildShell) _rebuildEverything();
    kitStore.put(storeKey, encode(normalized));
  }

  /// Updates the live in-memory value and rebuilds UI without writing to disk.
  /// Pair with [commitValue] on slider release (`onChangeEnd`).
  void previewValue(T next) {
    final normalized = normalize != null ? normalize!(next) : next;
    final same = equals != null
        ? equals!(super.value, normalized)
        : super.value == normalized;
    if (same) return;
    super.value = normalized;
    if (rebuildShell) _rebuildEverything();
  }

  /// Persists the current in-memory value (or [next] if provided) to disk once.
  void commitValue([T? next]) {
    final target = next != null
        ? (normalize != null ? normalize!(next) : next)
        : super.value;
    final same = equals != null
        ? equals!(super.value, target)
        : super.value == target;
    if (!same) {
      super.value = target;
      if (rebuildShell) _rebuildEverything();
    }
    kitStore.put(storeKey, encode(target));
  }
}

class KitSpeedNotifier extends KitStoredValue<double> {
  KitSpeedNotifier._()
    : super(
        storeKey: 'speed',
        initial: KitMotionPace.clampSpeed(kitStore.read()['speed']),
        normalize: KitMotionPace.clampSpeed,
        encode: (v) => v,
      );
}

/// Whether a material may saturate what is behind it. The colour filter
/// rides in the same backdrop pass as the blur; turning it off leaves the
/// blur alone, for a device that cannot afford the extra work.
final KitSaturateNotifier kitSaturate = KitSaturateNotifier._();

class KitSaturateNotifier extends KitStoredValue<bool> {
  KitSaturateNotifier._()
    : super(
        storeKey: 'saturate',
        initial: kitStore.read()['saturate'] != false,
        encode: (v) => v,
      );
}

/// Whether the dock shows at all. The dock reads it when the shell places
/// its surfaces, so a change rebuilds everything to have them placed again.
final KitDockNotifier kitDockEnabled = KitDockNotifier._();

/// Optional user surface material override (`null` follows the active look's
/// default [KitLook.effectiveSurfaceMode]).
final KitSurfaceModeNotifier kitSurfaceMode = KitSurfaceModeNotifier._();

class KitSurfaceModeNotifier extends KitStoredValue<KitSurfaceMode?> {
  KitSurfaceModeNotifier._()
    : super(
        storeKey: 'surfaceMode',
        initial: KitSurfaceMode.tryParse(kitStore.read()['surfaceMode']),
        encode: (v) => v?.name,
      );
}

/// Optional user Control Centre / panel archetype override (`null` follows the
/// active look's default [KitLook.effectivePanelStyle]).
final KitPanelStyleNotifier kitPanelStyle = KitPanelStyleNotifier._();

class KitPanelStyleNotifier extends KitStoredValue<KitPanelStyle?> {
  KitPanelStyleNotifier._()
    : super(
        storeKey: 'panelStyle',
        initial: KitPanelStyle.tryParse(kitStore.read()['panelStyle']),
        encode: (v) => v?.name,
      );
}

/// Optional user Notification Centre widget card visual style override
/// (`null` follows the active look's [KitLook.widgetStyleDefault]).
final KitWidgetStyleNotifier kitWidgetStyle = KitWidgetStyleNotifier._();

class KitWidgetStyleNotifier extends KitStoredValue<KitWidgetStyle?> {
  KitWidgetStyleNotifier._()
    : super(
        storeKey: 'widgetStyle',
        initial: KitWidgetStyle.tryParse(kitStore.read()['widgetStyle']),
        encode: (v) => v?.name,
      );
}

/// Continuous Liquid Glass frost level (`0.0` Clear <-> `1.0` Tinted) used by
/// plugin Liquid Glass surfaces when [KitStyle.usesSystemGlass] is false.
final KitGlassFrostNotifier kitGlassFrost = KitGlassFrostNotifier._();

class KitGlassFrostNotifier extends KitStoredValue<double> {
  static const double defaultValue = 0.50;

  KitGlassFrostNotifier._()
    : super(
        storeKey: 'glassFrost',
        initial: _read(),
        normalize: (v) => v.clamp(0.0, 1.0).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final map = kitStore.read();
    final raw = map['glassFrost'];
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(0.0, 1.0).toDouble();
    }
    // Migrate legacy discrete preset values seamlessly.
    final legacy = KitGlassPreset.tryParse(map['glassPreset']);
    if (legacy == KitGlassPreset.clear) return 0.10;
    if (legacy == KitGlassPreset.tinted) return 0.85;
    if (legacy == KitGlassPreset.custom) {
      final op = map['glassOpacity'];
      if (op is num && op.isFinite) {
        return ((op.toDouble() - 0.12) / 0.56).clamp(0.0, 1.0).toDouble();
      }
    }
    return defaultValue;
  }
}

/// Whether non-Denial looks (such as macOS) follow Denial's native
/// `theme.glass` directly instead of the plugin's [kitGlassFrost] slider.
final KitGlassFollowSystemNotifier kitGlassFollowSystem =
    KitGlassFollowSystemNotifier._();

class KitGlassFollowSystemNotifier extends KitStoredValue<bool> {
  KitGlassFollowSystemNotifier._()
    : super(
        storeKey: 'glassFollowSystem',
        initial: kitStore.read()['glassFollowSystem'] is bool
            ? kitStore.read()['glassFollowSystem'] as bool
            : false,
        encode: (v) => v,
      );
}

/// Active Liquid Glass preset (`system` follows Denial `theme.glass`, `clear`
/// / `tinted` mirror macOS 26 Tahoe Clear/Tinted glass, `custom` applies user
/// opacity and refraction multipliers).
final KitGlassPresetNotifier kitGlassPreset = KitGlassPresetNotifier._();

class KitGlassPresetNotifier extends KitStoredValue<KitGlassPreset> {
  KitGlassPresetNotifier._()
    : super(
        storeKey: 'glassPreset',
        initial:
            KitGlassPreset.tryParse(kitStore.read()['glassPreset']) ??
            KitGlassPreset.system,
        encode: (v) => v.name,
      );
}

/// Custom Liquid Glass fill opacity (0.10..0.90) when [kitGlassPreset] is
/// [KitGlassPreset.custom].
final KitGlassOpacityNotifier kitGlassOpacity = KitGlassOpacityNotifier._();

class KitGlassOpacityNotifier extends KitStoredValue<double> {
  KitGlassOpacityNotifier._()
    : super(
        storeKey: 'glassOpacity',
        initial: _read(),
        normalize: (v) => v.clamp(0.10, 0.90).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassOpacity'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.10, 0.90).toDouble()
        : 0.42;
  }
}

/// Custom Liquid Glass refraction strength multiplier (0.0..1.5) when
/// [kitGlassPreset] is [KitGlassPreset.custom].
final KitGlassRefractionNotifier kitGlassRefraction =
    KitGlassRefractionNotifier._();

/// Whether Liquid Glass surfaces apply the active accent colour tint instead of
/// pure neutral glass refraction (`false` matches macOS 26/27 default chrome).
final KitGlassTintNotifier kitGlassTint = KitGlassTintNotifier._();

class KitGlassTintNotifier extends KitStoredValue<bool> {
  KitGlassTintNotifier._()
    : super(
        storeKey: 'glassTint',
        initial: kitStore.read()['glassTint'] is bool
            ? kitStore.read()['glassTint'] as bool
            : false,
        encode: (v) => v,
      );
}

/// Whether to automatically downgrade Liquid Glass to lighter grouped blur
/// while discharging at or below 25% battery (default `false`).
final KitGlassBatterySaverNotifier kitGlassBatterySaver =
    KitGlassBatterySaverNotifier._();

class KitGlassBatterySaverNotifier extends KitStoredValue<bool> {
  KitGlassBatterySaverNotifier._()
    : super(
        storeKey: 'glassBatterySaver',
        initial: kitStore.read()['glassBatterySaver'] is bool
            ? kitStore.read()['glassBatterySaver'] as bool
            : false,
        encode: (v) => v,
      );
}

/// Live low-battery state synced by the shell bar when [kitGlassBatterySaver]
/// is enabled.
final ValueNotifier<bool> kitLowBatteryActive = ValueNotifier<bool>(false);

/// Updates [kitLowBatteryActive] and triggers a shell rebuild when
/// [kitGlassBatterySaver] is enabled and state changed.
void kitSetLowBatteryActive(bool active) {
  if (kitLowBatteryActive.value == active) return;
  kitLowBatteryActive.value = active;
  if (kitGlassBatterySaver.value) {
    _rebuildEverything();
  }
}

class KitGlassRefractionNotifier extends KitStoredValue<double> {
  KitGlassRefractionNotifier._()
    : super(
        storeKey: 'glassRefraction',
        initial: _read(),
        normalize: (v) => v.clamp(0.0, 1.5).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassRefraction'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.0, 1.5).toDouble()
        : 1.0;
  }
}

/// Edge specular rim highlight multiplier (`0.0..1.5`, default `1.0`) for
/// plugin Liquid Glass surfaces when [KitStyle.usesSystemGlass] is false.
final KitGlassRimNotifier kitGlassRim = KitGlassRimNotifier._();

class KitGlassRimNotifier extends KitStoredValue<double> {
  KitGlassRimNotifier._()
    : super(
        storeKey: 'glassRim',
        initial: _read(),
        normalize: (v) => v.clamp(0.0, 1.5).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassRim'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.0, 1.5).toDouble()
        : 1.0;
  }
}

/// Backdrop blur strength multiplier (`0.5..1.5`, default `1.0`) for plugin
/// Liquid Glass surfaces when [KitStyle.usesSystemGlass] is false.
final KitGlassBlurNotifier kitGlassBlur = KitGlassBlurNotifier._();

class KitGlassBlurNotifier extends KitStoredValue<double> {
  KitGlassBlurNotifier._()
    : super(
        storeKey: 'glassBlur',
        initial: _read(),
        normalize: (v) => v.clamp(0.5, 1.5).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassBlur'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.5, 1.5).toDouble()
        : 1.0;
  }
}

/// 3D convex crystal pillow bevel intensity multiplier (`0.0..1.5`, default `1.0`)
/// for plugin Liquid Glass surfaces when [KitStyle.usesSystemGlass] is false.
final KitGlassConvexityNotifier kitGlassConvexity =
    KitGlassConvexityNotifier._();

class KitGlassConvexityNotifier extends KitStoredValue<double> {
  KitGlassConvexityNotifier._()
    : super(
        storeKey: 'glassConvexity',
        initial: _read(),
        normalize: (v) => v.clamp(0.0, 1.5).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassConvexity'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.0, 1.5).toDouble()
        : 1.0;
  }
}

/// Chromatic edge dispersion (`0.0..1.0`, default `0.0`) for plugin Liquid
/// Glass surfaces when [KitStyle.usesSystemGlass] is false.
final KitGlassDispersionNotifier kitGlassDispersion =
    KitGlassDispersionNotifier._();

class KitGlassDispersionNotifier extends KitStoredValue<double> {
  KitGlassDispersionNotifier._()
    : super(
        storeKey: 'glassDispersion',
        initial: _read(),
        normalize: (v) => v.clamp(0.0, 1.0).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassDispersion'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.0, 1.0).toDouble()
        : 0.0;
  }
}

/// Backdrop saturation multiplier (`0.6..2.0`, default `1.0`) for plugin Liquid
/// Glass surfaces when [kitSaturate] is enabled and [KitStyle.usesSystemGlass]
/// is false.
final KitGlassSaturationNotifier kitGlassSaturation =
    KitGlassSaturationNotifier._();

class KitGlassSaturationNotifier extends KitStoredValue<double> {
  KitGlassSaturationNotifier._()
    : super(
        storeKey: 'glassSaturation',
        initial: _read(),
        normalize: (v) => v.clamp(0.6, 2.0).toDouble(),
        equals: (a, b) => (a - b).abs() < 1e-4,
        encode: (v) => v,
      );

  static double _read() {
    final raw = kitStore.read()['glassSaturation'];
    return raw is num && raw.isFinite
        ? raw.toDouble().clamp(0.6, 2.0).toDouble()
        : 1.0;
  }
}

/// Optional Dock-only Liquid Glass edge refraction multiplier (`null` follows
/// global [kitGlassRefraction], `0.0..1.5` overrides Dock capsule curvature).
///
/// Kept for backwards compatibility with older configs and Dock Settings;
/// [kitGlassSurfaces] supersedes it for all four [KitTier] surfaces.
final KitDockGlassRefractionNotifier kitDockGlassRefraction =
    KitDockGlassRefractionNotifier._();

class KitDockGlassRefractionNotifier extends KitStoredValue<double?> {
  KitDockGlassRefractionNotifier._()
    : super(
        storeKey: 'dockGlassRefraction',
        initial: _read(),
        normalize: (next) => next == null || !next.isFinite
            ? null
            : next.clamp(0.0, 1.5).toDouble(),
        equals: (a, b) => a == b || (a != null && b != null && (a - b).abs() < 1e-4),
        encode: (v) => v,
      );

  static double? _read() {
    final raw = kitStore.read()['dockGlassRefraction'];
    if (raw is! num || !raw.isFinite) return null;
    return raw.toDouble().clamp(0.0, 1.5).toDouble();
  }
}

/// Per-surface (`dock`, `popover`, `menu`, `card`) Liquid Glass optical
/// overrides persisted under `glassSurfaces` in `denial_shell_kit.json`.
///
/// Mirrors macOS 26/27 Tahoe's per-surface glass variants: each tier starts
/// with its macOS-calibrated curve following global [kitGlassFrost],
/// [kitGlassRefraction], [kitGlassRim], and [kitGlassBlur], while allowing
/// independent overrides per surface role.
final KitGlassSurfacesNotifier kitGlassSurfaces = KitGlassSurfacesNotifier._();

class KitGlassSurfacesNotifier
    extends KitStoredValue<Map<KitTier, KitGlassSurfaceOverride>> {
  KitGlassSurfacesNotifier._()
    : super(
        storeKey: 'glassSurfaces',
        initial: _read(),
        normalize: _normalize,
        equals: _mapsEqual,
        encode: _encode,
      );

  static Map<String, KitGlassSurfaceOverride> _readById() {
    final raw = kitStore.read()['glassSurfaceById'];
    if (raw is! Map) return const <String, KitGlassSurfaceOverride>{};
    final out = <String, KitGlassSurfaceOverride>{};
    for (final entry in raw.entries) {
      final k = entry.key?.toString().trim() ?? '';
      if (k.isEmpty) continue;
      final parsed = KitGlassSurfaceOverride.fromJson(entry.value);
      if (parsed.hasOverrides) out[k] = parsed;
    }
    return out;
  }

  Map<String, KitGlassSurfaceOverride> _byId = _readById();

  static Map<KitTier, KitGlassSurfaceOverride> _read() {
    final raw = kitStore.read()['glassSurfaces'];
    if (raw is! Map) return const <KitTier, KitGlassSurfaceOverride>{};
    final out = <KitTier, KitGlassSurfaceOverride>{};
    for (final tier in KitTier.values) {
      final parsed = KitGlassSurfaceOverride.fromJson(raw[tier.name]);
      if (parsed.hasOverrides) out[tier] = parsed;
    }
    return Map<KitTier, KitGlassSurfaceOverride>.unmodifiable(out);
  }

  static Map<KitTier, KitGlassSurfaceOverride> _normalize(
    Map<KitTier, KitGlassSurfaceOverride> next,
  ) {
    final out = <KitTier, KitGlassSurfaceOverride>{};
    for (final tier in KitTier.values) {
      final ov = next[tier]?.normalized();
      if (ov != null && ov.hasOverrides) out[tier] = ov;
    }
    return Map<KitTier, KitGlassSurfaceOverride>.unmodifiable(out);
  }

  static bool _mapsEqual(
    Map<KitTier, KitGlassSurfaceOverride> a,
    Map<KitTier, KitGlassSurfaceOverride> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static Map<String, Map<String, double>> _encode(
    Map<KitTier, KitGlassSurfaceOverride> map,
  ) => <String, Map<String, double>>{
    for (final entry in map.entries)
      if (entry.value.hasOverrides) entry.key.name: entry.value.toJson(),
  };

  /// Returns the active override for [tier] (or [KitGlassSurfaceOverride.empty]).
  KitGlassSurfaceOverride of(KitTier tier) =>
      value[tier] ?? KitGlassSurfaceOverride.empty;

  /// Returns all surfaceIds with explicit per-surface optical overrides.
  List<String> get overriddenSurfaceIds =>
      List<String>.unmodifiable(_byId.keys);

  /// Returns raw per-surface override stored for [surfaceId] without merging
  /// its fallback [KitTier].
  KitGlassSurfaceOverride rawOfSurface(String surfaceId) =>
      _byId[surfaceId.trim()] ?? KitGlassSurfaceOverride.empty;

  /// Resolves effective optical overrides for [surfaceId] layered over
  /// [fallbackTier] (zero change when [surfaceId] is null or has no override).
  KitGlassSurfaceOverride ofSurface(String? surfaceId, KitTier fallbackTier) {
    final tierOv = of(fallbackTier);
    final sid = surfaceId?.trim() ?? '';
    if (sid.isEmpty) return tierOv;
    final surfOv = _byId[sid];
    if (surfOv == null || !surfOv.hasOverrides) return tierOv;
    return KitGlassSurfaceOverride(
      frost: surfOv.frost ?? tierOv.frost,
      refraction: surfOv.refraction ?? tierOv.refraction,
      rim: surfOv.rim ?? tierOv.rim,
      blur: surfOv.blur ?? tierOv.blur,
      convexity: surfOv.convexity ?? tierOv.convexity,
    );
  }

  /// Whether any surface has a non-default override (including per-surfaceId
  /// overrides and legacy [kitDockGlassRefraction]).
  bool get hasAnyOverrides =>
      value.values.any((o) => o.hasOverrides) ||
      _byId.values.any((o) => o.hasOverrides) ||
      kitDockGlassRefraction.value != null;

  void _persistById() {
    final encoded = <String, Map<String, double>>{
      for (final e in _byId.entries)
        if (e.value.hasOverrides) e.key: e.value.toJson(),
    };
    kitStore.put('glassSurfaceById', encoded.isEmpty ? null : encoded);
  }

  /// Updates an individual [surfaceId]'s optical override independently from
  /// its [KitTier].
  void updateSurface(
    String surfaceId,
    KitGlassSurfaceOverride Function(KitGlassSurfaceOverride current) change, {
    bool persist = true,
  }) {
    final sid = surfaceId.trim();
    if (sid.isEmpty) return;
    final current = rawOfSurface(sid);
    final updated = change(current).normalized();
    if (updated == current) return;
    final next = Map<String, KitGlassSurfaceOverride>.of(_byId);
    if (updated.isEmpty) {
      next.remove(sid);
    } else {
      next[sid] = updated;
    }
    _byId = next;
    if (persist) _persistById();
    notifyListeners();
  }

  /// Clears per-surface optical overrides for [surfaceId] without touching
  /// global tiers or sibling surfaces.
  void clearSurface(String surfaceId) {
    final sid = surfaceId.trim();
    if (sid.isEmpty || !_byId.containsKey(sid)) return;
    _byId = Map<String, KitGlassSurfaceOverride>.of(_byId)..remove(sid);
    _persistById();
    notifyListeners();
  }

  /// Updates a single [tier]'s override atomically (set [persist] to false
  /// during live slider drags, then call again with `persist: true` on release).
  void updateTier(
    KitTier tier,
    KitGlassSurfaceOverride Function(KitGlassSurfaceOverride current) change, {
    bool persist = true,
  }) {
    final next = Map<KitTier, KitGlassSurfaceOverride>.of(value);
    final updated = change(of(tier)).normalized();
    if (updated.isEmpty) {
      next.remove(tier);
    } else {
      next[tier] = updated;
    }
    if (persist) {
      commitValue(next);
    } else {
      previewValue(next);
    }
    // Keep legacy Dock refraction key in sync when Dock refraction is edited.
    if (tier == KitTier.dock && kitDockGlassRefraction.value != updated.refraction) {
      if (persist) {
        kitDockGlassRefraction.commitValue(updated.refraction);
      } else {
        kitDockGlassRefraction.previewValue(updated.refraction);
      }
    }
  }

  /// Clears all overrides for [tier].
  void clearTier(KitTier tier) {
    if (value.containsKey(tier)) {
      final next = Map<KitTier, KitGlassSurfaceOverride>.of(value)
        ..remove(tier);
      value = next;
    }
    if (tier == KitTier.dock && kitDockGlassRefraction.value != null) {
      kitDockGlassRefraction.value = null;
    }
  }

  /// Clears all per-surface overrides across every [KitTier] and surfaceId.
  void clearAll() {
    var cleared = false;
    if (value.isNotEmpty) {
      value = const <KitTier, KitGlassSurfaceOverride>{};
      cleared = true;
    }
    if (_byId.isNotEmpty) {
      _byId = const <String, KitGlassSurfaceOverride>{};
      _persistById();
      cleared = true;
    }
    if (kitDockGlassRefraction.value != null) {
      kitDockGlassRefraction.value = null;
      cleared = true;
    }
    if (cleared) notifyListeners();
  }
}

/// Effective Liquid Glass frost level (`0.0..1.0`) for [tier] / optional [surfaceId].
double kitEffectiveGlassFrost(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).frost ?? kitGlassFrost.value;

/// Effective Liquid Glass edge refraction multiplier (`0.0..1.5`).
double kitEffectiveGlassRefraction(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).refraction ??
    (tier == KitTier.dock ? kitDockGlassRefraction.value : null) ??
    kitGlassRefraction.value;

/// Effective Liquid Glass specular rim multiplier (`0.0..1.5`).
double kitEffectiveGlassRim(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).rim ?? kitGlassRim.value;

/// Effective Liquid Glass backdrop blur multiplier (`0.5..1.5`).
double kitEffectiveGlassBlur(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).blur ?? kitGlassBlur.value;

/// Effective Liquid Glass 3D convex pillow bevel multiplier (`0.0..1.5`).
double kitEffectiveGlassConvexity(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).convexity ??
    kitGlassConvexity.value;

/// Effective Liquid Glass chromatic edge dispersion (`0.0..1.0`).
double kitEffectiveGlassDispersion(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).dispersion ??
    kitGlassDispersion.value;

/// Effective Liquid Glass backdrop saturation multiplier (`0.6..2.0`).
double kitEffectiveGlassSaturation(KitTier tier, {String? surfaceId}) =>
    kitGlassSurfaces.ofSurface(surfaceId, tier).saturation ??
    kitGlassSaturation.value;

/// Resolved 3D convex bevel intensity for Control Centre floating glass modules.
double kitEffectiveControlCenterConvexity() => kitResolveControlCenterConvexity(
  frost: kitEffectiveGlassFrost(KitTier.popover),
  convexityScale: kitEffectiveGlassConvexity(KitTier.popover),
);

/// Resolves macOS Liquid Glass optical parameters for [tier] (and optional
/// [surfaceId]), combining global settings with per-tier and per-surface
/// overrides in [kitGlassSurfaces].
KitLiquidGlassTuning kitResolveEffectiveMacLiquidGlass(
  KitTier tier, {
  String? surfaceId,
  bool dark = false,
  bool controlCenter = false,
  bool systemDark = false,
  bool hudPill = false,
}) {
  final ov = kitGlassSurfaces.ofSurface(surfaceId, tier);
  final tuning = kitResolveMacLiquidGlass(
    frost: kitEffectiveGlassFrost(tier, surfaceId: surfaceId),
    tier: tier,
    dark: dark,
    controlCenter: controlCenter,
    systemDark: systemDark,
    hudPill: hudPill,
    refractionScale: kitEffectiveGlassRefraction(tier, surfaceId: surfaceId),
    rimScale: kitEffectiveGlassRim(tier, surfaceId: surfaceId),
    blurScale: kitEffectiveGlassBlur(tier, surfaceId: surfaceId),
    convexityScale: kitEffectiveGlassConvexity(tier, surfaceId: surfaceId),
    dispersion: kitEffectiveGlassDispersion(tier, surfaceId: surfaceId),
    saturationScale: kitEffectiveGlassSaturation(tier, surfaceId: surfaceId),
  );
  // Allow explicit per-surface convexity override on non-CC surfaces too.
  final explicit = ov.convexity;
  if (explicit == null) return tuning;
  return KitLiquidGlassTuning(
    blurSigma: tuning.blurSigma,
    fillOpacity: tuning.fillOpacity,
    refraction: tuning.refraction,
    dispersion: tuning.dispersion,
    saturation: tuning.saturation,
    tintStrength: tuning.tintStrength,
    thickness: tuning.thickness,
    bevelWidthScale: tuning.bevelWidthScale,
    refractionDepthScale: tuning.refractionDepthScale,
    rimWidth: tuning.rimWidth,
    rimFalloff: tuning.rimFalloff,
    lightIntensity: tuning.lightIntensity,
    edgeStrength: tuning.edgeStrength,
    oppositeLightStrength: tuning.oppositeLightStrength,
    innerRimAlpha: tuning.innerRimAlpha,
    innerRimWidth: tuning.innerRimWidth,
    innerRimTail: tuning.innerRimTail,
    innerRimReach: tuning.innerRimReach,
    outerRimAlpha: tuning.outerRimAlpha,
    outerRimWidth: tuning.outerRimWidth,
    convexity: explicit.clamp(0.0, 1.5).toDouble(),
    bevelDepthPx: tuning.bevelDepthPx,
  );
}

/// Live KDE-style Desktop Edit Mode state shared across Top Bar and Dock.
final ValueNotifier<bool> kitDesktopEditMode = ValueNotifier<bool>(false);

/// Currently selected surface inside Live Desktop Edit Mode (`''`, `'bar'`,
/// `'island'`, `'dock'`, or `'widgets'`).
final ValueNotifier<String> kitDesktopEditSelected = ValueNotifier<String>('');

/// Top Bar multi-monitor visibility scope (`all`, `primaryOnly`,
/// `activeMonitorOnly`) persisted under `barMonitorScope`.
final KitBarMonitorScopeNotifier kitBarMonitorScope =
    KitBarMonitorScopeNotifier._();

class KitBarMonitorScopeNotifier extends KitStoredValue<KitMonitorScope> {
  KitBarMonitorScopeNotifier._()
    : super(
        storeKey: 'barMonitorScope',
        initial: KitMonitorScope.parse(kitStore.read()['barMonitorScope']),
        encode: (v) => v.name,
      );
}

Map<String, T> _readMonitorOverrides<T>(
  String key,
  T Function(Object? raw) parse,
  bool Function(T value) hasOverrides,
) {
  final raw = kitStore.read()[key];
  if (raw is! Map) return Map<String, T>.unmodifiable(<String, T>{});
  final out = <String, T>{};
  for (final entry in raw.entries) {
    if (entry.key is! String || (entry.key as String).trim().isEmpty) continue;
    final parsed = parse(entry.value);
    if (hasOverrides(parsed)) out[(entry.key as String).trim()] = parsed;
  }
  return Map<String, T>.unmodifiable(out);
}

class _KitMonitorOverridesNotifier<T> extends KitStoredValue<Map<String, T>> {
  _KitMonitorOverridesNotifier({
    required super.storeKey,
    required this.empty,
    required T Function(Object? raw) parse,
    required this.normalizeItem,
    required this.hasOverrides,
    required this.isEmpty,
    required Map<String, Object?> Function(T value) toJsonItem,
  }) : super(
         initial: _readMonitorOverrides<T>(storeKey, parse, hasOverrides),
         normalize: (next) {
           final out = <String, T>{};
           for (final entry in next.entries) {
             final k = entry.key.trim();
             final ov = normalizeItem(entry.value);
             if (k.isNotEmpty && hasOverrides(ov)) out[k] = ov;
           }
           return Map<String, T>.unmodifiable(out);
         },
         equals: (a, b) {
           if (a.length != b.length) return false;
           for (final e in a.entries) {
             if (b[e.key] != e.value) return false;
           }
           return true;
         },
         encode: (map) => <String, Map<String, Object?>>{
           for (final e in map.entries)
             if (hasOverrides(e.value)) e.key: toJsonItem(e.value),
         },
       );

  final T empty;
  final T Function(T value) normalizeItem;
  final bool Function(T value) hasOverrides;
  final bool Function(T value) isEmpty;

  T of(String outputName) => value[outputName] ?? empty;

  void updateOutput(String outputName, T Function(T cur) change) {
    final next = Map<String, T>.of(value);
    final updated = normalizeItem(change(of(outputName)));
    if (isEmpty(updated)) {
      next.remove(outputName);
    } else {
      next[outputName] = updated;
    }
    value = next;
  }

  void clearOutput(String outputName) {
    if (!value.containsKey(outputName)) return;
    value = Map<String, T>.of(value)..remove(outputName);
  }

  void clearAll() {
    if (value.isNotEmpty) value = Map<String, T>.unmodifiable(<String, T>{});
  }
}

/// Whether primary surface configuration is synced across all displays (`true`)
/// or allows independent per-monitor customization (`false`).
final KitStoredValue<bool> kitMonitorSyncEnabled = KitStoredValue<bool>(
  storeKey: 'monitor_sync_enabled',
  initial: kitStore.read()['monitor_sync_enabled'] != false,
  encode: (v) => v,
);

/// Per-monitor layout overrides for `denial_topbar`, keyed by Wayland output
/// name (`DP-1`, `eDP-1`, ...), persisted under `barMonitorOverrides`.
final KitBarMonitorOverridesNotifier kitBarMonitorOverrides =
    KitBarMonitorOverridesNotifier._();

class KitBarMonitorOverridesNotifier
    extends _KitMonitorOverridesNotifier<KitBarMonitorOverride> {
  KitBarMonitorOverridesNotifier._()
    : super(
        storeKey: 'barMonitorOverrides',
        empty: KitBarMonitorOverride.empty,
        parse: KitBarMonitorOverride.fromJson,
        normalizeItem: (v) => v.normalized(),
        hasOverrides: (v) => v.hasOverrides,
        isEmpty: (v) => v.isEmpty,
        toJsonItem: (v) => v.toJson(),
      );
}

/// Per-monitor overrides for `denial_dock`, keyed by output name, persisted
/// under `dockMonitorOverrides`.
final KitDockMonitorOverridesNotifier kitDockMonitorOverrides =
    KitDockMonitorOverridesNotifier._();

class KitDockMonitorOverridesNotifier
    extends _KitMonitorOverridesNotifier<KitDockMonitorOverride> {
  KitDockMonitorOverridesNotifier._()
    : super(
        storeKey: 'dockMonitorOverrides',
        empty: KitDockMonitorOverride.empty,
        parse: KitDockMonitorOverride.fromJson,
        normalizeItem: (v) => v.normalized(),
        hasOverrides: (v) => v.hasOverrides,
        isEmpty: (v) => v.isEmpty,
        toJsonItem: (v) => v.toJson(),
      );
}

/// Per-monitor overrides for Dynamic Island (`island.host`), keyed by output
/// name, persisted under `islandMonitorOverrides`.
final KitIslandMonitorOverridesNotifier kitIslandMonitorOverrides =
    KitIslandMonitorOverridesNotifier._();

class KitIslandMonitorOverridesNotifier
    extends _KitMonitorOverridesNotifier<KitIslandMonitorOverride> {
  KitIslandMonitorOverridesNotifier._()
    : super(
        storeKey: 'islandMonitorOverrides',
        empty: KitIslandMonitorOverride.empty,
        parse: KitIslandMonitorOverride.fromJson,
        normalizeItem: (v) => v.normalized(),
        hasOverrides: (v) => v.hasOverrides,
        isEmpty: (v) => v.isEmpty,
        toJsonItem: (v) => v.toJson(),
      );
}

/// Optional shell UI scale override (`null` follows the system display scale).
final KitShellScaleNotifier kitShellScale = KitShellScaleNotifier._();

class KitShellScaleNotifier extends KitStoredValue<double?> {
  KitShellScaleNotifier._()
    : super(
        storeKey: 'shellScale',
        initial: _read(),
        normalize: (next) => next == null || !next.isFinite
            ? null
            : next.clamp(0.75, 1.50).toDouble(),
        encode: (v) => v,
      );

  static double? _read() {
    final raw = kitStore.read()['shellScale'];
    if (raw is! num || !raw.isFinite) return null;
    return raw.toDouble().clamp(0.75, 1.50).toDouble();
  }
}

/// Effective shell UI scale active for the subtree below [ShellScaleViewport].
class KitScaleScope extends InheritedWidget {
  const KitScaleScope({
    required this.effectiveScale,
    required super.child,
    super.key,
  });

  final double effectiveScale;

  static double? maybeEffectiveOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<KitScaleScope>();
    return scope?.effectiveScale;
  }

  static double effectiveOf(BuildContext context) =>
      maybeEffectiveOf(context) ?? 1.0;

  @override
  bool updateShouldNotify(KitScaleScope oldWidget) =>
      effectiveScale != oldWidget.effectiveScale;
}

class KitDockNotifier extends KitStoredValue<bool> {
  KitDockNotifier._()
    : super(
        storeKey: 'dock',
        initial: KitStore.dockOf(kitStore.read()),
        encode: (v) => v,
      );
}

/// Opt-in flag to write active semantic theme tokens to
/// `$XDG_CACHE_HOME/denial/palette.json` and `palette.css` on theme updates.
final KitStoredValue<bool> kitPaletteExportEnabled = KitStoredValue<bool>(
  storeKey: 'paletteExport',
  initial: kitStore.read()['paletteExport'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Optional detached shell command run after exporting the live palette files.
final KitStoredValue<String> kitPaletteExportHook = KitStoredValue<String>(
  storeKey: 'paletteExportHook',
  initial: KitStore.textOf(kitStore.read(), 'paletteExportHook') ?? '',
  encode: (v) => v,
  rebuildShell: false,
);

/// Opt-in set of external app IDs (`kitty`, `alacritty`, `ghostty`, `foot`,
/// `wezterm`, `gtk3`, `gtk4`, `qt`, `btop`, `fuzzel`, `rofi`, `hyprland`,
/// `niri`) whose rendered palette templates are deployed directly to their real
/// `~/.config/...` directories with automatic timestamped backup.
final KitStoredValue<Set<String>> kitPaletteDeployApps =
    KitStoredValue<Set<String>>(
      storeKey: 'paletteDeployApps',
      initial: (() {
        final raw = kitStore.read()['paletteDeployApps'];
        if (raw is! List) return <String>{};
        return <String>{for (final e in raw) e.toString()};
      })(),
      encode: (v) => v.toList()..sort(),
      rebuildShell: false,
    );

/// Opt-in set of external app IDs with marked-block host config include
/// injection (`~/.config/...` `# >>> denial-palette >>>` block).
final KitStoredValue<Set<String>> kitPaletteInjectApps =
    KitStoredValue<Set<String>>(
      storeKey: 'paletteInjectApps',
      initial: (() {
        final raw = kitStore.read()['paletteInjectApps'];
        if (raw is! List) return <String>{};
        return <String>{for (final e in raw) e.toString()};
      })(),
      encode: (v) => v.toList()..sort(),
      rebuildShell: false,
    );

/// Whether opted-in per-app palette deployment creates symlinks to the cache
/// directory (`true`) instead of atomic file copies (`false`).
final KitStoredValue<bool> kitPaletteDeployUseSymlink = KitStoredValue<bool>(
  storeKey: 'paletteDeployUseSymlink',
  initial: kitStore.read()['paletteDeployUseSymlink'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Opt-in sync of `org.gnome.desktop.interface color-scheme` (`prefer-dark` /
/// `prefer-light`) via `gsettings` whenever theme brightness changes.
final KitStoredValue<bool> kitPaletteSyncGsettings = KitStoredValue<bool>(
  storeKey: 'paletteSyncGsettings',
  initial: kitStore.read()['paletteSyncGsettings'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Whether palette export sends live reload signals (USR1/USR2/IPC) to
/// deployed or injected running applications.
final KitStoredValue<bool> kitPaletteReloadSignals = KitStoredValue<bool>(
  storeKey: 'paletteReloadSignals',
  initial: kitStore.read()['paletteReloadSignals'] != false,
  encode: (v) => v,
  rebuildShell: false,
);

/// Optional custom user template directory path for 24-app palette export
/// (empty uses `$XDG_CONFIG_HOME/denial/templates/`).
final KitStoredValue<String> kitPaletteCustomTemplatesDir =
    KitStoredValue<String>(
      storeKey: 'paletteCustomTemplatesDir',
      initial:
          KitStore.textOf(kitStore.read(), 'paletteCustomTemplatesDir') ?? '',
      encode: (v) => v,
      rebuildShell: false,
    );

/// Whether `KitRequests.triggerSearch` / Dock launcher opens the built-in Omni
/// Launcher (`true`, default) instead of falling back to host `toggleLauncher()`.
final KitStoredValue<bool> kitUseBuiltinOmniLauncher = KitStoredValue<bool>(
  storeKey: 'useBuiltinOmniLauncher',
  initial: kitStore.read()['useBuiltinOmniLauncher'] != false,
  encode: (v) => v,
  rebuildShell: false,
);

/// Visual skin preference for the built-in Omni Launcher:
/// `'auto'`, `'spotlight'`, `'bento'`, or `'grid'`.
final KitStoredValue<String> kitOmniLauncherSkin = KitStoredValue<String>(
  storeKey: 'omniLauncherSkin',
  initial: _normalizeOmniSkin(
    KitStore.textOf(kitStore.read(), 'omniLauncherSkin'),
  ),
  normalize: _normalizeOmniSkin,
  encode: (v) => v,
  rebuildShell: false,
);

String _normalizeOmniSkin(String? raw) => switch (raw?.trim().toLowerCase()) {
  'spotlight' => 'spotlight',
  'bento' => 'bento',
  'grid' => 'grid',
  _ => 'auto',
};

/// Action invoked when clicking the Dock's Launcher / Applications button:
/// `'launchpad'` (classic full-screen Launchpad), `'spotlight_apps'` (macOS 26
/// Ctrl+1 Applications grid), `'system_launcher'` (host `denial_launcher`), or
/// `'spotlight'` (bare Spotlight Search).
final KitStoredValue<String> kitDockLauncherAction = KitStoredValue<String>(
  storeKey: 'dockLauncherAction',
  initial: _normalizeDockLauncherAction(
    KitStore.textOf(kitStore.read(), 'dockLauncherAction'),
  ),
  normalize: _normalizeDockLauncherAction,
  encode: (v) => v,
  rebuildShell: false,
);

String _normalizeDockLauncherAction(String? raw) =>
    switch (raw?.trim().toLowerCase()) {
      'spotlight_apps' => 'spotlight_apps',
      'system_launcher' => 'system_launcher',
      'spotlight' => 'spotlight',
      _ => 'launchpad',
    };

/// Whether timed automatic wallpaper rotation is active.
final KitStoredValue<bool> kitWallpaperRotateEnabled = KitStoredValue<bool>(
  storeKey: 'wallpaperRotateEnabled',
  initial: kitStore.read()['wallpaperRotateEnabled'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Interval in minutes for automatic wallpaper rotation (`5`, `15`, `30`, `60`).
final KitStoredValue<int> kitWallpaperRotateMinutes = KitStoredValue<int>(
  storeKey: 'wallpaperRotateMinutes',
  initial: (() {
    final raw = kitStore.read()['wallpaperRotateMinutes'];
    return raw is num && raw.isFinite ? raw.round().clamp(1, 1440) : 15;
  })(),
  normalize: (v) => v.clamp(1, 1440),
  encode: (v) => v,
  rebuildShell: false,
);

/// Whether automatic wallpaper rotation picks a random candidate instead of
/// advancing sequentially.
final KitStoredValue<bool> kitWallpaperShuffle = KitStoredValue<bool>(
  storeKey: 'wallpaperShuffle',
  initial: kitStore.read()['wallpaperShuffle'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Target Wayland output name for wallpaper selection/rotation (`''` = all displays).
final KitStoredValue<String> kitWallpaperTargetOutput = KitStoredValue<String>(
  storeKey: 'wallpaperTargetOutput',
  initial:
      KitStore.textOf(kitStore.read(), 'wallpaperTargetOutput')?.trim() ?? '',
  normalize: (v) => v.trim(),
  encode: (v) => v,
  rebuildShell: false,
);

/// Whether the zero-idle dynamic/video wallpaper handshake protocol is active.
final KitStoredValue<bool> kitDynamicWallpaperEnabled = KitStoredValue<bool>(
  storeKey: 'dynamicWallpaperEnabled',
  initial: kitStore.read()['dynamicWallpaperEnabled'] == true,
  encode: (v) => v,
  rebuildShell: false,
);

/// Interactive 4-corner hot-corner action bindings (`topLeft`, `topRight`,
/// `bottomLeft`, `bottomRight`, optional `dwellMs` and `sizePx`).
final KitStoredValue<Map<String, Object?>> kitHotCorners =
    KitStoredValue<Map<String, Object?>>(
      storeKey: 'hotCorners',
      initial: (() {
        final raw = kitStore.read()['hotCorners'];
        return raw is Map
            ? Map<String, Object?>.unmodifiable(
                <String, Object?>{
                  for (final e in raw.entries) e.key.toString(): e.value,
                },
              )
            : const <String, Object?>{};
      })(),
      normalize: (v) => Map<String, Object?>.unmodifiable(v),
      encode: (v) => v,
      rebuildShell: false,
    );

extension KitThemeAccent on ShellThemeData {
  /// The accent of the look in force: the shell's, or the look's own.
  Color get kitAccent => kitStyle.value.accent(this);
}

/// Optional runtime override for the active decorated window frame, set by an
/// active `ShellManifest.windowFrame`, a desktop pack's `window_frame.json`, or
/// a single-slot `windowFrame` module pack.
final ValueNotifier<KitWindowFrameSpec?> kitWindowFrameOverride =
    ValueNotifier<KitWindowFrameSpec?>(null);
