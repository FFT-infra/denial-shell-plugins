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
  final capsule = defaults.withLayout(ShellPreset.capsule.bar);
  _expect(
    capsule.barHeight == 34 &&
        capsule.shape == BarShape.floating &&
        !capsule.concaveEdge &&
        capsule.partPill == BarPartPill.uniform,
    'Capsule applies verified structural layout',
  );
  final material = defaults.withLayout(ShellPreset.material.bar);
  _expect(
    material.barHeight == 34 &&
        material.shape == BarShape.floating &&
        material.partPill == BarPartPill.uniform,
    'Material applies verified structural layout',
  );
}
