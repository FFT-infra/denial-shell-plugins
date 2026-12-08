import 'dart:io';

import 'package:denial_design/kit_surface_outline.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Test failed: $message');
}

void main() {
  _expect(
    KitSurfaceOutlineSpec.standard.isStandard &&
        KitSurfaceOutlineSpec.standard
            .polygonVertices(width: 200, height: 32)
            .isEmpty,
    'Rounded standard outline produces no polygon override',
  );

  final slanted = KitSurfaceOutlineSpec.fromJson(<String, Object?>{
    'shape': 'slanted',
    'slantPx': 14.0,
  });
  final sVerts = slanted.polygonVertices(width: 200, height: 32);
  _expect(
    sVerts.length == 4 && sVerts[0].x == 14.0 && sVerts[2].x == 186.0,
    'Slanted polygon vertices match expected slant',
  );

  final chamfer = KitSurfaceOutlineSpec.fromJson(<String, Object?>{
    'shape': 'chamfer',
    'chamferPx': 8.0,
  });
  _expect(
    chamfer.polygonVertices(width: 200, height: 32).length == 8,
    'Chamfered polygon emits 8 beveled vertices',
  );

  final notch = KitSurfaceOutlineSpec.fromJson(<String, Object?>{
    'shape': 'notch',
    'notchInsetPx': 16.0,
  });
  final nVerts = notch.polygonVertices(width: 240, height: 30);
  _expect(
    nVerts.length == 4 && nVerts[0].x == 0 && nVerts[2].x == 224.0 && nVerts[3].x == 16.0,
    'Notch trapezoid vertices match expected inset',
  );

  final roundTrip = KitSurfaceOutlineSpec.fromJson(slanted.toJson());
  _expect(
    roundTrip.shape == KitSurfaceOutlineShape.slanted &&
        roundTrip.slantPx == 14.0,
    'Outline spec JSON round-trip preserves shape and slantPx',
  );

  stdout.writeln('kit_surface_outline_test passed');
}
