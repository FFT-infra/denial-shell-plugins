import 'dart:async';
import 'dart:io' show Process;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_audio_spectrum.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';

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

/// Optional real-time PipeWire audio spectrum pill for the Top Bar or Custom
/// Module Studio. Strictly zero-idle when nothing is playing.
class BarAudioSpectrumPill extends ConsumerStatefulWidget {
  const BarAudioSpectrumPill({
    required this.services,
    required this.ink,
    this.horizontal = true,
    this.crossExtent = 28,
    this.bandCount = 12,
    this.width = 56,
    this.style = 'bars',
    this.hideWhenIdle = true,
    this.captureAllAudio = false,
    this.useAccent = false,
    super.key,
  });

  final ShellServices services;
  final Color ink;
  final bool horizontal;
  final double crossExtent;
  final int bandCount;
  final double width;
  final String style;
  final bool hideWhenIdle;
  final bool captureAllAudio;
  final bool useAccent;

  @override
  ConsumerState<BarAudioSpectrumPill> createState() =>
      _BarAudioSpectrumPillState();
}

class _BarAudioSpectrumPillState extends ConsumerState<BarAudioSpectrumPill> {
  final Object _token = Object();
  bool _demanding = false;

  @override
  void initState() {
    super.initState();
    AudioSpectrumFeed.instance.addListener(_onFeed);
  }

  @override
  void dispose() {
    AudioSpectrumFeed.instance.removeListener(_onFeed);
    AudioSpectrumFeed.instance.release(_token);
    super.dispose();
  }

  void _onFeed() {
    if (mounted) setState(() {});
  }

  void _syncDemand(bool active) {
    if (_demanding == active) return;
    _demanding = active;
    AudioSpectrumFeed.instance.setDemand(_token, active: active);
  }

  @override
  Widget build(BuildContext context) {
    final media = ref.watch(widget.services.media).value;
    final playing = media != null && media.available && media.playing;
    final active = widget.captureAllAudio || playing;
    _syncDemand(active);

    final raw = AudioSpectrumFeed.instance.bands;
    final silent = raw.every((v) => v <= 0.008);
    if (widget.hideWhenIdle && !active && silent) {
      return const SizedBox.shrink();
    }

    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final barColor = widget.useAccent ? accent : widget.ink;
    final w = widget.horizontal
        ? widget.width.clamp(32.0, 140.0)
        : (widget.crossExtent - 8).clamp(18.0, 36.0);
    final h = widget.horizontal
        ? (widget.crossExtent - 10).clamp(12.0, 24.0)
        : widget.width.clamp(32.0, 88.0);

    return BarButton(
      ink: widget.ink,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      onTap: () => ref.read(widget.services.mediaCommands).playPause(),
      child: SizedBox(
        width: w,
        height: h,
        child: CustomPaint(
          painter: _SpectrumPainter(
            sourceBands: raw,
            count: widget.bandCount.clamp(6, 20),
            color: barColor,
            style: widget.style,
          ),
        ),
      ),
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  const _SpectrumPainter({
    required this.sourceBands,
    required this.count,
    required this.color,
    required this.style,
  });

  final List<double> sourceBands;
  final int count;
  final Color color;
  final String style;

  @override
  void paint(Canvas canvas, Size size) {
    if (count <= 0 || size.width <= 0 || size.height <= 0) return;
    final gap = count > 14 ? 1.5 : 2.0;
    final barW = math.max(1.5, (size.width - gap * (count - 1)) / count);
    final paint = Paint()
      ..color = color.withValues(alpha: 0.88)
      ..style = PaintingStyle.fill;
    final srcLen = sourceBands.length;
    final radius = Radius.circular(barW / 2);

    for (var i = 0; i < count; i++) {
      final srcIdx = srcLen == 0
          ? 0
          : ((i * srcLen) / count).floor().clamp(0, srcLen - 1);
      final v = srcLen == 0 ? 0.0 : sourceBands[srcIdx].clamp(0.0, 1.0);
      final x = i * (barW + gap);
      final minH = math.min(2.5, size.height * 0.22);
      final h = minH + (size.height - minH) * v;
      if (style == 'dots') {
        final dotR = math.max(1.2, barW * 0.5);
        final cy = size.height - dotR - (size.height - dotR * 2) * v;
        canvas.drawCircle(Offset(x + barW / 2, cy), dotR, paint);
      } else if (style == 'mirror') {
        final top = (size.height - h) / 2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, top, barW, h), radius),
          paint,
        );
      } else {
        final top = size.height - h;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, top, barW, h), radius),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter oldDelegate) =>
      oldDelegate.count != count ||
      oldDelegate.color != color ||
      oldDelegate.style != style ||
      !identical(oldDelegate.sourceBands, sourceBands);
}
