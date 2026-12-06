/// Validation, permission sanitization, and incremental patching guards for
/// QuickJS-ng script outputs (`ShellManifest`, extension surfaces, settings
/// schemas, and `ShellDataBus` script keys).
library;

import 'dart:convert';

import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

import '../../kit_options.dart';
import '../../mod_schema.dart';
import '../../shell_manifest_guard.dart';
import '../../shell_manifest_patch.dart';
import '../../shell_surface_manifest.dart';
import 'script_pack_spec.dart';

/// Parses and sanitizes raw `settingsSchema` entries emitted by `settings.define`.
List<KitPartOption> parseScriptSettingsSchema(List<Object?> rawSchema) {
  final out = <KitPartOption>[];
  final seen = <String>{};
  for (final item in rawSchema) {
    final opt = KitPartOption.fromJson(item);
    if (opt != null && seen.add(opt.key)) {
      out.add(opt);
    }
  }
  return List<KitPartOption>.unmodifiable(out);
}

/// Validates and normalizes a `bus.publish(key, value)` key for [packId],
/// rejecting writes to built-in bus topics or other script namespaces.
String? normalizeScriptPublishSubTopic(String packId, String rawKey) {
  final key = rawKey.trim();
  if (key.isEmpty) return null;
  final prefix = 'script.$packId.';
  if (key == 'script.$packId') return '';
  if (key.startsWith(prefix)) {
    final sub = key.substring(prefix.length).trim();
    if (sub.isEmpty || sub.startsWith('_')) return null;
    return RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(sub) ? sub : null;
  }
  if (key.startsWith('script.')) return null;
  final dot = key.indexOf('.');
  final top = dot > 0 ? key.substring(0, dot) : key;
  if (ShellDataBus.builtinTopics.contains(top) ||
      ShellDataBus.topicAliases.containsKey(top)) {
    return null;
  }
  if (key.startsWith('_')) return null;
  return RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(key) ? key : null;
}

