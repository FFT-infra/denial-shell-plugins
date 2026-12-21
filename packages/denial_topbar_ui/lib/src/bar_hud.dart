import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart' show ShellScaleViewport;
import 'package:denial_flutter_sdk/system_services.dart' show AudioLevelState;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_controls.dart' show KitSlider;
import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart'
    show kitOpenPanel, kitOutputAt, kitSceneRect;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/shell_data_bus.dart'
    show ShellBusSubscription, shellDataBus;
import 'package:denial_services/shell_ui_sounds.dart';
import 'bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import 'island/island_engine.dart' show IslandLevelGate;
import 'package:denial_design/mac_kit.dart' show macGreen, macOrange;
import 'panels/popovers.dart'
    show audioLevelStateProvider, outputDeviceIcon, outputDeviceLabel;
import 'surface/display_brightness_helper.dart';

const String _barHudKeyName = 'denial_topbar.hud';

/// Kind of fallback macOS Tahoe top-right HUD capsule.
enum BarHudKind { volume, brightness, charging, status }

/// Snapshot rendered inside the macOS 26 Tahoe floating HUD capsule.
@immutable
class BarHudSnapshot {
  const BarHudSnapshot({
    required this.kind,
    required this.title,
    required this.leadingIcon,
    this.subtitle,
    this.level,
    this.trailingIcon,
    this.accent,
    this.muted = false,
    this.onChangeStart,
    this.onChanged,
    this.onChangeEnd,
    this.onStepDelta,
    this.forceHover = false,
  });

  final BarHudKind kind;
  final String title;
  final String? subtitle;
  final double? level;
  final IconData leadingIcon;
  final IconData? trailingIcon;
  final Color? accent;
  final bool muted;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final ValueChanged<double>? onStepDelta;

  /// Developer debug flag (`barhud volume 35 hover`) to preview the hovered
  /// state (capsule slider knob + top-left close button) in automated captures.
  final bool forceHover;
}

/// Shared overlay controller for the macOS 26 Tahoe top-right HUD capsule.
///
/// The popup itself uses `ShellPointerPolicy.none` so the rest of the desktop
/// stays 100% click-through; only the HUD capsule and its top-left `×` button
/// claim a [ShellInputRegion] so hovering pauses dismissal, reveals the slider
/// knob and close button, and allows live dragging/scrolling.
class BarHudHost {
  BarHudHost._();

  static final ValueNotifier<BarHudSnapshot?> snapshot =
      ValueNotifier<BarHudSnapshot?>(null);
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(false);

  /// Active HUD kind while visible and un-dissolving, driving the menu bar
  /// icon's translucent rounded capsule pill wash (`open: true`). Clears at the
  /// start of the HUD's exit dissolve, matching macOS 26 Tahoe frame-for-frame.
  static final ValueNotifier<BarHudKind?> activeKind =
      ValueNotifier<BarHudKind?>(null);

  /// Active icon morph kind for Control Centre (`Show When Active`), held
  /// slightly longer than [activeKind] so the icon stays morphed while the HUD
  /// finishes dissolving, then morphs back cleanly to Control Centre.
  static final ValueNotifier<BarHudKind?> morphKind =
      ValueNotifier<BarHudKind?>(null);

  static final ValueNotifier<
    ({PanelEdge side, double barHeight, Rect? anchorRect, int? targetMonitorId})
  >
  placement =
      ValueNotifier<
        ({
          PanelEdge side,
          double barHeight,
          Rect? anchorRect,
          int? targetMonitorId,
        })
      >((
        side: PanelEdge.top,
        barHeight: 28,
        anchorRect: null,
        targetMonitorId: null,
      ));

  static Timer? _holdTimer;
  static Timer? _closeTimer;
  static Timer? _morphTimer;
  static bool _mounted = false;
  static bool _hovered = false;
  static bool _dragging = false;
  static Duration _lastHold = const Duration(milliseconds: 2000);
  static WidgetRef? _activeRef;

  /// Shows or updates the macOS 26 Tahoe HUD capsule anchored beneath
  /// [anchorRect] (falling back to the top-right status edge).
  static void show(
    WidgetRef ref,
    BarHudSnapshot next, {
    required PanelEdge side,
    required double barHeight,
    required Duration hold,
    Rect? anchorRect,
    int? targetMonitorId,
  }) {
    _activeRef = ref;
    _lastHold = hold;
    _holdTimer?.cancel();
    _closeTimer?.cancel();
    _morphTimer?.cancel();
    snapshot.value = next;
    placement.value = (
      side: side,
      barHeight: barHeight,
      anchorRect: anchorRect,
      targetMonitorId: targetMonitorId,
    );
    activeKind.value = next.kind;
    morphKind.value = next.kind;
    visible.value = true;

    final controller = ref.read(shellPopupControllerProvider.notifier);
    final alreadyOpen = ref
        .read(shellPopupControllerProvider)
        .any((p) => p.keyName == _barHudKeyName);
    if (!_mounted || !alreadyOpen) {
      _mounted = true;
      for (final popup in ref.read(shellPopupControllerProvider)) {
        if (popup.keyName == _barHudKeyName) controller.close(popup.id);
      }
      controller.show(
        keyName: _barHudKeyName,
        debugLabel: 'Topbar HUD',
        dismissPolicy: ShellDismissPolicy.none,
        transitionDuration: Duration.zero,
        barrierColor: Colors.transparent,
        pointerPolicy: ShellPointerPolicy.none,
        keyboardPolicy: ShellKeyboardPolicy.none,
        builder: (context, popup) => KitThemed(
          child: _BarHudLayer(
            onExited: () => _finishClose(popup.close),
            onDismissTap: () => dismiss(ref),
          ),
        ),
      );
    }

    if (!_hovered && !_dragging) {
      _scheduleHide(hold);
    }
  }

  /// Pauses auto-dismiss while the pointer hovers over the HUD capsule and
  /// resumes a brief grace timer once the pointer leaves.
  static void setHovered(bool hovered) {
    _hovered = hovered;
    if (hovered) {
      _holdTimer?.cancel();
      _closeTimer?.cancel();
    } else if (!_dragging && visible.value) {
      _scheduleHide(const Duration(milliseconds: 1100));
    }
  }

  /// Keeps the HUD open while the user is actively dragging the slider knob.
  static void setDragging(bool dragging) {
    _dragging = dragging;
    if (dragging) {
      _holdTimer?.cancel();
      _closeTimer?.cancel();
    } else if (!_hovered && visible.value) {
      _scheduleHide(_lastHold);
    }
  }

