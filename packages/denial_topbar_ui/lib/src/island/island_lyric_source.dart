import 'package:denial_flutter_sdk/models.dart' show MprisPlaybackState;
import 'package:denial_services/lyric_service.dart';
import 'package:flutter/foundation.dart';

import 'island_subline.dart';

class _ListenerAwareNotifier<T> extends ValueNotifier<T> {
  _ListenerAwareNotifier(super.value, this._onListenersChanged);

  final VoidCallback _onListenersChanged;
  int _count = 0;

  bool get observed => _count > 0;

  @override
  void addListener(VoidCallback listener) {
    _count++;
    super.addListener(listener);
    _onListenersChanged();
  }

  @override
  void removeListener(VoidCallback listener) {
    if (_count > 0) _count--;
    super.removeListener(listener);
    _onListenersChanged();
  }
}

/// Dynamic Island [IslandSubline] adapter backed by Layer-2 [LyricService].
///
/// Shares the exact same 3-tier waterfall (MPRIS `xesam:asText` -> sibling
/// `.lrc` -> cached LRCLIB) and zero-idle 250 ms position stepper with
/// `ShellDataBus` (`lyrics.*`) and desktop lyric widgets.
class IslandLyricSource implements IslandSubline {
  IslandLyricSource({this.allowOnline = true})
    : _service = LyricService(allowOnline: allowOnline);

  final bool allowOnline;
  final LyricService _service;
  bool _subscribed = false;

  late final _ListenerAwareNotifier<String?> _line =
      _ListenerAwareNotifier<String?>(null, _syncObservation);

  @override
  ValueListenable<String?> get line => _line;

  /// Follows [playback]. Safe to call during build: line updates fire from a
  /// microtask, loader completion, or the 250 ms timer.
  void follow(MprisPlaybackState? playback) {
    if (playback == null || !playback.available) {
      _service.follow(null);
      return;
    }
    _service.follow(
      LyricTrackDescriptor(
        serviceName: playback.serviceName,
        title: playback.title,
        artist: playback.artistLabel,
        album: playback.album,
        length: playback.length,
        playing: playback.playing,
        positionAt: playback.positionAt,
      ),
    );
  }

  void _syncObservation() {
    if (_line.observed && !_subscribed) {
      _subscribed = true;
      _service.addListener(_onSnapshot);
    } else if (!_line.observed && _subscribed) {
      _subscribed = false;
      _service.removeListener(_onSnapshot);
    }
  }

  void _onSnapshot(LyricSnapshot snapshot) {
    _line.value = snapshot.currentOrNull;
  }

  void dispose() {
    if (_subscribed) {
      _subscribed = false;
      _service.removeListener(_onSnapshot);
    }
    _service.dispose();
    _line.dispose();
  }
}
