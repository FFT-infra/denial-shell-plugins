import 'dart:async';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';
import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;
import 'weather_forecast_views.dart';

bool _weatherCityWired = false;

void _ensureWeatherCityWired() {
  if (_weatherCityWired) return;
  _weatherCityWired = true;
  final stored = _readStoredCity();
  shellWeatherService.seedCity(stored);
  shellWeatherService.onPersistCity = (city) =>
      kitStore.put('widgetWeatherCity', city);
}

/// Persisted city name for the Weather widget.
final ValueNotifier<String> widgetWeatherCity = ValueNotifier<String>(
  _readStoredCity(),
);

String _readStoredCity() {
  final raw = kitStore.read()['widgetWeatherCity'];
  if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  return 'Beijing';
}

void setWidgetWeatherCity(String city) {
  final clean = city.trim();
  if (clean.isEmpty) return;
  _ensureWeatherCityWired();
  widgetWeatherCity.value = clean;
  shellWeatherService.setCity(clean, persist: true);
}

/// Public read-only snapshot of cached weather for desktop dashboards
/// (`HyprPanel`, `Caelestia`, `Noctalia`, `Ax-Shell`).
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
  _ensureWeatherCityWired();
  final snap = shellWeatherService.cached;
  return snap == null ? null : WeatherSummary._fromSnapshot(snap);
}

/// Fetches or returns the 30-minute cached weather summary for the active city.
Future<WeatherSummary?> fetchWeatherSummary({bool force = false}) async {
  _ensureWeatherCityWired();
  final data = await shellWeatherService.fetch(
    city: widgetWeatherCity.value,
    force: force,
  );
  return data == null ? null : WeatherSummary._fromSnapshot(data);
}

(IconData, String) _describeWmo(int code) => weatherIconAndLabelForWmo(code);

