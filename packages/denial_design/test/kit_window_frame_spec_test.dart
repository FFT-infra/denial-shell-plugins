import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_design/kit_window_frame_spec.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_window_frame_spec_test: $message');
}

void main() {
  // 1. Every archetype resolves cleanly to one of the 3 structural styles.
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
  }

  // 2. Active vs inactive palette discipline.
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

  // 3. Double-click tracker timing, slop, and third-click reset.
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
