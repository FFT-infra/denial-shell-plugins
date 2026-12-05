part of 'control_center.dart';

/// Rebuilds once a second while the timer runs, and whenever it changes.
class _TimerWatch extends StatefulWidget {
  const _TimerWatch({required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_TimerWatch> createState() => _TimerWatchState();
}

class _TimerWatchState extends State<_TimerWatch> {
  Timer? _tick;

  void _syncTick() {
    final running = islandTimer.active && !islandTimer.paused;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _changed() {
    _syncTick();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
    islandTimer.addListener(_changed);
  }

  @override
  void dispose() {
    _tick?.cancel();
    islandTimer.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

class _TimerPage extends StatelessWidget {
  const _TimerPage({required this.onBack});

  final VoidCallback onBack;

  static const List<int> _minutes = <int>[1, 3, 5, 10, 15, 20, 25, 30, 45, 60];

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);
    Widget chip(String label, VoidCallback onTap, {Color? fill, Color? text}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.large,
          wash: true,
          shape: BorderRadius.circular(style.pill(34)),
          child: Container(
            constraints: const BoxConstraints(minWidth: 50),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill ?? ink.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(style.pill(34)),
              border: style.controlLine(theme),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: BarType.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: text ?? ink,
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(8),
      child: _TimerWatch(
        builder: (context, now) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MacHeader(title: context.tr('Timer'), onBack: onBack),
            const MacDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  islandTimer.active
                      ? clockSpan(islandTimer.remaining(now))
                      : '0:00',
                  style: BarType.display.copyWith(
                    fontSize: 40,
                    color: islandTimer.active && !islandTimer.paused
                        ? KitStyle.of(context).plate(theme, macOrange)
                        : theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
            if (islandTimer.active)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: <Widget>[
                    chip(
                      '+1',
                      () => islandTimer.add(const Duration(minutes: 1), now),
                    ),
                    chip(
                      context.tr(islandTimer.paused ? 'Resume' : 'Pause'),
                      () => islandTimer.toggle(now),
                      fill: style.plate(theme, macOrange),
                      text: style.onPlate(theme),
                    ),
                    chip(context.tr('Cancel'), islandTimer.cancel),
                  ],
                ),
              ),
            MacSection(context.tr('Start a Timer')),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final minutes in _minutes)
                    chip(
                      context.tr('{}m', minutes),
                      () => islandTimer.start(Duration(minutes: minutes), now),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputTouchpadPage extends ConsumerWidget {
  const _InputTouchpadPage({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final state = ref.watch(inputDeviceCapabilitiesProvider);
    final controller = ref.read(inputDeviceCapabilitiesProvider.notifier);
    final caps = state.capabilities;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MacHeader(title: context.tr('Touchpad'), onBack: onBack),
          const MacDivider(),
          if (!caps.hasTouchpad)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                context.tr('No touchpad detected'),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            )
          else ...<Widget>[
            MacRow(
              title: context.tr('Tap to Click'),
              trailing: ExcludeFocus(
                child: MacSwitch(
                  value: caps.tapToClickEnabled,
                  busy: state.busy,
                  onChanged: controller.setTapToClick,
                ),
              ),
              onTap: state.busy
                  ? null
                  : () => controller.setTapToClick(!caps.tapToClickEnabled),
            ),
            MacRow(
              title: context.tr('Natural Scrolling'),
              trailing: ExcludeFocus(
                child: MacSwitch(
                  value: caps.naturalScrollEnabled,
                  busy: state.busy,
                  onChanged: controller.setNaturalScroll,
                ),
              ),
              onTap: state.busy
                  ? null
                  : () =>
                        controller.setNaturalScroll(!caps.naturalScrollEnabled),
            ),
          ],
        ],
      ),
    );
  }
}

/// Expanded Now Playing popover listing active MPRIS players with source app
/// icon badges and per-player playback controls.
class _MediaPage extends ConsumerStatefulWidget {
  const _MediaPage({
    required this.services,
    required this.onBack,
    required this.onClose,
  });

  final ShellServices services;
  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  ConsumerState<_MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends ConsumerState<_MediaPage> {
  List<KitMprisPlayer> _players = const <KitMprisPlayer>[];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _poll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refresh()),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final list = await KitMprisControl.listPlayers();
    if (mounted) setState(() => _players = list);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);

    Widget btn(IconData icon, bool enabled, VoidCallback onTap, double size) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(32)),
          child: SizedBox(
            width: 34,
            height: 32,
            child: BarGlyph(
              icon,
              size: size,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    Widget playerRow({
      required String title,
      required String subtitle,
      required String artUrl,
      required String iconId,
      required bool playing,
      required bool canPlayPause,
      required bool canNext,
      required VoidCallback? onRaise,
      required VoidCallback onPlayPause,
      required VoidCallback onNext,
    }) {
      final header = Row(
        children: <Widget>[
          _MediaArtworkBadge(
            services: widget.services,
            artUrl: artUrl,
            iconId: iconId,
            size: 46,
            radius: style.corner(10),
            badgeSize: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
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
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: onRaise == null
                  ? Padding(padding: const EdgeInsets.all(4), child: header)
                  : Pressable(
                      onTap: onRaise,
                      scale: Pressable.large,
                      wash: true,
                      shape: BorderRadius.circular(style.corner(10)),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: header,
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
            btn(BarIcons.forward, canNext, onNext, 18),
          ],
        ),
      );
    }

    final hasPlaybackTitle = (playback?.title ?? '').isNotEmpty;
    final primaryPlayer = _players.isNotEmpty ? _players.first : null;
    final showFallbackPrimary = _players.isEmpty && hasPlaybackTitle;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MacHeader(title: context.tr('Now Playing'), onBack: widget.onBack),
          const MacDivider(),
          if (!showFallbackPrimary && _players.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
              child: Text(
                context.tr('Not Playing'),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            )
          else if (showFallbackPrimary)
            playerRow(
              title: playback!.title,
              subtitle: playback.artistLabel.isNotEmpty
                  ? playback.artistLabel
                  : context.tr('Now Playing'),
              artUrl: playback.artUrl,
              iconId: '',
              playing: playback.playing,
              canPlayPause: playback.available,
              canNext: playback.canGoNext,
              onRaise: null,
              onPlayPause: commands.playPause,
              onNext: commands.next,
            )
          else
            for (var i = 0; i < _players.length; i++) ...<Widget>[
              if (i > 0) const MacDivider(),
              Builder(
                builder: (context) {
                  final p = _players[i];
                  final isFirst = i == 0;
                  final art = p.artUrl.isNotEmpty
                      ? p.artUrl
                      : (isFirst ? (playback?.artUrl ?? '') : '');
                  final title = p.title.isNotEmpty ? p.title : p.shortLabel;
                  final sub = p.artist.isNotEmpty ? p.artist : p.shortLabel;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      playerRow(
                        title: title,
                        subtitle: sub,
                        artUrl: art,
                        iconId: p.iconId,
                        playing: p.playing,
                        canPlayPause: true,
                        canNext: p.canGoNext,
                        onRaise: () {
                          unawaited(KitMprisControl.raise(p.serviceName));
                          widget.onClose();
                        },
                        onPlayPause: () => unawaited(
                          KitMprisControl.sendCommand(
                            p.serviceName,
                            'PlayPause',
                          ).then((_) => _refresh()),
                        ),
                        onNext: () => unawaited(
                          KitMprisControl.sendCommand(
                            p.serviceName,
                            'Next',
                          ).then((_) => _refresh()),
                        ),
                      ),
                      if (isFirst &&
                          primaryPlayer != null &&
                          primaryPlayer.length > Duration.zero)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                          child: _MediaProgress(
                            playing: primaryPlayer.playing,
                            length: primaryPlayer.length,
                            positionAt: (_) => primaryPlayer.position,
                            onSeek: (target) => unawaited(
                              KitMprisControl.seekTo(
                                serviceName: primaryPlayer.serviceName,
                                target: target,
                                currentPosition: primaryPlayer.position,
                                trackId: primaryPlayer.trackId,
                              ).then((_) => _refresh()),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
