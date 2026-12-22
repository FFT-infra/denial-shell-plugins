import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_store.dart' show KitStore, kitStore;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';

/// Structural tokens translated from upstream Omarchy
/// `default/themed/shell.toml.tpl` and `shell/Commons/Style.qml`.
abstract final class OmarchyMetrics {
  /// `[bar] size-horizontal = 26`; the hosted strip adds the 2px popup border.
  static const double barHeight = 26.0;

  /// Manifest edge thickness: 26px strip plus the crisp 2px bottom line.
  static const double barThickness = 28.0;

  /// `[spacing]` scale: xxs 2, xs 3, sm 4, md 6, lg 8, xl 10, xxl 12,
  /// xxxl 14, huge 18.
  static const double spaceXxs = 2.0;
  static const double spaceXs = 3.0;
  static const double spaceSm = 4.0;
  static const double spaceMd = 6.0;
  static const double spaceLg = 8.0;
  static const double spaceXl = 10.0;
  static const double spaceXxl = 12.0;
  static const double spaceXxxl = 14.0;
  static const double spaceHuge = 18.0;

  /// `control-height = 28`, `popup-padding = 14`, `panel-padding = 18`.
  static const double controlHeight = 28.0;
  static const double popupPadding = 14.0;
  static const double panelPadding = 18.0;

  /// `[font] base-size = 12` with the 0.833/0.917/1.0/1.083/1.167/1.333
  /// scale.
  static const double fontCaption = 10.0;
  static const double fontSmall = 11.0;
  static const double fontBody = 12.0;
  static const double fontSubtitle = 13.0;
  static const double fontTitle = 14.0;
  static const double fontHeading = 16.0;

  /// Control chrome line widths from `[controls]`: 1px normal, 2px popups.
  static const double controlBorder = 1.0;
  static const double popupBorder = 2.0;

  /// `Style.duration` bases: the shell's own 120/180/250ms steps.
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 250);

  /// `Style.easeOut` is cubic-bezier(0.23, 1, 0.32, 1).
  static const Cubic easeOut = Cubic(0.23, 1.0, 0.32, 1.0);

  /// SwayOSD geometry: `pad = 16`, `gap = 16`, `barWidth = 142`, bottom
  /// margin `67`.
  static const double osdPadding = 16.0;
  static const double osdGap = 16.0;
  static const double osdBarWidth = 142.0;
  static const double osdBottomMargin = 67.0;

  /// Walker launcher card: 560px wide, 520px tall, 2px accent border.
  static const double menuWidth = 560.0;
  static const double menuMaxHeight = 520.0;

  /// Control Centre and notification card widths from the manifest.
  static const double controlCenterWidth = 360.0;
  static const double notificationsWidth = 380.0;
}

/// One appearance's colours for an Omarchy theme, derived from its upstream
/// `themes/<name>/colors.toml`.
class OmarchyTones {
  const OmarchyTones({
    required this.background,
    required this.surface,
    required this.raised,
    required this.selection,
    required this.muted,
    required this.text,
    required this.subtext,
    required this.faint,
    required this.outline,
    required this.accent,
    required this.onAccent,
  });

  final int background;
  final int surface;
  final int raised;
  final int selection;
  final int muted;
  final int text;
  final int subtext;
  final int faint;
  final int outline;
  final int accent;
  final int onAccent;
}

/// Terminal ANSI accents each theme carries beside its core tones.
class OmarchyAccents {
  const OmarchyAccents({
    required this.red,
    required this.yellow,
    required this.green,
    required this.cyan,
    required this.orange,
  });

  final int red;
  final int yellow;
  final int green;
  final int cyan;
  final int orange;
}

/// Which appearance a theme is authored in. Light themes (Catppuccin Latte,
/// Rosé Pine, Tokyo Night Day) keep their light tones even when the shell is
/// dark; dark themes follow the shell's appearance.
enum OmarchyThemeMode { dark, light }

