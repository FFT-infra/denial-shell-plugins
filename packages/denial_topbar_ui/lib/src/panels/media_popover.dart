import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_control_math.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart' show MprisPlaybackState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_mpris.dart';
import 'package:denial_services/media_art.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';

/// Shared in-memory snapshot cache so the Control Centre media tile and
/// Now Playing popover render the latest discovered MPRIS players on Frame 0.
abstract final class MediaPlayersCache {
  static List<KitMprisPlayer> players = const <KitMprisPlayer>[];
  static DateTime fetchedAt = DateTime.now();

  static void update(List<KitMprisPlayer> next, DateTime at) {
    players = next;
    fetchedAt = at;
  }
}

/// Converts a host-streamed [MprisPlaybackState] from `services.mediaPlayers`
/// into a [KitMprisPlayer] snapshot without running a duplicate D-Bus poll.
KitMprisPlayer kitMprisPlayerFromHost(MprisPlaybackState s) => KitMprisPlayer(
  serviceName: s.serviceName,
  identity: s.identity,
  title: s.title,
  artist: s.artistLabel,
  playing: s.playing,
  length: s.length,
  position: s.position,
  trackId: s.trackId.isEmpty ? null : s.trackId,
  canGoNext: s.canGoNext,
  canGoPrevious: s.canGoPrevious,
  artUrl: s.artUrl,
  desktopEntry: s.desktopEntry,
);

/// Projects host-streamed [hostList] into stable player order and keeps
/// [MediaPlayersCache] fresh for Frame-0 rendering across all media surfaces.
({List<KitMprisPlayer> players, DateTime observedAt}) syncHostMediaPlayersCache(
  List<MprisPlaybackState>? hostList,
  List<KitMprisPlayer> previous,
) {
  if (hostList == null) {
    return (players: previous, observedAt: MediaPlayersCache.fetchedAt);
  }
  final active = <KitMprisPlayer>[
    for (final s in hostList)
      if (s.serviceName.isNotEmpty) kitMprisPlayerFromHost(s),
  ];
  final merged = mergeMprisPlayerOrder(previous, active);
  var latest = DateTime.fromMillisecondsSinceEpoch(0);
  for (final s in hostList) {
    if (s.observedAt.isAfter(latest)) latest = s.observedAt;
  }
  final observedAt = latest.millisecondsSinceEpoch > 0
      ? latest
      : DateTime.now();
  MediaPlayersCache.update(merged, observedAt);
  return (players: merged, observedAt: observedAt);
}

/// Forces host `AppIconImage` to rasterize `.svg` icons at 64x64 logical px
/// (instead of 18x18 at 1x DPR) so Impeller downsamples them crisply into
/// small corner badges and fallback tiles.
class _OversampledAppIcon extends StatelessWidget {
  const _OversampledAppIcon({required this.services, required this.iconId});

  final ShellServices services;
  final String iconId;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox.square(
        dimension: 64,
        child: services.buildApplicationIcon(context, iconId),
      ),
    );
  }
}

/// Artwork thumbnail with an optional bottom-right source-app icon badge.
///
/// Uses [ContinuousCorners] superellipse paths (avoiding octagonal 1x corners),
/// 64px oversampled app icon rasterization via [_OversampledAppIcon], and
/// landscape-adaptive sizing for wide video frames.
class MediaArtworkBadge extends StatelessWidget {
  const MediaArtworkBadge({
    required this.services,
    required this.artUrl,
    required this.iconId,
    required this.size,
    required this.radius,
    required this.badgeSize,
    this.mediaUrl = '',
    this.showBadge = true,
    super.key,
  });

