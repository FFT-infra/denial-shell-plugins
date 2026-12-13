/// Pure-Dart Open-Meteo weather fetching, 30-minute TTL caching, atomic
/// cold-start disk persistence, hourly/daily forecasts, WMO condition
/// decoding, and [ShellDataBus] publication (`weather.*`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'shell_data_bus.dart';

/// Single hourly weather forecast entry (12-24h window).
class WeatherHourlyPoint {
  const WeatherHourlyPoint({
    required this.timeMs,
    required this.tempC,
    required this.wmoCode,
    this.precipProb = 0,
  });

  final int timeMs;
  final double tempC;
  final int wmoCode;
  final int precipProb;

  int get tempCRounded => tempC.round();
  String get condition => describeWmoCode(wmoCode).condition;
  String get iconName => describeWmoCode(wmoCode).iconName;

  Map<String, Object?> toJson() => <String, Object?>{
    'timeMs': timeMs,
    'tempC': tempCRounded,
    'tempRawC': tempC,
    'wmoCode': wmoCode,
    'precipProb': precipProb,
    'condition': condition,
    'iconName': iconName,
  };

  static WeatherHourlyPoint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final timeMs = raw['timeMs'] is num ? (raw['timeMs'] as num).toInt() : 0;
    final temp = (raw['tempRawC'] ?? raw['tempC']) is num
        ? ((raw['tempRawC'] ?? raw['tempC']) as num).toDouble()
        : null;
    if (temp == null || timeMs <= 0) return null;
    return WeatherHourlyPoint(
      timeMs: timeMs,
      tempC: temp,
      wmoCode: raw['wmoCode'] is num ? (raw['wmoCode'] as num).toInt() : 0,
      precipProb: raw['precipProb'] is num
          ? (raw['precipProb'] as num).toInt().clamp(0, 100)
          : 0,
    );
  }
}

/// Single daily weather forecast entry (5-7d window).
class WeatherDailyPoint {
  const WeatherDailyPoint({
    required this.date,
    required this.tempMaxC,
    required this.tempMinC,
    required this.wmoCode,
    this.uvMax = 0,
    this.sunriseMs = 0,
    this.sunsetMs = 0,
  });

  final String date;
  final double tempMaxC;
  final double tempMinC;
  final int wmoCode;
  final double uvMax;
  final int sunriseMs;
  final int sunsetMs;

  String get condition => describeWmoCode(wmoCode).condition;
  String get iconName => describeWmoCode(wmoCode).iconName;

  Map<String, Object?> toJson() => <String, Object?>{
    'date': date,
    'highC': tempMaxC.round(),
    'lowC': tempMinC.round(),
    'tempMaxC': tempMaxC,
    'tempMinC': tempMinC,
    'wmoCode': wmoCode,
    'uvMax': uvMax,
    'sunriseMs': sunriseMs,
    'sunsetMs': sunsetMs,
    'condition': condition,
    'iconName': iconName,
  };

