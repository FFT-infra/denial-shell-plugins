import 'dart:async';

import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_services/audio_spectrum_feed.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/kit_device_usage.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:denial_services/tray_names.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_wallpaper_strip.dart';

/// Topic-driven Zero-Idle bridge publishing all 10 first-class Denial Shell
/// domains into Layer-2 [shellDataBus].
///
/// One instance attaches per display output:
/// - Every output handles its own monitor-scoped topics (`workspaces`,
///   `windows`, `display`).
/// - Only the primary output (`isMainOutput == true`) handles global topics
///   (`media`, `lyrics`, `audio`, `privacy`, `network`, `bluetooth`, `battery`,
///   `power`, `tray`, `notifications`, `telemetry`, `weather`, `palette`, `time`).
///
/// Strict Zero-Idle: no Riverpod subscription, subprocess probe, FFT capture,
/// or timer runs for any topic whose subscriber count on [shellDataBus] is 0.
class ShellDataBusBridge {
  ShellDataBusBridge({
    required this.ref,
    required this.services,
    required this.output,
    required this.isMainOutput,
    required this.isMounted,
    ShellDataBus? bus,
  }) : _bus = bus ?? shellDataBus;

  final WidgetRef ref;
  final ShellServices services;
  final DisplayOutput output;
  final bool isMainOutput;
  final bool Function() isMounted;
  final ShellDataBus _bus;

  final Map<String, List<ProviderSubscription<Object?>>> _topicSubs =
      <String, List<ProviderSubscription<Object?>>>{};
  final Object _spectrumToken = Object();

  bool _started = false;
  bool _disposed = false;
  bool _nightLightListening = false;
  bool _paletteListening = false;
  bool _spectrumListening = false;
  Timer? _privacyTimer;
  Timer? _timeTimer;
  Timer? _weatherTimer;

