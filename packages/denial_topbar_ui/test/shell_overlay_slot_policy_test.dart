import 'package:denial_module_engine/kit_module_schema.dart';

import '../lib/src/surface/shell_overlay_slot_policy.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('FAIL: $msg');
}

ShellSurfaceSpec _overlaySurface({
  required String id,
  required String slot,
  required String atomId,
  bool enabled = true,
}) => ShellSurfaceSpec(
  id: id,
  slot: slot,
  role: ShellSurfaceRole.osd,
  layer: ShellSurfaceLayerSpec.aboveWindows,
  enabled: enabled,
  placement: const ShellSurfacePlacementSpec.anchor(
    anchor: ShellSurfaceAnchor.fullScreen,
  ),
  root: KitModNode(id: '${id}_root', kind: KitModNodeKind.atom, atomId: atomId),
);

void main() {
  // 1. Default macShellManifest keeps all 4 base overlays mounted.
  final macPolicy = BaseOverlayFallbackPolicy.forManifest(macShellManifest);
  _expect(
    macPolicy.mountBaseOsdHud &&
        macPolicy.mountBaseNotificationBanner &&
        macPolicy.mountBaseImeHud &&
        macPolicy.mountBaseWindowSwitcher,
    'macShellManifest uses all 4 base fallback overlays by default',
  );

  // 2. Native built-in osd.host / osd.watcher does NOT mute base BarHudOverlayHost.
  final nativeOsdManifest = ShellManifest(
    id: 'native_osd_test',
    name: 'Native OSD Test',
    surfaces: <ShellSurfaceSpec>[
      _overlaySurface(
        id: 'native.osd',
        slot: ShellOverlaySlots.primaryOsd,
        atomId: 'osd.host',
      ),
    ],
  );
  _expect(
    BaseOverlayFallbackPolicy.forManifest(nativeOsdManifest).mountBaseOsdHud,
    'built-in osd.host atom keeps base BarHudOverlayHost enabled',
  );

  // 3. Custom desktop-pack slots cleanly mute each corresponding base overlay.
  final customPackManifest = ShellManifest(
    id: 'custom_pack_test',
    name: 'Custom Pack Test',
    surfaces: <ShellSurfaceSpec>[
      _overlaySurface(
        id: 'pack.osd',
        slot: ShellOverlaySlots.primaryOsd,
        atomId: 'pack.custom_osd',
      ),
      _overlaySurface(
        id: 'pack.ime',
        slot: ShellOverlaySlots.imeHud,
        atomId: 'pack.custom_ime',
      ),
      _overlaySurface(
        id: 'pack.banner',
        slot: ShellOverlaySlots.notificationBanner,
        atomId: 'pack.custom_banner',
      ),
      _overlaySurface(
        id: 'pack.switcher',
        slot: ShellOverlaySlots.windowSwitcher,
        atomId: 'pack.custom_switcher',
      ),
    ],
  );
  final customPolicy = BaseOverlayFallbackPolicy.forManifest(
    customPackManifest,
  );
  _expect(
    !customPolicy.mountBaseOsdHud &&
        !customPolicy.mountBaseImeHud &&
        !customPolicy.mountBaseNotificationBanner &&
        !customPolicy.mountBaseWindowSwitcher,
    'custom desktop-pack overlay slots mute all 4 base fallback overlays',
  );

  // 4. Disabled custom slot surfaces still fall back to base overlays.
  final disabledPackManifest = ShellManifest(
    id: 'disabled_pack_test',
    name: 'Disabled Pack Test',
    surfaces: <ShellSurfaceSpec>[
      _overlaySurface(
        id: 'pack.ime.off',
        slot: ShellOverlaySlots.imeHud,
        atomId: 'pack.custom_ime',
        enabled: false,
      ),
      _overlaySurface(
        id: 'pack.osd.off',
        slot: ShellOverlaySlots.primaryOsd,
        atomId: 'pack.custom_osd',
        enabled: false,
      ),
    ],
  );
  final disabledPolicy = BaseOverlayFallbackPolicy.forManifest(
    disabledPackManifest,
  );
  _expect(
    disabledPolicy.mountBaseImeHud && disabledPolicy.mountBaseOsdHud,
    'disabled custom slot surfaces fall back to base overlays',
  );

  print('shell_overlay_slot_policy_test: ALL PASSED');
}