  static WeatherDailyPoint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final date = raw['date']?.toString() ?? '';
    if (date.isEmpty) return null;
    final maxRaw = raw['tempMaxC'] ?? raw['highC'];
    final minRaw = raw['tempMinC'] ?? raw['lowC'];
    return WeatherDailyPoint(
      date: date,
      tempMaxC: maxRaw is num ? maxRaw.toDouble() : 0,
      tempMinC: minRaw is num ? minRaw.toDouble() : 0,
      wmoCode: raw['wmoCode'] is num ? (raw['wmoCode'] as num).toInt() : 0,
      uvMax: raw['uvMax'] is num ? raw['uvMax'].toDouble() : 0,
      sunriseMs:
          raw['sunriseMs'] is num ? (raw['sunriseMs'] as num).toInt() : 0,
      sunsetMs: raw['sunsetMs'] is num ? (raw['sunsetMs'] as num).toInt() : 0,
    );
  }
}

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
    double? feelsLikeC,
    this.uvIndex = 0,
    this.sunriseMs = 0,
    this.sunsetMs = 0,
    this.hourly = const <WeatherHourlyPoint>[],
    this.daily = const <WeatherDailyPoint>[],
  }) : feelsLikeC = feelsLikeC ?? tempC;

  final String city;
  final double tempC;
  final double feelsLikeC;
  final double highC;
  final double lowC;
  final int humidity;
  final double windKmh;
  final int wmoCode;
  final double uvIndex;
  final int sunriseMs;
  final int sunsetMs;
  final String condition;
  final String iconName;
  final DateTime fetchedAt;
  final List<WeatherHourlyPoint> hourly;
  final List<WeatherDailyPoint> daily;

  int get tempCRounded => tempC.round();
  int get feelsLikeCRounded => feelsLikeC.round();
  int get tempFRounded => (tempC * 9 / 5 + 32).round();
  int get highCRounded => highC.round();
  int get lowCRounded => lowC.round();
  int get windKmhRounded => windKmh.round();

  Map<String, Object?> toBusMap({
    String? error,
    bool useFahrenheit = false,
  }) => <String, Object?>{
    'available': true,
    'city': city,
    'tempC': tempCRounded,
    'feelsLikeC': feelsLikeCRounded,
    'tempRawC': tempC,
    'feelsLikeRawC': feelsLikeC,
    'tempF': tempFRounded,
    'unit': useFahrenheit ? 'F' : 'C',
    'unitSymbol': useFahrenheit ? '°F' : '°C',
    'tempDisplay': useFahrenheit ? tempFRounded : tempCRounded,
    'highC': highCRounded,
    'lowC': lowCRounded,
    'humidity': humidity,
    'windKmh': windKmhRounded,
    'wmoCode': wmoCode,
    'uvIndex': uvIndex,
    'sunriseMs': sunriseMs,
    'sunsetMs': sunsetMs,
    'condition': condition,
    'iconName': iconName,
    'fetchedAtMs': fetchedAt.millisecondsSinceEpoch,
    'hourly': <Map<String, Object?>>[for (final h in hourly) h.toJson()],
    'daily': <Map<String, Object?>>[for (final d in daily) d.toJson()],
    'error': error,
  };

  Map<String, Object?> toJson() => toBusMap();

  static WeatherSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final city = raw['city']?.toString().trim() ?? '';
    final temp = (raw['tempRawC'] ?? raw['tempC']);
    final fetchedMs = raw['fetchedAtMs'];
    if (city.isEmpty || temp is! num || fetchedMs is! num || fetchedMs <= 0) {
      return null;
    }
    final hourly = <WeatherHourlyPoint>[
      if (raw['hourly'] is List)
        for (final h in raw['hourly'] as List)
          if (WeatherHourlyPoint.fromJson(h) != null)
            WeatherHourlyPoint.fromJson(h)!,
    ];
    final daily = <WeatherDailyPoint>[
      if (raw['daily'] is List)
        for (final d in raw['daily'] as List)
          if (WeatherDailyPoint.fromJson(d) != null)
            WeatherDailyPoint.fromJson(d)!,
    ];
    final code = raw['wmoCode'] is num ? (raw['wmoCode'] as num).toInt() : 0;
    final desc = describeWmoCode(code);
    return WeatherSnapshot(
      city: city,
      tempC: temp.toDouble(),
      feelsLikeC: (raw['feelsLikeRawC'] ?? raw['feelsLikeC']) is num
          ? ((raw['feelsLikeRawC'] ?? raw['feelsLikeC']) as num).toDouble()
          : temp.toDouble(),
      highC: (raw['highC'] is num ? (raw['highC'] as num).toDouble() : temp.toDouble()),
      lowC: (raw['lowC'] is num ? (raw['lowC'] as num).toDouble() : temp.toDouble()),
      humidity: raw['humidity'] is num ? (raw['humidity'] as num).toInt() : 0,
      windKmh: raw['windKmh'] is num ? (raw['windKmh'] as num).toDouble() : 0,
      wmoCode: code,
      uvIndex: raw['uvIndex'] is num ? (raw['uvIndex'] as num).toDouble() : 0,
      sunriseMs:
          raw['sunriseMs'] is num ? (raw['sunriseMs'] as num).toInt() : 0,
      sunsetMs: raw['sunsetMs'] is num ? (raw['sunsetMs'] as num).toInt() : 0,
      condition: (raw['condition']?.toString().isNotEmpty ?? false)
          ? raw['condition'].toString()
          : desc.condition,
      iconName: (raw['iconName']?.toString().isNotEmpty ?? false)
          ? raw['iconName'].toString()
          : desc.iconName,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedMs.toInt()),
      hourly: List<WeatherHourlyPoint>.unmodifiable(hourly),
      daily: List<WeatherDailyPoint>.unmodifiable(daily),
    );
  }
}

