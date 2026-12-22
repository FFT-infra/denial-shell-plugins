/// 1:1 Windows 11 24H2 Fluent 2 hardware OSD flyout (`atomId: 'fluent.osd'`,
/// slot `primaryOsd`).
///
/// Matches the bottom-center Acrylic hardware flyout positioned just above the
/// 48px Windows 11 taskbar:
/// - 8px WinUI 3 `OverlayCornerRadius` rounded card with 1px hairline border
/// - Speaker / brightness / microphone / Focus / Airplane / Power mode glyph
/// - Thin 4px Fluent track with accent fill (`#60CDFF` dark / `#0067C0` light)
///   and crisp tabular numeric readout
/// - Leak-free `aboveWindows` passthrough: tight [ShellInputRegion] ONLY while
///   visible, wheel-to-adjust on volume, and a 2-second cold-boot guard so
///   startup/preset-switch provider bursts never flash an unwanted flyout.
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        airplaneModeProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        displayBrightnessProvider,
        displaySoftwareDimmingProvider,
        microphonesProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _FluentOsdKind { volume, brightness, status }

class _FluentOsdPayload {
  const _FluentOsdPayload({
    required this.kind,
    required this.icon,
    required this.label,
    this.value,
    this.muted = false,
  });

  final _FluentOsdKind kind;
  final IconData icon;
  final String label;
  final double? value;
  final bool muted;
}

/// Windows 11 24H2 bottom-center Fluent 2 hardware OSD host.
class FluentOsdHost extends ConsumerStatefulWidget {
  const FluentOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<FluentOsdHost> createState() => _FluentOsdHostState();
}

class _FluentOsdHostState extends ConsumerState<FluentOsdHost> {
  final ValueNotifier<_FluentOsdPayload?> _payload =
      ValueNotifier<_FluentOsdPayload?>(null);
  Timer? _hideTimer;
  bool _hovered = false;
  bool _zh = false;

  final DateTime _born = DateTime.now();
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  double? _lastVolume;
  bool? _lastMuted;
  bool? _lastMicMuted;
  bool? _lastDnd;
  bool? _lastAirplane;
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
    _lastAirplane = ref.read(airplaneModeProvider).enabled;
    _lastPowerProfile = ref.read(desktopPowerModesProvider).systemProfile;
    final initialBrightness =
        ref.read(displayBrightnessProvider).levels[_monitorId] ??
        ref.read(displaySoftwareDimmingProvider).levels[_monitorId];
    _brightnessGate.feed(initialBrightness, _born);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hideTimer = null;
    _payload.dispose();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_hovered) return;
    _hideTimer = Timer(const Duration(milliseconds: 2000), _close);
  }

  void _close() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!mounted) return;
    _payload.value = null;
  }

  void _show(_FluentOsdPayload next) {
    if (!mounted) return;
    _payload.value = next;
    _scheduleHide();
  }

  void _onBrightness(double? next) {
    final now = DateTime.now();
    if (!_brightnessGate.feed(next, now) || next == null || !_pastStartup) {
      return;
    }
    _show(
      _FluentOsdPayload(
        kind: _FluentOsdKind.brightness,
        icon: KitIcons.sunMax,
        label: '${(next * 100).round()}',
        value: next,
      ),
    );
  }

  void _registerListeners() {
    ref.listen<double>(widget.services.volume, (_, next) {
      final prev = _lastVolume;
      _lastVolume = next;
      if (prev == null || (next - prev).abs() < 0.004 || !_pastStartup) return;
      final muted = ref.read(widget.services.muted);
      _show(
        _FluentOsdPayload(
          kind: _FluentOsdKind.volume,
          icon: muted || next <= 0.001
              ? KitIcons.speakerSlashFill
              : next < 0.34
              ? KitIcons.volumeDown
              : KitIcons.volumeUp,
          label: muted ? '0' : '${(next * 100).round()}',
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
        _FluentOsdPayload(
          kind: _FluentOsdKind.volume,
          icon: next ? KitIcons.speakerSlashFill : KitIcons.volumeUp,
          label: next ? '0' : '${(vol * 100).round()}',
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
          _FluentOsdPayload(
            kind: _FluentOsdKind.status,
            icon: next ? KitIcons.speakerSlashFill : KitIcons.speaker1Fill,
            label: next
                ? (_zh ? '麦克风已静音' : 'Mic muted')
                : (_zh ? '麦克风已开启' : 'Mic active'),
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
          _FluentOsdPayload(
            kind: _FluentOsdKind.status,
            icon: next ? KitIcons.bellSlash : KitIcons.bell,
            label: next
                ? (_zh ? '勿扰模式已开启' : 'Do not disturb')
                : (_zh ? '通知已开启' : 'Notifications on'),
          ),
        );
      },
    );

    ref.listen<bool>(
      airplaneModeProvider.select((s) => s.enabled),
      (_, next) {
        final prev = _lastAirplane;
        _lastAirplane = next;
        if (prev == null || prev == next || !_pastStartup) return;
        _show(
          _FluentOsdPayload(
            kind: _FluentOsdKind.status,
            icon: KitIcons.airplane,
            label: next
                ? (_zh ? '飞行模式已开启' : 'Airplane mode on')
                : (_zh ? '飞行模式已关闭' : 'Airplane mode off'),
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
          'performance' => _zh ? '最佳性能' : 'Best performance',
          'power-saver' => _zh ? '最佳能效' : 'Best power efficiency',
          _ => _zh ? '平衡' : 'Balanced',
        };
        _show(
          _FluentOsdPayload(
            kind: _FluentOsdKind.status,
            icon: KitIcons.boltFill,
            label: label,
          ),
        );
      },
    );
  }

  void _onScroll(_FluentOsdPayload payload, PointerScrollEvent event) {
    if (payload.kind != _FluentOsdKind.volume) return;
    final cur = ref.read(widget.services.volume);
    final next = (cur + (event.scrollDelta.dy < 0 ? 0.04 : -0.04)).clamp(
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
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final bg = dark
        ? const Color(0xF0242424)
        : const Color(0xF2F7F7F7);
    final border = dark
        ? const Color(0xFF3E3E3E)
        : const Color(0xFFD6D6D6);
    final text = dark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A);
    final mutedText = dark ? const Color(0xFFA0A0A0) : const Color(0xFF666666);
    final track = dark ? const Color(0xFF4A4A4A) : const Color(0xFFD2D2D2);
    final accent = dark ? const Color(0xFF60CDFF) : const Color(0xFF0067C0);

    return ValueListenableBuilder<_FluentOsdPayload?>(
      valueListenable: _payload,
      builder: (context, payload, _) {
        if (payload == null) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 62),
            child: ShellInputRegion(
              debugLabel: 'windows.osd.flyout',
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
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: border, width: 1),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: dark
                                ? const Color(0x66000000)
                                : const Color(0x28000000),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            BarGlyph(
                              payload.icon,
                              size: 18,
                              color: payload.muted ? mutedText : text,
                            ),
                            const SizedBox(width: 14),
                            if (payload.value != null) ...<Widget>[
                              SizedBox(
                                width: 128,
                                height: 4,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: <Widget>[
                                      ColoredBox(color: track),
                                      FractionallySizedBox(
                                        alignment: Alignment.centerLeft,
                                        widthFactor: payload.value!.clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        child: ColoredBox(
                                          color: payload.muted
                                              ? mutedText
                                              : accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 28,
                                child: Text(
                                  payload.label,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: text,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ] else
                              Text(
                                payload.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: text,
                                  decoration: TextDecoration.none,
                                ),
                              ),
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
