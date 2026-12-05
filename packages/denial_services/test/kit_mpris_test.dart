import 'package:denial_services/kit_mpris.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('kit_mpris_test failed: $message');
}

KitMprisPlayer _player({
  String serviceName = 'org.mpris.MediaPlayer2.chromium.instance1',
  String identity = '',
  String desktopEntry = '',
  bool playing = true,
  Duration length = const Duration(seconds: 30),
  Duration position = Duration.zero,
}) => KitMprisPlayer(
  serviceName: serviceName,
  identity: identity,
  title: 'Demo',
  artist: 'Artist',
  playing: playing,
  length: length,
  position: position,
  trackId: null,
  canGoNext: true,
  canGoPrevious: true,
  desktopEntry: desktopEntry,
);

void main() {
  _expect(
    _player(desktopEntry: 'spotify', identity: 'Spotify').iconId == 'spotify',
    'desktopEntry takes priority',
  );
  _expect(
    _player(identity: 'Chrome').iconId == 'google-chrome',
    'Chrome identity maps to google-chrome',
  );
  _expect(
    _player(identity: 'Google Chrome').iconId == 'google-chrome',
    'Google Chrome identity maps to google-chrome',
  );
  _expect(
    _player(identity: 'Spotify').iconId == 'Spotify',
    'generic identity is returned when desktopEntry is empty',
  );
  _expect(
    _player(serviceName: 'org.mpris.MediaPlayer2.chromium.instance123')
            .iconId ==
        'chromium',
    'service stem before instance suffix is used as final fallback',
  );
  _expect(
    _player(serviceName: 'org.mpris.MediaPlayer2.vlc').iconId == 'vlc',
    'plain service stem works when there is no suffix',
  );

  // positionAt tests
  final t0 = DateTime(2026, 1, 1, 12, 0, 0);
  final playingPlayer = _player(
    playing: true,
    position: const Duration(seconds: 10),
    length: const Duration(seconds: 30),
  );
  _expect(
    playingPlayer.positionAt(t0.add(const Duration(seconds: 5)), t0) ==
        const Duration(seconds: 15),
    'positionAt advances while playing',
  );
  _expect(
    playingPlayer.positionAt(t0.add(const Duration(seconds: 25)), t0) ==
        const Duration(seconds: 30),
    'positionAt clamps to track length',
  );
  _expect(
    _player(
          playing: true,
          position: const Duration(seconds: 2),
          length: const Duration(seconds: 30),
        ).positionAt(t0.subtract(const Duration(seconds: 5)), t0) ==
        Duration.zero,
    'positionAt clamps negative delta to zero',
  );
  final pausedPlayer = _player(
    playing: false,
    position: const Duration(seconds: 12),
    length: const Duration(seconds: 30),
  );
  _expect(
    pausedPlayer.positionAt(t0.add(const Duration(seconds: 10)), t0) ==
        const Duration(seconds: 12),
    'positionAt stays constant while paused',
  );

  // mergeMprisPlayerOrder tests
  final pChrome = _player(
    serviceName: 'org.mpris.MediaPlayer2.chromium.instance1',
    identity: 'Chrome',
    playing: true,
  );
  final pSpotify = _player(
    serviceName: 'org.mpris.MediaPlayer2.spotify',
    identity: 'Spotify',
    playing: false,
  );
  final pVlc = _player(
    serviceName: 'org.mpris.MediaPlayer2.vlc',
    identity: 'VLC',
    playing: false,
  );
  final initial = mergeMprisPlayerOrder(
    const <KitMprisPlayer>[],
    <KitMprisPlayer>[pChrome, pSpotify],
  );
  _expect(
    initial.length == 2 &&
        initial[0].serviceName == pChrome.serviceName &&
        initial[1].serviceName == pSpotify.serviceName,
    'initial empty merge preserves fresh order',
  );
  final pChromePaused = _player(
    serviceName: pChrome.serviceName,
    identity: 'Chrome',
    playing: false,
  );
  final pSpotifyPlaying = _player(
    serviceName: pSpotify.serviceName,
    identity: 'Spotify',
    playing: true,
  );
  final reordered = mergeMprisPlayerOrder(initial, <KitMprisPlayer>[
    pSpotifyPlaying,
    pChromePaused,
    pVlc,
  ]);
  _expect(
    reordered.length == 3 &&
        reordered[0].serviceName == pChrome.serviceName &&
        !reordered[0].playing &&
        reordered[1].serviceName == pSpotify.serviceName &&
        reordered[1].playing &&
        reordered[2].serviceName == pVlc.serviceName,
    'merge keeps prior row order on pause/resume and appends new players at end',
  );
  final pruned = mergeMprisPlayerOrder(reordered, <KitMprisPlayer>[
    pSpotifyPlaying,
    pVlc,
  ]);
  _expect(
    pruned.length == 2 &&
        pruned[0].serviceName == pSpotify.serviceName &&
        pruned[1].serviceName == pVlc.serviceName,
    'merge drops vanished players while preserving order of survivors',
  );

  // formatMediaTimestamp tests
  _expect(formatMediaTimestamp(Duration.zero) == '0:00', 'formats zero');
  _expect(
    formatMediaTimestamp(const Duration(minutes: 33, seconds: 8)) == '33:08',
    'formats m:ss',
  );
  _expect(
    formatMediaTimestamp(
          const Duration(minutes: 11, seconds: 31),
          negative: true,
        ) ==
        '-11:31',
    'formats negative remaining',
  );
  _expect(
    formatMediaTimestamp(Duration.zero, negative: true) == '0:00',
    'negative zero has no minus sign',
  );
  _expect(
    formatMediaTimestamp(const Duration(hours: 1, minutes: 2, seconds: 5)) ==
        '1:02:05',
    'formats h:mm:ss',
  );

  // isLocalVideoMediaUrl & localVideoThumbCacheKey tests
  _expect(
    isLocalVideoMediaUrl('file:///tmp/demo_video.mp4'),
    'accepts file:// mp4 URI',
  );
  _expect(
    isLocalVideoMediaUrl('/home/user/Movies/Clip.MKV'),
    'accepts uppercase local path',
  );
  _expect(
    !isLocalVideoMediaUrl('file:///tmp/song.mp3'),
    'rejects audio mp3 file',
  );
  _expect(
    !isLocalVideoMediaUrl('https://example.com/video.mp4'),
    'rejects remote http/https URL',
  );
  _expect(!isLocalVideoMediaUrl(''), 'rejects empty url');

  final k1 = localVideoThumbCacheKey('/tmp/a.mp4', 1000, 2048);
  final k2 = localVideoThumbCacheKey('/tmp/a.mp4', 1000, 2048);
  final k3 = localVideoThumbCacheKey('/tmp/a.mp4', 1001, 2048);
  _expect(
    RegExp(r'^[0-9a-f]{16}$').hasMatch(k1) && k1 == k2 && k1 != k3,
    'thumb cache key is unsigned 16-char lowercase hex and changes on mtime',
  );
}
