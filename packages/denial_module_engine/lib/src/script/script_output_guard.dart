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
import '../../shell_settings_blueprint.dart';
import '../../shell_surface_manifest.dart';
import 'script_http_ssrf_guard.dart';
import 'script_pack_spec.dart';

part 'script_output_guard_manifest.dart';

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
  List<String> diagnostics, {
  String? ownerPackId,
}) {
  KitModAction? check(KitModAction? action, String slot) {
    if (action == null || !action.isActive) return action;
    final env = action.toEnvelope();
    if (env == null) return action;
    final canonical = env.canonicalId;
    if (ShellActionDispatcher.isAllowedForScript(
      canonical,
      grantedPermissions,
      callerPackId: ownerPackId,
      params: env.params,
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
  final nextPtrDown = check(node.onPointerDown, 'onPointerDown');
  final nextPtrMove = check(node.onPointerMove, 'onPointerMove');
  final nextPtrUp = check(node.onPointerUp, 'onPointerUp');
  final nextHover = check(node.onHover, 'onHover');
  final nextDrop = check(node.onDrop, 'onDrop');

  Map<String, Object?>? nextDragSource = node.dragSource;
  if (nextDragSource != null && nextDragSource.isNotEmpty) {
    final dragActionId = nextDragSource['clipboardItemId'] is num
        ? 'clipboard.start_drag'
        : 'clipboard.set_text';
    final hasClipWrite =
        ShellActionDispatcher.isAllowedForScript(
          dragActionId,
          grantedPermissions,
        ) ||
        grantedPermissions.contains('clipboard.write');
    if (!hasClipWrite) {
      diagnostics.add(
        'Stripped unpermitted dragSource ($dragActionId) on node "${node.id}"',
      );
      nextDragSource = null;
    }
  }

  final nestedOpts = _sanitizeNestedActionMap(
    node.atomOptions,
    grantedPermissions,
    diagnostics,
    nodeId: node.id,
    slot: 'atomOptions',
    ownerPackId: ownerPackId,
  );
  final atomOptsChanged = nestedOpts.changed;

  var optionsChanged = false;
  final cleanOptions = <Map<String, Object?>>[];
  for (final opt in node.options) {
    final cleaned = _sanitizeNestedActionMap(
      opt,
      grantedPermissions,
      diagnostics,
      nodeId: node.id,
      slot: 'options',
      ownerPackId: ownerPackId,
    );
    if (cleaned.changed) optionsChanged = true;
    cleanOptions.add(cleaned.map);
  }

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
    final cleaned = sanitizeScriptModNode(
      child,
      grantedPermissions,
      diagnostics,
      ownerPackId: ownerPackId,
    );
    if (!identical(cleaned, child)) childChanged = true;
    nextChildren.add(cleaned);
  }
  final nextPop = node.popoverContent != null
      ? sanitizeScriptModNode(
          node.popoverContent!,
          grantedPermissions,
          diagnostics,
          ownerPackId: ownerPackId,
        )
      : null;
  final nextTpl = node.itemTemplate != null
      ? sanitizeScriptModNode(
          node.itemTemplate!,
          grantedPermissions,
          diagnostics,
          ownerPackId: ownerPackId,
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
      !identical(nextHoverExit, node.onHoverExit) ||
      !identical(nextPtrDown, node.onPointerDown) ||
      !identical(nextPtrMove, node.onPointerMove) ||
      !identical(nextPtrUp, node.onPointerUp) ||
      !identical(nextHover, node.onHover) ||
      !identical(nextDrop, node.onDrop) ||
      !identical(nextDragSource, node.dragSource);

  if (!actionChanged &&
      !childChanged &&
      !commandsChanged &&
      !menuChanged &&
      !shortcutsChanged &&
      !atomOptsChanged &&
      !optionsChanged &&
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
    onPointerDown: nextPtrDown,
    clearOnPointerDown: nextPtrDown == null && node.onPointerDown != null,
    onPointerMove: nextPtrMove,
    clearOnPointerMove: nextPtrMove == null && node.onPointerMove != null,
    onPointerUp: nextPtrUp,
    clearOnPointerUp: nextPtrUp == null && node.onPointerUp != null,
    onHover: nextHover,
    clearOnHover: nextHover == null && node.onHover != null,
    onDrop: nextDrop,
    clearOnDrop: nextDrop == null && node.onDrop != null,
    dragSource: nextDragSource,
    clearDragSource: nextDragSource == null && node.dragSource != null,
    atomOptions: atomOptsChanged ? nestedOpts.map : null,
    options: optionsChanged
        ? List<Map<String, Object?>>.unmodifiable(cleanOptions)
        : null,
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

const Set<String> _nestedActionKeys = <String>{
  'action',
  'onTap',
  'onClick',
  'onSelect',
  'onSecondaryTap',
  'onMiddleTap',
  'onDoubleTap',
  'onLongPress',
  'onChanged',
  'onScrollUp',
  'onScrollDown',
  'onSubmit',
  'onHoverEnter',
  'onHoverExit',
  'onPointerDown',
  'onPointerMove',
  'onPointerUp',
  'onHover',
  'onDrop',
};

({Map<String, Object?> map, bool changed}) _sanitizeNestedActionMap(
  Map<String, Object?> input,
  Set<String> grantedPermissions,
  List<String> diagnostics, {
  required String nodeId,
  required String slot,
  String? ownerPackId,
}) {
  if (input.isEmpty) return (map: input, changed: false);
  var changed = false;
  final out = <String, Object?>{};
  for (final e in input.entries) {
    final k = e.key;
    final v = e.value;
    if (k == 'dragSource' && v is Map && v.isNotEmpty) {
      final dragActionId = v['clipboardItemId'] is num
          ? 'clipboard.start_drag'
          : 'clipboard.set_text';
      final hasClipWrite =
          ShellActionDispatcher.isAllowedForScript(
            dragActionId,
            grantedPermissions,
            callerPackId: ownerPackId,
          ) ||
          grantedPermissions.contains('clipboard.write');
      if (!hasClipWrite) {
        diagnostics.add(
          'Stripped unpermitted $slot.dragSource ($dragActionId) on node "$nodeId"',
        );
        changed = true;
        continue;
      }
    }
    if (_nestedActionKeys.contains(k)) {
      final act = KitModAction.fromJson(v);
      final env = act?.toEnvelope();
      if (env != null &&
          !ShellActionDispatcher.isAllowedForScript(
            env.canonicalId,
            grantedPermissions,
            callerPackId: ownerPackId,
            params: env.params,
          )) {
        diagnostics.add(
          'Stripped unpermitted $slot.$k action "${env.canonicalId}" on node "$nodeId"',
        );
        changed = true;
        continue;
      }
    }
    if (v is Map) {
      final inner = <String, Object?>{
        for (final ie in v.entries)
          if (ie.key is String) ie.key as String: ie.value,
      };
      final cleaned = _sanitizeNestedActionMap(
        inner,
        grantedPermissions,
        diagnostics,
        nodeId: nodeId,
        slot: '$slot.$k',
        ownerPackId: ownerPackId,
      );
      if (cleaned.changed) changed = true;
      out[k] = cleaned.map;
    } else if (v is List) {
      var listChanged = false;
      final nextList = <Object?>[];
      for (final item in v) {
        if (item is Map) {
          final inner = <String, Object?>{
            for (final ie in item.entries)
              if (ie.key is String) ie.key as String: ie.value,
          };
          final cleaned = _sanitizeNestedActionMap(
            inner,
            grantedPermissions,
            diagnostics,
            nodeId: nodeId,
            slot: '$slot.$k[]',
            ownerPackId: ownerPackId,
          );
          if (cleaned.changed) listChanged = true;
          nextList.add(cleaned.map);
        } else {
          nextList.add(item);
        }
      }
      if (listChanged) changed = true;
      out[k] = listChanged ? List<Object?>.unmodifiable(nextList) : v;
    } else {
      out[k] = v;
    }
  }
  return (
    map: changed ? Map<String, Object?>.unmodifiable(out) : input,
    changed: changed,
  );
}

const Set<String> _safePerOutputOverrideKeys = <String>{
  'enabled',
  'placement',
  'lifecycle',
  'chrome',
  'config',
};

/// Sanitizes declarative [KitModDataSource] entries emitted by a script
/// manifest or surface against [grantedPermissions] and SSRF URI rules.
List<KitModDataSource> sanitizeScriptDataSources(
  List<KitModDataSource> sources,
  Set<String> grantedPermissions,
  List<String> diagnostics, {
  String ownerId = 'manifest',
}) {
  if (sources.isEmpty) return sources;
  final allowShell =
      grantedPermissions.contains('*') ||
      grantedPermissions.contains('system.exec');
  final allowHttp =
      grantedPermissions.contains('*') ||
      grantedPermissions.contains('network.http');
  final out = <KitModDataSource>[];
  var changed = false;
  for (final ds in sources) {
    if (ds.kind == KitModDataSourceKind.shell) {
      if (!allowShell) {
        diagnostics.add(
          'Stripped unpermitted shell dataSource "${ds.id}" on "$ownerId" (requires system.exec)',
        );
        changed = true;
        continue;
      }
    } else if (ds.kind == KitModDataSourceKind.http) {
      if (!allowHttp) {
        diagnostics.add(
          'Stripped unpermitted http dataSource "${ds.id}" on "$ownerId" (requires network.http)',
        );
        changed = true;
        continue;
      }
      final uri = Uri.tryParse(ds.url.trim());
      final check = uri == null
          ? (allowed: false, reason: 'Invalid URL "${ds.url}"')
          : validateScriptHttpUri(uri, permissions: grantedPermissions);
      if (!check.allowed) {
        diagnostics.add(
          'Stripped blocked http dataSource "${ds.id}" on "$ownerId": ${check.reason}',
        );
        changed = true;
        continue;
      }
    }
    out.add(ds);
  }
  return changed ? List<KitModDataSource>.unmodifiable(out) : sources;
}

/// Sanitizes all actions, `dataSources`, and `perOutputOverrides` in a
/// [ShellSurfaceSpec] (`root`, `subpages`, `states`) against [permissions].
ShellSurfaceSpec sanitizeScriptSurfaceActions(
  ShellSurfaceSpec surface,
  Set<String> permissions,
  List<String> diagnostics, {
  String? ownerPackId,
}) {
  final cleanRoot = sanitizeScriptModNode(
    surface.root,
    permissions,
    diagnostics,
    ownerPackId: ownerPackId,
  );
  final cleanSubpages = <String, ShellPanelSubpageSpec>{};
  for (final e in surface.subpages.entries) {
    final cleaned = sanitizeScriptModNode(
      e.value.root,
      permissions,
      diagnostics,
      ownerPackId: ownerPackId,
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
      ownerPackId: ownerPackId,
    );
  }
  final cleanSources = sanitizeScriptDataSources(
    surface.dataSources,
    permissions,
    diagnostics,
    ownerId: surface.id,
  );
  final cleanOverrides = <String, Map<String, Object?>>{};
  for (final entry in surface.perOutputOverrides.entries) {
    final outPatch = <String, Object?>{};
    for (final kv in entry.value.entries) {
      if (!_safePerOutputOverrideKeys.contains(kv.key)) {
        diagnostics.add(
          'Stripped unsafe perOutputOverrides["${entry.key}"].${kv.key} on surface "${surface.id}"',
        );
        continue;
      }
      if (kv.key == 'config' && kv.value is Map) {
        final cfgMap = <String, Object?>{
          for (final ce in (kv.value as Map).entries)
            if (ce.key is String) ce.key as String: ce.value,
        };
        outPatch['config'] = _sanitizeNestedActionMap(
          cfgMap,
          permissions,
          diagnostics,
          nodeId: surface.id,
          slot: 'perOutputOverrides.${entry.key}.config',
          ownerPackId: ownerPackId,
        ).map;
      } else {
        outPatch[kv.key] = kv.value;
      }
    }
    if (outPatch.isNotEmpty) {
      cleanOverrides[entry.key] = Map<String, Object?>.unmodifiable(outPatch);
    }
  }
  return surface.copyWith(
    dataSources: cleanSources,
    root: cleanRoot,
    subpages: Map<String, ShellPanelSubpageSpec>.unmodifiable(cleanSubpages),
    states: Map<String, KitModNode>.unmodifiable(cleanStates),
    perOutputOverrides: Map<String, Map<String, Object?>>.unmodifiable(
      cleanOverrides,
    ),
  );
}