/// Parses an Open-Meteo `/v1/forecast` JSON map into a [WeatherSnapshot]
/// with up to 24 hourly forecast points and up to 7 daily forecast points.
WeatherSnapshot? parseOpenMeteoJson(
  Map<String, Object?> wxJson, {
  required String city,
  DateTime? now,
}) {
  final cur = wxJson['current'];
  if (cur is! Map) return null;
  final currentTime = now ?? DateTime.now();
  final temp = (cur['temperature_2m'] as num?)?.toDouble() ?? 0;
  final feelsLike = (cur['apparent_temperature'] as num?)?.toDouble() ?? temp;
  final code = (cur['weather_code'] as num?)?.toInt() ?? 0;
  final uvCurrent = (cur['uv_index'] as num?)?.toDouble() ?? 0;
  final desc = describeWmoCode(code);

  final dailyMap = wxJson['daily'] is Map ? wxJson['daily'] as Map : null;
  final dTimes = dailyMap?['time'] as List?;
  final dCodes = dailyMap?['weather_code'] as List?;
  final dHighs = dailyMap?['temperature_2m_max'] as List?;
  final dLows = dailyMap?['temperature_2m_min'] as List?;
  final dUv = dailyMap?['uv_index_max'] as List?;
  final dSunrise = dailyMap?['sunrise'] as List?;
  final dSunset = dailyMap?['sunset'] as List?;

  final dailyPoints = <WeatherDailyPoint>[];
  if (dTimes != null) {
    for (var i = 0; i < dTimes.length && i < 7; i++) {
      final dateStr = dTimes[i]?.toString() ?? '';
      if (dateStr.isEmpty) continue;
      dailyPoints.add(
        WeatherDailyPoint(
          date: dateStr,
          tempMaxC: _numAt(dHighs, i) ?? temp,
          tempMinC: _numAt(dLows, i) ?? temp,
          wmoCode: (_numAt(dCodes, i) ?? code).round(),
          uvMax: _numAt(dUv, i) ?? 0,
          sunriseMs: _isoMsAt(dSunrise, i),
          sunsetMs: _isoMsAt(dSunset, i),
        ),
      );
    }
  }

  final hourlyMap = wxJson['hourly'] is Map ? wxJson['hourly'] as Map : null;
  final hTimes = hourlyMap?['time'] as List?;
  final hTemps = hourlyMap?['temperature_2m'] as List?;
  final hCodes = hourlyMap?['weather_code'] as List?;
  final hPrecip = hourlyMap?['precipitation_probability'] as List?;

  final hourlyPoints = <WeatherHourlyPoint>[];
  if (hTimes != null) {
    final cutoffMs =
        currentTime.subtract(const Duration(minutes: 45)).millisecondsSinceEpoch;
    for (var i = 0; i < hTimes.length && hourlyPoints.length < 24; i++) {
      final tMs = _isoMsAt(hTimes, i);
      if (tMs <= 0 || tMs < cutoffMs) continue;
      final tVal = _numAt(hTemps, i);
      if (tVal == null) continue;
      hourlyPoints.add(
        WeatherHourlyPoint(
          timeMs: tMs,
          tempC: tVal,
          wmoCode: (_numAt(hCodes, i) ?? code).round(),
          precipProb: (_numAt(hPrecip, i) ?? 0).round().clamp(0, 100),
        ),
      );
    }
  }

  final highToday = dailyPoints.isNotEmpty
      ? dailyPoints.first.tempMaxC
      : (_numAt(dHighs, 0) ?? temp);
  final lowToday = dailyPoints.isNotEmpty
      ? dailyPoints.first.tempMinC
      : (_numAt(dLows, 0) ?? temp);
  final sunriseToday = dailyPoints.isNotEmpty
      ? dailyPoints.first.sunriseMs
      : _isoMsAt(dSunrise, 0);
  final sunsetToday = dailyPoints.isNotEmpty
      ? dailyPoints.first.sunsetMs
      : _isoMsAt(dSunset, 0);

  return WeatherSnapshot(
    city: city,
    tempC: temp,
    feelsLikeC: feelsLike,
    highC: highToday,
    lowC: lowToday,
    humidity: (cur['relative_humidity_2m'] as num?)?.toInt() ?? 0,
    windKmh: (cur['wind_speed_10m'] as num?)?.toDouble() ?? 0,
    wmoCode: code,
    uvIndex: uvCurrent,
    sunriseMs: sunriseToday,
    sunsetMs: sunsetToday,
    condition: desc.condition,
    iconName: desc.iconName,
    fetchedAt: currentTime,
    hourly: List<WeatherHourlyPoint>.unmodifiable(hourlyPoints),
    daily: List<WeatherDailyPoint>.unmodifiable(dailyPoints),
  );
}

