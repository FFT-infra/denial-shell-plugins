import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_motion.dart';
import '../kit_settings.dart';
import '../kit_style.dart';

/// Wraps any settings card or row with an addressable [anchorId].
///
/// Whenever [kitSettingsRoute] navigates with a matching `focusId` (from
/// `Ctrl+K` search, Interactive Mini-Desktop Canvas hotspots, or Desktop Edit
/// gear buttons), this widget smoothly scrolls itself into view via
/// [Scrollable.ensureVisible] and plays a crisp `900ms` accent pulse ring.
class KitSettingsAnchor extends StatefulWidget {
  const KitSettingsAnchor({
    required this.anchorId,
    required this.child,
    this.radius = 12,
    super.key,
  });

  final String anchorId;
  final Widget child;
  final double radius;

  @override
  State<KitSettingsAnchor> createState() => _KitSettingsAnchorState();
}

class _KitSettingsAnchorState extends State<KitSettingsAnchor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  int _lastPulseNonce = -1;

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_checkRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkRoute());
  }

  @override
  void didUpdateWidget(KitSettingsAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.anchorId != widget.anchorId) {
      _lastPulseNonce = -1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkRoute());
    }
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_checkRoute);
    _pulse.dispose();
    super.dispose();
  }

  void _checkRoute() {
    if (!mounted) return;
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.focusId != widget.anchorId ||
        route.nonce == _lastPulseNonce) {
      return;
    }
    _lastPulseNonce = route.nonce;
    _triggerFocus();
  }

  /// [Scrollable.ensureVisible] alignment for this anchor.
  ///
  /// `0.22` parks a single row a comfortable distance below the header. An
  /// anchor that wraps a tall card cannot use it: the viewport is shorter than
  /// the card, so the card's top edge gets pushed above the visible area and
  /// the user lands in the middle of it with its heading off-screen. Tall
  /// anchors align to the top instead.
  double _alignment() {
    final box = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.position.viewportDimension;
    if (box is! RenderBox || viewport == null) return 0.22;
    return box.size.height > viewport * 0.72 ? 0.0 : 0.22;
  }

  void _triggerFocus({int attempt = 0}) {
    if (!mounted) return;
    // A drawer this anchor lives in may still be expanding (its content is
    // built a frame later), so a zero-size box means "try again next frame".
    final box = context.findRenderObject();
    if (attempt < 4 && (box is! RenderBox || !box.hasSize)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _triggerFocus(attempt: attempt + 1),
      );
      return;
    }
    final reduced = KitMotion.reduced(context);
    void scroll() {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: _alignment(),
      );
    }

    scroll();
    // An enclosing drawer may still be cross-fading open, which changes this
    // anchor's offset; re-scrolling once it has settled lands on the row.
    if (!reduced && attempt == 0) {
      Future<void>.delayed(const Duration(milliseconds: 240), scroll);
    }
    _pulse
      ..duration = reduced
          ? const Duration(milliseconds: 240)
          : const Duration(milliseconds: 900)
      ..forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final radius = BorderRadius.circular(style.corner(widget.radius));

    return AnimatedBuilder(
      animation: _pulse,
      child: widget.child,
      builder: (context, child) {
        final t = _pulse.value;
        if (t <= 0.0 || t >= 1.0) return child!;
        // Crisp 2-crest damped sine pulse fading gracefully over 900ms.
        final envelope = math.sin(t * math.pi);
        final wave = 0.55 + 0.45 * math.sin(t * math.pi * 3.0).abs();
        final strength = (envelope * wave).clamp(0.0, 1.0);
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            child!,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: accent.withValues(alpha: 0.10 * strength),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.85 * strength),
                      width: 2.0,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: accent.withValues(alpha: 0.34 * strength),
                        blurRadius: 14 * strength,
                        spreadRadius: 1.5 * strength,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
