import 'package:denial_shell_kit/kit_control_math.dart';
import 'package:denial_shell_kit/kit_motion_pace.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAIL: $what');
}

bool _near(double a, double b, [double eps = 1e-9]) => (a - b).abs() < eps;

void main() {
  // Floating morph phase boundaries:
  // - home dissolves 0.0 -> 0.24
  // - detailShell blooms 0.0 -> 0.18 (takes over seamlessly before home clears)
  // - detail foreground enters 0.14 -> 0.68
  _expect(
    kitFloatingHomeOpacity(0.0) == 1.0 &&
        kitFloatingDetailShellOpacity(0.0) == 0.0 &&
        kitFloatingDetailOpacity(0.0) == 0.0,
    'at rest (0.0), only home is visible',
  );

  _expect(
    _near(kitFloatingHomeOpacity(0.12), 0.5) &&
        kitFloatingDetailShellOpacity(0.12) > 0.6 &&
        kitFloatingDetailOpacity(0.12) == 0.0,
    'during tile-to-shell handover (0.12), shell takes over before detail text enters',
  );

  _expect(
    kitFloatingHomeOpacity(0.24) == 0.0 &&
        kitFloatingDetailShellOpacity(0.24) == 1.0 &&
        kitFloatingDetailOpacity(0.24) > 0.15 &&
        kitFloatingDetailOpacity(0.24) < 0.25,
    'at 0.24, home is cleared, shell is full, and detail text starts fading in',
  );

  _expect(
    kitFloatingHomeOpacity(0.68) == 0.0 &&
        kitFloatingDetailShellOpacity(0.68) == 1.0 &&
        kitFloatingDetailOpacity(0.68) == 1.0,
    'at 0.68, detail foreground reaches full opacity',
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

  // Liquid Control Centre detail spring (380, 0.82) gives subtle breath (~1.1%)
  // and settles cleanly without ringing.
  final liquid = SpringMotion(0, stiffness: 380, dampingRatio: 0.82, target: 1);
  var peak = 0.0;
  for (var i = 0; i < 180; i++) {
    liquid.step(1 / 120);
    if (liquid.value > peak) peak = liquid.value;
  }
  _expect(
    peak > 1.005 && peak < 1.02,
    'liquid morph spring breathes ~1.1% without heavy overshoot (peak=$peak)',
  );
  _expect(
    (liquid.value - 1.0).abs() < 0.001,
    'liquid morph spring settles within 1.5s',
  );
}
