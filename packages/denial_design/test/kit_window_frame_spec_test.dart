import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_window_frame_spec.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_window_frame_spec_test: $message');
}

void main() {
  // 1. Legacy 3-way resolver + unified data spec mapping for every archetype.
  _expect(
    resolveKitWindowFrameStyle(KitShellArchetype.macos) ==
        KitWindowFrameStyle.macos,
    'macos maps to macOS traffic-light frame',
  );
  _expect(
    resolveKitWindowFrameStyle(KitShellArchetype.windows) ==
        KitWindowFrameStyle.windows,
    'windows maps to Fluent caption frame',
  );
  _expect(
    resolveKitWindowFrameStyle(KitShellArchetype.omarchy) ==
        KitWindowFrameStyle.omarchy,
    'omarchy maps to Omarchy sharp monochrome frame',
  );
  for (final arch in KitShellArchetype.values) {
    final s = resolveKitWindowFrameStyle(arch);
    _expect(KitWindowFrameStyle.values.contains(s), '$arch maps cleanly');
    final spec = KitWindowFrameSpec.forArchetype(arch);
    _expect(spec.id.isNotEmpty, '$arch resolves a data-driven KitWindowFrameSpec');
  }

  // 2. Capsule & Material no longer wrongly inherit sharp Omarchy frames.
  _expect(
    KitWindowFrameSpec.forArchetype(KitShellArchetype.noctalia).id == 'capsule',
    'noctalia/capsule gets rounded capsule window frame',
  );
  _expect(
    KitWindowFrameSpec.forArchetype(KitShellArchetype.dms).id == 'material',
    'dms/material gets tonal rounded material window frame',
  );
  for (final look in KitLook.builtins) {
    _expect(
      look.windowFrame != null,
      'built-in look "${look.id}" declares an explicit pure-data windowFrame',
    );
  }
  const dynamicFramedLook = KitLook(
    id: 'plugin-framed-look',
    label: 'Plugin Framed',
    windowFrame: KitWindowFrameSpec.capsule,
  );
  KitLook.registerBuiltin(dynamicFramedLook);
  try {
    _expect(
      KitLook.builtin('plugin-framed-look')?.windowFrame?.id == 'capsule',
      'dynamically registered plugin look keeps its explicit windowFrame',
    );
  } finally {
    KitLook.unregisterBuiltin('plugin-framed-look');
  }

  // 3. Active vs inactive palette discipline.
  const accent = 0xFF7AA2F7;
  final macActive = KitWindowFramePalette.resolve(
    style: KitWindowFrameStyle.macos,
    dark: true,
    active: true,
    accentArgb: accent,
  );
  final macInactive = KitWindowFramePalette.resolve(
    style: KitWindowFrameStyle.macos,
    dark: true,
    active: false,
    accentArgb: accent,
  );
  _expect(macActive.trafficCloseArgb == 0xFFFF5F57, 'mac active close red');
  _expect(
    macInactive.trafficCloseArgb != macActive.trafficCloseArgb &&
        macInactive.trafficCloseArgb == macInactive.trafficMinimizeArgb &&
        macInactive.trafficMinimizeArgb == macInactive.trafficZoomArgb,
    'mac inactive traffic lights dim uniformly to neutral grey',
  );

  final winActive = KitWindowFramePalette.resolve(
    style: KitWindowFrameStyle.windows,
    dark: false,
    active: true,
    accentArgb: accent,
  );
  _expect(
    winActive.closeHoverBgArgb == 0xFFC42B1C &&
        winActive.closeHoverFgArgb == 0xFFFFFFFF,
    'windows close hover uses Fluent red with white glyph',
  );

  final omarchyActive = KitWindowFramePalette.resolve(
    style: KitWindowFrameStyle.omarchy,
    dark: true,
    active: true,
    accentArgb: accent,
  );
  final omarchyInactive = KitWindowFramePalette.resolve(
    style: KitWindowFrameStyle.omarchy,
    dark: true,
    active: false,
    accentArgb: accent,
  );
  _expect(
    omarchyActive.borderArgb == accent &&
        omarchyInactive.borderArgb != accent,
    'omarchy active frame highlights border with accent, inactive dims',
  );

  // 4. Pure-JSON round-trip for Windows XP Luna (multi-stop gradient + thick
  //    bevel borders + rounded top / square bottom corners + bevel buttons).
  final xpJson = <String, Object?>{
    'id': 'winxp_luna',
    'base': 'windows',
    'titleBarHeight': 30,
    'borders': <String, Object?>{'left': 4, 'top': 4, 'right': 4, 'bottom': 4},
    'cornerRadiusTop': 8,
    'cornerRadiusBottom': 0,
    'material': 'gradient',
    'showAppIcon': true,
    'titleAlign': 'left',
    'titleFontSize': 13,
    'titleFontWeight': 700,
    'titleShadowOffsetY': 1,
    'buttonSide': 'right',
    'buttonStyle': 'bevel',
    'buttonOrder': <String>['minimize', 'maximize', 'close'],
    'buttonWidth': 21,
    'buttonHeight': 21,
    'buttonRadius': 3,
    'buttonGap': 2,
    'buttonEdgePadding': 5,
    'lightActive': <String, Object?>{
      'bar': '#FF0A246A',
      'barGradient': <String, Object?>{
        'colors': <String>['#FF3D95FF', '#FF0055E5', '#FF0054E3', '#FF2683FF'],
        'stops': <double>[0.0, 0.18, 0.85, 1.0],
        'angleDeg': 90,
      },
      'border': '#FF0054E3',
      'innerBorder': '#FF6FA8FF',
      'outerBorder': '#FF00138C',
      'text': '#FFFFFFFF',
      'textShadow': '#CC00138C',
      'buttonBg': '#FF2B7BF0',
      'buttonBorder': '#FFFFFFFF',
      'buttonHover': '#FF4A98FF',
      'closeBg': '#FFE04E38',
      'closeHoverBg': '#FFFF624A',
      'closeHoverFg': '#FFFFFFFF',
    },
  };
  final xpSpec = KitWindowFrameSpec.fromJson(xpJson)!;
  final xpRoundTrip = KitWindowFrameSpec.fromJson(xpSpec.toJson())!;
  _expect(xpRoundTrip.id == 'winxp_luna', 'XP id preserved');
  _expect(
    xpRoundTrip.borderLeft == 4.0 &&
        xpRoundTrip.cornerRadiusTop == 8.0 &&
        xpRoundTrip.cornerRadiusBottom == 0.0,
    'XP asymmetric top/bottom corners and 4px borders preserved',
  );
  _expect(
    xpRoundTrip.buttonStyle == KitWindowButtonStyle.bevel &&
        xpRoundTrip.material == KitWindowFrameMaterial.gradient,
    'XP bevel buttons and gradient material preserved',
  );
  final xpPal = xpRoundTrip.resolvePalette(
    dark: false,
    active: true,
    accentArgb: accent,
  );
  _expect(
    xpPal.barGradient != null &&
        xpPal.barGradient!.colors.length == 4 &&
        xpPal.closeBgArgb == 0xFFE04E38 &&
        xpPal.textShadowArgb == 0xCC00138C,
    'XP multi-stop gradient, resting red close button, and drop shadow resolved',
  );

  // 5. Pure-JSON round-trip for Windows 7 Aero (glass + diagonal gloss + wide
  //    top-anchored glowing red close button + text halo).
  final aeroJson = <String, Object?>{
    'id': 'win7_aero',
    'base': 'windows',
    'titleBarHeight': 32,
    'borders': <String, Object?>{'left': 6, 'top': 4, 'right': 6, 'bottom': 6},
    'cornerRadiusTop': 8,
    'cornerRadiusBottom': 8,
    'material': 'aeroGlass',
    'aeroGlossOpacity': 0.32,
    'titleShadowBlur': 10,
    'buttonStyle': 'aero',
    'buttonWidth': 29,
    'closeButtonWidth': 48,
    'buttonHeight': 20,
    'buttonRadius': 4,
    'buttonTopAnchored': true,
    'lightActive': <String, Object?>{
      'bar': '#B87CB7E8',
      'border': '#B87CB7E8',
      'innerBorder': '#AAFFFFFF',
      'outerBorder': '#AA1C3B57',
      'text': '#FF000000',
      'textGlow': '#E6FFFFFF',
      'buttonBg': '#44FFFFFF',
      'buttonBorder': '#991C3B57',
      'buttonHover': '#889EDBFF',
      'closeBg': '#D8C75050',
      'closeHoverBg': '#FFE83B28',
      'closeHoverFg': '#FFFFFFFF',
      'closeGlow': '#AAFF4530',
    },
  };
  final aeroSpec = KitWindowFrameSpec.fromJson(aeroJson)!;
  final aeroLook = KitLook.fromJson(<String, Object?>{
    'id': 'win7_aero_look',
    'windowFrame': aeroSpec.toJson(),
  });
  _expect(
    aeroLook.windowFrame?.material == KitWindowFrameMaterial.aeroGlass &&
        aeroLook.windowFrame?.closeButtonWidth == 48.0 &&
        aeroLook.windowFrame?.buttonTopAnchored == true,
    'KitLook serializes and restores Aero windowFrame cleanly',
  );

  // 6. Double-click tracker timing, slop, and third-click reset.
  final dc = KitDoubleClickTracker();
  _expect(
    !dc.press(const Duration(milliseconds: 100), 50, 20),
    'first press never completes double click',
  );
  _expect(
    dc.press(const Duration(milliseconds: 350), 53, 22),
    'second press within 400ms and 6px slop completes double click',
  );
  _expect(
    !dc.press(const Duration(milliseconds: 450), 53, 22),
    'third press starts a fresh sequence',
  );
  _expect(
    !dc.press(const Duration(milliseconds: 900), 53, 22),
    'press past 400ms does not complete double click',
  );
  _expect(
    !dc.press(const Duration(milliseconds: 1000), 80, 22),
    'press past 6px slop does not complete double click',
  );

  stdout.writeln('All kit_window_frame_spec_test cases passed.');
}