  /// Updates the displayed level immediately during interactive dragging.
  static void updateLevel(double level, {bool? muted}) {
    final cur = snapshot.value;
    if (cur == null) return;
    final clamped = level.clamp(0.0, 1.0);
    final isMuted = muted ?? (cur.kind == BarHudKind.volume && clamped <= 0.001);
    snapshot.value = BarHudSnapshot(
      kind: cur.kind,
      title: cur.title,
      subtitle: cur.subtitle,
      level: clamped,
      leadingIcon: cur.kind == BarHudKind.volume &&
              cur.leadingIcon != BarIcons.headphones
          ? (isMuted ? BarIcons.speakerSlashFill : BarIcons.volumeDown)
          : cur.leadingIcon,
      trailingIcon: cur.trailingIcon,
      accent: cur.accent,
      muted: isMuted,
      onChangeStart: cur.onChangeStart,
      onChanged: cur.onChanged,
      onChangeEnd: cur.onChangeEnd,
      onStepDelta: cur.onStepDelta,
      forceHover: cur.forceHover,
    );
  }

  static void _scheduleHide(Duration hold) {
    _holdTimer?.cancel();
    _holdTimer = Timer(hold, () {
      if (_hovered || _dragging) return;
      // 1. Extinguish the menu bar pill wash right as the HUD begins its
      //    smooth in-place glass dissolve (~340ms), matching macOS Tahoe.
      activeKind.value = null;
      visible.value = false;
      // 2. Keep the morphed icon until after the HUD finishes dissolving
      //    (~540ms after pill-off, matching macOS Tahoe), then play the
      //    SF-Symbols draw-off -> Control Centre morph.
      _morphTimer?.cancel();
      _morphTimer = Timer(const Duration(milliseconds: 540), () {
        if (!visible.value) morphKind.value = null;
      });
      _closeTimer?.cancel();
      _closeTimer = Timer(const Duration(milliseconds: 420), () {
        if (!visible.value) {
          _mounted = false;
          final ref = _activeRef;
          if (ref != null) {
            final controller = ref.read(shellPopupControllerProvider.notifier);
            for (final popup in ref.read(shellPopupControllerProvider)) {
              if (popup.keyName == _barHudKeyName) controller.close(popup.id);
            }
          }
        }
      });
    });
  }

  /// Dismisses any active top-right HUD immediately.
  static void dismiss(WidgetRef ref) {
    _holdTimer?.cancel();
    _closeTimer?.cancel();
    _morphTimer?.cancel();
    _hovered = false;
    _dragging = false;
    activeKind.value = null;
    morphKind.value = null;
    visible.value = false;
    _mounted = false;
    final controller = ref.read(shellPopupControllerProvider.notifier);
    for (final popup in ref.read(shellPopupControllerProvider)) {
      if (popup.keyName == _barHudKeyName) controller.close(popup.id);
    }
  }

  static void _finishClose(VoidCallback closePopup) {
    if (visible.value) return;
    _closeTimer?.cancel();
    _hovered = false;
    _dragging = false;
    activeKind.value = null;
    _mounted = false;
    closePopup();
  }
}

