import 'dart:async';

import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show desktopNotificationsProvider, displayBrightnessProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omarchy_theme.dart';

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

/// 1:1 SwayOSD bar hosted in Omarchy's `aboveWindows` click-through OSD
/// surface: a zero-radius bottom-centre `[VOL] ████░░ 65%` readout with a
/// tight [ShellInputRegion], a two second cold-boot guard, and no popup host.
class OmarchyOsdHost extends ConsumerStatefulWidget {
  const OmarchyOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<OmarchyOsdHost> createState() => _OmarchyOsdHostState();
}

class _OmarchyOsdHostState extends ConsumerState<OmarchyOsdHost> {
  final ValueNotifier<_OsdPayload?> _payload =
      ValueNotifier<_OsdPayload?>(null);
  Timer? _hideTimer;
  bool _hovered = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(
    born: _born,
    startup: const Duration(seconds: 2),
  );
  late final int _monitorId = widget.environment.output.monitorId;

  double? _lastVolume;
  bool? _lastMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastNightLight;

  bool get _pastStartup =>
      DateTime.now().difference(_born) >= const Duration(seconds: 2);

  @override
  void initState() {
    super.initState();
    _lastVolume = ref.read(widget.services.volume);
    _lastMuted = ref.read(widget.services.muted);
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
          label: next ? '[NITE] ON' : '[NITE] OFF',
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
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted || _hovered) return;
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
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (_lastVolume != null && (next - _lastVolume!).abs() > 0.004) {
        final muted = ref.read(widget.services.muted);
        _show(
          _OsdPayload(
            kind: _OsdKind.volume,
            icon: muted
                ? KitIcons.speakerSlashFill
                : (next < 0.34 ? KitIcons.volumeDown : KitIcons.volumeUp),
            label: muted ? '[MUTE]' : '[VOL]',
            value: next,
            muted: muted,
          ),
        );
      }
      _lastVolume = next;
    });

    ref.listen<bool>(widget.services.muted, (prev, next) {
      if (_lastMuted != null && next != _lastMuted && _pastStartup) {
        final volume = ref.read(widget.services.volume);
        _show(
          _OsdPayload(
            kind: _OsdKind.volume,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.volumeUp,
            label: next ? '[MUTE]' : '[VOL]',
            value: volume,
            muted: next,
          ),
        );
      }
      _lastMuted = next;
    });

    ref.listen<double?>(
      displayBrightnessProvider.select(
        (s) => s.levels[_monitorId],
      ),
      (prev, next) {
        final changed = _brightnessGate.feed(
          next,
          DateTime.now(),
          from: prev,
        );
        if (changed && next != null) {
          _show(
            _OsdPayload(
              kind: _OsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: '[BRIT]',
              value: next,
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
              label: next ? '[DND] ON' : '[DND] OFF',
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
            icon: KitIcons.boltFill,
            label: next ? '[CAFF] ON' : '[CAFF] OFF',
          ),
        );
      }
      _lastCaffeine = next;
    });

    return ValueListenableBuilder<_OsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(
              bottom: OmarchyMetrics.osdBottomMargin,
            ),
            child: ShellInputRegion(
              debugLabel: 'omarchy.osd.bar',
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
                        payload.kind == _OsdKind.volume) {
                      _applyVolume(
                        (payload.value ?? 0) +
                            (signal.scrollDelta.dy < 0 ? 0.05 : -0.05),
                      );
                    }
                  },
                  child: _OsdBar(payload: payload, onApply: _applyVolume),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OsdBar extends StatelessWidget {
  const _OsdBar({required this.payload, required this.onApply});

  final _OsdPayload payload;
  final ValueChanged<double> onApply;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final value = payload.value;
    final fill = payload.muted ? c.red : c.accent;
    return Semantics(
      label: '${payload.label} ${value == null ? '' : '${(value * 100).round()}%'}',
      child: Container(
        padding: const EdgeInsets.all(OmarchyMetrics.osdPadding),
        decoration: BoxDecoration(
          color: c.background,
          border: Border.all(
            color: c.accent.withValues(alpha: 0.85),
            width: OmarchyMetrics.popupBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            KitGlyph(
              payload.icon,
              size: 15,
              color: payload.muted ? c.red : c.accent,
            ),
            const SizedBox(width: OmarchyMetrics.osdGap),
            if (value == null)
              Text(
                payload.label,
                style: c.textStyle(
                  size: OmarchyMetrics.fontBody,
                  weight: FontWeight.w700,
                  color: c.text,
                  letterSpacing: 0.5,
                ),
              )
            else ...<Widget>[
              SizedBox(
                width: OmarchyMetrics.osdBarWidth,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) =>
                      onApply(d.localPosition.dx / OmarchyMetrics.osdBarWidth),
                  child: _OsdBlocks(
                    value: payload.muted ? 0 : value,
                    color: fill,
                    track: c.outline,
                  ),
                ),
              ),
              const SizedBox(width: OmarchyMetrics.osdGap),
              SizedBox(
                width: 44,
                child: Text(
                  payload.muted ? 'MUTE' : '${(value * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontBody,
                    weight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `████░░` block bar matching the SwayOSD readout shape.
class _OsdBlocks extends StatelessWidget {
  const _OsdBlocks({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return SizedBox(
      height: 10,
      child: Stack(
        children: <Widget>[
          Container(color: track),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: v),
            duration: OmarchyMetrics.fast,
            curve: OmarchyMetrics.easeOut,
            builder: (_, animV, _) => FractionallySizedBox(
              widthFactor: animV,
              alignment: Alignment.centerLeft,
              child: Container(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
