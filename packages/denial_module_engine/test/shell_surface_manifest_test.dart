import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_surface_manifest_test failed: $message');
  }
}

void _collectAtomIds(KitModNode node, Set<String> out) {
  if (node.atomId.isNotEmpty) out.add(node.atomId);
  for (final child in node.children) {
    _collectAtomIds(child, out);
  }
  if (node.popoverContent != null) {
    _collectAtomIds(node.popoverContent!, out);
  }
}

void main() {
  registerCoreShellManifests();

  // 1. JSON round-trip preserves anchors, edge attachments, subpages, and
  //    ScreenCorners without data loss.
  for (final manifest in <ShellManifest>[
    dmsShellManifest,
    noctaliaShellManifest,
    caelestiaShellManifest,
  ]) {
    final encoded = manifest.toJsonString();
    final parsed = ShellManifest.fromJson(jsonDecode(encoded));
    _expect(parsed != null, '${manifest.id} decodes cleanly');
    _expect(parsed!.id == manifest.id, '${manifest.id} preserves id');
    _expect(
      parsed.screenCorners.enabled == manifest.screenCorners.enabled &&
          parsed.screenCorners.radius == manifest.screenCorners.radius,
      '${manifest.id} preserves screenCorners',
    );
    _expect(
      parsed.surfaces.length == manifest.surfaces.length,
      '${manifest.id} preserves surface count',
    );
    final orig = manifest.surfaceForSlot('primaryPanel');
    final copy = parsed.surfaceForSlot('primaryPanel');
    _expect(orig != null && copy != null, '${manifest.id} has primaryPanel');
    _expect(orig!.id == copy!.id, '${manifest.id} preserves surface id');
    _expect(
      orig.anchor == copy.anchor &&
          orig.edgeAttachment == copy.edgeAttachment &&
          orig.material == copy.material,
      '${manifest.id} preserves placement & material',
    );
    _expect(
      copy.subpages.containsKey('wifi') && copy.subpages.containsKey('audio'),
      '${manifest.id} preserves drill-in subpages',
    );

    // Structural guard against duplicate top/bottom chrome in one panel.
    final atomIds = <String>{};
    _collectAtomIds(orig.root, atomIds);
    _expect(
      !(atomIds.contains('system.header') && atomIds.contains('power.bar')),
      '${manifest.id} must not render duplicate header and footer bars',
    );
  }

  // 2. Generic slot lookup yields distinct anchors per manifest while leaving
  //    macOS untouched on its baseline for Stage 2.
  final dmsPanel = shellManifestRegistry.resolveSurfaceForSlot(
    'dms',
    'primaryPanel',
  );
  _expect(
    dmsPanel?.anchor == ShellSurfaceAnchor.topCenter &&
        (dmsPanel?.width ?? 0) >= 700,
    'dms resolves top-center wide Bento panel',
  );
  final noctaliaPanel = shellManifestRegistry.resolveSurfaceForSlot(
    'noctalia',
    'primaryPanel',
  );
  _expect(
    noctaliaPanel?.anchor == ShellSurfaceAnchor.rightFullHeight &&
        shellManifestRegistry.resolve('noctalia')?.screenCorners.enabled == true,
    'noctalia resolves right full-height drawer + screenCorners',
  );
  final caelestiaPanel = shellManifestRegistry.resolveSurfaceForSlot(
    'caelestia',
    'primaryPanel',
  );
  _expect(
    caelestiaPanel?.anchor == ShellSurfaceAnchor.leftFullHeight &&
        shellManifestRegistry.resolve('caelestia')?.screenCorners.enabled ==
            true,
    'caelestia resolves left full-height drawer + screenCorners',
  );
  _expect(
    shellManifestRegistry.resolveSurfaceForSlot('mac', 'primaryPanel') == null,
    'mac stays unregistered until Stage 3+ migration',
  );

  // 3. External ShellSurfaceRuntimeStore subpage stack works per surfaceId.
  shellSurfaceRuntime.clearSubpages('dms.dankdash');
  _expect(shellSurfaceRuntime.activeSubpage('dms.dankdash') == null, 'initially root');
  shellSurfaceRuntime.pushSubpage('dms.dankdash', 'wifi');
  shellSurfaceRuntime.pushSubpage('dms.dankdash', 'audio');
  _expect(
    shellSurfaceRuntime.activeSubpage('dms.dankdash') == 'audio',
    'tracks top of subpage stack',
  );
  _expect(shellSurfaceRuntime.popSubpage('dms.dankdash'), 'pops back one level');
  _expect(
    shellSurfaceRuntime.activeSubpage('dms.dankdash') == 'wifi',
    'restores previous subpage',
  );
  _expect(shellSurfaceRuntime.popSubpage('dms.dankdash'), 'pops to root');
  _expect(
    shellSurfaceRuntime.activeSubpage('dms.dankdash') == null &&
        !shellSurfaceRuntime.popSubpage('dms.dankdash'),
    'root stack is empty',
  );
}