/// One entry of Omarchy's ten-theme system.
class OmarchyThemeEntry {
  const OmarchyThemeEntry({
    required this.id,
    required this.label,
    required this.zhLabel,
    required this.mode,
    required this.dark,
    required this.light,
    required this.accents,
    this.paletteId,
  });

  final String id;
  final String label;
  final String zhLabel;
  final OmarchyThemeMode mode;
  final OmarchyTones dark;
  final OmarchyTones light;
  final OmarchyAccents accents;

  /// The `KitPalette` id the shell-wide palette override follows, or null for
  /// themes that only exist inside this pack.
  final String? paletteId;

  OmarchyTones tones({required bool dark}) =>
      dark ? this.dark : light;
}

/// The ten official Omarchy themes. Values come from
/// `refs/topbar-refs/omarchy/themes/*/colors.toml`; Tokyo Night Day has no
/// upstream file in this snapshot and uses the canonical day palette that
/// matches `KitPalette.tokyoNight.light`.
abstract final class OmarchyThemes {
  static const OmarchyThemeEntry tokyoNight = OmarchyThemeEntry(
    id: 'tokyo-night',
    label: 'Tokyo Night',
    zhLabel: '东京夜景',
    mode: OmarchyThemeMode.dark,
    paletteId: 'tokyo-night',
    dark: OmarchyTones(
      background: 0x1a1b26,
      surface: 0x24283b,
      raised: 0x292e42,
      selection: 0x292e42,
      muted: 0x414868,
      text: 0xa9b1d6,
      subtext: 0xb4bee6,
      faint: 0x565f89,
      outline: 0x414868,
      accent: 0x7aa2f7,
      onAccent: 0x13141c,
    ),
    light: OmarchyTones(
      background: 0xd0d5e3,
      surface: 0xe1e2e7,
      raised: 0xc4c8da,
      selection: 0xc4c8da,
      muted: 0xa8aecb,
      text: 0x3760bf,
      subtext: 0x6172b0,
      faint: 0x848cb5,
      outline: 0xa8aecb,
      accent: 0x2e7de9,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xf7768e,
      yellow: 0xe0af68,
      green: 0x9ece6a,
      cyan: 0x449dab,
      orange: 0xeb927b,
    ),
  );

  static const OmarchyThemeEntry catppuccin = OmarchyThemeEntry(
    id: 'catppuccin',
    label: 'Catppuccin',
    zhLabel: '猫布奇诺',
    mode: OmarchyThemeMode.dark,
    paletteId: 'catppuccin',
    dark: OmarchyTones(
      background: 0x1e1e2e,
      surface: 0x313244,
      raised: 0x45475a,
      selection: 0x45475a,
      muted: 0x585b70,
      text: 0xcdd6f4,
      subtext: 0xbac2de,
      faint: 0x6c7086,
      outline: 0x585b70,
      accent: 0x89b4fa,
      onAccent: 0x161622,
    ),
    light: OmarchyTones(
      background: 0xdce0e8,
      surface: 0xeff1f5,
      raised: 0xccd0da,
      selection: 0xccd0da,
      muted: 0xbcc0cc,
      text: 0x4c4f69,
      subtext: 0x6c6f85,
      faint: 0x9ca0b0,
      outline: 0xbcc0cc,
      accent: 0x8839ef,
      onAccent: 0xeff1f5,
    ),
    accents: OmarchyAccents(
      red: 0xf38ba8,
      yellow: 0xf9e2af,
      green: 0xa6e3a1,
      cyan: 0x94e2d5,
      orange: 0xf6b6ab,
    ),
  );

