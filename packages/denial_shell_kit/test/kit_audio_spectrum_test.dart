import 'dart:math' as math;
import 'dart:typed_data';

import 'package:denial_shell_kit/kit_audio_spectrum.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('FAIL: $message');
}

int _argMax(List<double> values) {
  var best = 0;
  for (var i = 1; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  return best;
}

void main() {
  final proc = KitAudioSpectrumProcessor(
    fftSize: 256,
    sampleRate: 16000,
    bandCount: 12,
    attack: 1.0,
    release: 0.5,
  );

  // 1. Silence produces zero energy.
  proc.pushSamples(List<double>.filled(256, 0.0));
  _expect(proc.isSilent, 'silence yields silent bands');

  // 2. Low-frequency sine wave (250 Hz) peaks in the lower third of bands.
  final lowWave = List<double>.generate(
    256,
    (i) => 0.8 * math.sin(2.0 * math.pi * 250.0 * i / 16000.0),
  );
  proc.pushSamples(lowWave);
  final lowPeak = _argMax(proc.bands);
  _expect(lowPeak <= 4, '250 Hz sine peaks in lower bands (got $lowPeak)');
  _expect(proc.bands[lowPeak] > 0.5, '250 Hz peak is strong');

  // 3. High-frequency sine wave (4000 Hz) via raw Float32le bytes peaks in upper bands.
  proc.reset();
  final byteData = ByteData(256 * 4);
  for (var i = 0; i < 256; i++) {
    final s = 0.8 * math.sin(2.0 * math.pi * 4000.0 * i / 16000.0);
    byteData.setFloat32(i * 4, s, Endian.little);
  }
  proc.pushFloat32Bytes(byteData.buffer.asUint8List());
  final highPeak = _argMax(proc.bands);
  _expect(highPeak >= 8, '4000 Hz sine peaks in upper bands (got $highPeak)');

  // 4. Decay steps return to silence cleanly.
  for (var step = 0; step < 20; step++) {
    proc.decayStep();
  }
  _expect(proc.isSilent, 'decay steps return to silence');
}
