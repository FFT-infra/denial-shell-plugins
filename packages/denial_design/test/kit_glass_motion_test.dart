import 'package:denial_design/kit_control_math.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAIL: $what');
}

void main() {
  // 1. Both opening and closing hide cleanly at alpha <= 0.002 so no final
  //    lingering frame survives right before overlay unmount.
  for (final closing in <bool>[false, true]) {
    for (final condensing in <bool>[false, true]) {
      final hidden = kitGlassTransitionAlphas(
        alpha: 0.002,
        condensing: condensing,
        closing: closing,
        condenseOpen: condensing,
        opticalWave: false,
        fadeFocusBlur: 0,
      );
      _expect(
        !hidden.visible,
        'alpha <= 0.002 must hide visible shell (closing=$closing, condensing=$condensing)',
      );
    }
  }

  // 2. Frame 0 pre-warm (0.002 < alpha <= 0.008) mounts BackdropFilter at
  //    sub-pixel blur (0.004) with zero fill/effect/tint so shader compilation
  //    never flashes blurry white cards.
  final prewarm = kitGlassTransitionAlphas(
    alpha: 0.005,
    condensing: true,
    closing: false,
    condenseOpen: true,
    opticalWave: false,
    fadeFocusBlur: 0,
  );
  _expect(
    prewarm.visible &&
        prewarm.blur > 0.0 &&
        prewarm.blur < 0.01 &&
        prewarm.fill == 0.0 &&
        prewarm.effect == 0.0 &&
        prewarm.color == 0.0,
    'condenseOpen prewarm keeps blur imperceptible (blur=${prewarm.blur})',
  );

  // 3. Control Centre condensing open keeps tonal darkening synchronized with
  //    optical blur/lens lead and blooms foreground content right behind.
  var prevBlur = 0.0;
  var prevContent = 0.0;
  for (var i = 1; i <= 10; i++) {
    final a = 0.008 + i * 0.099;
    final f = kitGlassTransitionAlphas(
      alpha: a,
      condensing: true,
      closing: false,
      condenseOpen: true,
      opticalWave: false,
      fadeFocusBlur: 0,
    );
    _expect(
      f.blur >= prevBlur && f.content >= prevContent,
      'condensing monotonic at $a',
    );
    _expect(
      f.color >= 0.45 * f.blur,
      'darkening/color stays coupled to blur at alpha=$a (color=${f.color}, blur=${f.blur})',
    );
    prevBlur = f.blur;
    prevContent = f.content;
  }
  final settled = kitGlassTransitionAlphas(
    alpha: 1.0,
    condensing: true,
    closing: false,
    condenseOpen: true,
    opticalWave: false,
    fadeFocusBlur: 0,
  );
  _expect(
    settled.blur == 1.0 &&
        settled.color == 1.0 &&
        settled.fill == 1.0 &&
        settled.content == 1.0,
    'settled frame hits exact 1.0 across all channels',
  );

  // 4. Closing popovers and Control Centre dissolve blur and ink together so
  //    no full-blur empty rectangle lingers on screen during reverse animation.
  for (final a in <double>[0.8, 0.5, 0.25, 0.08]) {
    final c = kitGlassTransitionAlphas(
      alpha: a,
      condensing: false,
      closing: true,
      condenseOpen: false,
      opticalWave: false,
      fadeFocusBlur: 0,
    );
    _expect(
      c.visible &&
          (c.blur - c.content).abs() < 1e-9 &&
          (c.blur - c.fill).abs() < 1e-9 &&
          (c.blur - c.color).abs() < 1e-9 &&
          c.blur < 0.99,
      'closing fades blur/fill/color/content in lockstep at alpha=$a (blur=${c.blur})',
    );
  }
}
