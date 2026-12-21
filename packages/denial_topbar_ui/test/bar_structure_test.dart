import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_topbar_ui/src/bar_settings.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError(what);
}

void main() {
  for (final pill in BarPartPill.values) {
    _expect(BarPartPill.parse(pill.key) == pill, 'round-trips ${pill.key}');
  }
  _expect(
    BarPartPill.parse('unknown') == BarPartPill.none,
    'unknown partPill falls back to none',
  );

  final fromJson = BarSettings.fromJson(<String, Object?>{
    'partPill': 'tinted',
    'barHeight': 80,
    'concaveEdge': true,
    'islandNotch': true,
  });
  _expect(fromJson.partPill == BarPartPill.tinted, 'parses partPill');
  _expect(fromJson.barHeight == BarMetric.barHeightMax, 'clamps barHeight');
  _expect(fromJson.concaveEdge, 'parses concaveEdge');
  _expect(fromJson.islandNotch, 'parses islandNotch');

  final defaults = BarSettings.defaults;
  final capsuleFixture = ShellPreset(
    id: 'capsule',
    label: 'Capsule',
    look: 'mac',
    bar: <String, Object?>{
      'barHeight': 34,
      'shape': 'floating',
      'concaveEdge': false,
      'partPill': 'uniform',
    },
  );
  final materialFixture = ShellPreset(
    id: 'material',
    label: 'Material',
    look: 'mac',
    bar: <String, Object?>{
      'barHeight': 34,
      'shape': 'floating',
      'partPill': 'uniform',
    },
  );
  final capsule = defaults.withLayout(capsuleFixture.bar);
  _expect(
    capsule.barHeight == 34 &&
        capsule.shape == BarShape.floating &&
        !capsule.concaveEdge &&
        capsule.partPill == BarPartPill.uniform,
    'Capsule fixture applies verified structural layout',
  );
  final material = defaults.withLayout(materialFixture.bar);
  _expect(
    material.barHeight == 34 &&
        material.shape == BarShape.floating &&
        material.partPill == BarPartPill.uniform,
    'Material fixture applies verified structural layout',
  );
}
