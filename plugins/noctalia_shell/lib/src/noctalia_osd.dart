import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart'
    show AudioOutputDevice, DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        audioDevicesProvider,
        desktopNotificationsProvider,
        displayBrightnessProvider,
        displayLayoutProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/shell_pack_helpers.dart'
    show audioLevelStateProvider;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'noctalia_theme.dart';

enum _OsdKind { volume, brightness, status }

class _OsdPayload {
  const _OsdPayload({
    required this.kind,
    required this.icon,
    required this.label,
    this.value,
    this.muted = false,
  });

  final _OsdKind kind;
  final IconData icon;
  final String label;
  final double? value;
  final bool muted;
}

/// 1:1 Noctalia bottom-center glowing capsule OSD.
///
/// Renders directly inside the `aboveWindows` layer with a tight per-capsule
/// [ShellInputRegion] and a two second cold-boot guard, so the desktop, bar,
/// and drawer stay fully clickable and an unmounted host never leaves an
/// invisible full-screen barrier behind.
class NoctaliaOsdHost extends ConsumerStatefulWidget {
  const NoctaliaOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<NoctaliaOsdHost> createState() => _NoctaliaOsdHostState();
}

class _NoctaliaOsdHostState extends ConsumerState<NoctaliaOsdHost> {
  final ValueNotifier<_OsdPayload?> _payload = ValueNotifier<_OsdPayload?>(
    null,
  );
  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(false);
  Timer? _hideTimer;
  bool _hovered = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  double? _lastVolume;
  bool? _lastMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastNightLight;
  bool _zh = false;

  bool get _pastStartup =>
      DateTime.now().difference(_born) >= const Duration(seconds: 2);

  @override
  void initState() {
    super.initState();
    final monitorId = widget.environment.output.monitorId;
    _lastVolume = ref.read(widget.services.volume);
    _lastMuted = ref.read(audioLevelStateProvider).value?.muted;
    final brightness = ref.read(displayBrightnessProvider).levels[monitorId];
    _brightnessGate.feed(brightness, _born);
    _lastDnd = ref.read(desktopNotificationsProvider).doNotDisturb;
    _lastCaffeine = ref.read(caffeineProvider).active;
    _lastNightLight = NightLight.enabled.value;
    NightLight.enabled.addListener(_onNightLightChanged);
  }

  void _onNightLightChanged() {
    final next = NightLight.enabled.value;
    if (_lastNightLight != null && next != _lastNightLight && _pastStartup) {
      _show(
        _OsdPayload(
          kind: _OsdKind.status,
          icon: KitIcons.moon,
          label: next
              ? (_zh ? '夜间模式已开启' : 'Night Light On')
              : (_zh ? '夜间模式已关闭' : 'Night Light Off'),
        ),
      );
    }
    _lastNightLight = next;
  }

