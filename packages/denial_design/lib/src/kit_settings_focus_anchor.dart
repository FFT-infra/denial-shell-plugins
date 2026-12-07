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

  void _triggerFocus() {
    if (!mounted) return;
    final reduced = KitMotion.reduced(context);
    Scrollable.ensureVisible(
      context,
      duration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.22,
    );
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
