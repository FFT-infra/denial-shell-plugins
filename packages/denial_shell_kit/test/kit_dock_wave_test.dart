import 'dart:typed_data';

import 'package:denial_shell_kit/kit_bar_backdrop.dart';
import 'package:denial_shell_kit/kit_dock_wave.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void main() {
  // 1. Proportional Dock metrics (4 + 4 + 8 + 54 + 16 = 86).
  final base = KitDockMetrics.forIconSize(54);
  _expect(base.iconSize == 54, 'base iconSize');
  _expect(base.iconGap == 16, 'base iconGap');
  _expect(base.thickness == 86, 'base thickness must be 86');
  final large = KitDockMetrics.forIconSize(108);
  _expect(large.iconGap == 32 && large.lengthPadding == 32, '2x scaled gaps');

  // 2. Integrated sinusoidal magnification hits exact peak at focus slot.
  const slot = 70.0;
  final wave = KitDockMagnification(
    focus: 210,
    amount: 1.0,
    peak: 1.6,
    slot: slot,
  );
  final centreWidth = wave.map(210 + slot / 2) - wave.map(210 - slot / 2);
  _expect(
    (centreWidth - slot * 1.6).abs() < 1e-6,
    'centre slot width should equal slot * peak',
  );
  _expect(wave.expansion > 0, 'wave should expand total length');

  // 3. Magnifier ramp + focus settle + hold.
  final mag = KitDockMagnifier()..setEnabled(true);
  _expect(mag.track(100), 'track starts magnification');
  for (var t = 0.0; t < 200; t += 16.0) {
    mag.advance(t);
  }
  _expect((mag.amount - 1.0).abs() < 1e-6, 'amount ramps to 1.0');
  mag.setHeld(true);
  _expect(!mag.track(250), 'held magnifier freezes focus');
  _expect((mag.focus - 100).abs() < 1e-3, 'held focus stays at 100');

  // 4. BarBackdrop WCAG contrast & busy texture gradient.
  final darkStyle = KitBarBackdrop.styleForSample(
    KitBarBackdrop.sampleColor(red: 20, green: 30, blue: 45),
  );
  _expect(darkStyle.useLightForeground, 'dark backdrop uses light foreground');
  _expect(!darkStyle.gradientVisible, 'flat dark sky needs no gradient');

  final midStyle = KitBarBackdrop.styleForSample(
    KitBarBackdrop.sampleColor(red: 190, green: 195, blue: 200),
  );
  _expect(!midStyle.useLightForeground, 'mid-bright backdrop uses dark foreground');
  _expect(
    midStyle.gradientVisible && midStyle.gradientArgb == 0x73ffffff,
    'mid-tone light backdrop enables pale protective gradient',
  );

  // Checkerboard strip should register high detail and force gradient.
  const w = 16;
  const h = 4;
  final rgba = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = (x + y).isEven ? 20 : 230;
      final o = (y * w + x) * 4;
      rgba[o] = v;
      rgba[o + 1] = v;
      rgba[o + 2] = v;
      rgba[o + 3] = 255;
    }
  }
  final busySample = KitBarBackdrop.sampleRgbaStrip(
    rgba: rgba,
    width: w,
    height: h,
  );
  _expect(busySample.valid && busySample.detail > 50, 'checkerboard is busy');
  final busyStyle = KitBarBackdrop.styleForSample(busySample);
  _expect(busyStyle.gradientVisible, 'busy wallpaper enables protective gradient');
}
