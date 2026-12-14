import 'dart:async';

import 'package:denial_flutter_sdk/platform.dart' show DenialInputMethodPanel;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/linux_shell_services.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Broadcast counter bumped whenever an explicit keyboard layout or IME action
/// runs so [ShellDataBusExtraPublisher] triggers an immediate probe refresh
/// without waiting for timers.
final ValueNotifier<int> shellKeyboardRefreshTick = ValueNotifier<int>(0);

/// Requests an immediate refresh of the `keyboard` topic on [ShellDataBus].
void notifyShellKeyboardImeChanged() {
  shellKeyboardRefreshTick.value++;
}

/// Demand-gated Stage 4C/4D publisher for `keyboard`, `vpn`, `updates`, and
/// `telemetry.topProcesses` on [ShellDataBus].
///
/// Uses an event-driven DBus monitor ([KeyboardImeEventMonitor]) for Fcitx5 and
/// IBus changes instead of 2-second double-process polling; falls back to a slow
/// 10-second timer only when DBus monitoring is unavailable.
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
  bool _keyboardActive = false;
  KeyboardImeEventMonitor? _imeMonitor;
  StreamSubscription<DenialInputMethodPanel>? _nativeImeSub;
  DenialInputMethodPanel _nativeImePanel = DenialInputMethodPanel.empty;
  Timer? _keyboardFallbackTimer;
  Timer? _keyboardSettleTimer;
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
    _stopKeyboardWatchers();
    _vpnTimer?.cancel();
    _vpnTimer = null;
  }

  void _onExternalKeyboardRefresh() {
    if (_disposed || !isMounted()) return;
    publishKeyboard();
    _keyboardSettleTimer?.cancel();
    _keyboardSettleTimer = Timer(const Duration(milliseconds: 140), () {
      if (!_disposed && isMounted()) publishKeyboard();
    });
  }

  void _stopKeyboardWatchers() {
    if (_keyboardActive) {
      shellKeyboardRefreshTick.removeListener(_onExternalKeyboardRefresh);
      _keyboardActive = false;
    }
    _imeMonitor?.dispose();
    _imeMonitor = null;
    unawaited(_nativeImeSub?.cancel());
    _nativeImeSub = null;
    _keyboardFallbackTimer?.cancel();
    _keyboardFallbackTimer = null;
    _keyboardSettleTimer?.cancel();
    _keyboardSettleTimer = null;
  }

  void _syncFallbackTimer({required bool monitorActive}) {
    if (_disposed || !_keyboardActive) {
      _keyboardFallbackTimer?.cancel();
      _keyboardFallbackTimer = null;
      return;
    }
    if (monitorActive) {
      _keyboardFallbackTimer?.cancel();
      _keyboardFallbackTimer = null;
      return;
    }
    _keyboardFallbackTimer ??= Timer.periodic(
      const Duration(seconds: 10),
      (_) => publishKeyboard(),
    );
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
    if (active && !_keyboardActive) {
      _keyboardActive = true;
      shellKeyboardRefreshTick.addListener(_onExternalKeyboardRefresh);
      final bridge = ref.read(denialBridgeProvider);
      _nativeImePanel = bridge.currentInputMethodPanel;
      _nativeImeSub = bridge.inputMethodPanels.listen((panel) {
        if (_disposed) return;
        final changed =
            panel.current != _nativeImePanel.current ||
            panel.methods.length != _nativeImePanel.methods.length;
        _nativeImePanel = panel;
        if (changed) publishKeyboard();
      });
      final monitor = KeyboardImeEventMonitor(
        onEvent: publishKeyboard,
        onAvailabilityChanged: (ok) => _syncFallbackTimer(monitorActive: ok),
      );
      _imeMonitor = monitor;
      unawaited(
        monitor.start().then((ok) {
          if (_disposed || _imeMonitor != monitor) return;
          _syncFallbackTimer(monitorActive: ok);
        }),
      );
    } else if (!active && _keyboardActive) {
      _stopKeyboardWatchers();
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
    final hasNativeIme =
        _nativeImePanel.methods.isNotEmpty ||
        _nativeImePanel.current.trim().isNotEmpty;
    final nativeCurrent = _nativeImePanel.current.trim();
    final effectiveImName = hasNativeIme && nativeCurrent.isNotEmpty
        ? nativeCurrent
        : ime.imName;
    final effectiveImActive = hasNativeIme
        ? (nativeCurrent.isNotEmpty &&
              !nativeCurrent.toLowerCase().startsWith('keyboard-'))
        : ime.imActive;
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
      'ibusAvailable': ime.ibusAvailable,
      'imeAvailable': hasNativeIme || ime.imeAvailable,
      'imeBackend': hasNativeIme ? 'denial' : ime.imeBackend,
      'imActive': effectiveImActive,
      'imName': effectiveImName,
      'imMethods': <Map<String, Object?>>[
        for (final m in _nativeImePanel.methods)
          <String, Object?>{'name': m.name, 'label': m.label},
      ],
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
    final manager = st.resolvedManager;
    bus.publish('updates', <String, Object?>{
      'totalCount': st.totalCount,
      'dnfCount': st.dnfCount,
      'flatpakCount': st.flatpakCount,
      'pacmanCount': st.pacmanCount,
      'aurCount': st.aurCount,
      'aptCount': st.aptCount,
      'loading': st.loading,
      'dnfAvailable': st.dnfAvailable,
      'flatpakAvailable': st.flatpakAvailable,
      'archAvailable': st.archAvailable,
      'aptAvailable': st.aptAvailable,
      'primaryManager': manager.primaryId,
      'primaryLabel': manager.primaryLabel,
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