  final ShellServices services;
  final String artUrl;
  final String iconId;
  final double size;
  final double radius;
  final double badgeSize;
  final String mediaUrl;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    if (artUrl.isEmpty && isLocalVideoMediaUrl(mediaUrl)) {
      return ListenableBuilder(
        listenable: localVideoThumbs,
        builder: (context, _) =>
            _buildContent(context, localVideoThumbs.artUrlFor(mediaUrl) ?? ''),
      );
    }
    return _buildContent(context, artUrl);
  }

  Widget _buildContent(BuildContext context, String resolvedArtUrl) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final badgeRadius = style.corner(badgeSize * 0.28);
    final badgeInnerRadius = style.corner(badgeSize * 0.20);
    final Widget fallbackWidget = iconId.isNotEmpty
        ? Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * 0.08),
            decoration: ShapeDecoration(
              color: dark ? const Color(0x28ffffff) : const Color(0xf0ffffff),
              shape: ContinuousCorners(
                radius: radius,
                side: BorderSide(
                  color: theme.colors.textPrimary.withValues(alpha: 0.14),
                  width: 0.5,
                ),
              ),
            ),
            child: _OversampledAppIcon(services: services, iconId: iconId),
          )
        : Container(
            width: size,
            height: size,
            decoration: ShapeDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.10),
              shape: ContinuousCorners(radius: radius),
            ),
            child: BarGlyph(
              BarIcons.playFill,
              size: size * 0.43,
              color: theme.colors.textSecondary,
            ),
          );
    final rawArtwork = MediaArtwork(
      url: resolvedArtUrl,
      size: size,
      radius: radius,
      adaptLandscape: true,
      fallback: fallbackWidget,
    );
    final Widget artwork = radius > 0
        ? ClipPath(
            clipper: ShapeBorderClipper(
              shape: ContinuousCorners(radius: radius),
            ),
            child: rawArtwork,
          )
        : rawArtwork;
    if (!showBadge || iconId.isEmpty) return artwork;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        artwork,
        Positioned(
          right: -4,
          bottom: -3,
          child: Container(
            width: badgeSize,
            height: badgeSize,
            padding: EdgeInsets.all(badgeSize <= 20 ? 1.5 : 2.0),
            decoration: ShapeDecoration(
              color: const Color(0xffffffff),
              shape: ContinuousCorners(
                radius: badgeRadius,
                side: const BorderSide(color: Color(0x20000000), width: 0.5),
              ),
              shadows: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x45000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: badgeInnerRadius > 0
                ? ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: ContinuousCorners(radius: badgeInnerRadius),
                    ),
                    child: _OversampledAppIcon(
                      services: services,
                      iconId: iconId,
                    ),
                  )
                : _OversampledAppIcon(services: services, iconId: iconId),
          ),
        ),
      ],
    );
  }
}

/// Interactive progress scrubber for an active MPRIS track, with optional
/// elapsed/remaining timestamps, hover dot, and Liquid Glass drag pill thumb.
class MediaProgress extends StatefulWidget {
  const MediaProgress({
    required this.playing,
    required this.length,
    required this.positionAt,
    this.onSeek,
    this.showTimestamps = false,
    this.accentFill = false,
    super.key,
  });

  final bool playing;
  final Duration length;
  final Duration Function(DateTime now) positionAt;
  final ValueChanged<Duration>? onSeek;
  final bool showTimestamps;
  final bool accentFill;

  @override
  State<MediaProgress> createState() => _MediaProgressState();
}

class _MediaProgressState extends State<MediaProgress> {
  Timer? _tick;
  double? _scrubFraction;
  bool _hovered = false;
  bool _pressing = false;

