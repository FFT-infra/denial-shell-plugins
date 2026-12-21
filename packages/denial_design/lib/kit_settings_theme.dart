/// Preset-adaptive visual language and spacing density for the Settings window.
///
/// Adapts surfaces, radii, borders, sidebar selection grammar, and default
/// spacing density to the active desktop preset (`macOS`, `Tonal Pill / Material`,
/// `Windows Fluent`, `Omarchy`) while allowing the user to override spacing
/// density (`auto`, `spacious`, `standard`, `compact`).
library;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_store.dart';
import 'kit_style.dart';

/// Visual grammar adopted by the Settings window to match the active preset.
enum KitSettingsVisualStyle { macos, tonalPill, fluent, omarchy }

/// Vertical rhythm shared by every Settings row and section card.
@immutable
class KitSettingsDensity {
  const KitSettingsDensity._({
    required this.id,
    required this.rowVerticalPadding,
    required this.sectionGap,
    required this.cardPadding,
  });

  static const KitSettingsDensity spacious = KitSettingsDensity._(
    id: 'spacious',
    rowVerticalPadding: 12.0,
    sectionGap: 20.0,
    cardPadding: 14.0,
  );

  static const KitSettingsDensity standard = KitSettingsDensity._(
    id: 'standard',
    rowVerticalPadding: 9.5,
    sectionGap: 16.0,
    cardPadding: 12.0,
  );

  static const KitSettingsDensity compact = KitSettingsDensity._(
    id: 'compact',
    rowVerticalPadding: 6.5,
    sectionGap: 12.0,
    cardPadding: 10.0,
  );

  final String id;
  final double rowVerticalPadding;
  final double sectionGap;
  final double cardPadding;

  static KitSettingsDensity? tryParse(String? raw) => switch (raw) {
    'spacious' => spacious,
    'standard' => standard,
    'compact' => compact,
    _ => null,
  };
}

/// User override for Settings window density (`auto`, `spacious`, `standard`,
/// `compact`), persisted in `denial_shell_kit.json`.
final KitSettingsDensityNotifier kitSettingsDensity =
    KitSettingsDensityNotifier._();

class KitSettingsDensityNotifier extends ValueNotifier<String> {
  KitSettingsDensityNotifier._()
    : super(_sanitize(KitStore.textOf(kitStore.read(), 'settingsDensity')));

  static String _sanitize(String? raw) => switch (raw) {
    'spacious' || 'standard' || 'compact' => raw!,
    _ => 'auto',
  };

