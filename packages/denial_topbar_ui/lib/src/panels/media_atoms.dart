import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_mpris.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import 'media_popover.dart';

KitMprisPlayer? _matchCachedPlayer(MprisPlaybackState? playback) {
  final players = MediaPlayersCache.players;
  if (players.isEmpty) return null;
  final title = playback?.title ?? '';
  if (title.isNotEmpty) {
    for (final p in players) {
      if (p.title == title) return p;
    }
  }
  return players.first;
}

/// Composable artwork atom displaying the active track's cover art or local
/// video thumbnail fallback with an optional source application badge.
class MediaArtworkAtom extends ConsumerWidget {
  const MediaArtworkAtom({
    required this.services,
    this.options = const <String, Object?>{},
    this.onClose,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = KitStyle.of(context);
    final playback = ref.watch(services.media).value;
    final matched = _matchCachedPlayer(playback);
    final size =
        (options['size'] is num ? (options['size'] as num).toDouble() : 64.0)
            .clamp(24.0, 160.0);
    final radiusRaw = options['radius'] is num
        ? (options['radius'] as num).toDouble()
        : 12.0;
    final badgeSize =
        (options['badgeSize'] is num
                ? (options['badgeSize'] as num).toDouble()
                : 20.0)
            .clamp(12.0, 40.0);
    final showBadge = options['showBadge'] is bool
        ? options['showBadge'] as bool
        : true;
    final raiseOnTap = options['raiseOnTap'] is bool
        ? options['raiseOnTap'] as bool
        : true;

    final artUrl = (playback?.artUrl.isNotEmpty ?? false)
        ? playback!.artUrl
        : (matched?.artUrl ?? '');
    final mediaUrl = matched?.mediaUrl ?? '';
    final iconId = matched?.iconId ?? '';
    final radius = style.corner(radiusRaw);

    final badge = MediaArtworkBadge(
      services: services,
      artUrl: artUrl,
      mediaUrl: mediaUrl,
      iconId: iconId,
      size: size,
      radius: radius,
      badgeSize: badgeSize,
      showBadge: showBadge,
    );
    if (!raiseOnTap || matched == null) return badge;
    return Pressable(
      onTap: () {
        unawaited(KitMprisControl.raise(matched.serviceName));
        onClose?.call();
      },
      scale: Pressable.large,
      wash: true,
      shape: BorderRadius.circular(radius),
      child: badge,
    );
  }
}

/// Composable track title & artist/player subtitle atom.
class MediaMetaAtom extends ConsumerWidget {
  const MediaMetaAtom({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final playback = ref.watch(services.media).value;
    final matched = _matchCachedPlayer(playback);
    final showArtist = options['showArtist'] is bool
        ? options['showArtist'] as bool
        : true;
    final titleSize = options['titleSize'] is num
        ? (options['titleSize'] as num).toDouble().clamp(10.0, 24.0)
        : 13.5;
    final align = switch (options['align']?.toString()) {
      'center' => CrossAxisAlignment.center,
      'end' => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.start,
    };
    final emptyText = options['emptyText']?.toString();

    final rawTitle = playback?.title.isNotEmpty == true
        ? playback!.title
        : (matched?.title ?? '');
    final rawSub = playback?.artistLabel.isNotEmpty == true
        ? playback!.artistLabel
        : (matched?.artist.isNotEmpty == true
              ? matched!.artist
              : (matched?.shortLabel ?? ''));
    final hasTitle = rawTitle.isNotEmpty;
    final displayTitle = hasTitle
        ? rawTitle
        : (emptyText?.isNotEmpty == true
              ? emptyText!
              : context.tr('Not Playing'));

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: <Widget>[
        Text(
          displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.title.copyWith(
            fontSize: titleSize,
            color: hasTitle
                ? theme.colors.textPrimary
                : theme.colors.textSecondary,
          ),
        ),
        if (showArtist && hasTitle && rawSub.isNotEmpty && rawSub != rawTitle)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              rawSub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Composable Previous / Play-Pause / Next transport button strip atom.
class MediaTransportAtom extends ConsumerWidget {
  const MediaTransportAtom({
    required this.services,
    this.options = const <String, Object?>{},
    this.compact = false,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);

    final showPrev = options['showPrev'] is bool
        ? options['showPrev'] as bool
        : true;
    final showNext = options['showNext'] is bool
        ? options['showNext'] as bool
        : true;
    final iconSize = options['iconSize'] is num
        ? (options['iconSize'] as num).toDouble().clamp(12.0, 32.0)
        : (compact ? 17.0 : 20.0);
    final playSize = options['playSize'] is num
        ? (options['playSize'] as num).toDouble().clamp(14.0, 36.0)
        : (compact ? 21.0 : 26.0);

    final playing = playback?.playing ?? false;
    final available = playback?.available ?? false;
    final canPrev = playback?.canGoPrevious ?? false;
    final canNext = playback?.canGoNext ?? false;

    Widget btn(IconData icon, bool enabled, VoidCallback onTap, double size) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(32)),
          child: SizedBox(
            width: compact ? 30 : 36,
            height: compact ? 28 : 32,
            child: BarGlyph(
              icon,
              size: size,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: <Widget>[
        if (showPrev)
          btn(BarIcons.backwardFill, canPrev, commands.previous, iconSize),
        btn(
          playing ? BarIcons.pauseFill : BarIcons.playFill,
          available,
          commands.playPause,
          playSize,
        ),
        if (showNext)
          btn(BarIcons.forwardFill, canNext, commands.next, iconSize),
      ],
    );
  }
}

/// Composable interactive playback progress & elapsed/remaining timestamp atom.
class MediaProgressAtom extends ConsumerWidget {
  const MediaProgressAtom({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(services.media).value;
    final showTimestamps = options['showTimestamps'] is bool
        ? options['showTimestamps'] as bool
        : true;
    final accentFill = options['accentFill'] is bool
        ? options['accentFill'] as bool
        : true;
    final seekable = options['seekable'] is bool
        ? options['seekable'] as bool
        : true;

    final playing = playback?.playing ?? false;
    final length = playback?.length ?? Duration.zero;
    return MediaProgress(
      playing: playing,
      length: length,
      positionAt: playback?.positionAt ?? (_) => Duration.zero,
      showTimestamps: showTimestamps,
      accentFill: accentFill,
      onSeek: seekable && length > Duration.zero && playback != null
          ? (target) => unawaited(
              KitMprisControl.seekTo(
                target: target,
                currentPosition: playback.positionAt(DateTime.now()),
              ),
            )
          : null,
    );
  }
}

/// Media card variant with a progress ring around the artwork and a
/// waveform-style scrub strip under the track (`media.waveform`).
class MediaWaveformAtom extends ConsumerWidget {
  const MediaWaveformAtom({
    required this.services,
    this.options = const <String, Object?>{},
    this.compact = false,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final showWaveform = options['showWaveform'] is bool
        ? options['showWaveform'] as bool
        : true;
    final showRing = options['showProgressRing'] is bool
        ? options['showProgressRing'] as bool
        : true;

    final playing = playback?.playing ?? false;
    final title = playback?.title ?? '';
    final artist = playback?.artistLabel ?? '';
    final length = playback?.length ?? Duration.zero;
    final position = playback?.positionAt(DateTime.now()) ?? Duration.zero;
    final progress = length.inMilliseconds > 0
        ? (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final displayTitle = title.isEmpty
        ? (kitIsChinese(context) ? '未在播放' : 'Not Playing')
        : title;

    final artSize = compact ? 42.0 : 54.0;
    final artwork = MediaArtworkAtom(
      services: services,
      options: <String, Object?>{
        'size': artSize - 8,
        'radius': 7,
        'showBadge': false,
      },
    );

    return Container(
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(style.corner(compact ? 11 : 14)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: artSize,
                height: artSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    if (showRing)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MediaProgressRingPainter(
                            progress: progress,
                            color: accent,
                            track: theme.colors.textPrimary.withValues(
                              alpha: 0.14,
                            ),
                          ),
                        ),
                      ),
                    artwork,
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.title.copyWith(
                        fontSize: compact ? 12 : 13,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    if (artist.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          fontSize: 11,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _WaveformButton(
                icon: KitIcons.backwardFill,
                onTap: commands.previous,
              ),
              _WaveformButton(
                icon: playing ? KitIcons.pauseFill : KitIcons.playFill,
                onTap: commands.playPause,
                primary: true,
              ),
              _WaveformButton(
                icon: KitIcons.forwardFill,
                onTap: commands.next,
              ),
            ],
          ),
          if (showWaveform) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              height: compact ? 20 : 26,
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: playback != null && playback.seekable
                      ? (details) {
                          final w = constraints.maxWidth;
                          if (w <= 0) return;
                          final frac =
                              (details.localPosition.dx / w).clamp(0.0, 1.0);
                          final target = Duration(
                            milliseconds:
                                (length.inMilliseconds * frac).round(),
                          );
                          unawaited(commands.seek(target));
                        }
                      : null,
                  child: CustomPaint(
                    painter: _WaveformPainter(
                      progress: progress,
                      played: accent,
                      rest: theme.colors.textPrimary.withValues(alpha: 0.20),
                      seed: title.hashCode,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WaveformButton extends StatelessWidget {
  const _WaveformButton({
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      shape: const BorderRadius.all(Radius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(
          icon,
          size: primary ? 18 : 14,
          color: primary ? style.accent(theme) : theme.colors.textSecondary,
        ),
      ),
    );
  }
}

class _MediaProgressRingPainter extends CustomPainter {
  const _MediaProgressRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - 1.5,
    );
    final stroke = size.shortestSide / 18;
    canvas
      ..drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track,
      )
      ..drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_MediaProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.progress,
    required this.played,
    required this.rest,
    required this.seed,
  });

  final double progress;
  final Color played;
  final Color rest;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 48;
    final step = size.width / bars;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < bars; i++) {
      final n = (seed & 0x7fffffff) ^ (i * 2654435761 & 0x7fffffff);
      final wave = 0.25 + (n % 1000) / 1000 * 0.7;
      final taper = 0.55 + 0.45 * math.sin((i / bars) * math.pi);
      final h = (size.height * wave * taper).clamp(3.0, size.height);
      final x = step * i + step / 2;
      final playedBar = i / bars <= progress;
      paint
        ..color = playedBar ? played : rest
        ..strokeWidth = math.max(1.6, step * 0.42);
      canvas.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.played != played ||
      oldDelegate.rest != rest ||
      oldDelegate.seed != seed;
}
