import 'dart:async';

import 'package:denial_design/kit_concave_corners.dart';
import 'package:denial_design/kit_style.dart' show kitHotCorners;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellScreenCornersSpec,
        ShellScreenFrameSpec,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/widgets.dart';

/// Paints pure-data continuous 4-edge screen frames ([ShellManifest.screenFrame])
/// and/or inner-rounded screen corner bezels ([ShellManifest.screenCorners])
/// with optional opt-in interactive 4-corner hot-corner triggers configured via
/// `kitStore['hotCorners']` (zero input regions when unconfigured).
class ScreenCornersOverlay extends StatefulWidget {
  const ScreenCornersOverlay({
    super.key,
    this.overrideSpec,
    this.overrideFrameSpec,
    this.outputName,
    this.monitorId,
    this.isPrimary = true,
    this.isActive = true,
    this.totalOutputCount = 1,
  });

  final ShellScreenCornersSpec? overrideSpec;
  final ShellScreenFrameSpec? overrideFrameSpec;
  final String? outputName;
  final int? monitorId;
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
    kitHotCorners.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    kitHotCorners.removeListener(_onChanged);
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

  ({Map<String, String> actions, int dwellMs, double sizePx}) _readHotCorners() {
    final raw = kitHotCorners.value;
    if (raw.isEmpty) {
      return (actions: const <String, String>{}, dwellMs: 220, sizePx: 6.0);
    }
    final actions = <String, String>{};
    for (final corner in const <String>[
      'topLeft',
      'topRight',
      'bottomLeft',
      'bottomRight',
    ]) {
      final val = raw[corner]?.toString().trim() ?? '';
      if (val.isNotEmpty) actions[corner] = val;
    }
    final dwellMs = ((raw['dwellMs'] as num?)?.toInt() ?? 220).clamp(50, 2000);
    final sizePx = ((raw['sizePx'] as num?)?.toDouble() ?? 6.0).clamp(3.0, 24.0);
    return (actions: actions, dwellMs: dwellMs, sizePx: sizePx);
  }

  Widget? _buildVisualLayer() {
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
      return null;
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

  @override
  Widget build(BuildContext context) {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final visual = _buildVisualLayer();
    final hot = (manifest?.capabilities.hotCorners ?? true)
        ? _readHotCorners()
        : (actions: const <String, String>{}, dwellMs: 220, sizePx: 6.0);
    if (visual == null && hot.actions.isEmpty) {
      return const SizedBox.shrink();
    }
    if (hot.actions.isEmpty) {
      return visual!;
    }
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ?visual,
        for (final entry in hot.actions.entries)
          _HotCornerSensor(
            corner: entry.key,
            actionId: entry.value,
            dwellMs: hot.dwellMs,
            sizePx: hot.sizePx,
            monitorId: widget.monitorId,
          ),
      ],
    );
  }
}

class _HotCornerSensor extends StatefulWidget {
  const _HotCornerSensor({
    required this.corner,
    required this.actionId,
    required this.dwellMs,
    required this.sizePx,
    this.monitorId,
  });

  final String corner;
  final String actionId;
  final int dwellMs;
  final double sizePx;
  final int? monitorId;

  @override
  State<_HotCornerSensor> createState() => _HotCornerSensorState();
}

class _HotCornerSensorState extends State<_HotCornerSensor> {
  Timer? _dwell;
  bool _fired = false;

  @override
  void dispose() {
    _dwell?.cancel();
    super.dispose();
  }

  void _onEnter() {
    if (_fired) return;
    _dwell?.cancel();
    _dwell = Timer(Duration(milliseconds: widget.dwellMs), () {
      if (!mounted) return;
      _fired = true;
      unawaited(
        kitActions.invokeBinding(
          KitActionBinding(actionId: widget.actionId),
          monitorId: widget.monitorId,
        ),
      );
    });
  }

  void _onExit() {
    _dwell?.cancel();
    _dwell = null;
    _fired = false;
  }

  @override
  Widget build(BuildContext context) {
    final sz = widget.sizePx;
    final left = widget.corner == 'topLeft' || widget.corner == 'bottomLeft'
        ? 0.0
        : null;
    final right = widget.corner == 'topRight' || widget.corner == 'bottomRight'
        ? 0.0
        : null;
    final top = widget.corner == 'topLeft' || widget.corner == 'topRight'
        ? 0.0
        : null;
    final bottom =
        widget.corner == 'bottomLeft' || widget.corner == 'bottomRight'
        ? 0.0
        : null;

    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      width: sz,
      height: sz,
      child: ShellInputRegion(
        debugLabel: 'hot_corner.${widget.corner}',
        child: MouseRegion(
          opaque: false,
          onEnter: (_) => _onEnter(),
          onExit: (_) => _onExit(),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
