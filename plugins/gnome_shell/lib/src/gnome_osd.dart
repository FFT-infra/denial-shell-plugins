import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        displayBrightnessProvider,
        displaySoftwareDimmingProvider,
        microphonesProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_theme.dart';

enum _GnomeOsdKind { volume, brightness, status }

class _GnomeOsdPayload {
  const _GnomeOsdPayload({
    required this.kind,
    required this.icon,
    required this.label,
    this.value,
    this.muted = false,
  });

  final _GnomeOsdKind kind;
  final IconData icon;
  final String label;
  final double? value;
  final bool muted;
}

/// 1:1 GNOME 46/47/48 Adwaita bottom-center OSD pill (`_osd.scss`):
/// - Renders directly in `ShellLayerHost` (`aboveWindows`, `clickThrough: true`)
///   with a tight [ShellInputRegion] around the visible pill only (NEVER uses
///   `ShellPopupHost` so unmounting can never leak a full-screen click barrier)
/// - 2-second cold-boot guard suppresses initial provider bursts on startup or
///   preset switch
class GnomeOsdHost extends ConsumerStatefulWidget {
  const GnomeOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<GnomeOsdHost> createState() => _GnomeOsdHostState();
}

class _GnomeOsdHostState extends ConsumerState<GnomeOsdHost> {
  final ValueNotifier<_GnomeOsdPayload?> _payload =
      ValueNotifier<_GnomeOsdPayload?>(null);
  Timer? _hideTimer;
  bool _hovered = false;
  bool _zh = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  double? _lastVolume;
  bool? _lastMuted;
  bool? _lastMicMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastNightLight;
  String? _lastPowerProfile;

  int get _monitorId => widget.environment.output.monitorId;

  bool get _pastStartup =>
      DateTime.now().difference(_born) >= const Duration(seconds: 2);

