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

class _CustomControlTile extends StatefulWidget {
  const _CustomControlTile({
    required this.def,
    required this.wide,
    required this.onClose,
  });

  final KitCustomTileDef def;
  final bool wide;
  final VoidCallback onClose;

  @override
  State<_CustomControlTile> createState() => _CustomControlTileState();
}

class _CustomControlTileState extends State<_CustomControlTile> {
  bool _on = false;
  String _detail = '';
  bool _running = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant _CustomControlTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.def.statusCommand != widget.def.statusCommand ||
        oldWidget.def.id != widget.def.id) {
      _syncPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _syncPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (widget.def.kind == KitCustomTileKind.command &&
        widget.def.statusCommand.trim().isNotEmpty) {
      unawaited(_pollStatus());
      _pollTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(_pollStatus()),
      );
    }
  }

  Future<void> _pollStatus() async {
    final cmd = widget.def.statusCommand.trim();
    if (cmd.isEmpty) return;
    final res = await runDetached(
      'sh',
      <String>['-c', cmd],
      timeout: const Duration(seconds: 2),
      maxOutputBytes: 4096,
    );
    if (!mounted) return;
    final line = res.stdout
        .split('\n')
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    setState(() {
      _on = res.exitCode == 0;
      _detail = line;
    });
  }

  Future<void> _activate() async {
    if (_running) return;
    final def = widget.def;
    if (def.kind == KitCustomTileKind.shortcut) {
      if (def.command.trim().isEmpty) return;
      await spawnDetachedFireAndForget('sh', <String>['-c', def.command]);
      widget.onClose();
      return;
    }
    final cmd = def.isToggle && _on && def.offCommand.trim().isNotEmpty
        ? def.offCommand
        : def.command;
    if (cmd.trim().isEmpty) return;
    if (def.isToggle || def.statusCommand.trim().isNotEmpty) {
      setState(() => _running = true);
      await runDetached(
        'sh',
        <String>['-c', cmd],
        timeout: const Duration(seconds: 4),
        maxOutputBytes: 4096,
      );
      if (!mounted) return;
      setState(() {
        _running = false;
        if (def.statusCommand.trim().isEmpty && def.isToggle) {
          _on = !_on;
        }
      });
      if (def.statusCommand.trim().isNotEmpty) {
        await _pollStatus();
      }
    } else {
      await spawnDetachedFireAndForget('sh', <String>['-c', cmd]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    final icon = barIconForName(
      def.iconName,
      fallback: def.kind == KitCustomTileKind.shortcut
          ? BarIcons.playFill
          : BarIcons.boltFill,
    );
    final colour = def.accentRgb != null
        ? Color(0xff000000 | def.accentRgb!)
        : macBlue;
    final isStateful = def.isToggle || def.statusCommand.trim().isNotEmpty;
    final detail = _detail.isNotEmpty
        ? _detail
        : def.subtitle.isNotEmpty
        ? def.subtitle
        : (!isStateful
              ? ''
              : context.tr(_on ? 'On' : 'Off'));

    if (!widget.wide) {
      return _Round(
        icon: icon,
        on: isStateful && _on,
        colour: colour,
        stateless: !isStateful,
        onTap: _running ? null : () => unawaited(_activate()),
      );
    }
    return _Capsule(
      icon: icon,
      on: isStateful && _on,
      colour: colour,
      title: def.title,
      detail: detail,
      onToggle: _running ? null : () => unawaited(_activate()),
    );
  }
}

class _CustomTileEditorDialog extends StatefulWidget {
  const _CustomTileEditorDialog({
    required this.onSave,
    required this.onClose,
    this.existing,
    this.onDelete,
  });

  final KitCustomTileDef? existing;
  final ValueChanged<KitCustomTileDef> onSave;
  final VoidCallback? onDelete;
  final VoidCallback onClose;

  @override
  State<_CustomTileEditorDialog> createState() =>
      _CustomTileEditorDialogState();
}

class _CustomTileEditorDialogState extends State<_CustomTileEditorDialog> {
  static const List<String?> _icons = <String?>[
    null,
    'bolt',
    'play.fill',
    'cpu',
    'network',
    'sun.max.fill',
    'moon.fill',
    'camera',
    'keyboard',
    'paintbrush',
    'gearshape',
  ];

  static const List<int?> _accents = <int?>[
    null,
    0x0a84ff,
    0x30d158,
    0xff9f0a,
    0xff453a,
    0xbf5af2,
  ];

  late KitCustomTileKind _kind =
      widget.existing?.kind ?? KitCustomTileKind.command;
  late bool _isToggle = widget.existing?.isToggle ?? false;
  late KitTileSize _size = widget.existing?.defaultSize ?? KitTileSize.s2x1;
  late String? _iconName = widget.existing?.iconName;
  late int? _accentRgb = widget.existing?.accentRgb;

  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _subtitleCtrl = TextEditingController(
    text: widget.existing?.subtitle ?? '',
  );
  late final TextEditingController _commandCtrl = TextEditingController(
    text: widget.existing?.command ?? '',
  );
  late final TextEditingController _offCommandCtrl = TextEditingController(
    text: widget.existing?.offCommand ?? '',
  );
  late final TextEditingController _statusCommandCtrl = TextEditingController(
    text: widget.existing?.statusCommand ?? '',
  );

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _commandCtrl.dispose();
    _offCommandCtrl.dispose();
    _statusCommandCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    final cmd = _commandCtrl.text.trim();
    if (title.isEmpty || cmd.isEmpty) return;
    final id = widget.existing?.id ?? kitTileRegistry.freshCustomId(title);
    widget.onSave(
      KitCustomTileDef(
        id: id,
        title: title,
        kind: _kind,
        subtitle: _subtitleCtrl.text.trim(),
        iconName: _iconName,
        command: cmd,
        offCommand: _kind == KitCustomTileKind.command && _isToggle
            ? _offCommandCtrl.text.trim()
            : '',
        statusCommand: _kind == KitCustomTileKind.command
            ? _statusCommandCtrl.text.trim()
            : '',
        isToggle: _kind == KitCustomTileKind.command && _isToggle,
        accentRgb: _accentRgb,
        defaultSize: _size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget chip(String label, bool selected, VoidCallback onTap) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.pill(24)),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.pill(24)),
          color: selected ? accent : ink.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : ink,
          ),
        ),
      ),
    );

    Widget field(TextEditingController ctrl, String hint) =>
        KitTextField(controller: ctrl, hintText: hint);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 540),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                context.tr(
                  widget.existing == null
                      ? 'Add Custom Tile'
                      : 'Edit Custom Tile',
                ),
                style: BarType.title.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  chip(
                    context.tr('Command'),
                    _kind == KitCustomTileKind.command,
                    () => setState(() => _kind = KitCustomTileKind.command),
                  ),
                  const SizedBox(width: 6),
                  chip(
                    context.tr('Shortcut'),
                    _kind == KitCustomTileKind.shortcut,
                    () => setState(() => _kind = KitCustomTileKind.shortcut),
                  ),
                  const Spacer(),
                  if (_kind == KitCustomTileKind.command)
                    chip(
                      context.tr('Toggle'),
                      _isToggle,
                      () => setState(() => _isToggle = !_isToggle),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              field(_titleCtrl, context.tr('Tile title')),
              const SizedBox(height: 6),
              field(_subtitleCtrl, context.tr('Subtitle (optional)')),
              const SizedBox(height: 6),
              field(
                _commandCtrl,
                context.tr(
                  _kind == KitCustomTileKind.shortcut
                      ? 'Command to launch'
                      : 'Shell command',
                ),
              ),
              if (_kind == KitCustomTileKind.command) ...<Widget>[
                if (_isToggle) ...<Widget>[
                  const SizedBox(height: 6),
                  field(_offCommandCtrl, context.tr('Off command (optional)')),
                ],
                const SizedBox(height: 6),
                field(
                  _statusCommandCtrl,
                  context.tr('Status command (exit 0 = On)'),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  for (final s in const <KitTileSize>[
                    KitTileSize.s1x1,
                    KitTileSize.s2x1,
                  ]) ...<Widget>[
                    chip(
                      s.gridLabel,
                      _size == s,
                      () => setState(() => _size = s),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const Spacer(),
                  for (final rgb in _accents)
                    Pressable(
                      onTap: () => setState(() => _accentRgb = rgb),
                      shape: style.disc(18),
                      child: Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.only(left: 4),
                        decoration: BoxDecoration(
                          borderRadius: style.disc(18),
                          color: rgb == null
                              ? ink.withValues(alpha: 0.14)
                              : Color(0xff000000 | rgb),
                          border: Border.all(
                            color: _accentRgb == rgb
                                ? ink
                                : const Color(0x00000000),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final iconName in _icons)
                      Pressable(
                        onTap: () => setState(() => _iconName = iconName),
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(style.corner(8)),
                        child: Container(
                          width: 26,
                          height: 24,
                          margin: const EdgeInsets.only(right: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              style.corner(8),
                            ),
                            color: _iconName == iconName
                                ? accent
                                : ink.withValues(alpha: 0.07),
                          ),
                          child: iconName == null
                              ? Text(
                                  context.tr('Auto'),
                                  style: BarType.caption.copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: _iconName == iconName
                                        ? style.onAccent(theme)
                                        : ink,
                                  ),
                                )
                              : BarGlyph(
                                  barIconForName(iconName),
                                  size: 12,
                                  color: _iconName == iconName
                                      ? style.onAccent(theme)
                                      : ink,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  if (widget.onDelete != null)
                    chip(context.tr('Delete'), false, widget.onDelete!),
                  const Spacer(),
                  chip(context.tr('Cancel'), false, widget.onClose),
                  const SizedBox(width: 8),
                  chip(
                    context.tr(widget.existing == null ? 'Create' : 'Save'),
                    true,
                    _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
