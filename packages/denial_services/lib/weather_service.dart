/// Pure-Dart Open-Meteo weather fetching, 30-minute TTL caching, WMO condition
/// decoding, and [ShellDataBus] publication (`weather.*`).
///
/// Sunk from Layer 4 (`denial_topbar_ui/panels/weather_widget.dart`) to Layer 2
/// (`denial_services`) so desktop widgets, panels, bars, and scripts share one
/// cached data source with zero duplicate HTTP calls.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'shell_data_bus.dart';

/// Immutable pure-Dart weather snapshot matching the `weather.*` bus schema.
class WeatherSnapshot {
  const WeatherSnapshot({
    required this.city,
    required this.tempC,
    required this.highC,
    required this.lowC,
    required this.humidity,
    required this.windKmh,
    required this.wmoCode,
    required this.condition,
    required this.iconName,
    required this.fetchedAt,
  });

  final String city;
  final double tempC;
  final double highC;
  final double lowC;
  final int humidity;
  final double windKmh;
  final int wmoCode;
  final String condition;
  final String iconName;
  final DateTime fetchedAt;

  int get tempCRounded => tempC.round();
  int get tempFRounded => (tempC * 9 / 5 + 32).round();
  int get highCRounded => highC.round();
  int get lowCRounded => lowC.round();
  int get windKmhRounded => windKmh.round();

  Map<String, Object?> toBusMap({String? error}) => <String, Object?>{
    'available': true,
    'city': city,
    'tempC': tempCRounded,
    'tempF': tempFRounded,
    'highC': highCRounded,
    'lowC': lowCRounded,
    'humidity': humidity,
    'windKmh': windKmhRounded,
    'wmoCode': wmoCode,
    'condition': condition,
    'iconName': iconName,
    'fetchedAtMs': fetchedAt.millisecondsSinceEpoch,
    'error': error,
  };
}

/// Maps a WMO weather interpretation code to a canonical English condition
/// phrase and `KitIcons` symbol name.
({String condition, String iconName}) describeWmoCode(int code) {
  if (code == 0) return (condition: 'Clear', iconName: 'sun.max.fill');
  if (code <= 3) return (condition: 'Partly Cloudy', iconName: 'sun.max');
  if (code == 45 || code == 48) {
    return (condition: 'Fog', iconName: 'circle.lefthalf.filled');
  }
  if (code >= 51 && code <= 67) {
    return (condition: 'Rain', iconName: 'bolt.fill');
  }
  if (code >= 71 && code <= 77) {
    return (condition: 'Snow', iconName: 'moon.fill');
  }
  if (code >= 80 && code <= 82) {
    return (condition: 'Showers', iconName: 'bolt.fill');
  }
  if (code >= 95) {
    return (condition: 'Thunderstorm', iconName: 'bolt.fill');
  }
  return (condition: 'Cloudy', iconName: 'sun.max');
}

/// Injectable fetcher for pure-Dart unit testing without hitting the network.
typedef WeatherFetcher =
    Future<({WeatherSnapshot? snapshot, String? error})> Function(String city);

/// Headless weather service with 30-minute TTL caching, in-flight request
/// coalescing, city state persistence hook, and automatic [ShellDataBus] sync.
class WeatherService {
  WeatherService({
    ShellDataBus? bus,
    WeatherFetcher? fetcher,
    DateTime Function()? clock,
    String initialCity = 'Beijing',
  }) : _bus = bus ?? shellDataBus,
       _fetcher = fetcher ?? _fetchOpenMeteo,
       _clock = clock ?? DateTime.now,
       _city = initialCity.trim().isEmpty ? 'Beijing' : initialCity.trim();

  static const Duration defaultTtl = Duration(minutes: 30);

  final ShellDataBus _bus;
  final WeatherFetcher _fetcher;
  final DateTime Function() _clock;
  final List<void Function()> _listeners = <void Function()>[];

  String _city;
  WeatherSnapshot? _last;
  String? _lastError;
  Future<WeatherSnapshot?>? _inFlight;
  String? _inFlightCity;

  /// Optional persistence callback hooked by the host shell to write the city
  /// into `kitStore`.
  void Function(String city)? onPersistCity;

  String get city => _city;
  WeatherSnapshot? get cached => _last;
  String? get lastError => _lastError;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  /// Initializes the active city without triggering persistence or invalidating
  /// an existing matching cache entry.
  void seedCity(String city) {
    final clean = city.trim();
    if (clean.isEmpty || clean == _city) return;
    _city = clean;
    if (_last != null && _last!.city.toLowerCase() != clean.toLowerCase()) {
      _last = null;
    }
    _publishToBus();
  }

  /// Sets the active city, invalidates cache, persists via [onPersistCity],
  /// notifies listeners, and optionally triggers a refresh when subscribed.
  void setCity(String city, {bool persist = true}) {
    final clean = city.trim();
    if (clean.isEmpty) return;
    _city = clean;
    invalidate();
    if (persist) onPersistCity?.call(clean);
    _publishToBus();
    _notify();
  }

  /// Clears cached weather data and any in-flight deduplication handle.
  void invalidate() {
    _last = null;
    _lastError = null;
    _inFlight = null;
    _inFlightCity = null;
  }

