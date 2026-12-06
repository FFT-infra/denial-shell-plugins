import 'dart:io';

import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/weather_service.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('weather_service_test failed: $msg');
}

void _testOpenMeteoParsing() {
  final now = DateTime.parse('2026-12-07T08:00:00');
  final hourlyTimes = <String>[
    for (var i = 0; i < 26; i++)
      now.add(Duration(hours: i)).toIso8601String().substring(0, 16),
  ];
  final dailyDates = <String>[
    for (var d = 0; d < 7; d++) '2026-12-${(7 + d).toString().padLeft(2, '0')}',
  ];

  final raw = <String, Object?>{
    'current': <String, Object?>{
      'temperature_2m': 4.6,
      'apparent_temperature': 1.2,
      'relative_humidity_2m': 48,
      'weather_code': 2,
      'wind_speed_10m': 14.3,
      'uv_index': 3.4,
    },
    'hourly': <String, Object?>{
      'time': hourlyTimes,
      'temperature_2m': <num>[for (var i = 0; i < 26; i++) 4.0 + i * 0.5],
      'weather_code': <int>[for (var i = 0; i < 26; i++) i.isEven ? 1 : 3],
      'precipitation_probability': <int>[for (var i = 0; i < 26; i++) i * 2],
    },
    'daily': <String, Object?>{
      'time': dailyDates,
      'weather_code': <int>[0, 1, 2, 3, 61, 0, 1],
      'temperature_2m_max': <num>[9.2, 10.1, 8.5, 7.0, 6.2, 9.0, 11.4],
      'temperature_2m_min': <num>[-1.4, 0.2, -2.0, -3.1, -1.0, 0.5, 1.2],
      'uv_index_max': <num>[4.0, 4.2, 3.8, 3.1, 2.5, 4.4, 4.9],
      'sunrise': <String>[for (final d in dailyDates) '${d}T07:20'],
      'sunset': <String>[for (final d in dailyDates) '${d}T16:50'],
    },
  };

  final snap = parseOpenMeteoJson(raw, city: 'Beijing', now: now);
  _expect(snap != null, 'parses complete Open-Meteo response');
  _expect(snap!.feelsLikeCRounded == 1, 'parses feelsLikeC');
  _expect((snap.uvIndex - 3.4).abs() < 1e-6, 'parses uvIndex');
  _expect(snap.sunriseMs > 0 && snap.sunsetMs > snap.sunriseMs, 'parses sunriseMs/sunsetMs');
  _expect(snap.hourly.length == 24, 'extracts 24 hourly points (got ${snap.hourly.length})');
  _expect(snap.daily.length == 7, 'extracts 7 daily points');

  final busMap = snap.toBusMap();
  _expect(busMap['feelsLikeC'] == 1, 'bus map exposes feelsLikeC');
  _expect((busMap['hourly'] as List).length == 24, 'bus map exposes hourly[]');
  _expect((busMap['daily'] as List).length == 7, 'bus map exposes daily[]');
}

Future<void> _testColdStartDiskCache() async {
  final tmp = Directory.systemTemp.createTempSync('denial_wx_cache_');
  try {
    final cacheFile = File('${tmp.path}/weather_cache.json');
    final bus1 = ShellDataBus();
    final svc1 = WeatherService(
      bus: bus1,
      cacheFile: cacheFile,
      initialCity: 'Shanghai',
      fetcher: (city) async => (
        snapshot: WeatherSnapshot(
          city: city,
          tempC: 12.4,
          feelsLikeC: 10.1,
          highC: 15.0,
          lowC: 7.0,
          humidity: 60,
          windKmh: 11.2,
          wmoCode: 1,
          uvIndex: 4.5,
          sunriseMs: 1700000000000,
          sunsetMs: 1700040000000,
          condition: 'Partly Cloudy',
          iconName: 'sun.max',
          fetchedAt: DateTime.now(),
          hourly: const <WeatherHourlyPoint>[
            WeatherHourlyPoint(timeMs: 1700003600000, tempC: 13.0, wmoCode: 1, precipProb: 10),
          ],
          daily: const <WeatherDailyPoint>[
            WeatherDailyPoint(
              date: '2026-12-07',
              tempMaxC: 15.0,
              tempMinC: 7.0,
              wmoCode: 1,
              uvMax: 4.5,
            ),
          ],
        ),
        error: null,
      ),
    );

    await svc1.fetch();
    _expect(cacheFile.existsSync(), 'writes weather_cache.json on fresh fetch');

    // Simulate cold start of a fresh WeatherService reading disk cache without network.
    final bus2 = ShellDataBus();
    final svc2 = WeatherService(
      bus: bus2,
      cacheFile: cacheFile,
      initialCity: 'Shanghai',
      fetcher: (_) async => (snapshot: null, error: 'Offline'),
    );
    final hydrated = svc2.loadFromDiskCache();
    _expect(hydrated != null && hydrated.tempCRounded == 12, 'hydrates cold-start cache');
    final busTopic = bus2.readTopic('weather');
    _expect(busTopic['available'] == true, 'publishes hydrated cache to ShellDataBus');
    _expect(busTopic['feelsLikeC'] == 10, 'preserves feelsLikeC across cache reload');
    _expect((busTopic['hourly'] as List).length == 1, 'preserves hourly across cache');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  _testOpenMeteoParsing();
  await _testColdStartDiskCache();
  print('weather_service_test: ALL PASSED');
}
