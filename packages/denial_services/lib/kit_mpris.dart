import 'dart:async';

import 'package:dbus/dbus.dart';

/// Snapshot of one active MPRIS2 player on the session D-Bus.
class KitMprisPlayer {
  const KitMprisPlayer({
    required this.serviceName,
    required this.identity,
    required this.title,
    required this.artist,
    required this.playing,
    required this.length,
    required this.position,
    required this.trackId,
    required this.canGoNext,
    required this.canGoPrevious,
    this.artUrl = '',
    this.desktopEntry = '',
    this.mediaUrl = '',
  });

  final String serviceName;
  final String identity;
  final String title;
  final String artist;
  final bool playing;
  final Duration length;
  final Duration position;
  final String? trackId;
  final bool canGoNext;
  final bool canGoPrevious;
  final String artUrl;
  final String desktopEntry;
  final String mediaUrl;

  String get shortLabel => identity.isNotEmpty
      ? identity
      : serviceName.replaceFirst('org.mpris.MediaPlayer2.', '');

  /// Application identifier for resolving the player's icon badge (prefers
  /// MPRIS `DesktopEntry`, falling back to `Identity` and the bus name stem).
  String get iconId {
    if (desktopEntry.isNotEmpty) return desktopEntry;
    final lower = identity.trim().toLowerCase();
    if (lower == 'chrome' || lower == 'google chrome') return 'google-chrome';
    if (identity.isNotEmpty) return identity;
    final stem = serviceName.replaceFirst('org.mpris.MediaPlayer2.', '');
    final dot = stem.indexOf('.');
    return dot > 0 ? stem.substring(0, dot) : stem;
  }

  /// Live playback position interpolated from [fetchedAt] while playing,
  /// clamped to `Duration.zero..length` when [length] is positive.
  Duration positionAt(DateTime now, DateTime fetchedAt) {
    final raw = playing ? position + now.difference(fetchedAt) : position;
    if (raw <= Duration.zero) return Duration.zero;
    if (length > Duration.zero && raw > length) return length;
    return raw;
  }
}

/// Merges [fresh] players into [previous] order so rows never jump under the
/// cursor when a player pauses or resumes.
///
/// When [previous] is empty, preserves [fresh] order directly. Otherwise keeps
/// still-present players in their prior order with updated snapshots, drops
/// vanished players, and appends newly discovered players at the end.
List<KitMprisPlayer> mergeMprisPlayerOrder(
  List<KitMprisPlayer> previous,
  List<KitMprisPlayer> fresh,
) {
  if (previous.isEmpty || fresh.isEmpty) {
    return List<KitMprisPlayer>.unmodifiable(fresh);
  }
  final byService = <String, KitMprisPlayer>{
    for (final p in fresh) p.serviceName: p,
  };
  final merged = <KitMprisPlayer>[];
  final seen = <String>{};
  for (final old in previous) {
    final updated = byService[old.serviceName];
    if (updated != null && seen.add(old.serviceName)) {
      merged.add(updated);
    }
  }
  for (final p in fresh) {
    if (seen.add(p.serviceName)) {
      merged.add(p);
    }
  }
  return List<KitMprisPlayer>.unmodifiable(merged);
}

/// Formats a playback duration as `m:ss` (or `h:mm:ss` for >= 1 hour).
/// Prefixes `-` when [negative] is true and seconds > 0.
String formatMediaTimestamp(Duration duration, {bool negative = false}) {
  final totalSeconds = duration.inSeconds.clamp(0, 359999);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final ss = seconds.toString().padLeft(2, '0');
  final core = hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$ss'
      : '$minutes:$ss';
  return negative && totalSeconds > 0 ? '-$core' : core;
}

const Set<String> _localVideoExtensions = <String>{
  '.mp4',
  '.mkv',
  '.webm',
  '.mov',
  '.avi',
  '.m4v',
  '.flv',
  '.ts',
  '.ogv',
  '.wmv',
};

/// Returns true when [url] refers to a local `file://` or filesystem video
/// path whose extension is a supported video container.
bool isLocalVideoMediaUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;
  final String path;
  if (trimmed.startsWith('/')) {
    path = trimmed;
  } else {
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'file') return false;
    try {
      path = uri.toFilePath();
    } on UnsupportedError {
      return false;
    }
  }
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  final ext = path.substring(dot).toLowerCase();
  return _localVideoExtensions.contains(ext);
}

