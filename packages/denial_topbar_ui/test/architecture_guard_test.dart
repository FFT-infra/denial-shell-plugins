import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Enforces `denial_topbar_ui` runtime, single-core, & widget invariants
/// (repo-wide layer DAG, raw `Process.*`, `ref.read` in `dispose()`, retired
/// paths, and version pins run in `tools/check_arch.dart`):
/// 1. No duplicate `useCustomShell` capability checks outside SSOT.
/// 2. Every [KitShellArchetype] has built-in `primaryPanel` (with all 13
///    subpages) & `notificationPanel` surfaces in [shellManifestRegistry].
/// 3. Legacy dual-track panel files stay deleted and [KitModPanelCallbacks]
///    carries zero Dart closures.
/// 4. Canonical `MacRow`, `Reveal`, and `CcCapsuleTile` focus/clip invariants
///    remain intact.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_topbar_ui');
  }

  final duplicateCustomCheck = RegExp(
    r'archetype\s*!=\s*KitShellArchetype\.macos\s*&&\s*archetype\s*!=\s*KitShellArchetype\.denial',
  );

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !duplicateCustomCheck.hasMatch(text),
      '${entity.path} must use KitShellArchetype.usesCustomControlCenter',
    );
  }

  registerCoreShellManifests();
  const requiredSubpages = <String>[
    'wifi',
    'bluetooth',
    'sound',
    'display',
    'battery',
    'powermode',
    'media',
    'caffeine',
    'timer',
    'clipboard',
    'input',
    'shortcuts',
    'vitals',
  ];
  for (final arch in KitShellArchetype.values) {
    final cc = shellManifestRegistry.resolveSurfaceForSlot(
      arch.name,
      'primaryPanel',
      fallbackArchetype: arch.name,
    );
    final nc = shellManifestRegistry.resolveSurfaceForSlot(
      arch.name,
      'notificationPanel',
      fallbackArchetype: arch.name,
    );
    _expect(
      cc != null && cc.root.children.isNotEmpty,
      'shellManifestRegistry missing primaryPanel for ${arch.name}',
    );
    for (final subId in requiredSubpages) {
      _expect(
        cc!.subpages.containsKey(subId),
        'primaryPanel for ${arch.name} missing required subpage "$subId"',
      );
    }
    _expect(
      nc != null && nc.root.children.isNotEmpty,
      'shellManifestRegistry missing notificationPanel for ${arch.name}',
    );
  }

  const deletedLegacyPaths = <String>[
    'lib/src/panels/control_center.dart',
    'lib/src/panels/cc_tile_shell.dart',
    'lib/src/panels/cc_tiles.dart',
    'lib/src/panels/notification_center.dart',
    '../denial_module_engine/lib/preset_panel_packs.dart',
  ];
  for (final path in deletedLegacyPaths) {
    _expect(
      !File(path).existsSync(),
      'Retired dual-track file must remain deleted: $path',
    );
  }

  final modAtoms = File(
    '../denial_module_engine/lib/mod_atoms.dart',
  ).readAsStringSync();
  final cbMatch = RegExp(
    r'class KitModPanelCallbacks\b[\s\S]*?\n\}',
  ).firstMatch(modAtoms);
  _expect(cbMatch != null, 'KitModPanelCallbacks class not found');
  final cbSource = cbMatch!.group(0)!;
  for (final forbidden in const <String>[
    'VoidCallback',
    'ValueChanged',
    'WidgetBuilder',
    'Function(',
    'nativeCcGridBuilder',
    'nativeNcFeedBuilder',
    'nativeNcWidgetsBuilder',
  ]) {
    _expect(
      !cbSource.contains(forbidden),
      'KitModPanelCallbacks must not carry closures/builders ($forbidden)',
    );
  }

  final macKit = File('../denial_design/lib/mac_kit.dart').readAsStringSync();
  _expect(
    macKit.contains('shape: rowRadius') && macKit.contains('ringInside: true'),
    'MacRow must pass shape: rowRadius and ringInside: true to Pressable so focus rings never clip in Reveal/_Scroll',
  );
  _expect(
    macKit.contains('clipBehavior: _settledOpen ? Clip.none : Clip.hardEdge'),
    'Reveal must stop clipping once settled open so focus rings are not chopped off',
  );

  final ccTiles = File(
    'lib/src/panels/cc_tile_primitives.dart',
  ).readAsStringSync();
  _expect(
    !ccTiles.contains('BorderRadius.horizontal('),
    'CcCapsuleTile must not split keyboard focus into a clipped half-pill Pressable inside CcTileSurface',
  );
  _expect(
    ccTiles.contains('focusable: false'),
    'Nested pointer-only Pressable sub-targets inside CcCapsuleTile and CcSliderTile must set focusable: false',
  );
}
