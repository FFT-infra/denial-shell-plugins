/// Pure-Dart `ShellSurfaceSpec` multi-page & edge-dock exporter and QuickJS
/// extension pack generator for Studio 2.0.
///
/// Kept free of Flutter imports so schema round-trips and disk pack exports
/// can be verified directly under standalone `dart`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';

/// Builds a complete, schema-valid [ShellSurfaceSpec] from [mod], supporting
/// role selection, layer, edge docking, dimensions, chrome, and multi-page
/// `subpages`.
ShellSurfaceSpec buildExportableShellSurfaceSpec({
  required KitModSpec mod,
  String? surfaceId,
  String slot = '',
  ShellSurfaceRole role = ShellSurfaceRole.panel,
  ShellSurfaceLayerSpec? layer,
  ShellSurfaceEdge edge = ShellSurfaceEdge.top,
  ShellPlacementMode? placementMode,
  ShellSurfaceAnchor? anchor,
  double? width,
  double? height,
  double thickness = 36,
  ShellSurfaceMaterial material = ShellSurfaceMaterial.liquidGlass,
  double cornerRadius = 18,
  double padding = 12,
  ShellEdgeAttachment? edgeAttachment,
  Map<String, ShellPanelSubpageSpec> subpages =
      const <String, ShellPanelSubpageSpec>{},
  KitModHost? hostOverride,
}) {
  final cleanId = (surfaceId ?? '').trim().isNotEmpty
      ? surfaceId!.trim()
      : mod.id;
  final cleanSlot = slot.trim();
  final resolvedHost =
      hostOverride ?? _hostForRole(role, mod.hosts);
  final rootNode = mod.rootFor(resolvedHost);

  final effectiveMode =
      placementMode ??
      ((role == ShellSurfaceRole.bar || role == ShellSurfaceRole.dock)
          ? ShellPlacementMode.edge
          : ShellPlacementMode.anchor);

  final ShellSurfacePlacementSpec placement;
  if (effectiveMode == ShellPlacementMode.edge) {
    final safeThick = thickness.isFinite ? thickness.clamp(20.0, 512.0) : 36.0;
    placement = ShellSurfacePlacementSpec.edge(
      edge: edge,
      thickness: safeThick.toDouble(),
      lengthMode: role == ShellSurfaceRole.dock
          ? ShellSurfaceLengthMode.content
          : ShellSurfaceLengthMode.full,
      width: width,
      height: height,
      insets: const ShellSurfaceInsets.all(0),
    );
  } else {
    final resolvedAnchor = anchor ?? _anchorForRoleAndEdge(role, edge);
    placement = ShellSurfacePlacementSpec.anchor(
      anchor: resolvedAnchor,
      width: width ?? (role == ShellSurfaceRole.drawer ? 380 : 340),
      height: height,
      insets: const ShellSurfaceInsets.all(12),
    );
  }

  final resolvedAttachment =
      edgeAttachment ??
      (effectiveMode == ShellPlacementMode.edge
          ? _edgeAttachmentFor(edge)
          : ShellEdgeAttachment.none);

  final chrome = ShellSurfaceChromeSpec(
    material: material,
    cornerRadius: cornerRadius.clamp(0.0, 128.0).toDouble(),
    padding: padding.clamp(0.0, 128.0).toDouble(),
    edgeAttachment: resolvedAttachment,
  );

  final lifecycle = ShellSurfaceLifecycleSpec(
    reserveWorkArea: role == ShellSurfaceRole.bar,
    dismissOnOutsideTap:
        role == ShellSurfaceRole.panel || role == ShellSurfaceRole.drawer,
  );

  final cleanedSubpages = <String, ShellPanelSubpageSpec>{
    for (final entry in subpages.entries)
      if (entry.key.trim().isNotEmpty) entry.key.trim(): entry.value,
  };

  return ShellSurfaceSpec(
    id: cleanId,
    slot: cleanSlot,
    role: role,
    layer: layer ?? role.defaultLayer,
    enabled: true,
    placement: placement,
    lifecycle: lifecycle,
    chrome: chrome,
    initialState: mod.initialState,
    dataSources: mod.dataSources,
    root: rootNode,
    subpages: Map<String, ShellPanelSubpageSpec>.unmodifiable(cleanedSubpages),
  );
}

/// Serializes [surface] to pretty-printed JSON (`ShellSurfaceSpec` JSON by
/// default, or a complete `ShellManifest` wrapper when [asFullManifest] is true).
String exportSurfaceBundleJson(
  ShellSurfaceSpec surface, {
  bool asFullManifest = false,
  String? manifestId,
  String? manifestName,
  String? manifestZhName,
}) {
  const encoder = JsonEncoder.withIndent('  ');
  if (!asFullManifest) {
    return '${encoder.convert(surface.toJson())}\n';
  }
  final mid = (manifestId ?? '').trim().isNotEmpty
      ? manifestId!.trim()
      : surface.id;
  final manifest = ShellManifest(
    id: mid,
    name: manifestName ?? surface.id,
    zhName: manifestZhName ?? manifestName ?? surface.id,
    surfaces: <ShellSurfaceSpec>[surface],
  );
  return '${manifest.toJsonString()}\n';
}

