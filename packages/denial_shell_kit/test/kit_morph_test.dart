import 'package:denial_shell_kit/kit_control_math.dart';
import 'package:denial_shell_kit/kit_motion_pace.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAIL: $what');
}

bool _near(double a, double b, [double eps = 1e-9]) => (a - b).abs() < eps;

void main() {
  // Floating morph phase boundaries:
  // - home dissolves 0.10 -> 0.85
  // - detailShell blooms 0.02 -> 0.14 (clears once frame returns onto tile)
  // - detail foreground enters 0.08 -> 0.45
  _expect(
    kitFloatingHomeOpacity(0.0) == 1.0 &&
        kitFloatingDetailShellOpacity(0.0) == 0.0 &&
        kitFloatingDetailOpacity(0.0) == 0.0 &&
        _near(kitFloatingDetailShellBlurScale(0.0), 0.06),
    'at rest (0.0), only home is visible',
  );

  _expect(
    kitFloatingHomeOpacity(0.015) == 1.0 &&
        kitFloatingDetailShellOpacity(0.015) == 0.0 &&
        kitFloatingDetailOpacity(0.015) == 0.0,
    'during final settle tail (<0.02), shell has cleared so home stays crisp',
  );

  _expect(
    kitFloatingHomeOpacity(0.20) > 0.8 &&
        kitFloatingDetailShellOpacity(0.20) == 1.0 &&
        kitFloatingDetailOpacity(0.20) > 0.25 &&
        kitFloatingDetailShellBlurScale(0.20) > 0.60,
    'at 0.20, shell is full and detail content blooms inside moving glass frame',
  );

  _expect(
    kitFloatingHomeOpacity(0.50) > 0.4 &&
        kitFloatingHomeOpacity(0.50) < 0.55 &&
        kitFloatingDetailShellOpacity(0.50) == 1.0 &&
        kitFloatingDetailOpacity(0.50) == 1.0 &&
        kitFloatingDetailShellBlurScale(0.50) == 1.0,
    'at 0.50, home dissolves smoothly underneath full detail card',
  );

  _expect(
    kitFloatingHomeOpacity(0.85) == 0.0 &&
        kitFloatingDetailShellOpacity(0.85) == 1.0 &&
        kitFloatingDetailOpacity(0.85) == 1.0,
    'at 0.85, home grid has finished fading away behind detail card',
  );

  // Overshoot (e.g. 1.02) and settled (1.0) keep all opacities clamped in 0..1.
  for (final p in <double>[1.0, 1.02]) {
    _expect(
      kitFloatingHomeOpacity(p) == 0.0 &&
          kitFloatingDetailShellOpacity(p) == 1.0 &&
          kitFloatingDetailOpacity(p) == 1.0,
      'at $p, opacities stay clamped at settled values',
    );
  }

  // Snappy macOS-matched Liquid Control Centre detail spring (380, 0.88):
  // reaches target cleanly around ~265ms with < 0.5% overshoot and zero ring.
  final liquid = SpringMotion(0, stiffness: 380, dampingRatio: 0.88, target: 1);
  var peak = 0.0;
  for (var i = 0; i < 72; i++) {
    liquid.step(1 / 120);
    if (liquid.value > peak) peak = liquid.value;
  }
  _expect(
    peak > 1.0 && peak < 1.005,
    'liquid morph spring settles smoothly with < 0.5% overshoot (peak=$peak)',
  );
  _expect(
    (liquid.value - 1.0).abs() < 0.002,
    'liquid morph spring reaches settled state within 0.5s',
  );
}
