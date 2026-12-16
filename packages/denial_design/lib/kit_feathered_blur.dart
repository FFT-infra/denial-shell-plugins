import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

/// Shared async loader for `packages/denial_design/shaders/kit_feathered_blur.frag`.
class KitFeatheredBlurProgram {
  KitFeatheredBlurProgram._();

  static const String _asset =
      'packages/denial_design/shaders/kit_feathered_blur.frag';

  static final ChangeNotifier _ready = ChangeNotifier();
  static ui.FragmentProgram? _program;
  static bool _started = false;

  static ui.FragmentProgram? get current {
    if (!_started) {
      _started = true;
      unawaited(
        ui.FragmentProgram.fromAsset(_asset).then<void>(
          (program) {
            _program = program;
            // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
            _ready.notifyListeners();
          },
          onError: (Object _, StackTrace _) {},
        ),
      );
    }
    return _program;
  }

  static void addListener(VoidCallback listener) =>
      _ready.addListener(listener);

  static void removeListener(VoidCallback listener) =>
      _ready.removeListener(listener);
}

/// Pure-Dart math helper computing normalized feather parameters for
/// [KitFeatheredBackdropBlur].
({double featherLeftFrac, double featherBottomFrac})
computeFeatheredBlurFractions({
  required double width,
  required double height,
  required double horizontalFeatherPx,
  required double bottomFeatherPx,
}) {
  final w = width <= 1.0 ? 1.0 : width;
  final h = height <= 1.0 ? 1.0 : height;
  return (
    featherLeftFrac: (horizontalFeatherPx / w).clamp(0.0, 0.85).toDouble(),
    featherBottomFrac: (bottomFeatherPx / h).clamp(0.0, 0.65).toDouble(),
  );
}

/// Single-pass GPU variable-radius feathered backdrop blur powered by
/// Impeller's `ImageFilter.shader`.
///
/// Smoothly ramps the blur radius from `0 px` at the open fringe up to
/// [maxRadius] under floating panels (such as macOS 27 Control Centre) with
/// C2-continuous quintic easing, producing zero hard boundary, zero double
/// exposure, and zero frame-rate drop.
class KitFeatheredBackdropBlur extends StatefulWidget {
  const KitFeatheredBackdropBlur({
    required this.shown,
    required this.originX,
    required this.originY,
    required this.width,
    required this.height,
    required this.horizontalFeatherPx,
    required this.bottomFeatherPx,
    this.intensityFactor,
    this.fromLeft = false,
    this.maxRadius = 18.0,
    this.veilAlpha = 0.025,
    this.dark = false,
    super.key,
  });

  final Animation<double> shown;
  final ValueListenable<double>? intensityFactor;
  final double originX;
  final double originY;
  final double width;
  final double height;
  final double horizontalFeatherPx;
  final double bottomFeatherPx;
  final bool fromLeft;
  final double maxRadius;
  final double veilAlpha;
  final bool dark;

  @override
  State<KitFeatheredBackdropBlur> createState() =>
      _KitFeatheredBackdropBlurState();
}

class _KitFeatheredBackdropBlurState extends State<KitFeatheredBackdropBlur> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    KitFeatheredBlurProgram.addListener(_onProgramReady);
    _initShader();
  }

  void _onProgramReady() {
    _initShader();
    if (mounted) setState(() {});
  }

  void _initShader() {
    if (_shader != null) return;
    final program = KitFeatheredBlurProgram.current;
    if (program != null) {
      _shader = program.fragmentShader();
    }
  }

  @override
  void dispose() {
    KitFeatheredBlurProgram.removeListener(_onProgramReady);
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ui.ImageFilter.isShaderFilterSupported) {
      return const SizedBox.shrink();
    }
    _initShader();
    final shader = _shader;
    if (shader == null || widget.width <= 1 || widget.height <= 1) {
      return const SizedBox.shrink();
    }
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fracs = computeFeatheredBlurFractions(
      width: widget.width,
      height: widget.height,
      horizontalFeatherPx: widget.horizontalFeatherPx,
      bottomFeatherPx: widget.bottomFeatherPx,
    );
    final listenable = widget.intensityFactor == null
        ? widget.shown
        : Listenable.merge(<Listenable>[widget.shown, widget.intensityFactor!]);
    return AnimatedBuilder(
      animation: listenable,
      builder: (context, _) {
        final rawT = widget.shown.value.clamp(0.0, 1.0).toDouble();
        final factor =
            (widget.intensityFactor?.value ?? 1.0).clamp(0.0, 1.0).toDouble();
        final closing = widget.shown.status == AnimationStatus.reverse;
        final curveT = closing
            ? Curves.easeInOutCubic.transform(rawT)
            : Curves.easeOutCubic.transform(rawT);
        final strength = (curveT * factor).clamp(0.0, 1.0).toDouble();
        if (strength <= 0.005) return const SizedBox.shrink();
        // Indices 0..1 are uSize (automatically set by Impeller ImageFilter.shader).
        shader
          ..setFloat(2, widget.originX * dpr)
          ..setFloat(3, widget.originY * dpr)
          ..setFloat(4, widget.width * dpr)
          ..setFloat(5, widget.height * dpr)
          ..setFloat(6, widget.maxRadius * dpr * strength)
          ..setFloat(7, fracs.featherLeftFrac)
          ..setFloat(8, fracs.featherBottomFrac)
          ..setFloat(9, widget.fromLeft ? 1.0 : 0.0)
          ..setFloat(10, widget.veilAlpha * strength)
          ..setFloat(11, widget.dark ? 0.06 : 1.0);
        return ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.shader(shader),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }
}
