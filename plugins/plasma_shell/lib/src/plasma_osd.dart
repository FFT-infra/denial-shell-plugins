import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        desktopNotificationsProvider,
        displayLayoutProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/shell_pack_helpers.dart'
    show
        audioLevelStateProvider,
        watchEffectiveDisplayBrightness;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_theme.dart';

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

/// 1:1 KDE Plasma 6 Breeze bottom-center OSD (`atomId: 'plasma.osd'`, slot
/// `primaryOsd`).
///
/// Mirrors upstream `plasma-workspace/shell/qml/Osd.qml` and `OsdItem.qml`:
/// a rounded Breeze card with a crisp 1px rim, a leading applet icon, the
/// label, a thin `#3daee9` progress bar, and the percentage, timed at the
/// upstream 1800 ms.
///
/// Renders directly inside the `aboveWindows` layer with a tight per-card
/// [ShellInputRegion] and a two second cold-boot guard. It never mounts a
/// [ShellPopupHost], so the desktop, panel, and flyouts stay clickable and an
/// unmounted host cannot leave an invisible full-screen barrier behind.
class PlasmaOsdHost extends ConsumerStatefulWidget {
  const PlasmaOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<PlasmaOsdHost> createState() => _PlasmaOsdHostState();
}

class _PlasmaOsdHostState extends ConsumerState<PlasmaOsdHost> {
  final ValueNotifier<_OsdPayload?> _payload =
      ValueNotifier<_OsdPayload?>(null);
  Timer? _hideTimer;
  bool _hovered = false;
  bool _zh = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(
    born: _born,
    startup: PlasmaMetrics.osdStartupGuard,
  );
  double? _lastVolume;
  double? _lastBrightness;
  bool? _lastMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastNightLight;

  bool get _pastStartup =>
      DateTime.now().difference(_born) >= PlasmaMetrics.osdStartupGuard;

  static DisplayOutput? _outputFor(
    List<DisplayOutput> outputs,
    int monitorId,
  ) {
    for (final output in outputs) {
      if (output.monitorId == monitorId) return output;
    }
    return null;
  }

  void _onBrightness(double? level) {
    if (level == _lastBrightness) return;
    _lastBrightness = level;
    if (level == null) {
      _brightnessGate.feed(null, DateTime.now());
      return;
    }
    // ValueNotifier payloads must never change mid-build, so the gate and the
    // OSD card are only fed once the current frame has settled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final changed = _brightnessGate.feed(level, DateTime.now());
      if (changed && _pastStartup) {
        _show(
          _OsdPayload(
            kind: _OsdKind.brightness,
            icon: KitIcons.sunMaxFill,
            label: _zh ? '亮度' : 'Brightness',
            value: level,
          ),
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _lastVolume = ref.read(widget.services.volume);
    _lastMuted = ref.read(audioLevelStateProvider).value?.muted;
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
          icon: next ? KitIcons.moonFill : KitIcons.moon,
          label: next
              ? (_zh ? '夜间颜色已开启' : 'Night Color On')
              : (_zh ? '夜间颜色已关闭' : 'Night Color Off'),
        ),
      );
    }
    _lastNightLight = next;
  }

  @override
  void dispose() {
    NightLight.enabled.removeListener(_onNightLightChanged);
    _hideTimer?.cancel();
    _hideTimer = null;
    _payload.dispose();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(PlasmaMetrics.osdTimeout, () {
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
    _zh = kitIsChinese(context);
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

    ref.listen<bool?>(
      audioLevelStateProvider.select((s) => s.value?.muted),
      (prev, next) {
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

    final outputs =
        ref.watch(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[];
    final output = _outputFor(outputs, widget.environment.output.monitorId);
    _onBrightness(watchEffectiveDisplayBrightness(ref, output).level);
    return ValueListenableBuilder<_OsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: PlasmaMetrics.osdBottom),
            child: ShellInputRegion(
              debugLabel: 'plasma.osd.card',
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
                  child: _OsdCard(payload: payload),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OsdCard extends StatelessWidget {
  const _OsdCard({required this.payload});

  final _OsdPayload payload;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final value = payload.value;
    final label = payload.kind == _OsdKind.status
        ? payload.label
        : payload.muted
        ? (zh ? '已静音' : 'Muted')
        : payload.label;
    return Container(
      width: PlasmaMetrics.osdWidth,
      height: PlasmaMetrics.osdHeight,
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        border: Border.all(color: c.cardBorder, width: 1),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(
              alpha: c.isDark ? 0.38 : 0.18,
            ),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: payload.muted ? c.danger.withValues(alpha: 0.18) : c.accentSoft,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: payload.muted
                    ? c.danger.withValues(alpha: 0.45)
                    : c.accent.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: BarGlyph(
              payload.icon,
              size: 17,
              color: payload.muted ? c.danger : c.accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: c.textStyle(
                          size: 12.5,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (value != null)
                      Text(
                        '${(value.clamp(0.0, 1.0) * 100).round()}%',
                        style: c.textStyle(
                          size: 12,
                          weight: FontWeight.w600,
                          color: c.accent,
                        ),
                      ),
                  ],
                ),
                if (value != null) ...<Widget>[
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: PlasmaMetrics.sliderTrackHeight,
                      child: Stack(
                        children: <Widget>[
                          Container(
                            color: c.outline.withValues(alpha: 0.55),
                          ),
                          FractionallySizedBox(
                            widthFactor: value.clamp(0.0, 1.0),
                            child: Container(
                              color: payload.muted ? c.danger : c.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
