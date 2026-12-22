import 'package:denial_module_engine/kit_module_schema.dart';

/// Standard declarative overlay slots that desktop packs can claim to replace
/// the base macOS-style system overlays without preset hardcoding.
abstract final class ShellOverlaySlots {
  static const String primaryOsd = 'primaryOsd';
  static const String imeHud = 'imeHud';
  static const String notificationBanner = 'notificationBanner';
  static const String windowSwitcher = 'windowSwitcher';
}

/// True when [surface] is one of the base built-in native OSD atoms rather than
/// a custom desktop-pack OSD replacement.
bool isBaseNativeOsdSurface(ShellSurfaceSpec surface) =>
    surface.role == ShellSurfaceRole.osd &&
    surface.root.kind == KitModNodeKind.atom &&
    (surface.root.atomId == 'osd.host' || surface.root.atomId == 'osd.watcher');

/// True when [manifest] declares an enabled custom `primaryOsd` surface that
/// replaces the base `BarHudOverlayHost`.
bool manifestHasCustomPrimaryOsd(ShellManifest? manifest) {
  final s = manifest?.surfaceBySlot(ShellOverlaySlots.primaryOsd);
  return s != null && s.enabled && !isBaseNativeOsdSurface(s);
}

/// True when [manifest] declares an enabled surface claiming [slot].
bool manifestClaimsOverlaySlot(ShellManifest? manifest, String slot) {
  final s = manifest?.surfaceBySlot(slot);
  return s != null && s.enabled;
}

/// Resolved fallback mounting policy for the base above-windows overlays given
/// the active [ShellManifest].
class BaseOverlayFallbackPolicy {
  const BaseOverlayFallbackPolicy({
    required this.mountBaseOsdHud,
    required this.mountBaseNotificationBanner,
    required this.mountBaseImeHud,
    required this.mountBaseWindowSwitcher,
  });

  factory BaseOverlayFallbackPolicy.forManifest(ShellManifest? manifest) =>
      BaseOverlayFallbackPolicy(
        mountBaseOsdHud: !manifestHasCustomPrimaryOsd(manifest),
        mountBaseNotificationBanner: !manifestClaimsOverlaySlot(
          manifest,
          ShellOverlaySlots.notificationBanner,
        ),
        mountBaseImeHud: !manifestClaimsOverlaySlot(
          manifest,
          ShellOverlaySlots.imeHud,
        ),
        mountBaseWindowSwitcher: !manifestClaimsOverlaySlot(
          manifest,
          ShellOverlaySlots.windowSwitcher,
        ),
      );

  final bool mountBaseOsdHud;
  final bool mountBaseNotificationBanner;
  final bool mountBaseImeHud;
  final bool mountBaseWindowSwitcher;
}
