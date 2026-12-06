import 'package:denial_design/kit_concave_corners.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellScreenCornersSpec,
        ShellScreenFrameSpec,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';

/// Paints pure-data continuous 4-edge screen frames ([ShellManifest.screenFrame])
/// and/or inner-rounded screen corner bezels ([ShellManifest.screenCorners])
/// with full pointer pass-through and zero preset-name conditionals.
class ScreenCornersOverlay extends StatefulWidget {
  const ScreenCornersOverlay({
    super.key,
    this.overrideSpec,
    this.overrideFrameSpec,
    this.outputName,
    this.isPrimary = true,
    this.isActive = true,
    this.totalOutputCount = 1,
  });

  final ShellScreenCornersSpec? overrideSpec;
  final ShellScreenFrameSpec? overrideFrameSpec;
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

  bool _matchesOutput(dynamic selector) {
    final out = widget.outputName;
    if (out == null) return true;
    return selector.matches(
      outputName: out,
      isPrimary: widget.isPrimary,
      isActive: widget.isActive,
      totalOutputCount: widget.totalOutputCount,
    ) as bool;
  }

  @override
  Widget build(BuildContext context) {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final frame = widget.overrideFrameSpec ?? manifest?.screenFrame;
    if (frame != null &&
        frame.enabled &&
        frame.opacity > 0 &&
        (frame.innerRadius > 0 ||
            frame.top > 0 ||
            frame.right > 0 ||
            frame.bottom > 0 ||
            frame.left > 0) &&
        _matchesOutput(frame.outputs)) {
      final color = Color(
        frame.colorArgb,
      ).withValues(alpha: frame.opacity.clamp(0.0, 1.0));
      return IgnorePointer(
        child: CustomPaint(
          painter: KitScreenFramePainter(
            top: frame.top,
            right: frame.right,
            bottom: frame.bottom,
            left: frame.left,
            innerRadius: frame.innerRadius,
            color: color,
          ),
          child: const SizedBox.expand(),
        ),
      );
    }

    final corners = widget.overrideSpec ?? manifest?.screenCorners;
    if (corners == null ||
        !corners.enabled ||
        corners.radius <= 0 ||
        corners.opacity <= 0 ||
        !_matchesOutput(corners.outputs)) {
      return const SizedBox.shrink();
    }
    final color = Color(
      corners.colorArgb,
    ).withValues(alpha: corners.opacity.clamp(0.0, 1.0));
    return IgnorePointer(
      child: CustomPaint(
        painter: KitScreenFramePainter(
          innerRadius: corners.radius,
          color: color,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
