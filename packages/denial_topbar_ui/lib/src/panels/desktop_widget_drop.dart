import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragPayload,
        ShellDropAction,
        ShellDropHover,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag_helpers.dart';
import 'package:flutter/widgets.dart';

/// Appends dropped text or file paths cleanly onto an existing scratchpad note.
String mergeDroppedTextIntoNotes(
  String existing, {
  Iterable<String> filePaths = const <String>[],
  String? text,
}) => mergeDroppedNoteText(existing, filePaths: filePaths, text: text);

/// Splits dropped plain text into individual trimmed todo item titles.
List<String> extractTodoTitlesFromDroppedText(String raw) =>
    parseDroppedTodoTitles(raw);

/// Extracts the first local raster image path from dropped URIs or file paths.
String? extractFirstDroppedImagePath({
  Iterable<Uri> uris = const <Uri>[],
  Iterable<String> filePaths = const <String>[],
}) => extractDroppedImagePath(uris: uris, filePaths: filePaths);

/// Unified desktop-widget drop wrapper combining native Wayland
/// [ApplicationDropTarget] and internal [shellCrossSurfaceDragBus] targeting
/// with a restrained macOS accent rim highlight on hover.
class DesktopWidgetDropRegion extends StatefulWidget {
  const DesktopWidgetDropRegion({
    required this.zoneId,
    required this.mimeTypes,
    required this.action,
    required this.acceptsInternal,
    required this.onExternalDrop,
    required this.onInternalDrop,
    required this.child,
    this.actionLabel,
    this.radius = 18,
    super.key,
  });

  final String zoneId;
  final List<String> mimeTypes;
  final ShellDropAction action;
  final String? actionLabel;
  final bool Function(ShellDragPayload payload) acceptsInternal;
  final ValueChanged<ApplicationDrop> onExternalDrop;
  final ValueChanged<ShellDragPayload> onInternalDrop;
  final double radius;
  final Widget child;

  @override
  State<DesktopWidgetDropRegion> createState() =>
      _DesktopWidgetDropRegionState();
}

class _DesktopWidgetDropRegionState extends State<DesktopWidgetDropRegion> {
  final GlobalKey _key = GlobalKey();
  bool _internalHovered = false;

  String get _busKey =>
      'desktop.widget.${widget.zoneId}:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
    shellCrossSurfaceDragBus.registerTarget(
      _busKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'desktop.widget',
        zone: widget.zoneId,
        priority: 22,
        accepts: widget.acceptsInternal,
        hitTest: (pos, payload) {
          final rect = kitSceneRect(_key);
          if (rect == null || !rect.contains(Offset(pos.dx, pos.dy))) {
            return null;
          }
          return ShellDropHover(
            targetSurfaceId: 'desktop.widget',
            targetZone: widget.zoneId,
            action: widget.action,
            actionLabel: widget.actionLabel,
          );
        },
        onDrop: (payload, _) {
          KitHaptics.click();
          widget.onInternalDrop(payload);
        },
      ),
    );
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_busKey);
    super.dispose();
  }

  void _onBusChanged() {
    final hover = shellCrossSurfaceDragBus.hover;
    final next =
        hover != null &&
        hover.targetSurfaceId == 'desktop.widget' &&
        hover.targetZone == widget.zoneId;
    if (next == _internalHovered) return;
    _internalHovered = next;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final glow = dark ? const Color(0xffffffff) : const Color(0xff000000);
    final duration = KitMotion.duration(context, KitMotion.tap);
    return ApplicationDropTarget(
      mimeTypes: widget.mimeTypes,
      onDrop: (drop) {
        KitHaptics.click();
        widget.onExternalDrop(drop);
      },
      builder: (context, externalHovered) {
        final active = externalHovered || _internalHovered;
        return AnimatedScale(
          scale: active ? 1.015 : 1.0,
          duration: duration,
          curve: KitMotion.outCubic,
          child: AnimatedContainer(
            key: _key,
            duration: duration,
            curve: KitMotion.outCubic,
            foregroundDecoration: active
                ? BoxDecoration(
                    color: glow.withValues(alpha: dark ? 0.10 : 0.06),
                    borderRadius: BorderRadius.circular(widget.radius),
                    border: Border.all(
                      color: glow.withValues(alpha: dark ? 0.34 : 0.22),
                      width: 1.0,
                    ),
                  )
                : const BoxDecoration(),
            child: widget.child,
          ),
        );
      },
    );
  }
}
