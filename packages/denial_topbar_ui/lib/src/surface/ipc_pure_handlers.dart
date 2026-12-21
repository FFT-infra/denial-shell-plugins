/// Pure-Dart IPC command handlers for `config`, `pack`, `palette`, and `usb`
/// so both live [BarIpcCommandDispatcher] and standalone `dart test` suites
/// exercise the exact same command logic with zero Flutter dependencies.
library;

import 'dart:convert';

import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show DesktopPackRuntime;
import 'package:denial_module_engine/shell_native_extensions.dart'
    show ShellNativeExtensionRegistry;
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_ipc_config_ops.dart';

({bool removed, Map<String, Object?> root}) _removeDottedPath(
  Map<String, Object?> source,
  List<String> parts,
) {
  if (parts.isEmpty) return (removed: false, root: source);

  ({bool removed, Object? value}) removeRec(Object? current, int idx) {
    final seg = parts[idx];
    final isLast = idx == parts.length - 1;
    if (current is Map) {
      if (!current.containsKey(seg)) {
        return (removed: false, value: current);
      }
      final cloned = Map<String, Object?>.from(current);
      if (isLast) {
        cloned.remove(seg);
        return (removed: true, value: cloned);
      }
      final child = removeRec(cloned[seg], idx + 1);
      if (!child.removed) return (removed: false, value: current);
      final nextChild = child.value;
      if (nextChild is Map && nextChild.isEmpty) {
        cloned.remove(seg);
      } else {
        cloned[seg] = nextChild;
      }
      return (removed: true, value: cloned);
    }
    if (current is List) {
      final listIdx = int.tryParse(seg);
      if (listIdx == null || listIdx < 0 || listIdx >= current.length) {
        return (removed: false, value: current);
      }
      final cloned = List<Object?>.from(current);
      if (isLast) {
        cloned.removeAt(listIdx);
        return (removed: true, value: cloned);
      }
      final child = removeRec(cloned[listIdx], idx + 1);
      if (!child.removed) return (removed: false, value: current);
      cloned[listIdx] = child.value;
      return (removed: true, value: cloned);
    }
    return (removed: false, value: current);
  }

  final res = removeRec(source, 0);
  return (
    removed: res.removed,
    root: res.value is Map
        ? Map<String, Object?>.from(res.value! as Map)
        : source,
  );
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
      final rootKeyCheck = path.split('.').first.trim();
      const blockedIpcWriteKeys = <String>{
        'paletteExportHook',
        'nativePacksRepoRoot',
      };
      if (blockedIpcWriteKeys.contains(rootKeyCheck)) {
        return 'err: config key "$rootKeyCheck" cannot be modified over IPC';
      }
      final rawLiteral = args.sublist(2).join(' ');
      final parsed = parseCliValueLiteral(rawLiteral);
      final specialReply = onWriteSpecial?.call(path, parsed);
      if (specialReply != null) return specialReply;
      try {
        final next = writeDottedPath(storeMap, path, parsed);
        final rootKey = path.split('.').first;
        if (!store.mayWrite) {
          return 'err: store is read-only (newer schema version on disk)';
        }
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
        final removed = _removeDottedPath(storeMap, parts);
        if (!removed.removed) {
          return 'err: config path not found: $path';
        }
        final rootKey = parts.first;
        final nextRootVal = removed.root[rootKey];
        store.put(rootKey, nextRootVal);
        onAfterStoreWrite?.call(rootKey, nextRootVal);
        return 'ok: reset $path';
      } on Object catch (err) {
        return 'err: $err';
      }
    default:
      return 'err: unknown config subcommand: $sub';
  }
}

/// Handles `pack <list|status|activate|deactivate|reload> [id]` against the
/// pure-JSON [DesktopPackRuntime] and compiled [ShellNativeExtensionRegistry].
Future<String> handlePureIpcPackCommand(
  List<String> args,
  ShellNativeExtensionRegistry nativeRegistry, {
  DesktopPackRuntime? packRuntime,
}) async {
  final sub = args.isEmpty ? 'list' : args.first.trim().toLowerCase();
  final extensions = nativeRegistry.extensions;
  final userPacks = packRuntime?.fullPacks ?? const [];
  switch (sub) {
    case 'status':
      return jsonEncode(<String, Object?>{
        'activePackId': packRuntime?.activePackId,
        'userPackCount': userPacks.length,
        'nativePackCount': extensions.length,
        'shaderAssets': nativeRegistry.shaderAssets.length,
        'nativePacks': <Map<String, Object?>>[
          for (final ext in extensions)
            <String, Object?>{
              'id': ext.id,
              'name': ext.name,
              'version': ext.version,
              'priority': ext.priority,
              'shaderAssets': ext.shaderAssets.length,
            },
        ],
        'userPacks': <Map<String, Object?>>[
          for (final p in userPacks)
            <String, Object?>{
              'id': p.id,
              'name': p.name,
              'active': packRuntime?.activePackId == p.id,
              'hasErrors': p.hasErrors,
            },
        ],
      });
    case 'list':
      return jsonEncode(<Map<String, Object?>>[
        for (final ext in extensions)
          <String, Object?>{
            'id': ext.id,
            'name': ext.name,
            'kind': 'native',
            'version': ext.version,
            'priority': ext.priority,
            'shaderAssets': ext.shaderAssets.length,
          },
        for (final p in userPacks)
          <String, Object?>{
            'id': p.id,
            'name': p.name,
            'kind': 'json',
            'active': packRuntime?.activePackId == p.id,
            'hasErrors': p.hasErrors,
          },
      ]);
    case 'activate':
      if (packRuntime == null) return 'err: desktopPackRuntime unavailable';
      final id = args.length > 1 ? args[1].trim() : '';
      if (id.isEmpty) return 'err: missing pack id';
      final pack = packRuntime.byId(id);
      if (pack == null) return 'err: pack $id not found';
      packRuntime.activate(pack, persist: true);
      return 'ok: activated $id';
    case 'deactivate':
      if (packRuntime == null) return 'err: desktopPackRuntime unavailable';
      packRuntime.deactivate(persist: true, clearManifestOverride: true);
      return 'ok: deactivated';
    case 'reload':
      if (packRuntime == null) return 'err: desktopPackRuntime unavailable';
      final root = packRuntime.rootDirectory;
      if (root == null || !root.existsSync()) return 'ok: reloaded 0';
      final activeBefore = packRuntime.activePackId;
      packRuntime.scanAndRegister(root, restoreActive: false);
      if (activeBefore != null) {
        final refreshed = packRuntime.byId(activeBefore);
        if (refreshed != null) {
          packRuntime.activate(
            refreshed,
            persist: false,
            playStartupSound: false,
          );
        }
      }
      return 'ok: reloaded ${packRuntime.fullPacks.length}';
    default:
      return 'err: usage: pack <list|status|activate <id>|deactivate|reload>';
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
