import 'dart:async';

import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/launcher_entry_bus.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island_timer.dart';

/// Topic-driven Zero-Idle publisher bridging countdown [islandTimer] (`timer`),
/// Unity launcher progress (`progress`), and screen-recording state
/// (`recording`) into Layer-2 [ShellDataBus] (`B3` primitive).
class ShellDataBusActivityPublisher {
  ShellDataBusActivityPublisher({
    required this.ref,
    required this.isMounted,
    required this.bus,
    required this.setTopicSubs,
  });

  final WidgetRef ref;
  final bool Function() isMounted;
  final ShellDataBus bus;
  final void Function(
    String topic,
    bool active,
    List<ProviderSubscription<Object?>> Function() attach,
    void Function() publishNow,
  ) setTopicSubs;

  bool _disposed = false;
  bool _timerListening = false;
  Timer? _timerTick;
  bool _recListening = false;
  Timer? _recTick;
  DateTime? _recordingStartedAt;

  bool _demands(String topic) =>
      bus.hasSubscribers(topic) || bus.hasSubscribers('*');

  void reconcileAll() {
    reconcileTimer();
    reconcileProgress();
    reconcileRecording();
  }

  void dispose() {
    _disposed = true;
    _detachTimer();
    _stopRecTick();
  }

  // ---------------------------------------------------------------------------
  // Countdown Timer (`timer.*`)
  // ---------------------------------------------------------------------------
  void reconcileTimer() {
    final active = _demands('timer');
    if (active && !_timerListening) {
      _timerListening = true;
      islandTimer.addListener(publishTimer);
      scheduleMicrotask(() {
        if (!_disposed && isMounted()) publishTimer();
      });
    } else if (!active && _timerListening) {
      _detachTimer();
    }
  }

  void _detachTimer() {
    if (_timerListening) {
      islandTimer.removeListener(publishTimer);
      _timerListening = false;
    }
    _timerTick?.cancel();
    _timerTick = null;
  }

  void publishTimer() {
    if (_disposed || !isMounted()) return;
    final now = DateTime.now();
    final active = islandTimer.active;
    final paused = islandTimer.paused;
    final rem = islandTimer.remaining(now);
    final total = islandTimer.total;
    final remSec = (rem.inMilliseconds / 1000).ceil().clamp(0, 86400);
    final totalSec = total.inSeconds.clamp(0, 86400);
    final progress = totalSec > 0
        ? ((1.0 - rem.inMilliseconds / total.inMilliseconds) * 100)
              .round()
              .clamp(0, 100)
        : 0;
    bus.publish('timer', <String, Object?>{
      'active': active,
      'paused': paused,
      'remainingSec': remSec,
      'totalSec': totalSec,
      'progress': progress,
      'label': active ? clockSpan(rem) : '0:00',
    });
    if (_timerListening && active && !paused) {
      _timerTick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_disposed &&
            _timerListening &&
            islandTimer.active &&
            !islandTimer.paused) {
          publishTimer();
        } else {
          _timerTick?.cancel();
          _timerTick = null;
        }
      });
    } else {
      _timerTick?.cancel();
      _timerTick = null;
    }
  }

  // ---------------------------------------------------------------------------
  // Unity Launcher Progress (`progress.*`)
  // ---------------------------------------------------------------------------
  void reconcileProgress() {
    setTopicSubs(
      'progress',
      _demands('progress'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(launcherEntriesProvider, (_, _) => publishProgress()),
      ],
      publishProgress,
    );
  }

  void publishProgress() {
    if (_disposed || !isMounted()) return;
    final entries = ref.read(launcherEntriesProvider);
    var totalCount = 0;
    var urgent = false;
    var maxFrac = 0.0;
    final items = <Map<String, Object?>>[];
    for (final e in entries.entries) {
      final entry = e.value;
      if (entry.idle) continue;
      final shownCount = entry.shownCount;
      if (shownCount > 0) totalCount += shownCount;
      if (entry.urgent) urgent = true;
      final p = (entry.shownProgress ?? 0.0).clamp(0.0, 1.0);
      if (p > maxFrac) maxFrac = p;
      items.add(<String, Object?>{
        'appId': e.key,
        'count': shownCount,
        'progress': (p * 100).round(),
        'urgent': entry.urgent,
      });
    }
    bus.publish('progress', <String, Object?>{
      'active': items.isNotEmpty,
      'count': totalCount,
      'percent': (maxFrac * 100).round(),
      'urgent': urgent,
      'items': items,
    });
  }

  // ---------------------------------------------------------------------------
  // Screen Recording (`recording.*`)
  // ---------------------------------------------------------------------------
  void reconcileRecording() {
    final wants = _demands('recording');
    _recListening = wants;
    setTopicSubs(
      'recording',
      wants,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(screenRecordingProvider, (_, _) => publishRecording()),
      ],
      publishRecording,
    );
    if (!wants) _stopRecTick();
  }

  void _stopRecTick() {
    _recListening = false;
    _recTick?.cancel();
    _recTick = null;
    _recordingStartedAt = null;
  }

  void publishRecording() {
    if (_disposed || !isMounted()) return;
    final rec = ref.read(screenRecordingProvider);
    if (rec.recording) {
      _recordingStartedAt ??= DateTime.now();
    } else {
      _recordingStartedAt = null;
    }
    final elapsed = rec.recording && _recordingStartedAt != null
        ? DateTime.now()
            .difference(_recordingStartedAt!)
            .inSeconds
            .clamp(0, 86400)
        : 0;
    bus.publish('recording', <String, Object?>{
      'active': rec.recording,
      'available': rec.available,
      'busy': rec.busy,
      'elapsedSec': elapsed,
      'label': clockSpan(Duration(seconds: elapsed)),
      'target': '',
    });
    _recTick?.cancel();
    if (_recListening && rec.recording) {
      _recTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_disposed && _recListening && ref.read(screenRecordingProvider).recording) {
          publishRecording();
        } else {
          _recTick?.cancel();
          _recTick = null;
        }
      });
    } else {
      _recTick = null;
    }
  }
}
