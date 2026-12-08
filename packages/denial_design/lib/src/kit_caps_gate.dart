import 'package:flutter/widgets.dart';

import '../kit_settings_ui.dart';

/// Calico-inspired zero-dead-pixel capability gate.
///
/// When [supported] is `false`, renders nothing (`SizedBox.shrink()`) by
/// default so unsupported controls never clutter the screen as greyed-out rows.
/// Optionally renders an inline actionable [fallbackBanner] (for example,
/// offering a one-click switch from Frameless chrome to Glass chrome when an
/// outline option requires a visible surface).
class KitCapsGate extends StatelessWidget {
  const KitCapsGate({
    required this.supported,
    required this.child,
    this.fallbackBanner,
    super.key,
  });

  final bool supported;
  final Widget child;
  final Widget? fallbackBanner;

  /// Convenience factory that shows an inline [KitSettingsBanner] when
  /// [supported] is `false` and [reason] is provided.
  factory KitCapsGate.withAction({
    required bool supported,
    required Widget child,
    required IconData icon,
    required String title,
    String? message,
    String? actionLabel,
    VoidCallback? onAction,
    Key? key,
  }) => KitCapsGate(
    key: key,
    supported: supported,
    fallbackBanner: KitSettingsBanner(
      icon: icon,
      message: message == null || message.trim().isEmpty
          ? title
          : '$title: $message',
      actionLabel: actionLabel,
      onAction: onAction,
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    if (supported) return child;
    return fallbackBanner ?? const SizedBox.shrink();
  }
}