/// Exports [surface] as a ready-to-run QuickJS extension pack under
/// `<rootDirectory>/extensions/<packId>/` (`package.json`, `surfaces.json`,
/// and `index.js`) with minimal required permissions declared.
ScriptCloneResult exportSurfaceExtensionPackToDisk({
  required Directory rootDirectory,
  required ShellSurfaceSpec surface,
  required String packId,
  String? name,
  String? zhName,
  List<String>? extraPermissions,
}) {
  final sanitizedId = packId
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
  if (sanitizedId.isEmpty ||
      sanitizedId.contains('/') ||
      sanitizedId.contains('..')) {
    throw ArgumentError.value(packId, 'packId', 'Invalid extension pack id');
  }
  final extDir = Directory('${rootDirectory.path}/extensions')
    ..createSync(recursive: true);
  final packDir = Directory('${extDir.path}/$sanitizedId')
    ..createSync(recursive: true);

  final dummyManifest = ShellManifest(
    id: sanitizedId,
    name: name ?? sanitizedId,
    zhName: zhName ?? name ?? sanitizedId,
    surfaces: <ShellSurfaceSpec>[surface],
  );
  final requiredPerms = <String>{
    ...collectRequiredManifestPermissions(dummyManifest),
    if (extraPermissions != null) ...extraPermissions,
  }.toList()..sort();

  final displayName = (name ?? '').trim().isNotEmpty
      ? name!.trim()
      : sanitizedId;
  final displayZh = (zhName ?? '').trim().isNotEmpty
      ? zhName!.trim()
      : displayName;

  final pkg = <String, Object?>{
    'id': sanitizedId,
    'name': displayName,
    'zhName': displayZh,
    'mode': 'widget',
    'main': 'index.js',
    'enabled': true,
    'permissions': requiredPerms,
    'contributes': <String, Object?>{
      'modes': <String>['widget'],
      if (surface.slot.isNotEmpty) 'panels': <String>[surface.slot],
    },
  };

  final topics = extractKitModTopics(surface.root).topics.toList()..sort();
  if (topics.isEmpty) {
    topics.addAll(const <String>['time', 'palette']);
  }

  const encoder = JsonEncoder.withIndent('  ');
  final indexJs = '''
// Generated by Denial Studio 2.0 Surface Exporter.
var surfaceSpec = require('./surfaces.json');

bus.subscribe(${jsonEncode(topics)});

module.exports = function (ctx) {
  return {
    surfaces: [surfaceSpec]
  };
};
''';

  _writeAtomic('${packDir.path}/package.json', '${encoder.convert(pkg)}\n');
  _writeAtomic(
    '${packDir.path}/surfaces.json',
    '${encoder.convert(surface.toJson())}\n',
  );
  _writeAtomic('${packDir.path}/index.js', indexJs);

  return ScriptCloneResult(
    packId: sanitizedId,
    directoryPath: packDir.path,
    files: const <String>['package.json', 'surfaces.json', 'index.js'],
  );
}

void _writeAtomic(String path, String contents) {
  final target = File(path);
  final tmp = File(
    '$path.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    tmp.writeAsStringSync(contents, flush: true);
    tmp.renameSync(target.path);
  } catch (_) {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } catch (_) {}
    }
    target.writeAsStringSync(contents, flush: true);
  }
}

KitModHost _hostForRole(ShellSurfaceRole role, Set<KitModHost> available) {
  final preferred = switch (role) {
    ShellSurfaceRole.bar => KitModHost.bar,
    ShellSurfaceRole.dock => KitModHost.dock,
    ShellSurfaceRole.drawer => KitModHost.drawer,
    ShellSurfaceRole.island => KitModHost.island,
    ShellSurfaceRole.desktopLayer => KitModHost.widget,
    _ => KitModHost.controlCenter,
  };
  if (available.contains(preferred)) return preferred;
  return available.isNotEmpty ? available.first : preferred;
}

ShellSurfaceAnchor _anchorForRoleAndEdge(
  ShellSurfaceRole role,
  ShellSurfaceEdge edge,
) {
  if (role == ShellSurfaceRole.drawer) {
    return switch (edge) {
      ShellSurfaceEdge.left => ShellSurfaceAnchor.leftFullHeight,
      ShellSurfaceEdge.right => ShellSurfaceAnchor.rightFullHeight,
      ShellSurfaceEdge.top => ShellSurfaceAnchor.topCenter,
      ShellSurfaceEdge.bottom => ShellSurfaceAnchor.bottomCenter,
    };
  }
  return switch (edge) {
    ShellSurfaceEdge.top => ShellSurfaceAnchor.topCenter,
    ShellSurfaceEdge.bottom => ShellSurfaceAnchor.bottomCenter,
    ShellSurfaceEdge.left => ShellSurfaceAnchor.leftCenter,
    ShellSurfaceEdge.right => ShellSurfaceAnchor.rightCenter,
  };
}

ShellEdgeAttachment _edgeAttachmentFor(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => ShellEdgeAttachment.topEdge,
  ShellSurfaceEdge.bottom => ShellEdgeAttachment.bottomEdge,
  ShellSurfaceEdge.left => ShellEdgeAttachment.leftEdge,
  ShellSurfaceEdge.right => ShellEdgeAttachment.rightEdge,
};
