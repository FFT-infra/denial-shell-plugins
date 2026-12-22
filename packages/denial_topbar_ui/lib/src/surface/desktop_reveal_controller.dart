import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_motion.dart' show KitMotion;
import 'package:denial_design/kit_stage_manager_prefs.dart'
    show
        kitStageManagerBuiltinActive,
        kitStageManagerEnabled,
        kitStageManagerSource,
        kitStageManagerWallpaperRevealLink;
import 'package:denial_design/kit_store.dart';
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_reveal_logic.dart';

export 'desktop_reveal_logic.dart';

const String _clickWallpaperRevealStoreKey = 'clickWallpaperRevealDesktop';

/// Persisted preference for macOS-style "Click wallpaper to reveal desktop".
///
/// Values: `'single'` (default), `'double'`, or `'off'`.
final ValueNotifier<String> kitClickWallpaperRevealDesktop =
    ValueNotifier<String>(
      DesktopRevealMode.normalize(
        kitStore.read()[_clickWallpaperRevealStoreKey],
      ),
    );

void setKitClickWallpaperRevealDesktop(String mode) {
  final normalized = DesktopRevealMode.normalize(mode);
  if (kitClickWallpaperRevealDesktop.value == normalized) return;
  kitClickWallpaperRevealDesktop.value = normalized;
  kitStore.put(_clickWallpaperRevealStoreKey, normalized);
}

/// Toggles Denial's native Reveal Desktop presentation via
/// [ShellServices.toggleDesktop], preserving every window's native geometry,
/// stacking order, and minimized state instead of minimizing windows.
void toggleDesktopReveal({
  required WidgetRef ref,
  required ShellServices services,
  required int monitorId,
}) {
  if (kitOpenPanel.value != null) {
    closeKitPanel();
    return;
  }
  final desktopVisible = ref.read(services.desktopVisible);
  if (!desktopVisible) {
    final activeWorkspace = ref.read(services.workspace(monitorId)).active;
    final hasVisibleWindow = ref
        .read(shellControllerProvider)
        .openAppWindows
        .any(
          (w) =>
              w.isUserApp &&
              !w.minimized &&
              (w.workspaceId <= 0 || w.workspaceId == activeWorkspace),
        );
    if (!hasVisibleWindow) return;
  }
  services.toggleDesktop();
}

/// Transparent desktop-layer backdrop that intercepts clicks on empty wallpaper
/// (behind all app windows and desktop widgets) to toggle Reveal Desktop.
///
/// Deliberately omits `ShellInputRegion` (which would otherwise register a
/// full-screen `childBounds` pointer capture rect above client and local
/// Flutter windows such as `org.denialwm.Settings`), and additionally verifies
/// the tap position does not fall inside any visible window's geometry.
class DesktopRevealBackdrop extends ConsumerStatefulWidget {
  const DesktopRevealBackdrop({
    required this.monitorId,
    required this.outputRect,
    required this.services,
    super.key,
  });

  final int monitorId;
  final Rect outputRect;
  final ShellServices services;

  @override
  ConsumerState<DesktopRevealBackdrop> createState() =>
      _DesktopRevealBackdropState();
}

class _DesktopRevealBackdropState extends ConsumerState<DesktopRevealBackdrop> {
  Offset? _lastDoubleTapLocal;

  @override
  void initState() {
    super.initState();
    kitClickWallpaperRevealDesktop.addListener(_onModeChanged);
    kitStageManagerEnabled.addListener(_onModeChanged);
    kitStageManagerSource.addListener(_onModeChanged);
    kitStageManagerWallpaperRevealLink.addListener(_onModeChanged);
    kitPreset.addListener(_onModeChanged);
  }

  @override
  void dispose() {
    kitClickWallpaperRevealDesktop.removeListener(_onModeChanged);
    kitStageManagerEnabled.removeListener(_onModeChanged);
    kitStageManagerSource.removeListener(_onModeChanged);
    kitStageManagerWallpaperRevealLink.removeListener(_onModeChanged);
    kitPreset.removeListener(_onModeChanged);
    super.dispose();
  }

  void _onModeChanged() {
    if (mounted) setState(() {});
  }

