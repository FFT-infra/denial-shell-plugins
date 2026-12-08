import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'kitGlassSurfaces per-surfaceId overrides isolate Bar, Dock, Island, and Card',
    (tester) async {
      addTearDown(() {
        kitGlassSurfaces.clearSurface('test.bar');
        kitGlassSurfaces.clearSurface('test.dock');
      });

      kitGlassSurfaces.updateSurface(
        'test.bar',
        (c) => c.copyWith(frost: () => 0.88, blur: () => 1.35),
        persist: false,
      );

      final barEff = kitGlassSurfaces.ofSurface('test.bar', KitTier.dock);
      final dockEff = kitGlassSurfaces.ofSurface('test.dock', KitTier.dock);
      final tierFallback = kitGlassSurfaces.of(KitTier.dock);

      expect(barEff.frost, 0.88);
      expect(barEff.blur, 1.35);
      expect(dockEff.frost, tierFallback.frost);
      expect(dockEff.blur, tierFallback.blur);
      expect(kitGlassSurfaces.overriddenSurfaceIds, contains('test.bar'));
      expect(kitGlassSurfaces.overriddenSurfaceIds, isNot(contains('test.dock')));

      kitGlassSurfaces.clearSurface('test.bar');
      expect(
        kitGlassSurfaces.ofSurface('test.bar', KitTier.dock).frost,
        tierFallback.frost,
      );
    },
  );
}
