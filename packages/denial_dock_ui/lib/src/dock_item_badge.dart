part of 'dock_item.dart';

extension _DockItemBadge on _DockItemWidgetState {
  Widget _buildAnimatedIconSlot(
    BuildContext context, {
    required ShellThemeData theme,
    required ShellColorScheme colors,
    required double size,
    required bool active,
    required bool inactivePin,
    required bool liquid,
    required String? title,
    required DockAttentionPresentation attentionPresentation,
    required bool taskbarAmber,
    required Offset offset,
    required double? progress,
    required bool? muted,
  }) {
    return Positioned.fill(
                          child: Row(
                            children: [
                              AnimatedBuilder(
                    animation: Listenable.merge(<Listenable>[
                      _attention,
                      _hoverAnim,
                    ]),
                    builder: (context, child) {
                      final hoverT = _hoverAnim.value;
                      final hoverHopLift =
                          widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.hop &&
                              !widget.motion.reduced &&
                              hoverT > 0 &&
                              hoverT < 1
                          ? math.sin(hoverT * math.pi) * size * 0.22
                          : 0.0;
                      final pulseWave =
                          widget.hoverAnimationStyle ==
                              DockHoverAnimationStyle.pulse
                          ? 0.5 - 0.5 * math.cos(hoverT * math.pi)
                          : 0.0;
                      final pulseScale =
                          !widget.motion.reduced &&
                              widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.pulse &&
                              _itemHovered
                          ? 1.0 + 0.07 * pulseWave
                          : 1.0;
                      final pulseOpacity =
                          widget.motion.reduced &&
                              widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.pulse &&
                              _itemHovered
                          ? 1.0 - 0.20 * pulseWave
                          : 1.0;
                      final bounceLift =
                          attentionPresentation ==
                              DockAttentionPresentation.bounce
                          ? widget.motion.attentionLift(_attention.value, size)
                          : 0.0;
                      final bounceOpacity =
                          attentionPresentation ==
                              DockAttentionPresentation.bounce
                          ? widget.motion.attentionOpacity(_attention.value)
                          : 1.0;
                      final attentionWave =
                          0.5 - 0.5 * math.cos(_attention.value * 2 * math.pi);
                      final glowAlpha =
                          attentionPresentation ==
                              DockAttentionPresentation.glow
                          ? 0.35 + 0.45 * attentionWave
                          : 0.0;
                      final amberWashAlpha = taskbarAmber
                          ? (widget.motion.reduced
                                ? 0.18
                                : 0.12 + 0.14 * attentionWave)
                          : 0.0;
                      return Transform.translate(
                        // One hop at the start of each period, then a rest.
                        offset: offset + _away * (bounceLift + hoverHopLift),
                        // With reduced motion nothing hops, and the dock has no
                        // still marker for attention, so the icon dims in the
                        // same rhythm instead.
                        child: Transform.scale(
                          scale: pulseScale,
                          child: Opacity(
                            opacity: bounceOpacity * pulseOpacity,
                            child: amberWashAlpha > 0
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        DockAttentionBridge
                                            .taskbarAmberGlowArgb,
                                      ).withValues(alpha: amberWashAlpha),
                                      borderRadius: BorderRadius.circular(
                                        kitStyle.value.corner(8),
                                      ),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: const Color(
                                            DockAttentionBridge
                                                .taskbarAmberPillArgb,
                                          ).withValues(
                                            alpha: amberWashAlpha * 0.9,
                                          ),
                                          blurRadius: size * 0.24,
                                        ),
                                      ],
                                    ),
                                    child: child,
                                  )
                                : glowAlpha > 0
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        size * 0.24,
                                      ),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: theme.kitAccent.withValues(
                                            alpha: glowAlpha,
                                          ),
                                          blurRadius: size * 0.28,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                    child: child,
                                  )
                                : child,
                          ),
                        ),
                      );
                    },
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: AnimatedOpacity(
                              duration: KitMotion.duration(
                                context,
                                KitMotion.turn,
                              ),
                              curve: KitMotion.out,
                              opacity:
                                  (inactivePin ? _inactivePinOpacity : 1.0) *
                                  _launchPulse,
                              // A held icon gives a little, and a liquid
                              // look lets it spring back past its size.
                              child: AnimatedScale(
                                scale: _pressed
                                    ? widget.metrics.pressScale
                                    : 1,
                                duration: KitMotion.duration(
                                  context,
                                  liquid ? KitMotion.turn : KitMotion.tap,
                                ),
                                curve: liquid && !_pressed
                                    ? KitMotion.outBack
                                    : KitMotion.outCubic,
                                child: () {
                                  final icon = DockIcon(
                                    mode: widget.iconMode,
                                    opacity: widget.iconOpacity,
                                    accent: widget.tintColor,
                                    child: widget.services.buildApplicationIcon(
                                      context,
                                      widget.appId,
                                    ),
                                  );
                                  return _menuOpen
                                      ? ColorFiltered(
                                          colorFilter: const ColorFilter.mode(
                                            Color(0x38000000),
                                            BlendMode.srcATop,
                                          ),
                                          child: icon,
                                        )
                                      : icon;
                                }(),
                              ),
                            ),
                          ),
                          if (widget.badge > 0 && !widget.dragging)
                            Positioned(
                              top: -size * 0.06,
                              right: -size * 0.06,
                              child: _Badge(
                                count: widget.badge,
                                size: math.max(16, size * 0.36),
                                style: theme.text.systemBarCaption.inLook,
                              ),
                            )
                          else if (attentionPresentation ==
                                  DockAttentionPresentation.badge &&
                              !widget.dragging)
                            Positioned(
                              top: -size * 0.04,
                              right: -size * 0.04,
                              child: Container(
                                width: math.max(10, size * 0.22),
                                height: math.max(10, size * 0.22),
                                decoration: BoxDecoration(
                                  color: theme.kitAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.background,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          if (progress != null && !widget.dragging)
                            Positioned(
                              left: size * 0.12,
                              right: size * 0.12,
                              bottom: size * 0.07,
                              child: IgnorePointer(
                                child: _Progress(
                                  value: progress,
                                  height: math.max(3, size * 0.075),
                                  track: const Color(0xFF000000)
                                      .withValues(alpha: 0.45),
                                  fill: theme.kitAccent,
                                ),
                              ),
                            ),
                          if (muted != null && !widget.dragging)
                            Positioned(
                              left: -size * 0.06,
                              top: -size * 0.06,
                              child: Pressable(
                                onTap: widget.onToggleAudioMute,
                                scale: Pressable.small,
                                semanticLabel: muted
                                    ? 'Unmute ${widget.name}'
                                    : 'Mute ${widget.name}',
                                shape: kitStyle.value.disc(
                                  math.max(14, size * 0.32),
                                ),
                                child: Container(
                                  width: math.max(14, size * 0.32),
                                  height: math.max(14, size * 0.32),
                                  decoration: BoxDecoration(
                                    borderRadius: kitStyle.value.disc(
                                      math.max(14, size * 0.32),
                                    ),
                                    color: colors.background.withValues(
                                      alpha: 0.78,
                                    ),
                                  ),
                                  child: Icon(
                                    muted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    size: math.max(9, size * 0.2),
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: KitMotion.duration(
                                  context,
                                  KitMotion.tap,
                                ),
                                curve: KitMotion.out,
                                opacity: _pressed ? 1 : 0,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      size * 0.24,
                                    ),
                                    color: const Color(0xFF000000)
                                        .withValues(alpha: 0.16),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                              ),
                              if (title != null) ...[
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.text.systemBarCaption.inLook
                                        .copyWith(
                                          color: active
                                              ? colors.textPrimary
                                              : colors.textSecondary,
                                          fontWeight: active
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                                // More than one window: say how many.
                                if (widget.windows.length > 1)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Text(
                                      '${widget.windows.length}',
                                      style: theme.text.systemBarCaption.inLook
                                          .copyWith(
                                            color: colors.textTertiary,
                                          ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        );
  }
}
