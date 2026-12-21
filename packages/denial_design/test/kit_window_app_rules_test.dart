import 'package:denial_design/kit_window_app_rules.dart';
import 'package:denial_design/kit_window_frame_spec.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_window_app_rules_test: $message');
}

void main() {
  const spec = KitWindowFrameSpec.macos;
  const accent = 0xFF0A84FF;

  // 1. Auto-fusion derives a dark Unified Titlebar for dark navy apps in light mode.
  const autoState = KitWindowAppRulesState(autoFusionEnabled: true);
  final luciole = resolveAppWindowFramePalette(
    spec: spec,
    systemDark: false,
    active: true,
    accentArgb: accent,
    appId: 'dev.noctalia.luciole',
    sampledColorArgb: 0xFF1A1B35,
    state: autoState,
  );
  _expect(luciole.isDark, 'dark navy sample resolves dark titlebar tone');
  _expect(luciole.unifiedSeam, 'auto-fusion enables unified bottom seam');
  _expect(
    luciole.palette.textArgb == 0xEBFFFFFF,
    'dark unified titlebar picks bright white text ink',
  );
  _expect(
    luciole.palette.barGradient != null &&
        luciole.palette.barGradient!.colors.length == 2 &&
        luciole.palette.barGradient!.colors.last == 0xFF1A1B35,
    'bottom stop matches sampled window top edge color',
  );
  _expect(
    kitArgbLuminance(luciole.palette.barGradient!.colors.first) >
        kitArgbLuminance(luciole.palette.barGradient!.colors.last),
    'top stop is subtly brighter than bottom stop for overhead light sheen',
  );

  // 2. Auto-fusion derives a light Unified Titlebar with dark ink for bright apps.
  final brightApp = resolveAppWindowFramePalette(
    spec: spec,
    systemDark: true,
    active: true,
    accentArgb: accent,
    appId: 'org.example.notes',
    sampledColorArgb: 0xFFF5F5F7,
    state: autoState,
  );
  _expect(!brightApp.isDark, 'bright sample resolves light titlebar tone');
  _expect(brightApp.unifiedSeam, 'bright sample enables unified seam');
  _expect(
    brightApp.palette.textArgb == 0xD9000000,
    'light unified titlebar picks dark ink',
  );

  // 3. Explicit per-app rule overrides auto-fusion and system theme (case-insensitive).
  final overrideState = autoState.withRule(
    const KitWindowAppRule(
      appId: 'dev.noctalia.luciole',
      mode: KitWindowTitlebarMode.light,
    ),
  );
  final overridden = resolveAppWindowFramePalette(
    spec: spec,
    systemDark: true,
    active: true,
    accentArgb: accent,
    appId: 'DEV.NOCTALIA.LUCIOLE',
    sampledColorArgb: 0xFF1A1B35,
    state: overrideState,
  );
  _expect(!overridden.isDark, 'explicit light rule overrides dark sample');
  _expect(!overridden.unifiedSeam, 'forced light preset uses normal seam');
  _expect(overridden.appliedColorArgb == null, 'no fused tint on preset light');

  // 4. Auto-fusion clamps neon saturation; explicit custom color preserves tint.
  const neonGreen = 0xFF00FF22;
  final autoNeon = deriveUnifiedTitlebarPalette(
    spec: spec,
    sourceArgb: neonGreen,
    active: true,
    accentArgb: accent,
    clampSaturation: true,
  );
  final customNeon = deriveUnifiedTitlebarPalette(
    spec: spec,
    sourceArgb: neonGreen,
    active: true,
    accentArgb: accent,
    clampSaturation: false,
  );
  _expect(
    customNeon.appliedColorArgb == neonGreen,
    'custom mode preserves exact user-chosen tint',
  );
  _expect(
    autoNeon.appliedColorArgb != neonGreen &&
        kitRgbColorDistance(autoNeon.appliedColorArgb!, neonGreen) > 60.0,
    'auto mode clamps garish neon saturation toward tasteful macOS range',
  );

  // 5. Inactive windows converge subtly toward neutral while keeping contrast.
  final activeRes = deriveUnifiedTitlebarPalette(
    spec: spec,
    sourceArgb: 0xFF1A1B35,
    active: true,
    accentArgb: accent,
    clampSaturation: true,
  );
  final inactiveRes = deriveUnifiedTitlebarPalette(
    spec: spec,
    sourceArgb: 0xFF1A1B35,
    active: false,
    accentArgb: accent,
    clampSaturation: true,
  );
  _expect(
    inactiveRes.palette.barArgb != activeRes.palette.barArgb,
    'inactive fused titlebar shifts gently for clear focus hierarchy',
  );
  _expect(
    inactiveRes.palette.textArgb == 0x85FFFFFF,
    'inactive dark titlebar softens title ink',
  );

  // 6. JSON round-trip & normalization.
  final persisted = const KitWindowAppRulesState(autoFusionEnabled: false)
      .withRule(
        const KitWindowAppRule(
          appId: 'kitty',
          mode: KitWindowTitlebarMode.custom,
          customColorArgb: 0xFF1E1E2E,
        ),
      )
      .withRule(
        const KitWindowAppRule(
          appId: 'dev.noctalia.luciole',
          mode: KitWindowTitlebarMode.dark,
        ),
      );
  final decoded = KitWindowAppRulesState.fromJson(persisted.toJson());
  _expect(decoded == persisted, 'JSON round-trip preserves full state');
  _expect(!decoded.autoFusionEnabled, 'autoFusionEnabled round-trips false');
  _expect(
    decoded.ruleFor('KITTY')?.customColorArgb == 0xFF1E1E2E,
    'lookup normalizes appId case',
  );
  _expect(
    decoded.effectiveModeFor('unknown.app') == KitWindowTitlebarMode.system,
    'falls back to system when autoFusionEnabled is false',
  );

  // 7. Hex color parse/format helpers.
  _expect(parseHexColorArgb('#1a1b35') == 0xFF1A1B35, '6-digit hex parses');
  _expect(parseHexColorArgb('0x801a1b35') == 0xFF1A1B35, '8-digit hex parses');
  _expect(parseHexColorArgb('invalid') == null, 'invalid hex returns null');
  _expect(formatHexRgb(0xFF1A1B35) == '#1A1B35', 'formatHexRgb outputs #RRGGBB');
}
