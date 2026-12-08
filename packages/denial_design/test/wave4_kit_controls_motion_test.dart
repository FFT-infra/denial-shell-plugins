import 'dart:io';

import 'package:denial_design/kit_control_math.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wave4_kit_controls_motion_test failed: $message');
  }
}

void main() {
  // 1. Slider velocity-coupled stretch helper stays within restrained +8% / -4%.
  final rest = kitSliderStretchedSize(
    baseWidth: 34.0,
    baseHeight: 20.0,
    velStretch: 0.0,
  );
  _expect(
    rest.width == 34.0 && rest.height == 20.0,
    'zero stretch preserves base dimensions',
  );

  final peak = kitSliderStretchedSize(
    baseWidth: 34.0,
    baseHeight: 20.0,
    velStretch: 2.0, // clamped to 1.0
  );
  _expect(
    (peak.width - 34.0 * 1.08).abs() < 0.001 &&
        (peak.height - 20.0 * 0.96).abs() < 0.001,
    'max stretch clamps to +8% width and -4% height',
  );

  // 2. Segmented control sliding pill motion lifts smoothly to 1.03x.
  final pillIdle = kitSegmentedPillMotion(0.0);
  final pillLift = kitSegmentedPillMotion(1.0);
  _expect(
    pillIdle.scaleX == 1.0 &&
        pillIdle.glassTint == 0.0 &&
        (pillLift.scaleX - 1.03).abs() < 0.001 &&
        pillLift.glassTint == 1.0,
    'kitSegmentedPillMotion scales linearly up to 1.03x',
  );

  // 3. MacAlertLayout action stacking helper.
  _expect(
    !shouldStackAlertActions(
      availableWidth: 300,
      actionWidths: const <double>[80, 90],
    ),
    'two short actions remain horizontal',
  );
  _expect(
    shouldStackAlertActions(
      availableWidth: 260,
      actionWidths: const <double>[130, 140],
    ),
    'two wide actions stack vertically',
  );
  _expect(
    shouldStackAlertActions(
      availableWidth: 400,
      actionWidths: const <double>[70, 70, 70],
    ),
    'three actions stack vertically',
  );

  // 4. kit_controls.dart keeps travel glass, stretch, and status button contracts.
  final controlsSrc = File('lib/kit_controls.dart').readAsStringSync();
  _expect(
    controlsSrc.contains('_travelGlass') &&
        controlsSrc.contains('_velStretch') &&
        controlsSrc.contains('KitPushButtonStatusIcon'),
    'kit_controls.dart exposes Wave 4B micro-motion hooks',
  );
}