/// Invisible watcher mounted inside the menu bar that routes live system HUDs
/// (volume, brightness, charging, Wi-Fi/Bluetooth connections) to the macOS
/// Tahoe floating HUD capsule *only* when the Dynamic Island is not active.
class BarHudWatcher extends ConsumerStatefulWidget {
  const BarHudWatcher({
    required this.services,
    required this.settings,
    required this.monitorId,
    required this.side,
    required this.barHeight,
    required this.enabled,
    this.volumeAnchorKey,
    this.controlCenterAnchorKey,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final int monitorId;
  final PanelEdge side;
  final double barHeight;
  final bool enabled;
  final GlobalKey? volumeAnchorKey;
  final GlobalKey? controlCenterAnchorKey;

  @override
  ConsumerState<BarHudWatcher> createState() => _BarHudWatcherState();
}

class _BarHudWatcherState extends ConsumerState<BarHudWatcher> {
  final DateTime _born = DateTime.now();
  late final IslandLevelGate _volumeGate = IslandLevelGate(born: _born);
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  bool? _lastAudioMuted;
  bool? _wasPlugged;
  String? _lastWifiSsid;
  Set<String>? _lastBtConnected;
  String? _lastKeyboardLayoutKey;
  bool? _lastCapsLock;
  bool? _lastNumLock;
  bool? _lastImActive;
  String? _lastImName;
  ShellBusSubscription? _keyboardBusSub;
  bool _initialisedStatus = false;

  bool get _keyboardLedOsdEnabled => kitStore.read()['keyboardLedOsd'] != false;

  @override
  void initState() {
    super.initState();
    _syncKeyboardSubscription();
  }

  @override
  void dispose() {
    _keyboardBusSub?.cancel();
    _keyboardBusSub = null;
    super.dispose();
  }

  void _syncKeyboardSubscription() {
    if (widget.enabled && _keyboardBusSub == null) {
      _keyboardBusSub = shellDataBus.subscribe(
        const <String>['keyboard'],
        _onKeyboardBusUpdate,
      );
    } else if (!widget.enabled && _keyboardBusSub != null) {
      _keyboardBusSub?.cancel();
      _keyboardBusSub = null;
    }
  }

  void _onKeyboardBusUpdate() {
    if (!mounted || !widget.enabled) return;
    final kb = shellDataBus.readTopic('keyboard');
    if (kb.isEmpty) return;
    final caps = kb['capsLock'] == true;
    final numLock = kb['numLock'] == true;
    final imActive = kb['imActive'] == true;
    final imName = (kb['imName']?.toString() ?? '').trim();

    final prevCaps = _lastCapsLock;
    final prevNum = _lastNumLock;
    final prevImActive = _lastImActive;
    final prevImName = _lastImName;
    _lastCapsLock = caps;
    _lastNumLock = numLock;
    _lastImActive = imActive;
    _lastImName = imName;

    if (!_pastStartup || !_keyboardLedOsdEnabled) return;
    if (prevCaps != null && prevCaps != caps) {
      _showStatusHud(
        title: _trSafe('Caps Lock'),
        subtitle: _trSafe(caps ? 'On' : 'Off'),
        icon: BarIcons.capslock,
      );
    } else if (prevNum != null && prevNum != numLock) {
      _showStatusHud(
        title: _trSafe('Num Lock'),
        subtitle: _trSafe(numLock ? 'On' : 'Off'),
        icon: BarIcons.keyboard,
      );
    } else if (prevImActive != null &&
        (prevImActive != imActive || (imActive && prevImName != imName))) {
      _showStatusHud(
        title: _trSafe('Input Method'),
        subtitle: imActive
            ? (imName.isNotEmpty ? imName : _trSafe('Active'))
            : _trSafe('Direct Input'),
        icon: BarIcons.keyboard,
      );
    }
  }

  DateTime get _now => DateTime.now();

  bool get _pastStartup =>
      _now.difference(_born) >= const Duration(seconds: 4);

  Duration get _hudHold => Duration(
    milliseconds: widget.settings.islandHudHoldMs.clamp(1400, 6000),
  );

  Duration get _statusHold => Duration(
    milliseconds: widget.settings.islandStatusHoldMs.clamp(1600, 8000),
  );

  Rect? _anchorFor(BarHudKind kind) {
    if (kind == BarHudKind.volume &&
        widget.settings.volumeVisibility == BarStatusVisibility.always) {
      final vol = widget.volumeAnchorKey == null
          ? null
          : kitSceneRect(widget.volumeAnchorKey!);
      if (vol != null) return vol;
    }
    return widget.controlCenterAnchorKey == null
        ? null
        : kitSceneRect(widget.controlCenterAnchorKey!);
  }

  @override
  void didUpdateWidget(BarHudWatcher old) {
    super.didUpdateWidget(old);
    if (widget.enabled != old.enabled) {
      _syncKeyboardSubscription();
    }
    if (widget.settings.showsIsland && !old.settings.showsIsland) {
      BarHudHost.dismiss(ref);
    }
  }

  bool _isControlCenterOpen(String? openPanel) {
    if (openPanel == null) return false;
    if (openPanel == 'controlcenter') return true;
    return shellManifestRegistry
            .resolveActive(kitPreset.value)
            ?.surfaceBySlot('primaryPanel')
            ?.id ==
        openPanel;
  }

  void _showVolumeHud(double level, {bool? mutedOverride}) {
    final openPanel = kitOpenPanel.value;
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityHud,
      panelCoversHud: openPanel == 'volume' || _isControlCenterOpen(openPanel),
    )) {
      return;
    }
    final activeDevice = ref.read(audioDevicesProvider).activeDevice;
    final headphones =
        activeDevice != null &&
        outputDeviceIcon(activeDevice) == BarIcons.headphones;
    final muted = mutedOverride ?? (level <= 0.001);
    final shownLevel = muted ? 0.0 : level.clamp(0.0, 1.0);
    final friendly = activeDevice == null ? '' : outputDeviceLabel(activeDevice);
    final displayTitle = friendly.isNotEmpty
        ? friendly
        : _trSafe(headphones ? 'Headphones' : 'Speaker');
    ShellUiSounds.play(
      ShellSoundCue.volumePop,
      suppress: HardwareKeyboard.instance.isShiftPressed || muted,
    );
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.volume,
        title: displayTitle,
        level: shownLevel,
        leadingIcon: headphones
            ? BarIcons.headphones
            : (muted ? BarIcons.speakerSlashFill : BarIcons.volumeDown),
        trailingIcon: BarIcons.volumeUp,
        muted: muted,
        onChangeStart: () {
          BarHudHost.setDragging(true);
          widget.services.beginVolumeInteraction();
        },
        onChanged: (next) {
          BarHudHost.updateLevel(next);
          widget.services.setVolume(next);
        },
        onChangeEnd: (next) {
          BarHudHost.updateLevel(next);
          widget.services.commitVolume(next);
          BarHudHost.setDragging(false);
        },
        onStepDelta: (delta) {
          if (!ref.read(widget.services.volumeAvailable)) return;
          final cur = ref.read(widget.services.volume);
          final next = (cur + delta).clamp(0.0, 1.0).toDouble();
          BarHudHost.updateLevel(next);
          widget.services.beginVolumeInteraction();
          widget.services.setVolume(next);
          widget.services.commitVolume(next);
        },
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _hudHold,
      anchorRect: _anchorFor(BarHudKind.volume),
      targetMonitorId: widget.monitorId,
    );
  }

  void _showBrightnessHud(double level) {
    final openPanel = kitOpenPanel.value;
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityHud,
      panelCoversHud: _isControlCenterOpen(openPanel),
    )) {
      return;
    }
    final layout = ref.read(displayLayoutProvider);
    final output = layout?.outputs.where((o) => o.monitorId == widget.monitorId).firstOrNull ??
        layout?.mainOutput;
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.brightness,
        title: _trSafe('Display'),
        level: level.clamp(0.0, 1.0),
        leadingIcon: BarIcons.sunMax,
        trailingIcon: BarIcons.sunMaxFill,
        onChangeStart: () => BarHudHost.setDragging(true),
        onChanged: output == null
            ? null
            : (next) {
                final clamped = next.clamp(0.05, 1.0).toDouble();
                BarHudHost.updateLevel(clamped);
                readEffectiveDisplayBrightness(ref, output).setLevel(clamped);
              },
        onChangeEnd: output == null
            ? null
            : (next) {
                final clamped = next.clamp(0.05, 1.0).toDouble();
                BarHudHost.updateLevel(clamped);
                readEffectiveDisplayBrightness(ref, output)
                    .commitLevel(clamped);
                BarHudHost.setDragging(false);
              },
        onStepDelta: output == null
            ? null
            : (delta) {
                final eff = readEffectiveDisplayBrightness(ref, output);
                final cur = eff.level ?? level;
                final next = (cur + delta).clamp(0.05, 1.0).toDouble();
                BarHudHost.updateLevel(next);
                eff.setLevel(next);
                eff.commitLevel(next);
              },
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _hudHold,
      anchorRect: _anchorFor(BarHudKind.brightness),
      targetMonitorId: widget.monitorId,
    );
  }

  void _showChargingHud(int? capacity, bool plugged) {
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityCharging,
    )) {
      return;
    }
    final pct = capacity?.clamp(0, 100);
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.charging,
        title: _trSafe(plugged ? 'Charging' : 'On Battery'),
        subtitle: pct == null ? null : '$pct%',
        level: pct == null ? null : pct / 100.0,
        leadingIcon: plugged ? BarIcons.boltFill : BarIcons.battery75,
        accent: plugged ? macGreen : macOrange,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _statusHold,
      anchorRect: _anchorFor(BarHudKind.charging),
      targetMonitorId: widget.monitorId,
    );
  }

  void _showStatusHud({
    required String title,
    required String subtitle,
    required IconData icon,
    Color? accent,
  }) {
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityStatus,
    )) {
      return;
    }
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.status,
        title: title,
        subtitle: subtitle,
        leadingIcon: icon,
        accent: accent,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _statusHold,
      anchorRect: _anchorFor(BarHudKind.status),
      targetMonitorId: widget.monitorId,
    );
  }

  String _trSafe(String key) => mounted ? _trLookup(context, key) : key;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();

    ref.listen<bool>(widget.services.volumeAvailable, (_, next) {
      if (!next) _volumeGate.feed(null, _now);
    });
    ref.listen<double>(widget.services.volume, (previous, next) {
      if (!ref.read(widget.services.volumeAvailable)) {
        _volumeGate.feed(null, _now);
        return;
      }
      final changed = _volumeGate.feed(next, _now, from: previous);
      if (changed) _showVolumeHud(next);
    });
    // Hardware mute toggles and 0%/100% key-limit hits arrive on the native
    // audio state stream even when the numeric volume level stays unchanged.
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
      if (state.fromKey || mutedChanged) {
        _showVolumeHud(state.level, mutedOverride: state.muted || state.level <= 0.001);
      }
    });
    ref.listen<int>(
      widget.services.workspace(widget.monitorId).select((w) => w.active),
      (prev, next) {
        if (prev != null && prev != next) {
          _brightnessGate.suppress(
            _now,
            const Duration(milliseconds: 2200),
          );
        }
      },
    );
    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (state) => (
          level: state.levels[widget.monitorId],
          loading: state.loading.contains(widget.monitorId),
        ),
      ),
      (previous, next) {
        final changed = _brightnessGate.feed(
          next.level,
          _now,
          from: previous == null || previous.loading ? null : previous.level,
          loading: next.loading,
        );
        final level = next.level;
        if (changed && level != null) _showBrightnessHud(level);
      },
    );
    ref.listen<double?>(
      displaySoftwareDimmingProvider.select((s) => s.levels[widget.monitorId]),
      (previous, next) {
        if (ref.read(displayBrightnessProvider).levels[widget.monitorId] !=
            null) {
          return;
        }
        final changed = _brightnessGate.feed(next, _now, from: previous);
        if (changed && next != null) {
          _showBrightnessHud(next);
        }
      },
    );

    ref.listen<({bool plugged, int? capacity})>(
      widget.services.battery.select((b) {
        final onBattery = ref.read(upowerProvider).snapshot?.onBattery;
        return (
          plugged: b.charging || onBattery == false,
          capacity: b.capacity,
        );
      }),
      (_, next) {
        final prev = _wasPlugged;
        _wasPlugged = next.plugged;
        if (prev != null && prev != next.plugged && _pastStartup) {
          _showChargingHud(next.capacity, next.plugged);
        }
      },
    );

    ref.listen<String?>(
      widget.services.connectedWifi.select((w) => w?.ssid),
      (_, nextSsid) {
        final prev = _lastWifiSsid;
        _lastWifiSsid = nextSsid;
        if (!_initialisedStatus) return;
        if (!_pastStartup || prev == nextSsid) return;
        if (nextSsid != null && nextSsid.isNotEmpty) {
          _showStatusHud(
            title: 'Wi-Fi',
            subtitle: nextSsid,
            icon: BarIcons.wifi,
          );
        }
      },
    );

    ref.listen<List<String>>(
      bluetoothProvider.select(
        (bt) => <String>[
          for (final d in bt.devices)
            if (d.connected) d.name,
        ],
      ),
      (_, nextNames) {
        final nextSet = nextNames.toSet();
        final prev = _lastBtConnected;
        _lastBtConnected = nextSet;
        if (!_initialisedStatus) {
          _initialisedStatus = true;
          return;
        }
        if (!_pastStartup || prev == null) return;
        final added = nextSet.difference(prev);
        if (added.isNotEmpty) {
          _showStatusHud(
            title: _trSafe('Bluetooth'),
            subtitle: added.first,
            icon: BarIcons.bluetooth,
          );
        }
      },
    );

    ref.listen<({String key, String label})?>(
      keyboardConfigurationProvider.select((state) {
        final cfg = state.configuration;
        if (cfg == null || cfg.layouts.isEmpty) return null;
        final idx = cfg.activeLayout.clamp(0, cfg.layouts.length - 1);
        final cur = cfg.layouts[idx];
        return (key: '${cur.layout}:${cur.variant}:$idx', label: cur.label);
      }),
      (_, nextLayout) {
        final leds = readKeyboardLedStates();
        final prevCaps = _lastCapsLock;
        final prevNum = _lastNumLock;
        _lastCapsLock = leds.capsLock;
        _lastNumLock = leds.numLock;
        if (_pastStartup && _keyboardLedOsdEnabled) {
          if (prevCaps != null && prevCaps != leds.capsLock) {
            _showStatusHud(
              title: _trSafe('Caps Lock'),
              subtitle: _trSafe(leds.capsLock ? 'On' : 'Off'),
              icon: BarIcons.capslock,
            );
          } else if (prevNum != null && prevNum != leds.numLock) {
            _showStatusHud(
              title: _trSafe('Num Lock'),
              subtitle: _trSafe(leds.numLock ? 'On' : 'Off'),
              icon: BarIcons.keyboard,
            );
          }
        }

        final nextKey = nextLayout?.key;
        final prevKey = _lastKeyboardLayoutKey;
        _lastKeyboardLayoutKey = nextKey;
        if (_pastStartup &&
            prevKey != null &&
            nextKey != null &&
            prevKey != nextKey) {
          _showStatusHud(
            title: _trSafe('Keyboard Layout'),
            subtitle: nextLayout!.label,
            icon: BarIcons.keyboard,
          );
        }
      },
    );

    ref.listen<bool>(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
      (prev, next) {
        if (!_pastStartup || prev == null || prev == next) return;
        _showStatusHud(
          title: _trSafe('Do Not Disturb'),
          subtitle: _trSafe(next ? 'On' : 'Off'),
          icon: BarIcons.moonFill,
        );
      },
    );

    return const SizedBox.shrink();
  }
}

