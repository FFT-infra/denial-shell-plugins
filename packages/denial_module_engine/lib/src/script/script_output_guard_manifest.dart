part of 'script_output_guard.dart';

/// Extracts and permission-sanitizes `dashTabs` nodes from a widget extension's
/// `render()` output.
List<KitModNode> extractAndSanitizeScriptDashTabs({
  required Object? rawOutput,
  required Set<String> grantedPermissions,
  required List<String> diagnostics,
  String? ownerPackId,
}) {
  if (rawOutput is! Map || rawOutput['dashTabs'] is! List) {
    return const <KitModNode>[];
  }
  final out = <KitModNode>[];
  for (final raw in rawOutput['dashTabs'] as List) {
    if (raw is! Map) continue;
    final m = <String, Object?>{
      for (final e in raw.entries)
        if (e.key is String) e.key as String: e.value,
    };
    final KitModNode parsed;
    if (m['kind'] is String) {
      parsed = KitModNode.fromJson(m);
    } else {
      final id = (m['id'] ?? 'tab_${out.length}').toString();
      final label = (m['label'] ?? m['title'] ?? m['text'] ?? id).toString();
      final zhLabel =
          (m['zhLabel'] ?? m['zhTitle'] ?? m['zhText'] ?? '').toString();
      final rootRaw = m['root'] ?? m['content'];
      final child = rootRaw is Map ? KitModNode.fromJson(rootRaw) : null;
      parsed = KitModNode(
        id: id,
        kind: KitModNodeKind.column,
        text: label,
        zhText: zhLabel,
        children: child != null ? <KitModNode>[child] : const <KitModNode>[],
      );
    }
    out.add(
      sanitizeScriptModNode(
        parsed,
        grantedPermissions,
        diagnostics,
        ownerPackId: ownerPackId,
      ),
    );
  }
  return List<KitModNode>.unmodifiable(out);
}

