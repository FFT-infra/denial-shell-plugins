import 'dart:async';

import 'package:denial_design/kit_glyphs.dart'
    show
        AnimatedVolumeGlyph,
        ControlCentreMorphIcon,
        ControlCentreVisual;
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart' show AudioLevelState;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_hud.dart' show BarHudHost, BarHudKind, BarHudSnapshot;
import 'bar_settings.dart';
import 'bar_status_cell.dart';
import 'bar_tokens.dart';
import 'island/island_engine.dart' show IslandLevelGate;
import 'l10n.dart';
import 'panels/popovers.dart' show audioLevelStateProvider, outputDeviceIcon;

enum _CcMorphMode { none, volume, brightness }

/// Windows 11 unified Quick Settings system-tray pill: groups Wi-Fi, Volume,
/// and Battery icons in one hoverable trigger whose primary tap opens Quick
/// Settings while secondary-clicking individual icons opens their popovers.
class Win11QuickSettingsCluster extends StatelessWidget {
  const Win11QuickSettingsCluster({
    required this.ink,
    required this.open,
    required this.tooltip,
    required this.onPrimaryTap,
    required this.items,
    this.anchorKey,
    super.key,
  });

  final GlobalKey? anchorKey;
  final Color ink;
  final bool open;
  final String tooltip;
  final VoidCallback onPrimaryTap;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return BarButton(
      key: anchorKey,
      ink: ink,
      open: open,
      tooltip: tooltip,
      onTap: onPrimaryTap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Control Centre menu bar slot that smoothly morphs into the live Sound glyph
/// during volume adjustments (when Sound is `Show When Active`) and into the
/// live Display glyph during brightness adjustments (when the Dynamic Island is
/// off), matching macOS Tahoe with zero icon shift.
class BarControlCentreSlot extends ConsumerStatefulWidget {
  const BarControlCentreSlot({
    required this.services,
    required this.settings,
    required this.monitorId,
    required this.ink,
    required this.width,
    required this.controlCenterKey,
    required this.controlCenterOpen,
    required this.controlCenterSecondaryOpen,
    required this.volumeOpen,
    required this.volumeSecondaryOpen,
    required this.morphVolume,
    required this.morphBrightness,
    required this.onControlCenter,
    required this.onControlCenterSecondaryTapAt,
    required this.onVolume,
    required this.onVolumeSecondaryTapAt,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final int? monitorId;
  final Color ink;
  final double width;
  final GlobalKey? controlCenterKey;
  final bool controlCenterOpen;
  final bool controlCenterSecondaryOpen;
  final bool volumeOpen;
  final bool volumeSecondaryOpen;
  final bool morphVolume;
  final bool morphBrightness;
  final VoidCallback onControlCenter;
  final ValueChanged<Offset> onControlCenterSecondaryTapAt;
  final VoidCallback onVolume;
  final ValueChanged<Offset> onVolumeSecondaryTapAt;

  @override
  ConsumerState<BarControlCentreSlot> createState() =>
      _BarControlCentreSlotState();
}

class _BarControlCentreSlotState extends ConsumerState<BarControlCentreSlot> {
  final DateTime _born = DateTime.now();
  late final IslandLevelGate _volumeGate = IslandLevelGate(
    born: _born,
    startup: const Duration(seconds: 2),
  );
  late final IslandLevelGate _brightnessGate = IslandLevelGate(
    born: _born,
    startup: const Duration(seconds: 2),
  );
  bool? _lastAudioMuted;
  _CcMorphMode _morph = _CcMorphMode.none;
  Timer? _pulseTimer;
  BarHudKind? _lastActiveHud;

  void _onHudActiveChanged() {
    final cur = BarHudHost.activeKind.value;
    // When the HUD begins dissolving (activeKind transitions non-null -> null),
    // release the local `_morph` hold immediately so the pill wash extinguishes
    // in lockstep with the HUD while `BarHudHost.morphKind` holds the morphed
    // icon until the HUD finishes dissolving.
    if (_lastActiveHud != null && cur == null && _morph != _CcMorphMode.none) {
      _pulseTimer?.cancel();
      if (mounted) setState(() => _morph = _CcMorphMode.none);
    }
    _lastActiveHud = cur;
  }

  @override
  void initState() {
    super.initState();
    _lastActiveHud = BarHudHost.activeKind.value;
    BarHudHost.activeKind.addListener(_onHudActiveChanged);
  }

  void _triggerPulse(_CcMorphMode mode) {
    if (!mounted) return;
    _pulseTimer?.cancel();
    if (_morph != mode) setState(() => _morph = mode);
    final holdMs = widget.settings.islandHudHoldMs.clamp(1600, 4000);
    _pulseTimer = Timer(Duration(milliseconds: holdMs), () {
      if (mounted && _morph != _CcMorphMode.none) {
        setState(() => _morph = _CcMorphMode.none);
      }
    });
  }

  @override
  void didUpdateWidget(BarControlCentreSlot old) {
    super.didUpdateWidget(old);
    if (!widget.morphVolume && _morph == _CcMorphMode.volume) {
      _pulseTimer?.cancel();
      _morph = _CcMorphMode.none;
    }
    if (!widget.morphBrightness && _morph == _CcMorphMode.brightness) {
      _pulseTimer?.cancel();
      _morph = _CcMorphMode.none;
    }
  }

  @override
  void dispose() {
    BarHudHost.activeKind.removeListener(_onHudActiveChanged);
    _pulseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    ref.listen<bool>(widget.services.volumeAvailable, (_, next) {
      if (!next) _volumeGate.feed(null, now);
    });
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (!ref.read(widget.services.volumeAvailable)) {
        _volumeGate.feed(null, DateTime.now());
        return;
      }
      final changed = _volumeGate.feed(next, DateTime.now(), from: prev);
      if (changed && widget.morphVolume) {
        _triggerPulse(_CcMorphMode.volume);
      }
    });
    ref.listen<AsyncValue<AudioLevelState>>(audioLevelStateProvider, (
      _,
      nextAsync,
    ) {
      final state = nextAsync.value;
      if (state == null) return;
      final prevMuted = _lastAudioMuted;
      _lastAudioMuted = state.muted;
      if (state.completesRead) return;
      final mutedChanged = prevMuted != null && prevMuted != state.muted;
      if ((state.fromKey || mutedChanged) && widget.morphVolume) {
        _triggerPulse(_CcMorphMode.volume);
      }
    });
    final monId = widget.monitorId;
    if (monId != null) {
      ref.listen<int>(
        widget.services.workspace(monId).select((w) => w.active),
        (prev, next) {
          if (prev != null && prev != next) {
            _brightnessGate.suppress(
              DateTime.now(),
              const Duration(milliseconds: 2200),
            );
          }
        },
      );
      ref.listen<({double? level, bool loading})>(
        displayBrightnessProvider.select(
          (state) => (
            level: state.levels[monId],
            loading: state.loading.contains(monId),
          ),
        ),
        (prev, next) {
          final changed = _brightnessGate.feed(
            next.level,
            DateTime.now(),
            from: prev == null || prev.loading ? null : prev.level,
            loading: next.loading,
          );
          if (changed && next.level != null && widget.morphBrightness) {
            _triggerPulse(_CcMorphMode.brightness);
          }
        },
      );
      ref.listen<double?>(
        displaySoftwareDimmingProvider.select((s) => s.levels[monId]),
        (prev, next) {
          if (ref.read(displayBrightnessProvider).levels[monId] != null) return;
          if (prev != null &&
              next != null &&
              (next - prev).abs() > 0.005 &&
              widget.morphBrightness) {
            _triggerPulse(_CcMorphMode.brightness);
          }
        },
      );
    }

    return ValueListenableBuilder<BarHudKind?>(
      valueListenable: BarHudHost.morphKind,
      builder: (context, morphHud, _) => ValueListenableBuilder<BarHudKind?>(
        valueListenable: BarHudHost.activeKind,
        builder: (context, litHud, _) => ValueListenableBuilder<BarHudSnapshot?>(
          valueListenable: BarHudHost.snapshot,
          builder: (context, hudSnap, _) {
            final showVolume =
                widget.morphVolume &&
                (_morph == _CcMorphMode.volume ||
                    widget.volumeOpen ||
                    morphHud == BarHudKind.volume);
            final showBrightness =
                !showVolume &&
                widget.morphBrightness &&
                (_morph == _CcMorphMode.brightness ||
                    morphHud == BarHudKind.brightness);
            final volume = showVolume ? ref.watch(widget.services.volume) : 0.0;
            final hwMuted = showVolume
                ? ref.watch(
                    audioLevelStateProvider.select(
                      (s) => s.value?.muted ?? false,
                    ),
                  )
                : false;
            final useHudSnap =
                showVolume &&
                morphHud == BarHudKind.volume &&
                hudSnap?.kind == BarHudKind.volume &&
                hudSnap?.level != null;
            final effectiveVol = useHudSnap
                ? hudSnap!.level!
                : (hwMuted ? 0.0 : volume);
            final effectiveMuted = useHudSnap
                ? hudSnap!.muted
                : (hwMuted || volume <= 0.001);
            final audible = showVolume
                ? ref.watch(widget.services.volumeAvailable)
                : true;
            final headphones = showVolume
                ? ref.watch(
                    audioDevicesProvider.select((state) {
                      final active = state.activeDevice;
                      return active != null &&
                          outputDeviceIcon(active) == BarIcons.headphones;
                    }),
                  )
                : false;
            final tooltip = showVolume
                ? (audible
                      ? '${context.tr('Sound')} ${(effectiveVol * 100).round()}%'
                      : '${context.tr('Sound')}: ${context.tr('Unavailable')}')
                : showBrightness
                ? context.tr('Display')
                : context.tr('Control Centre');

            final visual = showVolume
                ? ControlCentreVisual.volume
                : showBrightness
                ? ControlCentreVisual.brightness
                : ControlCentreVisual.controlCentre;

            // Pill wash lights up while the HUD is active (`litHud`) and turns
            // off right as the HUD starts dissolving, while `visual` stays
            // morphed until dissolution finishes — matching macOS 26 Tahoe.
            final lit =
                widget.controlCenterOpen ||
                (widget.morphVolume &&
                    (widget.volumeOpen ||
                        _morph == _CcMorphMode.volume ||
                        litHud == BarHudKind.volume)) ||
                (widget.morphBrightness &&
                    (_morph == _CcMorphMode.brightness ||
                        litHud == BarHudKind.brightness));

            final brightnessLevel = showBrightness
                ? (morphHud == BarHudKind.brightness &&
                          hudSnap?.kind == BarHudKind.brightness &&
                          hudSnap?.level != null
                      ? hudSnap!.level!
                      : (monId != null
                            ? (ref.watch(
                                    displayBrightnessProvider.select(
                                      (s) => s.levels[monId],
                                    ),
                                  ) ??
                                  ref.watch(
                                    displaySoftwareDimmingProvider.select(
                                      (s) => s.levels[monId],
                                    ),
                                  ) ??
                                  0.75)
                            : 0.75))
                : 0.75;

            return BarStatusCell(
              key: widget.controlCenterKey,
              ink: widget.ink,
              width: widget.width,
              onTap: showVolume ? widget.onVolume : widget.onControlCenter,
              onSecondaryTapAt: showVolume
                  ? widget.onVolumeSecondaryTapAt
                  : widget.onControlCenterSecondaryTapAt,
              open: lit,
              secondaryOpen: showVolume
                  ? widget.volumeSecondaryOpen
                  : widget.controlCenterSecondaryOpen,
              tooltip: tooltip,
              child: Center(
                child: ControlCentreMorphIcon(
                  visual: visual,
                  volume: effectiveVol,
                  muted: effectiveMuted,
                  headphones: headphones,
                  audible: audible,
                  ink: widget.ink,
                  glyphSize: BarTokens.statusGlyphSize,
                  iconSize: BarTokens.statusIconSize,
                  brightnessLevel: brightnessLevel,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Standalone transient Sound icon used when Sound is `Show When Active` while
/// the Control Centre icon itself is hidden from the menu bar.
class BarTransientVolumeCell extends ConsumerStatefulWidget {
  const BarTransientVolumeCell({
    required this.services,
    required this.settings,
    required this.ink,
    required this.width,
    required this.volumeKey,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final double width;
  final GlobalKey? volumeKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  ConsumerState<BarTransientVolumeCell> createState() =>
      _BarTransientVolumeCellState();
}

class _BarTransientVolumeCellState
    extends ConsumerState<BarTransientVolumeCell> {
  bool _pulse = false;
  bool? _lastMuted;
  Timer? _timer;

  void _trigger() {
    if (!mounted) return;
    _timer?.cancel();
    if (!_pulse) setState(() => _pulse = true);
    final holdMs = widget.settings.islandHudHoldMs.clamp(1600, 4000);
    _timer = Timer(Duration(milliseconds: holdMs), () {
      if (mounted && _pulse) setState(() => _pulse = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (prev != null && (next - prev).abs() > 0.0005) {
        _trigger();
      }
    });
    ref.listen<AsyncValue<AudioLevelState>>(audioLevelStateProvider, (
      _,
      nextAsync,
    ) {
      final state = nextAsync.value;
      if (state == null) return;
      final prevMuted = _lastMuted;
      _lastMuted = state.muted;
      if (state.completesRead) return;
      final mutedChanged = prevMuted != null && prevMuted != state.muted;
      if (state.fromKey || mutedChanged) _trigger();
    });
    final active = _pulse || widget.open;
    if (!active) return const SizedBox.shrink();
    final volume = ref.watch(widget.services.volume);
    final hwMuted = ref.watch(
      audioLevelStateProvider.select((s) => s.value?.muted ?? false),
    );
    final effectiveVol = hwMuted ? 0.0 : volume;
    final audible = ref.watch(widget.services.volumeAvailable);
    final headphones = ref.watch(
      audioDevicesProvider.select((state) {
        final dev = state.activeDevice;
        return dev != null && outputDeviceIcon(dev) == BarIcons.headphones;
      }),
    );
    return BarStatusCell(
      key: widget.volumeKey,
      ink: widget.ink,
      width: widget.width,
      onTap: widget.onTap,
      onSecondaryTapAt: widget.onSecondaryTapAt,
      open: widget.open,
      secondaryOpen: widget.secondaryOpen,
      tooltip: audible
          ? '${context.tr('Sound')} ${(effectiveVol * 100).round()}%'
          : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
      child: headphones
          ? BarGlyph(
              BarIcons.headphones,
              size: BarTokens.statusIconSize,
              color: audible ? widget.ink : widget.ink.withValues(alpha: 0.45),
            )
          : AnimatedVolumeGlyph(
              volume: effectiveVol,
              muted: hwMuted || effectiveVol <= 0.001,
              size: BarTokens.statusIconSize,
              color: audible ? widget.ink : widget.ink.withValues(alpha: 0.45),
            ),
    );
  }
}
