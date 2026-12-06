import 'dart:async';

import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/linux_shell_services.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Demand-gated Stage 4C publisher for `keyboard`, `vpn`, `updates`, and
/// `telemetry.topProcesses` on [ShellDataBus].
class ShellDataBusExtraPublisher {
  ShellDataBusExtraPublisher({
    required this.ref,
    required this.isMounted,
    required this.bus,
    required this.setTopicSubs,
  });

  final WidgetRef ref;
  final bool Function() isMounted;
  final ShellDataBus bus;
  final void Function(
    String topic,
    bool active,
    List<ProviderSubscription<Object?>> Function() attach,
    void Function() publishNow,
  ) setTopicSubs;

  bool _disposed = false;
  Timer? _keyboardTimer;
  Timer? _vpnTimer;

  bool _demands(String topic) =>
      bus.hasSubscribers(topic) || bus.hasSubscribers('*');

  void reconcileAll() {
    reconcileKeyboard();
    reconcileVpn();
    reconcileUpdates();
    reconcileTopProcesses();
  }

  void dispose() {
    _disposed = true;
    _keyboardTimer?.cancel();
    _keyboardTimer = null;
    _vpnTimer?.cancel();
    _vpnTimer = null;
  }

  void reconcileKeyboard() {
    final active = _demands('keyboard');
    setTopicSubs(
      'keyboard',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(
          keyboardConfigurationProvider,
          (_, _) => publishKeyboard(),
        ),
      ],
      publishKeyboard,
    );
    if (active && _keyboardTimer == null) {
      _keyboardTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => publishKeyboard(),
      );
    } else if (!active && _keyboardTimer != null) {
      _keyboardTimer?.cancel();
      _keyboardTimer = null;
    }
  }

  void publishKeyboard() {
    if (_disposed || !isMounted()) return;
    unawaited(_publishKeyboardAsync());
  }

  Future<void> _publishKeyboardAsync() async {
    if (_disposed || !isMounted()) return;
    final cfg = ref.read(keyboardConfigurationProvider).configuration;
    final ime = await probeKeyboardIme();
    if (_disposed || !isMounted()) return;
    final layouts = cfg?.layouts ?? const [];
    final idx = cfg?.activeLayout ?? 0;
    final cur = idx >= 0 && idx < layouts.length ? layouts[idx] : null;
    bus.publish('keyboard', <String, Object?>{
      'layout': cur?.layout ?? 'us',
      'variant': cur?.variant ?? '',
      'layoutLabel': cur?.label ?? 'English (US)',
      'activeIndex': idx,
      'layouts': <Map<String, Object?>>[
        for (final l in layouts)
          <String, Object?>{
            'layout': l.layout,
            'variant': l.variant,
            'label': l.label,
          },
      ],
      'fcitxAvailable': ime.fcitxAvailable,
      'imActive': ime.imActive,
      'imName': ime.imName,
      'capsLock': ime.capsLock,
      'numLock': ime.numLock,
    });
  }

  void reconcileVpn() {
    final active = _demands('vpn');
    if (active && _vpnTimer == null) {
      publishVpn();
      _vpnTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => publishVpn(),
      );
    } else if (!active && _vpnTimer != null) {
      _vpnTimer?.cancel();
      _vpnTimer = null;
    }
  }

  void publishVpn() {
    if (_disposed || !isMounted()) return;
    unawaited(_publishVpnAsync());
  }

  Future<void> _publishVpnAsync() async {
    final snap = await probeVpnStatus();
    if (_disposed || !isMounted()) return;
    bus.publish('vpn', snap.toJson());
  }

  void reconcileUpdates() {
    setTopicSubs(
      'updates',
      _demands('updates'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(systemUpdatesProvider, (_, _) => publishUpdates()),
      ],
      publishUpdates,
    );
  }

  void publishUpdates() {
    if (_disposed || !isMounted()) return;
    final st = ref.read(systemUpdatesProvider);
    bus.publish('updates', <String, Object?>{
      'totalCount': st.totalCount,
      'dnfCount': st.dnfCount,
      'flatpakCount': st.flatpakCount,
      'pacmanCount': st.pacmanCount,
      'aurCount': st.aurCount,
      'loading': st.loading,
      'dnfAvailable': st.dnfAvailable,
      'flatpakAvailable': st.flatpakAvailable,
      'archAvailable': st.archAvailable,
      if (st.error != null) 'error': st.error,
      'entries': <Map<String, Object?>>[
        for (final e in st.entries.take(30))
          <String, Object?>{
            'name': e.name,
            'version': e.version,
            'source': e.source,
          },
      ],
    });
  }

  void reconcileTopProcesses() {
    setTopicSubs(
      'telemetry.topProcesses',
      _demands('telemetry'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(topProcessesProvider, (_, _) => publishTopProcesses()),
      ],
      publishTopProcesses,
    );
  }

  void publishTopProcesses() {
    if (_disposed || !isMounted()) return;
    final st = ref.read(topProcessesProvider);
    bus.publishPath('telemetry.topProcesses', <Map<String, Object?>>[
      for (final p in st.processes)
        <String, Object?>{
          'pid': p.pid,
          'name': p.command,
          'cpuPercent': p.cpuPercent,
          'memPercent': p.memPercent,
        },
    ]);
  }
}