String _trLookup(BuildContext context, String key) {
  final isZh = kitIsChinese(context);
  if (!isZh) return key;
  return switch (key) {
    'Sound' => '声音',
    'Speaker' => '扬声器',
    'Headphones' => '耳机',
    'Muted' => '静音',
    'Display' => '显示器',
    'Charging' => '正在充电',
    'On Battery' => '使用电池',
    'Bluetooth' => '蓝牙',
    'Keyboard Layout' => '键盘布局',
    'Caps Lock' => '大写锁定',
    'Num Lock' => '数字锁定',
    'Input Method' => '输入法',
    'Active' => '已启用',
    'Direct Input' => '直接输入',
    'On' => '已开启',
    'Off' => '已关闭',
    _ => key,
  };
}

/// Clear macOS 26 Tahoe Liquid Glass recipe matching our Control Centre
/// floating glass capsules (crystal-clear refraction + specular rim, zero
/// chalky opaque veil).
KitMaterial _hudFloatingMaterial(BuildContext context) {
  final base = kitMaterialOf(context, KitTier.popover);
  final style = KitStyle.of(context);
  if (kitGlassTint.value ||
      style.usesSystemGlass ||
      style.surfaceMode != KitSurfaceMode.liquidGlass ||
      !style.chrome.macHudLayout) {
    return base;
  }
  final dark = context.shellTheme.brightness == Brightness.dark;
  final tuning = kitResolveEffectiveMacLiquidGlass(
    KitTier.popover,
    dark: dark,
  );
  return KitMaterial(
    fill: KitTone(dark ? 0x24262A : 0x52565E, tuning.fillOpacity * 0.88),
    saturation: tuning.saturation,
    radius: base.radius,
    continuous: base.continuous,
    outer: KitLine(
      KitTone(KitTone.black, tuning.outerRimAlpha),
      width: tuning.outerRimWidth,
      edges: KitEdges.all,
    ),
    inner: KitLine(
      KitTone(KitTone.white, tuning.innerRimAlpha),
      width: tuning.innerRimWidth,
      edges: KitEdges.specular,
      tail: tuning.innerRimTail,
      reach: tuning.innerRimReach,
    ),
    shadow: const KitShadow(
      KitTone(KitTone.black, 0.20),
      blur: 28,
      dy: 8,
    ),
  );
}

