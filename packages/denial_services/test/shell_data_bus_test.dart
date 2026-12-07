import 'package:denial_services/lrc_parser.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/weather_service.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('shell_data_bus_test failed: $message');
}

Future<void> main() async {
  // 1. Topic ref-counting, zero-idle transitions, and alias normalization.
  final bus = ShellDataBus();
  final demandEvents = <(String, int)>[];
  bus.addTopicDemandListener((topic, count) => demandEvents.add((topic, count)));

  _expect(!bus.hasAnySubscribers, 'starts with 0 subscribers');
  _expect(!bus.hasSubscribers('telemetry'), 'telemetry starts idle');

  var telFires = 0;
  final sub1 = bus.subscribe(<String>['system'], () => telFires++);
  _expect(
    bus.subscriberCount('telemetry') == 1 &&
        bus.subscriberCount('system') == 1 &&
        demandEvents.last == ('telemetry', 1),
    'legacy "system" topic normalizes to "telemetry" demand 0 -> 1',
  );

  final sub2 = bus.subscribe(<String>['telemetry', 'wifi'], () {});
  _expect(
    bus.subscriberCount('telemetry') == 2 &&
        bus.subscriberCount('network') == 1,
    'ref-counts accumulate and normalize "wifi" -> "network"',
  );

  // Publishing identical payload deduplicates cleanly.
  final payload = <String, Object?>{
    'cpu': <String, Object?>{
      'percent': 34,
      'history': <double>[10.0, 20.0, 34.0],
      'tempC': 52.0,
      'tempSource': 'coretemp',
    },
    'memory': <String, Object?>{'ramPercent': 41},
    'network': <String, Object?>{'rxLabel': '1.2 MB/s'},
  };
  _expect(bus.publish('telemetry', payload), 'first publish marks changed');
  _expect(telFires == 1, 'subscriber notified once on change');
  _expect(
    !bus.publish('telemetry', payload),
    'identical deep payload is deduplicated',
  );
  _expect(telFires == 1, 'no redundant notification on identical publish');

  // Legacy alias projection (`system.*` and `wifi.*`).
  bus.publish('network', <String, Object?>{
    'wifi': <String, Object?>{
      'connected': true,
      'ssid': 'Studio-6E',
      'strength': 88,
    },
  });
  final snap = bus.snapshot(now: DateTime(2026, 12, 7, 9, 5, 42));
  final systemAlias = snap['system'] as Map<String, Object?>;
  final wifiAlias = snap['wifi'] as Map<String, Object?>;
  _expect(
    systemAlias['cpu'] == 34 &&
        systemAlias['ram'] == 41 &&
        systemAlias['temp'] == 52.0 &&
        systemAlias['netRx'] == '1.2 MB/s',
    'legacy system.* aliases project from telemetry.*',
  );
  _expect(
    wifiAlias['ssid'] == 'Studio-6E',
    'legacy wifi.ssid alias projects from network.wifi.ssid',
  );

  // Time formatting & second-tick demand tracking.
  final timeMap = snap['time'] as Map<String, Object?>;
  _expect(
    timeMap['hhmm'] == '09:05' &&
        timeMap['hhmmss'] == '09:05:42' &&
        timeMap['second'] == 42 &&
        timeMap['year'] == 2026,
    'time.* fields formatted accurately',
  );
  _expect(!bus.needsSecondTick, 'second tick stays off until requested');
  final secSub = bus.subscribe(
    <String>['time'],
    () {},
    includeSeconds: true,
  );
  _expect(bus.needsSecondTick, 'second tick activates when requested');
  secSub.cancel();
  _expect(!bus.needsSecondTick, 'second tick shuts down on cancel');

  // Unsubscribe back to 0 triggers 1 -> 0 zero-idle demand event.
  sub1.cancel();
  _expect(bus.subscriberCount('telemetry') == 1, 'refcount drops 2 -> 1');
  sub2.cancel();
  _expect(
    bus.subscriberCount('telemetry') == 0 &&
        bus.subscriberCount('network') == 0 &&
        !bus.hasAnySubscribers,
    'refcount drops 1 -> 0 cleanly',
  );

  // 2. Monitor-scoped topics, cross-screen outputs.* view, and output filtering.
  bus.setDefaultOutputName('eDP-1');
  bus.publish(
    'workspaces',
    <String, Object?>{'active': 2, 'count': 4},
    outputName: 'eDP-1',
  );
  bus.publish(
    'workspaces',
    <String, Object?>{'active': 5, 'count': 6},
    outputName: 'DP-1',
  );
  bus.publishPaletteStrip(
    outputName: 'DP-1',
    edge: 'top',
    luma: 0.72,
    darkInk: true,
  );

  var edpEvents = 0;
  var dpEvents = 0;
  final edpSub = bus.subscribe(
    <String>['workspaces'],
    () => edpEvents++,
    outputName: 'eDP-1',
  );
  final dpSub = bus.subscribe(
    <String>['workspaces'],
    () => dpEvents++,
    outputName: 'DP-1',
  );
  bus.publish(
    'workspaces',
    <String, Object?>{'active': 3, 'count': 4},
    outputName: 'eDP-1',
  );
  _expect(
    edpEvents == 1 && dpEvents == 0,
    'output-scoped publish only notifies matching output listener',
  );

  final dpSnap = bus.snapshot(outputName: 'DP-1');
  _expect(
    (dpSnap['workspaces'] as Map)['active'] == 5 &&
        ((dpSnap['outputs'] as Map)['eDP-1'] as Map)['workspaces'] != null &&
        (((dpSnap['outputs'] as Map)['eDP-1'] as Map)['workspaces']
                as Map)['active'] ==
            3,
    'monitor-scoped snapshot injects local view and explicit outputs.<name> view',
  );
  final dpPaletteStrip =
      ((dpSnap['palette'] as Map)['strip'] as Map)['top'] as Map;
  _expect(
    dpPaletteStrip['darkInk'] == true && dpPaletteStrip['luma'] == 0.72,
    'palette.strip.<edge> projects into requesting output snapshot',
  );

  bus.clearOutput('DP-1');
  _expect(
    bus.readTopic('workspaces', outputName: 'DP-1').isEmpty,
    'clearOutput removes hot-unplugged output bucket',
  );
  edpSub.cancel();
  dpSub.cancel();

  // 3. WeatherService pure-Dart caching, TTL, city change, and bus publishing.
  var weatherClock = DateTime(2026, 12, 7, 10, 0, 0);
  var fetchCount = 0;
  String? persistedCity;
  final weatherBus = ShellDataBus();
  final weather = WeatherService(
    bus: weatherBus,
    clock: () => weatherClock,
    disableDiskCache: true,
    fetcher: (city) async {
      fetchCount++;
      final desc = describeWmoCode(city == 'Tokyo' ? 61 : 0);
      return (
        snapshot: WeatherSnapshot(
          city: city,
          tempC: city == 'Tokyo' ? 14.4 : 20.0,
          highC: 24.0,
          lowC: 11.0,
          humidity: 55,
          windKmh: 12.2,
          wmoCode: city == 'Tokyo' ? 61 : 0,
          condition: desc.condition,
          iconName: desc.iconName,
          fetchedAt: weatherClock,
        ),
        error: null,
      );
    },
  )..onPersistCity = (c) => persistedCity = c;

  final firstWx = await weather.fetch();
  _expect(
    firstWx != null && fetchCount == 1 && firstWx.city == 'Beijing',
    'initial weather fetch populates cache',
  );
  // Second call within 30m TTL hits cache without refetching.
  weatherClock = weatherClock.add(const Duration(minutes: 10));
  await weather.fetch();
  _expect(fetchCount == 1, 'TTL cache avoids redundant network fetch');
  // After 30m TTL expires, refetches.
  weatherClock = weatherClock.add(const Duration(minutes: 25));
  await weather.fetch();
  _expect(fetchCount == 2, 'expired TTL triggers fresh weather fetch');
  // Bus carries canonical weather.* fields.
  final wxTopic = weatherBus.readTopic('weather');
  _expect(
    wxTopic['available'] == true &&
        wxTopic['tempC'] == 20 &&
        wxTopic['tempF'] == 68 &&
        wxTopic['condition'] == 'Clear' &&
        wxTopic['iconName'] == 'sun.max.fill',
    'WeatherService publishes full weather.* schema to ShellDataBus',
  );
  // Changing city invalidates cache and calls persistence callback.
  weather.setCity('Tokyo');
  _expect(
    persistedCity == 'Tokyo' && weather.cached == null,
    'setCity persists and invalidates cache',
  );
  final tokyoWx = await weather.fetch();
  _expect(
    tokyoWx != null &&
        tokyoWx.city == 'Tokyo' &&
        tokyoWx.condition == 'Rain' &&
        fetchCount == 3,
    'fetching after setCity loads new city',
  );

  // 4. LyricService pure-Dart Zero-Idle ticker, prev/current/next window & bus sync.
  final lyricBus = ShellDataBus();
  var playbackPos = const Duration(seconds: 15);
  final lyricSvc = LyricService(
    bus: lyricBus,
    publishToBus: true,
    loader: (track, {required allowOnline}) async => (
      lines: parseLrc(
        '[00:05.00]Line One\n'
        '[00:12.00]Line Two\n'
        '[00:25.00]Line Three\n',
      ),
      source: LyricSourceKind.localLrc,
    ),
  );

  final playingTrack = LyricTrackDescriptor(
    serviceName: 'org.mpris.MediaPlayer2.test',
    title: 'Test Track',
    artist: 'Tester',
    album: 'Lab',
    length: const Duration(minutes: 3),
    playing: true,
    positionAt: (_) => playbackPos,
  );
  lyricSvc.follow(playingTrack);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    !lyricSvc.isTickerRunning,
    'LyricService keeps 250ms ticker OFF when nobody subscribes (Zero-Idle)',
  );

  final lyricsBusSub = lyricBus.subscribe(<String>['lyrics'], () {});
  lyricSvc.syncBusDemand();
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    lyricSvc.isTickerRunning,
    'LyricService activates 250ms ticker when lyrics topic is subscribed & playing',
  );
  final lyricTopic = lyricBus.readTopic('lyrics');
  _expect(
    lyricTopic['available'] == true &&
        lyricTopic['source'] == 'localLrc' &&
        lyricTopic['prev'] == 'Line One' &&
        lyricTopic['current'] == 'Line Two' &&
        lyricTopic['next'] == 'Line Three' &&
        lyricTopic['lineIndex'] == 1 &&
        (lyricTopic['lines'] as List).length == 3,
    'LyricService publishes prev/current/next/lineIndex/lines to ShellDataBus',
  );

  lyricsBusSub.cancel();
  lyricSvc.syncBusDemand();
  _expect(
    !lyricSvc.isTickerRunning,
    'LyricService stops 250ms ticker immediately when last subscriber cancels',
  );
  lyricSvc.dispose();

  // 5. Stage 3A-3 high-value SDK topics: clipboard.*, wallpaper.*, and
  //    workspaces.items[].appIds per-output preservation.
  final sdkBus = ShellDataBus();
  _expect(
    ShellDataBus.builtinTopics.contains('clipboard') &&
        ShellDataBus.builtinTopics.contains('wallpaper'),
    'builtinTopics includes clipboard and wallpaper',
  );
  sdkBus.publish('clipboard', <String, Object?>{
    'count': 2,
    'pinnedCount': 1,
    'latestText': 'hello world',
    'items': <Object?>[
      <String, Object?>{'id': 1, 'text': 'hello world', 'pinned': true},
      <String, Object?>{'id': 2, 'text': 'second item', 'pinned': false},
    ],
  });
  sdkBus.publish('wallpaper', <String, Object?>{
    'id': 'wall-1',
    'path': '/usr/share/wallpapers/aurora.jpg',
    'darkness': 0.25,
    'candidateCount': 6,
  });
  sdkBus.publish(
    'workspaces',
    <String, Object?>{
      'active': 1,
      'count': 2,
      'items': <Object?>[
        <String, Object?>{
          'index': 1,
          'active': true,
          'occupied': true,
          'windowCount': 2,
          'appIds': <String>['org.mozilla.firefox', 'foot'],
        },
      ],
    },
    outputName: 'eDP-1',
  );
  final sdkSnap = sdkBus.snapshot(outputName: 'eDP-1');
  final clipSnap = sdkSnap['clipboard'] as Map<String, Object?>;
  final wallSnap = sdkSnap['wallpaper'] as Map<String, Object?>;
  final wsSnap = sdkSnap['workspaces'] as Map<String, Object?>;
  final wsItems = wsSnap['items'] as List<Object?>;
  final firstWs = wsItems.first as Map<String, Object?>;
  _expect(
    clipSnap['count'] == 2 &&
        clipSnap['pinnedCount'] == 1 &&
        wallSnap['darkness'] == 0.25 &&
        (firstWs['appIds'] as List<Object?>).length == 2 &&
        (firstWs['appIds'] as List<Object?>).first == 'org.mozilla.firefox',
    'clipboard.*, wallpaper.*, and workspaces.items[].appIds flow through ShellDataBus',
  );

  // 6. Controlled script.<plugin>.* channel validation and cleanup.
  var scriptNotified = 0;
  final scriptSub = sdkBus.subscribe(
    const <String>{'script'},
    () => scriptNotified++,
  );
  _expect(
    !sdkBus.publishScript('Bad.Plugin', 'status', 'x') &&
        !sdkBus.publishScript('weather', 'bad/sub', 'x'),
    'publishScript rejects unsafe pluginId or subTopic',
  );
  _expect(
    sdkBus.publishScript('pomodoro_js', 'phase', 'focus') &&
        scriptNotified == 1 &&
        (sdkBus.readTopic('script')['pomodoro_js'] as Map?)?['phase'] == 'focus',
    'publishScript publishes script.<pluginId>.<subTopic> and notifies listeners',
  );
  sdkBus.clearScriptPlugin('pomodoro_js');
  _expect(
    scriptNotified == 2 &&
        (sdkBus.readTopic('script')['pomodoro_js'] as Map?)?['phase'] == null,
    'clearScriptPlugin removes script namespace cleanly',
  );
  scriptSub.cancel();

  // 7. media.spectrum is an isolated notification channel that must never wake
  // plain `media` subscribers on 60/120fps spectrum ticks.
  var plainMediaTicks = 0;
  var spectrumTicks = 0;
  final plainMediaSub = sdkBus.subscribe(
    const <String>{'media'},
    () => plainMediaTicks++,
  );
  final spectrumSub = sdkBus.subscribe(
    const <String>{'media.spectrum'},
    () => spectrumTicks++,
  );
  sdkBus.publish('media', const <String, Object?>{'title': 'Track 1', 'playing': true});
  _expect(plainMediaTicks == 1 && spectrumTicks == 0, 'media updates wake media only');
  sdkBus.publishPath('media.spectrum', const <double>[0.2, 0.8, 0.4]);
  _expect(
    plainMediaTicks == 1 && spectrumTicks == 1,
    'media.spectrum tick does not wake plain media subscribers',
  );
  final mediaRead = sdkBus.readTopic('media');
  _expect(
    mediaRead['spectrum'] is List && (mediaRead['spectrum'] as List).length == 3,
    'readTopic("media") still exposes latest spectrum array',
  );
  plainMediaSub.cancel();
  spectrumSub.cancel();
}
