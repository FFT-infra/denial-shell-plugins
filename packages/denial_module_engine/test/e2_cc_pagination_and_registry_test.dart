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

  const allManifestIds = <String>[
    'mac',
    'denial',
    'windows',
    'gnome',
    'plasma',
    'cosmic',
    'cutefish',
    'dms',
    'noctalia',
    'caelestia',
    'hyprpanel',
    'omarchy',
    'axshell',
    'clavis',
    'material',
  ];

  // 1. All 15 shell presets have paginated: true and 15 distinct layoutScopes.
  final scopes = <String>{};
  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolveActive(id);
    _expect(manifest != null, 'manifest $id resolves');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    _expect(cc != null, 'manifest $id has primaryPanel');
    final grid = _findControlsGrid(cc!.root);
    _expect(grid != null, 'manifest $id primaryPanel has controls grid');
    _expect(
      grid!.atomOptions['paginated'] == true,
      'manifest $id CC grid enables pagination',
    );
    final scope = grid.atomOptions['layoutScope']?.toString().trim() ?? '';
    _expect(scope.isNotEmpty, 'manifest $id CC grid has non-empty layoutScope');
    _expect(
      scopes.add(scope),
      'manifest $id layoutScope "$scope" is unique across all 15 presets',
    );
  }
  _expect(scopes.length == 15, 'expected 15 distinct layoutScopes');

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