  void _syncTick() {
    if (widget.playing && _tick == null) {
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted && _scrubFraction == null) setState(() {});
      });
    } else if (!widget.playing && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
  }

  @override
  void didUpdateWidget(covariant MediaProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncTick();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double _fractionFor(double dx, double width) =>
      width <= 0 ? 0.0 : (dx / width).clamp(0.0, 1.0);

  void _commitSeek(double fraction) {
    final us = (widget.length.inMicroseconds * fraction).round();
    widget.onSeek?.call(Duration(microseconds: us));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final hasLength = widget.length > Duration.zero;
    final ends = BorderRadius.circular(style.pill(6));

    final Duration elapsed;
    final double played;
    if (!hasLength) {
      elapsed = Duration.zero;
      played = 0.0;
    } else if (_scrubFraction != null) {
      played = _scrubFraction!;
      elapsed = Duration(
        microseconds: (widget.length.inMicroseconds * played).round(),
      );
    } else {
      final raw = widget.positionAt(DateTime.now());
      elapsed = raw <= Duration.zero
          ? Duration.zero
          : (raw > widget.length ? widget.length : raw);
      played = mediaProgress(
        elapsed.inMicroseconds,
        widget.length.inMicroseconds,
      );
    }
    final remaining = hasLength ? widget.length - elapsed : Duration.zero;

    final Color fillColor = widget.accentFill
        ? style.accent(theme)
        : ink.withValues(alpha: _scrubFraction != null ? 0.9 : 0.6);
    final double barHeight = widget.showTimestamps
        ? 5
        : (_scrubFraction != null ? 5 : 3);
    final bar = SizedBox(
      height: barHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.showTimestamps && widget.accentFill
              ? const Color(0x4d000000)
              : ink.withValues(alpha: widget.showTimestamps ? 0.24 : 0.14),
          borderRadius: ends,
        ),
        child: hasLength
            ? FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: played,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: ends,
                  ),
                ),
              )
            : const SizedBox.expand(),
      ),
    );

    final bool interactiveTimestamps =
        widget.showTimestamps && hasLength && widget.onSeek != null;
    final Widget track;
    if (interactiveTimestamps) {
      final active = _hovered || _pressing || _scrubFraction != null;
      final dragging = _pressing || _scrubFraction != null;
      final thumbW = dragging ? 22.0 : 11.0;
      final thumbH = dragging ? 14.0 : 11.0;
      track = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final thumbX =
                (played * w).clamp(
                  thumbW / 2,
                  math.max(thumbW / 2, w - thumbW / 2),
                ) -
                thumbW / 2;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => setState(() {
                _pressing = true;
                _scrubFraction = _fractionFor(d.localPosition.dx, w);
              }),
              onTapUp: (d) {
                final f = _fractionFor(d.localPosition.dx, w);
                setState(() {
                  _pressing = false;
                  _scrubFraction = null;
                });
                _commitSeek(f);
              },
              onTapCancel: () => setState(() {
                _pressing = false;
                _scrubFraction = null;
              }),
              onHorizontalDragStart: (d) => setState(() {
                _pressing = true;
                _scrubFraction = _fractionFor(d.localPosition.dx, w);
              }),
              onHorizontalDragUpdate: (d) => setState(
                () => _scrubFraction = _fractionFor(d.localPosition.dx, w),
              ),
              onHorizontalDragEnd: (_) {
                final f = _scrubFraction;
                setState(() {
                  _pressing = false;
                  _scrubFraction = null;
                });
                if (f != null) _commitSeek(f);
              },
              onHorizontalDragCancel: () => setState(() {
                _pressing = false;
                _scrubFraction = null;
              }),
              child: SizedBox(
                height: 18,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    SizedBox(width: w, child: bar),
                    if (active)
                      Positioned(
                        left: thumbX,
                        child: IgnorePointer(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            curve: Curves.easeOutCubic,
                            width: thumbW,
                            height: thumbH,
                            decoration: dragging
                                ? BoxDecoration(
                                    borderRadius: BorderRadius.circular(7),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        Color(0xccffffff),
                                        Color(0x88ffffff),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: const Color(0xe6ffffff),
                                      width: 1,
                                    ),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x55000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  )
                                : BoxDecoration(
                                    color: const Color(0xffffffff),
                                    borderRadius: BorderRadius.circular(5.5),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x45000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } else if (!hasLength || widget.onSeek == null) {
      // Absorb taps inside non-seekable track so clicking --:-- doesn't close.
      track = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: Padding(
          padding: widget.showTimestamps
              ? const EdgeInsets.symmetric(vertical: 6)
              : EdgeInsets.zero,
          child: bar,
        ),
      );
    } else {
      track = LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final f = _fractionFor(d.localPosition.dx, w);
              setState(() => _scrubFraction = null);
              _commitSeek(f);
            },
            onHorizontalDragUpdate: (d) => setState(
              () => _scrubFraction = _fractionFor(d.localPosition.dx, w),
            ),
            onHorizontalDragEnd: (_) {
              final f = _scrubFraction;
              setState(() => _scrubFraction = null);
              if (f != null) _commitSeek(f);
            },
            onHorizontalDragCancel: () => setState(() => _scrubFraction = null),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: bar,
            ),
          );
        },
      );
    }

    if (!widget.showTimestamps) return track;

    final tsStyle = BarType.caption.copyWith(
      fontSize: 10.5,
      color: theme.colors.textSecondary,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        track,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              hasLength ? formatMediaTimestamp(elapsed) : '--:--',
              style: tsStyle,
            ),
            Text(
              hasLength
                  ? formatMediaTimestamp(remaining, negative: true)
                  : '--:--',
              style: tsStyle,
            ),
          ],
        ),
      ],
    );
  }
}

