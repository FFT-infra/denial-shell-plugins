import 'dart:async';
import 'dart:io' show Process;

import 'package:flutter/foundation.dart';

import 'detached_run.dart';
import 'kit_audio_spectrum.dart';

/// Shared zero-idle PipeWire / PulseAudio monitor PCM capture feeding real-time
/// FFT bars, with an anti-pop linger buffer so rapid pause/resume or track
/// transitions do not repeatedly tear down and recreate the PipeWire monitor
/// stream.
///
/// Strictly zero-idle at rest: once all subscribers drop to inactive, bands
/// smoothly decay to zero immediately and the capture subprocess terminates
/// after [lingerDuration] if no new demand arrives.
class AudioSpectrumFeed extends ChangeNotifier {
  AudioSpectrumFeed._();

  static final AudioSpectrumFeed instance = AudioSpectrumFeed._();

  /// Duration the PipeWire monitor capture stream stays warm after demand
  /// drops to zero to prevent audible PipeWire stream teardown pops during
  /// quick track skips or brief pauses.
  static const Duration defaultLingerDuration = Duration(milliseconds: 2500);

  Duration lingerDuration = defaultLingerDuration;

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
  Timer? _lingerTimer;
  bool _dirty = false;
  bool _starting = false;
  bool _activelyConsuming = false;
  List<double> _snapshot = List<double>.filled(16, 0.0, growable: false);

  List<double> get bands => _snapshot;

  bool get isCapturing => _process != null;

  bool get isLingering => _lingerTimer != null;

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

  /// Immediately tears down capture without waiting for [lingerDuration].
  void stopImmediately() {
    _subscribers.clear();
    _activelyConsuming = false;
    _lingerTimer?.cancel();
    _lingerTimer = null;
    _stopCapture();
    _startDecayIfNeeded();
  }

  void _reconcile() {
    final shouldRun = _subscribers.values.any((active) => active);
    _activelyConsuming = shouldRun;
    if (shouldRun) {
      _lingerTimer?.cancel();
      _lingerTimer = null;
      _decayTimer?.cancel();
      _decayTimer = null;
      if (_process == null && !_starting) {
        unawaited(_startCapture());
      }
    } else {
      _startDecayIfNeeded();
      if (_process != null && _lingerTimer == null) {
        if (lingerDuration <= Duration.zero) {
          _stopCapture();
        } else {
          _lingerTimer = Timer(lingerDuration, () {
            _lingerTimer = null;
            if (!_subscribers.values.any((a) => a)) {
              _stopCapture();
            }
          });
        }
      }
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
      if (!_subscribers.values.any((a) => a)) {
        stopTethered(proc);
        return;
      }
      _process = proc;
      proc.stderr.drain<void>().catchError((Object _) {});
      _stdoutSub = proc.stdout.listen(
        _onPcmChunk,
        onError: (Object _) => _stopCapture(),
        onDone: () {
          if (identical(_process, proc)) {
            _process = null;
            _stdoutSub = null;
            _lingerTimer?.cancel();
            _lingerTimer = null;
          }
        },
        cancelOnError: true,
      );
    } finally {
      _starting = false;
    }
  }

  void _onPcmChunk(List<int> chunk) {
    // Keep draining stdout during linger so PipeWire never blocks, without
    // pushing audio energy into the decaying UI bars.
    if (!_activelyConsuming || chunk.isEmpty) return;
    final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    _processor.pushFloat32Bytes(bytes);
    _dirty = true;
    _notifyThrottle ??= Timer(const Duration(milliseconds: 33), () {
      _notifyThrottle = null;
      if (!_dirty || !_activelyConsuming) return;
      _dirty = false;
      _snapshot = _processor.bands;
      notifyListeners();
    });
  }

  void _stopCapture() {
    _lingerTimer?.cancel();
    _lingerTimer = null;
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