  static const OmarchyThemeEntry gruvbox = OmarchyThemeEntry(
    id: 'gruvbox',
    label: 'Gruvbox',
    zhLabel: '格鲁夫',
    mode: OmarchyThemeMode.dark,
    paletteId: 'gruvbox',
    dark: OmarchyTones(
      background: 0x282828,
      surface: 0x3c3836,
      raised: 0x504945,
      selection: 0x504945,
      muted: 0x665c54,
      text: 0xd4be98,
      subtext: 0xbdae93,
      faint: 0x7c6f64,
      outline: 0x665c54,
      accent: 0x7daea3,
      onAccent: 0x1e1e1e,
    ),
    light: OmarchyTones(
      background: 0xf2e5bc,
      surface: 0xfbf1c7,
      raised: 0xebdbb2,
      selection: 0xebdbb2,
      muted: 0xd5c4a1,
      text: 0x3c3836,
      subtext: 0x665c54,
      faint: 0x928374,
      outline: 0xd5c4a1,
      accent: 0xb57614,
      onAccent: 0x1d2021,
    ),
    accents: OmarchyAccents(
      red: 0xea6962,
      yellow: 0xd8a657,
      green: 0xa9b665,
      cyan: 0x89b482,
      orange: 0xe1875c,
    ),
  );

  static const OmarchyThemeEntry everforest = OmarchyThemeEntry(
    id: 'everforest',
    label: 'Everforest',
    zhLabel: '常青森林',
    mode: OmarchyThemeMode.dark,
    paletteId: 'everforest',
    dark: OmarchyTones(
      background: 0x2d353b,
      surface: 0x343f44,
      raised: 0x3d484d,
      selection: 0x3d484d,
      muted: 0x475258,
      text: 0xd3c6aa,
      subtext: 0x9da9a0,
      faint: 0x4f585e,
      outline: 0x475258,
      accent: 0x7fbbb3,
      onAccent: 0x21272c,
    ),
    light: OmarchyTones(
      background: 0xf4f0d9,
      surface: 0xfdf6e3,
      raised: 0xefebd4,
      selection: 0xefebd4,
      muted: 0xe0dcc7,
      text: 0x5c6a72,
      subtext: 0x829181,
      faint: 0xa6b0a0,
      outline: 0xe0dcc7,
      accent: 0x8da101,
      onAccent: 0x1e2326,
    ),
    accents: OmarchyAccents(
      red: 0xe67e80,
      yellow: 0xdbbc7f,
      green: 0xa7c080,
      cyan: 0x83c092,
      orange: 0xe09d7f,
    ),
  );

  static const OmarchyThemeEntry nord = OmarchyThemeEntry(
    id: 'nord',
    label: 'Nord',
    zhLabel: '北境',
    mode: OmarchyThemeMode.dark,
    paletteId: 'nord',
    dark: OmarchyTones(
      background: 0x2e3440,
      surface: 0x3b4252,
      raised: 0x434c5e,
      selection: 0x434c5e,
      muted: 0x4c566a,
      text: 0xd8dee9,
      subtext: 0xadb5c4,
      faint: 0x667080,
      outline: 0x4c566a,
      accent: 0x81a1c1,
      onAccent: 0x222730,
    ),
    light: OmarchyTones(
      background: 0xe5e9f0,
      surface: 0xeceff4,
      raised: 0xd8dee9,
      selection: 0xd8dee9,
      muted: 0xc2c9d6,
      text: 0x2e3440,
      subtext: 0x434c5e,
      faint: 0x6b7890,
      outline: 0xc2c9d6,
      accent: 0x5e81ac,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xbf616a,
      yellow: 0xebcb8b,
      green: 0xa3be8c,
      cyan: 0x88c0d0,
      orange: 0xd5967a,
    ),
  );

