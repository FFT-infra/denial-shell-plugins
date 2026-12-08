import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'kit_surface_outline.dart';

/// Clips a Bar or Standalone Island surface to any non-standard polygon
/// [KitSurfaceOutlineSpec] (`slanted`, `chamfer`, `notch`).
class KitSurfaceOutlineClipper extends CustomClipper<Path> {
  const KitSurfaceOutlineClipper(this.spec);

  final KitSurfaceOutlineSpec spec;

  @override
  Path getClip(Size size) {
    final verts = spec.polygonVertices(width: size.width, height: size.height);
    if (verts.length < 3) {
      return Path()..addRect(Offset.zero & size);
    }
    final path = Path()..moveTo(verts.first.x, verts.first.y);
    for (var i = 1; i < verts.length; i++) {
      path.lineTo(verts[i].x, verts[i].y);
    }
    return path..close();
  }

  @override
  bool shouldReclip(KitSurfaceOutlineClipper oldClipper) =>
      oldClipper.spec.shape != spec.shape ||
      oldClipper.spec.slantPx != spec.slantPx ||
      oldClipper.spec.chamferPx != spec.chamferPx ||
      oldClipper.spec.notchInsetPx != spec.notchInsetPx;
}

/// Renders a compiled `.frag` shader asset registered by a native extension
/// (passing `uSize` and optional static/animated `uTime` uniforms).
class KitNativeShaderSurface extends StatefulWidget {
  const KitNativeShaderSurface({
    required this.assetPath,
    this.child,
    super.key,
  });

  final String assetPath;
  final Widget? child;

  @override
  State<KitNativeShaderSurface> createState() => _KitNativeShaderSurfaceState();
}

class _KitNativeShaderSurfaceState extends State<KitNativeShaderSurface> {
  ui.FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(KitNativeShaderSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      _program = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final prog = await ui.FragmentProgram.fromAsset(widget.assetPath);
      if (mounted) setState(() => _program = prog);
    } on Object {
      // Missing or incompatible shader degrades cleanly to child/transparent.
    }
  }

  @override
  Widget build(BuildContext context) {
    final prog = _program;
    if (prog == null) return widget.child ?? const SizedBox.shrink();
    return CustomPaint(
      painter: _NativeShaderPainter(prog),
      child: widget.child,
    );
  }
}

class _NativeShaderPainter extends CustomPainter {
  const _NativeShaderPainter(this.program);

  final ui.FragmentProgram program;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, 0.0);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_NativeShaderPainter oldDelegate) =>
      oldDelegate.program != program;
}
