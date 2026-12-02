import 'dart:io';
import 'dart:typed_data';

import 'package:denial_topbar/src/media_art_color.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('media_art_color_test failed: $message');
}

Uint8List _solidRgba(int r, int g, int b, int a, {int count = 16}) {
  final out = Uint8List(count * 4);
  for (var i = 0; i < count; i++) {
    out[i * 4] = r;
    out[i * 4 + 1] = g;
    out[i * 4 + 2] = b;
    out[i * 4 + 3] = a;
  }
  return out;
}

void main() {
  _expect(
    extractVibrantAccentArgb(Uint8List(0)) == null,
    'empty buffer returns null',
  );
  _expect(
    extractVibrantAccentArgb(_solidRgba(220, 40, 40, 0)) == null,
    'fully transparent artwork returns null',
  );
  _expect(
    extractVibrantAccentArgb(_solidRgba(128, 128, 128, 255)) == null,
    'monochrome grey artwork returns null',
  );

  final blue = extractVibrantAccentArgb(_solidRgba(20, 120, 240, 255));
  _expect(blue != null, 'vibrant blue artwork extracts a color');
  final bR = (blue! >> 16) & 0xff;
  final bB = blue & 0xff;
  _expect(bB > bR + 60, 'blue artwork stays strongly blue ($blue)');

  final crimson = extractVibrantAccentArgb(_solidRgba(180, 24, 48, 255));
  _expect(crimson != null, 'dark crimson artwork extracts a legible color');
  final cR = (crimson! >> 16) & 0xff;
  final cG = (crimson >> 8) & 0xff;
  _expect(cR > 160 && cR > cG + 60, 'crimson artwork lifts to legible red');

  stdout.writeln('All media artwork accent extraction tests passed.');
}