class _BarHudLayer extends ConsumerStatefulWidget {
  const _BarHudLayer({
    required this.onExited,
    required this.onDismissTap,
  });

  final VoidCallback onExited;
  final VoidCallback onDismissTap;

  @override
  ConsumerState<_BarHudLayer> createState() => _BarHudLayerState();
}

class _BarHudLayerState extends ConsumerState<_BarHudLayer>
    with TickerProviderStateMixin {
  // Asymmetric macOS 26 Tahoe motion measured from 60fps reference capture:
  // - Enter: Liquid Glass droplet blooms directly out of the lit menu bar icon
  //   on a velvety underdamped spring (scale 0.24 -> 1.0, dy -16 -> 0, ~420ms
  //   with ~1.5% organic overshoot) while glass materializes briskly (~160ms).
  // - Exit: stays grounded in place (scale 1.0 -> 0.985, zero fly-back!) and
  //   purely dissolves the Liquid Glass smoothly over ~340ms.
  static const KitSpringTuning _enterSpring = KitSpringTuning(300, 0.80);
  static const KitSpringTuning _exitHoldSpring = KitSpringTuning(420, 1.0);

  late final KitSpring _bloom = KitSpring(0.0, _enterSpring);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_bloom]);

  late final AnimationController _fadeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    reverseDuration: const Duration(milliseconds: 340),
  );
  late final Animation<double> _fadeCurve = CurvedAnimation(
    parent: _fadeController,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeOutQuad,
  );
  bool _exiting = false;
  bool _didInit = false;

  @override
  void initState() {
    super.initState();
    BarHudHost.visible.addListener(_syncVisibility);
    _fadeController.addStatusListener(_onFadeStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      if (BarHudHost.visible.value) {
        _enter();
      }
    }
  }

  @override
  void dispose() {
    BarHudHost.visible.removeListener(_syncVisibility);
    _springs.dispose();
    _fadeController
      ..removeStatusListener(_onFadeStatus)
      ..dispose();
    super.dispose();
  }

  void _enter() {
    _exiting = false;
    final reduced = KitMotion.reduced(context);
    _bloom
      ..tune(_enterSpring)
      ..value = reduced ? 1.0 : 0.0
      ..velocity = 0.0
      ..target = 1.0;
    _springs.kick(reduceMotion: reduced);
    if (reduced) {
      _fadeController.value = 1.0;
    } else {
      _fadeController.forward(from: _fadeController.value);
    }
  }

  void _exit() {
    _exiting = true;
    final reduced = KitMotion.reduced(context);
    // macOS Tahoe exit never shrinks back into the bar: hold steady with at
    // most a micro-settle while Liquid Glass dissolves smoothly in place.
    _bloom
      ..tune(_exitHoldSpring)
      ..target = 0.985;
    _springs.kick(reduceMotion: reduced);
    if (reduced) {
      _fadeController.value = 0.0;
      widget.onExited();
    } else {
      _fadeController.reverse();
    }
  }

  void _syncVisibility() {
    if (!mounted) return;
    if (BarHudHost.visible.value) {
      _enter();
    } else {
      _exit();
    }
  }

  void _onFadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !BarHudHost.visible.value) {
      widget.onExited();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<
      ({
        PanelEdge side,
        double barHeight,
        Rect? anchorRect,
        int? targetMonitorId,
      })
    >(
      valueListenable: BarHudHost.placement,
      builder: (context, place, _) {
        final layout = ref.watch(displayLayoutProvider);
        Offset? near = place.anchorRect?.center;
        if (near == null && place.targetMonitorId != null && layout != null) {
          for (final o in layout.outputs) {
            if (o.monitorId == place.targetMonitorId) {
              near = o.logicalRect.center;
              break;
            }
          }
        }
        final (:rect, :scale) = kitOutputAt(
          layout,
          near,
          Offset.zero & MediaQuery.sizeOf(context),
        );
        return ValueListenableBuilder<double?>(
          valueListenable: kitShellScale,
          builder: (context, override, _) {
            final effectiveScale = resolveKitScale(scale, override);
            final localAnchor = place.anchorRect == null
                ? null
                : Rect.fromLTWH(
                    (place.anchorRect!.left - rect.left) / effectiveScale,
                    (place.anchorRect!.top - rect.top) / effectiveScale,
                    place.anchorRect!.width / effectiveScale,
                    place.anchorRect!.height / effectiveScale,
                  );
            final body = ValueListenableBuilder<BarHudSnapshot?>(
              valueListenable: BarHudHost.snapshot,
              builder: (context, snap, _) {
                if (snap == null) return const SizedBox.shrink();
                return _placeHud(
                  side: place.side,
                  barHeight: place.barHeight,
                  anchor: localAnchor,
                  sceneWidth: rect.width / effectiveScale,
                  snap: snap,
                );
              },
            );
            final scaled = KitScaleScope(
              effectiveScale: effectiveScale,
              child: body,
            );
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned.fromRect(
                  rect: rect,
                  child: (effectiveScale - 1.0).abs() <= 1e-4
                      ? MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            size: rect.size,
                          ),
                          child: scaled,
                        )
                      : ShellScaleViewport(
                          scale: effectiveScale,
                          child: scaled,
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _placeHud({
    required PanelEdge side,
    required double barHeight,
    required Rect? anchor,
    required double sceneWidth,
    required BarHudSnapshot snap,
  }) {
    final isLevel =
        snap.kind == BarHudKind.volume || snap.kind == BarHudKind.brightness;
    final style = KitStyle.of(context);
    if (isLevel && style.entry == KitPanelEntry.slide) {
      return _placeFluentBottomHud(
        barHeight: barHeight,
        sceneWidth: sceneWidth,
        snap: snap,
      );
    }
    if (isLevel &&
        style.opaque &&
        style.cornerScale == 0 &&
        style.borderWidth >= 1.5) {
      return _placeOmarchyBottomHud(sceneWidth: sceneWidth, snap: snap);
    }
    // Extra 6px top/left padding keeps the overhanging top-left `×` button
    // cleanly inside ShellInputRegion without clipping.
    const closePad = 6.0;
    final hudWidth = isLevel ? 296.0 : 236.0;
    final edgeGap = barHeight + 6.0 - closePad;
    final double? anchoredLeft =
        anchor != null && (side == PanelEdge.top || side == PanelEdge.bottom)
        ? (anchor.center.dx - hudWidth / 2 - closePad).clamp(
            12.0 - closePad,
            math.max(12.0 - closePad, sceneWidth - hudWidth - 12.0 - closePad),
          )
        : null;

    // Exact fractional origin pointing directly at the center of the lit menu
    // bar icon so the Liquid Glass droplet pours straight out of that pill.
    final double hudLeft = anchoredLeft ?? (sceneWidth - hudWidth - 12.0);
    final double originX = anchor == null
        ? 0.0
        : (((anchor.center.dx - (hudLeft + closePad)) / hudWidth) * 2.0 - 1.0)
              .clamp(-0.85, 0.85);
    final align = switch (side) {
      PanelEdge.bottom => Alignment(originX, 1.0),
      PanelEdge.left => const Alignment(-1.0, -0.5),
      PanelEdge.right => const Alignment(1.0, -0.5),
      _ => Alignment(originX, -1.0),
    };

    // Guard 7: Glass fade is handled natively by KitGlass(fade: _fadeCurve),
    // never by wrapping BackdropFilter in Opacity/FadeTransition.
    final card = _BarHudCard(
      snapshot: snap,
      fade: _fadeCurve,
      closePad: closePad,
      onDismiss: widget.onDismissTap,
    );
    final animated = ShellInputRegion(
      debugLabel: 'Topbar HUD',
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, child) {
          final t = _bloom.value;
          final scale = _exiting
              ? t.clamp(0.96, 1.04)
              : (0.24 + 0.76 * t).clamp(0.18, 1.05);
          final travel = _exiting ? 0.0 : (1.0 - t) * 16.0;
          final offset = switch (side) {
            PanelEdge.bottom => Offset(0, travel),
            PanelEdge.left => Offset(-travel, 0),
            PanelEdge.right => Offset(travel, 0),
            _ => Offset(0, -travel),
          };
          return Transform.translate(
            offset: offset,
            child: Transform.scale(
              scale: scale,
              alignment: align,
              child: child,
            ),
          );
        },
        child: card,
      ),
    );

    return Stack(
      children: <Widget>[
        switch (side) {
          PanelEdge.bottom => Positioned(
            left: anchoredLeft,
            right: anchoredLeft == null ? 12 : null,
            bottom: math.max(4.0, barHeight + 6.0),
            child: animated,
          ),
          PanelEdge.left => Positioned(
            left: math.max(4.0, edgeGap),
            top: 12 - closePad,
            child: animated,
          ),
          PanelEdge.right => Positioned(
            right: math.max(4.0, barHeight + 6.0),
            top: 12 - closePad,
            child: animated,
          ),
          _ => Positioned(
            left: anchoredLeft,
            right: anchoredLeft == null ? 12 : null,
            top: math.max(2.0, edgeGap),
            child: animated,
          ),
        },
      ],
    );
  }

  /// Authentic Windows 11 23H2/24H2 bottom-center 216x48px Acrylic OSD flyout
  /// anchored 12px above the bottom taskbar (icon + Fluent track + value).
  Widget _placeFluentBottomHud({
    required double barHeight,
    required double sceneWidth,
    required BarHudSnapshot snap,
  }) {
    const hudWidth = 216.0;
    final left = ((sceneWidth - hudWidth) / 2)
        .clamp(12.0, math.max(12.0, sceneWidth - hudWidth - 12.0))
        .toDouble();
    final bottomOffset = math.max(barHeight, 48.0) + 12.0;
    final animated = ShellInputRegion(
      debugLabel: 'Fluent Bottom OSD',
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, child) {
          final t = _bloom.value.clamp(0.0, 1.0);
          final dy = _exiting ? 0.0 : (1.0 - t) * 14.0;
          return Transform.translate(offset: Offset(0, dy), child: child);
        },
        child: _FluentBottomOsdCard(snapshot: snap, fade: _fadeCurve),
      ),
    );
    return Stack(
      children: <Widget>[
        Positioned(
          left: left,
          bottom: bottomOffset,
          width: hudWidth,
          child: animated,
        ),
      ],
    );
  }

  /// Authentic 1:1 Omarchy bottom-center sharp OSD (`shell/plugins/osd/Osd.qml`):
  /// 0px radius, 2px solid themed border, 0.97 opaque background, 16px pad/gap,
  /// fixed-width icon + 142x6 hard-edged bar + right-aligned fixed-width 100%.
  Widget _placeOmarchyBottomHud({
    required double sceneWidth,
    required BarHudSnapshot snap,
  }) {
    const hudWidth = 276.0;
    final left = ((sceneWidth - hudWidth) / 2)
        .clamp(12.0, math.max(12.0, sceneWidth - hudWidth - 12.0))
        .toDouble();
    final animated = ShellInputRegion(
      debugLabel: 'Omarchy Bottom OSD',
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, child) {
          final opacity = _fadeCurve.value.clamp(0.0, 1.0);
          return Opacity(opacity: opacity, child: child);
        },
        child: _OmarchyBottomOsdCard(snapshot: snap),
      ),
    );
    return Stack(
      children: <Widget>[
        Positioned(
          left: left,
          bottom: 67.0,
          width: hudWidth,
          child: animated,
        ),
      ],
    );
  }
}