/// Standard Now Playing header atom used by non-macOS shell presets (Windows,
/// Omarchy, GNOME, Plasma) and available in Module Studio for custom packs.
class MediaPopoverHeader extends StatelessWidget {
  const MediaPopoverHeader({this.onBack, super.key});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MacHeader(title: context.tr('Now Playing'), onBack: onBack),
        const MacDivider(),
      ],
    );
  }
}

/// Display mode for [MediaPlayersPopover].
enum MediaPlayersLayout {
  accordion,
  expanded,
  compact;

  static MediaPlayersLayout parse(Object? raw) {
    if (raw is! String) return MediaPlayersLayout.accordion;
    for (final v in values) {
      if (v.name == raw.trim().toLowerCase()) return v;
    }
    return MediaPlayersLayout.accordion;
  }
}

/// Multi-player Now Playing accordion atom: displays all active MPRIS players
/// simultaneously, keeps at most one focused player expanded with full artwork,
/// centered transport controls, and interactive scrubber, while collapsing all
/// other players into compact rows that toggle expand/collapse in place on tap.
class MediaPlayersPopover extends ConsumerStatefulWidget {
  const MediaPlayersPopover({
    required this.services,
    this.onClose,
    this.layout = MediaPlayersLayout.accordion,
    this.showProgress = true,
    this.showTimestamps = true,
    this.showArtwork = true,
    this.showBadge = true,
    this.maxPlayers = 8,
    super.key,
  });

  final ShellServices services;
  final VoidCallback? onClose;
  final MediaPlayersLayout layout;
  final bool showProgress;
  final bool showTimestamps;
  final bool showArtwork;
  final bool showBadge;
  final int maxPlayers;

  @override
  ConsumerState<MediaPlayersPopover> createState() =>
      _MediaPlayersPopoverState();
}

class _MediaPlayersPopoverState extends ConsumerState<MediaPlayersPopover> {
  List<KitMprisPlayer> _players = MediaPlayersCache.players;
  DateTime _fetchedAt = MediaPlayersCache.fetchedAt;
  String? _focusedService;
  bool _initializedFocus = false;

  @override
  void initState() {
    super.initState();
    if (_players.isNotEmpty) {
      _focusedService = _pickDefaultFocus(_players);
      _initializedFocus = true;
    }
  }

  static String? _pickDefaultFocus(List<KitMprisPlayer> list) {
    if (list.isEmpty) return null;
    for (final p in list) {
      if (p.playing) return p.serviceName;
    }
    return list.first.serviceName;
  }

