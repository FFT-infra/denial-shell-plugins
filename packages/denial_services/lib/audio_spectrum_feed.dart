import 'dart:async';
import 'dart:io' show Process;

import 'package:flutter/foundation.dart';

import 'detached_run.dart';
import 'kit_audio_spectrum.dart';

/// Shared zero-idle PipeWire / PulseAudio monitor PCM capture feeding real-time
/// FFT bars.
///
/// Strictly zero-idle: no subprocess and no timer exist unless at least one
/// visible widget requests capture AND audio playback is active (or
/// `captureAllAudio` is explicitly enabled).
class AudioSpectrumFeed extends ChangeNotifier {
  AudioSpectrumFeed._();

  static final AudioSpectrumFeed instance = AudioSpectrumFeed._();

  final Map<Object, bool> _subscribers = <Object, bool>{};
  final KitAudioSpectrumProcessor _processor = KitAudioSpectrumProcessor(
    fftSize: 256,
    sampleRate: 16000,
    bandCount: 16,
  );

  Process? _process;
  StreamSubscription<List<int>>? _stdoutSub;
  Timer? _notifyThrottle;
  Timer? _decayTimer;
  bool _dirty = false;
  bool _starting = false;
  List<double> _snapshot = List<double>.filled(16, 0.0, growable: false);

  List<double> get bands => _snapshot;

  bool get isCapturing => _process != null;

  /// Registers or updates whether [token] currently needs live capture.
  void setDemand(Object token, {required bool active}) {
    final prev = _subscribers[token];
    if (prev == active) return;
    _subscribers[token] = active;
    _reconcile();
  }

  void release(Object token) {
    if (_subscribers.remove(token) != null) {
      _reconcile();
    }
  }

  void _reconcile() {
    final shouldRun = _subscribers.values.any((active) => active);
    if (shouldRun) {
      _decayTimer?.cancel();
      _decayTimer = null;
      if (_process == null && !_starting) {
        unawaited(_startCapture());
      }
    } else {
      _stopCapture();
      _startDecayIfNeeded();
    }
  }

  Future<void> _startCapture() async {
    if (_starting || _process != null) return;
    _starting = true;
    try {
      Process? proc;
      try {
        proc = await startTethered(const <String>[
          'pw-cat',
          '--record',
          '--raw',
          '-P',
          'stream.capture.sink=true',
          '--format',
          'f32',
          '--rate',
          '16000',
          '--channels',
          '1',
          '-',
        ]);
      } on Object {
        try {
          proc = await startTethered(const <String>[
            'parec',
            '--raw',
            '--format=float32le',
            '--rate=16000',
            '--channels=1',
            '--device=@DEFAULT_MONITOR@',
          ]);
        } on Object {
          proc = null;
        }
      }
      if (proc == null) return;
      // Check if demand disappeared while spawning.
      if (!_subscribers.values.any((a) => a)) {
        stopTethered(proc);
        return;
      }
      _process = proc;
      // Drain stderr silently so the child process never blocks on a full pipe.
      proc.stderr.drain<void>().catchError((Object _) {});
      _stdoutSub = proc.stdout.listen(
        _onPcmChunk,
        onError: (Object _) => _stopCapture(),
        onDone: () {
          if (identical(_process, proc)) {
            _process = null;
            _stdoutSub = null;
          }
        },
        cancelOnError: true,
      );
    } finally {
      _starting = false;
    }
  }

  void _onPcmChunk(List<int> chunk) {
    if (chunk.isEmpty) return;
    final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    _processor.pushFloat32Bytes(bytes);
    _dirty = true;
    _notifyThrottle ??= Timer(const Duration(milliseconds: 33), () {
      _notifyThrottle = null;
      if (!_dirty) return;
      _dirty = false;
      _snapshot = _processor.bands;
      notifyListeners();
    });
  }

  void _stopCapture() {
    _notifyThrottle?.cancel();
    _notifyThrottle = null;
    _dirty = false;
    unawaited(_stdoutSub?.cancel());
    _stdoutSub = null;
    final proc = _process;
    _process = null;
    if (proc != null) {
      stopTethered(proc);
    }
  }

  void _startDecayIfNeeded() {
    if (_processor.isSilent) {
      _decayTimer?.cancel();
      _decayTimer = null;
      return;
    }
    _decayTimer ??= Timer.periodic(const Duration(milliseconds: 33), (timer) {
      _processor.decayStep();
      _snapshot = _processor.bands;
      notifyListeners();
      if (_processor.isSilent) {
        timer.cancel();
        _decayTimer = null;
      }
    });
  }
}
