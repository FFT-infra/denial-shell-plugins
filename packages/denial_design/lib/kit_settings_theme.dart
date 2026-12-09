/// Customizable Settings Window visual appearance & density token system
/// implementing `DESIGN.md` (`tahoeGlass`, `linearCraft`, `raycastDark` +
/// `compact`, `standard`, `airy`).
library;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_store.dart';
import 'kit_style.dart';

/// Visual skin of the Denial Shell Settings window itself.
enum KitSettingsVisualStyle {
  /// Apple macOS Tahoe two-layer discipline: `regular` frosted vibrancy sidebar
  /// paired with crisp matte elevated content cards (zero glass-on-glass).
  tahoeGlass('tahoeGlass', 'Tahoe Glass', 'Tahoe 双层玻璃'),

  /// Linear-inspired 4-step luminance ladder + sharp 1px hairlines, zero blur,
  /// calm single-accent restraint in both Light and Dark modes.
  linearCraft('linearCraft', 'Linear Craft', 'Linear 精密极简'),

  /// Raycast-inspired high-contrast deep obsidian command canvas with crisp
  /// elevated cards and tactile keycap accents.
  raycastDark('raycastDark', 'Raycast Dark', 'Raycast 指令暗黑');

  const KitSettingsVisualStyle(this.key, this.label, this.zhLabel);

  final String key;
  final String label;
  final String zhLabel;

  String displayLabel({required bool chinese}) => chinese ? zhLabel : label;

  static KitSettingsVisualStyle parse(
    Object? raw, {
    KitSettingsVisualStyle fallback = KitSettingsVisualStyle.tahoeGlass,
  }) {
    final s = raw?.toString().trim();
    for (final v in values) {
      if (v.key == s || v.name == s) return v;
    }
    return fallback;
  }
}

/// Information density ladder for Settings rows and section cards.
enum KitSettingsDensity {
  compact('compact', 'Compact', '紧凑', 7.0, 12.0, 10.0),
  standard('standard', 'Standard', '标准', 10.0, 16.0, 12.0),
  airy('airy', 'Airy', '舒展', 13.0, 20.0, 14.0);

  const KitSettingsDensity(
    this.key,
    this.label,
    this.zhLabel,
    this.rowVerticalPadding,
    this.sectionGap,
    this.cardPadding,
  );

  final String key;
  final String label;
  final String zhLabel;
  final double rowVerticalPadding;
  final double sectionGap;
  final double cardPadding;

  String displayLabel({required bool chinese}) => chinese ? zhLabel : label;

  static KitSettingsDensity parse(
    Object? raw, {
    KitSettingsDensity fallback = KitSettingsDensity.standard,
  }) {
    final s = raw?.toString().trim();
    for (final v in values) {
      if (v.key == s || v.name == s) return v;
    }
    return fallback;
  }
}

/// Persisted visual style of the Settings window (`rebuildShell: false` so
/// switching styles re-skins only the Settings window cleanly at 120fps).
final KitStoredValue<KitSettingsVisualStyle> kitSettingsVisualStyle =
    KitStoredValue<KitSettingsVisualStyle>(
      storeKey: 'settingsVisualStyle',
      initial: KitSettingsVisualStyle.parse(
        kitStore.read()['settingsVisualStyle'],
      ),
      normalize: (next) => next,
      encode: (v) => v.key,
      rebuildShell: false,
    );

/// Persisted density of the Settings window.
final KitStoredValue<KitSettingsDensity> kitSettingsDensity =
    KitStoredValue<KitSettingsDensity>(
      storeKey: 'settingsDensity',
      initial: KitSettingsDensity.parse(kitStore.read()['settingsDensity']),
      normalize: (next) => next,
      encode: (v) => v.key,
      rebuildShell: false,
    );