/// Recursively strips any [KitModAction] on [node] that is not permitted for
/// a script holding [grantedPermissions], recording a diagnostic per denial.
KitModNode sanitizeScriptModNode(
  KitModNode node,
  Set<String> grantedPermissions,
  List<String> diagnostics,
) {
  KitModAction? check(KitModAction? action, String slot) {
    if (action == null || !action.isActive) return action;
    final env = action.toEnvelope();
    if (env == null) return action;
    final canonical = env.canonicalId;
    if (ShellActionDispatcher.isAllowedForScript(
      canonical,
      grantedPermissions,
    )) {
      return action;
    }
    diagnostics.add(
      'Stripped unpermitted $slot action "$canonical" on node "${node.id}"',
    );
    return null;
  }

  final nextOnTap = check(node.onTap, 'onTap');
  final nextOnSec = check(node.onSecondaryTap, 'onSecondaryTap');
  final nextOnMid = check(node.onMiddleTap, 'onMiddleTap');
  final nextOnDouble = check(node.onDoubleTap, 'onDoubleTap');
  final nextOnLong = check(node.onLongPress, 'onLongPress');
  final nextOnChanged = check(node.onChanged, 'onChanged');
  final nextOnUp = check(node.onScrollUp, 'onScrollUp');
  final nextOnDown = check(node.onScrollDown, 'onScrollDown');
  final nextOnSubmit = check(node.onSubmit, 'onSubmit');
  final nextHoverEnter = check(node.onHoverEnter, 'onHoverEnter');
  final nextHoverExit = check(node.onHoverExit, 'onHoverExit');

  final cleanCommands = node.commands.isEmpty
      ? node.commands
      : sanitizeCanvasCommands(node.commands, diagnostics, nodeId: node.id);
  final commandsChanged = !identical(cleanCommands, node.commands);

  var menuChanged = false;
  final cleanMenu = <KitModContextMenuItem>[];
  for (final item in node.contextMenu) {
    if (item.action == null || !item.action!.isActive) {
      cleanMenu.add(item);
      continue;
    }
    final cleanedAct = check(item.action, 'contextMenu');
    if (!identical(cleanedAct, item.action)) menuChanged = true;
    cleanMenu.add(
      KitModContextMenuItem(
        label: item.label,
        zhLabel: item.zhLabel,
        icon: item.icon,
        divider: item.divider,
        danger: item.danger,
        action: cleanedAct,
      ),
    );
  }

  var shortcutsChanged = false;
  final cleanShortcuts = <KitModShortcutSpec>[];
  for (final cut in node.shortcuts) {
    final cleanedAct = check(cut.action, 'shortcuts');
    if (cleanedAct != null && cleanedAct.isActive) {
      cleanShortcuts.add(
        KitModShortcutSpec(keys: cut.keys, action: cleanedAct),
      );
      if (!identical(cleanedAct, cut.action)) shortcutsChanged = true;
    } else {
      shortcutsChanged = true;
    }
  }

  var childChanged = false;
  final nextChildren = <KitModNode>[];
  for (final child in node.children) {
    final cleaned = sanitizeScriptModNode(child, grantedPermissions, diagnostics);
    if (!identical(cleaned, child)) childChanged = true;
    nextChildren.add(cleaned);
  }
  final nextPop = node.popoverContent != null
      ? sanitizeScriptModNode(
          node.popoverContent!,
          grantedPermissions,
          diagnostics,
        )
      : null;
  final nextTpl = node.itemTemplate != null
      ? sanitizeScriptModNode(
          node.itemTemplate!,
          grantedPermissions,
          diagnostics,
        )
      : null;

  final actionChanged =
      !identical(nextOnTap, node.onTap) ||
      !identical(nextOnSec, node.onSecondaryTap) ||
      !identical(nextOnMid, node.onMiddleTap) ||
      !identical(nextOnDouble, node.onDoubleTap) ||
      !identical(nextOnLong, node.onLongPress) ||
      !identical(nextOnChanged, node.onChanged) ||
      !identical(nextOnUp, node.onScrollUp) ||
      !identical(nextOnDown, node.onScrollDown) ||
      !identical(nextOnSubmit, node.onSubmit) ||
      !identical(nextHoverEnter, node.onHoverEnter) ||
      !identical(nextHoverExit, node.onHoverExit);

  if (!actionChanged &&
      !childChanged &&
      !commandsChanged &&
      !menuChanged &&
      !shortcutsChanged &&
      identical(nextPop, node.popoverContent) &&
      identical(nextTpl, node.itemTemplate)) {
    return node;
  }

  return node.copyWith(
    onTap: nextOnTap,
    clearOnTap: nextOnTap == null && node.onTap != null,
    onSecondaryTap: nextOnSec,
    clearOnSecondaryTap: nextOnSec == null && node.onSecondaryTap != null,
    onMiddleTap: nextOnMid,
    clearOnMiddleTap: nextOnMid == null && node.onMiddleTap != null,
    onDoubleTap: nextOnDouble,
    clearOnDoubleTap: nextOnDouble == null && node.onDoubleTap != null,
    onLongPress: nextOnLong,
    clearOnLongPress: nextOnLong == null && node.onLongPress != null,
    onChanged: nextOnChanged,
    clearOnChanged: nextOnChanged == null && node.onChanged != null,
    onScrollUp: nextOnUp,
    clearOnScrollUp: nextOnUp == null && node.onScrollUp != null,
    onScrollDown: nextOnDown,
    clearOnScrollDown: nextOnDown == null && node.onScrollDown != null,
    onSubmit: nextOnSubmit,
    clearOnSubmit: nextOnSubmit == null && node.onSubmit != null,
    onHoverEnter: nextHoverEnter,
    clearOnHoverEnter: nextHoverEnter == null && node.onHoverEnter != null,
    onHoverExit: nextHoverExit,
    clearOnHoverExit: nextHoverExit == null && node.onHoverExit != null,
    commands: commandsChanged ? cleanCommands : null,
    contextMenu: menuChanged
        ? List<KitModContextMenuItem>.unmodifiable(cleanMenu)
        : null,
    shortcuts: shortcutsChanged
        ? List<KitModShortcutSpec>.unmodifiable(cleanShortcuts)
        : null,
    children: childChanged
        ? List<KitModNode>.unmodifiable(nextChildren)
        : null,
    popoverContent: nextPop,
    itemTemplate: nextTpl,
  );
}

