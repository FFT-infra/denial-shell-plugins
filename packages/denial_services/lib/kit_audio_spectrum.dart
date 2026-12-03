import 'dart:math' as math;
import 'dart:typed_data';

/// Pure-Dart lightweight FFT and logarithmic frequency-band analyzer for
/// real-time PipeWire audio visualization (zero Flutter / native dependencies).
class KitAudioSpectrumProcessor {
  KitAudioSpectrumProcessor({
    this.fftSize = 256,
    this.sampleRate = 16000,
    int bandCount = 12,
    this.attack = 0.55,
    this.release = 0.22,
  }) : assert((fftSize & (fftSize - 1)) == 0 && fftSize >= 64),
       bandCount = bandCount.clamp(4, 32),
       _window = _buildHannWindow(fftSize),
       _real = Float64List(fftSize),
       _imag = Float64List(fftSize),
       _ring = Float32List(fftSize),
       _bands = Float64List(bandCount.clamp(4, 32)),
       _binRanges = _buildLogBinRanges(
         fftSize: fftSize,
         sampleRate: sampleRate,
         bandCount: bandCount.clamp(4, 32),
       );

  final int fftSize;
  final int sampleRate;
  final int bandCount;
  final double attack;
  final double release;

  final Float64List _window;
  final Float64List _real;
  final Float64List _imag;
  final Float32List _ring;
  final Float64List _bands;
  final List<(int start, int end)> _binRanges;

  int _ringPos = 0;
  double _autoPeak = 0.25;

  /// Current smoothed band energies in `0.0..1.0`.
  List<double> get bands => List<double>.unmodifiable(_bands);

  /// Whether all bars have effectively decayed to zero.
  bool get isSilent {
    for (var i = 0; i < _bands.length; i++) {
      if (_bands[i] > 0.008) return false;
    }
    return true;
  }