  @override
  void initState() {
    super.initState();
    _lastVolume = ref.read(widget.services.volume);
    _lastMuted = ref.read(widget.services.muted);
    _lastMicMuted = ref.read(microphonesProvider)?.muted;
    _lastDnd = ref.read(desktopNotificationsProvider).doNotDisturb;
    _lastCaffeine = ref.read(caffeineProvider).active;
    _lastNightLight = NightLight.enabled.value;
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
        _GnomeOsdPayload(
          kind: _GnomeOsdKind.status,
          icon: KitIcons.moonFill,
          label: enabled
              ? (_zh ? '夜灯已开启' : 'Night Light On')
              : (_zh ? '夜灯已关闭' : 'Night Light Off'),
        ),
      );
    }
    _lastNightLight = enabled;
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_hovered) return;
    _hideTimer = Timer(const Duration(milliseconds: 1900), _close);
  }

  void _close() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!mounted) return;
    _payload.value = null;
  }

  void _show(_GnomeOsdPayload next) {
    if (!mounted) return;
    _payload.value = next;
    _scheduleHide();
  }

  void _registerListeners() {
    ref.listen<double>(widget.services.volume, (_, next) {
      final prev = _lastVolume;
      _lastVolume = next;
      if (prev == null || (next - prev).abs() < 0.004 || !_pastStartup) return;
      final muted = ref.read(widget.services.muted);
      _show(
        _GnomeOsdPayload(
          kind: _GnomeOsdKind.volume,
          icon: muted || next <= 0.001
              ? KitIcons.speakerSlashFill
              : next < 0.34
              ? KitIcons.volumeDown
              : KitIcons.volumeUp,
          label: muted
              ? (_zh ? '已静音' : 'Muted')
              : '${(next * 100).round()}%',
          value: muted ? 0.0 : next,
          muted: muted,
        ),
      );
    });

    ref.listen<bool>(widget.services.muted, (_, next) {
      final prev = _lastMuted;
      _lastMuted = next;
      if (prev == null || prev == next || !_pastStartup) return;
      final vol = ref.read(widget.services.volume);
      _show(
        _GnomeOsdPayload(
          kind: _GnomeOsdKind.volume,
          icon: next ? KitIcons.speakerSlashFill : KitIcons.volumeUp,
          label: next
              ? (_zh ? '已静音' : 'Muted')
              : '${(vol * 100).round()}%',
          value: next ? 0.0 : vol,
          muted: next,
        ),
      );
    });

    ref.listen<double?>(
      displayBrightnessProvider.select((s) => s.levels[_monitorId]),
      (_, next) => _onBrightness(next),
    );
    ref.listen<double?>(
      displaySoftwareDimmingProvider.select((s) => s.levels[_monitorId]),
      (_, next) => _onBrightness(next),
    );

    ref.listen<bool?>(
      microphonesProvider.select((s) => s?.muted),
      (_, next) {
        final prev = _lastMicMuted;
        _lastMicMuted = next;
        if (prev == null || next == null || prev == next || !_pastStartup) {
          return;
        }
        _show(
          _GnomeOsdPayload(
            kind: _GnomeOsdKind.status,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.speaker1Fill,
            label: next
                ? (_zh ? '麦克风已静音' : 'Microphone Muted')
                : (_zh ? '麦克风已开启' : 'Microphone Active'),
          ),
        );
      },
    );

    ref.listen<bool>(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
      (_, next) {
        final prev = _lastDnd;
        _lastDnd = next;
        if (prev == null || prev == next || !_pastStartup) return;
        _show(
          _GnomeOsdPayload(
            kind: _GnomeOsdKind.status,
            icon: next ? KitIcons.bellSlash : KitIcons.bell,
            label: next
                ? (_zh ? '勿扰模式' : 'Do Not Disturb')
                : (_zh ? '通知已开启' : 'Notifications On'),
          ),
        );
      },
    );

    ref.listen<bool>(
      caffeineProvider.select((s) => s.active),
      (_, next) {
        final prev = _lastCaffeine;
        _lastCaffeine = next;
        if (prev == null || prev == next || !_pastStartup) return;
        _show(
          _GnomeOsdPayload(
            kind: _GnomeOsdKind.status,
            icon: KitIcons.boltFill,
            label: next
                ? (_zh ? '保持唤醒已开启' : 'Keep Awake On')
                : (_zh ? '保持唤醒已关闭' : 'Keep Awake Off'),
          ),
        );
      },
    );

    ref.listen<String?>(
      desktopPowerModesProvider.select((s) => s.systemProfile),
      (_, next) {
        final prev = _lastPowerProfile;
        _lastPowerProfile = next;
        if (prev == null || next == null || prev == next || !_pastStartup) {
          return;
        }
        final label = switch (next) {
          'performance' => _zh ? '性能模式' : 'Performance Mode',
          'power-saver' => _zh ? '节能模式' : 'Power Saver',
          _ => _zh ? '平衡模式' : 'Balanced Mode',
        };
        _show(
          _GnomeOsdPayload(
            kind: _GnomeOsdKind.status,
            icon: KitIcons.boltFill,
            label: label,
          ),
        );
      },
    );
  }

  void _onBrightness(double? next) {
    final now = DateTime.now();
    if (!_brightnessGate.feed(next, now) || next == null || !_pastStartup) {
      return;
    }
    _show(
      _GnomeOsdPayload(
        kind: _GnomeOsdKind.brightness,
        icon: KitIcons.sunMax,
        label: '${(next * 100).round()}%',
        value: next,
      ),
    );
  }

  void _onScroll(_GnomeOsdPayload payload, PointerScrollEvent event) {
    if (payload.kind != _GnomeOsdKind.volume) return;
    final cur = ref.read(widget.services.volume);
    final next = (cur + (event.scrollDelta.dy < 0 ? 0.05 : -0.05)).clamp(
      0.0,
      1.0,
    );
    widget.services
      ..beginVolumeInteraction()
      ..setVolume(next)
      ..commitVolume(next);
  }

  @override
  Widget build(BuildContext context) {
    _zh = kitIsChinese(context);
    _registerListeners();
    final c = GnomeColors.of(context);

    return ValueListenableBuilder<_GnomeOsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 84),
            child: ShellInputRegion(
              debugLabel: 'gnome.osd.pill',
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
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) _onScroll(payload, e);
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.popoverBg.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(
                          GnomeMetrics.pillRadius,
                        ),
                        border: Border.all(color: c.popoverBorder, width: 1.0),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x55000000),
                            blurRadius: 20,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            BarGlyph(
                              payload.icon,
                              size: 20,
                              color: payload.muted ? c.faint : c.text,
                            ),
                            const SizedBox(width: 14),
                            if (payload.value != null)
                              SizedBox(
                                width: 164,
                                height: GnomeMetrics.osdLevelHeight,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    GnomeMetrics.pillRadius,
                                  ),
                                  child: Stack(
                                    children: <Widget>[
                                      ColoredBox(
                                        color: c.sliderTrack,
                                        child: const SizedBox.expand(),
                                      ),
                                      FractionallySizedBox(
                                        widthFactor: payload.value!.clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        child: ColoredBox(
                                          color: payload.muted
                                              ? c.faint
                                              : c.accent,
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Text(
                                payload.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.text,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            if (payload.value != null) ...<Widget>[
                              const SizedBox(width: 12),
                              Text(
                                payload.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.subtext,
                                  decoration: TextDecoration.none,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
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
