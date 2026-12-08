/// Pure-Dart IPC command handlers for `config`, `pack`, `palette`, and `usb`
/// so both live [BarIpcCommandDispatcher] and standalone `dart test` suites
/// exercise the exact same command logic with zero Flutter dependencies.
library;

import 'dart:convert';

import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/shell_script_runtime.dart'
    show ShellScriptManager;
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_ipc_config_ops.dart';

Map<String, Object?> _removeDottedPath(
  Map<String, Object?> source,
  List<String> parts,
) {
  final root = Map<String, Object?>.from(source);
  if (parts.isEmpty) return root;
  Map<String, Object?> cursor = root;
  for (var i = 0; i < parts.length - 1; i++) {
    final seg = parts[i];
    final nextVal = cursor[seg];
    if (nextVal is! Map) return root;
    final cloned = Map<String, Object?>.from(nextVal);
    cursor[seg] = cloned;
    cursor = cloned;
  }
  cursor.remove(parts.last);
  return root;
}

/// Handles `config get|set|list|reset` against [store] (with optional
/// [extraReadRoot] for virtual namespaces like `bar.*` / `nightLight.*`).
String handlePureIpcConfigCommand(
  List<String> args, {
  required KitStore store,
  Map<String, Object?>? extraReadRoot,
  String? Function(String dottedPath, Object? value)? onWriteSpecial,
  String? Function(String dottedPath)? onResetSpecial,
  void Function(String rootKey, Object? nextRootValue)? onAfterStoreWrite,
}) {
  if (args.isEmpty) {
    return 'err: usage: config <get <path>|set <path> <val>|list [prefix]|reset <path>>';
  }
  final sub = args.first.trim().toLowerCase();
  final storeMap = <String, Object?>{
    for (final e in store.read().entries) e.key: e.value,
  };
  final mergedRead = extraReadRoot == null
      ? storeMap
      : <String, Object?>{...storeMap, ...extraReadRoot};

  switch (sub) {
    case 'get':
      if (args.length < 2) return 'err: usage: config get <dottedPath>';
      final path = args[1].trim();
      final val = readDottedPath(mergedRead, path);
      return jsonEncode(val);
    case 'list':
      final prefix = args.length > 1 ? args[1].trim() : '';
      return jsonEncode(flattenDottedPaths(mergedRead, prefix: prefix));
    case 'set':
      if (args.length < 3) {
        return 'err: usage: config set <dottedPath> <valueLiteral>';
      }
      final path = args[1].trim();
      final rawLiteral = args.sublist(2).join(' ');
      final parsed = parseCliValueLiteral(rawLiteral);
      final specialReply = onWriteSpecial?.call(path, parsed);
      if (specialReply != null) return specialReply;
      try {
        final next = writeDottedPath(storeMap, path, parsed);
        final rootKey = path.split('.').first;
        store.put(rootKey, next[rootKey]);
        onAfterStoreWrite?.call(rootKey, next[rootKey]);
        return jsonEncode(<String, Object?>{'path': path, 'value': parsed});
      } on Object catch (err) {
        return 'err: $err';
      }
    case 'reset':
      if (args.length < 2) return 'err: usage: config reset <dottedPath>';
      final path = args[1].trim();
      final specialReply = onResetSpecial?.call(path);
      if (specialReply != null) return specialReply;
      try {
        final parts = path.split('.');
        if (parts.any((s) => s.trim().isEmpty)) {
          return 'err: invalid config path: $path';
        }
        if (parts.length == 1) {
          store.put(path, null);
          onAfterStoreWrite?.call(path, null);
          return 'ok: reset $path';
        }
        final next = _removeDottedPath(storeMap, parts);
        final rootKey = parts.first;
        store.put(rootKey, next[rootKey]);
        onAfterStoreWrite?.call(rootKey, next[rootKey]);
        return 'ok: reset $path';
      } on Object catch (err) {
        return 'err: $err';
      }
    default:
      return 'err: unknown config subcommand: $sub';
  }
}

/// Handles `pack <list|status|enable|disable|reload|activate|deactivate> [id]`.
Future<String> handlePureIpcPackCommand(
  List<String> args,
  ShellScriptManager manager,
) async {
  final sub = args.isEmpty ? 'list' : args.first.trim().toLowerCase();
  switch (sub) {
    case 'status':
      return jsonEncode(manager.statusSnapshot());
    case 'list':
      final discovered = manager.discoveredPacks();
      return jsonEncode(<Map<String, Object?>>[
        for (final p in discovered)
          <String, Object?>{
            'id': p.id,
            'name': p.name,
            'mainFile': p.mainFile,
            'mode': p.mode.name,
            'enabled': p.enabled,
            'active': manager.activeShellId == p.id,
            'hasLauncher': p.contributions.launcherSource,
          },
      ]);
    case 'enable':
    case 'disable':
      final id = args.length > 1 ? args[1].trim() : '';
      if (id.isEmpty) return 'err: missing pack id';
      final ok = await manager.setPackEnabled(id, sub == 'enable');
      return ok ? 'ok: $sub $id' : 'err: pack $id not found';
    case 'reload':
      final id = args.length > 1 ? args[1].trim() : '';
      if (id.isEmpty) {
        await manager.reloadAll();
        return 'ok: reloaded all';
      }
      await manager.reloadPack(id);
      return 'ok: reloaded $id';
    case 'activate':
      final id = args.length > 1 ? args[1].trim() : '';
      if (id.isEmpty) return 'err: missing shell pack id';
      final ok = await manager.activateShell(id);
      return ok ? 'ok: activated $id' : 'err: failed activating $id';
    case 'deactivate':
      manager.deactivateShell();
      return 'ok: deactivated';
    default:
      return 'err: usage: pack <list|status|enable|disable|reload|activate|deactivate> [id]';
  }
}

/// Handles `palette <export|restore>`.
Future<String> handlePureIpcPaletteCommand(
  List<String> args, {
  required Future<bool> Function() onExport,
  required Future<int> Function() onRestore,
}) async {
  final sub = args.isEmpty ? '' : args.first.trim().toLowerCase();
  switch (sub) {
    case 'export':
      final ok = await onExport();
      return ok ? 'ok: exported' : 'err: palette export failed';
    case 'restore':
      final count = await onRestore();
      return jsonEncode(<String, Object?>{'restored': count});
    default:
      return 'err: usage: palette <export|restore>';
  }
}

/// Handles `usb <list|eject> [devicePath]`.
Future<String> handlePureIpcUsbCommand(
  List<String> args,
  RemovableStorageService storage,
) async {
  final sub = args.isEmpty ? 'list' : args.first.trim().toLowerCase();
  switch (sub) {
    case 'list':
      final drives = await storage.refresh(force: true);
      return jsonEncode(<Map<String, Object?>>[
        for (final d in drives) d.toJson(),
      ]);
    case 'eject':
      final dev = args.length > 1 ? args[1].trim() : '';
      if (dev.isEmpty) return 'err: usage: usb eject <devicePath>';
      var match = storage.drives.where((d) => d.devicePath == dev).firstOrNull;
      if (match == null) {
        final refreshed = await storage.refresh(force: true);
        match = refreshed.where((d) => d.devicePath == dev).firstOrNull;
      }
      if (match == null) return 'err: drive not found: $dev';
      final res = await storage.safeEject(match);
      return res.ok ? 'ok: ${res.message}' : 'err: ${res.message}';
    default:
      return 'err: usage: usb <list|eject> [devicePath]';
  }
}