double? _numAt(List? list, int index) {
  if (list == null || index < 0 || index >= list.length) return null;
  final v = list[index];
  return v is num && v.isFinite ? v.toDouble() : null;
}

int _isoMsAt(List? list, int index) {
  if (list == null || index < 0 || index >= list.length) return 0;
  final s = list[index]?.toString() ?? '';
  final dt = DateTime.tryParse(s);
  return dt?.millisecondsSinceEpoch ?? 0;
}

/// Maps a WMO weather interpretation code to a canonical English condition
/// phrase and SF-style `KitIcons` symbol name.
({String condition, String iconName}) describeWmoCode(int code) {
  if (code == 0) return (condition: 'Clear', iconName: 'sun.max.fill');
  if (code <= 3) return (condition: 'Partly Cloudy', iconName: 'cloud.sun.fill');
  if (code == 45 || code == 48) {
    return (condition: 'Fog', iconName: 'cloud.fog.fill');
  }
  if (code >= 51 && code <= 57) {
    return (condition: 'Drizzle', iconName: 'cloud.drizzle.fill');
  }
  if (code >= 61 && code <= 67) {
    return (condition: 'Rain', iconName: 'cloud.rain.fill');
  }
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return (condition: 'Snow', iconName: 'cloud.snow.fill');
  }
  if (code >= 80 && code <= 82) {
    return (condition: 'Showers', iconName: 'cloud.heavyrain.fill');
  }
  if (code >= 95) {
    return (condition: 'Thunderstorm', iconName: 'cloud.bolt.rain.fill');
  }
  return (condition: 'Cloudy', iconName: 'cloud.fill');
}

/// Injectable fetcher for pure-Dart unit testing without hitting the network.
typedef WeatherFetcher =
    Future<({WeatherSnapshot? snapshot, String? error})> Function(String city);

/// Headless weather service with 30-minute TTL caching, atomic cold-start disk
/// cache, in-flight request coalescing, city state persistence hook, and
/// [ShellDataBus] sync.
class WeatherService {
  WeatherService({
    ShellDataBus? bus,
    WeatherFetcher? fetcher,
    DateTime Function()? clock,
    String initialCity = 'Beijing',
    File? cacheFile,
    bool disableDiskCache = false,
  }) : _bus = bus ?? shellDataBus,
       _fetcher = fetcher ?? _fetchOpenMeteo,
       _clock = clock ?? DateTime.now,
       _city = initialCity.trim().isEmpty ? 'Beijing' : initialCity.trim(),
       _explicitCacheFile = cacheFile,
       _disableDiskCache = disableDiskCache;

  static const Duration defaultTtl = Duration(minutes: 30);

  final ShellDataBus _bus;
  final WeatherFetcher _fetcher;
  final DateTime Function() _clock;
  final File? _explicitCacheFile;
  final bool _disableDiskCache;
  final List<void Function()> _listeners = <void Function()>[];