  static const OmarchyThemeEntry kanagawa = OmarchyThemeEntry(
    id: 'kanagawa',
    label: 'Kanagawa',
    zhLabel: '神奈川',
    mode: OmarchyThemeMode.dark,
    paletteId: 'kanagawa',
    dark: OmarchyTones(
      background: 0x1f1f28,
      surface: 0x223249,
      raised: 0x363646,
      selection: 0x363646,
      muted: 0x54546d,
      text: 0xdcd7ba,
      subtext: 0xc8c093,
      faint: 0x727169,
      outline: 0x54546d,
      accent: 0xdcd7ba,
      onAccent: 0x17171e,
    ),
    light: OmarchyTones(
      background: 0xe7dba0,
      surface: 0xf2ecbc,
      raised: 0xe5ddb0,
      selection: 0xe5ddb0,
      muted: 0xb5cbd2,
      text: 0x1f1f28,
      subtext: 0x545464,
      faint: 0x766b90,
      outline: 0xb5cbd2,
      accent: 0x4d699b,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xc34043,
      yellow: 0xc0a36e,
      green: 0x76946a,
      cyan: 0x6a9589,
      orange: 0xc17158,
    ),
  );

  static const OmarchyThemeEntry rosePine = OmarchyThemeEntry(
    id: 'rose-pine',
    label: 'Rosé Pine',
    zhLabel: '玫瑰松',
    mode: OmarchyThemeMode.light,
    paletteId: 'rose-pine',
    dark: OmarchyTones(
      background: 0x191724,
      surface: 0x1f1d2e,
      raised: 0x26233a,
      selection: 0x26233a,
      muted: 0x403d52,
      text: 0xe0def4,
      subtext: 0x908caa,
      faint: 0x6e6a86,
      outline: 0x403d52,
      accent: 0xc4a7e7,
      onAccent: 0x191724,
    ),
    light: OmarchyTones(
      background: 0xfaf4ed,
      surface: 0xf2e9e1,
      raised: 0xdfdad9,
      selection: 0xdfdad9,
      muted: 0xcecacd,
      text: 0x575279,
      subtext: 0x6e6a86,
      faint: 0x9893a5,
      outline: 0xcecacd,
      accent: 0x56949f,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xb4637a,
      yellow: 0xea9d34,
      green: 0x286983,
      cyan: 0xd7827e,
      orange: 0xcf8057,
    ),
  );

  static const OmarchyThemeEntry matteBlack = OmarchyThemeEntry(
    id: 'matte-black',
    label: 'Matte Black',
    zhLabel: '哑光黑',
    mode: OmarchyThemeMode.dark,
    paletteId: 'matte-black',
    dark: OmarchyTones(
      background: 0x121212,
      surface: 0x1e1e1e,
      raised: 0x2a2a2a,
      selection: 0x2a2a2a,
      muted: 0x333333,
      text: 0xbebebe,
      subtext: 0x8a8a8d,
      faint: 0x555555,
      outline: 0x333333,
      accent: 0xe68e0d,
      onAccent: 0x0d0d0d,
    ),
    light: OmarchyTones(
      background: 0xeaeaea,
      surface: 0xf7f7f7,
      raised: 0xe0e0e0,
      selection: 0xe0e0e0,
      muted: 0xc8c8c8,
      text: 0x121212,
      subtext: 0x4a4a4a,
      faint: 0x757575,
      outline: 0xc8c8c8,
      accent: 0xb45309,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xd35f5f,
      yellow: 0xb91c1c,
      green: 0xffc107,
      cyan: 0xbebebe,
      orange: 0xc63d3d,
    ),
  );

  static const OmarchyThemeEntry catppuccinLatte = OmarchyThemeEntry(
    id: 'catppuccin-latte',
    label: 'Catppuccin Latte',
    zhLabel: '猫布奇诺拿铁',
    mode: OmarchyThemeMode.light,
    dark: OmarchyTones(
      background: 0x1e1e2e,
      surface: 0x313244,
      raised: 0x45475a,
      selection: 0x45475a,
      muted: 0x585b70,
      text: 0xcdd6f4,
      subtext: 0xbac2de,
      faint: 0x6c7086,
      outline: 0x585b70,
      accent: 0x89b4fa,
      onAccent: 0x161622,
    ),
    light: OmarchyTones(
      background: 0xeff1f5,
      surface: 0xdce0e8,
      raised: 0xccd0da,
      selection: 0xccd0da,
      muted: 0xacb0be,
      text: 0x4c4f69,
      subtext: 0x5c5f77,
      faint: 0x9ca0b0,
      outline: 0xacb0be,
      accent: 0x1e66f5,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xd20f39,
      yellow: 0xdf8e1d,
      green: 0x40a02b,
      cyan: 0x179299,
      orange: 0xd84e2b,
    ),
  );