/// Validates a `mode: "shell"` output through [ShellManifestGuard], enforces
/// script action permissions, and incrementally patches [previous] via
/// [patchShellManifest] / [patchShellSurface] when updating an active shell.
({ShellManifest? manifest, List<String> diagnostics, String? error})
validateScriptShellManifest({
  required Object? rawOutput,
  required ScriptPackMeta pack,
  required List<KitPartOption> settingsSchema,
  Map<String, Object?>? settingsBlueprint,
  required ShellManifest? Function(String id) resolveFallback,
  Set<String>? grantedPermissions,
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
  final rawBlueprint = normalized['settingsBlueprint'] ?? settingsBlueprint;
  final sanitizedBp = sanitizeScriptSettingsBlueprint(
    rawBlueprint,
    diagnostics,
  );
  if (sanitizedBp != null) {
    normalized['settingsBlueprint'] = sanitizedBp.toJson();
  } else {
    normalized.remove('settingsBlueprint');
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

  final effectivePerms = grantedPermissions ?? pack.permissions;
  final guardedManifestSources = sanitizeScriptDataSources(
    parsed.manifest!.dataSources,
    effectivePerms,
    diagnostics,
    ownerId: pack.id,
  );
  final guardedSurfaces = <ShellSurfaceSpec>[
    for (final s in parsed.manifest!.surfaces)
      sanitizeScriptSurfaceActions(
        s,
        effectivePerms,
        diagnostics,
        ownerPackId: pack.id,
      ),
  ];
  var nextManifest = parsed.manifest!.copyWith(
    dataSources: guardedManifestSources,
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
      final json = s.toJson();
      if (prevIds.contains(s.id)) {
        json['dataSources'] = <Object?>[for (final d in s.dataSources) d.toJson()];
        json['perOutputOverrides'] = s.perOutputOverrides;
        surfacePatches[s.id] = json;
      } else {
        added.add(json);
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
      appearance: nextManifest.appearance,
      fallbackManifestId: nextManifest.fallbackManifestId,
      settingsSchema: nextManifest.settingsSchema,
      settingsBlueprint: nextManifest.settingsBlueprint,
    );
  }

  return (manifest: nextManifest, diagnostics: diagnostics, error: null);
}

Map<String, Object?> _normalizeScriptPanelCandidate(
  Map raw, {
  required ScriptPackMeta pack,
  required int panelIndex,
  String? slotHint,
}) {
  final m = <String, Object?>{
    for (final e in raw.entries)
      if (e.key is String) e.key as String: e.value,
  };
  final rawSlot = (m['slot']?.toString().trim() ?? '');
  final resolvedSlot = rawSlot.isNotEmpty
      ? rawSlot
      : ((slotHint != null && slotHint.trim().isNotEmpty)
            ? slotHint.trim()
            : (panelIndex < pack.contributions.panelSlots.length
                  ? pack.contributions.panelSlots[panelIndex].trim()
                  : ''));
  final defaultId = resolvedSlot.isNotEmpty
      ? 'script.${pack.id}.panel.$resolvedSlot'
      : 'script.${pack.id}.panel_$panelIndex';

  // Bare `ui.*` node returned as a panel value gets standard anchored panel
  // placement and chrome defaults.
  if (m['kind'] is String && m['root'] == null) {
    return <String, Object?>{
      'id': defaultId,
      'role': 'panel',
      'layer': 'aboveWindows',
      if (resolvedSlot.isNotEmpty) 'slot': resolvedSlot,
      'placement': const <String, Object?>{
        'mode': 'anchored',
        'edge': 'top',
        'width': 340,
      },
      'chrome': const <String, Object?>{
        'material': 'panel',
        'padding': 12,
      },
      'root': m,
    };
  }

  final rawRole = m['role']?.toString().trim() ?? '';
  if (rawRole.isEmpty) m['role'] = 'panel';
  final rawLayer = m['layer']?.toString().trim() ?? '';
  if (rawLayer.isEmpty) m['layer'] = 'aboveWindows';
  if (resolvedSlot.isNotEmpty && rawSlot.isEmpty) {
    m['slot'] = resolvedSlot;
  }
  final rawId = m['id']?.toString().trim() ?? '';
  if (rawId.isEmpty) {
    m['id'] = defaultId;
  }
  return m;
}

/// Validates and sanitizes surfaces returned by a `mode: "widget"` extension.
({List<ShellSurfaceSpec> surfaces, List<String> diagnostics, String? error})
validateScriptExtensionSurfaces({
  required Object? rawOutput,
  required ScriptPackMeta pack,
  Set<String>? grantedPermissions,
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
    var hasKnownSurfaceField = false;
    if (rawOutput['surfaces'] is List) {
      hasKnownSurfaceField = true;
      for (final item in rawOutput['surfaces'] as List) {
        if (item is Map) {
          final slot = item['slot']?.toString().trim() ?? '';
          if (slot.isNotEmpty && pack.contributions.panelSlots.contains(slot)) {
            rawList.add(
              _normalizeScriptPanelCandidate(
                item,
                pack: pack,
                panelIndex: rawList.length,
                slotHint: slot,
              ),
            );
            continue;
          }
        }
        rawList.add(item);
      }
    }

    final rawPanels = rawOutput['panels'];
    if (rawPanels is List) {
      hasKnownSurfaceField = true;
      for (var i = 0; i < rawPanels.length; i++) {
        final item = rawPanels[i];
        if (item is Map) {
          rawList.add(
            _normalizeScriptPanelCandidate(item, pack: pack, panelIndex: i),
          );
        } else {
          rawList.add(item);
        }
      }
    } else if (rawPanels is Map) {
      hasKnownSurfaceField = true;
      var panelIndex = 0;
      for (final entry in rawPanels.entries) {
        final slotKey = entry.key.toString().trim();
        final value = entry.value;
        if (slotKey.isEmpty) continue;
        if (value is Map) {
          rawList.add(
            _normalizeScriptPanelCandidate(
              value,
              pack: pack,
              panelIndex: panelIndex,
              slotHint: slotKey,
            ),
          );
        } else {
          diagnostics.add('Skipped non-object panel contribution "$slotKey"');
        }
        panelIndex++;
      }
    }

    if (!hasKnownSurfaceField) {
      if (rawOutput['root'] is Map) {
        final slot = rawOutput['slot']?.toString().trim() ?? '';
        if (slot.isNotEmpty && pack.contributions.panelSlots.contains(slot)) {
          rawList.add(
            _normalizeScriptPanelCandidate(
              rawOutput,
              pack: pack,
              panelIndex: 0,
              slotHint: slot,
            ),
          );
        } else {
          rawList.add(rawOutput);
        }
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
            'insets': <String, Object?>{
              'top': 16,
              'right': 16,
              'bottom': 16,
              'left': 16,
            },
          },
          'chrome': const <String, Object?>{
            'material': 'frameless',
            'padding': 0,
          },
          'root': rawOutput,
        });
      } else if (rawOutput['dashTabs'] is List ||
          rawOutput['services'] != null ||
          rawOutput['actions'] != null ||
          rawOutput['launcherSources'] != null ||
          rawOutput['launcherSource'] != null ||
          pack.contributions.hasAnyCapability) {
        // Extension contributes non-surface capabilities (dashTabs, services,
        // actions, or launcher sources) without mounting standalone surfaces.
        return (
          surfaces: const <ShellSurfaceSpec>[],
          diagnostics: diagnostics,
          error: null,
        );
      } else {
        return (
          surfaces: const <ShellSurfaceSpec>[],
          diagnostics: diagnostics,
          error:
              'Widget extension "${pack.id}" must return surface(s) or a ui node',
        );
      }
    }
  } else {
    return (
      surfaces: const <ShellSurfaceSpec>[],
      diagnostics: diagnostics,
      error: 'Widget extension "${pack.id}" returned unsupported output type',
    );
  }

  final effectivePerms = grantedPermissions ?? pack.permissions;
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
    final sanitized = sanitizeScriptSurfaceActions(
      parsed,
      effectivePerms,
      diagnostics,
      ownerPackId: pack.id,
    );
    final prev = prevById[sanitized.id];
    if (prev != null) {
      final baseDummy = ShellManifest(
        id: pack.id,
        surfaces: <ShellSurfaceSpec>[prev],
      );
      final patchJson = sanitized.toJson()
        ..['dataSources'] = <Object?>[
          for (final d in sanitized.dataSources) d.toJson(),
        ]
        ..['perOutputOverrides'] = sanitized.perOutputOverrides;
      final patched = patchShellSurface(baseDummy, sanitized.id, patchJson);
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
