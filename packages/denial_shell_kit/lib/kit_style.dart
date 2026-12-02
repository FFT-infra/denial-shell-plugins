import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kit_action_registry.dart';
import 'kit_event_hooks.dart';
import 'kit_look.dart';
import 'kit_look_motion.dart';
import 'kit_material.dart';
import 'kit_monitor_overrides.dart';
import 'kit_motion_pace.dart';
import 'kit_palette.dart';
import 'kit_panel_style.dart';
import 'kit_presets.dart';
import 'kit_store.dart';
import 'shell_preset.dart';

export 'kit_look.dart'
    show
        KitAccentSource,
        KitAppearance,
        KitBorderTone,
        KitIconTint,
        KitLook,
        KitPanelEntry;
export 'kit_look_motion.dart' show KitLookMotion, KitSpringTuning;
export 'kit_material.dart'
    show KitGlassPreset, KitGlassSurfaceOverride, KitSurfaceMode;
export 'kit_monitor_overrides.dart'
    show KitBarMonitorOverride, KitDockMonitorOverride, KitMonitorScope;
export 'kit_panel_style.dart'
    show
        KitDockLauncherIcon,
        KitNcLayout,
        KitPanelStyle,
        KitShellArchetype,
        KitSliderVariant,
        KitSwitchVariant,
        KitWidgetStyle;
