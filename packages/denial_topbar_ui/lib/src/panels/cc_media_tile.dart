import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_mpris.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import 'cc_tile_primitives.dart';
import 'media_popover.dart'
    show MediaArtworkBadge, MediaPlayersCache, MediaProgress;

/// Standalone 2x2 Media tile for Control Centre grids with MPRIS artwork,
/// multi-player switcher chip, scrubber, transport controls, and tap-to-drill
/// subpage navigation.
class CcMediaTile extends ConsumerStatefulWidget {
  const CcMediaTile({
    required this.services,
    required this.onOpen,
    this.showAlbumArt = true,
    this.showPlayerSwitch = true,
    super.key,
  });

  final ShellServices services;
  final VoidCallback onOpen;
  final bool showAlbumArt;
  final bool showPlayerSwitch;

  @override
  ConsumerState<CcMediaTile> createState() => _CcMediaTileState();
}

class _CcMediaTileState extends ConsumerState<CcMediaTile> {
  List<KitMprisPlayer> _players = MediaPlayersCache.players;
  DateTime _fetchedAt = MediaPlayersCache.fetchedAt;
  String? _selectedService;
  Timer? _initTimer;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _initTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_refreshPlayers());
    });
    _poll = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_refreshPlayers()),
    );
  }

  @override
  void dispose() {
    _initTimer?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  static bool _samePlayers(List<KitMprisPlayer> a, List<KitMprisPlayer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].serviceName != b[i].serviceName ||
          a[i].title != b[i].title ||
          a[i].artist != b[i].artist ||
          a[i].playing != b[i].playing ||
          a[i].length != b[i].length ||
          a[i].position.inSeconds != b[i].position.inSeconds ||
          a[i].artUrl != b[i].artUrl ||
          a[i].mediaUrl != b[i].mediaUrl ||
          a[i].desktopEntry != b[i].desktopEntry) {
        return false;
      }
    }
    return true;
  }

  Future<void> _refreshPlayers() async {
    final list = await KitMprisControl.listPlayers();
    final now = DateTime.now();
    final merged = mergeMprisPlayerOrder(_players, list);
    MediaPlayersCache.update(merged, now);
    if (!mounted) return;
    final clearSel =
        _selectedService != null &&
        !merged.any((p) => p.serviceName == _selectedService);
    if (!clearSel && _samePlayers(_players, merged)) {
      _fetchedAt = now;
      return;
    }
    setState(() {
      _players = merged;
      _fetchedAt = now;
      if (clearSel) _selectedService = null;
    });
  }

  KitMprisPlayer? get _overridePlayer {
    final sel = _selectedService;
    if (sel == null) return null;
    for (final p in _players) {
      if (p.serviceName == sel) return p;
    }
    return null;
  }

  void _cyclePlayer() {
    if (_players.length < 2) return;
    final currentIdx = _selectedService == null
        ? 0
        : _players.indexWhere((p) => p.serviceName == _selectedService);
    final nextIdx = (currentIdx + 1) % _players.length;
    setState(() => _selectedService = _players[nextIdx].serviceName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final override = _overridePlayer;
    KitMprisPlayer? matched;
    if (override == null && _players.isNotEmpty) {
      final pbTitle = playback?.title ?? '';
      if (pbTitle.isNotEmpty) {
        for (final p in _players) {
          if (p.title == pbTitle) {
            matched = p;
            break;
          }
        }
      }
    }
    final hasPlayback = (playback?.title ?? '').isNotEmpty;
    final activePlayer =
        override ??
        (hasPlayback ? matched : (_players.isNotEmpty ? _players.first : null));
    final title = activePlayer != null
        ? (activePlayer.title.isNotEmpty
              ? activePlayer.title
              : activePlayer.shortLabel)
        : (playback?.title ?? '');
    final artist = activePlayer != null
        ? activePlayer.artist
        : (playback?.artistLabel ?? '');
    final playing = activePlayer?.playing ?? (playback?.playing ?? false);
    final length = activePlayer?.length ?? (playback?.length ?? Duration.zero);
    final has = title.isNotEmpty;
    final canPrev =
        activePlayer?.canGoPrevious ?? (playback?.canGoPrevious ?? false);
    final canNext = activePlayer?.canGoNext ?? (playback?.canGoNext ?? false);
    final available = activePlayer != null || (playback?.available ?? false);
    final activeLabel =
        activePlayer?.shortLabel ??
        (_players.isNotEmpty ? _players.first.shortLabel : '');
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);
    final artUrl = (activePlayer != null && activePlayer.artUrl.isNotEmpty)
        ? activePlayer.artUrl
        : (override == null ? (playback?.artUrl ?? '') : '');
    final iconId = has ? (activePlayer?.iconId ?? '') : '';
    final canExpand = has || _players.isNotEmpty;

    Widget control(IconData icon, bool enabled, VoidCallback onTap, double s) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(32)),
          child: SizedBox(
            width: 36,
            height: 32,
            child: BarGlyph(
              icon,
              size: s,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    final tile = CcTileSurface(
      radius: style.corner(26),
      interactive: canExpand,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.showAlbumArt)
                  MediaArtworkBadge(
                    services: widget.services,
                    artUrl: artUrl,
                    mediaUrl: activePlayer?.mediaUrl ?? '',
                    iconId: iconId,
                    size: 42,
                    radius: style.corner(10),
                    badgeSize: 20,
                  )
                else
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(style.corner(10)),
                    ),
                    alignment: Alignment.center,
                    child: BarGlyph(BarIcons.playFill, size: 16, color: ink),
                  ),
                const Spacer(),
                if (widget.showPlayerSwitch && _players.length > 1)
                  Pressable(
                    onTap: _cyclePlayer,
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(20)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(style.pill(20)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 66),
                            child: Text(
                              activeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          BarGlyph(
                            BarIcons.chevronRight,
                            size: 9,
                            color: theme.colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              has ? title : context.tr('Not Playing'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(
                color: has ? ink : theme.colors.textSecondary,
              ),
            ),
            if (has && artist.isNotEmpty)
              Text(
                artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            const Spacer(),
            if (has && length > Duration.zero)
              MediaProgress(
                playing: playing,
                length: length,
                positionAt: override != null
                    ? (now) => override.positionAt(now, _fetchedAt)
                    : playback!.positionAt,
                onSeek: (target) {
                  final curPos = override != null
                      ? override.positionAt(DateTime.now(), _fetchedAt)
                      : playback?.positionAt(DateTime.now());
                  unawaited(
                    KitMprisControl.seekTo(
                      serviceName: override?.serviceName,
                      target: target,
                      currentPosition: curPos,
                      trackId: override?.trackId,
                    ).then((_) => _refreshPlayers()),
                  );
                },
              ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                control(
                  BarIcons.backwardFill,
                  canPrev,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Previous',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.previous,
                  18,
                ),
                control(
                  playing ? BarIcons.pauseFill : BarIcons.playFill,
                  available,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'PlayPause',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.playPause,
                  24,
                ),
                control(
                  BarIcons.forwardFill,
                  canNext,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Next',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.next,
                  18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!canExpand) return tile;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onOpen,
        child: tile,
      ),
    );
  }
}
