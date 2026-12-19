import 'dart:async';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:denial_services/tray_names.dart';
import 'package:denial_services/wifi_hotspot_probe.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Domain publisher handling `network`, `bluetooth`, `battery`, `power`,
/// `tray`, `notifications`, and `telemetry` topics on [ShellDataBus].
class ShellDataBusSystemPublisher {
  ShellDataBusSystemPublisher({
    required this.ref,
    required this.services,
    required this.isMounted,
    required this.bus,
    required this.setTopicSubs,
  });

  final WidgetRef ref;
  final ShellServices services;
  final bool Function() isMounted;
  final ShellDataBus bus;
  final void Function(
    String topic,
    bool active,
    List<ProviderSubscription<Object?>> Function() attach,
    void Function() publishNow,
  ) setTopicSubs;

  bool _disposed = false;
  bool _hotspotListening = false;

  bool _demands(String topic) =>
      bus.hasSubscribers(topic) || bus.hasSubscribers('*');

  void reconcileAll() {
    reconcileNetwork();
    reconcileBluetooth();
    reconcileBattery();
    reconcilePower();
    reconcileTray();
    reconcileNotifications();
    reconcileTelemetry();
  }

  void dispose() {
    _disposed = true;
    if (_hotspotListening) {
      wifiHotspotStore.removeListener(publishNetwork);
      _hotspotListening = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Network & Bluetooth
  // ---------------------------------------------------------------------------
  void reconcileNetwork() {
    final active = _demands('network');
    setTopicSubs(
      'network',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(networkConnectivityProvider, (_, _) => publishNetwork()),
        ref.listenManual(airplaneModeProvider, (_, _) => publishNetwork()),
      ],
      publishNetwork,
    );
    if (active && !_hotspotListening) {
      wifiHotspotStore.addListener(publishNetwork);
      _hotspotListening = true;
    } else if (!active && _hotspotListening) {
      wifiHotspotStore.removeListener(publishNetwork);
      _hotspotListening = false;
    }
  }

  void publishNetwork() {
    if (_disposed || !isMounted()) return;
    final state = ref.read(networkConnectivityProvider);
    final airplane = ref.read(airplaneModeProvider);
    final snap = state.snapshot;
    final connected = snap.connectedNetwork;
    if (snap.wirelessEnabled) {
      unawaited(wifiHotspotStore.refresh(connectedSsid: connected?.ssid));
    }
    bus.publish('network', <String, Object?>{
      'airplaneMode': airplane.enabled,
      'captivePortal':
          snap.status == NetworkConnectivityStatus.captivePortal,
      'signInUri': snap.signInUri,
      'wifi': <String, Object?>{
        'available': snap.wifiDeviceAvailable,
        'enabled': snap.wirelessEnabled,
        'scanning': state.scanning,
        'connected': connected != null,
        'ssid': connected?.ssid ?? 'Offline',
        'strength': connected?.strength ?? 0,
        'isHotspot': connected != null && wifiHotspotStore.isHotspot(connected.ssid),
        'networks': <Map<String, Object?>>[
          for (final n in snap.networks)
            <String, Object?>{
              'ssid': n.ssid,
              'strength': n.strength,
              'secured': n.security != WifiSecurity.open,
              'connected': n.connected,
              'saved': n.saved,
              'hotspot': wifiHotspotStore.isHotspot(n.ssid),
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

  void reconcileBluetooth() {
    setTopicSubs(
      'bluetooth',
      _demands('bluetooth'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(bluetoothProvider, (_, _) => publishBluetooth()),
        ref.listenManual(upowerProvider, (_, _) => publishBluetooth()),
      ],
      publishBluetooth,
    );
  }

  void publishBluetooth() {
    if (_disposed || !isMounted()) return;
    final bt = ref.read(bluetoothProvider);
    final upowerBatteries =
        ref.read(upowerProvider).snapshot?.batteries ?? const <UPowerBattery>[];
    int? peripheralBattery(String deviceName, String address) {
      final needle = deviceName.trim().toLowerCase();
      final addr = address.trim().toLowerCase();
      for (final b in upowerBatteries) {
        if (b.percentage == null) continue;
        final hay = b.displayName.toLowerCase();
        final serial = b.serial.toLowerCase();
        if ((addr.isNotEmpty && serial == addr) ||
            (needle.isNotEmpty &&
                hay.isNotEmpty &&
                (hay.contains(needle) || needle.contains(hay)))) {
          return b.percentage!.round().clamp(0, 100);
        }
      }
      return null;
    }

    final connectedNames = <String>[
      for (final d in bt.devices)
        if (d.connected) d.name,
    ];
    final summary = !bt.available
        ? 'Unavailable'
        : !bt.powered
        ? 'Off'
        : (connectedNames.isEmpty ? 'On' : connectedNames.join(', '));
    bus.publish('bluetooth', <String, Object?>{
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
            'batteryPercent':
                d.connected ? peripheralBattery(d.name, d.address) : null,
            'busy': bt.busyDevices.contains(d.objectPath),
          },
      ],
    });
  }

  // ---------------------------------------------------------------------------
  // Battery & Power
  // ---------------------------------------------------------------------------
  void reconcileBattery() {
    setTopicSubs(
      'battery',
      _demands('battery'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.battery, (_, _) => publishBattery()),
        ref.listenManual(upowerProvider, (_, _) => publishBattery()),
      ],
      publishBattery,
    );
  }

  void publishBattery() {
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
    bus.publish('battery', <String, Object?>{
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

  void reconcilePower() {
    setTopicSubs(
      'power',
      _demands('power'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(desktopPowerModesProvider, (_, _) => publishPower()),
        ref.listenManual(caffeineProvider, (_, _) => publishPower()),
      ],
      publishPower,
    );
  }

  void publishPower() {
    if (_disposed || !isMounted()) return;
    final power = ref.read(desktopPowerModesProvider);
    final caf = ref.read(caffeineProvider);
    bus.publish('power', <String, Object?>{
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

  // ---------------------------------------------------------------------------
  // System Tray & Notifications
  // ---------------------------------------------------------------------------
  void reconcileTray() {
    setTopicSubs(
      'tray',
      _demands('tray'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.trayVisible, (_, _) => publishTray()),
        ref.listenManual(systemTrayProvider, (_, _) => publishTray()),
      ],
      publishTray,
    );
  }

  void publishTray() {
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
    bus.publish('tray', <String, Object?>{
      'visible': visible,
      'count': items.length,
      'attentionCount': attention,
      'items': list,
    });
  }

  void reconcileNotifications() {
    setTopicSubs(
      'notifications',
      _demands('notifications'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(
          desktopNotificationsProvider,
          (_, _) => publishNotifications(),
        ),
      ],
      publishNotifications,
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

  void publishNotifications() {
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
    bus.publish('notifications', <String, Object?>{
      'unread': state.unreadCount,
      'dnd': state.doNotDisturb,
      'totalCount': state.history.length,
      'banners': banners,
      'groups': groups,
    });
  }

  // ---------------------------------------------------------------------------
  // Telemetry (Zero-Idle)
  // ---------------------------------------------------------------------------
  void reconcileTelemetry() {
    setTopicSubs(
      'telemetry',
      _demands('telemetry'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(systemTelemetryProvider, (_, _) => publishTelemetry()),
        ref.listenManual(services.gpus, (_, _) => publishTelemetry()),
      ],
      publishTelemetry,
    );
  }

  static String _formatBytesRate(double bytesPerSec) {
    final kib = bytesPerSec / 1024.0;
    if (kib >= 1024.0) return '${(kib / 1024.0).toStringAsFixed(1)} MB/s';
    return '${kib.round()} KB/s';
  }

  void publishTelemetry() {
    if (_disposed || !isMounted()) return;
    final sys = ref.read(systemTelemetryProvider);
    final gpus = ref.read(services.gpus);
    final rootDisk = sys.rootDisk;
    final primaryNet = sys.primaryNetwork?.interfaceName ?? '';
    final existingTop = bus.readTopic('telemetry')['topProcesses'];

    bus.publish('telemetry', <String, Object?>{
      if (existingTop != null) 'topProcesses': existingTop,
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
}