ShellSurfaceSpec _sanitizeSurfaceActions(
  ShellSurfaceSpec surface,
  Set<String> permissions,
  List<String> diagnostics,
) {
  final cleanRoot = sanitizeScriptModNode(
    surface.root,
    permissions,
    diagnostics,
  );
  final cleanSubpages = <String, ShellPanelSubpageSpec>{};
  for (final e in surface.subpages.entries) {
    final cleaned = sanitizeScriptModNode(
      e.value.root,
      permissions,
      diagnostics,
    );
    cleanSubpages[e.key] = ShellPanelSubpageSpec(
      id: e.value.id,
      title: e.value.title,
      zhTitle: e.value.zhTitle,
      width: e.value.width,
      root: cleaned,
    );
  }
  final cleanStates = <String, KitModNode>{};
  for (final e in surface.states.entries) {
    cleanStates[e.key] = sanitizeScriptModNode(
      e.value,
      permissions,
      diagnostics,
    );
  }
  return surface.copyWith(
    root: cleanRoot,
    subpages: Map<String, ShellPanelSubpageSpec>.unmodifiable(cleanSubpages),
    states: Map<String, KitModNode>.unmodifiable(cleanStates),
  );
}

/// Validates a `mode: "shell"` output through [ShellManifestGuard], enforces
/// script action permissions, and incrementally patches [previous] via
/// [patchShellManifest] / [patchShellSurface] when updating an active shell.
({ShellManifest? manifest, List<String> diagnostics, String? error})
validateScriptShellManifest({
  required Object? rawOutput,
  required ScriptPackMeta pack,
  required List<KitPartOption> settingsSchema,
  required ShellManifest? Function(String id) resolveFallback,
  ShellManifest? previous,
}) {
  final diagnostics = <String>[];
  Object? rawManifest = rawOutput;
  if (rawManifest is Map && rawManifest['manifest'] is Map) {
    rawManifest = rawManifest['manifest'];
  }
  if (rawManifest is! Map) {
    return (
      manifest: null,
      diagnostics: diagnostics,
      error: 'Shell script "${pack.id}" render() must return a manifest object',
    );
  }

  final normalized = <String, Object?>{
    for (final e in rawManifest.entries)
      if (e.key is String) e.key as String: e.value,
  };
  normalized['schemaVersion'] ??= kSupportedShellManifestSchemaVersion;
  normalized['id'] = pack.id;
  normalized['name'] ??= pack.name;
  normalized['zhName'] ??= pack.zhName;
  normalized['fallbackManifestId'] ??= pack.fallbackManifestId;
  if (settingsSchema.isNotEmpty && normalized['settingsSchema'] == null) {
    normalized['settingsSchema'] = <Object?>[
      for (final o in settingsSchema) o.toJson(),
    ];
  }

  final parsed = ShellManifestGuard.parseJsonString(
    jsonEncode(normalized),
    resolveFallback: resolveFallback,
    defaultFallbackId: pack.fallbackManifestId,
  );
  diagnostics.addAll(parsed.diagnostics);
  if (parsed.manifest == null || parsed.usedFallback) {
    return (
      manifest: null,
      diagnostics: diagnostics,
      error: parsed.diagnostics.isNotEmpty
          ? parsed.diagnostics.join('; ')
          : 'Invalid shell manifest returned by ${pack.id}',
    );
  }

  final guardedSurfaces = <ShellSurfaceSpec>[
    for (final s in parsed.manifest!.surfaces)
      _sanitizeSurfaceActions(s, pack.permissions, diagnostics),
  ];
  var nextManifest = parsed.manifest!.copyWith(
    surfaces: List<ShellSurfaceSpec>.unmodifiable(guardedSurfaces),
  );

  // Route live updates through `patchShellManifest` / `patchShellSurface` so
  // existing surfaces are updated incrementally without losing structural
  // defaults.
  if (previous != null && previous.id == nextManifest.id) {
    final prevIds = <String>{for (final s in previous.surfaces) s.id};
    final nextIds = <String>{for (final s in nextManifest.surfaces) s.id};
    final removed = prevIds.difference(nextIds).toList(growable: false);
    final added = <Map<String, Object?>>[];
    final surfacePatches = <String, Map<String, Object?>>{};
    for (final s in nextManifest.surfaces) {
      if (prevIds.contains(s.id)) {
        surfacePatches[s.id] = s.toJson();
      } else {
        added.add(s.toJson());
      }
    }
    final patched = patchShellManifest(previous, <String, Object?>{
      'screenCorners': nextManifest.screenCorners.toJson(),
      'screenFrame': nextManifest.screenFrame.toJson(),
      'defaults': nextManifest.defaults,
      'dataSources': <Object?>[for (final d in nextManifest.dataSources) d.toJson()],
      if (removed.isNotEmpty) 'removeSurfaceIds': removed,
      if (added.isNotEmpty) 'addSurfaces': added,
      if (surfacePatches.isNotEmpty) 'surfaces': surfacePatches,
    });
    diagnostics.addAll(patched.errors);
    nextManifest = patched.manifest.copyWith(
      name: nextManifest.name,
      zhName: nextManifest.zhName,
      look: nextManifest.look,
      fallbackManifestId: nextManifest.fallbackManifestId,
      settingsSchema: nextManifest.settingsSchema,
    );
  }

  return (manifest: nextManifest, diagnostics: diagnostics, error: null);
}

