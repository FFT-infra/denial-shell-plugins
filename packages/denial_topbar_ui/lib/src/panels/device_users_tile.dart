import 'dart:async';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_device_usage.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';

/// Live privacy banner shown at the top of Control Centre whenever one or more
/// applications are actively capturing from a camera, microphone, or desktop
/// audio stream (mirroring Cutefish's `DeviceUsersTile`).
///
/// Renders `SizedBox.shrink()` with zero footprint when no device is active.
class DeviceUsersTile extends StatefulWidget {
  const DeviceUsersTile({
    required this.floating,
    required this.blur,
    this.fade,
    this.condenseOpen = false,
    this.fadeFocusBlur = 0,
    this.focusBlurEnabled = true,
    this.convexityOverride,
    this.materialOverride,
    super.key,
  });

  final bool floating;
  final bool blur;
  final Animation<double>? fade;
  final bool condenseOpen;
  final double fadeFocusBlur;
  final bool focusBlurEnabled;
  final double? convexityOverride;
  final KitMaterial? materialOverride;

  @override
  State<DeviceUsersTile> createState() => _DeviceUsersTileState();
}

class _DeviceUsersTileState extends State<DeviceUsersTile> {
  List<KitDeviceUse> _uses = KitDeviceUsage.lastKnown;
  Timer? _initTimer;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Defer subprocess probing past the initial panel open spring so frame 0
    // renders cached privacy state with zero main-isolate contention.
    _initTimer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      unawaited(_refresh());
    });
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _initTimer?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final next = await KitDeviceUsage.probe();
    if (!mounted) return;
    if (_sameUses(_uses, next)) return;
    setState(() => _uses = next);
  }

  static bool _sameUses(List<KitDeviceUse> a, List<KitDeviceUse> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (_uses.isEmpty) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final radius = style.corner(18);

    Widget row(KitDeviceUse use) {
      final (Color dot, IconData icon, String kindLabel) = switch (use.kind) {
        KitDeviceUseKind.camera => (
          const Color(0xff34c759),
          Icons.videocam_rounded,
          context.tr('Camera'),
        ),
        KitDeviceUseKind.microphone => (
          const Color(0xffff9500),
          Icons.mic_rounded,
          context.tr('Microphone'),
        ),
        KitDeviceUseKind.systemAudio => (
          const Color(0xffaf52de),
          Icons.graphic_eq_rounded,
          context.tr('Audio Capture'),
        ),
      };
      return Row(
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 13, color: const Color(0xffffffff)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              use.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.menuRow.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            kindLabel,
            style: BarType.caption.copyWith(
              color: theme.colors.textSecondary,
            ),
          ),
        ],
      );
    }

    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < _uses.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 6),
            row(_uses[i]),
          ],
        ],
      ),
    );

    final Widget card = widget.floating
        ? KitGlass(
            material:
                widget.materialOverride ??
                kitMaterialOf(context, KitTier.popover),
            tier: KitTier.popover,
            radius: radius,
            convexityOverride: widget.convexityOverride,
            grouped: false,
            fade: widget.fade,
            condenseOpen: widget.condenseOpen,
            fadeFocusBlur: widget.fadeFocusBlur,
            focusBlurEnabled: widget.focusBlurEnabled,
            blur: widget.blur,
            child: body,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: body,
          );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: card,
    );
  }
}
