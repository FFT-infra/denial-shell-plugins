import 'dart:async';

import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/applications.dart'
    show ShellWeatherCondition, ShellWeatherSnapshot, weatherProvider;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/calendar_agenda_service.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_wallpaper_strip.dart';
import 'shell_data_bus_activity_bridge.dart';
import 'shell_data_bus_extra_bridge.dart';
import 'shell_data_bus_media_bridge.dart';
import 'shell_data_bus_system_bridge.dart';

/// Topic-driven Zero-Idle coordinator publishing all Denial Shell data domains
/// into Layer-2 [shellDataBus].
///
/// Monitor-scoped domains (`workspaces`, `windows`, `display`) attach per
/// output; global domains delegate to [ShellDataBusMediaPublisher] and
/// [ShellDataBusSystemPublisher] solely on the primary output.
class ShellDataBusBridge {
  ShellDataBusBridge({
    required this.ref,
    required this.services,
    required this.output,
    required this.isMainOutput,
    required this.isMounted,
    ShellDataBus? bus,
  }) : _bus = bus ?? shellDataBus {
    _media = ShellDataBusMediaPublisher(
      ref: ref,
      services: services,
      outputName: output.name,
      isMounted: isMounted,
      bus: _bus,
      setTopicSubs: _setTopicSubs,
    );
    _system = ShellDataBusSystemPublisher(
      ref: ref,
      services: services,
      isMounted: isMounted,
      bus: _bus,
      setTopicSubs: _setTopicSubs,
    );
    _activity = ShellDataBusActivityPublisher(
      ref: ref,
      isMounted: isMounted,
      bus: _bus,
      setTopicSubs: _setTopicSubs,
    );
    _extra = ShellDataBusExtraPublisher(
      ref: ref,
      isMounted: isMounted,
      bus: _bus,
      setTopicSubs: _setTopicSubs,
    );
  }

  final WidgetRef ref;
  final ShellServices services;
  final DisplayOutput output;
  final bool isMainOutput;
  final bool Function() isMounted;
  final ShellDataBus _bus;

  late final ShellDataBusMediaPublisher _media;
  late final ShellDataBusSystemPublisher _system;
  late final ShellDataBusActivityPublisher _activity;
  late final ShellDataBusExtraPublisher _extra;

  final Map<String, List<ProviderSubscription<Object?>>> _topicSubs =
      <String, List<ProviderSubscription<Object?>>>{};

  bool _started = false;
  bool _disposed = false;
  bool _nightLightListening = false;
  bool _paletteListening = false;
  Timer? _timeTimer;
  Timer? _weatherTimer;
  final Map<int, List<int>> _workspaceWindowIds = <int, List<int>>{};
  final Map<int, List<String>> _workspaceAppIds = <int, List<String>>{};

