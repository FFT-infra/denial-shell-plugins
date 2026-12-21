import 'dart:io';

import 'package:denial_module_engine/mod_svg_parser.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('stage4d1_commit1_test failed: $msg');
}

void _testBarEdgeResolution() {
  // bar.strip edge placement resolution.
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.left,
          isPrimaryBar: true,
          isOverrideActive: true,
          configuredEdge: ShellSurfaceEdge.top,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.left,
    'active override bar.strip honors left placement edge',
  );
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.bottom,
          isPrimaryBar: false,
          isOverrideActive: false,
          configuredEdge: ShellSurfaceEdge.top,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.bottom,
    'secondary bar.strip honors its own bottom edge',
  );
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.top,
          isPrimaryBar: true,
          isOverrideActive: false,
          configuredEdge: null,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.top,
    'mac baseline stays top edge',
  );
}

void _testSvgArcsInheritanceAndFileUri() {
  // 1. W3C elliptical arc A/a + compressed flag notation `a5 5 0 0110 0`.
  final ops = parseSvgPathOps('M 0 10 A 10 10 0 0 1 20 10 a 5 5 0 0110 0');
  final cubics = ops.where((o) => o.kind == SvgPathOpKind.cubicTo).toList();
  _expect(
    cubics.length >= 3,
    'A and compressed-flag a commands emit cubic Bezier segments',
  );
  // Semicircle from (0,10) to (20,10) with r=10 sweep=1 passes through (10,0).
  final midCubic = cubics.first;
  _expect(
    (midCubic.args[4] - 10.0).abs() < 0.05 &&
        (midCubic.args[5] - 0.0).abs() < 0.05,
    'semicircle arc midpoint hits top apex (10, 0), got (${midCubic.args[4]}, ${midCubic.args[5]})',
  );
  // Final endpoint after relative `a 5 5 0 0110 0` is (30, 10).
  final lastCubic = cubics.last;
  _expect(
    (lastCubic.args[4] - 30.0).abs() < 0.05 &&
        (lastCubic.args[5] - 10.0).abs() < 0.05,
    'relative arc ends at (30, 10)',
  );

  // 2. Lucide-style `<svg>` & `<g>` presentation attribute inheritance.
  const lucideSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"
     fill="none" stroke="currentColor" stroke-width="2"
     stroke-linecap="round" stroke-linejoin="round">
  <g opacity="0.5">
    <path d="M5 12h14"/>
    <path style="fill:#ff0000;fill-opacity:0.4;stroke:none" d="M12 5v14"/>
  </g>
</svg>
''';
  final tree = ParsedSvgTree.parse(lucideSvg);
  _expect(tree != null && tree.shapes.length == 2, 'parses 2 shapes');
  final s0 = tree!.shapes[0];
  _expect(
    s0.fillArgb == null &&
        !s0.useCurrentColorFill &&
        s0.useCurrentColorStroke &&
        s0.strokeWidth == 2.0 &&
        s0.strokeLineCap == 'round' &&
        s0.strokeLineJoin == 'round' &&
        (s0.opacity - 0.5).abs() < 1e-6,
    'first path inherits fill=none, stroke=currentColor, stroke-width=2, group opacity=0.5',
  );
  final s1 = tree.shapes[1];
  _expect(
    s1.fillArgb == 0xffff0000 &&
        s1.strokeArgb == null &&
        !s1.useCurrentColorStroke &&
        (s1.fillOpacity - 0.4).abs() < 1e-6,
    'second path inline style overrides fill, fill-opacity, and stroke',
  );

  // 3. file:// URI stripping.
  _expect(
    normalizeSvgFilePath('file:///tmp/my%20icon.svg') == '/tmp/my icon.svg',
    'strips file:// and decodes URI path',
  );
}

void main() {
  _testBarEdgeResolution();
  _testSvgArcsInheritanceAndFileUri();
  stdout.writeln('stage4d1_commit1_test: ALL PASSED');
}
