import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_widgets.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('e2_cc_pagination_and_registry_test failed: $message');
  }
}

KitModNode? _findControlsGrid(KitModNode node) {
  if (node.kind == KitModNodeKind.tileGrid &&
      node.atomOptions['binding'] == 'controls') {
    return node;
  }
  for (final child in node.children) {
    final hit = _findControlsGrid(child);
    if (hit != null) return hit;
  }
  return null;
}

void main() {
  registerCoreShellManifests();

  const synthScrollId = 'synth_scroll_cc';
  final synthScrollManifest = ShellManifest(
    id: synthScrollId,
    fallbackManifestId: 'mac',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'synth.quick_settings',
        slot: 'primaryPanel',
        role: ShellSurfaceRole.panel,
        root: KitModNode(
          id: 'synth_qs_grid',
          kind: KitModNodeKind.tileGrid,
          columns: 3,
          atomOptions: <String, Object?>{
            'binding': 'controls',
            'layoutScope': 'synth_scroll_cc',
            'paginated': false,
            'maxGridHeight': 240.0,
          },
        ),
      ),
    ],
  );
  shellManifestRegistry.registerBuiltin(synthScrollManifest);

  const allManifestIds = <String>[
    'mac',
    synthScrollId,
  ];

  // 1. Core mac manifest enables pagination and synthetic scrollable manifest
  //    opts into vertical scroll without pagination dots; layoutScopes are unique.
  final scopes = <String>{};
  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolveActive(id);
    _expect(manifest != null, 'manifest $id resolves');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    _expect(cc != null, 'manifest $id has primaryPanel');
    final grid = _findControlsGrid(cc!.root);
    _expect(grid != null, 'manifest $id primaryPanel has controls grid');
    if (id == synthScrollId) {
      // Scrollable Quick Settings uses smooth vertical scrolling without
      // pagination dots.
      _expect(
        grid!.atomOptions['paginated'] != true &&
            (grid.atomOptions['maxGridHeight'] as num? ?? 0) > 0,
        'manifest $id CC grid uses vertical scroll without pagination dots',
      );
    } else {
      _expect(
        grid!.atomOptions['paginated'] == true,
        'manifest $id CC grid enables pagination',
      );
    }
    final scope = grid.atomOptions['layoutScope']?.toString().trim() ?? '';
    _expect(scope.isNotEmpty, 'manifest $id CC grid has non-empty layoutScope');
    _expect(
      scopes.add(scope),
      'manifest $id layoutScope "$scope" is unique across checked profiles',
    );
  }
  _expect(scopes.length == 2, 'expected 2 distinct layoutScopes');

  // 2. KitWidgetRegistry includes lyrics, spectrum, and media/cpu option schemas.
  final reg = KitWidgetRegistry();
  final media = reg.byId('media');
  final cpu = reg.byId('cpu');
  final lyrics = reg.byId('lyrics');
  final spectrum = reg.byId('spectrum');
  _expect(
    media != null &&
        media.optionsSchema.any((o) => o.key == 'showArt') &&
        media.optionsSchema.any((o) => o.key == 'showProgress') &&
        media.optionsSchema.any((o) => o.key == 'compactControls'),
    'media widget exposes showArt/showProgress/compactControls options',
  );
  _expect(
    cpu != null &&
        cpu.optionsSchema.any((o) => o.key == 'pollMs') &&
        cpu.optionsSchema.any((o) => o.key == 'showGpu') &&
        cpu.optionsSchema.any((o) => o.key == 'showTemp') &&
        cpu.optionsSchema.any((o) => o.key == 'showSwap'),
    'cpu widget exposes pollMs/showGpu/showTemp/showSwap options',
  );
  _expect(
    lyrics != null &&
        lyrics.optionsSchema.any((o) => o.key == 'showTranslation') &&
        lyrics.optionsSchema.any((o) => o.key == 'fontSize'),
    'lyrics widget registered with optionsSchema',
  );
  _expect(
    spectrum != null &&
        spectrum.optionsSchema.any((o) => o.key == 'barCount') &&
        spectrum.optionsSchema.any((o) => o.key == 'mirror'),
    'spectrum widget registered with optionsSchema',
  );
}
