/// Pure-Dart synchronized lyrics service sunk from Layer 4 (`IslandLyricSource`)
/// to Layer 2 (`denial_services`).
///
/// Resolves synchronized lyrics in 3 tiers:
/// 1. MPRIS `xesam:asText`
/// 2. Sibling local `.lrc` beside `xesam:url`
/// 3. Cached online lookup via LRCLIB (short timeout, silent offline fallback)
///
/// Zero-Idle guarantee: the 250 ms position stepper runs strictly while at
/// least one listener (or `lyrics` bus subscriber) is active AND playback is
/// playing AND synchronized lines exist.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';

import 'lrc_parser.dart';
import 'shell_data_bus.dart';

/// Origin of the loaded synchronized lyrics for the active track.
enum LyricSourceKind { none, mpris, localLrc, lrclib }

/// Pure-Dart playback descriptor consumed by [LyricService] (decoupled from
/// Flutter / SDK UI imports).
class LyricTrackDescriptor {
  const LyricTrackDescriptor({
    required this.serviceName,
    required this.title,
    required this.artist,
    required this.album,
    required this.length,
    required this.playing,
    required this.positionAt,
  });

  final String serviceName;
  final String title;
  final String artist;
  final String album;
  final Duration length;
  final bool playing;
  final Duration Function(DateTime now) positionAt;

  String get cacheKey =>
      '$serviceName\n$title\n$album\n${length.inMilliseconds}';
}

/// Immutable snapshot of the current synchronized lyric window (`lyrics.*`).
class LyricSnapshot {
  const LyricSnapshot({
    this.available = false,
    this.source = LyricSourceKind.none,
    this.current = '',
    this.prev = '',
    this.next = '',
    this.lineIndex = -1,
    this.lines = const <LyricLine>[],
  });

  static const LyricSnapshot empty = LyricSnapshot();

  final bool available;
  final LyricSourceKind source;
  final String current;
  final String prev;
  final String next;
  final int lineIndex;
  final List<LyricLine> lines;

  /// Current lyric text or `null` when silent/gap (matching `IslandSubline`).
  String? get currentOrNull => current.isEmpty ? null : current;

  Map<String, Object?> toBusMap() => <String, Object?>{
    'available': available,
    'source': source.name,
    'current': current,
    'prev': prev,
    'next': next,
    'lineIndex': lineIndex,
    'lines': <Map<String, Object?>>[
      for (final line in lines) line.toJson(),
    ],
  };

  @override
  bool operator ==(Object other) =>
      other is LyricSnapshot &&
      other.available == available &&
      other.source == source &&
      other.current == current &&
      other.prev == prev &&
      other.next == next &&
      other.lineIndex == lineIndex &&
      identical(other.lines, lines);

  @override
  int get hashCode =>
      Object.hash(available, source, current, prev, next, lineIndex, lines.length);
}

/// Injectable loader for deterministic pure-Dart unit testing.
typedef LyricLoader =
    Future<({List<LyricLine> lines, LyricSourceKind source})> Function(
      LyricTrackDescriptor track, {
      required bool allowOnline,
    });

/// Headless synchronized lyrics service publishing `lyrics.*` onto [ShellDataBus]
/// and notifying direct subscribers (such as `IslandLyricSource`).
class LyricService {
  LyricService({
    this.allowOnline = true,
    this.publishToBus = false,
    ShellDataBus? bus,
    LyricLoader? loader,
    DateTime Function()? clock,
  }) : _bus = bus ?? shellDataBus,
       _loader = loader,
       _clock = clock ?? DateTime.now;

  final bool allowOnline;
  final bool publishToBus;
  final ShellDataBus _bus;
  final LyricLoader? _loader;
  final DateTime Function() _clock;

  static const int _largestLrcBytes = 512 * 1024;
  static const int _maxCacheEntries = 48;
  static final Map<String, List<LyricLine>> _onlineCache =
      <String, List<LyricLine>>{};

  final List<void Function(LyricSnapshot snapshot)> _listeners =
      <void Function(LyricSnapshot snapshot)>[];