  String get _outName => output.name;
  int get _monitorId => output.monitorId;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (isMainOutput) {
      _bus.setDefaultOutputName(_outName);
      shellCalendarAgendaService.attachToBus();
      shellRemovableStorage.attachToBus();
    }
    _bus.addTopicDemandListener(_onDemandChanged);
    _reconcileAllTopics();
  }

  /// Synchronizes a single topic on demand (e.g. IPC `bus <topic>`) without
  /// holding open idle background subscriptions.
  void publishTopicSnapshotOnce(String topic) {
    if (_disposed || !isMounted()) return;
    final canonical = ShellDataBus.normalizeTopic(topic);
    switch (canonical) {
      case 'workspaces':
        _publishWorkspaces();
      case 'windows':
        _publishWindows();
      case 'display':
        _publishDisplay();
      case 'nightlight':
        if (isMainOutput) _publishNightLight();
      case 'media':
        if (isMainOutput) _media.publishMedia();
      case 'lyrics':
        if (isMainOutput) _media.syncLyricsFromMedia();
      case 'audio':
        if (isMainOutput) _media.publishAudio();
      case 'privacy':
        if (isMainOutput) unawaited(_media.probePrivacy());
      case 'clipboard':
        if (isMainOutput) _media.publishClipboard();
      case 'wallpaper':
        if (isMainOutput) _media.publishWallpaper();
      case 'network':
        if (isMainOutput) _system.publishNetwork();
      case 'bluetooth':
        if (isMainOutput) _system.publishBluetooth();
      case 'battery':
        if (isMainOutput) _system.publishBattery();
      case 'power':
        if (isMainOutput) _system.publishPower();
      case 'tray':
        if (isMainOutput) _system.publishTray();
      case 'notifications':
        if (isMainOutput) _system.publishNotifications();
      case 'telemetry':
        if (isMainOutput) _system.publishTelemetry();
      case 'weather':
        if (isMainOutput) unawaited(shellWeatherService.fetch());
      case 'calendar':
        if (isMainOutput) {
          unawaited(shellCalendarAgendaService.refresh(force: true));
        }
      case 'storage':
        if (isMainOutput) {
          unawaited(shellRemovableStorage.refresh(force: true));
        }
      case 'palette':
        if (isMainOutput) _publishPalette();
      case 'timer':
        if (isMainOutput) _activity.publishTimer();
      case 'progress':
        if (isMainOutput) _activity.publishProgress();
      case 'recording':
        if (isMainOutput) _activity.publishRecording();
      case 'keyboard':
        if (isMainOutput) _extra.publishKeyboard();
      case 'vpn':
        if (isMainOutput) _extra.publishVpn();
      case 'updates':
        if (isMainOutput) _extra.publishUpdates();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _bus.removeTopicDemandListener(_onDemandChanged);
    _media.dispose();
    _system.dispose();
    _activity.dispose();
    _extra.dispose();
    for (final subs in _topicSubs.values) {
      for (final sub in subs) {
        sub.close();
      }
    }
    _topicSubs.clear();
    if (_nightLightListening) {
      NightLight.enabled.removeListener(_onNightLightChanged);
      NightLight.kelvin.removeListener(_onNightLightChanged);
      NightLight.gamma.removeListener(_onNightLightChanged);
      NightLight.contrast.removeListener(_onNightLightChanged);
      NightLight.schedule.removeListener(_onNightLightChanged);
      _nightLightListening = false;
    }
    if (_paletteListening) {
      kitWallpaperPalette.removeListener(_publishPalette);
      BarWallpaperStripCache.removeListener(_publishPalette);
      _paletteListening = false;
    }
    _timeTimer?.cancel();
    _timeTimer = null;
    _weatherTimer?.cancel();
    _weatherTimer = null;
    if (isMainOutput) {
      shellCalendarAgendaService.detachFromBus();
      shellRemovableStorage.detachFromBus();
    }
    _bus.clearOutput(_outName);
  }

  bool _demands(String topic) =>
      _bus.hasSubscribers(topic) || _bus.hasSubscribers('*');

  void _onDemandChanged(String topic, int count) {
    if (_disposed || !isMounted()) return;
    if (topic == '*') {
      _reconcileAllTopics();
      return;
    }
    if (topic == 'time' || topic == 'time.second') {
      if (isMainOutput) _reconcileTime();
      return;
    }
    if (topic == 'media.spectrum') {
      if (isMainOutput) _media.reconcileSpectrum();
      return;
    }
    if (topic == 'lyrics') {
      if (isMainOutput) {
        _media.reconcileMedia();
        shellLyricService.syncBusDemand();
      }
      return;
    }
    _reconcileSingleTopic(topic);
  }

  void _reconcileAllTopics() {
    _reconcileWorkspaces();
    _reconcileWindows();
    _reconcileDisplay();
    if (!isMainOutput) return;
    _media.reconcileAll();
    _system.reconcileAll();
    _activity.reconcileAll();
    _extra.reconcileAll();
    _reconcileWeather();
    _reconcileCalendar();
    shellRemovableStorage.syncBusDemand();
    _reconcilePalette();
    _reconcileTime();
  }

  void _reconcileSingleTopic(String topic) {
    switch (topic) {
      case 'workspaces':
        _reconcileWorkspaces();
      case 'windows':
        _reconcileWindows();
      case 'display':
        _reconcileDisplay();
      case 'nightlight':
        if (isMainOutput) _reconcileDisplay();
      case 'media':
        if (isMainOutput) _media.reconcileMedia();
      case 'audio':
        if (isMainOutput) _media.reconcileAudio();
      case 'privacy':
        if (isMainOutput) _media.reconcilePrivacy();
      case 'clipboard':
        if (isMainOutput) _media.reconcileClipboard();
      case 'wallpaper':
        if (isMainOutput) _media.reconcileWallpaper();
      case 'network':
        if (isMainOutput) _system.reconcileNetwork();
      case 'bluetooth':
        if (isMainOutput) _system.reconcileBluetooth();
      case 'battery':
        if (isMainOutput) _system.reconcileBattery();
      case 'power':
        if (isMainOutput) _system.reconcilePower();
      case 'tray':
        if (isMainOutput) _system.reconcileTray();
      case 'notifications':
        if (isMainOutput) _system.reconcileNotifications();
      case 'telemetry':
        if (isMainOutput) {
          _system.reconcileTelemetry();
          _extra.reconcileTopProcesses();
        }
      case 'keyboard':
        if (isMainOutput) _extra.reconcileKeyboard();
      case 'vpn':
        if (isMainOutput) _extra.reconcileVpn();
      case 'updates':
        if (isMainOutput) _extra.reconcileUpdates();
      case 'weather':
        if (isMainOutput) _reconcileWeather();
      case 'calendar':
        if (isMainOutput) _reconcileCalendar();
      case 'storage':
        if (isMainOutput) shellRemovableStorage.syncBusDemand();
      case 'palette':
        if (isMainOutput) _reconcilePalette();
      case 'timer':
        if (isMainOutput) _activity.reconcileTimer();
      case 'progress':
        if (isMainOutput) _activity.reconcileProgress();
      case 'recording':
        if (isMainOutput) _activity.reconcileRecording();
    }
  }

  void _setTopicSubs(
    String topic,
    bool active,
    List<ProviderSubscription<Object?>> Function() attach,
    void Function() publishNow,
  ) {
    final existing = _topicSubs[topic];
    if (!active) {
      if (existing != null) {
        for (final sub in existing) {
          sub.close();
        }
        _topicSubs.remove(topic);
      }
      return;
    }
    if (existing != null) return;
    _topicSubs[topic] = attach();
    scheduleMicrotask(() {
      if (!_disposed && isMounted()) publishNow();
    });
  }

  // ---------------------------------------------------------------------------
  // Monitor-Scoped: Workspaces (with appIds + live windowCount), Windows, Display
  // ---------------------------------------------------------------------------
  void _reconcileWorkspaces() {
    _setTopicSubs(
      'workspaces',
      _demands('workspaces'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.workspacesEnabled, (_, _) => _publishWorkspaces()),
        ref.listenManual(services.workspace(_monitorId), (_, _) => _publishWorkspaces()),
        ref.listenManual(services.windows(_monitorId), (_, _) => _publishWorkspaces()),
        ref.listenManual(shellControllerProvider, (_, _) => _publishWorkspaces()),
        ref.listenManual(barSettingsProvider, (_, _) => _publishWorkspaces()),
      ],
      _publishWorkspaces,
    );
  }

  void _publishWorkspaces() {
    if (_disposed || !isMounted()) return;
    final enabled = ref.read(services.workspacesEnabled);
    final ws = ref.read(services.workspace(_monitorId));
    final activeWins = ref.read(services.windows(_monitorId));
    final names =
        (ref.read(barSettingsProvider).value ?? BarSettings.defaults)
            .workspaceNames;
    final occupied = ws.occupied.toList()..sort();

    final shell = ref.read(shellControllerProvider);
    final fgId = shell.foregroundWindow?.objectId;
    final urgentSet = <int>{};
    for (final w in shell.openAppWindows) {
      if (!w.isUserApp || w.monitorId != _monitorId) continue;
      if (w.wantsAttention && (w.objectId != fgId || w.minimized)) {
        urgentSet.add(w.workspaceId);
      }
    }

    final activeAppIds = <String>[];
    final activeWinIds = <int>[];
    final seenApps = <String>{};
    for (final w in activeWins) {
      if (w.wantsAttention && !w.active) urgentSet.add(ws.active);
      activeWinIds.add(w.id);
      final id = w.appId.trim();
      if (id.isNotEmpty && seenApps.add(id)) activeAppIds.add(id);
    }
    final urgentWorkspaces = urgentSet.toList()..sort();
    _workspaceWindowIds[ws.active] = List<int>.unmodifiable(activeWinIds);
    _workspaceAppIds[ws.active] = List<String>.unmodifiable(activeAppIds);
    for (final cachedWs in _workspaceWindowIds.keys.toList()) {
      if (cachedWs != ws.active && !ws.occupied.contains(cachedWs)) {
        _workspaceWindowIds.remove(cachedWs);
        _workspaceAppIds.remove(cachedWs);
      }
    }

    final items = <Map<String, Object?>>[
      for (var id = 1; id <= ws.count; id++)
        () {
          final winIds = ws.active == id
              ? activeWinIds
              : (_workspaceWindowIds[id] ?? const <int>[]);
          final appList = ws.active == id
              ? activeAppIds
              : (_workspaceAppIds[id] ?? const <String>[]);
          final count = ws.active == id
              ? activeWins.length
              : (winIds.isNotEmpty
                    ? winIds.length
                    : (ws.occupied.contains(id) ? 1 : 0));
          return <String, Object?>{
            'id': id,
            'name': names[id] ?? '$id',
            'active': ws.active == id,
            'occupied': ws.occupied.contains(id) ||
                (ws.active == id && activeWins.isNotEmpty),
            'windowCount': count,
            'windowIds': winIds,
            'appIds': appList,
            'urgent': urgentSet.contains(id),
          };
        }(),
    ];
    _bus.publish(
      'workspaces',
      <String, Object?>{
        'enabled': enabled,
        'active': ws.active,
        'count': ws.count,
        'occupied': occupied,
        'urgentWorkspaces': urgentWorkspaces,
        'items': items,
      },
      outputName: _outName,
    );
  }

  void _reconcileWindows() {
    _setTopicSubs(
      'windows',
      _demands('windows'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.windows(_monitorId), (_, _) => _publishWindows()),
        ref.listenManual(services.applications, (_, _) => _publishWindows()),
        ref.listenManual(services.desktopVisible, (_, _) => _publishWindows()),
      ],
      _publishWindows,
    );
  }

  void _publishWindows() {
    if (_disposed || !isMounted()) return;
    final wins = ref.read(services.windows(_monitorId));
    final ws = ref.read(services.workspace(_monitorId));
    final apps = ref.read(services.applications);
    final desktopVisible = ref.read(services.desktopVisible);

    final appNames = <String, String>{};
    for (final app in apps) {
      appNames[app.appId.toLowerCase()] = app.name;
      for (final wid in app.windowAppIds) {
        appNames[wid.toLowerCase()] = app.name;
      }
    }

    String resolveAppName(ApplicationWindow w) {
      final known = appNames[w.appId.toLowerCase()];
      if (known != null && known.trim().isNotEmpty) return known.trim();
      final parts = w.appId.split('.');
      final tail = parts.isNotEmpty ? parts.last : w.appId;
      return tail.isNotEmpty ? tail : w.title;
    }

    ApplicationWindow? focused;
    for (final w in wins) {
      if (w.active) {
        focused = w;
        break;
      }
    }

    _bus.publish(
      'windows',
      <String, Object?>{
        'count': wins.length,
        'desktopVisible': desktopVisible,
        'focused': focused == null
            ? <String, Object?>{
                'id': null,
                'appId': '',
                'appName': '',
                'title': '',
                'workspaceId': ws.active,
                'minimized': false,
                'tiled': false,
              }
            : <String, Object?>{
                'id': focused.id,
                'appId': focused.appId,
                'appName': resolveAppName(focused),
                'title': focused.title,
                'workspaceId': ws.active,
                'minimized': focused.minimized,
                'tiled': focused.tiled,
              },
        'items': <Map<String, Object?>>[
          for (final w in wins)
            <String, Object?>{
              'id': w.id,
              'appId': w.appId,
              'appName': resolveAppName(w),
              'title': w.title,
              'workspaceId': ws.active,
              'active': w.active,
              'minimized': w.minimized,
              'tiled': w.tiled,
              'wantsAttention': w.wantsAttention,
            },
        ],
      },
      outputName: _outName,
    );
  }

  void _reconcileDisplay() {
    final active = _demands('display');
    final wantsNightLight = active || (isMainOutput && _demands('nightLight'));
    _setTopicSubs(
      'display',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(displayBrightnessProvider, (_, _) => _publishDisplay()),
        ref.listenManual(
          displaySoftwareDimmingProvider,
          (_, _) => _publishDisplay(),
        ),
        ref.listenManual(shellSettingsProvider, (_, _) => _publishDisplay()),
      ],
      _publishDisplay,
    );
    if (wantsNightLight && !_nightLightListening) {
      NightLight.ensureHydrated();
      NightLight.enabled.addListener(_onNightLightChanged);
      NightLight.kelvin.addListener(_onNightLightChanged);
      NightLight.gamma.addListener(_onNightLightChanged);
      NightLight.contrast.addListener(_onNightLightChanged);
      NightLight.schedule.addListener(_onNightLightChanged);
      _nightLightListening = true;
      if (isMainOutput && _demands('nightLight')) {
        scheduleMicrotask(() {
          if (!_disposed && isMounted()) _publishNightLight();
        });
      }
    } else if (!wantsNightLight && _nightLightListening) {
      NightLight.enabled.removeListener(_onNightLightChanged);
      NightLight.kelvin.removeListener(_onNightLightChanged);
      NightLight.gamma.removeListener(_onNightLightChanged);
      NightLight.contrast.removeListener(_onNightLightChanged);
      NightLight.schedule.removeListener(_onNightLightChanged);
      _nightLightListening = false;
    }
  }

  void _onNightLightChanged() {
    if (_demands('display')) _publishDisplay();
    if (isMainOutput && _demands('nightLight')) _publishNightLight();
  }

  void _publishNightLight() {
    if (_disposed || !isMounted()) return;
    _bus.publish('nightLight', NightLight.snapshotJson());
  }

  void _publishDisplay() {
    if (_disposed || !isMounted()) return;
    NightLight.ensureHydrated();
    final hwLevels = ref.read(displayBrightnessProvider).levels;
    final swLevels = ref.read(displaySoftwareDimmingProvider).levels;
    final level = hwLevels[_monitorId] ?? swLevels[_monitorId];
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    final layoutOutputs =
        ref.read(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[];
    final realOutputs = <DisplayOutput>[
      for (final o in layoutOutputs)
        if (!o.inputOnly) o,
    ];
    final activeOutput = realOutputs.where((o) => o.monitorId == _monitorId).firstOrNull;
    final outputsList = <Map<String, Object?>>[
      for (final o in realOutputs)
        <String, Object?>{
          'name': o.name,
          'monitorId': o.monitorId,
          'width': o.logicalRect.width,
          'height': o.logicalRect.height,
          'scale': o.scale,
        },
    ];
    _bus.publish(
      'display',
      <String, Object?>{
        'brightness': ((level ?? 1.0) * 100).round().clamp(0, 100),
        'brightnessAvailable': level != null,
        'nightLight': NightLight.enabled.value,
        'nightLightKelvin': NightLight.kelvin.value,
        'nightLightGamma': NightLight.gamma.value,
        'nightLightContrast': NightLight.contrast.value,
        'nightLightSchedule': NightLight.schedule.value.toJson(),
        'darkMode': dark,
        'output': <String, Object?>{
          'name': activeOutput?.name ?? _outName,
          'monitorId': _monitorId,
          if (activeOutput != null) 'width': activeOutput.logicalRect.width,
          if (activeOutput != null) 'height': activeOutput.logicalRect.height,
          if (activeOutput != null) 'scale': activeOutput.scale,
        },
        if (outputsList.isNotEmpty) 'outputs': outputsList,
      },
      outputName: _outName,
    );
  }

  // ---------------------------------------------------------------------------
  // Weather, Palette & Time (primary output)
  // ---------------------------------------------------------------------------
  void _reconcileWeather() {
    final active = _demands('weather');
    _setTopicSubs(
      'weather',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(
          shellSettingsProvider.select(
            (s) => s.localization.temperatureUnit,
          ),
          (_, unit) => shellWeatherService.setUseFahrenheit(
            unit == ShellTemperatureUnit.fahrenheit,
          ),
        ),
        ref.listenManual<AsyncValue<ShellWeatherSnapshot>>(
          weatherProvider,
          (_, next) => _syncHostWeather(next.value),
        ),
      ],
      () {
        final unit = ref.read(
          shellSettingsProvider.select((s) => s.localization.temperatureUnit),
        );
        shellWeatherService.setUseFahrenheit(
          unit == ShellTemperatureUnit.fahrenheit,
        );
        _syncHostWeather(ref.read(weatherProvider).value);
      },
    );
    if (!active) {
      _weatherTimer?.cancel();
      _weatherTimer = null;
      return;
    }
    if (_weatherTimer == null) {
      unawaited(shellWeatherService.fetch());
      _weatherTimer = Timer.periodic(
        WeatherService.defaultTtl,
        (_) => unawaited(shellWeatherService.fetch()),
      );
    }
  }

  void _syncHostWeather(ShellWeatherSnapshot? snap) {
    if (_disposed || !isMounted() || snap == null) return;
    final (cond, icon) = switch (snap.condition) {
      ShellWeatherCondition.clear => ('Clear', 'sun.max.fill'),
      ShellWeatherCondition.partlyCloudy => ('Partly Cloudy', 'cloud.sun.fill'),
      ShellWeatherCondition.cloudy => ('Cloudy', 'cloud.fill'),
      ShellWeatherCondition.fog => ('Fog', 'cloud.fog.fill'),
      ShellWeatherCondition.drizzle => ('Drizzle', 'cloud.drizzle.fill'),
      ShellWeatherCondition.rain => ('Rain', 'cloud.rain.fill'),
      ShellWeatherCondition.snow => ('Snow', 'cloud.snow.fill'),
      ShellWeatherCondition.storm => ('Thunderstorm', 'cloud.bolt.rain.fill'),
      ShellWeatherCondition.unknown => ('Cloudy', 'cloud.fill'),
    };
    shellWeatherService.updateHostFallback(
      available: snap.available,
      temperatureC: snap.temperatureC,
      condition: cond,
      iconName: icon,
      location: snap.location,
      updatedAtSec: snap.updatedAt,
    );
  }

  void _reconcileCalendar() {
    shellCalendarAgendaService.syncBusDemand();
  }

  void _reconcilePalette() {
    final active = _demands('palette');
    _setTopicSubs(
      'palette',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(shellSettingsProvider, (_, _) => _publishPalette()),
      ],
      _publishPalette,
    );
    if (active && !_paletteListening) {
      kitWallpaperPalette.addListener(_publishPalette);
      BarWallpaperStripCache.addListener(_publishPalette);
      _paletteListening = true;
    } else if (!active && _paletteListening) {
      kitWallpaperPalette.removeListener(_publishPalette);
      BarWallpaperStripCache.removeListener(_publishPalette);
      _paletteListening = false;
    }
  }

  void _publishPalette() {
    if (_disposed || !isMounted()) return;
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    final scheme =
        (dark
            ? BarWallpaperStripCache.latestHctDark
            : BarWallpaperStripCache.latestHctLight) ??
        WallpaperHctScheme.fromSeed(
          ref.read(services.accent).toARGB32(),
          dark: dark,
        );
    final hctRoles = <String, Object?>{
      for (final e in scheme.roles.entries)
        e.key: KitPaletteTokens.hexRgb(e.value),
    };
    _bus.publish('palette', <String, Object?>{
      'dark': dark,
      'sourceKey': kitWallpaperPalette.sourceKey,
      'seedHex': KitPaletteTokens.hexRgb(scheme.seedArgb),
      'hue': scheme.hue,
      'chroma': scheme.chroma,
      'hct': hctRoles,
    });
  }

  void _reconcileTime() {
    final active = _demands('time');
    _timeTimer?.cancel();
    _timeTimer = null;
    if (!active) return;

    if (_bus.needsSecondTick) {
      _timeTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _bus.notifyTimeTick(),
      );
      return;
    }
    final now = DateTime.now();
    final waitMs = (60 - now.second) * 1000 - now.millisecond;
    _timeTimer = Timer(
      Duration(milliseconds: waitMs.clamp(50, 60000)),
      () {
        if (_disposed || !_demands('time')) return;
        _bus.notifyTimeTick();
        _timeTimer = Timer.periodic(
          const Duration(minutes: 1),
          (_) => _bus.notifyTimeTick(),
        );
      },
    );
  }
}