export 'kit_store.dart' show resolveKitScale;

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

  /// The looks the shell has always had, which a short row of choices can
  /// hold.
  static const List<KitStyle> presets = <KitStyle>[denial, mac, soft, terminal];

  /// Every look that ships.
  static final List<KitStyle> builtins = List<KitStyle>.unmodifiable(<KitStyle>[
    ...presets,
    for (final look in KitLook.builtins.skip(presets.length)) KitStyle(look),
  ]);

  /// The looks the user made.
  static List<KitStyle> get user => kitLooks.value;

  /// The look called [id], among those that ship and those the user made;
  /// Denial for any other.
  static KitStyle byId(String? id) {
    for (final style in builtins) {
      if (style.id == id) return style;
    }
    for (final style in kitLooks.value) {
      if (style.id == id) return style;
    }
    return denial;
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

  /// Whether Dock context menus use flat hairline chrome without bubble tails.
  bool get flatDockMenu => look.flatDockMenu ?? look.archetype.flatDockMenu;

  /// Whether Control Centre shows the session power row unless overridden by BarSettings.
  bool get ccShowPowerRow => look.ccShowPowerRow;

  /// Active Liquid Glass optical preset (`system`, `clear`, `tinted`, `custom`).
  KitGlassPreset get glassPreset => kitGlassPreset.value;

  /// Whether Liquid Glass surfaces should follow Denial's native `theme.glass`
  /// directly rather than the plugin's continuous Clear-to-Tinted curve.
  ///
  /// The Denial look always follows native system glass; macOS and other looks
  /// default to the plugin's tuned Liquid Glass curve unless the user turns on
  /// [kitGlassFollowSystem].
  bool get usesSystemGlass =>
      archetype == KitShellArchetype.denial || kitGlassFollowSystem.value;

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

  /// The tones of the look's palette under [theme]'s appearance; null for a
  /// look that takes the shell's colours.
  KitTones? tones(ShellThemeData theme) =>
      look.palette?.of(dark: dark(theme));

  static ShellThemeData? _themedFrom;
  static KitLook? _themedLook;
  static KitSurfaceMode? _themedMode;
  static Brightness? _themedBrightness;
  static ShellThemeData? _themed;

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
    if (look.palette == null &&
        look.appearance == KitAppearance.system &&
        dark == (theme.brightness == Brightness.dark)) {
      return theme;
    }
    final activeMode = surfaceMode;
    final desiredBrightness = dark ? Brightness.dark : Brightness.light;
    if (identical(theme, _themedFrom) &&
        identical(look, _themedLook) &&
        activeMode == _themedMode &&
        desiredBrightness == _themedBrightness) {
      return _themed!;
    }
    final base = dark == (theme.brightness == Brightness.dark)
        ? theme.colors
        : dark
        ? ShellColorScheme.dark
        : ShellColorScheme.light;
    final tones = look.palette?.of(dark: dark);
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
    _themedFrom = theme;
    _themedLook = look;
    _themedMode = activeMode;
    _themedBrightness = desiredBrightness;
    return _themed = next;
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
    switch (look.accentSource) {
      case KitAccentSource.fixed:
        return fixedAccent;
      case KitAccentSource.palette:
        final tones = look.palette?.of(dark: dark);
        return tones == null ? null : Color(0xff000000 | tones.accent);
      case KitAccentSource.wallpaper:
        return null;
    }
  }

  Color accent(ShellThemeData theme) => _own(theme) ?? theme.accent;

  /// Ink on an accent fill.
  Color onAccent(ShellThemeData theme) {
    switch (look.accentSource) {
      case KitAccentSource.fixed:
        // White on a colour dark enough to carry it, as on the system blue.
        return fixedAccent!.computeLuminance() < 0.5
            ? const Color(0xffffffff)
            : const Color(0xff141414);
      case KitAccentSource.palette:
        final tones = this.tones(theme);
        if (tones != null) return Color(0xff000000 | tones.onAccent);
      case KitAccentSource.wallpaper:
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
class KitThemed extends StatelessWidget {
  const KitThemed({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final themed = KitStyle.of(context).themed(theme);
    // The same widgets whatever the look, so going from a look with a
    // palette to one without keeps the state of everything below.
    return ShellTheme(
      data: themed,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: identical(themed, theme) ? null : themed.colors.textPrimary,
        ),
        child: child,
      ),
    );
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
    : super(KitStyle.byId(KitStore.textOf(kitStore.read(), 'style')));

  /// The id of the look the user chose, which a look being tried out in the
  /// editor stands in front of.
  late String _chosen = value.id;

  /// The id of the look that is kept, whatever is being tried out.
  String get chosen => _chosen;

  /// Switches the look and remembers it.
  void choose(KitStyle style) {
    final kept = style.id == _chosen;
    if (kept && identical(style, value)) return;
    _chosen = style.id;
    value = style;
    _rebuildEverything();
    if (!kept) kitStore.put('style', style.id);
  }

  /// Draws [style] without keeping it, for an editor to show what it holds;
  /// null goes back to the look that was chosen.
  void preview(KitStyle? style) {
    final next = style ?? KitStyle.byId(_chosen);
    if (identical(next, value)) return;
    final same = next.look == value.look;
    value = next;
    if (!same) _rebuildEverything();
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
      for (final style in KitStyle.builtins) style.id,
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

  /// Drops the look called [id]. When it was in force the shell goes to the
  /// look it was made from.
  void remove(String id) {
    final gone = value.where((one) => one.id == id).firstOrNull;
    if (gone == null) return;
    _write(<KitStyle>[
      for (final one in value)
        if (one.id != id) one,
    ]);
    if (kitStyle.chosen == id) kitStyle.choose(KitStyle.byId(gone.look.base));
    // A preset the user saved over this look goes to the look it was made
    // from, rather than silently to Denial's the next time it is applied.
    for (final preset in kitPresets.value) {
      if (preset.look == id) {
        kitPresets.save(
          preset.renamed(look: KitStyle.byId(gone.look.base).id),
          keepMemory: true,
        );
      }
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
  static const double defaultValue = 0.0;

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

  /// Whether any surface has a non-default override (including legacy
  /// [kitDockGlassRefraction]).
  bool get hasAnyOverrides =>
      value.values.any((o) => o.hasOverrides) ||
      kitDockGlassRefraction.value != null;

  /// Updates a single [tier]'s override atomically.
  void updateTier(
    KitTier tier,
    KitGlassSurfaceOverride Function(KitGlassSurfaceOverride current) change,
  ) {
    final next = Map<KitTier, KitGlassSurfaceOverride>.of(value);
    final updated = change(of(tier)).normalized();
    if (updated.isEmpty) {
      next.remove(tier);
    } else {
      next[tier] = updated;
    }
    value = next;
    // Keep legacy Dock refraction key in sync when Dock refraction is edited.
    if (tier == KitTier.dock && kitDockGlassRefraction.value != updated.refraction) {
      kitDockGlassRefraction.value = updated.refraction;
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

  /// Clears all per-surface overrides across every [KitTier].
  void clearAll() {
    if (value.isNotEmpty) {
      value = const <KitTier, KitGlassSurfaceOverride>{};
    }
    if (kitDockGlassRefraction.value != null) {
      kitDockGlassRefraction.value = null;
    }
  }
}

/// Effective Liquid Glass frost level (`0.0..1.0`) for [tier].
double kitEffectiveGlassFrost(KitTier tier) =>
    kitGlassSurfaces.of(tier).frost ?? kitGlassFrost.value;

/// Effective Liquid Glass edge refraction multiplier (`0.0..1.5`) for [tier].
double kitEffectiveGlassRefraction(KitTier tier) =>
    kitGlassSurfaces.of(tier).refraction ??
    (tier == KitTier.dock ? kitDockGlassRefraction.value : null) ??
    kitGlassRefraction.value;

/// Effective Liquid Glass specular rim multiplier (`0.0..1.5`) for [tier].
double kitEffectiveGlassRim(KitTier tier) =>
    kitGlassSurfaces.of(tier).rim ?? kitGlassRim.value;

/// Effective Liquid Glass backdrop blur multiplier (`0.5..1.5`) for [tier].
double kitEffectiveGlassBlur(KitTier tier) =>
    kitGlassSurfaces.of(tier).blur ?? kitGlassBlur.value;

/// Resolves macOS 26/27 Liquid Glass optical parameters for [tier], combining
/// global Liquid Glass settings with any per-surface overrides in
/// [kitGlassSurfaces].
KitLiquidGlassTuning kitResolveEffectiveMacLiquidGlass(
  KitTier tier, {
  bool dark = false,
}) => kitResolveMacLiquidGlass(
  frost: kitEffectiveGlassFrost(tier),
  tier: tier,
  dark: dark,
  refractionScale: kitEffectiveGlassRefraction(tier),
  rimScale: kitEffectiveGlassRim(tier),
  blurScale: kitEffectiveGlassBlur(tier),
);

/// Live KDE-style Desktop Edit Mode state shared across Top Bar and Dock.
final ValueNotifier<bool> kitDesktopEditMode = ValueNotifier<bool>(false);

/// Currently selected surface inside Live Desktop Edit Mode (`'bar'` or `'dock'`).
final ValueNotifier<String> kitDesktopEditSelected = ValueNotifier<String>(
  'bar',
);

/// Customizable modular context-menu action bindings (`'bar'` and `'dock'`)
/// persisted under `contextMenuActions` in `denial_shell_kit.json`.
final KitContextMenuActionsNotifier kitContextMenuActions =
    KitContextMenuActionsNotifier._();

class KitContextMenuActionsNotifier
    extends KitStoredValue<Map<String, List<KitActionBinding>>> {
  KitContextMenuActionsNotifier._()
    : super(
        storeKey: 'contextMenuActions',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
      );

  static Map<String, List<KitActionBinding>> _read() {
    final raw = kitStore.read()['contextMenuActions'];
    if (raw is! Map) return const <String, List<KitActionBinding>>{};
    final out = <String, List<KitActionBinding>>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! List) continue;
      final list = <KitActionBinding>[
        for (final item in entry.value as List)
          if (!KitActionBinding.fromJson(item).isNone)
            KitActionBinding.fromJson(item),
      ];
      if (list.isNotEmpty) {
        out[entry.key as String] = List<KitActionBinding>.unmodifiable(list);
      }
    }
    return Map<String, List<KitActionBinding>>.unmodifiable(out);
  }

  static Map<String, List<KitActionBinding>> _normalize(
    Map<String, List<KitActionBinding>> next,
  ) {
    final out = <String, List<KitActionBinding>>{};
    for (final entry in next.entries) {
      final clean = <KitActionBinding>[
        for (final b in entry.value)
          if (!b.isNone) b,
      ];
      if (clean.isNotEmpty) {
        out[entry.key] = List<KitActionBinding>.unmodifiable(clean);
      }
    }
    return Map<String, List<KitActionBinding>>.unmodifiable(out);
  }

  static bool _equal(
    Map<String, List<KitActionBinding>> a,
    Map<String, List<KitActionBinding>> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      for (var i = 0; i < other.length; i++) {
        if (other[i] != entry.value[i]) return false;
      }
    }
    return true;
  }

  static Map<String, List<Map<String, Object?>>> _encode(
    Map<String, List<KitActionBinding>> map,
  ) => <String, List<Map<String, Object?>>>{
    for (final entry in map.entries)
      if (entry.value.isNotEmpty)
        entry.key: <Map<String, Object?>>[for (final b in entry.value) b.toJson()],
  };

  List<KitActionBinding> forSurface(String surface) =>
      value[surface] ?? const <KitActionBinding>[];

  void addAction(String surface, KitActionBinding binding) {
    if (binding.isNone) return;
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (list.contains(binding)) return;
    list.add(binding);
    value = <String, List<KitActionBinding>>{...value, surface: list};
  }

  void removeAt(String surface, int index) {
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    final next = Map<String, List<KitActionBinding>>.of(value);
    if (list.isEmpty) {
      next.remove(surface);
    } else {
      next[surface] = list;
    }
    value = next;
  }

  void move(String surface, int from, int to) {
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (from < 0 || from >= list.length || to < 0 || to >= list.length || from == to) {
      return;
    }
    final item = list.removeAt(from);
    list.insert(to, item);
    value = <String, List<KitActionBinding>>{...value, surface: list};
  }

  void clearSurface(String surface) {
    if (!value.containsKey(surface)) return;
    final next = Map<String, List<KitActionBinding>>.of(value)..remove(surface);
    value = next;
  }
}

/// Persisted Noctalia-style event automation hooks (`eventHooks` in
/// `denial_shell_kit.json`), empty by default so idle systems incur zero work.
final KitEventHooksNotifier kitEventHooks = KitEventHooksNotifier._();

class KitEventHooksNotifier extends KitStoredValue<List<KitEventHookRule>> {
  KitEventHooksNotifier._()
    : super(
        storeKey: 'eventHooks',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
        rebuildShell: false,
      );

  static List<KitEventHookRule> _read() {
    final raw = kitStore.read()['eventHooks'];
    if (raw is! List) return const <KitEventHookRule>[];
    final out = <KitEventHookRule>[];
    for (final item in raw) {
      final parsed = KitEventHookRule.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return List<KitEventHookRule>.unmodifiable(out);
  }

  static List<KitEventHookRule> _normalize(List<KitEventHookRule> next) {
    final seen = <String>{};
    final out = <KitEventHookRule>[];
    for (final rule in next) {
      if (rule.binding.isNone || !seen.add(rule.id)) continue;
      out.add(rule);
    }
    return List<KitEventHookRule>.unmodifiable(out);
  }

  static bool _equal(List<KitEventHookRule> a, List<KitEventHookRule> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static List<Map<String, Object?>> _encode(List<KitEventHookRule> rules) =>
      <Map<String, Object?>>[for (final r in rules) r.toJson()];

  bool get hasEnabledRules => value.any((r) => r.enabled);

  void addRule(KitEventHookRule rule) {
    final next = List<KitEventHookRule>.of(value);
    final idx = next.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      next[idx] = rule;
    } else {
      next.add(rule);
    }
    value = next;
  }

  void setEnabled(String id, bool enabled) {
    final next = <KitEventHookRule>[
      for (final r in value) r.id == id ? r.copyWith(enabled: enabled) : r,
    ];
    value = next;
  }

  void removeById(String id) {
    final next = <KitEventHookRule>[
      for (final r in value)
        if (r.id != id) r,
    ];
    if (next.length != value.length) value = next;
  }

  void clearAll() {
    if (value.isNotEmpty) value = const <KitEventHookRule>[];
  }
}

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

/// Per-monitor layout overrides for `denial_topbar`, keyed by Wayland output
/// name (`DP-1`, `eDP-1`, …), persisted under `barMonitorOverrides`.
final KitBarMonitorOverridesNotifier kitBarMonitorOverrides =
    KitBarMonitorOverridesNotifier._();

class KitBarMonitorOverridesNotifier
    extends KitStoredValue<Map<String, KitBarMonitorOverride>> {
  KitBarMonitorOverridesNotifier._()
    : super(
        storeKey: 'barMonitorOverrides',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
      );

  static Map<String, KitBarMonitorOverride> _read() {
    final raw = kitStore.read()['barMonitorOverrides'];
    if (raw is! Map) return const <String, KitBarMonitorOverride>{};
    final out = <String, KitBarMonitorOverride>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || (entry.key as String).trim().isEmpty) continue;
      final parsed = KitBarMonitorOverride.fromJson(entry.value);
      if (parsed.hasOverrides) out[(entry.key as String).trim()] = parsed;
    }
    return Map<String, KitBarMonitorOverride>.unmodifiable(out);
  }

  static Map<String, KitBarMonitorOverride> _normalize(
    Map<String, KitBarMonitorOverride> next,
  ) {
    final out = <String, KitBarMonitorOverride>{};
    for (final entry in next.entries) {
      final k = entry.key.trim();
      final ov = entry.value.normalized();
      if (k.isNotEmpty && ov.hasOverrides) out[k] = ov;
    }
    return Map<String, KitBarMonitorOverride>.unmodifiable(out);
  }

  static bool _equal(
    Map<String, KitBarMonitorOverride> a,
    Map<String, KitBarMonitorOverride> b,
  ) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  static Map<String, Map<String, Object?>> _encode(
    Map<String, KitBarMonitorOverride> map,
  ) => <String, Map<String, Object?>>{
    for (final e in map.entries)
      if (e.value.hasOverrides) e.key: e.value.toJson(),
  };

  KitBarMonitorOverride of(String outputName) =>
      value[outputName] ?? KitBarMonitorOverride.empty;

  void updateOutput(
    String outputName,
    KitBarMonitorOverride Function(KitBarMonitorOverride cur) change,
  ) {
    final next = Map<String, KitBarMonitorOverride>.of(value);
    final updated = change(of(outputName)).normalized();
    if (updated.isEmpty) {
      next.remove(outputName);
    } else {
      next[outputName] = updated;
    }
    value = next;
  }

  void clearOutput(String outputName) {
    if (!value.containsKey(outputName)) return;
    value = Map<String, KitBarMonitorOverride>.of(value)..remove(outputName);
  }

  void clearAll() {
    if (value.isNotEmpty) value = const <String, KitBarMonitorOverride>{};
  }
}

/// Per-monitor overrides for `denial_dock`, keyed by output name, persisted
/// under `dockMonitorOverrides`.
final KitDockMonitorOverridesNotifier kitDockMonitorOverrides =
    KitDockMonitorOverridesNotifier._();

class KitDockMonitorOverridesNotifier
    extends KitStoredValue<Map<String, KitDockMonitorOverride>> {
  KitDockMonitorOverridesNotifier._()
    : super(
        storeKey: 'dockMonitorOverrides',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
      );

  static Map<String, KitDockMonitorOverride> _read() {
    final raw = kitStore.read()['dockMonitorOverrides'];
    if (raw is! Map) return const <String, KitDockMonitorOverride>{};
    final out = <String, KitDockMonitorOverride>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || (entry.key as String).trim().isEmpty) continue;
      final parsed = KitDockMonitorOverride.fromJson(entry.value);
      if (parsed.hasOverrides) out[(entry.key as String).trim()] = parsed;
    }
    return Map<String, KitDockMonitorOverride>.unmodifiable(out);
  }

  static Map<String, KitDockMonitorOverride> _normalize(
    Map<String, KitDockMonitorOverride> next,
  ) {
    final out = <String, KitDockMonitorOverride>{};
    for (final entry in next.entries) {
      final k = entry.key.trim();
      final ov = entry.value.normalized();
      if (k.isNotEmpty && ov.hasOverrides) out[k] = ov;
    }
    return Map<String, KitDockMonitorOverride>.unmodifiable(out);
  }

  static bool _equal(
    Map<String, KitDockMonitorOverride> a,
    Map<String, KitDockMonitorOverride> b,
  ) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  static Map<String, Map<String, Object?>> _encode(
    Map<String, KitDockMonitorOverride> map,
  ) => <String, Map<String, Object?>>{
    for (final e in map.entries)
      if (e.value.hasOverrides) e.key: e.value.toJson(),
  };

  KitDockMonitorOverride of(String outputName) =>
      value[outputName] ?? KitDockMonitorOverride.empty;

  void updateOutput(
    String outputName,
    KitDockMonitorOverride Function(KitDockMonitorOverride cur) change,
  ) {
    final next = Map<String, KitDockMonitorOverride>.of(value);
    final updated = change(of(outputName)).normalized();
    if (updated.isEmpty) {
      next.remove(outputName);
    } else {
      next[outputName] = updated;
    }
    value = next;
  }

  void clearOutput(String outputName) {
    if (!value.containsKey(outputName)) return;
    value = Map<String, KitDockMonitorOverride>.of(value)..remove(outputName);
  }

  void clearAll() {
    if (value.isNotEmpty) value = const <String, KitDockMonitorOverride>{};
  }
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

  static double effectiveOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<KitScaleScope>();
    return scope?.effectiveScale ?? 1.0;
  }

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

/// The preset last applied, by id. It only names where the arrangement
/// started from; the look and the bar's own settings are what is drawn.
final KitPresetNotifier kitPreset = KitPresetNotifier._();

class KitPresetNotifier extends KitStoredValue<String> {
  KitPresetNotifier._()
    : super(
        storeKey: 'preset',
        initial: _read(),
        normalize: (next) => ShellPreset.byId(next).id,
        encode: (v) => v,
        rebuildShell: false,
      );

  static String _read() {
    kitPresets.value;
    return ShellPreset.byId(KitStore.textOf(kitStore.read(), 'preset')).id;
  }
}

extension KitThemeAccent on ShellThemeData {
  /// The accent of the look in force: the shell's, or the look's own.
  Color get kitAccent => kitStyle.value.accent(this);
}