  void set(String next) {
    final clean = _sanitize(next);
    if (clean == value) return;
    value = clean;
    kitStore.put('settingsDensity', clean == 'auto' ? null : clean);
  }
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
    this.visualStyle = KitSettingsVisualStyle.macos,
  });

  final KitSettingsVisualStyle visualStyle;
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

  static KitSettingsVisualStyle styleForSkin(KitSettingsSkin skin) =>
      switch (skin) {
        KitSettingsSkin.omarchy => KitSettingsVisualStyle.omarchy,
        KitSettingsSkin.fluent => KitSettingsVisualStyle.fluent,
        KitSettingsSkin.tonalPill => KitSettingsVisualStyle.tonalPill,
        KitSettingsSkin.macos => KitSettingsVisualStyle.macos,
      };

  static KitSettingsVisualStyle styleForArchetype(KitShellArchetype arch) =>
      styleForSkin(KitChromeSpec.forArchetype(arch).settingsSkin);

  static KitSettingsDensity _defaultDensityFor(KitSettingsVisualStyle style) =>
      switch (style) {
        KitSettingsVisualStyle.omarchy => KitSettingsDensity.compact,
        KitSettingsVisualStyle.tonalPill => KitSettingsDensity.spacious,
        KitSettingsVisualStyle.fluent ||
        KitSettingsVisualStyle.macos => KitSettingsDensity.standard,
      };

  /// Resolves a pure-data palette without requiring a [BuildContext] (used in
  /// both Flutter widgets and pure-Dart unit tests).
  factory KitSettingsThemePalette.resolve({
    required bool dark,
    required Color accent,
    required Color onAccent,
    double cornerScale = 1.0,
    KitSettingsVisualStyle visualStyle = KitSettingsVisualStyle.macos,
    KitSettingsDensity? densityOverride,
  }) {
    final density = densityOverride ?? _defaultDensityFor(visualStyle);
    double r(double base) => visualStyle == KitSettingsVisualStyle.omarchy
        ? 0.0
        : (base * cornerScale).clamp(4.0, 24.0);
    final double cardR = switch (visualStyle) {
      KitSettingsVisualStyle.omarchy => 0.0,
      KitSettingsVisualStyle.fluent => r(8),
      KitSettingsVisualStyle.tonalPill => r(14),
      KitSettingsVisualStyle.macos => r(13),
    };
    final double ctrlR = switch (visualStyle) {
      KitSettingsVisualStyle.omarchy => 0.0,
      KitSettingsVisualStyle.fluent => r(6),
      KitSettingsVisualStyle.tonalPill => r(10),
      KitSettingsVisualStyle.macos => r(9),
    };

    if (dark) {
      return switch (visualStyle) {
        KitSettingsVisualStyle.omarchy => KitSettingsThemePalette(
          visualStyle: visualStyle,
          density: density,
          isDark: true,
          sidebarUsesGlass: false,
          windowBg: const Color(0xFA0E1013),
          sidebarBg: const Color(0xFF111317),
          canvasBg: const Color(0xFF0E1013),
          cardBg: const Color(0xFF14171C),
          cardElevatedBg: const Color(0xFF1C2027),
          overlayBg: const Color(0xFF14171C),
          keycapBg: const Color(0xFF1F242C),
          hairline: const Color(0x28FFFFFF),
          hairlineStrong: const Color(0x42FFFFFF),
          textPrimary: const Color(0xFFF3F4F6),
          textSecondary: const Color(0xFFA7B0BE),
          textTertiary: const Color(0xFF727B89),
          accent: accent,
          onAccent: onAccent,
          cardRadius: cardR,
          controlRadius: ctrlR,
        ),
        KitSettingsVisualStyle.tonalPill => KitSettingsThemePalette(
          visualStyle: visualStyle,
          density: density,
          isDark: true,
          sidebarUsesGlass: false,
          windowBg: const Color(0xF513161C),
          sidebarBg: const Color(0xFF171B23),
          canvasBg: const Color(0xFF13161C),
          cardBg: const Color(0xFF1D222C),
          cardElevatedBg: const Color(0xFF252B37),
          overlayBg: const Color(0xFA1B2029),
          keycapBg: const Color(0xFF29303D),
          hairline: const Color(0x10FFFFFF),
          hairlineStrong: const Color(0x20FFFFFF),
          textPrimary: const Color(0xFFF0F2F7),
          textSecondary: const Color(0xFFA9B1C0),
          textTertiary: const Color(0xFF767F90),
          accent: accent,
          onAccent: onAccent,
          cardRadius: cardR,
          controlRadius: ctrlR,
        ),
        KitSettingsVisualStyle.fluent => KitSettingsThemePalette(
          visualStyle: visualStyle,
          density: density,
          isDark: true,
          sidebarUsesGlass: true,
          windowBg: const Color(0xF21B1D21),
          sidebarBg: const Color(0xB8181A1E),
          canvasBg: const Color(0xFF1E2024),
          cardBg: const Color(0xFF272A30),
          cardElevatedBg: const Color(0xFF30343C),
          overlayBg: const Color(0xFA23262B),
          keycapBg: const Color(0xFF32363E),
          hairline: const Color(0x16FFFFFF),
          hairlineStrong: const Color(0x26FFFFFF),
          textPrimary: const Color(0xFFF5F6F8),
          textSecondary: const Color(0xFFB4BAC5),
          textTertiary: const Color(0xFF818794),
          accent: accent,
          onAccent: onAccent,
          cardRadius: cardR,
          controlRadius: ctrlR,
        ),
        KitSettingsVisualStyle.macos => KitSettingsThemePalette(
          visualStyle: visualStyle,
          density: density,
          isDark: true,
          sidebarUsesGlass: true,
          windowBg: const Color(0xF0151619),
          sidebarBg: const Color(0xA81A1C21),
          canvasBg: const Color(0xFF17191D),
          cardBg: const Color(0xFF21242B),
          cardElevatedBg: const Color(0xFF2A2E37),
          overlayBg: const Color(0xFA1E2127),
          keycapBg: const Color(0xFF2C3039),
          hairline: const Color(0x15FFFFFF),
          hairlineStrong: const Color(0x26FFFFFF),
          textPrimary: const Color(0xFFF3F4F6),
          textSecondary: const Color(0xFFA7AEBA),
          textTertiary: const Color(0xFF757C88),
          accent: accent,
          onAccent: onAccent,
          cardRadius: cardR,
          controlRadius: ctrlR,
        ),
      };
    }

    return switch (visualStyle) {
      KitSettingsVisualStyle.omarchy => KitSettingsThemePalette(
        visualStyle: visualStyle,
        density: density,
        isDark: false,
        sidebarUsesGlass: false,
        windowBg: const Color(0xFAF4F5F7),
        sidebarBg: const Color(0xFFECEEF1),
        canvasBg: const Color(0xFFF6F7F9),
        cardBg: const Color(0xFFFFFFFF),
        cardElevatedBg: const Color(0xFFEEF0F3),
        overlayBg: const Color(0xFFFFFFFF),
        keycapBg: const Color(0xFFE5E7EB),
        hairline: const Color(0x24000000),
        hairlineStrong: const Color(0x3D000000),
        textPrimary: const Color(0xFF141518),
        textSecondary: const Color(0xFF4F5560),
        textTertiary: const Color(0xFF7E8592),
        accent: accent,
        onAccent: onAccent,
        cardRadius: cardR,
        controlRadius: ctrlR,
      ),
      KitSettingsVisualStyle.tonalPill => KitSettingsThemePalette(
        visualStyle: visualStyle,
        density: density,
        isDark: false,
        sidebarUsesGlass: false,
        windowBg: const Color(0xFAF4F6FA),
        sidebarBg: const Color(0xFFECEFF6),
        canvasBg: const Color(0xFFF5F7FB),
        cardBg: const Color(0xFFFFFFFF),
        cardElevatedBg: const Color(0xFFEFF2F8),
        overlayBg: const Color(0xFFFFFFFF),
        keycapBg: const Color(0xFFE6EAF2),
        hairline: const Color(0x0D000000),
        hairlineStrong: const Color(0x1C000000),
        textPrimary: const Color(0xFF1A1C22),
        textSecondary: const Color(0xFF575E6B),
        textTertiary: const Color(0xFF868E9C),
        accent: accent,
        onAccent: onAccent,
        cardRadius: cardR,
        controlRadius: ctrlR,
      ),
      KitSettingsVisualStyle.fluent => KitSettingsThemePalette(
        visualStyle: visualStyle,
        density: density,
        isDark: false,
        sidebarUsesGlass: true,
        windowBg: const Color(0xF5F3F3F5),
        sidebarBg: const Color(0xC8ECEEF2),
        canvasBg: const Color(0xFFF6F6F8),
        cardBg: const Color(0xFFFFFFFF),
        cardElevatedBg: const Color(0xFFF0F1F4),
        overlayBg: const Color(0xFEFFFFFF),
        keycapBg: const Color(0xFFE9EBEF),
        hairline: const Color(0x14000000),
        hairlineStrong: const Color(0x24000000),
        textPrimary: const Color(0xFF191B1F),
        textSecondary: const Color(0xFF5A5F69),
        textTertiary: const Color(0xFF888E99),
        accent: accent,
        onAccent: onAccent,
        cardRadius: cardR,
        controlRadius: ctrlR,
      ),
      KitSettingsVisualStyle.macos => KitSettingsThemePalette(
        visualStyle: visualStyle,
        density: density,
        isDark: false,
        sidebarUsesGlass: true,
        windowBg: const Color(0xF7F5F6F8),
        sidebarBg: const Color(0xDCEFEFF3),
        canvasBg: const Color(0xFFF6F6F9),
        cardBg: const Color(0xFFFFFFFF),
        cardElevatedBg: const Color(0xFFF0F1F5),
        overlayBg: const Color(0xFEFFFFFF),
        keycapBg: const Color(0xFFE9EBEF),
        hairline: const Color(0x0D000000),
        hairlineStrong: const Color(0x1C000000),
        textPrimary: const Color(0xFF1A1B1E),
        textSecondary: const Color(0xFF5C616B),
        textTertiary: const Color(0xFF8C919C),
        accent: accent,
        onAccent: onAccent,
        cardRadius: cardR,
        controlRadius: ctrlR,
      ),
    };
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
      visualStyle: styleForSkin(kit.chrome.settingsSkin),
      densityOverride: KitSettingsDensity.tryParse(kitSettingsDensity.value),
    );
  }
}
