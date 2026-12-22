import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        displayBrightnessProvider,
        displaySoftwareDimmingProvider,
        microphonesProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_common.dart' show cosmicPercent;
import 'cosmic_theme.dart';

enum _CosmicOsdKind { volume, brightness, status }

class _CosmicOsdPayload {
  const _CosmicOsdPayload({
    required this.kind,
    required this.icon,
    required this.label,
    this.value,
    this.muted = false,
  });

  final _CosmicOsdKind kind;
  final IconData icon;
  final String label;
  final double? value;
  final bool muted;
}

/// 1:1 COSMIC OSD host (`cosmic.applet-osd`): a bottom-center rounded pill with
/// a teal accent fill that reports volume, brightness, mute, DND, caffeine,
/// night light, and power-profile changes.
///
/// Renders inside `ShellLayerHost` (`aboveWindows`) with a tight
/// [ShellInputRegion] around the pill itself and never a popup barrier host,
/// so the desktop and panels stay fully clickable and unmounting the host can
/// never leak an invisible full-screen barrier. A two second cold-boot guard
/// suppresses the initial state burst on login.
class CosmicOsdHost extends ConsumerStatefulWidget {
  const CosmicOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<CosmicOsdHost> createState() => _CosmicOsdHostState();
}

class _CosmicOsdHostState extends ConsumerState<CosmicOsdHost> {
  final ValueNotifier<_CosmicOsdPayload?> _payload =
      ValueNotifier<_CosmicOsdPayload?>(null);
  Timer? _hideTimer;
  bool _hovered = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  double? _lastVolume;
  double? _lastMicLevel;
  bool _zh = false;
  bool? _lastMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastNightLight;
  bool? _lastMicMuted;
  String? _lastPowerProfile;