  /// Appends little-endian 32-bit float mono PCM bytes and updates [bands].
  void pushFloat32Bytes(Uint8List bytes) {
    final count = bytes.length ~/ 4;
    if (count == 0) return;
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < count; i++) {
      final sample = data.getFloat32(i * 4, Endian.little);
      _ring[_ringPos] = sample.isFinite ? sample : 0.0;
      _ringPos = (_ringPos + 1) & (fftSize - 1);
    }
    _computeFrame();
  }

  /// Appends mono PCM float samples directly (handy for unit tests).
  void pushSamples(List<double> samples) {
    if (samples.isEmpty) return;
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      _ring[_ringPos] = s.isFinite ? s : 0.0;
      _ringPos = (_ringPos + 1) & (fftSize - 1);
    }
    _computeFrame();
  }

  /// Smoothly decays all bands toward zero when playback pauses or stops.
  void decayStep() {
    for (var i = 0; i < _bands.length; i++) {
      final next = _bands[i] * (1.0 - release);
      _bands[i] = next < 0.005 ? 0.0 : next;
    }
    _autoPeak = math.max(0.25, _autoPeak * 0.96);
  }

  void reset() {
    _ring.fillRange(0, _ring.length, 0.0);
    _bands.fillRange(0, _bands.length, 0.0);
    _ringPos = 0;
    _autoPeak = 0.25;
  }

  void _computeFrame() {
    final n = fftSize;
    var energySum = 0.0;
    for (var i = 0; i < n; i++) {
      final sample = _ring[(_ringPos + i) & (n - 1)];
      energySum += sample * sample;
      _real[i] = sample * _window[i];
      _imag[i] = 0.0;
    }
    if (energySum < 1e-10) {
      decayStep();
      return;
    }

    _fftInPlace(_real, _imag);

    var framePeak = 0.0;
    final raw = Float64List(bandCount);
    final invN = 2.0 / n;
    for (var b = 0; b < bandCount; b++) {
      final (start, end) = _binRanges[b];
      var peak = 0.0;
      var sum = 0.0;
      final span = math.max(1, end - start + 1);
      for (var k = start; k <= end; k++) {
        final mag =
            math.sqrt(_real[k] * _real[k] + _imag[k] * _imag[k]) * invN;
        if (mag > peak) peak = mag;
        sum += mag;
      }
      // Blend peak + average so both sharp harmonics and broadband percussion
      // register smoothly, with a mild treble boost to counter pink-noise rolloff.
      final tilt = 1.0 + (b / math.max(1, bandCount - 1)) * 0.65;
      final val = (peak * 0.65 + (sum / span) * 0.35) * tilt;
      raw[b] = val;
      if (val > framePeak) framePeak = val;
    }

    // Gentle auto-gain so quiet and loud streams stay expressive without clipping.
    if (framePeak > _autoPeak) {
      _autoPeak = _autoPeak * 0.65 + framePeak * 0.35;
    } else {
      _autoPeak = math.max(0.18, _autoPeak * 0.985 + framePeak * 0.015);
    }
    final norm = _autoPeak > 1e-5 ? _autoPeak : 1.0;

    for (var b = 0; b < bandCount; b++) {
      final linear = (raw[b] / norm).clamp(0.0, 1.0);
      // Perceptual gamma compression keeps moderate harmonics legible.
      final target = math.pow(linear, 0.72).toDouble().clamp(0.0, 1.0);
      final prev = _bands[b];
      final factor = target > prev ? attack : release;
      final next = prev + (target - prev) * factor;
      _bands[b] = next < 0.005 ? 0.0 : next.clamp(0.0, 1.0);
    }
  }

  static Float64List _buildHannWindow(int n) {
    final w = Float64List(n);
    final denom = n - 1;
    for (var i = 0; i < n; i++) {
      w[i] = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / denom));
    }
    return w;
  }

  static List<(int, int)> _buildLogBinRanges({
    required int fftSize,
    required int sampleRate,
    required int bandCount,
  }) {
    final half = fftSize ~/ 2;
    final binHz = sampleRate / fftSize;
    const minHz = 65.0;
    final maxHz = math.min(sampleRate * 0.46, 7400.0);
    final ratio = maxHz / minHz;
    final ranges = <(int, int)>[];
    var prevEnd = 0;
    for (var b = 0; b < bandCount; b++) {
      final f0 = minHz * math.pow(ratio, b / bandCount);
      final f1 = minHz * math.pow(ratio, (b + 1) / bandCount);
      var start = (f0 / binHz).floor().clamp(1, half - 1);
      var end = (f1 / binHz).ceil().clamp(start, half - 1);
      if (start <= prevEnd && prevEnd < half - 1) {
        start = prevEnd + 1;
        if (end < start) end = start;
      }
      prevEnd = end;
      ranges.add((start, end));
    }
    return ranges;
  }

  /// In-place iterative radix-2 Cooley-Tukey FFT.
  static void _fftInPlace(Float64List real, Float64List imag) {
    final n = real.length;
    var j = 0;
    for (var i = 1; i < n; i++) {
      var bit = n >> 1;
      for (; (j & bit) != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final halfLen = len >> 1;
      final angle = -2.0 * math.pi / len;
      final wLenR = math.cos(angle);
      final wLenI = math.sin(angle);
      for (var i = 0; i < n; i += len) {
        var wr = 1.0;
        var wi = 0.0;
        for (var k = 0; k < halfLen; k++) {
          final uR = real[i + k];
          final uI = imag[i + k];
          final vR = real[i + k + halfLen] * wr - imag[i + k + halfLen] * wi;
          final vI = real[i + k + halfLen] * wi + imag[i + k + halfLen] * wr;
          real[i + k] = uR + vR;
          imag[i + k] = uI + vI;
          real[i + k + halfLen] = uR - vR;
          imag[i + k + halfLen] = uI - vI;
          final nextWr = wr * wLenR - wi * wLenI;
          wi = wr * wLenI + wi * wLenR;
          wr = nextWr;
        }
      }
    }
  }
}