  static const OmarchyThemeEntry tokyoNightDay = OmarchyThemeEntry(
    id: 'tokyo-night-day',
    label: 'Tokyo Night Day',
    zhLabel: '东京白日',
    mode: OmarchyThemeMode.light,
    dark: OmarchyTones(
      background: 0x1a1b26,
      surface: 0x24283b,
      raised: 0x292e42,
      selection: 0x292e42,
      muted: 0x414868,
      text: 0xa9b1d6,
      subtext: 0xb4bee6,
      faint: 0x565f89,
      outline: 0x414868,
      accent: 0x7aa2f7,
      onAccent: 0x13141c,
    ),
    light: OmarchyTones(
      background: 0xe1e2e7,
      surface: 0xd0d5e3,
      raised: 0xc4c8da,
      selection: 0xc4c8da,
      muted: 0xa8aecb,
      text: 0x3760bf,
      subtext: 0x6172b0,
      faint: 0x848cb5,
      outline: 0xa8aecb,
      accent: 0x2e7de9,
      onAccent: 0xffffff,
    ),
    accents: OmarchyAccents(
      red: 0xf52a65,
      yellow: 0x8c6c3e,
      green: 0x587539,
      cyan: 0x118c74,
      orange: 0x965027,
    ),
  );

  /// The ten-theme strip, in upstream menu order.
  static const List<OmarchyThemeEntry> all = <OmarchyThemeEntry>[
    tokyoNight,
    catppuccin,
    gruvbox,
    everforest,
    nord,
    kanagawa,
    rosePine,
    matteBlack,
    catppuccinLatte,
    tokyoNightDay,
  ];

  static OmarchyThemeEntry? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final theme in all) {
      if (theme.id == id) return theme;
    }
    return null;
  }

  static const String storeKey = 'omarchyTheme';

  /// The theme the user picked, persisted beside the shell's own settings.
  static final ValueNotifier<String> active = ValueNotifier<String>(
    _sanitize(KitStore.textOf(kitStore.read(), storeKey)),
  );

  static String _sanitize(String? id) => byId(id)?.id ?? tokyoNight.id;

  static OmarchyThemeEntry get activeEntry =>
      byId(active.value) ?? tokyoNight;

  /// The theme actually on screen: an external shell-wide palette override
  /// wins when it names one of these themes, otherwise the pack's own pick.
  static OmarchyThemeEntry get effectiveEntry {
    final paletteId = kitPaletteOverride.value;
    if (paletteId != null) {
      for (final theme in all) {
        if (theme.paletteId == paletteId) return theme;
      }
    }
    return activeEntry;
  }

  /// Switches the live theme: the pack's own palette first, then the
  /// shell-wide palette override for themes that ship as a `KitPalette`.
  static void select(String id) {
    final entry = byId(id) ?? tokyoNight;
    if (active.value != entry.id) active.value = entry.id;
    kitStore.put(storeKey, entry.id);
    final paletteId = entry.paletteId;
    if (kitPaletteOverride.value != paletteId) {
      kitPaletteOverride.set(paletteId);
    }
  }
}

/// Omarchy's opaque terminal palette with square geometry.
///
/// Dark themes follow the shell's appearance (Tokyo Night Day in Light mode);
/// light themes keep their own light tones.
class OmarchyColors {
  const OmarchyColors({
    required this.isDark,
    required this.background,
    required this.panel,
    required this.raised,
    required this.selection,
    required this.muted,
    required this.text,
    required this.subtext,
    required this.faint,
    required this.outline,
    required this.accent,
    required this.onAccent,
    required this.red,
    required this.yellow,
    required this.green,
    required this.cyan,
    required this.orange,
    required this.fontFamily,
    required this.fontPackage,
    required this.fontScale,
  });