  String _city;
  bool _useFahrenheit = false;
  WeatherSnapshot? _last;
  WeatherSnapshot? _hostFallback;
  String? _lastError;
  Future<WeatherSnapshot?>? _inFlight;
  String? _inFlightCity;
  bool _diskCacheLoaded = false;
  final Map<String, WeatherSnapshot> _cityCache = <String, WeatherSnapshot>{};
  final Map<String, Future<WeatherSnapshot?>> _cityInFlight =
      <String, Future<WeatherSnapshot?>>{};

  /// Optional persistence callback hooked by the host shell to write city state.
  void Function(String city)? onPersistCity;

  String get city => _city;
  bool get useFahrenheit => _useFahrenheit;
  WeatherSnapshot? get cached => _last ?? _hostFallback;
  String? get lastError => _lastError;

  /// Syncs the user's system temperature unit (`ShellTemperatureUnit`) from
  /// Denial 0.7+ localization settings.
  void setUseFahrenheit(bool value) {
    if (_useFahrenheit == value) return;
    _useFahrenheit = value;
    _publishToBus();
    _notify();
  }

  /// Provides an optional host `org.denialwm.Weather1` reading used whenever
  /// Open-Meteo has not yet produced a richer forecast snapshot.
  void updateHostFallback({
    required bool available,
    double? temperatureC,
    String condition = 'Unknown',
    String iconName = 'cloud.fill',
    String location = '',
    int updatedAtSec = 0,
  }) {
    if (!available || temperatureC == null || !temperatureC.isFinite) {
      if (_hostFallback != null) {
        _hostFallback = null;
        if (_last == null) {
          _publishToBus();
          _notify();
        }
      }
      return;
    }
    _hostFallback = WeatherSnapshot(
      city: location.trim().isNotEmpty ? location.trim() : _city,
      tempC: temperatureC,
      feelsLikeC: temperatureC,
      highC: temperatureC,
      lowC: temperatureC,
      humidity: 0,
      windKmh: 0,
      wmoCode: 0,
      condition: condition,
      iconName: iconName,
      fetchedAt: updatedAtSec > 0
          ? DateTime.fromMillisecondsSinceEpoch(updatedAtSec * 1000)
          : _clock(),
    );
    if (_last == null) {
      _publishToBus();
      _notify();
    }
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  File? _resolveCacheFile() {
    if (_disableDiskCache) return null;
    if (_explicitCacheFile != null) return _explicitCacheFile;
    final xdg = Platform.environment['XDG_CACHE_HOME']?.trim() ?? '';
    final home = Platform.environment['HOME']?.trim() ?? '';
    final base = xdg.isNotEmpty
        ? xdg
        : (home.isNotEmpty ? '$home/.cache' : '');
    if (base.isEmpty) return null;
    return File('$base/denial/weather_cache.json');
  }

  /// Loads cached snapshot from disk on cold start if it matches [_city].
  WeatherSnapshot? loadFromDiskCache() {
    _diskCacheLoaded = true;
    final file = _resolveCacheFile();
    if (file == null || !file.existsSync()) return null;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      final snap = WeatherSnapshot.fromJson(decoded);
      if (snap == null) return null;
      if (snap.city.toLowerCase() == _city.toLowerCase()) {
        _last = snap;
        _publishToBus();
        return snap;
      }
    } on Object {
      // Ignore corrupt cache file.
    }
    return null;
  }