  @override
  void dispose() {
    NightLight.enabled.removeListener(_onNightLightChanged);
    _hideTimer?.cancel();
    _payload.dispose();
    _expanded.dispose();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted || _hovered) return;
      _expanded.value = false;
      _payload.value = null;
    });
  }

  void _show(_OsdPayload next) {
    if (!mounted) return;
    _payload.value = next;
    _scheduleHide();
  }

  void _applyVolume(double level) {
    final clamped = level.clamp(0.0, 1.0);
    widget.services
      ..beginVolumeInteraction()
      ..setVolume(clamped)
      ..commitVolume(clamped);
  }

  @override
  Widget build(BuildContext context) {
    _zh = kitIsChinese(context);
    final monitorId = widget.environment.output.monitorId;

    ref.listen<double>(widget.services.volume, (prev, next) {
      if (_lastVolume != null && (next - _lastVolume!).abs() > 0.004) {
        final muted =
            next <= 0.001 ||
            (ref.read(audioLevelStateProvider).value?.muted ?? false);
        _show(
          _OsdPayload(
            kind: _OsdKind.volume,
            icon: muted
                ? KitIcons.speakerSlashFill
                : (next < 0.34 ? KitIcons.volumeDown : KitIcons.volumeUp),
            label: muted ? (_zh ? '已静音' : 'Muted') : (_zh ? '音量' : 'Volume'),
            value: next,
            muted: muted,
          ),
        );
      }
      _lastVolume = next;
    });

    ref.listen<bool?>(audioLevelStateProvider.select((s) => s.value?.muted), (
      prev,
      next,
    ) {
      if (next != null &&
          _lastMuted != null &&
          next != _lastMuted &&
          _pastStartup) {
        final volume = ref.read(widget.services.volume);
        _show(
          _OsdPayload(
            kind: _OsdKind.volume,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.volumeUp,
            label: next ? (_zh ? '已静音' : 'Muted') : (_zh ? '音量' : 'Volume'),
            value: volume,
            muted: next,
          ),
        );
      }
      if (next != null) _lastMuted = next;
    });

    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (s) => (
          level: s.levels[monitorId],
          loading: s.loading.contains(monitorId),
        ),
      ),
      (prev, next) {
        final changed = _brightnessGate.feed(
          next.level,
          DateTime.now(),
          from: prev == null || prev.loading ? null : prev.level,
          loading: next.loading,
        );
        if (changed && next.level != null) {
          _show(
            _OsdPayload(
              kind: _OsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: _zh ? '亮度' : 'Brightness',
              value: next.level,
            ),
          );
        }
      },
    );

    ref.listen<bool>(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
      (prev, next) {
        if (_lastDnd != null && next != _lastDnd && _pastStartup) {
          _show(
            _OsdPayload(
              kind: _OsdKind.status,
              icon: next ? KitIcons.bellSlash : KitIcons.bell,
              label: next
                  ? (_zh ? '勿扰模式已开启' : 'Do Not Disturb On')
                  : (_zh ? '勿扰模式已关闭' : 'Do Not Disturb Off'),
            ),
          );
        }
        _lastDnd = next;
      },
    );

    ref.listen<bool>(caffeineProvider.select((s) => s.active), (prev, next) {
      if (_lastCaffeine != null && next != _lastCaffeine && _pastStartup) {
        _show(
          _OsdPayload(
            kind: _OsdKind.status,
            icon: KitIcons.capsuleFill,
            label: next
                ? (_zh ? '防休眠已开启' : 'Caffeine On')
                : (_zh ? '防休眠已关闭' : 'Caffeine Off'),
          ),
        );
      }
      _lastCaffeine = next;
    });

    return ValueListenableBuilder<_OsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return _OsdEntrance(
          key: ValueKey<String>('${payload.kind}-${payload.label}'),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 34),
              child: ShellInputRegion(
                debugLabel: 'noctalia.osd.capsule',
                child: MouseRegion(
                  onEnter: (_) {
                    _hovered = true;
                    _hideTimer?.cancel();
                  },
                  onExit: (_) {
                    _hovered = false;
                    _scheduleHide();
                  },
                  child: Listener(
                    onPointerSignal: (signal) {
                      if (signal is PointerScrollEvent &&
                          signal.scrollDelta.dy != 0 &&
                          payload.value != null) {
                        _applyVolume(
                          payload.value! +
                              (signal.scrollDelta.dy < 0 ? 0.05 : -0.05),
                        );
                      }
                    },
                    child: _OsdCapsule(
                      payload: payload,
                      expanded: _expanded,
                      onToggleExpanded: () {
                        _expanded.value = !_expanded.value;
                        if (_expanded.value) {
                          _hideTimer?.cancel();
                        } else {
                          _scheduleHide();
                        }
                      },
                      onApply: _applyVolume,
                      onInteraction: _scheduleHide,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OsdCapsule extends ConsumerStatefulWidget {
  const _OsdCapsule({
    required this.payload,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onApply,
    required this.onInteraction,
  });

  final _OsdPayload payload;
  final ValueNotifier<bool> expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<double> onApply;
  final VoidCallback onInteraction;

  @override
  ConsumerState<_OsdCapsule> createState() => _OsdCapsuleState();
}

class _OsdCapsuleState extends ConsumerState<_OsdCapsule> {
  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final p = widget.payload;
    final value = p.value;
    return ValueListenableBuilder<bool>(
      valueListenable: widget.expanded,
      builder: (context, expanded, _) {
        final devices = expanded && p.kind == _OsdKind.volume
            ? ref
                  .watch(audioDevicesProvider)
                  .devices
                  .where((d) => d.available || d.active)
                  .toList()
            : const <AudioOutputDevice>[];
        final outputs = expanded && p.kind == _OsdKind.brightness
            ? (ref.watch(displayLayoutProvider)?.outputs ??
                  const <DisplayOutput>[])
            : const <DisplayOutput>[];
        return Container(
          width: 300,
          padding: const EdgeInsets.all(NoctaliaMetrics.spaceSm),
          decoration: BoxDecoration(
            color: c.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.accent.withValues(alpha: 0.4)),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: c.accent.withValues(alpha: 0.28),
                blurRadius: 30,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  GestureDetector(
                    onTap: p.kind == _OsdKind.volume
                        ? () {
                            unawaited(
                              shellActions.dispatch(
                                const ShellActionEnvelope(
                                  id: 'audio.toggle_mute',
                                ),
                              ),
                            );
                            widget.onInteraction();
                          }
                        : null,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: p.muted ? c.danger : c.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: BarGlyph(p.icon, size: 15, color: c.onAccent),
                      ),
                    ),
                  ),
                  const SizedBox(width: NoctaliaMetrics.spaceMd),
                  if (value != null)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) =>
                              _set(d.localPosition.dx / box.maxWidth),
                          onHorizontalDragUpdate: (d) =>
                              _set(d.localPosition.dx / box.maxWidth),
                          child: _ProgressTrack(
                            value: p.muted ? 0.0 : value,
                            color: p.muted ? c.danger : c.accent,
                            track: c.text.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Text(
                        p.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: NoctaliaMetrics.fontCaption,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  if (value != null) ...<Widget>[
                    const SizedBox(width: NoctaliaMetrics.spaceSm),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${(value * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: NoctaliaMetrics.fontCaption,
                          fontWeight: FontWeight.w700,
                          color: c.text,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: widget.onToggleExpanded,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: BarGlyph(
                          expanded ? KitIcons.chevronDown : KitIcons.chevronUp,
                          size: 12,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (expanded && (devices.isNotEmpty || outputs.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: NoctaliaMetrics.spaceSm),
                  child: Wrap(
                    spacing: NoctaliaMetrics.spaceXs,
                    runSpacing: NoctaliaMetrics.spaceXs,
                    children: <Widget>[
                      for (final device in devices)
                        _DeviceChip(
                          label: device.description,
                          active: device.active,
                          color: c,
                          onTap: () {
                            ref
                                .read(audioDevicesProvider.notifier)
                                .select(device.name);
                            widget.onInteraction();
                          },
                        ),
                      for (final output in outputs)
                        _DeviceChip(
                          label: output.name,
                          active: true,
                          color: c,
                          onTap: widget.onInteraction,
                        ),
                    ],
                  ),
                ),
              if (expanded && value == null)
                Padding(
                  padding: const EdgeInsets.only(top: NoctaliaMetrics.spaceXs),
                  child: Text(
                    zh ? '按 Esc 或点击外部关闭' : 'Tap outside or press Esc',
                    style: TextStyle(
                      fontSize: NoctaliaMetrics.fontMini,
                      color: c.textFaint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _set(double value) {
    widget.onApply(value);
    widget.onInteraction();
  }
}

class _ProgressTrack extends StatelessWidget {
  const _ProgressTrack({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(
            children: <Widget>[
              Container(color: track),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: value.clamp(0.0, 1.0)),
                duration: NoctaliaMetrics.fast,
                curve: NoctaliaMetrics.spatial,
                builder: (_, v, _) => FractionallySizedBox(
                  widthFactor: v,
                  child: Container(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool active;
  final NoctaliaColors color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? color.accent.withValues(alpha: 0.2)
                : color.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? color.accent : color.cardBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? color.accent : color.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth spring reveal for the capsule OSD.
class _OsdEntrance extends StatefulWidget {
  const _OsdEntrance({required this.child, super.key});

  final Widget child;

  @override
  State<_OsdEntrance> createState() => _OsdEntranceState();
}

class _OsdEntranceState extends State<_OsdEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();
  late final Animation<double> _scale = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutBack,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.86, end: 1.0).animate(_scale),
        child: widget.child,
      ),
    );
  }
}
