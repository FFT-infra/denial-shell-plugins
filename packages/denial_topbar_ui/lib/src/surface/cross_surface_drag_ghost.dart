import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show KitLayerSpace;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart' show kitTileRegistry;
import 'package:denial_services/desktop_files_service.dart' show DesktopFileItem;
import 'package:denial_services/mime_icon_resolver.dart' show MimeIconResolver;
import 'package:denial_services/outbound_drag_helpers.dart' show isDragImagePath;
import 'package:flutter/widgets.dart';

import '../bar_status_drag_link.dart' show ccBarDragBridge;
import '../desktop/desktop_icon_tile.dart'
    show DesktopDragGhostVisual, DesktopIconTile;

/// Cursor-centered macOS direct-manipulation drag entity overlay rendered
/// inside a full-output `Positioned.fill` in `ShellRuntimeController`.
///
/// Mirrors native macOS drag visuals: translucent real entity (photo thumbnail,
/// bare app icon, or compact circular control disc) anchored under the cursor
/// with minimal Apple HIG corner badges (`+`, `x`, multi-item count), velocity
/// tilt, and smooth snap-back / evaporate release physics.
class ShellCrossSurfaceDragGhostOverlay extends StatefulWidget {
  const ShellCrossSurfaceDragGhostOverlay({
    this.services,
    this.outputOrigin,
    this.onReleaseFinished,
    super.key,
  });

  final ShellServices? services;

  /// Top-left logical coordinate of the host output in scene space. When
  /// supplied, frame 1 renders immediately from `constraints.biggest` without
  /// waiting a layout pass for `RenderBox.hasSize`, preventing 1-frame flicker
  /// during handoff from the desktop icons layer.
  final Offset? outputOrigin;

  /// Called the exact frame a snap-back or evaporate release animation finishes
  /// so the host popup layer closes cleanly with zero mid-flight truncation.
  final VoidCallback? onReleaseFinished;

  @override
  State<ShellCrossSurfaceDragGhostOverlay> createState() =>
      _ShellCrossSurfaceDragGhostOverlayState();
}

