/// Pure-Dart per-app window titlebar appearance rules and macOS Unified
/// Titlebar color derivation engine.
///
/// Resolution priority (highest to lowest):
/// 1. Explicit per-app rule configured in Shell Settings (`light`, `dark`,
///    `system`, `custom`, or `auto`).
/// 2. Automatic Unified Titlebar fusion when enabled (prefers compositor
///    `DenialWindow.statusColorArgb`, falling back to live top-strip
///    `BackdropSampler` color) with saturation clamping, WCAG luminance ink
///    selection, subtle top sheen gradient, and inactive-window dimming.
/// 3. System Light/Dark theme fallback.
///
/// Kept strictly free of Flutter imports so unit tests execute directly under
/// `dart test`.
library;

import 'dart:math' as math;

import 'kit_window_frame_spec.dart';

/// Appearance mode for a decorated SSD window's titlebar.
enum KitWindowTitlebarMode {
  /// Automatically fuse with the application's top-edge color (with saturation
  /// clamping and automatic light/dark text contrast), falling back to system.
  auto,

  /// Always follow the system Light/Dark brightness.
  system,

  /// Force the active preset's Light titlebar palette.
  light,

  /// Force the active preset's Dark titlebar palette.
  dark,

  /// Tint the titlebar using [KitWindowAppRule.customColorArgb] with automatic
  /// text contrast, subtle top sheen, and inactive dimming.
  custom;

  static KitWindowTitlebarMode parse(
    Object? raw, {
    KitWindowTitlebarMode fallback = KitWindowTitlebarMode.auto,
  }) {
    if (raw is String) {
      for (final m in values) {
        if (m.name == raw) return m;
      }
    }
    return fallback;
  }
}

/// Normalizes an application identifier (`appId` / WM_CLASS) for rule lookup.
String normalizeWindowAppId(String appId) => appId.trim().toLowerCase();

/// One persisted per-app titlebar appearance override.
class KitWindowAppRule {
  const KitWindowAppRule({
    required this.appId,
    required this.mode,
    this.customColorArgb,
  });

  /// Original or normalized application id (e.g. `dev.noctalia.luciole`, `kitty`).
  final String appId;

  /// Selected titlebar appearance mode.
  final KitWindowTitlebarMode mode;

  /// Optional ARGB color used when [mode] is [KitWindowTitlebarMode.custom].
  final int? customColorArgb;

  String get normalizedAppId => normalizeWindowAppId(appId);

  KitWindowAppRule copyWith({
    String? appId,
    KitWindowTitlebarMode? mode,
    int? customColorArgb,
    bool clearCustomColor = false,
  }) => KitWindowAppRule(
    appId: appId ?? this.appId,
    mode: mode ?? this.mode,
    customColorArgb: clearCustomColor
        ? null
        : (customColorArgb ?? this.customColorArgb),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'appId': appId,
    'mode': mode.name,
    if (customColorArgb != null) 'customColorArgb': customColorArgb,
  };

  static KitWindowAppRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawAppId = raw['appId'];
    if (rawAppId is! String || rawAppId.trim().isEmpty) return null;
    final mode = KitWindowTitlebarMode.parse(raw['mode']);
    final rawColor = raw['customColorArgb'];
    int? color;
    if (rawColor is int) {
      color = (rawColor & 0x00FFFFFF) | 0xFF000000;
    } else if (rawColor is String) {
      color = parseHexColorArgb(rawColor);
    }
    return KitWindowAppRule(
      appId: rawAppId.trim(),
      mode: mode,
      customColorArgb: color,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KitWindowAppRule &&
      other.normalizedAppId == normalizedAppId &&
      other.mode == mode &&
      other.customColorArgb == customColorArgb;

  @override
  int get hashCode => Object.hash(normalizedAppId, mode, customColorArgb);
}

/// Complete persisted state for window titlebar auto-fusion and per-app rules.
class KitWindowAppRulesState {
  const KitWindowAppRulesState({
    this.autoFusionEnabled = true,
    this.rules = const <String, KitWindowAppRule>{},
  });

  static const KitWindowAppRulesState defaults = KitWindowAppRulesState();

  /// When true, apps without an explicit non-auto rule fuse their titlebar
  /// color with their live top-edge color (macOS Unified Titlebar style).
  final bool autoFusionEnabled;

  /// Explicit per-app rules keyed by [normalizeWindowAppId].
  final Map<String, KitWindowAppRule> rules;

  KitWindowAppRule? ruleFor(String appId) {
    final key = normalizeWindowAppId(appId);
    if (key.isEmpty) return null;
    return rules[key];
  }

