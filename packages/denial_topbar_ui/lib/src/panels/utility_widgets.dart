import 'dart:async';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellDragPayloadKind, ShellDropAction;
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:denial_services/kit_action_registry.dart'
    show KitActionSpec, kitActions;
import 'package:denial_services/shell_action_envelope.dart'
    show ShellActionEnvelope, shellActions;
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../island/island_drop_shelf.dart' show persistDroppedImageBytes;
import '../island/island_timer.dart';
import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';
import 'desktop_widget_drop.dart';
import 'sound_app_mixer_section.dart';

/// Inline editable scratchpad/quick notes widget card persisted into
/// [options]`['text']` via [onOptionsChanged].
class NotesScratchpadWidgetCard extends StatefulWidget {
  const NotesScratchpadWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<NotesScratchpadWidgetCard> createState() =>
      _NotesScratchpadWidgetCardState();
}

class _NotesScratchpadWidgetCardState extends State<NotesScratchpadWidgetCard> {
  late final TextEditingController _controller = TextEditingController(
    text: _readText(widget.options),
  );
  final FocusNode _focusNode = FocusNode();
  Timer? _saveDebounce;

  static String _readText(Map<String, Object?> options) =>
      options['text'] is String ? options['text'] as String : '';

  @override
  void didUpdateWidget(covariant NotesScratchpadWidgetCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = _readText(widget.options);
    if (!_focusNode.hasFocus && incoming != _controller.text) {
      _controller.text = incoming;
    }
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _emitText(String text) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'text': text,
    });
  }

  void _onChanged(String value) {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(
      const Duration(milliseconds: 280),
      () => _emitText(value),
    );
    setState(() {});
  }

  void _appendDropped({
    Iterable<String> filePaths = const <String>[],
    String? text,
  }) {
    final merged = mergeDroppedTextIntoNotes(
      _controller.text,
      filePaths: filePaths,
      text: text,
    );
    if (merged == _controller.text) return;
    _saveDebounce?.cancel();
    _controller.text = merged;
    _emitText(merged);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final text = _controller.text;

    return DesktopWidgetDropRegion(
      zoneId: 'notes',
      mimeTypes: const <String>[
        'text/plain',
        'text/plain;charset=utf-8',
        'text/uri-list',
      ],
      action: ShellDropAction.copy,
      actionLabel: zh ? '添加到备忘录' : 'Add to Notes',
      radius: style.corner(18),
      acceptsInternal: (payload) =>
          payload.kind == ShellDragPayloadKind.text ||
          payload.kind == ShellDragPayloadKind.file ||
          payload.kind == ShellDragPayloadKind.dockFile,
      onExternalDrop: (drop) {
        final paths = <String>[
          for (final u in drop.uris)
            if (u.scheme == 'file') u.toFilePath(),
        ];
        _appendDropped(filePaths: paths, text: drop.text);
      },
      onInternalDrop: (payload) => _appendDropped(
        filePaths: payload.filePaths,
        text: payload.textPayload,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.doc, size: 14, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Notes'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              if (text.isNotEmpty) ...<Widget>[
                _MiniIconButton(
                  icon: BarIcons.clipboard,
                  color: theme.colors.textSecondary,
                  onTap: () => unawaited(
                    Clipboard.setData(ClipboardData(text: text)),
                  ),
                ),
                const SizedBox(width: 4),
                _MiniIconButton(
                  icon: BarIcons.trash,
                  color: theme.colors.textSecondary,
                  onTap: () {
                    _saveDebounce?.cancel();
                    _controller.clear();
                    _emitText('');
                    setState(() {});
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                onChanged: _onChanged,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: BarType.menuRow.copyWith(
                  fontSize: widget.size == KitWidgetSize.small ? 11.5 : 12.5,
                  height: 1.35,
                  color: theme.colors.textPrimary,
                ),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: context.tr('Type a quick note…'),
                  hintStyle: BarType.menuRow.copyWith(
                    fontSize: widget.size == KitWidgetSize.small ? 11.5 : 12.5,
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

enum _PomodoroPhase { focus, rest }

/// Focus/break Pomodoro countdown widget with round counter, preset cycles,
/// and optional sync with [islandTimer] and Do Not Disturb.
class PomodoroWidgetCard extends ConsumerStatefulWidget {
  const PomodoroWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  ConsumerState<PomodoroWidgetCard> createState() => _PomodoroWidgetCardState();
}

class _PomodoroWidgetCardState extends ConsumerState<PomodoroWidgetCard> {
  static const List<(int, int)> _presets = <(int, int)>[
    (25, 5),
    (50, 10),
    (15, 3),
  ];

  Timer? _tick;
  _PomodoroPhase _phase = _PomodoroPhase.focus;
  bool _running = false;
  bool _occluded = false;
  int _rounds = 0;
  late Duration _remaining = Duration(minutes: _focusMinutes);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextOcc = DesktopVisibilityScope.maybeOf(context)?.occluded ?? false;
    if (nextOcc != _occluded) {
      final was = _occluded;
      _occluded = nextOcc;
      if (was && !_occluded && mounted) setState(() {});
    }
  }

  int get _focusMinutes {
    final raw = widget.options['focusMinutes'];
    return raw is num ? raw.round().clamp(1, 120) : 25;
  }

  int get _breakMinutes {
    final raw = widget.options['breakMinutes'];
    return raw is num ? raw.round().clamp(1, 60) : 5;
  }

  bool get _syncIsland => widget.options['syncIsland'] != false;
  bool get _syncDnd => widget.options['syncDnd'] == true;

  @override
  void dispose() {
    _tick?.cancel();
    _tick = null;
    super.dispose();
  }

  void _updateOptions(Map<String, Object?> patch) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      ...patch,
    });
  }

  void _selectPreset(int focusMin, int breakMin) {
    _pause();
    _phase = _PomodoroPhase.focus;
    _remaining = Duration(minutes: focusMin);
    _updateOptions(<String, Object?>{
      'focusMinutes': focusMin,
      'breakMinutes': breakMin,
    });
    setState(() {});
  }

  void _start() {
    if (_running) return;
    _running = true;
    if (_syncIsland) {
      islandTimer.start(_remaining, DateTime.now());
    }
    if (_syncDnd && _phase == _PomodoroPhase.focus) {
      ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(true);
    }
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining.inSeconds <= 1) {
        _advancePhase();
      } else {
        _remaining -= const Duration(seconds: 1);
        if (!_occluded) setState(() {});
      }
    });
    setState(() {});
  }

  void _pause() {
    if (!_running) return;
    _running = false;
    _tick?.cancel();
    _tick = null;
    if (_syncIsland && islandTimer.active && !islandTimer.paused) {
      islandTimer.toggle(DateTime.now());
    }
    setState(() {});
  }

  void _reset() {
    _tick?.cancel();
    _tick = null;
    _running = false;
    _phase = _PomodoroPhase.focus;
    _remaining = Duration(minutes: _focusMinutes);
    if (_syncIsland && islandTimer.active) {
      islandTimer.cancel();
    }
    if (_syncDnd) {
      ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(false);
    }
    setState(() {});
  }

  void _advancePhase() {
    if (_phase == _PomodoroPhase.focus) {
      _rounds += 1;
      _phase = _PomodoroPhase.rest;
      _remaining = Duration(minutes: _breakMinutes);
      if (_syncDnd) {
        ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(false);
      }
    } else {
      _phase = _PomodoroPhase.focus;
      _remaining = Duration(minutes: _focusMinutes);
      if (_syncDnd && _running) {
        ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(true);
      }
    }
    if (_syncIsland && _running) {
      islandTimer.start(_remaining, DateTime.now());
    }
    setState(() {});
  }

  String _formatRemaining() {
    final total = _remaining.inSeconds < 0 ? 0 : _remaining.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = _phase == _PomodoroPhase.focus ? macRed : macGreen;
    final phaseLabel = _phase == _PomodoroPhase.focus
        ? context.tr('Focus')
        : context.tr('Break');

    if (widget.size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.timer, size: 14, color: accent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    phaseLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                if (_rounds > 0)
                  Text(
                    '#$_rounds',
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      color: theme.colors.textSecondary,
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              _formatRemaining(),
              style: BarType.display.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w500,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: _PillActionButton(
                    label: _running ? context.tr('Pause') : context.tr('Start'),
                    active: true,
                    color: accent,
                    onTap: _running ? _pause : _start,
                  ),
                ),
                const SizedBox(width: 6),
                _MiniIconButton(
                  icon: BarIcons.forward,
                  color: theme.colors.textSecondary,
                  onTap: _advancePhase,
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.timer, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$phaseLabel · ${context.tr('Round')} ${_rounds + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _PillActionButton(
                label: 'DND',
                active: _syncDnd,
                color: macPurple,
                onTap: () =>
                    _updateOptions(<String, Object?>{'syncDnd': !_syncDnd}),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Text(
                _formatRemaining(),
                style: BarType.display.copyWith(
                  fontSize: widget.size == KitWidgetSize.large ? 36 : 30,
                  fontWeight: FontWeight.w400,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const Spacer(),
              _MiniIconButton(
                icon: _running ? BarIcons.pauseFill : BarIcons.playFill,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.16),
                size: 32,
                onTap: _running ? _pause : _start,
              ),
              const SizedBox(width: 6),
              _MiniIconButton(
                icon: BarIcons.forward,
                color: theme.colors.textSecondary,
                size: 28,
                onTap: _advancePhase,
              ),
              const SizedBox(width: 4),
              _MiniIconButton(
                icon: BarIcons.arrowClockwise,
                color: theme.colors.textSecondary,
                size: 28,
                onTap: _reset,
              ),
            ],
          ),
          if (widget.size == KitWidgetSize.large) ...<Widget>[
            const Spacer(),
            Row(
              children: <Widget>[
                for (final (f, b) in _presets) ...<Widget>[
                  if (f != _presets.first.$1) const SizedBox(width: 6),
                  Expanded(
                    child: _PillActionButton(
                      label: '$f/$b',
                      active: _focusMinutes == f && _breakMinutes == b,
                      color: style.accent(theme),
                      onTap: () => _selectPreset(f, b),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Sync with Dynamic Island'),
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                MacSwitch(
                  value: _syncIsland,
                  onChanged: (v) =>
                      _updateOptions(<String, Object?>{'syncIsland': v}),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Notification Centre per-app audio mixer & output switcher widget.
class AudioMixerWidgetCard extends ConsumerWidget {
  const AudioMixerWidgetCard({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final volume = ref.watch(services.volume);
    final audible = ref.watch(services.volumeAvailable);
    final masterMuted = ref.watch(services.muted);
    final silent = masterMuted || volume <= 0.001;
    final streams = ref.watch(appAudioProvider).streams;
    final devicesState = ref.watch(audioDevicesProvider);
    final devices = devicesState.devices
        .where((d) => d.available || d.active)
        .toList(growable: false);
    final activeDevice = devicesState.activeDevice;

    if (size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Pressable(
                  onTap: audible ? () => services.setMuted(!masterMuted) : null,
                  scale: Pressable.small,
                  wash: true,
                  shape: style.disc(22),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: Center(
                      child: BarGlyph(
                        silent
                            ? BarIcons.speakerSlashFill
                            : BarIcons.speaker3Fill,
                        size: 15,
                        color: silent ? theme.colors.textTertiary : accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    activeDevice != null && outputDeviceLabel(activeDevice).isNotEmpty
                        ? outputDeviceLabel(activeDevice)
                        : context.tr('Sound'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              audible ? '${(volume * 100).round()}%' : '--',
              style: BarType.display.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: masterMuted
                    ? theme.colors.textTertiary
                    : theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            Text(
              context.tr('{} active apps', streams.length),
              style: BarType.caption.copyWith(
                fontSize: 11,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Pressable(
                onTap: audible ? () => services.setMuted(!masterMuted) : null,
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: BarGlyph(
                      silent
                          ? BarIcons.speakerSlashFill
                          : BarIcons.speaker3Fill,
                      size: 15,
                      color: silent ? theme.colors.textTertiary : accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Audio Mixer'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Text(
                audible ? '${(volume * 100).round()}%' : '--',
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: masterMuted
                      ? theme.colors.textTertiary
                      : theme.colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SoundMasterSlider(services: services),
          if (size == KitWidgetSize.large && devices.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final device in devices) ...<Widget>[
                    _PillActionButton(
                      label: outputDeviceLabel(device).isNotEmpty
                          ? outputDeviceLabel(device)
                          : (device.description.isNotEmpty
                                ? device.description
                                : device.name),
                      active: device.active,
                      color: accent,
                      onTap: device.active
                          ? null
                          : () => ref
                              .read(audioDevicesProvider.notifier)
                              .select(device.name),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (streams.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('No applications playing audio'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: SoundAppMixerSection(
                services: services,
                devices: devices,
                streams: streams,
                maxHeight: null,
                compact: true,
              ),
            ),
        ],
      ),
    );
  }
}

/// Notification Centre widget displaying active compositor keybindings from
/// [shortcutConfigurationProvider].
class ShortcutsWidgetCard extends ConsumerWidget {
  const ShortcutsWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOpenPopover,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final VoidCallback? onOpenPopover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final config = ref.watch(shortcutConfigurationProvider).configuration;
    final bindings = config?.shortcuts ?? const <DenialShortcutBinding>[];

    if (size == KitWidgetSize.small) {
      return Pressable(
        onTap: onOpenPopover,
        wash: true,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              BarGlyph(BarIcons.capslock, size: 16, color: accent),
              const Spacer(),
              Text(
                '${bindings.length}',
                style: BarType.display.copyWith(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              Text(
                context.tr('Shortcuts'),
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final maxItems = size == KitWidgetSize.large ? 7 : 3;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.capslock, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Shortcuts'),
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              if (onOpenPopover != null)
                _MiniIconButton(
                  icon: BarIcons.search,
                  color: theme.colors.textSecondary,
                  onTap: onOpenPopover,
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (bindings.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('No shortcuts configured'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  for (final binding in bindings.take(maxItems))
                    _ShortcutBindingRow(binding: binding),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Searchable keybindings cheat-sheet popover reading [shortcutConfigurationProvider].
class ShortcutsPopover extends ConsumerStatefulWidget {
  const ShortcutsPopover({this.onBack, this.embedded = false, super.key});

  final VoidCallback? onBack;
  final bool embedded;

  @override
  ConsumerState<ShortcutsPopover> createState() => _ShortcutsPopoverState();
}

class _ShortcutsPopoverState extends ConsumerState<ShortcutsPopover> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    kitActions.addListener(_onActionsChanged);
  }

  void _onActionsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    kitActions.removeListener(_onActionsChanged);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final state = ref.watch(shortcutConfigurationProvider);
    final bindings = state.configuration?.shortcuts ?? const <DenialShortcutBinding>[];
    final contributed = kitActions.shortcutSpecs;
    final needle = _query.trim().toLowerCase();
    final filtered = needle.isEmpty
        ? bindings
        : bindings
              .where(
                (b) =>
                    b.shortcut.toLowerCase().contains(needle) ||
                    _describeShortcutTarget(b.target)
                        .toLowerCase()
                        .contains(needle),
              )
              .toList(growable: false);
    final filteredContributed = needle.isEmpty
        ? contributed
        : contributed
              .where(
                (s) =>
                    s.id.toLowerCase().contains(needle) ||
                    s.label(chinese: zh).toLowerCase().contains(needle) ||
                    (s.defaultShortcut ?? '').toLowerCase().contains(needle),
              )
              .toList(growable: false);
    final totalCount = filtered.length + filteredContributed.length;

    final rows = <Widget>[
      if (filteredContributed.isNotEmpty) ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
          child: Text(
            zh ? '扩展与动作快捷键' : 'Extensions & Actions',
            style: BarType.caption.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: theme.colors.textTertiary,
            ),
          ),
        ),
        for (final spec in filteredContributed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: _KitActionShortcutRow(
              spec: spec,
              chinese: zh,
              onTap: () => unawaited(
                shellActions.dispatch(ShellActionEnvelope(id: spec.id)),
              ),
            ),
          ),
        if (filtered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 2),
            child: Text(
              zh ? '系统快捷键' : 'System Shortcuts',
              style: BarType.caption.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.colors.textTertiary,
              ),
            ),
          ),
      ],
      for (final binding in filtered)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: _ShortcutBindingRow(binding: binding),
        ),
    ];

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
          MacHeader(
            title: context.tr('Keyboard Shortcuts'),
            onBack: widget.onBack,
            trailing: Text(
              '$totalCount',
              style: BarType.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: KitTextField(
              controller: _search,
              height: 30,
              hintText: context.tr('Filter shortcuts…'),
              leading: BarGlyph(
                BarIcons.search,
                size: 13,
                color: theme.colors.textTertiary,
              ),
              trailing: _query.isNotEmpty
                  ? _MiniIconButton(
                      icon: BarIcons.xmark,
                      color: theme.colors.textTertiary,
                      onTap: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: totalCount == 0
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      context.tr('No matching shortcuts'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    itemBuilder: (_, index) => rows[index],
                  ),
          ),
      ],
    );
    if (widget.embedded) {
      return Padding(padding: const EdgeInsets.only(bottom: 2), child: body);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: body,
    );
  }
}

class _KitActionShortcutRow extends StatelessWidget {
  const _KitActionShortcutRow({
    required this.spec,
    required this.chinese,
    required this.onTap,
  });

  final KitActionSpec spec;
  final bool chinese;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(7)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                spec.label(chinese: chinese),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colors.textPrimary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                spec.defaultShortcut ?? '',
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutBindingRow extends StatelessWidget {
  const _ShortcutBindingRow({required this.binding});

  final DenialShortcutBinding binding;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            _describeShortcutTarget(binding.target),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BarType.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            binding.shortcut,
            style: BarType.caption.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

String _describeShortcutTarget(DenialShortcutTarget target) => switch (target) {
  DenialShortcutActionTarget(:final action) => action.name,
  DenialShortcutPluginActionTarget(:final id, :final descriptor) =>
    descriptor?.label ?? id,
  DenialShortcutSpawnTarget(:final command, :final desktopFileId) =>
    desktopFileId ?? command.join(' '),
  DenialShortcutSpawnShTarget(:final command) => command,
};

/// Quick wallpaper strip + Dark/Light toggle widget reading
/// [localWallpaperSourceProvider] and [wallpaperControllerProvider].
class WallpaperQuickWidgetCard extends ConsumerStatefulWidget {
  const WallpaperQuickWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    this.onClosePanel,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;
  final VoidCallback? onClosePanel;

  @override
  ConsumerState<WallpaperQuickWidgetCard> createState() =>
      _WallpaperQuickWidgetCardState();
}

class _WallpaperQuickWidgetCardState
    extends ConsumerState<WallpaperQuickWidgetCard> {
  List<WallpaperCandidate> _candidates = const <WallpaperCandidate>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalWallpapers());
  }

  Future<void> _loadLocalWallpapers() async {
    try {
      final source = ref.read(localWallpaperSourceProvider);
      final page = await source.search(
        const WallpaperQuery(
          text: '',
          page: 1,
          limit: 12,
          targetPixelSize: Size(320, 180),
        ),
      );
      if (mounted) {
        setState(() {
          _candidates = page.items;
          _loading = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _applyCandidate(WallpaperCandidate candidate) async {
    final controller = ref.read(wallpaperControllerProvider.notifier);
    final resource = await controller.resolveCandidate(candidate);
    if (resource != null) {
      controller.commitCandidate(
        candidate,
        resource,
        revealOriginFraction: const Offset(0.5, 0.5),
      );
    }
  }

  Future<void> _applyDroppedImagePath(String path) async {
    final resource = WallpaperResource.file(path);
    final fileName = path.split('/').where((s) => s.isNotEmpty).lastOrNull ??
        'wallpaper';
    final candidate = WallpaperCandidate(
      id: resource.path,
      providerId: 'local',
      label: fileName,
      previewUri: Uri.file(resource.path),
      width: 0,
      height: 0,
      resource: resource,
    );
    ref.read(wallpaperControllerProvider.notifier).commitCandidate(
      candidate,
      resource,
      revealOriginFraction: const Offset(0.5, 0.5),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final wallpaperState = ref.watch(wallpaperControllerProvider);
    final dark = ref.watch(shellSettingsProvider.select(kitSystemIsDark));
    final current = wallpaperState.current;

    return DesktopWidgetDropRegion(
      zoneId: 'wallpaper',
      mimeTypes: const <String>[
        'text/uri-list',
        'image/png',
        'image/jpeg',
        'image/webp',
      ],
      action: ShellDropAction.setWallpaper,
      actionLabel: zh ? '设为桌面壁纸' : 'Set as Wallpaper',
      radius: style.corner(18),
      acceptsInternal: (payload) =>
          (payload.kind == ShellDragPayloadKind.file ||
              payload.kind == ShellDragPayloadKind.dockFile) &&
          payload.filePaths.any(ShellOutboundDrag.isImagePath),
      onExternalDrop: (drop) {
        final directPath = extractFirstDroppedImagePath(uris: drop.uris);
        if (directPath != null) {
          unawaited(_applyDroppedImagePath(directPath));
          return;
        }
        if (drop.mimeType.toLowerCase().startsWith('image/') &&
            drop.data.isNotEmpty) {
          final saved = persistDroppedImageBytes(
            drop.data,
            mimeType: drop.mimeType,
          );
          if (saved != null) {
            unawaited(_applyDroppedImagePath(saved));
          }
        }
      },
      onInternalDrop: (payload) {
        final path = extractFirstDroppedImagePath(filePaths: payload.filePaths);
        if (path != null) {
          unawaited(_applyDroppedImagePath(path));
        }
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.paintbrushFill, size: 14, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Wallpaper'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              _MiniIconButton(
                icon: dark ? BarIcons.moonFill : BarIcons.sunMaxFill,
                color: dark ? macPurple : macOrange,
                onTap: () => setKitSystemDarkMode(ref, !dark),
              ),
              if (widget.size != KitWidgetSize.small) ...<Widget>[
                const SizedBox(width: 6),
                _PillActionButton(
                  label: context.tr('Browse…'),
                  active: false,
                  color: accent,
                  onTap: () {
                    widget.onClosePanel?.call();
                    unawaited(
                      ref.read(denialBridgeProvider).openWallpaperSelector(),
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? Center(
                    child: Text(
                      context.tr('Loading…'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : _candidates.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No local wallpapers'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.zero,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          widget.size == KitWidgetSize.small ? 2 : 3,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                      childAspectRatio: 16 / 10,
                    ),
                    itemCount: widget.size == KitWidgetSize.large
                        ? _candidates.length.clamp(0, 6)
                        : _candidates.length.clamp(0, 4),
                    itemBuilder: (context, index) {
                      final candidate = _candidates[index];
                      final selected = candidate.resource == current;
                      final imageProvider = wallpaperCandidateImageProvider(
                        candidate,
                        cacheHeight: 160,
                      );
                      return Pressable(
                        onTap: () => unawaited(_applyCandidate(candidate)),
                        scale: Pressable.small,
                        shape: BorderRadius.circular(style.corner(8)),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(style.corner(8)),
                            border: Border.all(
                              color: selected
                                  ? accent
                                  : theme.colors.hairline,
                              width: selected ? 2 : 0.7,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: imageProvider != null
                              ? Image(
                                  image: imageProvider,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => ColoredBox(
                                    color: theme.colors.textPrimary
                                        .withValues(alpha: 0.08),
                                  ),
                                )
                              : ColoredBox(
                                  color: theme.colors.textPrimary
                                      .withValues(alpha: 0.08),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Configurable app & shell command launcher grid widget.
class LauncherShortcutsWidgetCard extends ConsumerWidget {
  const LauncherShortcutsWidgetCard({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    this.onClosePanel,
    super.key,
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;
  final VoidCallback? onClosePanel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final allApps = ref.watch(services.applications);

    final configuredIds = options['appIds'] is List
        ? (options['appIds'] as List).whereType<String>().toList()
        : const <String>[];
    final selectedApps = configuredIds.isNotEmpty
        ? <LaunchableApplication>[
            for (final id in configuredIds)
              ...allApps.where((app) => app.id == id || app.appId == id),
          ]
        : allApps;

    final customCommands = <(String label, String command)>[
      if (options['commands'] is List)
        for (final item in options['commands'] as List)
          if (item is Map &&
              item['label'] is String &&
              item['command'] is String &&
              (item['command'] as String).trim().isNotEmpty)
            (item['label'] as String, item['command'] as String),
    ];

    final maxSlots = switch (size) {
      KitWidgetSize.small => 4,
      KitWidgetSize.medium => 4,
      KitWidgetSize.large => 8,
    };

    final tiles = <Widget>[
      for (final app in selectedApps.take(maxSlots))
        Pressable(
          onTap: () {
            onClosePanel?.call();
            unawaited(services.launchApplication(app.id));
          },
          scale: Pressable.small,
          wash: true,
          shape: BorderRadius.circular(style.corner(12)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(style.corner(12)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: size == KitWidgetSize.small ? 24 : 28,
                  height: size == KitWidgetSize.small ? 24 : 28,
                  child: services.buildApplicationIcon(context, app.appId),
                ),
                if (size != KitWidgetSize.small) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      for (final (label, command) in customCommands.take(
        (maxSlots - selectedApps.length).clamp(0, maxSlots),
      ))
        Pressable(
          onTap: () {
            onClosePanel?.call();
            unawaited(
              spawnDetachedFireAndForget('sh', <String>['-c', command]),
            );
          },
          scale: Pressable.small,
          wash: true,
          shape: BorderRadius.circular(style.corner(12)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(style.corner(12)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                BarGlyph(BarIcons.playFill, size: 18, color: accent),
                if (size != KitWidgetSize.small) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (size != KitWidgetSize.small) ...<Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.squareGrid, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('Quick Launch'),
                    style: BarType.title.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: tiles.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No apps pinned'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : GridView.count(
                    padding: EdgeInsets.zero,
                    crossAxisCount: size == KitWidgetSize.medium ? 4 : 2,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 6,
                    children: tiles,
                  ),
          ),
        ],
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.backgroundColor,
    this.size = 22,
  });

  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: KitStyle.of(context).disc(size),
      child: Container(
        width: size,
        height: size,
        decoration: backgroundColor == null
            ? null
            : BoxDecoration(
                color: backgroundColor,
                borderRadius: KitStyle.of(context).disc(size),
              ),
        child: Center(
          child: BarGlyph(icon, size: size * 0.5, color: color),
        ),
      ),
    );
  }
}

class _PillActionButton extends StatelessWidget {
  const _PillActionButton({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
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
          color: active
              ? color
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: active ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
