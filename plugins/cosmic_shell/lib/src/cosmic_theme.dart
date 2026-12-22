import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

/// Metric tokens translated from upstream Pop!_OS COSMIC:
/// - `cosmic-panel-config/src/container_config.rs:132-190` (`size: XS` panel,
///   `expand_to_edges`, `margin: 0`, `opacity: 1.0`, `exclusive_zone`)
/// - `cosmic-panel-config/src/container_config.rs:190-230` (bottom Dock,
///   `size: L`, `expand_to_edges: false`, `exclusive_zone: false`)
/// - libcosmic's compact applet rhythm: 8px inner rows, 16px outer container,
///   1px crisp borders, and the teal Active Hint accent.
abstract final class CosmicMetrics {
  /// The flat system panel thickness (COSMIC `PanelSize::XS` at 1x).
  static const double barThickness = 32.0;

  /// Outer applet panel radius; libcosmic draws a rounded 16px container.
  static const double panelRadius = 16.0;

  /// Inner list row radius.
  static const double rowRadius = 8.0;

  /// Elevated card radius inside the applet panel.
  static const double cardRadius = 12.0;

  /// Compact pill radius used by bar applet buttons.
  static const double pillRadius = 8.0;

  /// libcosmic spacing scale (`space_xxs`, `space_xs`, `space_s`, `space_m`,
  /// `space_l`) mapped to logical pixels.
  static const double spaceXXS = 2.0;
  static const double spaceXS = 4.0;
  static const double spaceS = 8.0;
  static const double spaceM = 12.0;
  static const double spaceL = 16.0;

  /// Panel horizontal edge inset and applet gaps.
  static const double barPadding = 8.0;
  static const double appletGap = 2.0;

  /// Applet button box extents.
  static const double appletButtonHeight = 26.0;
  static const double appletButtonMinWidth = 30.0;

  /// Icon and type sizes.
  static const double iconSize = 14.0;
  static const double appletIconSize = 16.0;
  static const double fontSize = 12.0;
  static const double fontCaption = 11.0;
  static const double fontTitle = 14.0;
  static const double fontHeader = 16.0;

  /// Slider track and knob extents.
  static const double sliderTrackHeight = 4.0;
  static const double sliderKnob = 14.0;

  /// Toggle switch extents.
  static const double switchWidth = 40.0;
  static const double switchHeight = 22.0;
  static const double switchKnob = 16.0;

  /// Motion: COSMIC settles crisply without a bounce.
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 260);
  static const Cubic easeOut = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Cubic emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
}

/// COSMIC Slate Dark and Light tokens.
///
/// Dark: panel `#1b1b1b`, surface `#272727`, elevated card `#323232`,
/// signature teal `#63d0df`. Light: panel `#e8e8e8`, surface `#f5f5f5`, card
/// `#ffffff`, teal `#00525a` with a brighter `#007b8a` highlight.
class CosmicColors {
  const CosmicColors({
    required this.isDark,
    required this.panel,
    required this.surface,
    required this.card,
    required this.elevated,
    required this.hover,
    required this.pressed,
    required this.selected,
    required this.hairline,
    required this.outline,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.onAccent,
    required this.warning,
    required this.danger,
    required this.success,
  });

  final bool isDark;
  final Color panel;
  final Color surface;
  final Color card;
  final Color elevated;
  final Color hover;
  final Color pressed;
  final Color selected;
  final Color hairline;
  final Color outline;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color onAccent;
  final Color warning;
  final Color danger;
  final Color success;

  static CosmicColors of(
    BuildContext context, {
    bool forceDark = false,
    bool forceLight = false,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final isDark = forceDark || (!forceLight && theme.brightness == Brightness.dark);
    final resolvedAccent = style.accent(theme);
    final accentSeed = resolvedAccent.a > 0
        ? resolvedAccent
        : const Color(0xFF63D0DF);

    if (isDark) {
      const panel = Color(0xFF1B1B1B);
      const surface = Color(0xFF272727);
      const elevated = Color(0xFF323232);
      final accent = _normalizeAccent(
        accentSeed,
        dark: true,
        fallback: const Color(0xFF63D0DF),
      );
      return CosmicColors(
        isDark: true,
        panel: panel,
        surface: surface,
        card: elevated,
        elevated: Color.lerp(elevated, _kWhite, 0.04)!,
        hover: const Color(0xFF303030),
        pressed: const Color(0xFF3A3A3A),
        selected: Color.lerp(surface, accent, 0.22)!,
        hairline: const Color(0xFF3A3A3A),
        outline: const Color(0xFF454545),
        text: const Color(0xFFE6E6E6),
        textMuted: const Color(0xFFBEBEBE),
        textFaint: const Color(0xFF8C8C8C),
        accent: accent,
        accentStrong: Color.lerp(accent, _kWhite, 0.18)!,
        accentSoft: accent.withValues(alpha: 0.18),
        onAccent: const Color(0xFF00252B),
        warning: const Color(0xFFF0C674),
        danger: const Color(0xFFF07A7A),
        success: const Color(0xFF8FD18F),
      );
    }

    const panel = Color(0xFFE8E8E8);
    const surface = Color(0xFFF5F5F5);
    const card = Color(0xFFFFFFFF);
    const accent = Color(0xFF00525A);
    const accentStrong = Color(0xFF007B8A);
    return CosmicColors(
      isDark: false,
      panel: panel,
      surface: surface,
      card: card,
      elevated: const Color(0xFFFAFAFA),
      hover: const Color(0xFFEDEDED),
      pressed: const Color(0xFFE0E0E0),
      selected: const Color(0xFFD8ECEE),
      hairline: const Color(0xFFD0D0D0),
      outline: const Color(0xFFC2C2C2),
      text: const Color(0xFF1B1B1B),
      textMuted: const Color(0xFF4A4A4A),
      textFaint: const Color(0xFF767676),
      accent: accent,
      accentStrong: accentStrong,
      accentSoft: accent.withValues(alpha: 0.12),
      onAccent: const Color(0xFFFFFFFF),
      warning: const Color(0xFFB5791B),
      danger: const Color(0xFFC33A3A),
      success: const Color(0xFF2E7D4F),
    );
  }

  /// Keeps the active accent in COSMIC's teal family while following the
  /// wallpaper hue lightly, so panels stay recognizably COSMIC.
  static Color _normalizeAccent(
    Color seed, {
    required bool dark,
    required Color fallback,
  }) {
    final hsl = HSLColor.fromColor(seed);
    if (hsl.saturation < 0.12) return fallback;
    return HSLColor.fromColor(seed)
        .withLightness(hsl.lightness.clamp(dark ? 0.62 : 0.24, dark ? 0.82 : 0.38))
        .toColor();
  }
}

/// Local opaque white helper so the token table stays independent of
/// `material_ui` while keeping `Color.lerp` readable.
const Color _kWhite = Color(0xFFFFFFFF);