class _ShellCrossSurfaceDragGhostOverlayState
    extends State<ShellCrossSurfaceDragGhostOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _releaseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  late final Listenable _merged = Listenable.merge(<Listenable>[
    kitCrossSurfaceDragListenable,
    ccBarDragBridge,
  ]);

  ShellDragEndSnapshot? _animatingEnd;
  int _lastEndSeq = 0;

  @override
  void initState() {
    super.initState();
    _merged.addListener(_onDragStateChanged);
    _releaseCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _animatingEnd = null);
        if (!shellCrossSurfaceDragBus.isDragging) {
          widget.onReleaseFinished?.call();
        }
      }
    });
  }

  @override
  void dispose() {
    _merged.removeListener(_onDragStateChanged);
    _releaseCtrl.dispose();
    super.dispose();
  }

  void _onDragStateChanged() {
    if (!mounted) return;
    final active = shellCrossSurfaceDragBus.activePayload;
    final ptr = shellCrossSurfaceDragBus.pointer;
    if (active != null && ptr != null) {
      if (_animatingEnd != null) {
        _releaseCtrl.stop();
        _animatingEnd = null;
      }
      setState(() {});
      return;
    }

    final ended = shellCrossSurfaceDragBus.lastEnded;
    if (ended != null && ended.sequence != _lastEndSeq) {
      _lastEndSeq = ended.sequence;
      if (ended.outcome == ShellDragEndOutcome.snapBack ||
          ended.outcome == ShellDragEndOutcome.evaporate ||
          ended.outcome == ShellDragEndOutcome.absorb) {
        _animatingEnd = ended;
        _releaseCtrl.duration = switch (ended.outcome) {
          ShellDragEndOutcome.absorb => const Duration(milliseconds: 135),
          ShellDragEndOutcome.evaporate => const Duration(milliseconds: 170),
          _ => const Duration(milliseconds: 220),
        };
        _releaseCtrl.forward(from: 0.0);
      } else {
        _animatingEnd = null;
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (overlayCtx, constraints) => AnimatedBuilder(
          animation: _releaseCtrl,
          builder: (context, _) {
            final ro = overlayCtx.findRenderObject();
            final hasBox = ro is RenderBox && ro.hasSize;
            final Size overlaySize;
            if (hasBox) {
              overlaySize = ro.size;
            } else if (widget.outputOrigin != null &&
                constraints.hasBoundedWidth &&
                constraints.hasBoundedHeight) {
              overlaySize = constraints.biggest;
            } else {
              return const SizedBox.shrink();
            }

            final activePayload = shellCrossSurfaceDragBus.activePayload;
            final activePt = shellCrossSurfaceDragBus.pointer;
            final ended = _animatingEnd;

            final ShellDragPayload payload;
            final Offset scenePoint;
            final double opacity;
            final double scale;
            final ShellDropHover? hover;
            final bool ccBarHovered = ccBarDragBridge.hover != null;

            if (activePayload != null && activePt != null) {
              if (activePayload.kind == ShellDragPayloadKind.ccTile &&
                  shellCrossSurfaceDragBus.hover == null &&
                  !ccBarHovered) {
                return const SizedBox.shrink();
              }
              // Stage Manager already renders its own live window card via
              // Flutter Draggable.feedback; avoid stacking a duplicate icon.
              if (activePayload.sourceSurfaceId == 'stageManager') {
                return const SizedBox.shrink();
              }
              payload = activePayload;
              scenePoint = Offset(activePt.dx, activePt.dy);
              final desktopVisual = _desktopVisualOf(payload);
              final nativeNoDrop =
                  shellCrossSurfaceDragBus.isNativeMirrorActive &&
                  _isNativeNoDrop(shellCrossSurfaceDragBus.nativeCursorShape);
              // Authentic macOS Finder drag optics: exact 1.0x size, 0.78
              // translucent ghost (gently dimmed to 0.56 on no-drop zones).
              opacity = nativeNoDrop
                  ? 0.56
                  : (desktopVisual != null ? 0.78 : 0.90);
              scale = 1.0;
              hover = shellCrossSurfaceDragBus.hover;
            } else if (ended != null && _releaseCtrl.isAnimating) {
              if (ended.payload.sourceSurfaceId == 'stageManager') {
                return const SizedBox.shrink();
              }
              payload = ended.payload;
              final desktopVisual = _desktopVisualOf(payload);
              final rawT = _releaseCtrl.value.clamp(0.0, 1.0);
              final t = Curves.easeOutCubic.transform(rawT);
              if (ended.outcome == ShellDragEndOutcome.evaporate) {
                scenePoint = Offset(ended.from.dx, ended.from.dy);
                scale = 1.0 + 0.22 * t;
                opacity = (0.90 * (1.0 - t)).clamp(0.0, 1.0);
              } else if (ended.outcome == ShellDragEndOutcome.absorb) {
                scenePoint = Offset(ended.from.dx, ended.from.dy);
                scale = 1.0 - 0.12 * t;
                opacity = ((desktopVisual != null ? 0.78 : 0.90) * (1.0 - t))
                    .clamp(0.0, 1.0);
              } else {
                scenePoint = Offset(
                  ended.from.dx + (ended.origin.dx - ended.from.dx) * t,
                  ended.from.dy + (ended.origin.dy - ended.from.dy) * t,
                );
                scale = desktopVisual != null ? 1.0 : (1.0 - 0.16 * t);
                opacity = desktopVisual != null
                    ? (0.78 * (1.0 - rawT * 0.45)).clamp(0.0, 1.0)
                    : (0.90 * (1.0 - rawT * 0.92)).clamp(0.0, 1.0);
              }
              hover = null;
            } else {
              return const SizedBox.shrink();
            }

            final layerSpace = KitLayerSpace.maybeOf(context);
            final layerScale = layerSpace?.scale ?? 1.0;
            final local = hasBox
                ? ro.globalToLocal(scenePoint)
                : (layerSpace != null
                      ? layerSpace.point(scenePoint)
                      : (scenePoint - widget.outputOrigin!));
            final bounds = Offset.zero & overlaySize;
            if (!bounds.inflate(96).contains(local)) {
              return const SizedBox.shrink();
            }

            final targetEntitySize = _entitySizeFor(payload, hover);
            final badge = _resolveHigBadge(
              payload: payload,
              hover: hover,
              ccBarHovered: ccBarHovered,
            );
            final springProgress = shellCrossSurfaceDragBus.springLoadProgress;
            final desktopVisual = _desktopVisualOf(payload);

            return TweenAnimationBuilder<Size>(
              tween: Tween<Size>(end: targetEntitySize),
              duration: desktopVisual != null
                  ? Duration.zero
                  : const Duration(milliseconds: 155),
              curve: Curves.easeOutCubic,
              builder: (context, entitySize, _) {
                final double left;
                final double top;
                final double renderScale;
                if (desktopVisual != null) {
                  // DesktopIconsLayer renders in unscaled logical screen pixels;
                  // compensate for any KitLayerSpace shell scale so the ghost
                  // stays 1:1 pixel-identical and locked to the grab point.
                  final invScale = (layerScale - 1.0).abs() > 1e-4
                      ? (1.0 / layerScale)
                      : 1.0;
                  left = local.dx - desktopVisual.grabOffset.dx * invScale;
                  top = local.dy - desktopVisual.grabOffset.dy * invScale;
                  renderScale = scale * invScale;
                } else {
                  final customGrab = _customGrabOffsetOf(payload, entitySize);
                  final anchorOffset =
                      customGrab ??
                      Offset(entitySize.width * 0.5, entitySize.height * 0.5);
                  left = (local.dx - anchorOffset.dx)
                      .clamp(
                        8.0,
                        math.max(
                          8.0,
                          overlaySize.width - entitySize.width - 8.0,
                        ),
                      )
                      .toDouble();
                  top = (local.dy - anchorOffset.dy)
                      .clamp(
                        8.0,
                        math.max(
                          8.0,
                          overlaySize.height - entitySize.height - 8.0,
                        ),
                      )
                      .toDouble();
                  renderScale = scale;
                }

                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned(
                      left: left,
                      top: top,
                      child: Opacity(
                        opacity: opacity,
                        child: Transform.scale(
                          scale: renderScale,
                          alignment: desktopVisual != null
                              ? Alignment.topLeft
                              : Alignment.center,
                          child: _MacEntityPreview(
                            payload: payload,
                            size: entitySize,
                            services: widget.services,
                            badge: badge,
                            actionLabel: hover?.actionLabel,
                            springProgress: springProgress,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

DesktopDragGhostVisual? _desktopVisualOf(ShellDragPayload payload) {
  if (payload.sourceSurfaceId != 'desktop.icons') return null;
  final raw = payload.extra['desktopVisual'];
  return raw is DesktopDragGhostVisual && raw.pile.isNotEmpty ? raw : null;
}

Offset? _customGrabOffsetOf(ShellDragPayload payload, Size entitySize) {
  final rawDx = payload.extra['grabDx'] ?? payload.extra['grabOffsetDx'];
  final rawDy = payload.extra['grabDy'] ?? payload.extra['grabOffsetDy'];
  if (rawDx is! num || rawDy is! num) return null;
  final dx = rawDx.toDouble();
  final dy = rawDy.toDouble();
  final srcW = (payload.extra['sourceWidth'] as num?)?.toDouble();
  final srcH = (payload.extra['sourceHeight'] as num?)?.toDouble();
  if (srcW != null && srcH != null && srcW > 4 && srcH > 4) {
    final ratioW = srcW / math.max(1.0, entitySize.width);
    final ratioH = srcH / math.max(1.0, entitySize.height);
    if (ratioW > 1.35 || ratioH > 1.35) {
      // Wide list rows (Spotlight / Clipboard / Dock Stack) map proportionally
      // so the lifted entity stays naturally anchored beneath the fingertip.
      final mappedX = (dx / srcW).clamp(0.25, 0.75) * entitySize.width;
      final mappedY = (dy / srcH).clamp(0.25, 0.75) * entitySize.height;
      return Offset(mappedX, mappedY);
    }
  }
  return Offset(
    dx.clamp(4.0, math.max(4.0, entitySize.width - 4.0)).toDouble(),
    dy.clamp(4.0, math.max(4.0, entitySize.height - 4.0)).toDouble(),
  );
}

Uint8List? _imageBytesOf(ShellDragPayload payload) {
  final raw = payload.extra['imageBytes'];
  return raw is Uint8List && raw.isNotEmpty ? raw : null;
}

Size _entitySizeFor(ShellDragPayload payload, ShellDropHover? hover) {
  final desktop = _desktopVisualOf(payload);
  if (desktop != null) {
    return Size(desktop.dimensions.cellWidth, desktop.dimensions.cellHeight);
  }
  final overDockOrTaskbar =
      hover != null &&
      (hover.targetSurfaceId == 'dock' ||
          hover.targetSurfaceId.startsWith('dock.') ||
          hover.targetSurfaceId.startsWith('taskbar.'));
  final overDesktop = hover?.targetSurfaceId == 'desktop.icons';

  if (_imageBytesOf(payload) != null) {
    return overDockOrTaskbar ? const Size(64, 52) : const Size(96, 74);
  }
  final thumb = payload.thumbnailPath;
  if (thumb != null && isDragImagePath(thumb)) {
    return overDockOrTaskbar ? const Size(64, 52) : const Size(96, 74);
  }
  if (payload.kind == ShellDragPayloadKind.file ||
      payload.kind == ShellDragPayloadKind.dockFile) {
    if (overDockOrTaskbar) return const Size(62, 66);
    if (overDesktop) return const Size(84, 86);
    return const Size(76, 80);
  }
  if (payload.kind == ShellDragPayloadKind.desktopWidget) {
    final span = payload.widgetGridSpan;
    if (span != null) {
      if (span.cols >= 2 && span.rows >= 2) return const Size(158, 136);
      if (span.cols > span.rows) return const Size(160, 92);
      if (span.rows > span.cols) return const Size(104, 144);
    }
    return const Size(112, 106);
  }
  if (payload.kind == ShellDragPayloadKind.launcherApp ||
      payload.kind == ShellDragPayloadKind.dockApp) {
    final srcIcon = (payload.extra['sourceIconSize'] as num?)?.toDouble();
    if (!overDockOrTaskbar && srcIcon != null && srcIcon >= 36 && srcIcon <= 96) {
      return Size(srcIcon, srcIcon);
    }
    return const Size(50, 50);
  }
  if (payload.kind == ShellDragPayloadKind.ccTile) {
    return const Size(38, 38);
  }
  if (payload.kind == ShellDragPayloadKind.barPart) {
    return const Size(34, 34);
  }
  if (payload.kind == ShellDragPayloadKind.text) {
    return const Size(162, 34);
  }
  if (payload.kind == ShellDragPayloadKind.window) {
    return const Size(42, 42);
  }
  return const Size(48, 48);
}

class _HigCornerBadge {
  const _HigCornerBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;
}

bool _isNativeNoDrop(String? shape) =>
    shape == 'no-drop' || shape == 'not-allowed' || shape == 'dnd-none';

_HigCornerBadge? _resolveHigBadge({
  required ShellDragPayload payload,
  required ShellDropHover? hover,
  required bool ccBarHovered,
}) {
  if (hover?.isRemoveZone == true || hover?.action == ShellDropAction.remove) {
    return const _HigCornerBadge(icon: KitIcons.xmark, color: Color(0xffff453a));
  }
  if (hover?.action == ShellDropAction.trash) {
    return const _HigCornerBadge(icon: KitIcons.trash, color: Color(0xffff453a));
  }
  if (hover?.action == ShellDropAction.openWith) {
    return const _HigCornerBadge(
      icon: KitIcons.chevronRight,
      color: Color(0xff0a84ff),
    );
  }
  if (ccBarHovered ||
      hover?.mergeTargetId != null ||
      hover?.action == ShellDropAction.copy ||
      hover?.action == ShellDropAction.pin ||
      hover?.action == ShellDropAction.stash ||
      hover?.action == ShellDropAction.setWallpaper ||
      hover?.action == ShellDropAction.merge) {
    return const _HigCornerBadge(icon: KitIcons.plus, color: Color(0xff30d158));
  }
  if (hover?.action == ShellDropAction.move) {
    if (shellCrossSurfaceDragBus.isCopyModifierActive) {
      return const _HigCornerBadge(
        icon: KitIcons.plus,
        color: Color(0xff30d158),
      );
    }
    // Repositioning a desktop icon on the blank desktop canvas is a normal
    // move with no corner badge (matching macOS Finder).
    if (payload.sourceSurfaceId == 'desktop.icons' &&
        hover?.targetZone == 'canvas') {
      return null;
    }
    return const _HigCornerBadge(
      icon: KitIcons.chevronRight,
      color: Color(0xff0a84ff),
    );
  }
  if (hover != null &&
      (hover.targetSurfaceId == 'dock' ||
          hover.targetSurfaceId.startsWith('dock.')) &&
      payload.kind == ShellDragPayloadKind.launcherApp) {
    return const _HigCornerBadge(icon: KitIcons.plus, color: Color(0xff30d158));
  }
  if (shellCrossSurfaceDragBus.isNativeMirrorActive &&
      shellCrossSurfaceDragBus.isNativeOverExternalWindow) {
    final shape = shellCrossSurfaceDragBus.nativeCursorShape;
    if (_isNativeNoDrop(shape)) return null;
    if (shape == 'move' || shape == 'dnd-move') {
      return const _HigCornerBadge(
        icon: KitIcons.chevronRight,
        color: Color(0xff0a84ff),
      );
    }
    return const _HigCornerBadge(
      icon: KitIcons.plus,
      color: Color(0xff30d158),
    );
  }
  return null;
}

class _MacEntityPreview extends StatelessWidget {
  const _MacEntityPreview({
    required this.payload,
    required this.size,
    required this.services,
    required this.badge,
    required this.springProgress,
    this.actionLabel,
  });

  final ShellDragPayload payload;
  final Size size;
  final ShellServices? services;
  final _HigCornerBadge? badge;
  final String? actionLabel;
  final double springProgress;

  Widget _buildEntityBody(BuildContext context, bool dark) {
    final desktop = _desktopVisualOf(payload);
    if (desktop != null) {
      return _buildDesktopIconVisual(desktop);
    }

    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final rim = (dark ? const Color(0xffffffff) : const Color(0xff000000))
        .withValues(alpha: dark ? 0.28 : 0.14);

    // 1. Live image / screenshot / clipboard-image entity: rounded photo frame.
    final imageBytes = _imageBytesOf(payload);
    final thumb = payload.thumbnailPath;
    if (imageBytes != null || (thumb != null && isDragImagePath(thumb))) {
      return SizedBox(
        width: size.width,
        height: size.height,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xE8FFFFFF),
                width: 2.0,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xff000000).withValues(
                    alpha: dark ? 0.42 : 0.26,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
                const BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: imageBytes != null
                  ? Image.memory(
                      imageBytes,
                      fit: BoxFit.contain,
                      cacheWidth: 220,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                    )
                  : Image.file(
                      File(thumb!),
                      fit: BoxFit.contain,
                      cacheWidth: 220,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => _iconTile(
                        context,
                        icon: KitIcons.photo,
                        radius: 10,
                        dark: dark,
                        ink: ink,
                        rim: rim,
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    // 1b. Non-desktop file / folder payloads (Dock Stack, Spotlight, Island):
    // render real MIME / folder icon + crisp macOS drop-shadow filename.
    if (payload.kind == ShellDragPayloadKind.file ||
        payload.kind == ShellDragPayloadKind.dockFile) {
      return _buildRichFileEntity(context, dark: dark, ink: ink, rim: rim);
    }

    // 1c. Desktop Widget drag: frosted macOS widget footprint card.
    if (payload.kind == ShellDragPayloadKind.desktopWidget) {
      return _buildDesktopWidgetCard(context, dark: dark, ink: ink, rim: rim);
    }

    // 2. Application / Window icon: bare floating icon with authentic drop shadow.
    final appId = payload.appId;
    if (appId != null && services != null) {
      return SizedBox(
        width: size.width,
        height: size.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xff000000).withValues(alpha: dark ? 0.36 : 0.20),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: services!.buildApplicationIcon(context, appId),
        ),
      );
    }

    // 3. Text snippet: restrained frosted text slip (no colored border, no caption).
    if (payload.kind == ShellDragPayloadKind.text) {
      final previewText = (payload.textPayload ?? payload.label)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xff000000).withValues(alpha: dark ? 0.30 : 0.14),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: GlassCard(
          radius: 9,
          tier: KitTier.popover,
          minOpacity: dark ? 0.74 : 0.86,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: rim, width: 0.65),
            ),
            child: Text(
              previewText.isEmpty ? payload.id : previewText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: ink,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      );
    }

    // 4. Control Center tile / Menu Bar part / File / Folder: compact frosted icon disc or sheet.
    final iconName =
        payload.iconName ??
        (payload.kind == ShellDragPayloadKind.ccTile
            ? kitTileRegistry.byId(payload.id)?.iconName
            : null);
    final isCircular =
        payload.kind == ShellDragPayloadKind.ccTile ||
        payload.kind == ShellDragPayloadKind.barPart;
    return _iconTile(
      context,
      icon: _resolveGlyph(payload.kind, iconName, payload.id),
      radius: isCircular ? size.width * 0.5 : 12.0,
      dark: dark,
      ink: ink,
      rim: rim,
    );
  }

  Widget _buildDesktopWidgetCard(
    BuildContext context, {
    required bool dark,
    required Color ink,
    required Color rim,
  }) {
    final glyph = _resolveGlyph(payload.kind, payload.iconName, payload.id);
    final span = payload.widgetGridSpan;
    final spanTag = span != null ? '${span.cols}x${span.rows}' : null;
    final title = payload.label.trim().isNotEmpty
        ? payload.label.trim()
        : payload.id;
    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: dark ? 0.36 : 0.18),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: GlassCard(
        radius: 18,
        tier: KitTier.popover,
        minOpacity: dark ? 0.68 : 0.82,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: rim, width: 0.75),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Icon(glyph, size: 22, color: ink.withValues(alpha: 0.92)),
                  if (spanTag != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: dark ? 0.12 : 0.08),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        spanTag,
                        style: KitTypography.caption.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: ink.withValues(alpha: 0.78),
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: ink,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRichFileEntity(
    BuildContext context, {
    required bool dark,
    required Color ink,
    required Color rim,
  }) {
    final firstPath = payload.filePaths.firstOrNull ?? payload.id;
    final isDir =
        payload.iconName == 'folder' || payload.extra['isDirectory'] == true;
    final iconAsset = isDir
        ? MimeIconResolver.iconAssetByNameCached('folder')
        : (firstPath.startsWith('/')
              ? MimeIconResolver.iconAssetPathCached(firstPath)
              : null);
    final iconDim = (size.width * 0.68).clamp(40.0, 56.0).toDouble();
    final Widget glyph = iconAsset != null
        ? SizedBox(
            width: iconDim,
            height: iconDim,
            child: DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xff000000).withValues(
                      alpha: dark ? 0.34 : 0.22,
                    ),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: AppIconImage(iconPath: iconAsset),
            ),
          )
        : _iconTile(
            context,
            icon: isDir ? KitIcons.folder : KitIcons.doc,
            radius: 12,
            dark: dark,
            ink: ink,
            rim: rim,
          );
    final name = payload.label.trim().isNotEmpty
        ? payload.label.trim()
        : firstPath.split('/').last;
    return SizedBox(
      width: size.width,
      height: size.height,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(width: iconDim, height: iconDim, child: glyph),
          if (name.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.0,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFFFFFFFF),
                  decoration: TextDecoration.none,
                  shadows: const <Shadow>[
                    Shadow(
                      color: Color(0xD8000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                    Shadow(
                      color: Color(0x88000000),
                      blurRadius: 9,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _iconTile(
    BuildContext context, {
    required IconData icon,
    required double radius,
    required bool dark,
    required Color ink,
    required Color rim,
  }) {
    final glyphSize = size.width >= 46 ? 22.0 : 17.5;
    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: dark ? 0.36 : 0.18),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: GlassCard(
        radius: radius,
        tier: KitTier.popover,
        minOpacity: dark ? 0.72 : 0.86,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: rim, width: 0.75),
          ),
          child: Center(child: Icon(icon, size: glyphSize, color: ink)),
        ),
      ),
    );
  }

  Widget _buildDesktopIconVisual(DesktopDragGhostVisual desktop) {
    Widget tileFor(DesktopFileItem item) => DesktopIconTile(
      item: item,
      style: desktop.style,
      sizePreset: desktop.sizePreset,
      dimensions: desktop.dimensions,
      selected: false,
      hasDesktopFocus: true,
      isDropTarget: false,
      isRenaming: false,
      isGhost: true,
    );
    final members = desktop.formation.isNotEmpty
        ? desktop.formation
        : <({DesktopFileItem item, Offset relativeOffset})>[
            for (final it in desktop.pile)
              (item: it, relativeOffset: Offset.zero),
          ];
    if (members.length <= 1) {
      return SizedBox(
        width: size.width,
        height: size.height,
        child: tileFor(members.first.item),
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: desktop.collapsed,
      builder: (context, collapsed, _) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: collapsed ? 1.0 : 0.0),
        duration: KitMotion.duration(
          context,
          const Duration(milliseconds: 165),
        ),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) {
          // Paint back-to-front so leader (index 0) always rides on top.
          return SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                for (var i = members.length - 1; i >= 0; i--)
                  () {
                    final m = members[i];
                    final targetOffset = switch (i) {
                      0 => Offset.zero,
                      1 => const Offset(6, 2),
                      2 => const Offset(-6, 3),
                      _ => Offset.zero,
                    };
                    final targetAngle = switch (i) {
                      1 => 0.085,
                      2 => -0.11,
                      _ => 0.0,
                    };
                    final targetOpacity = switch (i) {
                      0 => 1.0,
                      1 => 0.85,
                      2 => 0.72,
                      _ => 0.0,
                    };
                    final dx =
                        m.relativeOffset.dx +
                        (targetOffset.dx - m.relativeOffset.dx) * t;
                    final dy =
                        m.relativeOffset.dy +
                        (targetOffset.dy - m.relativeOffset.dy) * t;
                    final op = (1.0 + (targetOpacity - 1.0) * t).clamp(0.0, 1.0);
                    if (op <= 0.01) return const SizedBox.shrink();
                    return Positioned(
                      left: dx,
                      top: dy,
                      width: size.width,
                      height: size.height,
                      child: Opacity(
                        opacity: op,
                        child: Transform.rotate(
                          angle: targetAngle * t,
                          child: tileFor(m.item),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = KitStyle.of(context).accent(theme);
    final count = payload.itemCount;
    final desktopVisual = _desktopVisualOf(payload);
    final isDesktopIcon = desktopVisual != null;
    final entity = _buildEntityBody(context, dark);

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (count > 1 && !isDesktopIcon)
          Positioned(
            left: 4,
            top: 3,
            right: -4,
            bottom: -3,
            child: Transform.rotate(
              angle: 0.065,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: (dark
                          ? const Color(0xff2c2c2e)
                          : const Color(0xfff4f4f6))
                      .withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (dark
                            ? const Color(0xffffffff)
                            : const Color(0xff000000))
                        .withValues(alpha: 0.16),
                    width: 0.75,
                  ),
                ),
              ),
            ),
          ),
        entity,
        if (count > 1)
          if (isDesktopIcon)
            Positioned(
              right: 4,
              top: 0,
              child: ValueListenableBuilder<bool>(
                valueListenable: desktopVisual.collapsed,
                builder: (_, collapsed, child) =>
                    collapsed ? child! : const SizedBox.shrink(),
                child: _CountBadgePill(count: count),
              ),
            )
          else
            Positioned(
              right: -8,
              bottom: -7,
              child: _CountBadgePill(count: count),
            ),
        if (isDesktopIcon)
          Positioned(
            left: count > 1 ? 4 : null,
            right: count > 1 ? null : 4,
            top: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: desktopVisual.copyMode,
              builder: (_, isCopy, _) {
                final effectiveBadge = badge ??
                    (isCopy
                        ? const _HigCornerBadge(
                            icon: KitIcons.plus,
                            color: Color(0xff30d158),
                          )
                        : null);
                if (effectiveBadge == null && springProgress <= 0.02) {
                  return const SizedBox.shrink();
                }
                return _MacCornerActionBadge(
                  badge: effectiveBadge,
                  springProgress: springProgress,
                  accent: accent,
                );
              },
            ),
          )
        else if (badge != null || springProgress > 0.02)
          Positioned(
            right: -7,
            top: -7,
            child: _MacCornerActionBadge(
              badge: badge,
              springProgress: springProgress,
              accent: accent,
            ),
          ),
        if (actionLabel != null && actionLabel!.trim().isNotEmpty)
          Positioned(
            left: -60,
            right: -60,
            bottom: -26,
            child: Center(
              child: _DropActionPill(label: actionLabel!.trim(), dark: dark),
            ),
          ),
      ],
    );
  }
}

class _DropActionPill extends StatelessWidget {
  const _DropActionPill({required this.label, required this.dark});

  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: dark ? const Color(0xD81C2029) : const Color(0xE8F6F8FC),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: dark ? const Color(0x38FFFFFF) : const Color(0x26000000),
        width: 0.75,
      ),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x38000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: KitTypography.caption.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: dark ? const Color(0xFFF5F7FA) : const Color(0xFF141821),
        decoration: TextDecoration.none,
      ),
    ),
  );
}

class _CountBadgePill extends StatelessWidget {
  const _CountBadgePill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
    decoration: BoxDecoration(
      color: const Color(0xffff3b30),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: const Color(0xffffffff).withValues(alpha: 0.90),
        width: 1.2,
      ),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x40000000),
          blurRadius: 4,
          offset: Offset(0, 1.5),
        ),
      ],
    ),
    child: Text(
      '$count',
      style: KitTypography.caption.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: const Color(0xffffffff),
        decoration: TextDecoration.none,
      ),
    ),
  );
}

