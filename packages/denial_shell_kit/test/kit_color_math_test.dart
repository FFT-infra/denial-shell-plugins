import 'package:denial_shell_kit/kit_color_math.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

List<double> _apply(List<double> m, double r, double g, double b, double a) =>
    <double>[
      m[0] * r + m[1] * g + m[2] * b + m[3] * a + m[4],
      m[5] * r + m[6] * g + m[7] * b + m[8] * a + m[9],
      m[10] * r + m[11] * g + m[12] * b + m[13] * a + m[14],
      m[15] * r + m[16] * g + m[17] * b + m[18] * a + m[19],
    ];

void main() {
  final light = kitGlassIconMatrix(dark: false);
  final dark = kitGlassIconMatrix(dark: true);
  _expect(light.length == 20 && dark.length == 20, '4x5 color matrices');

  // Alpha channel is preserved untouched for non-square icons (no box artifacts).
  final lightAlpha = _apply(light, 200, 50, 30, 0.5);
  final darkAlpha = _apply(dark, 200, 50, 30, 0.5);
  _expect(
    (lightAlpha[3] - 0.5).abs() < 1e-9 && (darkAlpha[3] - 0.5).abs() < 1e-9,
    'glass icon matrices preserve alpha channel exactly',
  );

  // Pure white is luminous frost in light mode and tamed smoked crystal in dark.
  final lightWhite = _apply(light, 255, 255, 255, 1.0);
  final darkWhite = _apply(dark, 255, 255, 255, 1.0);
  _expect(
    lightWhite[0] > 235 && lightWhite[2] <= 255,
    'light glass keeps highlights luminous without clipping wildly',
  );
  _expect(
    darkWhite[0] > 165 && darkWhite[0] < 205,
    'dark glass tames blinding white icon plates into smoked silver',
  );

  // Pure black lifts slightly into frosted slate/obsidian instead of dead crush.
  final lightBlack = _apply(light, 0, 0, 0, 1.0);
  final darkBlack = _apply(dark, 0, 0, 0, 1.0);
  _expect(
    lightBlack[0] > darkBlack[0] && darkBlack[0] > 15,
    'light glass shadows stay brighter than dark glass obsidian shadows',
  );

  // Cool glass bias: blue channel is slightly lifted over red for neutral input.
  _expect(
    lightBlack[2] > lightBlack[0] && darkBlack[2] > darkBlack[0],
    'both light and dark glass carry subtle cool crystal tint',
  );
}
