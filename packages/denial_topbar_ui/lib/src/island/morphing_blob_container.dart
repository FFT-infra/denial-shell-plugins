import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:flutter/widgets.dart';

import 'island_motion.dart';
import 'island_sdf.dart';
import 'island_skin.dart';

/// Reusable velocity-continuing SDF liquid morphing container (`B2` primitive)
/// powering embedded Bar Dynamic Islands, edge-notches, free-floating islands,
/// and morphing notification pills without preset-specific branches.
class MorphingBlobContainer extends StatefulWidget {
  const MorphingBlobContainer({
    required this.targetWidth,
    required this.targetHeight,
    required this.targetRadius,
    required this.child,
    this.notch = false,
    this.skin = IslandSkin.plain,
    this.surfaceWidth,
    this.surfaceHeight,
    this.alignment = Alignment.topCenter,
    this.interactive = true,
    this.debugLabel = 'denial_shell.morph_blob',
    super.key,
  });

  final double targetWidth;
  final double targetHeight;
  final double targetRadius;
  final Widget child;
  final bool notch;
  final IslandSkin skin;
  final double? surfaceWidth;
  final double? surfaceHeight;
  final Alignment alignment;
  final bool interactive;
  final String debugLabel;

  @override
  State<MorphingBlobContainer> createState() => _MorphingBlobContainerState();
}

class _MorphingBlobContainerState extends State<MorphingBlobContainer>
    with SingleTickerProviderStateMixin {
  late final KitSpring _w = KitSpring(
    widget.targetWidth,
    const KitSpringTuning(247, 0.84),
  );
  late final KitSpring _h = KitSpring(
    widget.targetHeight,
    const KitSpringTuning(247, 0.84),
  );
  late final KitSpring _r = KitSpring(
    widget.targetRadius,
    const KitSpringTuning(247, 0.84),
  );
  late final KitSpring _pullX = KitSpring(0.0, const KitSpringTuning(400, 0.82));
  late final KitSpring _pullY = KitSpring(0.0, const KitSpringTuning(400, 0.82));
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[_w, _h, _r, _pullX, _pullY],
  );

  @override
  void didUpdateWidget(MorphingBlobContainer old) {
    super.didUpdateWidget(old);
    final feel = IslandFeel.of(KitStyle.of(context));
    final growing = widget.targetWidth > _w.value || widget.targetHeight > _h.value;
    final shapeTuning = growing ? feel.grow : feel.shrink;
    _w
      ..tune(shapeTuning)
      ..target = widget.targetWidth;
    _h
      ..tune(shapeTuning)
      ..target = widget.targetHeight;
    _r
      ..tune(feel.reshape)
      ..target = widget.targetRadius;
    if ((old.targetWidth - widget.targetWidth).abs() > 0.2 ||
        (old.targetHeight - widget.targetHeight).abs() > 0.2 ||
        (old.targetRadius - widget.targetRadius).abs() > 0.2) {
      _springs.kick(reduceMotion: KitMotion.reduced(context));
    }
  }

  void _updateHover(Offset local, Size size) {
    if (!widget.interactive || size.isEmpty) return;
    final nx = ((local.dx - size.width / 2) / (size.width / 2)).clamp(-1.0, 1.0);
    final ny = ((local.dy - size.height / 2) / (size.height / 2)).clamp(-1.0, 1.0);
    _pullX.target = nx * 4.5;
    _pullY.target = ny * 3.5;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  void _clearHover() {
    _pullX.target = 0.0;
    _pullY.target = 0.0;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sw = widget.surfaceWidth ?? math.max(widget.targetWidth + 24, 420);
    final sh = widget.surfaceHeight ?? math.max(widget.targetHeight + 24, 240);
    return SizedBox(
      width: sw,
      height: sh,
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, _) {
          final bw = math.max(12.0, _w.value);
          final bh = math.max(12.0, _h.value);
          final br = math.max(0.0, _r.value);
          final left = switch (widget.alignment.x) {
            < -0.3 => _pullX.value,
            > 0.3 => sw - bw + _pullX.value,
            _ => (sw - bw) / 2 + _pullX.value,
          };
          final top = switch (widget.alignment.y) {
            < -0.3 => (widget.notch ? 0.0 : 4.0) + math.max(0.0, _pullY.value),
            > 0.3 => sh - bh - 4.0 + _pullY.value,
            _ => (sh - bh) / 2 + _pullY.value,
          };
          final bodyRect = Rect.fromLTWH(left, top, bw, bh);
          Widget pill = Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: IgnorePointer(
                  child: IslandSdfSurface(
                    body: bodyRect,
                    radius: br,
                    drops: const <IslandDrop>[],
                    bubbleRadius: 0,
                    shadow: 0.9,
                    skin: widget.skin,
                    notch: widget.notch,
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: bodyRect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(br),
                  child: widget.child,
                ),
              ),
            ],
          );
          if (!widget.interactive) return pill;
          return ShellInputRegion(
            debugLabel: widget.debugLabel,
            child: MouseRegion(
              onHover: (e) => _updateHover(e.localPosition, Size(sw, sh)),
              onExit: (_) => _clearHover(),
              child: pill,
            ),
          );
        },
      ),
    );
  }
}