  /// Fetches weather for [city] (defaults to active [WeatherService.city]),
  /// returning cached data while fresh within [maxAge] unless [force] is true.
  Future<WeatherSnapshot?> fetch({
    String? city,
    bool force = false,
    Duration maxAge = defaultTtl,
  }) async {
    final targetCity = (city != null && city.trim().isNotEmpty)
        ? city.trim()
        : _city;
    final key = targetCity.toLowerCase();
    final now = _clock();
    if (!force &&
        _last != null &&
        _last!.city.toLowerCase() == key &&
        now.difference(_last!.fetchedAt) < maxAge) {
      _publishToBus();
      return _last;
    }
    if (!force && _inFlight != null && _inFlightCity == key) {
      return _inFlight;
    }
    final job = _runFetch(targetCity);
    _inFlight = job;
    _inFlightCity = key;
    try {
      return await job;
    } finally {
      if (identical(_inFlight, job)) {
        _inFlight = null;
        _inFlightCity = null;
      }
    }
  }

  Future<WeatherSnapshot?> _runFetch(String targetCity) async {
    final result = await _fetcher(targetCity);
    if (result.snapshot != null) {
      _last = result.snapshot;
      _lastError = null;
    } else if (result.error != null) {
      _lastError = result.error;
      if (result.error == 'City not found') {
        _last = null;
      }
    }
    _publishToBus();
    _notify();
    return _last;
  }

  void _publishToBus() {
    final snap = _last;
    if (snap != null) {
      _bus.publish('weather', snap.toBusMap(error: _lastError));
    } else {
      _bus.publish('weather', <String, Object?>{
        'available': false,
        'city': _city,
        'tempC': 0,
        'tempF': 32,
        'highC': 0,
        'lowC': 0,
        'humidity': 0,
        'windKmh': 0,
        'wmoCode': 0,
        'condition': _lastError ?? 'Offline',
        'iconName': 'sun.max',
        'fetchedAtMs': 0,
        'error': _lastError,
      });
    }
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  static Future<({WeatherSnapshot? snapshot, String? error})> _fetchOpenMeteo(
    String city,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final geoUri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': city,
        'count': '1',
        'language': 'en',
        'format': 'json',
      });
      final geoReq = await client
          .getUrl(geoUri)
          .timeout(const Duration(seconds: 4));
      final geoRes = await geoReq.close().timeout(const Duration(seconds: 4));
      if (geoRes.statusCode != 200) {
        return (snapshot: null, error: 'Offline');
      }
      final geoBody = await geoRes.transform(utf8.decoder).join();
      final geoJson = jsonDecode(geoBody);
      final results = geoJson is Map ? geoJson['results'] : null;
      if (results is! List || results.isEmpty || results.first is! Map) {
        return (snapshot: null, error: 'City not found');
      }
      final first = results.first as Map;
      final lat = (first['latitude'] as num).toDouble();
      final lon = (first['longitude'] as num).toDouble();
      final resolvedName = (first['name'] as String?) ?? city;

      final wxUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toStringAsFixed(4),
        'longitude': lon.toStringAsFixed(4),
        'current':
            'temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m',
        'daily': 'temperature_2m_max,temperature_2m_min',
        'timezone': 'auto',
        'forecast_days': '1',
      });
      final wxReq = await client
          .getUrl(wxUri)
          .timeout(const Duration(seconds: 4));
      final wxRes = await wxReq.close().timeout(const Duration(seconds: 4));
      if (wxRes.statusCode != 200) {
        return (snapshot: null, error: 'Offline');
      }
      final wxBody = await wxRes.transform(utf8.decoder).join();
      final wxJson = jsonDecode(wxBody);
      if (wxJson is! Map) return (snapshot: null, error: 'Offline');
      final cur = wxJson['current'] as Map?;
      final daily = wxJson['daily'] as Map?;
      if (cur == null) return (snapshot: null, error: 'Offline');
      final highs = daily?['temperature_2m_max'] as List?;
      final lows = daily?['temperature_2m_min'] as List?;
      final temp = (cur['temperature_2m'] as num?)?.toDouble() ?? 0;
      final code = (cur['weather_code'] as num?)?.toInt() ?? 0;
      final desc = describeWmoCode(code);
      return (
        snapshot: WeatherSnapshot(
          city: resolvedName,
          tempC: temp,
          highC: (highs != null && highs.isNotEmpty && highs.first is num)
              ? (highs.first as num).toDouble()
              : temp,
          lowC: (lows != null && lows.isNotEmpty && lows.first is num)
              ? (lows.first as num).toDouble()
              : temp,
          humidity: (cur['relative_humidity_2m'] as num?)?.toInt() ?? 0,
          windKmh: (cur['wind_speed_10m'] as num?)?.toDouble() ?? 0,
          wmoCode: code,
          condition: desc.condition,
          iconName: desc.iconName,
          fetchedAt: DateTime.now(),
        ),
        error: null,
      );
    } on Object {
      return (snapshot: null, error: 'Offline');
    } finally {
      client.close(force: true);
    }
  }
}

/// Process-wide headless weather service backed by [shellDataBus].
final WeatherService shellWeatherService = WeatherService();