  final bool isDark;
  final Color background;
  final Color panel;
  final Color raised;
  final Color selection;
  final Color muted;
  final Color text;
  final Color subtext;
  final Color faint;
  final Color outline;
  final Color accent;
  final Color onAccent;
  final Color red;
  final Color yellow;
  final Color green;
  final Color cyan;
  final Color orange;
  final String? fontFamily;
  final String? fontPackage;
  final double fontScale;

  Color get success => green;
  Color get warning => yellow;
  Color get danger => red;

  /// `[controls] normal-fill-alpha = 0.04`, `hover = 0.08`,
  /// `selected = 0.18`, `pressed = 0.22`, `selection = 0.35`.
  Color get fillNormal => text.withValues(alpha: 0.04);
  Color get fillHover => text.withValues(alpha: 0.08);
  Color get fillSelected => text.withValues(alpha: 0.18);
  Color get fillPressed => text.withValues(alpha: 0.22);
  Color get fillSelection => text.withValues(alpha: 0.35);
  Color get borderNormal => text.withValues(alpha: 0.40);
  Color get borderHover => text.withValues(alpha: 0.25);

  static OmarchyColors of(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entry = OmarchyThemes.effectiveEntry;
    final isDark = entry.mode == OmarchyThemeMode.light
        ? false
        : theme.brightness == Brightness.dark;
    final tones = entry.tones(dark: isDark);
    final accents = entry.accents;
    Color c(int rgb) => Color(0xff000000 | (rgb & 0xffffff));
    return OmarchyColors(
      isDark: isDark,
      background: c(tones.background),
      panel: c(tones.surface),
      raised: c(tones.raised),
      selection: c(tones.selection),
      muted: c(tones.muted),
      text: c(tones.text),
      subtext: c(tones.subtext),
      faint: c(tones.faint),
      outline: c(tones.outline),
      accent: c(tones.accent),
      onAccent: c(tones.onAccent),
      red: c(accents.red),
      yellow: c(accents.yellow),
      green: c(accents.green),
      cyan: c(accents.cyan),
      orange: c(accents.orange),
      fontFamily: style.fontFamily ?? 'JetBrainsMono',
      fontPackage: style.fontPackage ?? 'denial_flutter_sdk',
      fontScale: style.fontScale,
    );
  }

  TextStyle textStyle({
    double size = OmarchyMetrics.fontBody,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double letterSpacing = 0,
    double height = 1.2,
  }) => TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: size * fontScale,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: height,
    color: color ?? text,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    decoration: TextDecoration.none,
  );
}

/// Crisp square Omarchy panel: opaque fill, 2px border, zero radius, no
/// shadow.
class OmarchyPanel extends StatelessWidget {
  const OmarchyPanel({
    required this.child,
    this.color,
    this.borderColor,
    this.padding = EdgeInsets.zero,
    this.borderWidth = OmarchyMetrics.popupBorder,
    super.key,
  });

  final Widget child;
  final Color? color;
  final Color? borderColor;
  final EdgeInsets padding;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.background,
        border: Border.all(
          color: borderColor ?? c.outline,
          width: borderWidth,
        ),
      ),
      child: child,
    );
  }
}

