/// Shared cached weather summary and persisted city notifier backed by
/// [shellWeatherService], reusable across core widgets and standalone native
/// desktop pack plugins without depending on `denial_topbar_ui`.
library;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_store.dart';
import 'package:flutter/widgets.dart';

import 'weather_service.dart';

bool _weatherCityWired = false;

void ensureWeatherCityWired() {
  if (_weatherCityWired) return;
  _weatherCityWired = true;
  final stored = _readStoredCity();
  shellWeatherService.seedCity(stored);
  shellWeatherService.onPersistCity = (city) =>
      kitStore.put('widgetWeatherCity', city);
}

/// Maps a WMO weather interpretation code to its SF-style [KitIcons] glyph and
/// canonical condition label (Rain -> raindrop/cloud rain, Snow -> cloud snow).
(IconData, String) weatherIconAndLabelForWmo(int code) {
  final desc = describeWmoCode(code);
  return (
    kitIconForName(desc.iconName, fallback: KitIcons.cloudFill),
    desc.condition,
  );
}

/// Persisted city name for weather widgets and desktop dashboards.
final ValueNotifier<String> widgetWeatherCity = ValueNotifier<String>(
  _readStoredCity(),
);

String _readStoredCity() {
  final raw = kitStore.read()['widgetWeatherCity'];
  if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  return 'Beijing';
}

/// Updates and persists the default weather city across shell surfaces.
void setWidgetWeatherCity(String city) {
  final clean = city.trim();
  if (clean.isEmpty) return;
  ensureWeatherCityWired();
  widgetWeatherCity.value = clean;
  shellWeatherService.setCity(clean, persist: true);
}

/// Read-only snapshot of cached weather for desktop dashboards and widgets.
class WeatherSummary {
  const WeatherSummary({
    required this.city,
    required this.tempC,
    required this.highC,
    required this.lowC,
    required this.humidity,
    required this.windKmh,
    required this.code,
    required this.condition,
    required this.icon,
    required this.fetchedAt,
    this.hourly = const <WeatherHourlyPoint>[],
    this.daily = const <WeatherDailyPoint>[],
  });

  factory WeatherSummary._fromSnapshot(WeatherSnapshot d) {
    final (icon, condition) = weatherIconAndLabelForWmo(d.wmoCode);
    return WeatherSummary(
      city: d.city,
      tempC: d.tempCRounded,
      highC: d.highCRounded,
      lowC: d.lowCRounded,
      humidity: d.humidity,
      windKmh: d.windKmhRounded,
      code: d.wmoCode,
      condition: condition,
      icon: icon,
      fetchedAt: d.fetchedAt,
      hourly: d.hourly,
      daily: d.daily,
    );
  }

  final String city;
  final int tempC;
  final int highC;
  final int lowC;
  final int humidity;
  final int windKmh;
  final int code;
  final String condition;
  final IconData icon;
  final DateTime fetchedAt;
  final List<WeatherHourlyPoint> hourly;
  final List<WeatherDailyPoint> daily;
}

/// Current cached weather summary, or null if not fetched yet.
WeatherSummary? get cachedWeatherSummary {
  ensureWeatherCityWired();
  final snap = shellWeatherService.cached;
  return snap == null ? null : WeatherSummary._fromSnapshot(snap);
}

/// Fetches or returns the 30-minute cached weather summary for the active city.
Future<WeatherSummary?> fetchWeatherSummary({bool force = false}) async {
  ensureWeatherCityWired();
  final data = await shellWeatherService.fetch(
    city: widgetWeatherCity.value,
    force: force,
  );
  return data == null ? null : WeatherSummary._fromSnapshot(data);
}
