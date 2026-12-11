/// The Settings window's single visual language.
///
/// One flagship appearance only: a `regular` frosted sidebar paired with a
/// crisp matte content canvas, a four-step luminance ladder, hairline borders
/// and one restrained accent. It follows the system light/dark mode and the
/// active shell accent, so it never needs a skin switcher of its own.
library;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_style.dart';

/// Vertical rhythm shared by every Settings row and section card.
@immutable
class KitSettingsDensity {
  const KitSettingsDensity._({
    required this.rowVerticalPadding,
    required this.sectionGap,
    required this.cardPadding,
  });

  /// The only rhythm: comfortable at a glance, compact enough to scan.
  static const KitSettingsDensity standard = KitSettingsDensity._(
    rowVerticalPadding: 10.0,
    sectionGap: 16.0,
    cardPadding: 12.0,
  );

  final double rowVerticalPadding;
  final double sectionGap;
  final double cardPadding;
}

/// Resolved pure-data visual token palette for the Settings window.
@immutable
class KitSettingsThemePalette {
  const KitSettingsThemePalette({
    required this.density,
    required this.isDark,
    required this.sidebarUsesGlass,
    required this.windowBg,
    required this.sidebarBg,
    required this.canvasBg,
    required this.cardBg,
    required this.cardElevatedBg,
    required this.overlayBg,
    required this.keycapBg,
    required this.hairline,
    required this.hairlineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.cardRadius,
    required this.controlRadius,
  });

  final KitSettingsDensity density;
  final bool isDark;
  final bool sidebarUsesGlass;
  final Color windowBg;
  final Color sidebarBg;
  final Color canvasBg;
  final Color cardBg;
  final Color cardElevatedBg;
  final Color overlayBg;
  final Color keycapBg;
  final Color hairline;
  final Color hairlineStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color onAccent;
  final double cardRadius;
  final double controlRadius;

  double get rowVerticalPadding => density.rowVerticalPadding;
  double get sectionGap => density.sectionGap;
  double get cardPadding => density.cardPadding;

  /// Resolves a pure-data palette without requiring a [BuildContext] (used in
  /// both Flutter widgets and pure-Dart unit tests).
  factory KitSettingsThemePalette.resolve({
    required bool dark,
    required Color accent,
    required Color onAccent,
    double cornerScale = 1.0,
  }) {
    double r(double base) => (base * cornerScale).clamp(4.0, 24.0);
    if (dark) {
      return KitSettingsThemePalette(
        density: KitSettingsDensity.standard,
        isDark: true,
        sidebarUsesGlass: true,
        windowBg: const Color(0xEE101216),
        sidebarBg: const Color(0x99161A20),
        canvasBg: const Color(0xFF14171C),
        cardBg: const Color(0xFF1B1F26),
        cardElevatedBg: const Color(0xFF232830),
        overlayBg: const Color(0xFA1A1E25),
        keycapBg: const Color(0xFF262B34),
        hairline: const Color(0x14FFFFFF),
        hairlineStrong: const Color(0x26FFFFFF),
        textPrimary: const Color(0xFFF2F3F5),
        textSecondary: const Color(0xFFA9B0BC),
        textTertiary: const Color(0xFF767D8A),
        accent: accent,
        onAccent: onAccent,
        cardRadius: r(12),
        controlRadius: r(8),
      );
    }
    return KitSettingsThemePalette(
      density: KitSettingsDensity.standard,
      isDark: false,
      sidebarUsesGlass: true,
      windowBg: const Color(0xF5F6F7FA),
      sidebarBg: const Color(0xB3ECEEF2),
      canvasBg: const Color(0xFFF7F8FA),
      cardBg: const Color(0xFFFFFFFF),
      cardElevatedBg: const Color(0xFFF1F3F6),
      overlayBg: const Color(0xFEFFFFFF),
      keycapBg: const Color(0xFFEAECEF),
      hairline: const Color(0x12000000),
      hairlineStrong: const Color(0x22000000),
      textPrimary: const Color(0xFF1B1C1F),
      textSecondary: const Color(0xFF5A5F6A),
      textTertiary: const Color(0xFF8A909B),
      accent: accent,
      onAccent: onAccent,
      cardRadius: r(12),
      controlRadius: r(8),
    );
  }

  /// Resolves the live [KitSettingsThemePalette] for [context].
  static KitSettingsThemePalette of(BuildContext context) {
    final theme = context.shellTheme;
    final kit = KitStyle.of(context);
    return KitSettingsThemePalette.resolve(
      dark: theme.brightness == Brightness.dark,
      accent: kit.accent(theme),
      onAccent: kit.onAccent(theme),
      cornerScale: kit.cornerScale,
    );
  }
}