  KitWindowTitlebarMode effectiveModeFor(String appId) {
    final rule = ruleFor(appId);
    if (rule != null) return rule.mode;
    return autoFusionEnabled
        ? KitWindowTitlebarMode.auto
        : KitWindowTitlebarMode.system;
  }

  bool needsLiveSampleFor(String appId) =>
      effectiveModeFor(appId) == KitWindowTitlebarMode.auto;

  KitWindowAppRulesState withAutoFusion(bool enabled) =>
      KitWindowAppRulesState(autoFusionEnabled: enabled, rules: rules);

  KitWindowAppRulesState withRule(KitWindowAppRule rule) {
    final key = rule.normalizedAppId;
    if (key.isEmpty) return this;
    final next = Map<String, KitWindowAppRule>.from(rules);
    next[key] = rule;
    return KitWindowAppRulesState(
      autoFusionEnabled: autoFusionEnabled,
      rules: Map<String, KitWindowAppRule>.unmodifiable(next),
    );
  }

  KitWindowAppRulesState withoutRule(String appId) {
    final key = normalizeWindowAppId(appId);
    if (!rules.containsKey(key)) return this;
    final next = Map<String, KitWindowAppRule>.from(rules)..remove(key);
    return KitWindowAppRulesState(
      autoFusionEnabled: autoFusionEnabled,
      rules: Map<String, KitWindowAppRule>.unmodifiable(next),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'autoFusionEnabled': autoFusionEnabled,
    'rules': <Object?>[
      for (final r in rules.values) r.toJson(),
    ],
  };

  static KitWindowAppRulesState fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    final auto = raw['autoFusionEnabled'] is bool
        ? raw['autoFusionEnabled'] as bool
        : true;
    final parsed = <String, KitWindowAppRule>{};
    final rawRules = raw['rules'];
    if (rawRules is List) {
      for (final item in rawRules) {
        final rule = KitWindowAppRule.fromJson(item);
        if (rule != null) parsed[rule.normalizedAppId] = rule;
      }
    } else if (rawRules is Map) {
      for (final entry in rawRules.entries) {
        final rule = KitWindowAppRule.fromJson(entry.value);
        if (rule != null) parsed[rule.normalizedAppId] = rule;
      }
    }
    return KitWindowAppRulesState(
      autoFusionEnabled: auto,
      rules: Map<String, KitWindowAppRule>.unmodifiable(parsed),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! KitWindowAppRulesState ||
        other.autoFusionEnabled != autoFusionEnabled ||
        other.rules.length != rules.length) {
      return false;
    }
    for (final entry in rules.entries) {
      if (other.rules[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(autoFusionEnabled, Object.hashAllUnordered(rules.values));
}

/// Curated macOS-aligned swatch presets for custom per-app titlebars.
const List<int> kKitWindowTitlebarSwatches = <int>[
  0xFF1A1B35, // Deep Indigo / Luciole Navy
  0xFF1E1E2E, // Obsidian Slate / Terminal Dark
  0xFF282A36, // Charcoal Graphite
  0xFF1B2B28, // Deep Forest Pine
  0xFF2B1F2E, // Dark Plum
  0xFF2C261F, // Warm Espresso
  0xFFF2F3F6, // macOS Light Mist
  0xFFFAF6EE, // Warm Paper
  0xFFEBF2FA, // Ice Blue Tint
];

/// Parses `#RRGGBB` or `#AARRGGBB` hex color strings into opaque `0xFFRRGGBB`.
int? parseHexColorArgb(String raw) {
  var s = raw.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (s.startsWith('0x') || s.startsWith('0X')) s = s.substring(2);
  if (s.length == 6) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return 0xFF000000 | v;
  } else if (s.length == 8) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return 0xFF000000 | (v & 0x00FFFFFF);
  }
  return null;
}

/// Formats an ARGB integer as `#RRGGBB`.
String formatHexRgb(int argb) =>
    '#${(argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Euclidean distance in 8-bit sRGB space (`0..441.67`) used for sample
/// hysteresis so blinking cursors or subtle hover states never cause flicker.
double kitRgbColorDistance(int argbA, int argbB) {
  final dr = ((argbA >> 16) & 0xFF) - ((argbB >> 16) & 0xFF);
  final dg = ((argbA >> 8) & 0xFF) - ((argbB >> 8) & 0xFF);
  final db = (argbA & 0xFF) - (argbB & 0xFF);
  return math.sqrt(dr * dr + dg * dg + db * db);
}

/// WCAG 2.1 relative luminance (`0.0` black .. `1.0` white) for an ARGB color.
double kitArgbLuminance(int argb) {
  double linearize(int channel) {
    final s = (channel & 0xFF) / 255.0;
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(argb >> 16);
  final g = linearize(argb >> 8);
  final b = linearize(argb);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

int _lerpArgb(int a, int b, double t) {
  final k = t.clamp(0.0, 1.0);
  int ch(int shift) {
    final ca = (a >> shift) & 0xFF;
    final cb = (b >> shift) & 0xFF;
    return (ca + (cb - ca) * k).round().clamp(0, 255);
  }

  return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0);
}

/// Clamps HSL saturation of [argb] to [maxSaturation] while preserving hue and
/// perceptual lightness, keeping auto-fused titlebars tasteful over neon UIs.
int _clampHslSaturation(int argb, double maxSaturation) {
  final r = ((argb >> 16) & 0xFF) / 255.0;
  final g = ((argb >> 8) & 0xFF) / 255.0;
  final b = (argb & 0xFF) / 255.0;
  final maxC = math.max(r, math.max(g, b));
  final minC = math.min(r, math.min(g, b));
  final delta = maxC - minC;
  final l = (maxC + minC) * 0.5;
  if (delta < 1e-6) return 0xFF000000 | (argb & 0x00FFFFFF);

  final s = delta / (1.0 - (2.0 * l - 1.0).abs());
  if (s <= maxSaturation) return 0xFF000000 | (argb & 0x00FFFFFF);

  double h;
  if (maxC == r) {
    h = ((g - b) / delta) % 6.0;
  } else if (maxC == g) {
    h = ((b - r) / delta) + 2.0;
  } else {
    h = ((r - g) / delta) + 4.0;
  }
  h *= 60.0;
  if (h < 0) h += 360.0;

  final c = (1.0 - (2.0 * l - 1.0).abs()) * maxSaturation;
  final x = c * (1.0 - (((h / 60.0) % 2.0) - 1.0).abs());
  final m = l - c * 0.5;
  double rr, gg, bb;
  if (h < 60) {
    rr = c;
    gg = x;
    bb = 0;
  } else if (h < 120) {
    rr = x;
    gg = c;
    bb = 0;
  } else if (h < 180) {
    rr = 0;
    gg = c;
    bb = x;
  } else if (h < 240) {
    rr = 0;
    gg = x;
    bb = c;
  } else if (h < 300) {
    rr = x;
    gg = 0;
    bb = c;
  } else {
    rr = c;
    gg = 0;
    bb = x;
  }
  final ri = ((rr + m) * 255.0).round().clamp(0, 255);
  final gi = ((gg + m) * 255.0).round().clamp(0, 255);
  final bi = ((bb + m) * 255.0).round().clamp(0, 255);
  return 0xFF000000 | (ri << 16) | (gi << 8) | bi;
}

/// Resolved window frame palette and surface metadata for one concrete window.
typedef ResolvedAppWindowFrame = ({
  KitWindowFramePalette palette,
  bool isDark,
  bool unifiedSeam,
  int? appliedColorArgb,
});

/// Derives a macOS Unified Titlebar palette from [sourceArgb]:
/// - Optional HSL saturation clamping (`S <= 0.36`) for auto-fused colors
/// - Automatic dark/light semantic text & rim selection from WCAG luminance
/// - Subtle overhead light gradient ending exactly at the fused bottom color
/// - Tasteful inactive-window convergence toward neutral slate/mist
ResolvedAppWindowFrame deriveUnifiedTitlebarPalette({
  required KitWindowFrameSpec spec,
  required int sourceArgb,
  required bool active,
  required int accentArgb,
  required bool clampSaturation,
}) {
  final opaque = 0xFF000000 | (sourceArgb & 0x00FFFFFF);
  final base = clampSaturation ? _clampHslSaturation(opaque, 0.36) : opaque;
  final isDarkTone = kitArgbLuminance(base) < 0.36;

  // Start from the matching dark/light preset palette so traffic-light colors,
  // muted inactive dots, and close-hover accents stay 100% consistent.
  final presetBase = spec.resolvePalette(
    dark: isDarkTone,
    active: active,
    accentArgb: accentArgb,
  );

  // Inactive windows gently converge 10% toward neutral slate/mist so focus
  // hierarchy stays legible at a glance (matching macOS AppKit).
  final neutralTarget = isDarkTone ? 0xFF262830 : 0xFFEFEFF3;
  final bottomColor = active ? base : _lerpArgb(base, neutralTarget, 0.12);
  final topLift = isDarkTone
      ? (active ? 0.055 : 0.025)
      : (active ? 0.12 : 0.05);
  final topColor = _lerpArgb(bottomColor, 0xFFFFFFFF, topLift);

  final textArgb = isDarkTone
      ? (active ? 0xEBFFFFFF : 0x85FFFFFF)
      : (active ? 0xD9000000 : 0x73000000);
  final borderArgb = isDarkTone
      ? (active ? 0x2EFFFFFF : 0x1EFFFFFF)
      : (active ? 0x26000000 : 0x18000000);
  final buttonHoverArgb = isDarkTone ? 0x1FFFFFFF : 0x14000000;

  return (
    palette: KitWindowFramePalette(
      barArgb: bottomColor,
      barGradient: KitWindowFrameGradient(
        colors: <int>[topColor, bottomColor],
        angleDeg: 90.0,
      ),
      borderArgb: borderArgb,
      innerBorderArgb: presetBase.innerBorderArgb,
      outerBorderArgb: presetBase.outerBorderArgb,
      textArgb: textArgb,
      textShadowArgb: presetBase.textShadowArgb,
      textGlowArgb: presetBase.textGlowArgb,
      buttonBgArgb: presetBase.buttonBgArgb,
      buttonBorderArgb: presetBase.buttonBorderArgb,
      buttonHoverArgb: buttonHoverArgb,
      buttonPressedArgb: presetBase.buttonPressedArgb,
      closeBgArgb: presetBase.closeBgArgb,
      closeHoverBgArgb: presetBase.closeHoverBgArgb,
      closeHoverFgArgb: presetBase.closeHoverFgArgb,
      closeGlowArgb: presetBase.closeGlowArgb,
      trafficCloseArgb: presetBase.trafficCloseArgb,
      trafficMinimizeArgb: presetBase.trafficMinimizeArgb,
      trafficZoomArgb: presetBase.trafficZoomArgb,
      trafficGlyphArgb: presetBase.trafficGlyphArgb,
      material: presetBase.material,
      aeroGlossOpacity: presetBase.aeroGlossOpacity,
    ),
    isDark: isDarkTone,
    unifiedSeam: true,
    appliedColorArgb: bottomColor,
  );
}

/// Resolves the effective window frame palette for [appId] using the 3-tier
/// priority chain: explicit per-app rule -> auto-fusion -> system brightness.
ResolvedAppWindowFrame resolveAppWindowFramePalette({
  required KitWindowFrameSpec spec,
  required bool systemDark,
  required bool active,
  required int accentArgb,
  required String appId,
  required int? sampledColorArgb,
  required KitWindowAppRulesState state,
}) {
  final rule = state.ruleFor(appId);
  final mode = state.effectiveModeFor(appId);

  switch (mode) {
    case KitWindowTitlebarMode.custom:
      final custom = rule?.customColorArgb;
      if (custom != null) {
        return deriveUnifiedTitlebarPalette(
          spec: spec,
          sourceArgb: custom,
          active: active,
          accentArgb: accentArgb,
          clampSaturation: false,
        );
      }
      return (
        palette: spec.resolvePalette(
          dark: systemDark,
          active: active,
          accentArgb: accentArgb,
        ),
        isDark: systemDark,
        unifiedSeam: false,
        appliedColorArgb: null,
      );
    case KitWindowTitlebarMode.light:
      return (
        palette: spec.resolvePalette(
          dark: false,
          active: active,
          accentArgb: accentArgb,
        ),
        isDark: false,
        unifiedSeam: false,
        appliedColorArgb: null,
      );
    case KitWindowTitlebarMode.dark:
      return (
        palette: spec.resolvePalette(
          dark: true,
          active: active,
          accentArgb: accentArgb,
        ),
        isDark: true,
        unifiedSeam: false,
        appliedColorArgb: null,
      );
    case KitWindowTitlebarMode.auto:
      if (sampledColorArgb != null) {
        return deriveUnifiedTitlebarPalette(
          spec: spec,
          sourceArgb: sampledColorArgb,
          active: active,
          accentArgb: accentArgb,
          clampSaturation: true,
        );
      }
      return (
        palette: spec.resolvePalette(
          dark: systemDark,
          active: active,
          accentArgb: accentArgb,
        ),
        isDark: systemDark,
        unifiedSeam: false,
        appliedColorArgb: null,
      );
    case KitWindowTitlebarMode.system:
      return (
        palette: spec.resolvePalette(
          dark: systemDark,
          active: active,
          accentArgb: accentArgb,
        ),
        isDark: systemDark,
        unifiedSeam: false,
        appliedColorArgb: null,
      );
  }
}