  bool _hitsVisibleWindow(Offset localPosition) {
    if (ref.read(widget.services.desktopVisible)) return false;
    final screenPos = widget.outputRect.topLeft + localPosition;
    final state = ref.read(shellControllerProvider);
    final activeWorkspace = ref
        .read(widget.services.workspace(widget.monitorId))
        .active;
    for (final w in state.windows) {
      if (w.monitorId != widget.monitorId || w.minimized) continue;
      if (w.workspaceId > 0 && w.workspaceId != activeWorkspace) continue;
      final g = w.geometry;
      if (g != null && g.width > 1 && g.height > 1 && g.inflate(4).contains(screenPos)) {
        return true;
      }
    }
    return false;
  }

  void _triggerAt(Offset? localPosition) {
    if (localPosition != null && _hitsVisibleWindow(localPosition)) return;
    toggleDesktopReveal(
      ref: ref,
      services: widget.services,
      monitorId: widget.monitorId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktopVisible = ref.watch(widget.services.desktopVisible);
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final manifestAllowsReveal =
        (manifest?.capabilities.desktopRevealOnClick ?? true) &&
        manifest?.defaults['desktopRevealOnClick'] != false;
    if (!manifestAllowsReveal && !desktopVisible) {
      return const SizedBox.shrink();
    }
    final bool useSingle;
    final bool useDouble;
    if (kitStageManagerBuiltinActive) {
      if (!kitStageManagerWallpaperRevealLink.value && !desktopVisible) {
        return const SizedBox.shrink();
      }
      useSingle = true;
      useDouble = false;
    } else {
      final mode = kitClickWallpaperRevealDesktop.value;
      if (mode == DesktopRevealMode.off && !desktopVisible) {
        return const SizedBox.shrink();
      }
      useSingle = desktopVisible || mode == DesktopRevealMode.singleClick;
      useDouble = !desktopVisible && mode == DesktopRevealMode.doubleClick;
    }
    final duration = KitMotion.duration(
      context,
      desktopVisible ? KitMotion.enter : KitMotion.fade,
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: useSingle ? (d) => _triggerAt(d.localPosition) : null,
          onDoubleTapDown: useDouble
              ? (d) => _lastDoubleTapLocal = d.localPosition
              : null,
          onDoubleTap: useDouble ? () => _triggerAt(_lastDoubleTapLocal) : null,
          child: const SizedBox.expand(),
        ),
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: desktopVisible ? 1.0 : 0.0,
            duration: duration,
            curve: KitMotion.out,
            child: const _DesktopRevealEdgeFrame(),
          ),
        ),
      ],
    );
  }
}

/// Subtle macOS-inspired screen edge vignette and hairline frame shown while
/// Reveal Desktop is active, giving clear visual feedback that windows are
/// tucked aside without minimizing them.
class _DesktopRevealEdgeFrame extends StatelessWidget {
  const _DesktopRevealEdgeFrame();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DesktopRevealEdgePainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _DesktopRevealEdgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    const band = 28.0;
    const edgeDark = Color(0x4A000000);
    const transparent = Color(0x00000000);

    void drawStrip(Rect r, Alignment begin, Alignment end) {
      final paint = Paint()
        ..shader = LinearGradient(
          begin: begin,
          end: end,
          colors: const <Color>[edgeDark, transparent],
        ).createShader(r);
      canvas.drawRect(r, paint);
    }

    drawStrip(
      Rect.fromLTWH(0, 0, size.width, band),
      Alignment.topCenter,
      Alignment.bottomCenter,
    );
    drawStrip(
      Rect.fromLTWH(0, size.height - band, size.width, band),
      Alignment.bottomCenter,
      Alignment.topCenter,
    );
    drawStrip(
      Rect.fromLTWH(0, 0, band, size.height),
      Alignment.centerLeft,
      Alignment.centerRight,
    );
    drawStrip(
      Rect.fromLTWH(size.width - band, 0, band, size.height),
      Alignment.centerRight,
      Alignment.centerLeft,
    );

    final innerBorder = RRect.fromRectAndRadius(
      rect.deflate(6),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      innerBorder,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = Colors.white.withValues(alpha: 0.24),
    );
  }

  @override
  bool shouldRepaint(_DesktopRevealEdgePainter oldDelegate) => false;
}
