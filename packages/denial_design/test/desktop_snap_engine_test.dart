import 'dart:math' as math;

import 'package:denial_design/desktop_snap_engine.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_edit_mode.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('desktop_snap_engine_test failed: $message');
  }
}

bool _near(double a, double b, [double eps = 1e-3]) => (a - b).abs() < eps;

void main() {
  // 1. Rotated AABB math across 0, 45, 90, 180, 270 deg + scaling.
  final b0 = computeRotatedWidgetBounds(
    cx: 200,
    cy: 150,
    width: 200,
    height: 100,
  );
  _expect(
    _near(b0.aabbWidth, 200) &&
        _near(b0.aabbHeight, 100) &&
        _near(b0.left, 100) &&
        _near(b0.top, 100),
    '0 deg rotated bounds match source dimensions',
  );

  final b90 = computeRotatedWidgetBounds(
    cx: 200,
    cy: 150,
    width: 200,
    height: 100,
    rotationDeg: 90,
  );
  _expect(
    _near(b90.aabbWidth, 100) &&
        _near(b90.aabbHeight, 200) &&
        _near(b90.left, 150) &&
        _near(b90.top, 50),
    '90 deg swaps width and height around center',
  );

  final b45 = computeRotatedWidgetBounds(
    cx: 400,
    cy: 300,
    width: 200,
    height: 100,
    scale: 1.5,
    rotationDeg: 45,
  );
  final expected45 = (300.0 + 150.0) * math.sqrt1_2;
  _expect(
    _near(b45.scaledWidth, 300) &&
        _near(b45.scaledHeight, 150) &&
        _near(b45.aabbWidth, expected45) &&
        _near(b45.aabbHeight, expected45),
    '45 deg scaled rotated bounds match exact trig projection',
  );

  final b180 = computeRotatedWidgetBounds(
    cx: 200,
    cy: 150,
    width: 200,
    height: 100,
    rotationDeg: 180,
  );
  final b270 = computeRotatedWidgetBounds(
    cx: 200,
    cy: 150,
    width: 200,
    height: 100,
    rotationDeg: 270,
  );
  _expect(
    _near(b180.aabbWidth, 200) &&
        _near(b180.aabbHeight, 100) &&
        _near(b270.aabbWidth, 100) &&
        _near(b270.aabbHeight, 200),
    '180 and 270 deg bounds match expected extents',
  );

  // 2. Clamp rotated center within output bounds.
  final clamped = DesktopSnapEngine.clampRotatedCenterToOutput(
    cx: -500,
    cy: 5000,
    width: 200,
    height: 100,
    rotationDeg: 45,
    outputWidth: 1920,
    outputHeight: 1080,
    minVisibleFraction: 0.75,
  );
  _expect(
    clamped.cx > 0 && clamped.cy < 1080,
    'clamped center keeps minVisibleFraction inside output',
  );

  // 3. Snap position: screen centerlines, safe insets, siblings, grid, and Alt freeMove.
  final centerSnap = DesktopSnapEngine.snapPosition(
    x: 960 - 100 + 4,
    y: 540 - 50 - 3,
    width: 200,
    height: 100,
    outputWidth: 1920,
    outputHeight: 1080,
  );
  _expect(
    _near(centerSnap.x, 860) &&
        _near(centerSnap.y, 490) &&
        centerSnap.guides.length == 2 &&
        centerSnap.guides.every((g) => g.isCenterLine),
    'snaps to both screen centerlines and emits centerline guides',
  );

  final insetSnap = DesktopSnapEngine.snapPosition(
    x: 19,
    y: 12,
    width: 200,
    height: 100,
    outputWidth: 1920,
    outputHeight: 1080,
    safeInset: 16,
  );
  _expect(
    _near(insetSnap.x, 16) && _near(insetSnap.y, 16),
    'snaps to screen safe insets',
  );

  final sibling = DesktopRect(left: 300, top: 220, width: 240, height: 140);
  final siblingSnap = DesktopSnapEngine.snapPosition(
    x: 305,
    y: 500,
    width: 200,
    height: 100,
    outputWidth: 1920,
    outputHeight: 1080,
    siblingBounds: <DesktopRect>[sibling],
  );
  _expect(
    _near(siblingSnap.x, 300) &&
        siblingSnap.guides.any((g) => g.vertical && _near(g.position, 300)),
    'snaps left edge to sibling and emits alignment guide',
  );

  final gridSnap = DesktopSnapEngine.snapPosition(
    x: 407,
    y: 315,
    width: 200,
    height: 100,
    outputWidth: 1920,
    outputHeight: 1080,
    gridEnabled: true,
    gridSize: 16,
  );
  _expect(
    _near(gridSnap.x, 400) && _near(gridSnap.y, 320),
    'grid snap rounds unsnapped coordinates to 16px grid',
  );

  final altFree = DesktopSnapEngine.snapPosition(
    x: 863,
    y: 492,
    width: 200,
    height: 100,
    outputWidth: 1920,
    outputHeight: 1080,
    gridEnabled: true,
    freeMove: true,
  );
  _expect(
    _near(altFree.x, 863) && _near(altFree.y, 492) && altFree.guides.isEmpty,
    'freeMove bypasses smart guides and grid snapping',
  );

  // 4. Non-overlapping placement skips occupied rects.
  final firstPlaced = DesktopSnapEngine.findNonOverlappingPlacement(
    width: 260,
    height: 160,
    outputWidth: 1440,
    outputHeight: 900,
  );
  final firstRect = DesktopRect(
    left: firstPlaced.xNorm * 1440,
    top: firstPlaced.yNorm * 900,
    width: 260,
    height: 160,
  );
  final secondPlaced = DesktopSnapEngine.findNonOverlappingPlacement(
    width: 260,
    height: 160,
    outputWidth: 1440,
    outputHeight: 900,
    occupied: <DesktopRect>[firstRect],
  );
  final secondRect = DesktopRect(
    left: secondPlaced.xNorm * 1440,
    top: secondPlaced.yNorm * 900,
    width: 260,
    height: 160,
  );
  _expect(
    !firstRect.overlaps(secondRect),
    'findNonOverlappingPlacement places second widget without overlap',
  );

  // 5. 15 deg rotation snap vs Shift free angle + wrap normalization.
  _expect(
    _near(DesktopSnapEngine.snapRotationDegrees(rawDegrees: 7.4), 0) &&
        _near(DesktopSnapEngine.snapRotationDegrees(rawDegrees: 8.0), 15) &&
        _near(DesktopSnapEngine.snapRotationDegrees(rawDegrees: 22.4), 15) &&
        _near(DesktopSnapEngine.snapRotationDegrees(rawDegrees: -14.0), 345) &&
        _near(DesktopSnapEngine.snapRotationDegrees(rawDegrees: 374.0), 15),
    'snaps angles to 15 deg steps and wraps [0, 360)',
  );
  _expect(
    _near(
          DesktopSnapEngine.snapRotationDegrees(
            rawDegrees: 37.4,
            freeRotate: true,
          ),
          37.4,
        ) &&
        _near(
          DesktopSnapEngine.snapRotationDegrees(
            rawDegrees: -12.5,
            freeRotate: true,
          ),
          347.5,
        ),
    'freeRotate preserves fractional degrees normalized into [0, 360)',
  );

  // 6. Lasso hit test and S/M/L size presets.
  final hits = DesktopSnapEngine.hitTestLasso(
    lasso: const DesktopRect(left: 100, top: 100, width: 220, height: 180),
    itemBounds: const <String, DesktopRect>{
      'a': DesktopRect(left: 250, top: 200, width: 120, height: 90),
      'b': DesktopRect(left: 500, top: 500, width: 120, height: 90),
    },
  );
  _expect(
    hits.length == 1 && hits.contains('a') && !hits.contains('b'),
    'hitTestLasso selects overlapping items accurately',
  );

  final sPreset = DesktopSnapEngine.sizeForPreset(
    'S',
    defaultWidth: 300,
    defaultHeight: null,
  );
  final lPreset = DesktopSnapEngine.sizeForPreset(
    'L',
    defaultWidth: 300,
    defaultHeight: 200,
  );
  _expect(
    sPreset.height == null &&
        _near(sPreset.width, 246) &&
        _near(lPreset.width, 384) &&
        _near(lPreset.height!, 256),
    'sizeForPreset scales S/M/L cleanly and preserves null auto-height',
  );

  // 7. Backwards-compatible KitDesktopWidgetItem & KitDesktopSurfaceGeo JSON.
  final legacyItem = KitDesktopWidgetItem.fromJson(const <String, Object?>{
    'id': 'legacy_note_1',
    'kind': 'note',
    'title': 'Quick Note',
    'noteText': 'Legacy note body',
  });
  _expect(
    legacyItem != null &&
        legacyItem.outputName.isEmpty &&
        legacyItem.widgetId.isEmpty &&
        legacyItem.sizePreset == 'M' &&
        legacyItem.effectiveNoteText == 'Legacy note body',
    'parses legacy JSON without new Wave 1.3 fields',
  );

  final fullItem = KitDesktopWidgetItem(
    id: 'clock_2',
    kind: KitDesktopWidgetKind.clock,
    title: 'World Clock',
    outputName: 'HDMI-A-1',
    widgetId: 'world_clock',
    options: const <String, Object?>{'clock24h': false, 'noteText': 'Tokyo'},
    rotationDeg: 375.0,
    zOrder: 4,
    sizePreset: 'L',
  );
  final roundItem = KitDesktopWidgetItem.fromJson(fullItem.toJson());
  _expect(
    roundItem != null &&
        roundItem.outputName == 'HDMI-A-1' &&
        roundItem.widgetId == 'world_clock' &&
        roundItem.options['clock24h'] == false &&
        _near(roundItem.normalizedRotationDeg, 15.0) &&
        roundItem.zOrder == 4 &&
        roundItem.sizePreset == 'L',
    'roundtrips full Wave 1.3 KitDesktopWidgetItem fields',
  );

  const autoHeightGeo = KitDesktopSurfaceGeo(
    xNorm: 0.25,
    yNorm: 0.30,
    width: 280,
    rotationDeg: 30,
    zOrder: 2,
  );
  final geoJson = autoHeightGeo.toJson();
  final parsedGeo = KitDesktopSurfaceGeo.fromJson(geoJson);
  _expect(
    !geoJson.containsKey('height') &&
        parsedGeo == autoHeightGeo &&
        _near(parsedGeo!.rotationDeg!, 30) &&
        parsedGeo.zOrder == 2,
    'KitDesktopSurfaceGeo keeps null height invariant and roundtrips rotation/zOrder',
  );

  // 8. 32-step KitDesktopEditHistory covers all expanded snapshot fields.
  final baseSnap = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'barSide': 'top'},
    dockLayout: const <String, Object?>{'position': 'bottom'},
    surfaceInstances: const <Map<String, Object?>>[
      <String, Object?>{'surfaceId': 'bar.user.1', 'enabled': true},
    ],
    monitorOverrides: const <String, Object?>{'monitorSyncEnabled': false},
    dockExtraState: const <String, Object?>{'iconSize': 44.0},
    panelLayoutState: const <String, Object?>{'ncWidgetColumns': 2},
    materialOverrides: const <String, Object?>{'surfaceMode': 'glass'},
  );
  final hist32 = KitDesktopEditHistory(baseSnap);
  _expect(hist32.maxDepth == 32, 'default undo depth is 32 steps');
  for (var i = 1; i <= 40; i++) {
    hist32.record(
      KitDesktopEditSnapshot(
        barModeKey: 'shown',
        dockEnabled: true,
        barLayout: <String, Object?>{'barSide': 'top', 'step': i},
        dockLayout: const <String, Object?>{'position': 'bottom'},
        surfaceInstances: <Map<String, Object?>>[
          <String, Object?>{'surfaceId': 'bar.user.1', 'step': i},
        ],
        monitorOverrides: <String, Object?>{'step': i},
        dockExtraState: <String, Object?>{'step': i},
        panelLayoutState: <String, Object?>{'ncWidgetColumns': (i % 3) + 1},
        materialOverrides: <String, Object?>{'glassFrost': i / 40.0},
      ),
    );
  }
  _expect(hist32.undoDepth == 32, 'bounded undo depth trims older entries to 32');
  final undone = hist32.undo();
  _expect(
    undone != null && undone.barLayout['step'] == 39,
    'undo after bounded history steps cleanly from 40 to 39',
  );
  final redone = hist32.redo();
  _expect(
    redone != null && redone.barLayout['step'] == 40,
    'redo returns to step 40',
  );
}