/// Validates and sanitizes surfaces returned by a `mode: "widget"` extension.
({List<ShellSurfaceSpec> surfaces, List<String> diagnostics, String? error})
validateScriptExtensionSurfaces({
  required Object? rawOutput,
  required ScriptPackMeta pack,
  List<ShellSurfaceSpec> previous = const <ShellSurfaceSpec>[],
}) {
  final diagnostics = <String>[];
  if (rawOutput == null) {
    return (
      surfaces: const <ShellSurfaceSpec>[],
      diagnostics: diagnostics,
      error: null,
    );
  }

  final rawList = <Object?>[];
  if (rawOutput is List) {
    rawList.addAll(rawOutput);
  } else if (rawOutput is Map) {
    if (rawOutput['surfaces'] is List) {
      rawList.addAll(rawOutput['surfaces'] as List);
    } else if (rawOutput['root'] is Map) {
      rawList.add(rawOutput);
    } else if (rawOutput['kind'] is String) {
      // Allow a minimal widget script to return a single `ui.card(...)` node.
      rawList.add(<String, Object?>{
        'id': '${pack.id}.widget',
        'role': 'desktopLayer',
        'layer': 'desktopControls',
        'placement': const <String, Object?>{
          'mode': 'relative',
          'xNorm': 0.96,
          'yNorm': 0.08,
          'pivotX': 1.0,
          'pivotY': 0.0,
          'width': 280,
          'insets': <String, Object?>{'top': 16, 'right': 16, 'bottom': 16, 'left': 16},
        },
        'chrome': const <String, Object?>{
          'material': 'frameless',
          'padding': 0,
        },
        'root': rawOutput,
      });
    } else {
      return (
        surfaces: const <ShellSurfaceSpec>[],
        diagnostics: diagnostics,
        error:
            'Widget extension "${pack.id}" must return surface(s) or a ui node',
      );
    }
  } else {
    return (
      surfaces: const <ShellSurfaceSpec>[],
      diagnostics: diagnostics,
      error: 'Widget extension "${pack.id}" returned unsupported output type',
    );
  }

  final out = <ShellSurfaceSpec>[];
  final seenIds = <String>{};
  final prevById = <String, ShellSurfaceSpec>{
    for (final s in previous) s.id: s,
  };

  for (var i = 0; i < rawList.length; i++) {
    final item = rawList[i];
    if (item is! Map) {
      diagnostics.add('Skipped non-object extension surface at index $i');
      continue;
    }
    final map = <String, Object?>{
      for (final e in item.entries)
        if (e.key is String) e.key as String: e.value,
    };
    final rawId = (map['id']?.toString().trim() ?? '');
    map['id'] = rawId.isNotEmpty ? rawId : '${pack.id}.surface_$i';
    map['role'] ??= 'desktopLayer';

    final parsed = ShellSurfaceSpec.fromJson(map);
    if (parsed == null) {
      diagnostics.add('Skipped malformed extension surface at index $i');
      continue;
    }
    if (!seenIds.add(parsed.id)) {
      diagnostics.add('Skipped duplicate extension surface "${parsed.id}"');
      continue;
    }
    final sanitized = _sanitizeSurfaceActions(
      parsed,
      pack.permissions,
      diagnostics,
    );
    final prev = prevById[sanitized.id];
    if (prev != null) {
      final baseDummy = ShellManifest(
        id: pack.id,
        surfaces: <ShellSurfaceSpec>[prev],
      );
      final patched = patchShellSurface(baseDummy, sanitized.id, sanitized.toJson());
      out.add(patched.manifest?.surfaces.first ?? sanitized);
    } else {
      out.add(sanitized);
    }
  }

  return (
    surfaces: List<ShellSurfaceSpec>.unmodifiable(out),
    diagnostics: diagnostics,
    error: null,
  );
}
