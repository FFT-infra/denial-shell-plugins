/// Compact Layer-2 helper barrel for standalone native desktop pack plugins
/// (`@Provides(ShellNativeExtension)`), keeping them free of `denial_topbar_ui`.
library;

export 'audio_level_provider.dart' show audioLevelStateProvider;
export 'display_brightness_helper.dart';
export 'weather_summary.dart'
    show
        WeatherSummary,
        cachedWeatherSummary,
        fetchWeatherSummary,
        setWidgetWeatherCity,
        weatherIconAndLabelForWmo,
        widgetWeatherCity;