/// Computes a deterministic 64-bit FNV-1a hex cache key for a local video file
/// from its [filePath], [modifiedMs], and [lengthBytes].
String localVideoThumbCacheKey(
  String filePath,
  int modifiedMs,
  int lengthBytes,
) {
  var hash = 0xcbf29ce484222325;
  const int prime = 0x100000001b3;
  const int mask64 = 0xffffffffffffffff;
  final input = '$filePath|$modifiedMs|$lengthBytes';
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * prime) & mask64;
  }
  final hi = ((hash >>> 32) & 0xffffffff).toRadixString(16).padLeft(8, '0');
  final lo = (hash & 0xffffffff).toRadixString(16).padLeft(8, '0');
  return '$hi$lo';
}

/// Lightweight MPRIS2 multi-player switcher & seek helper over session D-Bus.
///
/// Denial's `MediaCommands` exposes play/pause/next/previous for the primary
/// player; this complements it with multi-player discovery/selection and
/// `SetPosition` / `Seek` scrubbing on the active player.
abstract final class KitMprisControl {
  static const String _prefix = 'org.mpris.MediaPlayer2.';
  static const String _path = '/org/mpris/MediaPlayer2';
  static const String _rootIface = 'org.mpris.MediaPlayer2';
  static const String _playerIface = 'org.mpris.MediaPlayer2.Player';
  static const Duration _timeout = Duration(milliseconds: 900);

  /// Lists active MPRIS2 players on the session bus, playing first.
  static Future<List<KitMprisPlayer>> listPlayers() async {
    DBusClient? client;
    try {
      client = DBusClient.session();
      final names = await client.listNames().timeout(_timeout);
      final services = names
          .where(
            (n) =>
                n.startsWith(_prefix) &&
                n != 'org.mpris.MediaPlayer2.playerctld',
          )
          .take(8)
          .toList(growable: false);
      if (services.isEmpty) return const <KitMprisPlayer>[];
      final results = await Future.wait(
        services.map((name) => _readPlayer(client!, name)),
      );
      final players = <KitMprisPlayer>[for (final p in results) ?p];
      players.sort((a, b) {
        if (a.playing != b.playing) return a.playing ? -1 : 1;
        return a.shortLabel.toLowerCase().compareTo(b.shortLabel.toLowerCase());
      });
      return players;
    } on Object {
      return const <KitMprisPlayer>[];
    } finally {
      await client?.close();
    }
  }

  /// Seeks [serviceName] (or the first active MPRIS player when null) to
  /// [target]. Uses `SetPosition` when a track object path is known, otherwise
  /// falls back to relative `Seek`.
  static Future<bool> seekTo({
    String? serviceName,
    required Duration target,
    Duration? currentPosition,
    String? trackId,
  }) async {
    DBusClient? client;
    try {
      client = DBusClient.session();
      var svc = serviceName;
      var tid = trackId;
      var curPos = currentPosition;
      if (svc == null || svc.isEmpty) {
        final players = await listPlayers();
        if (players.isEmpty) return false;
        svc = players.first.serviceName;
        tid ??= players.first.trackId;
        curPos ??= players.first.position;
      }
      final obj = DBusRemoteObject(
        client,
        name: svc,
        path: DBusObjectPath(_path),
      );
      if (tid == null || !tid.startsWith('/')) {
        try {
          final meta = await obj
              .getProperty(_playerIface, 'Metadata')
              .timeout(_timeout);
          tid = _extractTrackId(meta);
        } on Object {
          // Fall back to relative Seek below.
        }
      }
      final clampedUs = target.inMicroseconds < 0 ? 0 : target.inMicroseconds;
      if (tid != null && tid.startsWith('/')) {
        await obj
            .callMethod(_playerIface, 'SetPosition', <DBusValue>[
              DBusObjectPath(tid),
              DBusInt64(clampedUs),
            ], replySignature: DBusSignature.empty)
            .timeout(_timeout);
        return true;
      }
      if (curPos != null) {
        final deltaUs = clampedUs - curPos.inMicroseconds;
        await obj
            .callMethod(_playerIface, 'Seek', <DBusValue>[
              DBusInt64(deltaUs),
            ], replySignature: DBusSignature.empty)
            .timeout(_timeout);
        return true;
      }
      return false;
    } on Object {
      return false;
    } finally {
      await client?.close();
    }
  }

  /// Sends `PlayPause`, `Next`, or `Previous` directly to [serviceName].
  static Future<bool> sendCommand(String serviceName, String method) async {
    DBusClient? client;
    try {
      client = DBusClient.session();
      final obj = DBusRemoteObject(
        client,
        name: serviceName,
        path: DBusObjectPath(_path),
      );
      await obj
          .callMethod(
            _playerIface,
            method,
            const <DBusValue>[],
            replySignature: DBusSignature.empty,
          )
          .timeout(_timeout);
      return true;
    } on Object {
      return false;
    } finally {
      await client?.close();
    }
  }

