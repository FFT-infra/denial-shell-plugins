import 'dart:convert';

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_script_runtime.dart'
    show shellScriptManager;
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Zero-Idle IPC event streamer bridging `ShellDataBus`, appearance, and
/// script-pack updates to connected `KitIpcServer` `subscribe` clients.
///
/// Holds zero bus or provider subscriptions when `subscriberCount == 0`.
class ShellIpcEventBridge {
  ShellIpcEventBridge({
    required this.ref,
    required this.outputName,
    required this.isMounted,
    ShellDataBus? bus,
    KitIpcServer? server,
  }) : _bus = bus ?? shellDataBus,
       _server = server ?? KitIpcServer.instance;

  final WidgetRef ref;
  final String outputName;
  final bool Function() isMounted;
  final ShellDataBus _bus;
  final KitIpcServer _server;

  bool _started = false;
  bool _disposed = false;
  bool _attached = false;

  ShellBusSubscription? _busSub;
  ProviderSubscription<bool>? _darkSub;
  final Map<String, String> _lastJson = <String, String>{};

  static const List<String> _topics = <String>[
    'workspaces',
    'windows',
    'notifications',
    'media',
    'palette',
    'storage',
  ];

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _server.addSubscriberListener(_onSubscriberCountChanged);
    _syncAttachment(_server.subscriberCount);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _server.removeSubscriberListener(_onSubscriberCountChanged);
    _detach();
  }

  void _onSubscriberCountChanged(int count) {
    if (_disposed || !isMounted()) return;
    _syncAttachment(count);
  }

  void _syncAttachment(int subscriberCount) {
    if (subscriberCount > 0 && !_attached) {
      _attach();
    } else if (subscriberCount <= 0 && _attached) {
      _detach();
    }
  }

  void _attach() {
    if (_attached || _disposed) return;
    _attached = true;
    _busSub = _bus.subscribe(
      _topics,
      _onBusChanged,
      outputName: outputName,
    );
    _darkSub = ref.listenManual<bool>(
      shellSettingsProvider.select(kitSystemIsDark),
      (_, _) => _publishAppearance(),
    );
    kitPreset.addListener(_publishAppearance);
    kitStyle.addListener(_publishAppearance);
    shellScriptManager.addListener(_publishScripts);
    _onBusChanged();
    _publishAppearance();
    _publishScripts();
  }

  void _detach() {
    if (!_attached) return;
    _attached = false;
    _busSub?.cancel();
    _busSub = null;
    _darkSub?.close();
    _darkSub = null;
    kitPreset.removeListener(_publishAppearance);
    kitStyle.removeListener(_publishAppearance);
    shellScriptManager.removeListener(_publishScripts);
    _lastJson.clear();
  }

  void _emitIfChanged(String eventTopic, Map<String, Object?> payload) {
    if (_disposed || _server.subscriberCount <= 0) return;
    final encoded = jsonEncode(payload);
    if (_lastJson[eventTopic] == encoded) return;
    _lastJson[eventTopic] = encoded;
    _server.publishEvent(eventTopic, payload);
  }

  void _onBusChanged() {
    if (_disposed || !_attached || !isMounted()) return;
    for (final topic in _topics) {
      final snap = _bus.readTopic(topic, outputName: outputName);
      if (snap.isEmpty) continue;
      _emitIfChanged(topic, snap);
      if (topic == 'workspaces') {
        _emitIfChanged('workspace', <String, Object?>{
          'active': snap['active'],
          'count': snap['count'],
          'occupied': snap['occupied'],
        });
      } else if (topic == 'windows') {
        final focused = snap['focused'];
        if (focused is Map<String, Object?>) {
          _emitIfChanged('window', focused);
        }
      }
    }
  }

  void _publishAppearance() {
    if (_disposed || !_attached || !isMounted()) return;
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    _emitIfChanged('appearance', <String, Object?>{
      'preset': kitPreset.value,
      'look': kitStyle.value.id,
      'dark': dark,
      'surfaceMode': kitStyle.value.surfaceMode.name,
    });
  }

  void _publishScripts() {
    if (_disposed || !_attached || !isMounted()) return;
    _emitIfChanged('script', shellScriptManager.statusSummary());
  }
}