  int get _monitorId => widget.environment.output.monitorId;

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
    _lastMicMuted = ref.read(microphonesProvider)?.muted;
    _lastMicLevel = ref.read(microphonesProvider)?.level;
    _lastPowerProfile = ref.read(desktopPowerModesProvider).systemProfile;
    NightLight.enabled.addListener(_onNightLightChanged);
    final initialBrightness =
        ref.read(displayBrightnessProvider).levels[_monitorId] ??
        ref.read(displaySoftwareDimmingProvider).levels[_monitorId];
    _brightnessGate.feed(initialBrightness, _born);
  }

  @override
  void dispose() {
    NightLight.enabled.removeListener(_onNightLightChanged);
    _hideTimer?.cancel();
    _hideTimer = null;
    _payload.dispose();
    super.dispose();
  }

  void _onNightLightChanged() {
    final enabled = NightLight.enabled.value;
    if (_lastNightLight != null && enabled != _lastNightLight && _pastStartup) {
      _show(
        _CosmicOsdPayload(
          kind: _CosmicOsdKind.status,
          icon: KitIcons.moonFill,
          label: enabled
              ? (_zh ? '夜览已开启' : 'Night Light On')
              : (_zh ? '夜览已关闭' : 'Night Light Off'),
        ),
      );
    }
    _lastNightLight = enabled;
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_hovered) return;
    _hideTimer = Timer(const Duration(milliseconds: 2200), _close);
  }

  void _close() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!mounted) return;
    _payload.value = null;
  }

  void _show(_CosmicOsdPayload next) {
    if (!mounted) return;
    _payload.value = next;
    _scheduleHide();
  }

  void _registerListeners() {
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (_lastVolume != null && (next - _lastVolume!).abs() > 0.004) {
        final muted = ref.read(widget.services.muted) || next <= 0.001;
        _show(
          _CosmicOsdPayload(
            kind: _CosmicOsdKind.volume,
            icon: muted
                ? KitIcons.speakerSlashFill
                : (next < 0.5 ? KitIcons.volumeDown : KitIcons.volumeUp),
            label: muted
                ? (_zh ? '已静音' : 'Muted')
                : (_zh ? '音量' : 'Volume'),
            value: next.clamp(0.0, 1.0),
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
          _CosmicOsdPayload(
            kind: _CosmicOsdKind.volume,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.volumeUp,
            label: next ? (_zh ? '已静音' : 'Muted') : (_zh ? '音量' : 'Volume'),
            value: volume.clamp(0.0, 1.0),
            muted: next,
          ),
        );
      }
      _lastMuted = next;
    });

    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (s) => (
          level: s.levels[_monitorId],
          loading: s.loading.contains(_monitorId),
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
            _CosmicOsdPayload(
              kind: _CosmicOsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: _zh ? '亮度' : 'Brightness',
              value: next.level!.clamp(0.0, 1.0),
            ),
          );
        }
      },
    );

    ref.listen<double?>(
      displaySoftwareDimmingProvider.select((s) => s.levels[_monitorId]),
      (prev, next) {
        if (ref.read(displayBrightnessProvider).levels[_monitorId] != null) {
          return;
        }
        final changed = _brightnessGate.feed(next, DateTime.now(), from: prev);
        if (changed && next != null) {
          _show(
            _CosmicOsdPayload(
              kind: _CosmicOsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: _zh ? '亮度' : 'Brightness',
              value: next.clamp(0.0, 1.0),
            ),
          );
        }
      },
    );

    ref.listen<bool>(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
      (prev, next) {
        if (_lastDnd != null && next != _lastDnd) {
          _show(
            _CosmicOsdPayload(
              kind: _CosmicOsdKind.status,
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
      if (_lastCaffeine != null && next != _lastCaffeine) {
        _show(
          _CosmicOsdPayload(
            kind: _CosmicOsdKind.status,
            icon: KitIcons.boltFill,
            label: next
                ? (_zh ? '保持唤醒已开启' : 'Keep Awake On')
                : (_zh ? '保持唤醒已关闭' : 'Keep Awake Off'),
          ),
        );
      }
      _lastCaffeine = next;
    });

    ref.listen<bool?>(microphonesProvider.select((s) => s?.muted), (prev, next) {
      if (next != null &&
          _lastMicMuted != null &&
          next != _lastMicMuted &&
          _pastStartup) {
        _show(
          _CosmicOsdPayload(
            kind: _CosmicOsdKind.status,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.speaker1Fill,
            label: next
                ? (_zh ? '麦克风已静音' : 'Mic Muted')
                : (_zh ? '麦克风已开启' : 'Mic Active'),
          ),
        );
      }
      if (next != null) _lastMicMuted = next;
    });

    ref.listen<double?>(
      microphonesProvider.select((s) => s?.level),
      (prev, next) {
        if (next != null &&
            _lastMicLevel != null &&
            _pastStartup &&
            (next - _lastMicLevel!).abs() > 0.015) {
          final muted = ref.read(microphonesProvider)?.muted ?? false;
          _show(
            _CosmicOsdPayload(
              kind: _CosmicOsdKind.status,
              icon: muted ? KitIcons.speakerSlashFill : KitIcons.speaker1Fill,
              label:
                  '${_zh ? '麦克风' : 'Mic'} ${(next.clamp(0.0, 1.0) * 100).round()}%',
              muted: muted,
            ),
          );
        }
        if (next != null) _lastMicLevel = next;
      },
    );

    ref.listen<String?>(
      desktopPowerModesProvider.select((s) => s.systemProfile),
      (prev, next) {
        if (next != null &&
            _lastPowerProfile != null &&
            next != _lastPowerProfile &&
            _pastStartup) {
          _show(
            _CosmicOsdPayload(
              kind: _CosmicOsdKind.status,
              icon: KitIcons.boltFill,
              label: switch (next) {
                PowerProfile.powerSave => _zh ? '节能模式' : 'Power Saver',
                PowerProfile.performance => _zh ? '性能模式' : 'Performance',
                _ => _zh ? '平衡模式' : 'Balanced',
              },
            ),
          );
        }
        if (next != null) _lastPowerProfile = next;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _zh = kitIsChinese(context);
    _registerListeners();

    return ValueListenableBuilder<_CosmicOsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return _CosmicOsdPill(
          payload: payload,
          services: widget.services,
          output: widget.environment.output,
          onHoverChanged: (hover) {
            _hovered = hover;
            if (hover) {
              _hideTimer?.cancel();
            } else {
              _scheduleHide();
            }
          },
          onInteraction: _scheduleHide,
        );
      },
    );
  }
}

class _CosmicOsdPill extends ConsumerStatefulWidget {
  const _CosmicOsdPill({
    required this.payload,
    required this.services,
    required this.output,
    required this.onHoverChanged,
    required this.onInteraction,
  });

  final _CosmicOsdPayload payload;
  final ShellServices services;
  final DisplayOutput output;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onInteraction;

  @override
  ConsumerState<_CosmicOsdPill> createState() => _CosmicOsdPillState();
}

class _CosmicOsdPillState extends ConsumerState<_CosmicOsdPill> {
  void _commit(double next) {
    final value = next.clamp(0.0, 1.0);
    if (widget.payload.kind == _CosmicOsdKind.volume) {
      widget.services.commitVolume(value);
    } else if (widget.payload.kind == _CosmicOsdKind.brightness) {
      ref
          .read(displayBrightnessProvider.notifier)
          .commitLevel(widget.output, value);
    }
    widget.onInteraction();
  }

  @override
  Widget build(BuildContext context) {
    final c = CosmicColors.of(context);
    final payload = widget.payload;
    final value = payload.value;
    final muted = payload.muted;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 64),
        child: ShellInputRegion(
          debugLabel: 'cosmic.osd',
          child: MouseRegion(
            onEnter: (_) => widget.onHoverChanged(true),
            onExit: (_) => widget.onHoverChanged(false),
            child: Listener(
              onPointerSignal: (signal) {
                if (value == null || signal is! PointerScrollEvent) return;
                if (signal.scrollDelta.dy == 0) return;
                _commit(value + (signal.scrollDelta.dy < 0 ? 0.05 : -0.05));
              },
              child: Container(
                width: value != null ? 300 : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: CosmicMetrics.spaceM,
                  vertical: CosmicMetrics.spaceS,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: c.hairline),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: const Color(0x66000000),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: muted ? c.danger : c.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: BarGlyph(
                          payload.icon,
                          size: CosmicMetrics.appletIconSize,
                          color: c.onAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: CosmicMetrics.spaceM),
                    if (value != null) ...<Widget>[
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) =>
                                _commit(d.localPosition.dx / box.maxWidth),
                            onHorizontalDragUpdate: (d) =>
                                _commit(d.localPosition.dx / box.maxWidth),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Container(
                                height: 6,
                                decoration: BoxDecoration(
                                  color: c.outline.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: muted
                                      ? 0.0
                                      : value.clamp(0.0, 1.0),
                                  child: ColoredBox(
                                    color: muted ? c.danger : c.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: CosmicMetrics.spaceS),
                      SizedBox(
                        width: 38,
                        child: Text(
                          cosmicPercent(muted ? 0.0 : value),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: CosmicMetrics.fontSize,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ] else
                      Flexible(
                        child: Text(
                          payload.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: CosmicMetrics.fontTitle - 0.5,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