class _MacCornerActionBadge extends StatelessWidget {
  const _MacCornerActionBadge({
    required this.badge,
    required this.springProgress,
    required this.accent,
  });

  final _HigCornerBadge? badge;
  final double springProgress;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final hasBadge = badge != null;
    final bg = badge?.color ?? accent;
    return SizedBox(
      width: 22,
      height: 22,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (springProgress > 0.02)
            CustomPaint(
              size: const Size(22, 22),
              painter: _SpringRingPainter(progress: springProgress, color: bg),
            ),
          if (hasBadge)
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xffffffff).withValues(alpha: 0.92),
                  width: 1.2,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x48000000),
                    blurRadius: 4,
                    offset: Offset(0, 1.5),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  badge!.icon,
                  size: 10.5,
                  color: const Color(0xffffffff),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpringRingPainter extends CustomPainter {
  const _SpringRingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = size.width * 0.5 - 1.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi * 0.5,
      math.pi * 2.0 * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_SpringRingPainter old) =>
      old.progress != progress || old.color != color;
}

IconData _resolveGlyph(
  ShellDragPayloadKind kind,
  String? iconName,
  String id,
) {
  final key = (iconName ?? id).toLowerCase();
  if (key.contains('wifi')) return KitIcons.wifi;
  if (key.contains('bluetooth')) return KitIcons.bluetooth;
  if (key.contains('focus') || key.contains('moon') || key.contains('dnd')) {
    return KitIcons.moonFill;
  }
  if (key.contains('display') || key.contains('bright') || key.contains('sun')) {
    return KitIcons.sunMaxFill;
  }
  if (key.contains('sound') || key.contains('audio') || key.contains('vol')) {
    return KitIcons.volumeUp;
  }
  if (key.contains('battery') || key.contains('power')) {
    return KitIcons.batteryFull;
  }
  if (key.contains('stage') || key.contains('window')) {
    return KitIcons.macwindow;
  }
  if (key.contains('media') || key.contains('music') || key.contains('play')) {
    return KitIcons.playFill;
  }
  if (key.contains('timer') || key.contains('clock')) return KitIcons.timer;
  if (key.contains('camera') || key.contains('screen') || key.contains('rec')) {
    return KitIcons.camera;
  }
  if (key.contains('night') || key.contains('theme') || key.contains('dark')) {
    return KitIcons.circleHalf;
  }
  if (key.contains('weather')) return KitIcons.cloudSunFill;
  if (key.contains('clip')) return KitIcons.clipboard;
  if (key.contains('search')) return KitIcons.search;
  if (key.contains('notif') || key.contains('bell')) return KitIcons.bellFill;
  if (key.contains('keyboard')) return KitIcons.keyboard;
  if (key.contains('trash')) return KitIcons.trash;

  return switch (kind) {
    ShellDragPayloadKind.file || ShellDragPayloadKind.dockFile => KitIcons.doc,
    ShellDragPayloadKind.dockFolder => KitIcons.folder,
    ShellDragPayloadKind.text => KitIcons.clipboard,
    ShellDragPayloadKind.window => KitIcons.macwindow,
    ShellDragPayloadKind.islandHost => KitIcons.capsuleFill,
    ShellDragPayloadKind.desktopWidget ||
    ShellDragPayloadKind.dockWidget => KitIcons.squareGrid,
    _ => KitIcons.sparkles,
  };
}