/// Square control with the upstream `[controls]` state fills and a 1px line.
class OmarchyButton extends StatefulWidget {
  const OmarchyButton({
    required this.child,
    this.onTap,
    this.onSecondaryTap,
    this.active = false,
    this.accent = false,
    this.padding = const EdgeInsets.symmetric(
      horizontal: OmarchyMetrics.spaceLg,
      vertical: OmarchyMetrics.spaceSm,
    ),
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final bool active;
  final bool accent;
  final EdgeInsets padding;
  final String? semanticLabel;

  @override
  State<OmarchyButton> createState() => _OmarchyButtonState();
}

class _OmarchyButtonState extends State<OmarchyButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final fill = widget.accent && widget.active
        ? c.accent
        : widget.active
        ? c.fillSelected
        : _pressed
        ? c.fillPressed
        : _hovered
        ? c.fillHover
        : const Color(0x00000000);
    final border = widget.accent && widget.active
        ? c.accent
        : widget.active
        ? c.accent.withValues(alpha: 0.65)
        : _hovered
        ? c.borderHover
        : c.borderNormal;
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _pressed = false),
        onTap: widget.onTap,
        onSecondaryTap: widget.onSecondaryTap,
        child: MouseRegion(
          cursor: widget.onTap != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedContainer(
            duration: OmarchyMetrics.fast,
            curve: OmarchyMetrics.easeOut,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: border, width: 1),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// `[x] WIFI` style toggle row from the Omarchy control menu.
class OmarchyToggleRow extends StatefulWidget {
  const OmarchyToggleRow({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.detail,
    this.expanded = false,
    this.onExpand,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Widget? detail;
  final bool expanded;
  final VoidCallback? onExpand;

  @override
  State<OmarchyToggleRow> createState() => _OmarchyToggleRowState();
}

class _OmarchyToggleRowState extends State<OmarchyToggleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTap: widget.onExpand,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: AnimatedContainer(
              duration: OmarchyMetrics.fast,
              curve: OmarchyMetrics.easeOut,
              height: OmarchyMetrics.controlHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: OmarchyMetrics.spaceLg,
              ),
              decoration: BoxDecoration(
                color: widget.active
                    ? c.fillSelected
                    : _hovered
                    ? c.fillHover
                    : c.fillNormal,
                border: Border.all(
                  color: widget.active
                      ? c.accent.withValues(alpha: 0.65)
                      : c.borderNormal,
                  width: 1,
                ),
              ),
              child: Row(
                children: <Widget>[
                  AnimatedContainer(
                    duration: OmarchyMetrics.fast,
                    curve: OmarchyMetrics.easeOut,
                    width: 2,
                    height: 14,
                    margin: const EdgeInsets.only(left: 2),
                    color: widget.active
                        ? c.accent
                        : const Color(0x00000000),
                  ),
                  const SizedBox(width: OmarchyMetrics.spaceSm),
                  SizedBox(
                    width: 20,
                    child: Text(
                      widget.active ? '[x]' : '[ ]',
                      style: c.textStyle(
                        size: OmarchyMetrics.fontSmall,
                        weight: FontWeight.w700,
                        color: widget.active ? c.accent : c.faint,
                      ),
                    ),
                  ),
                  KitGlyph(
                    widget.icon,
                    size: 13,
                    color: widget.active ? c.accent : c.subtext,
                  ),
                  const SizedBox(width: OmarchyMetrics.spaceMd),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(
                        size: OmarchyMetrics.fontBody,
                        weight: widget.active ? FontWeight.w700 : FontWeight.w400,
                        color: widget.active ? c.text : c.subtext,
                      ),
                    ),
                  ),
                  if (widget.onExpand != null)
                    GestureDetector(
                      onTap: widget.onExpand,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: OmarchyMetrics.spaceSm,
                        ),
                        child: KitGlyph(
                          widget.expanded
                              ? KitIcons.chevronUp
                              : KitIcons.chevronDown,
                          size: 11,
                          color: c.faint,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: OmarchyMetrics.normal,
          curve: OmarchyMetrics.easeOut,
          alignment: Alignment.topCenter,
          child: widget.expanded && widget.detail != null
              ? Padding(
                  padding: const EdgeInsets.only(
                    top: OmarchyMetrics.spaceXs,
                  ),
                  child: widget.detail,
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }
}

/// Hairline slider with a square knob, `%` readout, and scroll support.
class OmarchySlider extends StatelessWidget {
  const OmarchySlider({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.onCommit,
    this.onWheel,
    this.active = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onCommit;
  final ValueChanged<double>? onWheel;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: label,
      value: '${(v * 100).round()}%',
      child: Row(
        children: <Widget>[
          KitGlyph(
            icon,
            size: 12,
            color: active ? c.accent : c.subtext,
          ),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                void set(double dx) {
                  if (box.maxWidth <= 0) return;
                  onChanged((dx / box.maxWidth).clamp(0.0, 1.0));
                }

                return Listener(
                  onPointerSignal: onWheel == null
                      ? null
                      : (signal) {
                          if (signal is PointerScrollEvent &&
                              signal.scrollDelta.dy != 0) {
                            onWheel!(
                              signal.scrollDelta.dy < 0 ? 0.05 : -0.05,
                            );
                          }
                        },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => set(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
                    onHorizontalDragEnd: (_) => onCommit?.call(v),
                    child: SizedBox(
                      height: 22,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: <Widget>[
                          Container(height: 3, color: c.outline),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: v),
                            duration: OmarchyMetrics.fast,
                            curve: OmarchyMetrics.easeOut,
                            builder: (_, animV, _) => FractionallySizedBox(
                              widthFactor: animV,
                              child: Container(
                                height: 3,
                                color: active ? c.accent : c.text,
                              ),
                            ),
                          ),
                          Positioned(
                            left: (box.maxWidth * v - 5).clamp(
                              0.0,
                              box.maxWidth - 10,
                            ),
                            child: Container(
                              width: 10,
                              height: 10,
                              color: active ? c.accent : c.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          SizedBox(
            width: 38,
            child: Text(
              '${(v * 100).round()}%',
              textAlign: TextAlign.right,
              style: c.textStyle(
                size: OmarchyMetrics.fontSmall,
                weight: FontWeight.w700,
                color: c.subtext,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uppercase terminal section heading.
class OmarchySectionLabel extends StatelessWidget {
  const OmarchySectionLabel({required this.text, this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        left: OmarchyMetrics.spaceXs,
        right: OmarchyMetrics.spaceXs,
        bottom: OmarchyMetrics.spaceSm,
      ),
      child: Row(
        children: <Widget>[
          Text(
            text.toUpperCase(),
            style: c.textStyle(
              size: OmarchyMetrics.fontCaption,
              weight: FontWeight.w700,
              color: c.faint,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Expanded(child: Container(height: 1, color: c.outline)),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: OmarchyMetrics.spaceLg),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// `HH:mm` with an optional seconds field, in the upstream `dddd HH:mm`
/// shape.
String omarchyClock(DateTime now, {bool seconds = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final base = '${two(now.hour)}:${two(now.minute)}';
  return seconds ? '$base:${two(now.second)}' : base;
}

/// Weekday name used by the centered bar clock (`dddd`).
String omarchyWeekday(DateTime now, {bool zh = false}) {
  const en = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const cn = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return (zh ? cn : en)[now.weekday - 1];
}

/// `1.4 GiB` style compact byte count for telemetry readouts.
String omarchyBytes(num bytes) {
  if (bytes <= 0) return '0B';
  const units = <String>['B', 'K', 'M', 'G', 'T'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)}${units[unit]}';
}

/// Relative timestamp (`now`, `4m`, `2h`, `3d`) for Mako cards.
String omarchyRelativeTime(int timeMs, {DateTime? now}) {
  if (timeMs <= 0) return '';
  final stamp = DateTime.fromMillisecondsSinceEpoch(timeMs);
  final diff = (now ?? DateTime.now()).difference(stamp);
  if (diff.inSeconds < 45) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${diff.inDays ~/ 7}w';
}

/// Whether the active locale is Chinese, for pack copy.
bool omarchyChinese(BuildContext context) => kitIsChinese(context);