  void _syncFromHost(List<MprisPlaybackState>? hostList) {
    final synced = syncHostMediaPlayersCache(hostList, _players);
    _players = synced.players;
    _fetchedAt = synced.observedAt;
    if (!_initializedFocus && _players.isNotEmpty) {
      _focusedService = _pickDefaultFocus(_players);
      _initializedFocus = true;
    } else if (_focusedService != null &&
        !_players.any((p) => p.serviceName == _focusedService)) {
      _focusedService = _pickDefaultFocus(_players);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final playback = ref.watch(widget.services.media).value;
    final hostPlayers = ref.watch(widget.services.mediaPlayers).value;
    _syncFromHost(hostPlayers);
    final commands = ref.watch(widget.services.mediaCommands);

    Widget btn(
      IconData icon,
      bool enabled,
      VoidCallback onTap,
      double iconSize, {
      double width = 34,
      double height = 32,
    }) {
      final pressable = Pressable(
        onTap: enabled ? onTap : null,
        scale: Pressable.small,
        wash: true,
        darken: true,
        shape: BorderRadius.circular(style.pill(height)),
        child: SizedBox(
          width: width,
          height: height,
          child: BarGlyph(
            icon,
            size: iconSize,
            color: ink.withValues(alpha: enabled ? 1 : 0.3),
          ),
        ),
      );
      if (enabled) return pressable;
      // Absorb taps on disabled controls so misclicking them never dismisses
      // macOS click-blank-to-return detail popovers.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: pressable,
      );
    }

    Widget heroCard({
      required String title,
      required String subtitle,
      required String artUrl,
      required String mediaUrl,
      required String iconId,
      required bool playing,
      required bool canPrev,
      required bool canPlayPause,
      required bool canNext,
      required Duration length,
      required Duration Function(DateTime now) positionAt,
      required ValueChanged<Duration>? onSeek,
      required VoidCallback? onRaise,
      required VoidCallback? onCollapse,
      required VoidCallback onPrev,
      required VoidCallback onPlayPause,
      required VoidCallback onNext,
    }) {
      final artWidget = MediaArtworkBadge(
        services: widget.services,
        artUrl: artUrl,
        mediaUrl: mediaUrl,
        iconId: iconId,
        size: 96,
        radius: style.corner(12),
        badgeSize: 24,
        showBadge: widget.showBadge,
      );
      final titleBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BarType.title.copyWith(color: ink),
          ),
          if (subtitle.isNotEmpty && subtitle != title)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
        ],
      );
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (widget.showArtwork) ...<Widget>[
              onRaise == null
                  ? artWidget
                  : Pressable(
                      onTap: onRaise,
                      scale: Pressable.large,
                      wash: true,
                      shape: BorderRadius.circular(style.corner(12)),
                      child: artWidget,
                    ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: titleBlock,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      btn(
                        BarIcons.backwardFill,
                        canPrev,
                        onPrev,
                        22,
                        width: 38,
                      ),
                      btn(
                        playing ? BarIcons.pauseFill : BarIcons.playFill,
                        canPlayPause,
                        onPlayPause,
                        28,
                        width: 42,
                        height: 36,
                      ),
                      btn(BarIcons.forwardFill, canNext, onNext, 22, width: 38),
                    ],
                  ),
                  if (widget.showProgress) ...<Widget>[
                    const SizedBox(height: 6),
                    MediaProgress(
                      playing: playing,
                      length: length,
                      positionAt: positionAt,
                      onSeek: onSeek,
                      showTimestamps: widget.showTimestamps,
                      accentFill: true,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
      if (onCollapse == null) return body;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onCollapse,
        child: body,
      );
    }

    Widget compactRow({
      required String title,
      required String subtitle,
      required String artUrl,
      required String mediaUrl,
      required String iconId,
      required bool playing,
      required bool canPlayPause,
      required bool canNext,
      required VoidCallback onRaise,
      required VoidCallback onFocus,
      required VoidCallback onPlayPause,
      required VoidCallback onNext,
    }) => _buildCompactPlayerRow(
      theme: theme,
      style: style,
      ink: ink,
      btn: btn,
      title: title,
      subtitle: subtitle,
      artUrl: artUrl,
      mediaUrl: mediaUrl,
      iconId: iconId,
      playing: playing,
      canPlayPause: canPlayPause,
      canNext: canNext,
      onRaise: onRaise,
      onFocus: onFocus,
      onPlayPause: onPlayPause,
      onNext: onNext,
    );

    final hasPlaybackTitle = (playback?.title ?? '').isNotEmpty;
    final showFallbackPrimary = _players.isEmpty && hasPlaybackTitle;

    if (!showFallbackPrimary && _players.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
        child: Text(
          context.tr('Not Playing'),
          style: BarType.caption.copyWith(color: theme.colors.textSecondary),
        ),
      );
    }

    if (showFallbackPrimary) {
      final pb = playback!;
      return heroCard(
        title: pb.title,
        subtitle: pb.artistLabel,
        artUrl: pb.artUrl,
        mediaUrl: '',
        iconId: '',
        playing: pb.playing,
        canPrev: pb.canGoPrevious,
        canPlayPause: pb.available,
        canNext: pb.canGoNext,
        length: pb.length,
        positionAt: pb.positionAt,
        onSeek: pb.length > Duration.zero
            ? (target) => unawaited(
                pb.seekable
                    ? commands.seek(target)
                    : KitMprisControl.seekTo(
                        serviceName: pb.serviceName,
                        target: target,
                        currentPosition: pb.positionAt(DateTime.now()),
                        trackId: pb.trackId.isEmpty ? null : pb.trackId,
                      ),
              )
            : null,
        onRaise: null,
        onCollapse: null,
        onPrev: commands.previous,
        onPlayPause: commands.playPause,
        onNext: commands.next,
      );
    }

    final settle = KitMotion.duration(context, KitMotion.settle);
    final limit = widget.maxPlayers.clamp(1, 8);
    final visiblePlayers = _players.length > limit
        ? _players.sublist(0, limit)
        : _players;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < visiblePlayers.length; i++) ...<Widget>[
          if (i > 0) const MacDivider(),
          _buildPlayerEntry(
            context,
            player: visiblePlayers[i],
            playback: playback,
            commands: commands,
            settle: settle,
            heroCard: heroCard,
            compactRow: compactRow,
          ),
        ],
      ],
    );
  }

  Widget _buildCompactPlayerRow({
    required ShellThemeData theme,
    required KitStyle style,
    required Color ink,
    required Widget Function(IconData, bool, VoidCallback, double) btn,
    required String title,
    required String subtitle,
    required String artUrl,
    required String mediaUrl,
    required String iconId,
    required bool playing,
    required bool canPlayPause,
    required bool canNext,
    required VoidCallback onRaise,
    required VoidCallback onFocus,
    required VoidCallback onPlayPause,
    required VoidCallback onNext,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: <Widget>[
          if (widget.showArtwork) ...<Widget>[
            Pressable(
              onTap: onRaise,
              scale: Pressable.large,
              wash: true,
              shape: BorderRadius.circular(style.corner(10)),
              child: MediaArtworkBadge(
                services: widget.services,
                artUrl: artUrl,
                mediaUrl: mediaUrl,
                iconId: iconId,
                size: 44,
                radius: style.corner(10),
                badgeSize: 20,
                showBadge: widget.showBadge,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Pressable(
              onTap: onFocus,
              scale: Pressable.large,
              wash: true,
              shape: BorderRadius.circular(style.corner(10)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(color: ink),
                    ),
                    if (subtitle.isNotEmpty && subtitle != title)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          btn(
            playing ? BarIcons.pauseFill : BarIcons.playFill,
            canPlayPause,
            onPlayPause,
            20,
          ),
          btn(BarIcons.forwardFill, canNext, onNext, 18),
        ],
      ),
    );
  }

  Widget _buildPlayerEntry(
    BuildContext context, {
    required KitMprisPlayer player,
    required MprisPlaybackState? playback,
    required MediaCommands commands,
    required Duration settle,
    required Widget Function({
      required String title,
      required String subtitle,
      required String artUrl,
      required String mediaUrl,
      required String iconId,
      required bool playing,
      required bool canPrev,
      required bool canPlayPause,
      required bool canNext,
      required Duration length,
      required Duration Function(DateTime now) positionAt,
      required ValueChanged<Duration>? onSeek,
      required VoidCallback? onRaise,
      required VoidCallback? onCollapse,
      required VoidCallback onPrev,
      required VoidCallback onPlayPause,
      required VoidCallback onNext,
    })
    heroCard,
    required Widget Function({
      required String title,
      required String subtitle,
      required String artUrl,
      required String mediaUrl,
      required String iconId,
      required bool playing,
      required bool canPlayPause,
      required bool canNext,
      required VoidCallback onRaise,
      required VoidCallback onFocus,
      required VoidCallback onPlayPause,
      required VoidCallback onNext,
    })
    compactRow,
  }) {
    final p = player;
    final isFocused = switch (widget.layout) {
      MediaPlayersLayout.expanded => true,
      MediaPlayersLayout.compact => false,
      MediaPlayersLayout.accordion =>
        _focusedService != null && p.serviceName == _focusedService,
    };
    final isPrimaryMatch =
        playback != null &&
        playback.title.isNotEmpty &&
        playback.title == p.title;
    final art = p.artUrl.isNotEmpty
        ? p.artUrl
        : (isPrimaryMatch ? playback.artUrl : '');
    final title = p.title.isNotEmpty ? p.title : p.shortLabel;
    final sub = p.artist.isNotEmpty ? p.artist : p.shortLabel;
    void raiseApp() {
      unawaited(KitMprisControl.raise(p.serviceName));
      widget.onClose?.call();
    }

    final isActiveHost =
        playback != null && playback.serviceName == p.serviceName;
    void sendPrev() {
      if (isActiveHost) {
        unawaited(commands.previous());
      } else {
        unawaited(KitMprisControl.sendCommand(p.serviceName, 'Previous'));
      }
    }

    void sendPlayPause() {
      if (isActiveHost) {
        unawaited(commands.playPause());
      } else {
        unawaited(KitMprisControl.sendCommand(p.serviceName, 'PlayPause'));
      }
    }

    void sendNext() {
      if (isActiveHost) {
        unawaited(commands.next());
      } else {
        unawaited(KitMprisControl.sendCommand(p.serviceName, 'Next'));
      }
    }

    return AnimatedSize(
      duration: settle,
      curve: KitMotion.outCubic,
      alignment: Alignment.topCenter,
      child: isFocused
          ? heroCard(
              title: title,
              subtitle: sub,
              artUrl: art,
              mediaUrl: p.mediaUrl,
              iconId: p.iconId,
              playing: p.playing,
              canPrev: p.canGoPrevious,
              canPlayPause: true,
              canNext: p.canGoNext,
              length: p.length,
              positionAt: (now) => p.positionAt(now, _fetchedAt),
              onSeek: p.length > Duration.zero
                  ? (target) => unawaited(
                      isActiveHost && playback.seekable
                          ? commands.seek(target)
                          : KitMprisControl.seekTo(
                              serviceName: p.serviceName,
                              target: target,
                              currentPosition: p.positionAt(
                                DateTime.now(),
                                _fetchedAt,
                              ),
                              trackId: p.trackId,
                            ),
                    )
                  : null,
              onRaise: raiseApp,
              onCollapse: widget.layout == MediaPlayersLayout.accordion
                  ? () => setState(() => _focusedService = null)
                  : null,
              onPrev: sendPrev,
              onPlayPause: sendPlayPause,
              onNext: sendNext,
            )
          : compactRow(
              title: title,
              subtitle: sub,
              artUrl: art,
              mediaUrl: p.mediaUrl,
              iconId: p.iconId,
              playing: p.playing,
              canPlayPause: true,
              canNext: p.canGoNext,
              onRaise: raiseApp,
              onFocus: widget.layout == MediaPlayersLayout.compact
                  ? raiseApp
                  : () {
                      setState(() => _focusedService = p.serviceName);
                      unawaited(commands.choosePlayer(p.serviceName));
                    },
              onPlayPause: sendPlayPause,
              onNext: sendNext,
            ),
    );
  }
}