/// Resolved pure-data visual token palette for the Settings window.
@immutable
class KitSettingsThemePalette {
  const KitSettingsThemePalette({
    required this.style,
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

  final KitSettingsVisualStyle style;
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
    required KitSettingsVisualStyle style,
    required KitSettingsDensity density,
    required bool dark,
    required Color accent,
    required Color onAccent,
    double cornerScale = 1.0,
  }) {
    double r(double base) => (base * cornerScale).clamp(4.0, 24.0);
    switch (style) {
      case KitSettingsVisualStyle.tahoeGlass:
        if (dark) {
          return KitSettingsThemePalette(
            style: style,
            density: density,
            isDark: true,
            sidebarUsesGlass: true,
            windowBg: const Color(0xEB111317),
            sidebarBg: const Color(0x8C171A20),
            canvasBg: const Color(0xF5101216),
            cardBg: const Color(0xFF181B21),
            cardElevatedBg: const Color(0xFF20242C),
            overlayBg: const Color(0xF7161920),
            keycapBg: const Color(0xFF232730),
            hairline: const Color(0x1FFFFFFF),
            hairlineStrong: const Color(0x36FFFFFF),
            textPrimary: const Color(0xFFF5F6F8),
            textSecondary: const Color(0xFFB5BAC4),
            textTertiary: const Color(0xFF7D8390),
            accent: accent,
            onAccent: onAccent,
            cardRadius: r(12),
            controlRadius: r(8),
          );
        }
        return KitSettingsThemePalette(
          style: style,
          density: density,
          isDark: false,
          sidebarUsesGlass: true,
          windowBg: const Color(0xF2F4F5F8),
          sidebarBg: const Color(0xA6EAECEF),
          canvasBg: const Color(0xFAF6F7F9),
          cardBg: const Color(0xFFFFFFFF),
          cardElevatedBg: const Color(0xFFF0F2F5),
          overlayBg: const Color(0xFCFFFFFF),
          keycapBg: const Color(0xFFEBECEF),
          hairline: const Color(0x16000000),
          hairlineStrong: const Color(0x28000000),
          textPrimary: const Color(0xFF1D1D1F),
          textSecondary: const Color(0xFF565A64),
          textTertiary: const Color(0xFF868A94),
          accent: accent,
          onAccent: onAccent,
          cardRadius: r(12),
          controlRadius: r(8),
        );

      case KitSettingsVisualStyle.linearCraft:
        if (dark) {
          return KitSettingsThemePalette(
            style: style,
            density: density,
            isDark: true,
            sidebarUsesGlass: false,
            windowBg: const Color(0xFF0B0C0E),
            sidebarBg: const Color(0xFF0F1012),
            canvasBg: const Color(0xFF0B0C0E),
            cardBg: const Color(0xFF121316),
            cardElevatedBg: const Color(0xFF18191D),
            overlayBg: const Color(0xFF141519),
            keycapBg: const Color(0xFF1B1C20),
            hairline: const Color(0xFF23252A),
            hairlineStrong: const Color(0xFF34363E),
            textPrimary: const Color(0xFFF7F8F8),
            textSecondary: const Color(0xFFC2C7D0),
            textTertiary: const Color(0xFF8A8F98),
            accent: accent,
            onAccent: onAccent,
            cardRadius: r(10),
            controlRadius: r(7),
          );
        }
        return KitSettingsThemePalette(
          style: style,
          density: density,
          isDark: false,
          sidebarUsesGlass: false,
          windowBg: const Color(0xFFFAFAFB),
          sidebarBg: const Color(0xFFF3F4F6),
          canvasBg: const Color(0xFFFAFAFB),
          cardBg: const Color(0xFFFFFFFF),
          cardElevatedBg: const Color(0xFFF2F3F5),
          overlayBg: const Color(0xFFFFFFFF),
          keycapBg: const Color(0xFFECEDF0),
          hairline: const Color(0xFFE5E7EB),
          hairlineStrong: const Color(0xFFD1D5DB),
          textPrimary: const Color(0xFF171717),
          textSecondary: const Color(0xFF4D5158),
          textTertiary: const Color(0xFF828791),
          accent: accent,
          onAccent: onAccent,
          cardRadius: r(10),
          controlRadius: r(7),
        );

      case KitSettingsVisualStyle.raycastDark:
        return KitSettingsThemePalette(
          style: style,
          density: density,
          isDark: true,
          sidebarUsesGlass: false,
          windowBg: const Color(0xFF07080A),
          sidebarBg: const Color(0xFF0A0B0D),
          canvasBg: const Color(0xFF07080A),
          cardBg: const Color(0xFF0F1012),
          cardElevatedBg: const Color(0xFF16171B),
          overlayBg: const Color(0xFF111215),
          keycapBg: const Color(0xFF1A1B1F),
          hairline: const Color(0xFF24272B),
          hairlineStrong: const Color(0xFF383C42),
          textPrimary: const Color(0xFFF4F4F6),
          textSecondary: const Color(0xFFCDCDD0),
          textTertiary: const Color(0xFF8E8F94),
          accent: accent,
          onAccent: onAccent,
          cardRadius: r(10),
          controlRadius: r(6),
        );
    }
  }

  /// Resolves the live [KitSettingsThemePalette] for [context].
  static KitSettingsThemePalette of(BuildContext context) {
    final theme = context.shellTheme;
    final kit = KitStyle.of(context);
    return KitSettingsThemePalette.resolve(
      style: kitSettingsVisualStyle.value,
      density: kitSettingsDensity.value,
      dark: theme.brightness == Brightness.dark,
      accent: kit.accent(theme),
      onAccent: kit.onAccent(theme),
      cornerScale: kit.cornerScale,
    );
  }
}
