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
    'taskbar',
    'omarchy',
    'capsule',
    'material',
  ];

  // 1. All 5 flagship shell profiles resolve primaryPanel; declarative
  //    control-center profiles have distinct layoutScopes and pagination rules,
  //    while material (Dux Shell) mounts its dedicated `dux.control_center` atom.
  final scopes = <String>{};
  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolveActive(id);
    _expect(manifest != null, 'manifest $id resolves');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    _expect(cc != null, 'manifest $id has primaryPanel');
    if (id == 'material') {
      _expect(
        cc!.root.kind == KitModNodeKind.atom &&
            cc.root.atomId == 'panel.tile_grid_2d',
        'manifest material primaryPanel mounts panel.tile_grid_2d atom',
      );
      continue;
    }
    final grid = _findControlsGrid(cc!.root);
    _expect(grid != null, 'manifest $id primaryPanel has controls grid');
    if (id == 'taskbar') {
      // Windows 11 24H2 Quick Settings uses smooth vertical scrolling without
      // pagination dots.
      _expect(
        grid!.atomOptions['paginated'] != true &&
            (grid.atomOptions['maxGridHeight'] as num? ?? 0) > 0,
        'manifest taskbar CC grid uses Win11 24H2 vertical scroll without pagination dots',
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
      'manifest $id layoutScope "$scope" is unique across declarative profiles',
    );
  }
  _expect(scopes.length == 4, 'expected 4 distinct declarative CC layoutScopes');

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
