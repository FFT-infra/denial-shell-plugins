import 'dart:io' show File;
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart' show kitTileRegistry;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:flutter/widgets.dart';

import '../bar_status_drag_link.dart' show ccBarDragBridge;

/// Floating cursor-following macOS Liquid Glass drag preview rendered inside a
/// full-output `Positioned.fill` in `ShellRuntimeController` while
/// [shellCrossSurfaceDragBus] is active or playing a snap-back / evaporate
/// release animation.
class ShellCrossSurfaceDragGhostOverlay extends StatefulWidget {
  const ShellCrossSurfaceDragGhostOverlay({this.services, super.key});

  final ShellServices? services;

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
  ShellDragPoint? _lastPointer;
  DateTime? _lastPointerTime;
  double _tiltRad = 0.0;

  @override
  void initState() {
    super.initState();
    _merged.addListener(_onDragStateChanged);
    _releaseCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _animatingEnd = null);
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
      final now = DateTime.now();
      if (_lastPointer != null && _lastPointerTime != null) {
        final dtMs = now.difference(_lastPointerTime!).inMilliseconds;
        if (dtMs > 0 && dtMs < 120) {
          final vx = (ptr.dx - _lastPointer!.dx) / dtMs;
          final targetTilt = (vx * 0.085).clamp(-0.095, 0.095);
          _tiltRad = _tiltRad * 0.62 + targetTilt * 0.38;
        } else {
          _tiltRad *= 0.5;
        }
      }
      _lastPointer = ptr;
      _lastPointerTime = now;
      setState(() {});
      return;
    }

    _lastPointer = null;
    _lastPointerTime = null;
    _tiltRad = 0.0;

    final ended = shellCrossSurfaceDragBus.lastEnded;
    if (ended != null && ended.sequence != _lastEndSeq) {
      _lastEndSeq = ended.sequence;
      if (ended.outcome == ShellDragEndOutcome.snapBack ||
          ended.outcome == ShellDragEndOutcome.evaporate) {
        _animatingEnd = ended;
        _releaseCtrl.duration = ended.outcome == ShellDragEndOutcome.evaporate
            ? const Duration(milliseconds: 170)
            : const Duration(milliseconds: 220);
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
            if (ro is! RenderBox || !ro.hasSize) {
              return const SizedBox.shrink();
            }

            final activePayload = shellCrossSurfaceDragBus.activePayload;
            final activePt = shellCrossSurfaceDragBus.pointer;
            final ended = _animatingEnd;

            final ShellDragPayload payload;
            final Offset scenePoint;
            final double opacity;
            final double scale;
            final double tilt;
            final ShellDropHover? hover;
            final bool ccBarHovered = ccBarDragBridge.hover != null;

            if (activePayload != null && activePt != null) {
              final isDirectCc = activePayload.extra['direct'] == true;
              if (activePayload.kind == ShellDragPayloadKind.ccTile &&
                  !isDirectCc &&
                  shellCrossSurfaceDragBus.hover == null &&
                  !ccBarHovered) {
                return const SizedBox.shrink();
              }
              if (activePayload.kind == ShellDragPayloadKind.window &&
                  activePayload.sourceSurfaceId == 'stageManager' &&
                  shellCrossSurfaceDragBus.hover == null) {
                return const SizedBox.shrink();
              }
              payload = activePayload;
              scenePoint = Offset(activePt.dx, activePt.dy);
              opacity = 1.0;
              scale = 1.0;
              tilt = KitMotion.reduced(context) ? 0.0 : _tiltRad;
              hover = shellCrossSurfaceDragBus.hover;
            } else if (ended != null && _releaseCtrl.isAnimating) {
              payload = ended.payload;
              final rawT = _releaseCtrl.value.clamp(0.0, 1.0);
              final t = Curves.easeOutCubic.transform(rawT);
              if (ended.outcome == ShellDragEndOutcome.evaporate) {
                scenePoint = Offset(ended.from.dx, ended.from.dy);
                scale = 1.0 + 0.18 * t;
                opacity = (1.0 - t).clamp(0.0, 1.0);
                tilt = 0.0;
              } else {
                scenePoint = Offset(
                  ended.from.dx + (ended.origin.dx - ended.from.dx) * t,
                  ended.from.dy + (ended.origin.dy - ended.from.dy) * t,
                );
                scale = 1.0 - 0.14 * t;
                opacity = (1.0 - rawT * 0.92).clamp(0.0, 1.0);
                tilt = 0.0;
              }
              hover = null;
            } else {
              return const SizedBox.shrink();
            }

            final local = ro.globalToLocal(scenePoint);
            final bounds = Offset.zero & ro.size;
            if (!bounds.inflate(48).contains(local)) {
              return const SizedBox.shrink();
            }

            final badge = _resolveBadgeSpec(
              context,
              payload: payload,
              hover: hover,
              ccBarHovered: ccBarHovered,
            );
            final springProgress = shellCrossSurfaceDragBus.springLoadProgress;

            const cardMaxWidth = 236.0;
            final left = (local.dx + 14)
                .clamp(
                  8.0,
                  math.max(8.0, ro.size.width - cardMaxWidth - 8.0),
                )
                .toDouble();
            final top = (local.dy + 12)
                .clamp(
                  8.0,
                  math.max(8.0, ro.size.height - 68.0),
                )
                .toDouble();

            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned(
                  left: left,
                  top: top,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.topLeft,
                      child: Transform.rotate(
                        angle: tilt,
                        child: _MacDragPreviewCard(
                          payload: payload,
                          services: widget.services,
                          badge: badge,
                          springProgress: springProgress,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DragBadgeSpec {
  const _DragBadgeSpec({
    required this.icon,
    required this.color,
    this.caption,
  });

  final IconData icon;
  final Color color;
  final String? caption;
}

_DragBadgeSpec? _resolveBadgeSpec(
  BuildContext context, {
  required ShellDragPayload payload,
  required ShellDropHover? hover,
  required bool ccBarHovered,
}) {
  final zh = kitIsChinese(context);
  final accent = KitStyle.of(context).accent(context.shellTheme);
  final islandHint = payload.kind == ShellDragPayloadKind.islandHost
      ? payload.extra['snapHint']?.toString()
      : null;

  if (hover?.isRemoveZone == true || hover?.action == ShellDropAction.remove) {
    return _DragBadgeSpec(
      icon: KitIcons.xmark,
      color: const Color(0xffff453a),
      caption: hover?.actionLabel ?? (zh ? '移除' : 'Remove'),
    );
  }
  if (hover?.action == ShellDropAction.trash) {
    return _DragBadgeSpec(
      icon: KitIcons.trash,
      color: const Color(0xffff453a),
      caption: hover?.actionLabel ?? (zh ? '移到废纸篓' : 'Move to Trash'),
    );
  }
  if (hover?.mergeTargetId != null || hover?.action == ShellDropAction.merge) {
    return _DragBadgeSpec(
      icon: KitIcons.plus,
      color: const Color(0xff30d158),
      caption: hover?.actionLabel ?? (zh ? '合并分组' : 'Merge Group'),
    );
  }
  if (ccBarHovered) {
    return _DragBadgeSpec(
      icon: KitIcons.plus,
      color: const Color(0xff30d158),
      caption: zh ? '固定到菜单栏' : 'Pin to Menu Bar',
    );
  }
  if (hover != null) {
    final action = hover.action;
    if (action == ShellDropAction.stash) {
      return _DragBadgeSpec(
        icon: KitIcons.plus,
        color: const Color(0xff30d158),
        caption: hover.actionLabel ?? (zh ? '暂存到灵动岛' : 'Stash in Island'),
      );
    }
    if (action == ShellDropAction.copy) {
      return _DragBadgeSpec(
        icon: KitIcons.plus,
        color: const Color(0xff30d158),
        caption: hover.actionLabel ?? (zh ? '拷贝到此处' : 'Copy Here'),
      );
    }
    if (action == ShellDropAction.pin) {
      return _DragBadgeSpec(
        icon: KitIcons.plus,
        color: const Color(0xff30d158),
        caption: hover.actionLabel ?? (zh ? '固定到此处' : 'Pin Here'),
      );
    }
    if (action == ShellDropAction.setWallpaper) {
      return _DragBadgeSpec(
        icon: KitIcons.photo,
        color: const Color(0xff30d158),
        caption: hover.actionLabel ?? (zh ? '设为壁纸' : 'Set Wallpaper'),
      );
    }
    if (action == ShellDropAction.openWith) {
      return _DragBadgeSpec(
        icon: KitIcons.chevronRight,
        color: accent,
        caption: hover.actionLabel ?? (zh ? '打开方式' : 'Open With'),
      );
    }
    if (action == ShellDropAction.switchWorkspace) {
      return _DragBadgeSpec(
        icon: KitIcons.rectangleStack,
        color: accent,
        caption: hover.actionLabel ?? (zh ? '移至工作区' : 'Move to Space'),
      );
    }
    if (hover.targetSurfaceId == 'dock' ||
        hover.targetSurfaceId.startsWith('dock.')) {
      return _DragBadgeSpec(
        icon: KitIcons.plus,
        color: const Color(0xff30d158),
        caption:
            hover.actionLabel ??
            (payload.kind == ShellDragPayloadKind.launcherApp
                ? (zh ? '固定到程序坞' : 'Pin to Dock')
                : (zh ? '嵌入程序坞' : 'Add to Dock')),
      );
    }
    return _DragBadgeSpec(
      icon: KitIcons.plus,
      color: accent,
      caption: hover.actionLabel ?? (zh ? '放置到此处' : 'Drop Here'),
    );
  }
  if (islandHint != null && islandHint.isNotEmpty) {
    return _DragBadgeSpec(
      icon: KitIcons.capsuleFill,
      color: accent,
      caption: islandHint,
    );
  }
  return null;
}

class _MacDragPreviewCard extends StatelessWidget {
  const _MacDragPreviewCard({
    required this.payload,
    required this.services,
    required this.badge,
    required this.springProgress,
  });

  final ShellDragPayload payload;
  final ShellServices? services;
  final _DragBadgeSpec? badge;
  final double springProgress;

  String _resolveTitle(BuildContext context) {
    if (payload.label.trim().isNotEmpty && payload.label != payload.id) {
      return payload.label.trim();
    }
    if (payload.kind == ShellDragPayloadKind.ccTile) {
      final spec = kitTileRegistry.byId(payload.id);
      if (spec != null && spec.title.isNotEmpty) return spec.title;
    }
    if (payload.kind == ShellDragPayloadKind.file &&
        payload.filePaths.isNotEmpty) {
      final p = payload.filePaths.first;
      final seg = p.split('/').where((s) => s.isNotEmpty).lastOrNull;
      if (seg != null && seg.isNotEmpty) return seg;
    }
    return payload.label.trim().isNotEmpty ? payload.label.trim() : payload.id;
  }

  Widget _buildLeadingVisual(BuildContext context, Color accent) {
    final thumb = payload.thumbnailPath;
    if (thumb != null && ShellOutboundDrag.isImagePath(thumb)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Image.file(
            File(thumb),
            fit: BoxFit.cover,
            cacheWidth: 108,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => _glyphPlate(KitIcons.photo, accent),
          ),
        ),
      );
    }

    final appId = payload.appId;
    if (appId != null && services != null) {
      return SizedBox(
        width: 32,
        height: 32,
        child: services!.buildApplicationIcon(context, appId),
      );
    }

    final iconName =
        payload.iconName ??
        (payload.kind == ShellDragPayloadKind.ccTile
            ? kitTileRegistry.byId(payload.id)?.iconName
            : null);
    return _glyphPlate(_resolveGlyph(payload.kind, iconName, payload.id), accent);
  }

  Widget _glyphPlate(IconData icon, Color accent) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Icon(icon, size: 16, color: accent)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = KitStyle.of(context).accent(theme);
    final title = _resolveTitle(context);
    final count = payload.itemCount;
    final rimColor = (dark ? const Color(0xffffffff) : const Color(0xff000000))
        .withValues(alpha: dark ? 0.22 : 0.12);

    final mainCard = Container(
      constraints: const BoxConstraints(maxWidth: 224),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: dark ? 0.34 : 0.18),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: dark ? 0.16 : 0.08),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: GlassCard(
        radius: 13,
        tier: KitTier.popover,
        minOpacity: dark ? 0.72 : 0.84,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: rimColor, width: 0.75),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildLeadingVisual(context, accent),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (badge?.caption != null) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        badge!.caption!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: badge!.color,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (count > 1) ...<Widget>[
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(999),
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
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (count > 1)
          Positioned(
            left: 5,
            top: 4,
            right: -5,
            bottom: -4,
            child: Transform.rotate(
              angle: 0.045,
              child: Container(
                decoration: BoxDecoration(
                  color: (dark
                          ? const Color(0xff2c2c2e)
                          : const Color(0xfff5f5f7))
                      .withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: rimColor, width: 0.75),
                ),
              ),
            ),
          ),
        mainCard,
        if (badge != null || springProgress > 0.02)
          Positioned(
            right: -7,
            top: -7,
            child: _DragActionBadge(
              badge: badge,
              springProgress: springProgress,
              accent: accent,
            ),
          ),
      ],
    );
  }
}

class _DragActionBadge extends StatelessWidget {
  const _DragActionBadge({
    required this.badge,
    required this.springProgress,
    required this.accent,
  });

  final _DragBadgeSpec? badge;
  final double springProgress;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final bg = badge?.color ?? accent;
    final glyph = badge?.icon ?? KitIcons.chevronRight;
    return SizedBox(
      width: 22,
      height: 22,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (springProgress > 0.02)
            CustomPaint(
              size: const Size(22, 22),
              painter: _SpringRingPainter(
                progress: springProgress,
                color: bg,
              ),
            ),
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xff000000).withValues(alpha: 0.28),
                  blurRadius: 4,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                glyph,
                size: 11,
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
    final radius = size.width * 0.5 - 0.8;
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