/// Weather widget (Small 1×1, Medium 2×1, Large 2×2) backed by Open-Meteo
/// with configurable city, °C/°F unit, custom refresh interval, inline city
/// editor, and graceful offline fallback.
class WeatherWidget extends StatefulWidget {
  const WeatherWidget({
    this.size = KitWidgetSize.medium,
    this.glass = true,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final bool glass;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends State<WeatherWidget> {
  WeatherSnapshot? _data;
  bool _loading = false;
  bool _editingCity = false;
  bool _occluded = false;
  final TextEditingController _cityCtrl = TextEditingController();
  Timer? _refreshTimer;

  String get _activeCity {
    final raw = widget.options['city'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return widgetWeatherCity.value;
  }

  bool get _useFahrenheit {
    final raw = widget.options['unit'];
    return raw is String && raw.trim().toLowerCase() == 'f';
  }

  Duration get _refreshInterval {
    final sec = widget.options['refreshSeconds'];
    if (sec is num && sec.isFinite && sec > 0) {
      return Duration(seconds: sec.round().clamp(60, 86400));
    }
    final min = widget.options['refreshMinutes'];
    if (min is num && min.isFinite && min > 0) {
      return Duration(minutes: min.round().clamp(5, 1440));
    }
    return const Duration(minutes: 30);
  }

  int _displayTemp(double tempC) =>
      _useFahrenheit ? (tempC * 9 / 5 + 32).round() : tempC.round();

  @override
  void initState() {
    super.initState();
    _data = shellWeatherService.cachedForCity(_activeCity);
    widgetWeatherCity.addListener(_onCityChanged);
    _armTimer();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextOcc = DesktopVisibilityScope.maybeOf(context)?.occluded ?? false;
    if (nextOcc != _occluded) {
      final wasOccluded = _occluded;
      _occluded = nextOcc;
      if (wasOccluded && !_occluded) {
        unawaited(_load());
      }
    }
  }

  @override
  void didUpdateWidget(covariant WeatherWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCity = oldWidget.options['city'];
    final newCity = widget.options['city'];
    final oldInterval =
        '${oldWidget.options['refreshMinutes']}:${oldWidget.options['refreshSeconds']}';
    final newInterval =
        '${widget.options['refreshMinutes']}:${widget.options['refreshSeconds']}';
    if (oldInterval != newInterval) {
      _armTimer();
    }
    if (oldCity != newCity) {
      unawaited(_load(force: true));
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    widgetWeatherCity.removeListener(_onCityChanged);
    _cityCtrl.dispose();
    super.dispose();
  }

  void _armTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(_refreshInterval, (_) {
      if (mounted && !_occluded) unawaited(_load(force: true));
    });
  }

  void _onCityChanged() {
    final explicit = widget.options['city'];
    if (explicit is String && explicit.trim().isNotEmpty) return;
    if (!mounted) return;
    unawaited(_load(force: true));
  }

  Future<void> _load({bool force = false}) async {
    _ensureWeatherCityWired();
    final targetCity = _activeCity;
    final seeded = shellWeatherService.cachedForCity(targetCity);
    if (mounted) {
      setState(() {
        _data ??= seeded;
        _loading = true;
      });
    }
    final res = await shellWeatherService.fetchForCity(
      targetCity,
      force: force,
      maxAge: _refreshInterval,
    );
    if (!mounted || targetCity != _activeCity) return;
    setState(() {
      _data = res ?? _data;
      _loading = false;
    });
  }

  void _commitCity() {
    final next = _cityCtrl.text.trim();
    setState(() => _editingCity = false);
    if (next.isNotEmpty) {
      if (widget.onOptionsChanged != null) {
        widget.onOptionsChanged!(<String, Object?>{
          ...widget.options,
          'city': next,
        });
      } else {
        setWidgetWeatherCity(next);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = widget.glass ? theme.colors.textPrimary : const Color(0xffffffff);
    final sub = widget.glass
        ? theme.colors.textSecondary
        : const Color(0xccffffff);
    final accent = style.accent(theme);
    final data = _data;
    final (icon, condKey) = _describeWmo(data?.wmoCode ?? 0);
    final cityLabel = data?.city ?? _activeCity;

    if (_editingCity) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              context.tr('City'),
              style: BarType.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: sub,
              ),
            ),
            const SizedBox(height: 6),
            KitTextField(
              controller: _cityCtrl,
              autofocus: true,
              hintText: context.tr('Enter city name'),
              onSubmitted: (_) => _commitCity(),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Pressable(
                  onTap: () => setState(() => _editingCity = false),
                  wash: true,
                  shape: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      context.tr('Cancel'),
                      style: BarType.caption.copyWith(color: sub),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Pressable(
                  onTap: _commitCity,
                  shape: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      context.tr('Save'),
                      style: BarType.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: style.onAccent(theme),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final unitSuffix = _useFahrenheit ? 'F' : '';
    final tempText = data == null
        ? '--°'
        : '${_displayTemp(data.tempC)}°$unitSuffix';
    final condText = data == null
        ? context.tr(
            _loading ? 'Updating…' : (shellWeatherService.lastError ?? 'Offline'),
          )
        : context.tr(condKey);

    if (widget.size == KitWidgetSize.small) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(_load(force: true)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      cityLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  BarGlyph(icon, size: 16, color: accent),
                ],
              ),
              const Spacer(),
              Text(
                tempText,
                style: BarType.title.copyWith(
                  fontSize: 34,
                  fontWeight: FontWeight.w300,
                  height: 1.0,
                  color: ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                condText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(fontSize: 11.5, color: sub),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Pressable(
                  onTap: () {
                    _cityCtrl.text = _activeCity;
                    setState(() => _editingCity = true);
                  },
                  shape: BorderRadius.circular(6),
                  wash: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          cityLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.title.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      BarGlyph(BarIcons.chevronRight, size: 10, color: sub),
                    ],
                  ),
                ),
              ),
              Pressable(
                onTap: () => unawaited(_load(force: true)),
                shape: BorderRadius.circular(12),
                wash: true,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: BarGlyph(BarIcons.arrowClockwise, size: 12, color: sub),
                ),
              ),
            ],
          ),
          if (widget.size == KitWidgetSize.medium) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  tempText,
                  style: BarType.title.copyWith(
                    fontSize: 32,
                    fontWeight: FontWeight.w300,
                    height: 1.0,
                    color: ink,
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        BarGlyph(icon, size: 16, color: accent),
                        const SizedBox(width: 5),
                        Text(
                          condText,
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                    if (data != null)
                      Text(
                        'H:${_displayTemp(data.highC)}°  L:${_displayTemp(data.lowC)}°',
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: sub,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (data != null && data.hourly.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Container(height: 1, color: ink.withValues(alpha: 0.10)),
              const SizedBox(height: 4),
              WeatherHourlyForecastStrip(
                hourly: data.hourly,
                ink: ink,
                sub: sub,
                accent: accent,
                useFahrenheit: _useFahrenheit,
                compact: true,
              ),
            ] else
              const Spacer(),
          ] else ...<Widget>[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  tempText,
                  style: BarType.title.copyWith(
                    fontSize: 40,
                    fontWeight: FontWeight.w300,
                    height: 1.0,
                    color: ink,
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BarGlyph(icon, size: 20, color: accent),
                    const SizedBox(height: 3),
                    Text(
                      condText,
                      style: BarType.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    if (data != null)
                      Text(
                        'H:${_displayTemp(data.highC)}°  L:${_displayTemp(data.lowC)}°  ${data.humidity}%  ${data.windKmh.round()} km/h',
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: sub,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (data != null) ...<Widget>[
              const SizedBox(height: 8),
              Container(height: 1, color: ink.withValues(alpha: 0.10)),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (data.hourly.isNotEmpty) ...<Widget>[
                        WeatherHourlyForecastStrip(
                          hourly: data.hourly,
                          ink: ink,
                          sub: sub,
                          accent: accent,
                          useFahrenheit: _useFahrenheit,
                        ),
                        const SizedBox(height: 6),
                        Container(height: 1, color: ink.withValues(alpha: 0.08)),
                        const SizedBox(height: 6),
                      ],
                      if (data.daily.isNotEmpty)
                        WeatherDailyForecastList(
                          daily: data.daily,
                          ink: ink,
                          sub: sub,
                          accent: accent,
                          useFahrenheit: _useFahrenheit,
                          zh: kitIsChinese(context),
                        )
                      else
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    context.tr('Humidity'),
                                    style: BarType.caption.copyWith(
                                      fontSize: 11,
                                      color: sub,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${data.humidity}%',
                                    style: BarType.title.copyWith(
                                      fontSize: 15,
                                      color: ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    context.tr('Wind'),
                                    style: BarType.caption.copyWith(
                                      fontSize: 11,
                                      color: sub,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${data.windKmh.round()} km/h',
                                    style: BarType.title.copyWith(
                                      fontSize: 15,
                                      color: ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