class _FluentBottomOsdCard extends StatelessWidget {
  const _FluentBottomOsdCard({required this.snapshot, required this.fade});

  final BarHudSnapshot snapshot;
  final Animation<double> fade;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final level = (snapshot.level ?? 0.0).clamp(0.0, 1.0);
    final pct = snapshot.muted ? 0 : (level * 100).round();
    final trackBg = ink.withValues(alpha: dark ? 0.22 : 0.16);
    final thumbOuter = dark ? const Color(0xFF383A40) : const Color(0xFFFFFFFF);
    final material = kitMaterialOf(context, KitTier.popover);

    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || snapshot.onStepDelta == null) return;
        snapshot.onStepDelta!(event.scrollDelta.dy < 0 ? 0.04 : -0.04);
      },
      child: MouseRegion(
        onEnter: (_) => BarHudHost.setHovered(true),
        onExit: (_) => BarHudHost.setHovered(false),
        child: KitGlass(
          material: material,
          radius: 8,
          fade: fade,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: <Widget>[
                Icon(
                  snapshot.leadingIcon,
                  size: 16.5,
                  color: snapshot.muted ? theme.colors.textTertiary : ink,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      const r = 7.0;
                      final usable = (w - r * 2).clamp(1.0, double.infinity);
                      final cx = r + usable * (snapshot.muted ? 0.0 : level);
                      void jump(double dx) {
                        final next = ((dx - r) / usable).clamp(0.0, 1.0);
                        snapshot.onChanged?.call(next);
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: snapshot.onChanged == null
                            ? null
                            : (d) {
                                snapshot.onChangeStart?.call();
                                final next = ((d.localPosition.dx - r) / usable)
                                    .clamp(0.0, 1.0);
                                snapshot.onChanged!(next);
                                snapshot.onChangeEnd?.call(next);
                              },
                        onHorizontalDragStart: snapshot.onChanged == null
                            ? null
                            : (d) {
                                BarHudHost.setDragging(true);
                                snapshot.onChangeStart?.call();
                                jump(d.localPosition.dx);
                              },
                        onHorizontalDragUpdate: snapshot.onChanged == null
                            ? null
                            : (d) => jump(d.localPosition.dx),
                        onHorizontalDragEnd: snapshot.onChanged == null
                            ? null
                            : (_) {
                                BarHudHost.setDragging(false);
                                snapshot.onChangeEnd?.call(level);
                              },
                        child: SizedBox(
                          height: 28,
                          child: Stack(
                            alignment: Alignment.centerLeft,
                            children: <Widget>[
                              Positioned(
                                left: 0,
                                right: 0,
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: trackBg,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                width: cx.clamp(4.0, w),
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: snapshot.muted
                                        ? theme.colors.textTertiary
                                        : accent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: (cx - r).clamp(
                                  0.0,
                                  (w - r * 2).clamp(0.0, double.infinity),
                                ),
                                child: Container(
                                  width: r * 2,
                                  height: r * 2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: thumbOuter,
                                    border: Border.all(
                                      color: ink.withValues(alpha: 0.16),
                                      width: 0.85,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: snapshot.muted
                                          ? theme.colors.textTertiary
                                          : accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 24,
                  child: Text(
                    '$pct',
                    textAlign: TextAlign.right,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: ink,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OmarchyBottomOsdCard extends StatelessWidget {
  const _OmarchyBottomOsdCard({required this.snapshot});

  final BarHudSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final bg = theme.colors.background.withValues(alpha: 0.97);
    final border = Color.lerp(theme.colors.hairline, accent, 0.55)!;
    final level = (snapshot.level ?? 0.0).clamp(0.0, 1.0);
    final pct = snapshot.muted ? 0 : (level * 100).round();

    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || snapshot.onStepDelta == null) return;
        snapshot.onStepDelta!(event.scrollDelta.dy < 0 ? 0.04 : -0.04);
      },
      child: MouseRegion(
        onEnter: (_) => BarHudHost.setHovered(true),
        onExit: (_) => BarHudHost.setHovered(false),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border, width: 2),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 22,
                child: Icon(
                  snapshot.leadingIcon,
                  size: 18,
                  color: snapshot.muted ? theme.colors.textTertiary : ink,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth.clamp(1.0, double.infinity);
                    void jump(double dx) {
                      snapshot.onChanged?.call((dx / w).clamp(0.0, 1.0));
                    }

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: snapshot.onChanged == null
                          ? null
                          : (d) {
                              snapshot.onChangeStart?.call();
                              final next = (d.localPosition.dx / w).clamp(
                                0.0,
                                1.0,
                              );
                              snapshot.onChanged!(next);
                              snapshot.onChangeEnd?.call(next);
                            },
                      onHorizontalDragStart: snapshot.onChanged == null
                          ? null
                          : (d) {
                              snapshot.onChangeStart?.call();
                              jump(d.localPosition.dx);
                            },
                      onHorizontalDragUpdate: snapshot.onChanged == null
                          ? null
                          : (d) => jump(d.localPosition.dx),
                      onHorizontalDragEnd: snapshot.onChanged == null
                          ? null
                          : (_) => snapshot.onChangeEnd?.call(
                              (snapshot.level ?? 0.0).clamp(0.0, 1.0),
                            ),
                      child: SizedBox(
                        height: 20,
                        child: Center(
                          child: Container(
                            height: 6,
                            width: double.infinity,
                            color: ink.withValues(alpha: 0.45),
                            alignment: Alignment.centerLeft,
                            child: AnimatedFractionallySizedBox(
                              duration: const Duration(milliseconds: 140),
                              curve: Curves.easeOutCubic,
                              widthFactor: snapshot.muted ? 0.0 : level,
                              heightFactor: 1.0,
                              child: ColoredBox(color: accent),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 42,
                child: Text(
                  '$pct%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarHudCard extends StatefulWidget {
  const _BarHudCard({
    required this.snapshot,
    required this.fade,
    required this.closePad,
    required this.onDismiss,
  });

  final BarHudSnapshot snapshot;
  final Animation<double> fade;
  final double closePad;
  final VoidCallback onDismiss;

  @override
  State<_BarHudCard> createState() => _BarHudCardState();
}

class _BarHudCardState extends State<_BarHudCard> {
  bool _hovered = false;
  bool _closeHover = false;

  bool get _isHovered => _hovered || widget.snapshot.forceHover;

  void _setHover(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
    BarHudHost.setHovered(value);
  }

  @override
  void dispose() {
    if (_hovered) BarHudHost.setHovered(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final useTahoeGlass =
        !kitGlassTint.value &&
        !style.usesSystemGlass &&
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        style.chrome.macHudLayout;
    final fg = useTahoeGlass
        ? const Color(0xffffffff)
        : theme.colors.textPrimary;
    final dim = useTahoeGlass
        ? const Color(0xb8ffffff)
        : theme.colors.textSecondary;
    final snap = widget.snapshot;
    final isLevel =
        snap.kind == BarHudKind.volume || snap.kind == BarHudKind.brightness;
    final material = _hudFloatingMaterial(context);

    Widget capsule;
    if (isLevel) {
      final level = (snap.level ?? 0.0).clamp(0.0, 1.0);
      const double pillRadius = 34.0;
      capsule = SizedBox(
        width: 296,
        height: 68,
        child: KitGlass(
          material: material,
          radius: style.outer(theme, pillRadius),
          fill: material.fill.fixed
              ? null
              : style.panelFill(theme.panelColor(theme.colors.panelBackground)),
          elevation: 1.0,
          tier: KitTier.popover,
          fade: widget.fade,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: (event) {
              if (event is! PointerScrollEvent || snap.onStepDelta == null) {
                return;
              }
              final dy = event.scrollDelta.dy;
              if (dy == 0) return;
              snap.onStepDelta!(dy < 0 ? 0.05 : -0.05);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 9, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Text(
                      snap.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: fg,
                        decoration: TextDecoration.none,
                        shadows: useTahoeGlass
                            ? const <Shadow>[
                                Shadow(
                                  color: Color(0x2e000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 0.5),
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 26,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: 18,
                          child: Center(
                            child:
                                snap.kind == BarHudKind.volume &&
                                    snap.leadingIcon != BarIcons.headphones
                                ? AnimatedVolumeGlyph(
                                    volume: level,
                                    muted: snap.muted,
                                    size: 15.0,
                                    showWaves: false,
                                    color: fg.withValues(
                                      alpha: snap.muted ? 0.72 : 0.94,
                                    ),
                                  )
                                : snap.kind == BarHudKind.brightness
                                ? AnimatedBrightnessGlyph(
                                    level: 0.15 + level * 0.25,
                                    size: 14.0,
                                    color: fg.withValues(alpha: 0.90),
                                  )
                                : BarGlyph(
                                    snap.leadingIcon,
                                    size: 14.5,
                                    color: fg.withValues(
                                      alpha: snap.muted ? 0.72 : 0.94,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: <Widget>[
                              // 16-step precision macOS Tahoe tick dots beneath
                              // the track while at rest; fades away on hover
                              // when the draggable white capsule knob reveals.
                              Positioned(
                                left: 2,
                                right: 2,
                                bottom: 0,
                                child: AnimatedOpacity(
                                  duration: KitMotion.duration(
                                    context,
                                    const Duration(milliseconds: 150),
                                  ),
                                  opacity: _isHovered ? 0.0 : 1.0,
                                  child: SizedBox(
                                    height: 4,
                                    child: CustomPaint(
                                      painter: _TahoeTickDotsPainter(
                                        color: fg.withValues(alpha: 0.30),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              KitSlider(
                                value: level,
                                height: 18,
                                enabled: true,
                                showKnob: _isHovered,
                                onChangeStart: snap.onChangeStart,
                                onChanged: snap.onChanged ?? (_) {},
                                onChangeEnd: snap.onChangeEnd,
                              ),
                            ],
                          ),
                        ),
                        if (snap.trailingIcon != null) ...<Widget>[
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 18,
                            child: Center(
                              child: snap.kind == BarHudKind.brightness
                                  ? AnimatedBrightnessGlyph(
                                      level: 0.55 + level * 0.45,
                                      size: 16.5,
                                      color: fg.withValues(alpha: 0.96),
                                    )
                                  : BarGlyph(
                                      snap.trailingIcon!,
                                      size: 15.5,
                                      color: fg.withValues(alpha: 0.94),
                                    ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      capsule = _buildBadgeCapsule(
        context,
        snap: snap,
        theme: theme,
        style: style,
        material: material,
        dark: dark,
        fg: fg,
        dim: dim,
      );
    }

    return MouseRegion(
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: Padding(
        padding: EdgeInsets.only(top: widget.closePad, left: widget.closePad),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            capsule,
            _buildCloseOverlayButton(context, dark: dark),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeCapsule(
    BuildContext context, {
    required BarHudSnapshot snap,
    required ShellThemeData theme,
    required KitStyle style,
    required KitMaterial material,
    required bool dark,
    required Color fg,
    required Color dim,
  }) {
    final badgeAccent = snap.accent ?? style.accent(theme);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      child: KitGlass(
        material: material,
        radius: style.outer(theme, 28),
        fill: material.fill.fixed
            ? null
            : style.panelFill(theme.panelColor(theme.colors.panelBackground)),
        elevation: 1.0,
        tier: KitTier.popover,
        fade: widget.fade,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeAccent.withValues(alpha: dark ? 0.28 : 0.22),
                  borderRadius: style.disc(28),
                ),
                child: BarGlyph(snap.leadingIcon, size: 14, color: badgeAccent),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      snap.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fg,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (snap.subtitle != null)
                      Text(
                        snap.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          color: dim,
                          decoration: TextDecoration.none,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCloseOverlayButton(BuildContext context, {required bool dark}) {
    final closeBg = _closeHover
        ? (dark ? const Color(0xff4a4a50) : const Color(0xffffffff))
        : (dark ? const Color(0xee38383d) : const Color(0xf0ededf0));
    final closeFg = dark ? const Color(0xddffffff) : const Color(0xaa1c1c1e);
    return Positioned(
      top: -4,
      left: -4,
      child: IgnorePointer(
        ignoring: !_isHovered,
        child: AnimatedOpacity(
          duration: KitMotion.duration(
            context,
            const Duration(milliseconds: 150),
          ),
          opacity: _isHovered ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: KitMotion.duration(
              context,
              const Duration(milliseconds: 170),
            ),
            curve: Curves.easeOutCubic,
            scale: _isHovered ? 1.0 : 0.72,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _closeHover = true),
              onExit: (_) => setState(() => _closeHover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: closeBg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dark
                          ? const Color(0x38ffffff)
                          : const Color(0x24000000),
                      width: 0.65,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x30000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(Icons.close_rounded, size: 13, color: closeFg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TahoeTickDotsPainter extends CustomPainter {
  const _TahoeTickDotsPainter({required this.color});

  final Color color;
  static const int _count = 16;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final paint = Paint()..color = color;
    final cy = size.height / 2;
    const r = 1.05;
    final span = size.width - r * 2;
    for (var i = 0; i < _count; i++) {
      final x = r + span * (i / (_count - 1));
      canvas.drawCircle(Offset(x, cy), r, paint);
    }
  }

  @override
  bool shouldRepaint(_TahoeTickDotsPainter old) => old.color != color;
}
