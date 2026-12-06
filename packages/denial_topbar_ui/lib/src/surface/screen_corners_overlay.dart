import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellScreenCornersSpec, shellManifestRegistry;
import 'package:flutter/widgets.dart';

/// Paints four pure-data inner-rounded screen corner bezels declared by the
/// active [ShellManifest.screenCorners] specification, with full pointer
/// pass-through and zero preset-name conditionals.
class ScreenCornersOverlay extends StatefulWidget {
  const ScreenCornersOverlay({
    super.key,
    this.overrideSpec,
    this.outputName,
    this.isPrimary = true,
    this.isActive = true,
    this.totalOutputCount = 1,
  });

  final ShellScreenCornersSpec? overrideSpec;
  final String? outputName;
  final bool isPrimary;
  final bool isActive;
  final int totalOutputCount;

  @override
  State<ScreenCornersOverlay> createState() => _ScreenCornersOverlayState();
}

class _ScreenCornersOverlayState extends State<ScreenCornersOverlay> {
  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_onChanged);
    shellManifestRegistry.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final spec =
        widget.overrideSpec ??
        shellManifestRegistry.resolve(kitPreset.value)?.screenCorners;
    if (spec == null ||
        !spec.enabled ||
        spec.radius <= 0 ||
        spec.opacity <= 0) {
      return const SizedBox.shrink();
    }
    final out = widget.outputName;
    if (out != null &&
        !spec.outputs.matches(
          outputName: out,
          isPrimary: widget.isPrimary,
          isActive: widget.isActive,
          totalOutputCount: widget.totalOutputCount,
        )) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: CustomPaint(
        painter: _ScreenCornersPainter(spec),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ScreenCornersPainter extends CustomPainter {
  const _ScreenCornersPainter(this.spec);

  final ShellScreenCornersSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final r = spec.radius.clamp(0.0, size.shortestSide / 2);
    final inner = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final bezel = Path.combine(
      PathOperation.difference,
      Path()..addRect(rect),
      Path()..addRRect(inner),
    );
    final baseColor = Color(spec.colorArgb);
    final paint = Paint()
      ..color = baseColor.withValues(alpha: spec.opacity.clamp(0.0, 1.0))
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;
    canvas.drawPath(bezel, paint);
  }

  @override
  bool shouldRepaint(_ScreenCornersPainter oldDelegate) =>
      oldDelegate.spec.enabled != spec.enabled ||
      oldDelegate.spec.radius != spec.radius ||
      oldDelegate.spec.colorArgb != spec.colorArgb ||
      oldDelegate.spec.opacity != spec.opacity;
}
