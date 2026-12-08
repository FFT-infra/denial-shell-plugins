import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:denial_design/kit_store.dart';
import 'package:flutter/foundation.dart';

import 'tray_address.dart';
import 'tray_usage.dart';

export 'tray_usage.dart';

class TrayIdentity {
  const TrayIdentity(this.key, this.title);

  /// Survives a restart of the application, unlike its bus name.
  final String key;
  final String title;
}

/// Resolves tray ids to the `Id` and `Title` each StatusNotifierItem
/// publishes, so a hidden item stays hidden after its bus name changes.
class TrayNames extends ValueNotifier<Map<String, TrayIdentity>> {
  TrayNames() : super(const <String, TrayIdentity>{});

  DBusClient? _client;
  final Set<String> _asked = <String>{};

  TrayIdentity of(String id) =>
      value[id] ?? TrayIdentity(id, trayFallbackName(id));

  void resolve(Iterable<String> ids) {
    for (final id in ids) {
      if (_asked.add(id)) unawaited(_ask(id));
    }
  }

  Future<void> _ask(String id) async {
    final address = trayAddress(id);
    if (address == null) return;
    try {
      final client = _client ??= DBusClient.session();
      final object = DBusRemoteObject(
        client,
        name: address.service,
        path: DBusObjectPath(address.path),
      );
      Map<String, DBusValue>? all;
      for (final iface in const <String>[
        'org.kde.StatusNotifierItem',
        'org.freedesktop.StatusNotifierItem',
      ]) {
        try {
          all = await object
              .getAllProperties(iface)
              .timeout(const Duration(seconds: 3));
          break;
        } on Object {
          // Try the standard freedesktop SNI interface next.
        }
      }
      if (all == null) {
        _asked.remove(id);
        return;
      }
      final props = all;
      String text(String name) {
        final found = props[name];
        return found is DBusString ? found.value : '';
      }

      final rawKey = text('Id').trim();
      final rawTitle = text('Title').trim();
      final iconName = text('IconName').trim();
      String tooltipTitle = '';
      final tip = props['ToolTip'];
      if (tip is DBusStruct && tip.children.length >= 3) {
        final third = tip.children[2];
        if (third is DBusString) tooltipTitle = third.value.trim();
      }
      final title = rawTitle.isNotEmpty
          ? rawTitle
          : tooltipTitle.isNotEmpty
          ? tooltipTitle
          : iconName;
      final stableKey = rawKey.isNotEmpty && !isEphemeralTrayKey(rawKey)
          ? rawKey
          : iconName.isNotEmpty && !isEphemeralTrayKey(iconName)
          ? iconName
          : !isEphemeralTrayKey(title)
          ? title
          : '';
      final resolvedKey = stableKey.isNotEmpty
          ? stableKey
          : (rawKey.isNotEmpty ? rawKey : (iconName.isNotEmpty ? iconName : title));
      if (resolvedKey.isEmpty && title.isEmpty) return;
      value = <String, TrayIdentity>{
        ...value,
        id: TrayIdentity(
          resolvedKey,
          title.isEmpty ? resolvedKey : title,
        ),
      };
    } on Object {
      _asked.remove(id);
    }
  }
}

final TrayNames trayNames = TrayNames();

Timer? _trayUsageWriteTimer;
Map<String, int>? _pendingTrayUsage;

void _scheduleTrayUsageWrite(Map<String, int> counts) {
  _pendingTrayUsage = Map<String, int>.of(counts);
  _trayUsageWriteTimer?.cancel();
  _trayUsageWriteTimer = Timer(const Duration(milliseconds: 500), () {
    final pending = _pendingTrayUsage;
    _pendingTrayUsage = null;
    if (pending != null) kitStore.put('trayUsage', pending);
  });
}

/// Persisted system-tray click frequency tracker stored in `denial_shell_kit.json`.
final TrayUsageTracker trayUsage = TrayUsageTracker(
  reader: () => parseTrayUsageMap(kitStore.read()['trayUsage']),
  writer: _scheduleTrayUsageWrite,
);