  DBusClient? _client;
  Timer? _tick;
  LyricTrackDescriptor? _track;
  String _trackKey = '';
  List<LyricLine> _lines = const <LyricLine>[];
  LyricSourceKind _source = LyricSourceKind.none;
  LyricSnapshot _snapshot = LyricSnapshot.empty;
  int _asked = 0;

  LyricSnapshot get snapshot => _snapshot;

  /// Exposed for unit testing of the Zero-Idle 250 ms timer guarantee.
  bool get isTickerRunning => _tick != null;

  bool get _hasDemand =>
      _listeners.isNotEmpty ||
      (publishToBus &&
          (_bus.hasSubscribers('lyrics') || _bus.hasSubscribers('*')));

  void addListener(void Function(LyricSnapshot snapshot) listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
      _syncTick();
    }
  }

  void removeListener(void Function(LyricSnapshot snapshot) listener) {
    if (_listeners.remove(listener)) {
      _syncTick();
    }
  }

  /// Synchronizes the zero-idle ticker when external [ShellDataBus] demand
  /// transitions on the `lyrics` topic.
  void syncBusDemand() => _syncTick();

  /// Follows [track]. Safe to invoke during build: notifications happen
  /// asynchronously from a microtask, loader completion, or the 250 ms timer.
  void follow(LyricTrackDescriptor? track) {
    _track = track;
    final nextKey = track == null ? '' : track.cacheKey;
    if (nextKey != _trackKey) {
      _trackKey = nextKey;
      _lines = const <LyricLine>[];
      _source = LyricSourceKind.none;
      final asked = ++_asked;
      scheduleMicrotask(() {
        if (asked != _asked) return;
        _setSnapshot(LyricSnapshot.empty);
        if (nextKey.isNotEmpty && track != null) {
          unawaited(_load(track, asked));
        }
      });
    }
    _syncTick();
  }

  /// Forces a fresh lyric lookup for the currently followed track (e.g. from
  /// `lyrics.refresh` action).
  Future<void> refresh() async {
    final track = _track;
    if (track == null) return;
    final key =
        '${track.artist.trim().toLowerCase()}|${track.title.trim().toLowerCase()}|${track.length.inSeconds}';
    _onlineCache.remove(key);
    final asked = ++_asked;
    await _load(track, asked);
  }

  void _syncTick() {
    final runs = _hasDemand && _lines.isNotEmpty && (_track?.playing ?? false);
    if (runs && _tick == null) {
      final asked = _asked;
      scheduleMicrotask(() {
        if (asked == _asked && _hasDemand) _step();
      });
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _step());
    } else if (!runs) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _step() {
    final track = _track;
    if (track == null || _lines.isEmpty) {
      _setSnapshot(LyricSnapshot.empty);
      return;
    }
    final pos = track.positionAt(_clock());
    final idx = lyricIndexAt(_lines, pos);
    final current = idx >= 0 ? _lines[idx].text : '';
    final prev = _previousNonEmpty(_lines, idx);
    final next = _nextNonEmpty(_lines, idx);
    _setSnapshot(
      LyricSnapshot(
        available: true,
        source: _source,
        current: current,
        prev: prev,
        next: next,
        lineIndex: current.isEmpty ? -1 : idx,
        lines: _lines,
      ),
    );
  }

  static String _previousNonEmpty(List<LyricLine> lines, int idx) {
    for (var i = idx - 1; i >= 0; i--) {
      if (lines[i].text.isNotEmpty) return lines[i].text;
    }
    return '';
  }

  static String _nextNonEmpty(List<LyricLine> lines, int idx) {
    final start = idx < 0 ? 0 : idx + 1;
    for (var i = start; i < lines.length; i++) {
      if (lines[i].text.isNotEmpty) return lines[i].text;
    }
    return '';
  }

  void _setSnapshot(LyricSnapshot next) {
    if (next == _snapshot) return;
    _snapshot = next;
    if (publishToBus) {
      _bus.publish('lyrics', next.toBusMap());
    }
    for (final fn in List<void Function(LyricSnapshot)>.of(_listeners)) {
      fn(next);
    }
  }

  Future<void> _load(LyricTrackDescriptor track, int asked) async {
    final customLoader = _loader;
    List<LyricLine> lines = const <LyricLine>[];
    LyricSourceKind source = LyricSourceKind.none;

    if (customLoader != null) {
      final loaded = await customLoader(track, allowOnline: allowOnline);
      lines = loaded.lines;
      source = loaded.source;
    } else {
      final loaded = await _defaultLoad(track);
      lines = loaded.lines;
      source = loaded.source;
    }

    if (asked != _asked) return;
    _lines = List<LyricLine>.unmodifiable(lines);
    _source = lines.isEmpty ? LyricSourceKind.none : source;
    _syncTick();
    if (_hasDemand || publishToBus) {
      _step();
    }
  }

  Future<({List<LyricLine> lines, LyricSourceKind source})> _defaultLoad(
    LyricTrackDescriptor track,
  ) async {
    var lines = const <LyricLine>[];
    var source = LyricSourceKind.none;
    try {
      final client = _client ??= DBusClient.session();
      final found = await DBusRemoteObject(
        client,
        name: track.serviceName,
        path: DBusObjectPath('/org/mpris/MediaPlayer2'),
      )
          .getProperty('org.mpris.MediaPlayer2.Player', 'Metadata')
          .timeout(const Duration(seconds: 3));
      String text(String name) {
        if (found is! DBusDict) return '';
        var value = found.children[DBusString(name)];
        while (value is DBusVariant) {
          value = value.value;
        }
        return value is DBusString ? value.value : '';
      }

      lines = parseLrc(text('xesam:asText'));
      if (lines.isNotEmpty) {
        source = LyricSourceKind.mpris;
      } else {
        final path = lrcBeside(text('xesam:url'));
        if (path != null) {
          final file = File(path);
          if (await file.exists() && await file.length() <= _largestLrcBytes) {
            lines = parseLrc(await file.readAsString());
            if (lines.isNotEmpty) source = LyricSourceKind.localLrc;
          }
        }
      }
    } on Object {
      // Unresponsive MPRIS player or unreadable local file falls through.
    }

    if (allowOnline && lines.isEmpty && track.title.trim().isNotEmpty) {
      lines = await _fetchLrcLib(
        title: track.title.trim(),
        artist: track.artist.trim(),
        album: track.album.trim(),
        durationSeconds: track.length.inSeconds,
      );
      if (lines.isNotEmpty) source = LyricSourceKind.lrclib;
    }
    return (lines: lines, source: source);
  }

  static Future<List<LyricLine>> _fetchLrcLib({
    required String title,
    required String artist,
    required String album,
    required int durationSeconds,
  }) async {
    final key =
        '${artist.toLowerCase()}|${title.toLowerCase()}|$durationSeconds';
    final cached = _onlineCache[key];
    if (cached != null) return cached;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final params = <String, String>{
        'track_name': title,
        if (artist.isNotEmpty) 'artist_name': artist,
        if (album.isNotEmpty) 'album_name': album,
        if (durationSeconds > 0) 'duration': '$durationSeconds',
      };
      final uri = Uri.https('lrclib.net', '/api/get', params);
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 3));
      req.headers.set('User-Agent', 'denial-shell/0.0.0');
      final res = await req.close().timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) {
        _rememberCache(key, const <LyricLine>[]);
        return const <LyricLine>[];
      }
      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map) return const <LyricLine>[];
      final synced = decoded['syncedLyrics'];
      final parsed = synced is String ? parseLrc(synced) : const <LyricLine>[];
      _rememberCache(key, parsed);
      return parsed;
    } on Object {
      return const <LyricLine>[];
    } finally {
      client.close(force: true);
    }
  }

  static void _rememberCache(String key, List<LyricLine> lines) {
    if (_onlineCache.length >= _maxCacheEntries) {
      _onlineCache.remove(_onlineCache.keys.first);
    }
    _onlineCache[key] = lines;
  }

  void dispose() {
    _asked++;
    _tick?.cancel();
    _tick = null;
    _listeners.clear();
    unawaited(_client?.close());
    _client = null;
  }
}

/// Process-wide synchronized lyrics service feeding `lyrics.*` on [shellDataBus].
final LyricService shellLyricService = LyricService(publishToBus: true);