  String get _outName => output.name;
  int get _monitorId => output.monitorId;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (isMainOutput) {
      _bus.setDefaultOutputName(_outName);
    }
    _bus.addTopicDemandListener(_onDemandChanged);
    _reconcileAllTopics();
  }

  /// Synchronizes snapshot data on demand (e.g. for IPC `bus <topic>` queries)
  /// without keeping background subscriptions open.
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
      case 'media':
        if (isMainOutput) _publishMedia();
      case 'lyrics':
        if (isMainOutput) _syncLyricsFromMedia();
      case 'audio':
        if (isMainOutput) _publishAudio();
      case 'privacy':
        if (isMainOutput) unawaited(_probePrivacy());
      case 'network':
        if (isMainOutput) _publishNetwork();
      case 'bluetooth':
        if (isMainOutput) _publishBluetooth();
      case 'battery':
        if (isMainOutput) _publishBattery();
      case 'power':
        if (isMainOutput) _publishPower();
      case 'tray':
        if (isMainOutput) _publishTray();
      case 'notifications':
        if (isMainOutput) _publishNotifications();
      case 'telemetry':
        if (isMainOutput) _publishTelemetry();
      case 'weather':
        if (isMainOutput) unawaited(shellWeatherService.fetch());
      case 'palette':
        if (isMainOutput) _publishPalette();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _bus.removeTopicDemandListener(_onDemandChanged);
    for (final subs in _topicSubs.values) {
      for (final sub in subs) {
        sub.close();
      }
    }
    _topicSubs.clear();
    if (_nightLightListening) {
      NightLight.enabled.removeListener(_onNightLightChanged);
      _nightLightListening = false;
    }
    if (_paletteListening) {
      kitWallpaperPalette.removeListener(_publishPalette);
      BarWallpaperStripCache.removeListener(_publishPalette);
      _paletteListening = false;
    }
    if (_spectrumListening) {
      AudioSpectrumFeed.instance.removeListener(_onSpectrumChanged);
      AudioSpectrumFeed.instance.release(_spectrumToken);
      _spectrumListening = false;
    }
    _privacyTimer?.cancel();
    _privacyTimer = null;
    _timeTimer?.cancel();
    _timeTimer = null;
    _weatherTimer?.cancel();
    _weatherTimer = null;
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
      if (isMainOutput) _reconcileSpectrum();
      return;
    }
    if (topic == 'lyrics') {
      if (isMainOutput) {
        _reconcileMedia();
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
    _reconcileMedia();
    _reconcileSpectrum();
    _reconcileAudio();
    _reconcilePrivacy();
    _reconcileNetwork();
    _reconcileBluetooth();
    _reconcileBattery();
    _reconcilePower();
    _reconcileTray();
    _reconcileNotifications();
    _reconcileTelemetry();
    _reconcileWeather();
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
      case 'media':
        if (isMainOutput) _reconcileMedia();
      case 'audio':
        if (isMainOutput) _reconcileAudio();
      case 'privacy':
        if (isMainOutput) _reconcilePrivacy();
      case 'network':
        if (isMainOutput) _reconcileNetwork();
      case 'bluetooth':
        if (isMainOutput) _reconcileBluetooth();
      case 'battery':
        if (isMainOutput) _reconcileBattery();
      case 'power':
        if (isMainOutput) _reconcilePower();
      case 'tray':
        if (isMainOutput) _reconcileTray();
      case 'notifications':
        if (isMainOutput) _reconcileNotifications();
      case 'telemetry':
        if (isMainOutput) _reconcileTelemetry();
      case 'weather':
        if (isMainOutput) _reconcileWeather();
      case 'palette':
        if (isMainOutput) _reconcilePalette();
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
  // 3.1 Workspaces (monitor-scoped)
  // ---------------------------------------------------------------------------
  void _reconcileWorkspaces() {
    _setTopicSubs(
      'workspaces',
      _demands('workspaces'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.workspacesEnabled, (_, _) => _publishWorkspaces()),
        ref.listenManual(services.workspace(_monitorId), (_, _) => _publishWorkspaces()),
        ref.listenManual(barSettingsProvider, (_, _) => _publishWorkspaces()),
      ],
      _publishWorkspaces,
    );
  }

  void _publishWorkspaces() {
    if (_disposed || !isMounted()) return;
    final enabled = ref.read(services.workspacesEnabled);
    final ws = ref.read(services.workspace(_monitorId));
    final names =
        (ref.read(barSettingsProvider).value ?? BarSettings.defaults)
            .workspaceNames;
    final occupied = ws.occupied.toList()..sort();
    final items = <Map<String, Object?>>[
      for (var id = 1; id <= ws.count; id++)
        <String, Object?>{
          'id': id,
          'name': names[id] ?? '$id',
          'active': ws.active == id,
          'occupied': ws.occupied.contains(id),
          'windowCount': ws.occupied.contains(id) ? 1 : 0,
          'urgent': false,
        },
    ];
    _bus.publish(
      'workspaces',
      <String, Object?>{
        'enabled': enabled,
        'active': ws.active,
        'count': ws.count,
        'occupied': occupied,
        'items': items,
      },
      outputName: _outName,
    );
  }

  // ---------------------------------------------------------------------------
  // 3.2 Windows (monitor-scoped)
  // ---------------------------------------------------------------------------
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
      final key = w.appId.toLowerCase();
      final known = appNames[key];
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

    final items = <Map<String, Object?>>[
      for (final w in wins)
        <String, Object?>{
          'id': w.id,
          'appId': w.appId,
          'appName': resolveAppName(w),
          'title': w.title,
          'active': w.active,
          'minimized': w.minimized,
          'tiled': w.tiled,
          'wantsAttention': w.wantsAttention,
        },
    ];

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
                'minimized': false,
                'tiled': false,
              }
            : <String, Object?>{
                'id': focused.id,
                'appId': focused.appId,
                'appName': resolveAppName(focused),
                'title': focused.title,
                'minimized': focused.minimized,
                'tiled': focused.tiled,
              },
        'items': items,
      },
      outputName: _outName,
    );
  }

  // ---------------------------------------------------------------------------
  // 3.3 Media & Lyrics (global)
  // ---------------------------------------------------------------------------
  void _reconcileMedia() {
    final active = _demands('media') || _demands('lyrics');
    _setTopicSubs(
      'media',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.media, (_, _) => _publishMedia()),
        ref.listenManual(services.mediaPlayers, (_, _) => _publishMedia()),
      ],
      _publishMedia,
    );
    if (!active) {
      shellLyricService.follow(null);
      _reconcileSpectrum();
    }
  }

  void _syncLyricsFromMedia() {
    if (_disposed || !isMounted()) return;
    final media = ref.read(services.media).value;
    if (media == null || !media.available) {
      shellLyricService.follow(null);
      return;
    }
    shellLyricService.follow(
      LyricTrackDescriptor(
        serviceName: media.serviceName,
        title: media.title,
        artist: media.artistLabel,
        album: media.album,
        length: media.length,
        playing: media.playing,
        positionAt: media.positionAt,
      ),
    );
  }

  void _publishMedia() {
    if (_disposed || !isMounted()) return;
    final media = ref.read(services.media).value;
    final players =
        ref.read(services.mediaPlayers).value ?? const <MprisPlaybackState>[];

    if (_demands('lyrics')) {
      _syncLyricsFromMedia();
    }
    _reconcileSpectrum();

    final now = DateTime.now();
    final lenMs = media?.length.inMilliseconds ?? 0;
    final posMs = media != null ? media.positionAt(now).inMilliseconds : 0;
    final progress = lenMs > 0
        ? ((posMs / lenMs) * 100).round().clamp(0, 100)
        : 0;
    final remMs = lenMs > posMs ? lenMs - posMs : 0;

    Map<String, Object?> encodePlayer(MprisPlaybackState p) {
      final pLen = p.length.inMilliseconds;
      final pPos = p.positionAt(now).inMilliseconds;
      return <String, Object?>{
        'available': p.available,
        'playing': p.playing,
        'status': p.status.name,
        'serviceName': p.serviceName,
        'identity': p.identity,
        'desktopEntry': p.desktopEntry,
        'title': p.title,
        'artist': p.artistLabel,
        'album': p.album,
        'artUrl': p.artUrl,
        'positionMs': pPos,
        'lengthMs': pLen,
        'progress': pLen > 0 ? ((pPos / pLen) * 100).round().clamp(0, 100) : 0,
        'canNext': p.canGoNext,
        'canPrev': p.canGoPrevious,
        'canSeek': p.seekable,
        'canRaise': p.canRaise,
      };
    }

    _bus.publish('media', <String, Object?>{
      'available': media?.available ?? false,
      'playing': media?.playing ?? false,
      'status': media?.status.name ?? 'stopped',
      'serviceName': media?.serviceName ?? '',
      'identity': media?.identity ?? '',
      'desktopEntry': media?.desktopEntry ?? '',
      'title': media?.title ?? '',
      'artist': media?.artistLabel ?? '',
      'album': media?.album ?? '',
      'artUrl': media?.artUrl ?? '',
      'positionMs': posMs,
      'lengthMs': lenMs,
      'progress': progress,
      'elapsedLabel': _formatMmSs(posMs),
      'remainingLabel': lenMs > 0 ? '-${_formatMmSs(remMs)}' : '-0:00',
      'canNext': media?.canGoNext ?? false,
      'canPrev': media?.canGoPrevious ?? false,
      'canSeek': media?.seekable ?? false,
      'canRaise': media?.canRaise ?? false,
      'players': <Map<String, Object?>>[for (final p in players) encodePlayer(p)],
      if (_spectrumListening) 'spectrum': AudioSpectrumFeed.instance.bands,
    });
  }

  void _reconcileSpectrum() {
    final wants = _bus.hasSubscribers('media.spectrum');
    final playing =
        wants &&
        isMounted() &&
        (ref.read(services.media).value?.playing ?? false);
    if (wants && !_spectrumListening) {
      _spectrumListening = true;
      AudioSpectrumFeed.instance.addListener(_onSpectrumChanged);
    } else if (!wants && _spectrumListening) {
      _spectrumListening = false;
      AudioSpectrumFeed.instance.removeListener(_onSpectrumChanged);
      AudioSpectrumFeed.instance.release(_spectrumToken);
      return;
    }
    if (_spectrumListening) {
      AudioSpectrumFeed.instance.setDemand(_spectrumToken, active: playing);
    }
  }

  void _onSpectrumChanged() {
    if (_disposed || !_spectrumListening) return;
    _bus.publishPath('media.spectrum', AudioSpectrumFeed.instance.bands);
  }

  static String _formatMmSs(int ms) {
    final sec = (ms < 0 ? 0 : ms) ~/ 1000;
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ---------------------------------------------------------------------------
  // 3.4 Audio & Privacy (global)
  // ---------------------------------------------------------------------------
  void _reconcileAudio() {
    _setTopicSubs(
      'audio',
      _demands('audio'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.volumeAvailable, (_, _) => _publishAudio()),
        ref.listenManual(services.volume, (_, _) => _publishAudio()),
        ref.listenManual(services.muted, (_, _) => _publishAudio()),
        ref.listenManual(audioDevicesProvider, (_, _) => _publishAudio()),
        ref.listenManual(appAudioProvider, (_, _) => _publishAudio()),
        ref.listenManual(microphonesProvider, (_, _) => _publishAudio()),
      ],
      _publishAudio,
    );
  }

  static String _audioIconKind(AudioOutputDevice d) {
    final lower = '${d.name} ${d.description}'.toLowerCase();
    if (lower.contains('bluez') || lower.contains('bluetooth')) {
      return 'bluetooth';
    }
    if (lower.contains('headphone') ||
        lower.contains('headset') ||
        lower.contains('ear')) {
      return 'headphones';
    }
    if (lower.contains('hdmi') || lower.contains('displayport')) return 'hdmi';
    return 'speaker';
  }

  void _publishAudio() {
    if (_disposed || !isMounted()) return;
    final avail = ref.read(services.volumeAvailable);
    final vol = (ref.read(services.volume) * 100).round().clamp(0, 100);
    final muted = ref.read(services.muted);
    final devState = ref.read(audioDevicesProvider);
    final appState = ref.read(appAudioProvider);
    final mic = ref.read(microphonesProvider);

    final byId = <int, String>{
      for (final d in devState.devices) d.id: d.name,
    };
    final activeOut = devState.activeDevice;
    AudioDevice? activeIn;
    if (mic != null) {
      for (final d in mic.devices) {
        if (d.active) {
          activeIn = d;
          break;
        }
      }
    }

    _bus.publish('audio', <String, Object?>{
      'available': avail,
      'volume': vol,
      'muted': muted,
      'activeOutput': activeOut == null
          ? null
          : <String, Object?>{
              'id': activeOut.id,
              'name': activeOut.name,
              'description': activeOut.description,
              'iconKind': _audioIconKind(activeOut),
            },
      'outputs': <Map<String, Object?>>[
        for (final d in devState.devices)
          <String, Object?>{
            'id': d.id,
            'name': d.name,
            'description': d.description,
            'active': d.active,
            'available': d.available,
            'iconKind': _audioIconKind(d),
          },
      ],
      'apps': <Map<String, Object?>>[
        for (final s in appState.streams)
          <String, Object?>{
            'id': s.id,
            'name': s.name,
            'appId': s.appId,
            'volume': (s.level * 100).round().clamp(0, 100),
            'muted': s.muted,
            'outputName': byId[s.deviceId] ?? '',
          },
      ],
      'mic': <String, Object?>{
        'available': mic != null && mic.devices.isNotEmpty,
        'volume': mic == null ? 0 : (mic.level * 100).round().clamp(0, 100),
        'muted': mic?.muted ?? false,
        'activeInput': activeIn == null
            ? null
            : <String, Object?>{
                'id': activeIn.id,
                'name': activeIn.name,
                'description': activeIn.description,
              },
        'inputs': <Map<String, Object?>>[
          if (mic != null)
            for (final d in mic.devices)
              <String, Object?>{
                'id': d.id,
                'name': d.name,
                'description': d.description,
                'active': d.active,
                'available': d.available,
              },
        ],
      },
    });
  }

  void _reconcilePrivacy() {
    final active = _demands('privacy');
    _setTopicSubs(
      'privacy',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(microphonesProvider, (_, _) => unawaited(_probePrivacy())),
        ref.listenManual(screenRecordingProvider, (_, _) => unawaited(_probePrivacy())),
      ],
      () => unawaited(_probePrivacy()),
    );
    if (active && _privacyTimer == null) {
      _privacyTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => unawaited(_probePrivacy()),
      );
    } else if (!active && _privacyTimer != null) {
      _privacyTimer?.cancel();
      _privacyTimer = null;
    }
  }

  Future<void> _probePrivacy() async {
    if (_disposed || !isMounted()) return;
    final uses = await KitDeviceUsage.probe();
    if (_disposed || !isMounted()) return;
    final mic = ref.read(microphonesProvider);
    final rec = ref.read(screenRecordingProvider);

    final micUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.microphone)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
      if (mic != null)
        for (final r in mic.recordings)
          if (!uses.any((u) => u.kind == KitDeviceUseKind.microphone && u.name == r.name))
            <String, Object?>{'pid': 0, 'appId': r.appId, 'name': r.name},
    ];
    final camUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.camera)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
    ];
    final screenUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.systemAudio)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
      if (rec.recording)
        const <String, Object?>{
          'pid': 0,
          'appId': 'org.denial.ScreenRecorder',
          'name': 'Screen Recording',
        },
    ];

    _bus.publish('privacy', <String, Object?>{
      'micActive': micUsers.isNotEmpty,
      'cameraActive': camUsers.isNotEmpty,
      'screenCaptureActive': screenUsers.isNotEmpty || rec.recording,
      'micUsers': micUsers,
      'cameraUsers': camUsers,
      'screenCaptureUsers': screenUsers,
    });
  }

  // ---------------------------------------------------------------------------
  // 3.5 Network, Bluetooth, Battery, Power, Display
  // ---------------------------------------------------------------------------
  void _reconcileNetwork() {
    _setTopicSubs(
      'network',
      _demands('network'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(networkConnectivityProvider, (_, _) => _publishNetwork()),
      ],
      _publishNetwork,
    );
  }

  void _publishNetwork() {
    if (_disposed || !isMounted()) return;
    final state = ref.read(networkConnectivityProvider);
    final snap = state.snapshot;
    final connected = snap.connectedNetwork;
    _bus.publish('network', <String, Object?>{
      'wifi': <String, Object?>{
        'available': snap.wifiDeviceAvailable,
        'enabled': snap.wirelessEnabled,
        'scanning': state.scanning,
        'connected': connected != null,
        'ssid': connected?.ssid ?? 'Offline',
        'strength': connected?.strength ?? 0,
        'isHotspot': false,
        'networks': <Map<String, Object?>>[
          for (final n in snap.networks)
            <String, Object?>{
              'ssid': n.ssid,
              'strength': n.strength,
              'secured': n.security != WifiSecurity.open,
              'connected': n.connected,
              'saved': n.saved,
              'hotspot': false,
              'busy': state.busyNetworks.contains(n.identity),
            },
        ],
      },
      'ethernet': <String, Object?>{
        'connected':
            snap.status == NetworkConnectivityStatus.online &&
            connected == null,
      },
    });
  }

  void _reconcileBluetooth() {
    _setTopicSubs(
      'bluetooth',
      _demands('bluetooth'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(bluetoothProvider, (_, _) => _publishBluetooth()),
      ],
      _publishBluetooth,
    );
  }

  void _publishBluetooth() {
    if (_disposed || !isMounted()) return;
    final bt = ref.read(bluetoothProvider);
    final connectedNames = <String>[
      for (final d in bt.devices)
        if (d.connected) d.name,
    ];
    final summary = !bt.available
        ? 'Unavailable'
        : !bt.powered
        ? 'Off'
        : (connectedNames.isEmpty ? 'On' : connectedNames.join(', '));
    _bus.publish('bluetooth', <String, Object?>{
      'available': bt.available,
      'powered': bt.powered,
      'discovering': bt.discovering,
      'summary': summary,
      'connectedCount': connectedNames.length,
      'devices': <Map<String, Object?>>[
        for (final d in bt.devices)
          <String, Object?>{
            'address': d.address,
            'name': d.name,
            'icon': d.icon,
            'connected': d.connected,
            'paired': d.paired,
            'batteryPercent': null,
            'busy': bt.busyDevices.contains(d.objectPath),
          },
      ],
    });
  }

  void _reconcileBattery() {
    _setTopicSubs(
      'battery',
      _demands('battery'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.battery, (_, _) => _publishBattery()),
        ref.listenManual(upowerProvider, (_, _) => _publishBattery()),
      ],
      _publishBattery,
    );
  }

  void _publishBattery() {
    if (_disposed || !isMounted()) return;
    final bat = ref.read(services.battery);
    final upower = ref.read(upowerProvider).snapshot;
    final primary =
        (upower != null && upower.batteries.isNotEmpty)
            ? upower.batteries.first
            : null;
    final onAc = upower != null ? !upower.onBattery : bat.charging;
    final cap = bat.capacity;
    final status = bat.held
        ? 'Held'
        : bat.charging
        ? 'Charging'
        : (cap != null && cap >= 99 && onAc)
        ? 'Full'
        : 'Discharging';
    final rem = bat.charging ? primary?.timeToFull : primary?.timeToEmpty;
    _bus.publish('battery', <String, Object?>{
      'present': cap != null || primary != null,
      'percent': cap ?? primary?.percentage?.round() ?? 100,
      'charging': bat.charging,
      'held': bat.held,
      'onAc': onAc,
      'status': status,
      'powerWatts': primary?.energyRate,
      'healthPercent': primary?.healthPercentage?.round(),
      'timeRemainingSec': rem?.inSeconds,
    });
  }

  void _reconcilePower() {
    _setTopicSubs(
      'power',
      _demands('power'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(desktopPowerModesProvider, (_, _) => _publishPower()),
        ref.listenManual(caffeineProvider, (_, _) => _publishPower()),
      ],
      _publishPower,
    );
  }

  void _publishPower() {
    if (_disposed || !isMounted()) return;
    final power = ref.read(desktopPowerModesProvider);
    final caf = ref.read(caffeineProvider);
    _bus.publish('power', <String, Object?>{
      'systemAvailable': power.systemAvailable,
      'gpuAvailable': power.gpuAvailable,
      'pboAvailable': power.pboAvailable,
      'profile': power.systemProfile,
      'gpuPreset': power.gpuPerformancePreset,
      'pboProfile': power.pboProfile,
      'caffeineActive': caf.active,
      'caffeineRemainingSec': caf.remaining?.inSeconds,
    });
  }

  void _reconcileDisplay() {
    final active = _demands('display');
    _setTopicSubs(
      'display',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(displayBrightnessProvider, (_, _) => _publishDisplay()),
        ref.listenManual(shellSettingsProvider, (_, _) => _publishDisplay()),
      ],
      _publishDisplay,
    );
    if (active && !_nightLightListening) {
      NightLight.enabled.addListener(_onNightLightChanged);
      _nightLightListening = true;
    } else if (!active && _nightLightListening) {
      NightLight.enabled.removeListener(_onNightLightChanged);
      _nightLightListening = false;
    }
  }

  void _onNightLightChanged() => _publishDisplay();

  void _publishDisplay() {
    if (_disposed || !isMounted()) return;
    final levels = ref.read(displayBrightnessProvider).levels;
    final level = levels[_monitorId];
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    _bus.publish(
      'display',
      <String, Object?>{
        'brightness': ((level ?? 1.0) * 100).round().clamp(0, 100),
        'brightnessAvailable': level != null,
        'nightLight': NightLight.enabled.value,
        'darkMode': dark,
      },
      outputName: _outName,
    );
  }

  // ---------------------------------------------------------------------------
  // 3.6 System Tray (global)
  // ---------------------------------------------------------------------------
  void _reconcileTray() {
    _setTopicSubs(
      'tray',
      _demands('tray'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.trayVisible, (_, _) => _publishTray()),
        ref.listenManual(systemTrayProvider, (_, _) => _publishTray()),
      ],
      _publishTray,
    );
  }

  void _publishTray() {
    if (_disposed || !isMounted()) return;
    final visible = ref.read(services.trayVisible);
    final items = ref.read(systemTrayProvider);
    var attention = 0;
    final list = <Map<String, Object?>>[];
    for (final item in items) {
      if (item.status == SystemTrayStatus.needsAttention) attention++;
      final identity = trayNames.of(item.id);
      list.add(<String, Object?>{
        'id': item.id,
        'key': identity.key,
        'title': item.title.isNotEmpty ? item.title : identity.title,
        'source': item.source.name,
        'status': item.status.name,
        'iconName': item.iconName,
        'menuAvailable': item.menuAvailable,
        'primaryOpensMenu': item.primaryOpensMenu,
        'tier': 'shown',
      });
    }
    _bus.publish('tray', <String, Object?>{
      'visible': visible,
      'count': items.length,
      'attentionCount': attention,
      'items': list,
    });
  }

  // ---------------------------------------------------------------------------
  // 3.7 Notifications (global)
  // ---------------------------------------------------------------------------
  void _reconcileNotifications() {
    _setTopicSubs(
      'notifications',
      _demands('notifications'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(
          desktopNotificationsProvider,
          (_, _) => _publishNotifications(),
        ),
      ],
      _publishNotifications,
    );
  }

  static Map<String, Object?> _encodeNotification(
    DesktopNotification n, {
    required bool unread,
  }) => <String, Object?>{
    'id': n.id,
    'appName': n.appName,
    'appIcon': n.appIcon,
    'desktopEntry': n.desktopEntry,
    'summary': n.summary,
    'body': n.body,
    'urgency': n.urgency.name,
    'category': n.category,
    'timeMs': n.timeMs,
    'unread': unread,
    'clearable': n.clearable,
    'resident': n.resident,
    'hasProgress': n.hasProgress,
    'progress': n.progress,
    'opensApp': n.desktopEntry.isNotEmpty,
    'actions': <Map<String, Object?>>[
      for (final a in n.actions)
        <String, Object?>{'key': a.key, 'label': a.label},
    ],
    'messages': <Map<String, Object?>>[
      for (final m in n.messages)
        <String, Object?>{'sender': m.sender, 'text': m.text},
    ],
  };

  void _publishNotifications() {
    if (_disposed || !isMounted()) return;
    final state = ref.read(desktopNotificationsProvider);
    final banners = <Map<String, Object?>>[
      for (final b in state.bannerNotifications)
        _encodeNotification(b, unread: true),
    ];
    final groups = <Map<String, Object?>>[
      for (final g in state.groups)
        <String, Object?>{
          'key': g.key,
          'appName': g.newest.notification.appName,
          'count': g.members.length,
          'stacked': g.stacked,
          'unread': g.unread,
          'clearable': g.clearable,
          'summary': g.summary == null
              ? null
              : _encodeNotification(
                  g.summary!.notification,
                  unread: g.summary!.unread,
                ),
          'members': <Map<String, Object?>>[
            for (final rec in g.members)
              _encodeNotification(rec.notification, unread: rec.unread),
          ],
        },
    ];
    _bus.publish('notifications', <String, Object?>{
      'unread': state.unreadCount,
      'dnd': state.doNotDisturb,
      'totalCount': state.history.length,
      'banners': banners,
      'groups': groups,
    });
  }

  // ---------------------------------------------------------------------------
  // 3.8 Telemetry (global, Zero-Idle on subscriber count)
  // ---------------------------------------------------------------------------
  void _reconcileTelemetry() {
    _setTopicSubs(
      'telemetry',
      _demands('telemetry'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(systemTelemetryProvider, (_, _) => _publishTelemetry()),
        ref.listenManual(services.gpus, (_, _) => _publishTelemetry()),
      ],
      _publishTelemetry,
    );
  }

  static String _formatBytesRate(double bytesPerSec) {
    final kib = bytesPerSec / 1024.0;
    if (kib >= 1024.0) return '${(kib / 1024.0).toStringAsFixed(1)} MB/s';
    return '${kib.round()} KB/s';
  }

  void _publishTelemetry() {
    if (_disposed || !isMounted()) return;
    final sys = ref.read(systemTelemetryProvider);
    final gpus = ref.read(services.gpus);
    final rootDisk = sys.rootDisk;
    final primaryNet = sys.primaryNetwork?.interfaceName ?? '';

    _bus.publish('telemetry', <String, Object?>{
      'cpu': <String, Object?>{
        'percent': ((sys.cpuUsage ?? 0) * 100).round().clamp(0, 100),
        'history': <double>[
          for (final s in sys.cpuHistory) (s * 100).clamp(0.0, 100.0),
        ],
        'tempC': sys.temperatureC,
        'tempSource': sys.thermal?.source ?? '',
      },
      'gpus': <Map<String, Object?>>[
        for (final g in gpus)
          <String, Object?>{
            'id': g.id,
            'label': g.label,
            'percent': ((g.series.current ?? 0) * 100).round().clamp(0, 100),
            'history': <double>[
              for (final s in g.series.history) (s * 100).clamp(0.0, 100.0),
            ],
            'tempC': g.series.temperatureC,
          },
      ],
      'memory': <String, Object?>{
        'ramPercent': (sys.memory.ramUsageRatio * 100).round().clamp(0, 100),
        'ramUsedGiB': sys.memory.ramUsedGiB,
        'ramTotalGiB': sys.memory.ramTotalGiB,
        'swapPercent': (sys.memory.swapUsageRatio * 100).round().clamp(0, 100),
        'hasSwap': sys.memory.hasSwap,
      },
      'network': <String, Object?>{
        'rxBytesPerSec': sys.totalRxBytesPerSec,
        'txBytesPerSec': sys.totalTxBytesPerSec,
        'rxLabel': _formatBytesRate(sys.totalRxBytesPerSec),
        'txLabel': _formatBytesRate(sys.totalTxBytesPerSec),
        'rxHistory': sys.totalRxHistory,
        'txHistory': sys.totalTxHistory,
        'primaryInterface': primaryNet,
      },
      'disks': <Map<String, Object?>>[
        for (final d in sys.disks)
          <String, Object?>{
            'mountPoint': d.mountPoint,
            'filesystem': d.filesystem,
            'usedPercent': d.usedPercent,
            'usedBytes': d.usedBytes,
            'totalBytes': d.totalBytes,
          },
      ],
      'rootDisk': <String, Object?>{
        'usedPercent': rootDisk?.usedPercent ?? 0,
      },
    });
  }

  // ---------------------------------------------------------------------------
  // 3.9 Weather (global, Zero-Idle + 30-min TTL)
  // ---------------------------------------------------------------------------
  void _reconcileWeather() {
    final active = _demands('weather');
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

  // ---------------------------------------------------------------------------
  // 3.10 Palette (global 26-role HCT + per-output strips via BarWallpaperStripCache)
  // ---------------------------------------------------------------------------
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

  // ---------------------------------------------------------------------------
  // 3.11 Time (Zero-Idle; 1-minute aligned unless second/hhmmss demanded)
  // ---------------------------------------------------------------------------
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
