import 'dart:async';

import 'package:denial_design/kit_icons.dart';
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
