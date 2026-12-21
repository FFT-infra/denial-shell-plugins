/// Public host helper utilities exported for compile-time native Dart desktop
/// packs (`native_packs/<id>/`).
library;

export 'src/panels/popovers.dart' show audioLevelStateProvider;
export 'src/panels/weather_widget.dart'
    show WeatherSummary, cachedWeatherSummary, fetchWeatherSummary;
export 'src/surface/display_brightness_helper.dart';
