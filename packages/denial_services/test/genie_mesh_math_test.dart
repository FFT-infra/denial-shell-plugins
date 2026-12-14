import 'dart:math' as math;

import 'package:denial_services/dock_minimize_bridge.dart';
import 'package:denial_services/genie_mesh_math.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

(double, double) _transformPoint(List<double> m, double x, double y) {
  final ox = m[0] * x + m[4] * y + m[12];
  final oy = m[1] * x + m[5] * y + m[13];
  final ow = m[3] * x + m[7] * y + m[15];
  return (ox / ow, oy / ow);
}

void main() {
  // 1. Two-phase Stretch -> Squash progression
  final p0 = resolveGeniePhases(0.0);
  _expect(p0.stretch == 0.0 && p0.squash == 0.0, 't=0 starts at rest');
  final pStretch = resolveGeniePhases(0.36);
  _expect(
    (pStretch.stretch - 1.0).abs() < 0.001 && pStretch.squash == 0.0,
    'at split=0.36 stretch reaches 1.0 before squash begins',
  );
  final pEnd = resolveGeniePhases(1.0);
  _expect(
    pEnd.stretch == 1.0 && (pEnd.squash - 1.0).abs() < 0.001,
    'at t=1.0 both phases complete',
  );

  // 2. Bottom dock Genie slices form a narrowing funnel with zero seam gaps
  const win = GenieRect(200, 100, 800, 600);
  const target = GenieRect(900, 960, 56, 56);
  final midSlices = computeGenieSlices(
    windowRect: win,
    targetRect: target,
    edge: GenieDockEdge.bottom,
    t: 0.5,
    sliceCount: 24,
  );
  _expect(midSlices.length >= 10, 'mid-animation produces visible slices');
  // Bottom slice must be narrower than top slice (funnel shape!) AND reach all
  // the way into the target Dock slot by the end of Stretch (t >= 0.36).
  _expect(
    midSlices.last.width1 < midSlices.first.width0,
    'funnel narrows toward bottom dock slot',
  );
  _expect(
    (midSlices.last.mainEnd - target.bottom).abs() < 0.5,
    'funnel reaches target.bottom (${midSlices.last.mainEnd} vs ${target.bottom})',
  );
  _expect(
    (midSlices.last.crossStart1 - target.left).abs() < 1.0 &&
        (midSlices.last.crossEnd1 - target.right).abs() < 1.0,
    'funnel mouth aligns directly with Dock slot horizontal span',
  );
  // Adjacent slices share exact boundary coordinates (no cracks!).
  for (var i = 0; i + 1 < midSlices.length; i++) {
    final a = midSlices[i];
    final b = midSlices[i + 1];
    _expect(
      (a.mainEnd - b.mainStart).abs() < 0.01 &&
          (a.crossStart1 - b.crossStart0).abs() < 0.01 &&
          (a.crossEnd1 - b.crossEnd0).abs() < 0.01,
      'slice $i and ${i + 1} meet seamlessly',
    );
  }
  // All 4 dock edges produce valid slices
  for (final edge in GenieDockEdge.values) {
    final tgt = switch (edge) {
      GenieDockEdge.bottom => const GenieRect(500, 960, 56, 56),
      GenieDockEdge.top => const GenieRect(500, 8, 56, 56),
      GenieDockEdge.left => const GenieRect(8, 400, 56, 56),
      GenieDockEdge.right => const GenieRect(1540, 400, 56, 56),
    };
    final s = computeGenieSlices(
      windowRect: win,
      targetRect: tgt,
      edge: edge,
      t: 0.45,
    );
    _expect(s.isNotEmpty, 'edge ${edge.name} produces slices');
  }

  // 3. Exact closed-form trapezoid homography hits all 4 corners accurately
  final mat = computeHorizontalTrapezoidMatrix4(
    srcW: 800,
    srcH: 25,
    x0L: 220,
    x0R: 980,
    y0: 300,
    x1L: 400,
    x1R: 760,
    y1: 325,
  );
  final tl = _transformPoint(mat, 0, 0);
  final tr = _transformPoint(mat, 800, 0);
  final bl = _transformPoint(mat, 0, 25);
  final br = _transformPoint(mat, 800, 25);
  _expect(
    (tl.$1 - 220).abs() < 0.01 && (tl.$2 - 300).abs() < 0.01,
    'TL exact: $tl',
  );
  _expect(
    (tr.$1 - 980).abs() < 0.01 && (tr.$2 - 300).abs() < 0.01,
    'TR exact: $tr',
  );
  _expect(
    (bl.$1 - 400).abs() < 0.01 && (bl.$2 - 325).abs() < 0.01,
    'BL exact: $bl',
  );
  _expect(
    (br.$1 - 760).abs() < 0.01 && (br.$2 - 325).abs() < 0.01,
    'BR exact: $br',
  );

  // 4. Vertical trapezoid homography (Left/Right dock) hits all 4 corners
  final vMat = computeVerticalTrapezoidMatrix4(
    srcW: 30,
    srcH: 600,
    x0: 150,
    y0T: 100,
    y0B: 700,
    x1: 180,
    y1T: 240,
    y1B: 520,
  );
  final vtl = _transformPoint(vMat, 0, 0);
  final vtr = _transformPoint(vMat, 30, 0);
  final vbl = _transformPoint(vMat, 0, 600);
  final vbr = _transformPoint(vMat, 30, 600);
  _expect(
    (vtl.$1 - 150).abs() < 0.01 && (vtl.$2 - 100).abs() < 0.01 &&
        (vtr.$1 - 180).abs() < 0.01 && (vtr.$2 - 240).abs() < 0.01 &&
        (vbl.$1 - 150).abs() < 0.01 && (vbl.$2 - 700).abs() < 0.01 &&
        (vbr.$1 - 180).abs() < 0.01 && (vbr.$2 - 520).abs() < 0.01,
    'vertical trapezoid corners exact',
  );

  // 5. Scale effect & DockMinimizeBridge target resolution
  final sc = computeScaleMinimizeFrame(
    windowRect: win,
    targetRect: target,
    t: 0.5,
  );
  _expect(
    sc.rect.width < win.width && sc.rect.width > target.width && sc.opacity == 1.0,
    'scale frame interpolates smoothly',
  );
  _expect(
    DockMinimizeEffectMode.normalize(null) == DockMinimizeEffectMode.genie,
    'default effect mode is genie',
  );
  DockMinimizeBridge.publishTargets(
    const DockMinimizeMonitorTargets(
      monitorId: 1,
      edge: GenieDockEdge.bottom,
      fallbackRect: GenieRect(1000, 960, 56, 56),
      appRects: <String, GenieRect>{'firefox': GenieRect(400, 960, 56, 56)},
      minimizedWindowRects: <int, GenieRect>{42: GenieRect(920, 960, 56, 56)},
    ),
  );
  final tApp = DockMinimizeBridge.targetsFor(1)!.resolveTarget(
    windowId: 42,
    appId: 'Firefox',
    minimizeIntoAppIcon: true,
  );
  final tMin = DockMinimizeBridge.targetsFor(1)!.resolveTarget(
    windowId: 42,
    appId: 'Firefox',
    minimizeIntoAppIcon: false,
  );
  _expect(
    math.min(tApp.left, tMin.left) == 400 && tMin.left == 920,
    'resolves app icon vs minimized slot rect cleanly',
  );

  print('PASS: genie_mesh_math_test');
}
