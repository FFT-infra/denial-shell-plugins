import 'package:denial_services/kit_mpris.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('kit_mpris_test failed: $message');
}

KitMprisPlayer _player({
  String serviceName = 'org.mpris.MediaPlayer2.chromium.instance1',
  String identity = '',
  String desktopEntry = '',
}) => KitMprisPlayer(
  serviceName: serviceName,
  identity: identity,
  title: 'Demo',
  artist: 'Artist',
  playing: true,
  length: const Duration(seconds: 30),
  position: Duration.zero,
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
}