  void _saveToDiskCache(WeatherSnapshot snap) {
    final file = _resolveCacheFile();
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final tmp = File(
        '${file.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
      );
      tmp.writeAsStringSync(jsonEncode(snap.toJson()), flush: true);
      tmp.renameSync(file.path);
    } on Object {
      // Best-effort disk cache write.
    }
  }

  void seedCity(String city) {
    final clean = city.trim();
    if (clean.isEmpty || clean == _city) return;
    _city = clean;
    if (_last != null && _last!.city.toLowerCase() != clean.toLowerCase()) {
      _last = null;
    }
    if (_last == null && !_diskCacheLoaded) loadFromDiskCache();
    _publishToBus();
  }

  void setCity(String city, {bool persist = true}) {
    final clean = city.trim();
    if (clean.isEmpty) return;
    _city = clean;
    invalidate();
    if (persist) onPersistCity?.call(clean);
    _publishToBus();
    _notify();
  }

  void invalidate() {
    _last = null;
    _lastError = null;
    _inFlight = null;
    _inFlightCity = null;
    _cityCache.clear();
    _cityInFlight.clear();
  }

  /// Returns any cached snapshot for [city] without disturbing the default city.
  WeatherSnapshot? cachedForCity(String city) {
    final clean = city.trim();
    if (clean.isEmpty) return _last;
    final key = clean.toLowerCase();
    if (_cityCache[key] case final hit?) return hit;
    if (_last != null && _last!.city.toLowerCase() == key) return _last;
    return null;
  }

  /// Fetches weather for [city] independently so multiple desktop Weather
  /// widgets can display different cities without overwriting each other.
  Future<WeatherSnapshot?> fetchForCity(
    String city, {
    bool force = false,
    Duration maxAge = defaultTtl,
  }) async {
    final clean = city.trim();
    if (clean.isEmpty || clean.toLowerCase() == _city.toLowerCase()) {
      return fetch(city: clean.isEmpty ? null : clean, force: force, maxAge: maxAge);
    }
    final key = clean.toLowerCase();
    final existing = _cityCache[key];
    final now = _clock();
    if (!force && existing != null) {
      final age = now.difference(existing.fetchedAt);
      if (!age.isNegative && age < maxAge) return existing;
    }
    if (!force && _cityInFlight[key] != null) {
      return _cityInFlight[key];
    }
    final job = () async {
      final result = await _fetcher(clean);
      if (result.snapshot != null) {
        _cityCache[key] = result.snapshot!;
        return result.snapshot;
      }
      return existing;
    }();
    _cityInFlight[key] = job;
    try {
      return await job;
    } finally {
      if (identical(_cityInFlight[key], job)) {
        _cityInFlight.remove(key);
      }
    }
  }

  Future<WeatherSnapshot?> fetch({
    String? city,
    bool force = false,
    Duration maxAge = defaultTtl,
  }) async {
    final targetCity = (city != null && city.trim().isNotEmpty)
        ? city.trim()
        : _city;
    if (_last == null && !_diskCacheLoaded) {
      loadFromDiskCache();
    }
    final key = targetCity.toLowerCase();
    final now = _clock();
    if (!force && _last != null && _last!.city.toLowerCase() == key) {
      final age = now.difference(_last!.fetchedAt);
      if (!age.isNegative && age < maxAge) {
        _publishToBus();
        return _last;
      }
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
      _saveToDiskCache(result.snapshot!);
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
    final snap = _last ?? _hostFallback;
    if (snap != null) {
      _bus.publish(
        'weather',
        snap.toBusMap(error: _lastError, useFahrenheit: _useFahrenheit),
      );
    } else {
      _bus.publish('weather', <String, Object?>{
        'available': false,
        'city': _city,
        'tempC': 0,
        'feelsLikeC': 0,
        'tempF': 32,
        'unit': _useFahrenheit ? 'F' : 'C',
        'unitSymbol': _useFahrenheit ? '°F' : '°C',
        'tempDisplay': _useFahrenheit ? 32 : 0,
        'highC': 0,
        'lowC': 0,
        'humidity': 0,
        'windKmh': 0,
        'wmoCode': 0,
        'uvIndex': 0,
        'sunriseMs': 0,
        'sunsetMs': 0,
        'condition': _lastError ?? 'Offline',
        'iconName': 'sun.max',
        'fetchedAtMs': 0,
        'hourly': const <Object?>[],
        'daily': const <Object?>[],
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
            'temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,uv_index',
        'hourly': 'temperature_2m,weather_code,precipitation_probability',
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,uv_index_max,sunrise,sunset',
        'timezone': 'auto',
        'forecast_days': '7',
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
      final typed = wxJson.map<String, Object?>(
        (key, value) => MapEntry(key.toString(), value),
      );
      final snapshot = parseOpenMeteoJson(typed, city: resolvedName);
      if (snapshot == null) return (snapshot: null, error: 'Offline');
      return (snapshot: snapshot, error: null);
    } on Object {
      return (snapshot: null, error: 'Offline');
    } finally {
      client.close(force: true);
    }
  }
}

/// Process-wide headless weather service backed by [shellDataBus].
final WeatherService shellWeatherService = WeatherService();