  /// Asks [serviceName] to bring its window to the front (`Raise` on the
  /// root MPRIS interface). Returns false when the player does not support it
  /// (`CanRaise` is false) or the call fails.
  static Future<bool> raise(String serviceName) async {
    DBusClient? client;
    try {
      client = DBusClient.session();
      final obj = DBusRemoteObject(
        client,
        name: serviceName,
        path: DBusObjectPath(_path),
      );
      try {
        final can = await obj
            .getProperty(_rootIface, 'CanRaise')
            .timeout(_timeout);
        if (can is DBusBoolean && !can.value) return false;
      } on Object {
        // Treat a missing CanRaise as raisable and let the call decide.
      }
      await obj
          .callMethod(
            _rootIface,
            'Raise',
            const <DBusValue>[],
            replySignature: DBusSignature.empty,
          )
          .timeout(_timeout);
      return true;
    } on Object {
      return false;
    } finally {
      await client?.close();
    }
  }

  static Future<KitMprisPlayer?> _readPlayer(
    DBusClient client,
    String serviceName,
  ) async {
    try {
      final obj = DBusRemoteObject(
        client,
        name: serviceName,
        path: DBusObjectPath(_path),
      );
      final rootProps = await obj
          .getAllProperties(_rootIface)
          .timeout(_timeout);
      final playerProps = await obj
          .getAllProperties(_playerIface)
          .timeout(_timeout);
      final identity = _asString(rootProps['Identity']);
      final desktopEntry = _asString(rootProps['DesktopEntry']);
      final status = _asString(playerProps['PlaybackStatus']);
      final meta = playerProps['Metadata'];
      final metaMap = _asDict(meta);
      final title = _asString(metaMap['xesam:title']);
      final artist = _asArtist(metaMap['xesam:artist']);
      final artUrl = _asString(metaMap['mpris:artUrl']);
      final mediaUrl = _asString(metaMap['xesam:url']);
      final lengthUs = _asInt(metaMap['mpris:length']);
      final posUs = _asInt(playerProps['Position']);
      final trackId = _extractTrackId(meta);
      final canNext = _asBool(playerProps['CanGoNext'], fallback: true);
      final canPrev = _asBool(playerProps['CanGoPrevious'], fallback: true);
      return KitMprisPlayer(
        serviceName: serviceName,
        identity: identity,
        title: title,
        artist: artist,
        playing: status == 'Playing',
        length: lengthUs > 0 ? Duration(microseconds: lengthUs) : Duration.zero,
        position: posUs > 0 ? Duration(microseconds: posUs) : Duration.zero,
        trackId: trackId,
        canGoNext: canNext,
        canGoPrevious: canPrev,
        artUrl: artUrl,
        desktopEntry: desktopEntry,
        mediaUrl: mediaUrl,
      );
    } on Object {
      return null;
    }
  }

  static Map<String, DBusValue> _asDict(DBusValue? v) {
    final unwrapped = v is DBusVariant ? v.value : v;
    if (unwrapped is! DBusDict) return const <String, DBusValue>{};
    return <String, DBusValue>{
      for (final e in unwrapped.children.entries)
        if (e.key is DBusString) (e.key as DBusString).value: e.value,
    };
  }

  static String? _extractTrackId(DBusValue? meta) {
    final map = _asDict(meta);
    final raw = map['mpris:trackid'];
    final v = raw is DBusVariant ? raw.value : raw;
    if (v is DBusObjectPath) return v.value;
    if (v is DBusString) return v.value;
    return null;
  }

  static String _asString(DBusValue? raw) {
    final v = raw is DBusVariant ? raw.value : raw;
    return v is DBusString ? v.value : '';
  }

  static String _asArtist(DBusValue? raw) {
    final v = raw is DBusVariant ? raw.value : raw;
    if (v is DBusString) return v.value;
    if (v is DBusArray) {
      return v.children
          .whereType<DBusString>()
          .map((s) => s.value)
          .where((s) => s.isNotEmpty)
          .join(', ');
    }
    return '';
  }

  static int _asInt(DBusValue? raw) {
    final v = raw is DBusVariant ? raw.value : raw;
    if (v is DBusInt64) return v.value;
    if (v is DBusUint64) return v.value;
    if (v is DBusInt32) return v.value;
    if (v is DBusUint32) return v.value;
    if (v is DBusDouble) return v.value.round();
    return 0;
  }

  static bool _asBool(DBusValue? raw, {bool fallback = false}) {
    final v = raw is DBusVariant ? raw.value : raw;
    return v is DBusBoolean ? v.value : fallback;
  }
}
