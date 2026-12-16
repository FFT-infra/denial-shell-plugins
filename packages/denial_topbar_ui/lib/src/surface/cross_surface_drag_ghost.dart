import 'dart:io' show File;
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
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
import 'package:denial_services/outbound_drag_helpers.dart' show isDragImagePath;
import 'package:flutter/widgets.dart';

import '../bar_status_drag_link.dart' show ccBarDragBridge;

/// Cursor-centered macOS direct-manipulation drag entity overlay rendered
/// inside a full-output `Positioned.fill` in `ShellRuntimeController`.
///
/// Mirrors native macOS drag visuals: translucent real entity (photo thumbnail,
/// bare app icon, or compact circular control disc) anchored under the cursor
/// with minimal Apple HIG corner badges (`+`, `x`, multi-item count), velocity
/// tilt, and smooth snap-back / evaporate release physics.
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
          final targetTilt = (vx * 0.075).clamp(-0.088, 0.088);
          _tiltRad = _tiltRad * 0.65 + targetTilt * 0.35;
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
              if (activePayload.kind == ShellDragPayloadKind.ccTile &&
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
              opacity = 0.90;
              scale = 1.0;
              tilt = KitMotion.reduced(context) ? 0.0 : _tiltRad;
              hover = shellCrossSurfaceDragBus.hover;
            } else if (ended != null && _releaseCtrl.isAnimating) {
              payload = ended.payload;
              final rawT = _releaseCtrl.value.clamp(0.0, 1.0);
              final t = Curves.easeOutCubic.transform(rawT);
              if (ended.outcome == ShellDragEndOutcome.evaporate) {
                scenePoint = Offset(ended.from.dx, ended.from.dy);
                scale = 1.0 + 0.22 * t;
                opacity = (0.90 * (1.0 - t)).clamp(0.0, 1.0);
                tilt = 0.0;
              } else {
                scenePoint = Offset(
                  ended.from.dx + (ended.origin.dx - ended.from.dx) * t,
                  ended.from.dy + (ended.origin.dy - ended.from.dy) * t,
                );
                scale = 1.0 - 0.16 * t;
                opacity = (0.90 * (1.0 - rawT * 0.92)).clamp(0.0, 1.0);
                tilt = 0.0;
              }
              hover = null;
            } else {
              return const SizedBox.shrink();
            }

            final local = ro.globalToLocal(scenePoint);
            final bounds = Offset.zero & ro.size;
            if (!bounds.inflate(64).contains(local)) {
              return const SizedBox.shrink();
            }

            final entitySize = _entitySizeFor(payload);
            final badge = _resolveHigBadge(
              payload: payload,
              hover: hover,
              ccBarHovered: ccBarHovered,
            );
            final springProgress = shellCrossSurfaceDragBus.springLoadProgress;

            // Cursor-centered direct manipulation anchor with badge headroom so
            // top-right corner badges (+ / x) never clip at the top Menu Bar.
            final left = (local.dx - entitySize.width * 0.5)
                .clamp(
                  10.0,
                  math.max(10.0, ro.size.width - entitySize.width - 10.0),
                )
                .toDouble();
            final top = (local.dy - entitySize.height * 0.5)
                .clamp(
                  10.0,
                  math.max(10.0, ro.size.height - entitySize.height - 10.0),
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
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: tilt,
                        child: _MacEntityPreview(
                          payload: payload,
                          size: entitySize,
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

Size _entitySizeFor(ShellDragPayload payload) {
  final thumb = payload.thumbnailPath;
  if (thumb != null && isDragImagePath(thumb)) {
    return const Size(78, 56);
  }
  if (payload.kind == ShellDragPayloadKind.launcherApp ||
      payload.kind == ShellDragPayloadKind.dockApp) {
    return const Size(50, 50);
  }
  if (payload.kind == ShellDragPayloadKind.ccTile) {
    return const Size(38, 38);
  }
  if (payload.kind == ShellDragPayloadKind.barPart) {
    return const Size(34, 34);
  }
  if (payload.kind == ShellDragPayloadKind.text) {
    return const Size(148, 32);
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
  if (ccBarHovered ||
      hover?.mergeTargetId != null ||
      hover?.action == ShellDropAction.copy ||
      hover?.action == ShellDropAction.pin ||
      hover?.action == ShellDropAction.stash ||
      hover?.action == ShellDropAction.setWallpaper ||
      hover?.action == ShellDropAction.merge) {
    return const _HigCornerBadge(icon: KitIcons.plus, color: Color(0xff30d158));
  }
  if (hover != null &&
      (hover.targetSurfaceId == 'dock' ||
          hover.targetSurfaceId.startsWith('dock.')) &&
      payload.kind == ShellDragPayloadKind.launcherApp) {
    return const _HigCornerBadge(icon: KitIcons.plus, color: Color(0xff30d158));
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
  });

  final ShellDragPayload payload;
  final Size size;
  final ShellServices? services;
  final _HigCornerBadge? badge;
  final double springProgress;

  Widget _buildEntityBody(BuildContext context, bool dark) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final rim = (dark ? const Color(0xffffffff) : const Color(0xff000000))
        .withValues(alpha: dark ? 0.28 : 0.14);

    // 1. Live image / screenshot entity: pure rounded photo thumbnail.
    final thumb = payload.thumbnailPath;
    if (thumb != null && isDragImagePath(thumb)) {
      return Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xff000000).withValues(alpha: dark ? 0.42 : 0.24),
              blurRadius: 18,
              offset: const Offset(0, 9),
            ),
            BoxShadow(
              color: const Color(0xff000000).withValues(alpha: 0.12),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Image.file(
                File(thumb),
                fit: BoxFit.cover,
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
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xffffffff).withValues(alpha: 0.48),
                    width: 0.75,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = KitStyle.of(context).accent(theme);
    final count = payload.itemCount;
    final entity = _buildEntityBody(context, dark);

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (count > 1)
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
          Positioned(
            right: -8,
            bottom: -7,
            child: Container(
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
            ),
          ),
        if (badge != null || springProgress > 0.02)
          Positioned(
            right: -7,
            top: -7,
            child: _MacCornerActionBadge(
              badge: badge,
              springProgress: springProgress,
              accent: accent,
            ),
          ),
      ],
    );
  }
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
