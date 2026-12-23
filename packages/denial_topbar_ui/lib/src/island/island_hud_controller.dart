import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/launcher_entry_bus.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import '../l10n.dart';
import '../panels/popovers.dart' show audioLevelStateProvider;
import '../surface/display_brightness_helper.dart';
import '../surface/shell_notification_banner_host.dart'
    show selectLiveNotificationForIsland;
import '../surface/shell_top_right_stack.dart'
    show
        BatteryThresholdEvent,
        SystemStatusCategory,
        SystemStatusDebouncer,
        bluetoothIconForCategory,
        checkBatteryThresholdEvent,
        doesOpenPanelBlockIslandHud,
        doesOpenPanelBlockIslandStatus,
        formatBluetoothStatusTitle,
        readBluezDeviceBatteryPercent,
        resolveBluetoothDeviceCategory,
        shellSystemStatusPrefs;
import 'island_skin.dart';
import 'island_timer.dart';

/// Shared geometry and timing constants for the Dynamic Island.
abstract final class IslandMetrics {
  static const double rest = 58;
  static const double media = 126;
  static const double hud = 188;
  static const double charging = 176;
  static const double timer = 104;
  static const double progress = 92;
  static const double gap = 6;
  static const double textMin = 150;
  static const double textMax = 280;
  static const double cover = 20;
  static const double bigCover = 60;
  static const double pad = 18;
  static const Duration chargeHold = Duration(seconds: 3);
  static const Duration lowHold = Duration(seconds: 5);

  /// How far the pill leans towards a pointer at its edge.
  static const double leanX = 6.5;
  static const double leanY = 5.2;
  static const Duration trackHold = Duration(seconds: 3);
  static const Duration settle = Duration(seconds: 6);
  static const Duration mediaPauseGrace = Duration(milliseconds: 4500);
  static const Duration minPreviewHold = Duration(milliseconds: 420);

  /// How many reporting applications the progress card lists.
  static const int progressRows = 3;
}

/// Customizable quick-action ids for the resting Island home card.
const List<String> defaultIslandHomeActions = <String>[
  'dnd',
  'cc',
  'nc',
  'search',
];

const List<(String, String)> islandHomeActionCatalog = <(String, String)>[
  ('dnd', 'Focus'),
  ('cc', 'Control Centre'),
  ('nc', 'Notifications'),
  ('search', 'Search'),
  ('screenshot', 'Screenshot'),
  ('recording', 'Screen Recording'),
  ('night', 'Night Light'),
  ('dark', 'Dark Mode'),
  ('lock', 'Lock Screen'),
];

List<String> _readIslandHomeActions() {
  final raw = kitStore.read()['islandHomeActions'];
  if (raw is List) {
    final valid = <String>{for (final item in islandHomeActionCatalog) item.$1};
    final parsed = <String>[
      for (final id in raw)
        if (id is String && valid.contains(id)) id,
    ];
    if (parsed.isNotEmpty) return parsed.take(5).toList();
  }
  return defaultIslandHomeActions;
}

/// Persisted list of quick-action ids shown on `IslandHomeCard`, hydrated once
/// at initialization so `build()` never performs I/O or mutates a notifier.
final ValueNotifier<List<String>> islandHomeActions =
    ValueNotifier<List<String>>(_readIslandHomeActions());

void ensureIslandHomeActionsLoaded() {
  // Touch the lazy global once so startup hydration is deterministic without
  // mutating ValueNotifier state during widget build.
  islandHomeActions.value;
}

void setIslandHomeActions(List<String> ids) {
  final next = ids.isEmpty
      ? defaultIslandHomeActions
      : ids.take(5).toList(growable: false);
  islandHomeActions.value = next;
  kitStore.put('islandHomeActions', next);
}

String? _readIslandHomeModuleId() {
  final raw = kitStore.read()['islandHomeModuleId'];
  return raw is String && raw.trim().isNotEmpty ? raw.trim() : null;
}

/// Optional custom `KitModSpec` id replacing `IslandHomeCard` when the resting
/// Dynamic Island expands (`null` uses the built-in home card).
final ValueNotifier<String?> islandHomeModuleId = ValueNotifier<String?>(
  _readIslandHomeModuleId(),
);

void setIslandHomeModuleId(String? id) {
  final cleaned = id == null || id.trim().isEmpty ? null : id.trim();
  islandHomeModuleId.value = cleaned;
  kitStore.put('islandHomeModuleId', cleaned);
}

/// Whether the battery is low enough, and unplugged, to say so in red.
bool islandIsBatteryLow(bool plugged, int? charge) =>
    !plugged && charge != null && charge <= 20;

double islandTimerFraction(DateTime now) {
  final total = islandTimer.total.inMilliseconds;
  if (total <= 0) return 0;
  return islandTimer.remaining(now).inMilliseconds / total;
}

String islandAppLabel(WidgetRef ref, ShellServices services, String id) {
  for (final application in ref.read(services.applications)) {
    final match = application.id == id || application.appId == id;
    if (match && application.name.isNotEmpty) return application.name;
  }
  return id.split('.').last;
}

/// Applications publishing a progress, by desktop id as they spell it.
Map<String, double> islandLauncherProgress(WidgetRef ref) {
  final bus = ref.read(launcherEntriesProvider.notifier);
  return <String, double>{
    for (final entry in ref.watch(launcherEntriesProvider).entries)
      bus.desktopId(entry.key): ?entry.value.shownProgress,
  };
}

/// Coordinates transient HUD, status, scroll/scrubbing, battery, and provider
/// listeners for `Island`.
class IslandHudController {
  IslandHudController({
    required this.isMounted,
    required this.onShow,
    required this.onSync,
    required this.onSetOpen,
    required this.onTurn,
    required this.onRequestState,
    required this.onHudEdgeBump,
    required this.onHudEdgeRelease,
    required this.getHudEdgeTarget,
  });

  final bool Function() isMounted;
  final void Function(IslandKind kind, String id, Duration hold) onShow;
  final VoidCallback onSync;
  final void Function(bool open) onSetOpen;
  final void Function(int step) onTurn;
  final VoidCallback onRequestState;
  final void Function(int edgeDir, bool isFreshHit) onHudEdgeBump;
  final VoidCallback onHudEdgeRelease;
  final double Function() getHudEdgeTarget;

  final DateTime born = DateTime.now();
  late final IslandLevelGate volumeGate = IslandLevelGate(born: born);
  late final IslandLevelGate brightnessGate = IslandLevelGate(born: born);

  IconData hudIcon = BarIcons.volumeUp;
  bool hudIsBrightness = false;
  bool hudMuted = false;
  double hudLevel = 0;
  int hudTurn = 1;
  int _hudEdgeHeld = 0;
  DateTime? _hudEdgeLastHitAt;
  Timer? _hudEdgeReleaseTimer;
  bool _hudScrubbing = false;
  DateTime _lastTrackScroll = DateTime(0);

  IconData statusIcon = BarIcons.bellFill;
  Color? statusTint;
  String statusLabel = '';
  String statusDetail = '';

  DateTime? recordingSince;
  DateTime? _timerSeen;
  DateTime? wentBack;
  bool _micWas = false;
  bool? wasPlugged;
  int? _wasCharge;
  int? _lastIslandNoticeId;
  IslandSkin skin = IslandSkin.plain;

  void init() {
    _timerSeen = islandTimer.finishedAt;
  }

  void dispose() {
    _hudEdgeReleaseTimer?.cancel();
  }

  // Which way the track last changed. Going back is remembered for a
  // moment, long enough for the player to answer; anything else is forward.
  int get trackTurn {
    final back = wentBack;
    return back != null &&
            DateTime.now().difference(back) < const Duration(seconds: 3)
        ? -1
        : 1;
  }

  void showHud(IconData icon, double level, BarSettings settings) {
    final isBrightness = icon == BarIcons.sunMaxFill;
    if (doesOpenPanelBlockIslandHud(
      kitOpenPanel.value,
      isVolume: !isBrightness,
      isBrightness: isBrightness,
    )) {
      return;
    }
    final next = level.clamp(0.0, 1.0);
    if (icon == hudIcon && next != hudLevel) {
      hudTurn = next > hudLevel ? 1 : -1;
    }
    hudIcon = icon;
    hudIsBrightness = isBrightness;
    hudMuted =
        !hudIsBrightness &&
        (icon == BarIcons.speakerSlashFill || next <= 0.001);
    hudLevel = next;

    // Boundary rubber-band physics:
    // - Fresh hit at 0% or 100%: ONE restrained, clamped impulse + gentle
    //   elastic tension lean so the pill feels tactile without exploding.
    // - Held key-repeat at boundary: NEVER stack spring velocity or restart
    //   a shake loop; hold steady elastic tension until key release (~190ms
    //   without repeat), then smoothly spring back to rest.
    final edgeDir = next <= 0.001 ? -1 : (next >= 0.999 ? 1 : 0);
    if (edgeDir != 0) {
      final now = DateTime.now();
      final isFreshHit =
          _hudEdgeHeld != edgeDir ||
          _hudEdgeLastHitAt == null ||
          now.difference(_hudEdgeLastHitAt!).inMilliseconds > 320;
      _hudEdgeHeld = edgeDir;
      _hudEdgeLastHitAt = now;
      onHudEdgeBump(edgeDir, isFreshHit);
      _hudEdgeReleaseTimer?.cancel();
      _hudEdgeReleaseTimer = Timer(const Duration(milliseconds: 190), () {
        if (!isMounted()) return;
        _hudEdgeHeld = 0;
        onHudEdgeRelease();
      });
    } else {
      _hudEdgeReleaseTimer?.cancel();
      _hudEdgeReleaseTimer = null;
      if (_hudEdgeHeld != 0 || getHudEdgeTarget() != 0.0) {
        _hudEdgeHeld = 0;
        onHudEdgeRelease();
      }
    }
    onShow(IslandKind.hud, 'level', settings.islandHudHold);
  }

  void startHudScrub(
    WidgetRef ref,
    ShellServices services,
    BarSettings settings,
    int monitorId,
    IslandEngine engine,
    double dx,
    double width,
  ) {
    _hudScrubbing = true;
    engine.hold(DateTime.now());
    if (!hudIsBrightness && ref.read(services.volumeAvailable)) {
      services.beginVolumeInteraction();
    }
    updateHudScrub(ref, services, settings, monitorId, dx, width);
  }

  void updateHudScrub(
    WidgetRef ref,
    ShellServices services,
    BarSettings settings,
    int monitorId,
    double dx,
    double width,
  ) {
    if (width <= 0) return;
    final fraction = (dx / width).clamp(0.0, 1.0);
    if (hudIsBrightness) {
      final layout = ref.read(displayLayoutProvider);
      final output = layout?.outputs
          .where((o) => o.monitorId == monitorId)
          .firstOrNull;
      if (output == null) return;
      final next = fraction.clamp(0.05, 1.0);
      readEffectiveDisplayBrightness(ref, output).setLevel(next);
      showHud(BarIcons.sunMaxFill, next, settings);
    } else {
      if (!ref.read(services.volumeAvailable)) return;
      services.setVolume(fraction);
      showHud(
        fraction <= 0.001
            ? BarIcons.speakerSlashFill
            : (fraction < 0.5 ? BarIcons.speaker1Fill : BarIcons.speaker3Fill),
        fraction,
        settings,
      );
    }
  }

  void endHudScrub(
    WidgetRef ref,
    ShellServices services,
    int monitorId,
    IslandEngine engine,
  ) {
    if (!_hudScrubbing) return;
    _hudScrubbing = false;
    if (hudIsBrightness) {
      final layout = ref.read(displayLayoutProvider);
      final output = layout?.outputs
          .where((o) => o.monitorId == monitorId)
          .firstOrNull;
      if (output != null) {
        readEffectiveDisplayBrightness(ref, output)
            .commitLevel(hudLevel.clamp(0.05, 1.0));
      }
    } else if (ref.read(services.volumeAvailable)) {
      services.commitVolume(hudLevel);
    }
    engine.release(DateTime.now());
    onSync();
  }

  /// Scroll wheel over the collapsed pill performs
  /// [BarSettings.islandScrollAction] (`volume`, `brightness`, `track`, or
  /// `none`) using [BarSettings.islandScrollStep], or adjusts brightness while
  /// Shift is held. Yields to in-island workspace scrolling when the resting
  /// pill is displaying workspace dots.
  void handleScroll(
    PointerScrollEvent event, {
    required WidgetRef ref,
    required ShellServices services,
    required BarSettings settings,
    required int monitorId,
    required IslandEngine engine,
    required bool yields,
    required bool hasWorkspace,
  }) {
    if (engine.expanded || yields) return;
    final action = settings.islandScrollAction;
    if (action == BarIslandScrollAction.none) return;
    final dy = event.scrollDelta.dy;
    if (dy.abs() < 0.1) return;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (!shift &&
        engine.kind == IslandKind.home &&
        hasWorkspace &&
        settings.workspaceScroll) {
      return;
    }

    if (!shift && action == BarIslandScrollAction.track) {
      final now = DateTime.now();
      if (now.difference(_lastTrackScroll) < const Duration(milliseconds: 220)) {
        return;
      }
      _lastTrackScroll = now;
      final commands = ref.read(services.mediaCommands);
      if (dy < 0) {
        wentBack = now;
        unawaited(commands.previous());
      } else {
        wentBack = null;
        unawaited(commands.next());
      }
      return;
    }

    final stepMagnitude = settings.islandScrollStep;
    final step = dy < 0 ? stepMagnitude : -stepMagnitude;
    final useBrightness =
        shift || action == BarIslandScrollAction.brightness;
    if (useBrightness) {
      final layout = ref.read(displayLayoutProvider);
      final output = layout?.outputs
          .where((o) => o.monitorId == monitorId)
          .firstOrNull;
      if (output == null) return;
      final eff = readEffectiveDisplayBrightness(ref, output);
      final cur = eff.level;
      if (cur == null) return;
      final next = (cur + step).clamp(0.05, 1.0);
      eff.setLevel(next);
      eff.commitLevel(next);
      if (settings.activityHud) showHud(BarIcons.sunMaxFill, next, settings);
    } else {
      if (!ref.read(services.volumeAvailable)) return;
      final cur = ref.read(services.volume);
      final next = (cur + step).clamp(0.0, 1.0);
      services.beginVolumeInteraction();
      services.setVolume(next);
      services.commitVolume(next);
      if (settings.activityHud) {
        showHud(
          next <= 0.001
              ? BarIcons.speakerSlashFill
              : (next < 0.5 ? BarIcons.speaker1Fill : BarIcons.speaker3Fill),
          next,
          settings,
        );
      }
    }
  }

  /// A one-line change of state: an icon, what changed, and how.
  void triggerStatus(
    BarSettings settings,
    IconData icon,
    String label, {
    String detail = '',
    Color? tint,
    Duration? hold,
    bool skipSettleGuard = false,
  }) {
    // Sources report their first state as a change while the shell starts.
    if (!skipSettleGuard &&
        DateTime.now().difference(born) < IslandMetrics.settle) {
      return;
    }
    if (doesOpenPanelBlockIslandStatus(kitOpenPanel.value)) return;
    statusIcon = icon;
    statusTint = tint;
    statusLabel = label;
    statusDetail = detail;
    onShow(
      IslandKind.status,
      '$label $detail',
      hold ?? settings.islandStatusHold,
    );
  }

  void handleMicChanged(BuildContext context, BarSettings settings) {
    if (!isMounted()) return;
    final users = micWatch.value;
    final using = users.isNotEmpty;
    if (using != _micWas &&
        settings.activityStatus &&
        shellSystemStatusPrefs.isEnabled(SystemStatusCategory.deviceAndFocus)) {
      triggerStatus(
        settings,
        BarIcons.circleFill,
        using ? users.first : context.tr('Microphone'),
        detail: context.tr(using ? 'Microphone in use' : 'Off'),
        tint: using ? macOrange : skin.dim,
      );
    }
    _micWas = using;
  }

  void handleTimerChanged(BuildContext context, BarSettings settings) {
    if (!isMounted()) return;
    final done = islandTimer.finishedAt;
    if (done != null && done != _timerSeen) {
      _timerSeen = done;
      if (settings.activityTimer) {
        triggerStatus(
          settings,
          BarIcons.timer,
          context.tr('Timer'),
          detail: context.tr('Done'),
          tint: macOrange,
          hold: IslandMetrics.settle,
        );
      }
    }
    onRequestState();
  }

  void handleDebugCommand(List<String> words, BarSettings settings) {
    if (words.isEmpty || !isMounted()) return;
    final number = words.length > 1 ? int.tryParse(words[1]) ?? 0 : 0;
    switch (words.first) {
      case 'island':
        onSetOpen(words.length < 2 || words[1] != 'close');
      case 'timer':
        number > 0
            ? islandTimer.start(Duration(seconds: number), DateTime.now())
            : islandTimer.cancel();
      case 'cycle':
        onTurn(1);
      case 'hud':
        if (words.length >= 2) {
          final kind = words[1];
          final pct = words.length >= 3
              ? (double.tryParse(words[2]) ?? 50).clamp(0.0, 100.0) / 100.0
              : 0.0;
          if (kind == 'brightness') {
            showHud(BarIcons.sunMaxFill, pct, settings);
          } else if (kind == 'mute') {
            showHud(BarIcons.speakerSlashFill, 0.0, settings);
          } else {
            showHud(
              pct <= 0.001
                  ? BarIcons.speakerSlashFill
                  : (pct < 0.5 ? BarIcons.speaker1Fill : BarIcons.speaker3Fill),
              pct,
              settings,
            );
          }
        }
    }
  }

  final SystemStatusDebouncer _statusDebouncer = SystemStatusDebouncer();

  void attachListeners(
    BuildContext context,
    WidgetRef ref, {
    required ShellServices services,
    required BarSettings settings,
    required int monitorId,
    required IslandEngine engine,
  }) {
    ref.listen<BluetoothState>(bluetoothProvider, (previous, next) {
      if (!settings.activityStatus ||
          !shellSystemStatusPrefs.isEnabled(SystemStatusCategory.bluetooth) ||
          previous == null) {
        return;
      }
      if (previous.initializing || !previous.available) return;
      final before = <String>{
        for (final device in previous.devices)
          if (device.connected) device.address,
      };
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      for (final device in next.devices) {
        if (device.connected == before.contains(device.address)) continue;
        if (!_statusDebouncer.shouldEmit(
          'bt:${device.address}',
          connected: device.connected,
          nowMs: nowMs,
        )) {
          continue;
        }
        final icon = bluetoothIconForCategory(
          resolveBluetoothDeviceCategory(icon: device.icon, name: device.name),
        );
        final fallback = context.tr('Bluetooth');
        final detail = context.tr(
          device.connected ? 'Connected' : 'Disconnected',
        );
        final tint = device.connected ? macBlue : skin.dim;
        final baseLabel = formatBluetoothStatusTitle(
          name: device.name,
          fallbackTitle: fallback,
        );
        // Show immediately (0ms latency) even if Control Center / Bluetooth
        // popover / Spotlight is open, then enrich with Battery1 % in-place.
        triggerStatus(
          settings,
          icon,
          baseLabel,
          detail: detail,
          tint: tint,
          skipSettleGuard: true,
        );
        if (device.connected && device.objectPath.isNotEmpty) {
          unawaited(
            readBluezDeviceBatteryPercent(device.objectPath).then((pct) {
              if (!isMounted() || pct == null) return;
              if (statusLabel == baseLabel && statusDetail == detail) {
                statusLabel = formatBluetoothStatusTitle(
                  name: device.name,
                  batteryPercent: pct,
                  fallbackTitle: fallback,
                );
                onRequestState();
              }
            }),
          );
        }
        break;
      }
    });
    ref.listen<String?>(services.connectedWifi.select((wifi) => wifi?.ssid), (
      previous,
      next,
    ) {
      if (!settings.activityStatus ||
          !shellSystemStatusPrefs.isEnabled(SystemStatusCategory.wifi)) {
        return;
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (next != null) {
        if (!_statusDebouncer.shouldEmit(
          'wifi:$next',
          connected: true,
          nowMs: nowMs,
        )) {
          return;
        }
        triggerStatus(
          settings,
          BarIcons.wifi,
          next,
          detail: context.tr('Connected'),
          tint: macBlue,
        );
      } else if (previous != null) {
        if (!_statusDebouncer.shouldEmit(
          'wifi:$previous',
          connected: false,
          nowMs: nowMs,
        )) {
          return;
        }
        triggerStatus(
          settings,
          BarIcons.wifiSlash,
          previous,
          detail: context.tr('Disconnected'),
          tint: skin.dim,
        );
      }
    });
    ref.listen<bool>(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
      (previous, next) {
        if (!settings.activityStatus ||
            !shellSystemStatusPrefs.isEnabled(
              SystemStatusCategory.deviceAndFocus,
            ) ||
            previous == null) {
          return;
        }
        triggerStatus(
          settings,
          next ? BarIcons.moonFill : BarIcons.moon,
          context.tr('Focus'),
          detail: context.tr(next ? 'On' : 'Off'),
          tint: next ? macPurple : skin.dim,
        );
      },
    );
    ref.listen<bool>(
      screenRecordingProvider.select((state) => state.recording),
      (previous, next) {
        if (!settings.activityRecording || previous != true || next) return;
        triggerStatus(
          settings,
          BarIcons.circleFill,
          context.tr('Screen Recording'),
          detail: context.tr('Stopped'),
          tint: macRed,
        );
      },
    );
    ref.listen<MprisPlaybackState?>(
      services.media.select((value) => value.value),
      (previous, next) {
        final playing = settings.activityMedia && (next?.playing ?? false);
        final title = next?.title ?? '';
        if (playing &&
            previous != null &&
            previous.title.isNotEmpty &&
            title.isNotEmpty &&
            previous.title != title) {
          onShow(IslandKind.track, title, IslandMetrics.trackHold);
        }
      },
    );
    ref.listen<
      ({
        Map<int, DesktopNotification> active,
        List<int> queue,
        Set<int> pending,
        bool dnd,
      })
    >(
      desktopNotificationsProvider.select(
        (state) => (
          active: state.active,
          queue: state.bannerQueue,
          pending: state.pendingDismissals,
          dnd: state.doNotDisturb,
        ),
      ),
      (previous, next) {
        final now = DateTime.now();
        final selected = selectLiveNotificationForIsland(
          active: next.active,
          bannerQueue: next.queue,
          pendingDismissals: next.pending,
          doNotDisturb: next.dnd,
          barSettings: settings,
        );
        if (selected == null) {
          _lastIslandNoticeId = null;
          engine.end(IslandKind.notice, now);
          onSync();
          return;
        }
        if (selected.id != _lastIslandNoticeId) {
          _lastIslandNoticeId = selected.id;
          onShow(
            IslandKind.notice,
            '${selected.id}',
            settings.islandNoticeHold,
          );
        }
      },
    );
    // Both levels go through a gate, fed even while the HUD is off so it
    // always knows the last real level. A source's first value, and what it
    // reports while it starts over, is not a change the user made.
    // While no audio service has reported, the level is a placeholder 0;
    // the gate is told there is none, so the first real one is not news.
    ref.listen<bool>(services.volumeAvailable, (previous, next) {
      if (!next) volumeGate.feed(null, DateTime.now());
    });
    ref.listen<double>(services.volume, (previous, next) {
      if (!ref.read(services.volumeAvailable)) {
        volumeGate.feed(null, DateTime.now());
        return;
      }
      final changed = volumeGate.feed(next, DateTime.now(), from: previous);
      if (!changed || !settings.activityHud) return;
      showHud(
        next <= 0.001
            ? BarIcons.speakerSlashFill
            : (next < 0.5 ? BarIcons.speaker1Fill : BarIcons.speaker3Fill),
        next,
        settings,
      );
    });
    ref.listen<AsyncValue<AudioLevelState>>(audioLevelStateProvider, (
      prevAsync,
      nextAsync,
    ) {
      final state = nextAsync.value;
      if (state == null || state.completesRead || !settings.activityHud) return;
      final prevMuted = prevAsync?.value?.muted;
      final mutedChanged = prevMuted != null && prevMuted != state.muted;
      if (state.fromKey || mutedChanged) {
        final effective = state.muted ? 0.0 : state.level;
        showHud(
          state.muted || effective <= 0.001
              ? BarIcons.speakerSlashFill
              : (effective < 0.5
                    ? BarIcons.speaker1Fill
                    : BarIcons.speaker3Fill),
          effective,
          settings,
        );
      }
    });
    // The brightness provider starts over at a placeholder level whenever
    // the display layout changes, a workspace switch included, then reads
    // the backlight again, and the compositor may echo the level once more
    // after that, rounded differently. The gate keeps the level it trusted
    // before the reload and stays quiet until the source has settled.
    ref.listen<int>(
      services.workspace(monitorId).select((w) => w.active),
      (prev, next) {
        if (prev != null && prev != next) {
          brightnessGate.suppress(
            DateTime.now(),
            const Duration(milliseconds: 2200),
          );
        }
      },
    );
    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (state) => (
          level: state.levels[monitorId],
          loading: state.loading.contains(monitorId),
        ),
      ),
      (previous, next) {
        final changed = brightnessGate.feed(
          next.level,
          DateTime.now(),
          from: previous == null || previous.loading ? null : previous.level,
          loading: next.loading,
        );
        final level = next.level;
        if (!changed || level == null || !settings.activityHud) return;
        showHud(BarIcons.sunMaxFill, level, settings);
      },
    );
    ref.listen<double?>(
      displaySoftwareDimmingProvider.select((s) => s.levels[monitorId]),
      (previous, next) {
        if (ref.read(displayBrightnessProvider).levels[monitorId] != null) {
          return;
        }
        final changed = brightnessGate.feed(
          next,
          DateTime.now(),
          from: previous,
        );
        if (changed && next != null && settings.activityHud) {
          showHud(BarIcons.sunMaxFill, next, settings);
        }
      },
    );
  }

  bool checkBatteryState(
    WidgetRef ref,
    ShellServices services,
    BarSettings settings,
  ) {
    final battery = ref.watch(services.battery);
    final onBattery = ref.watch(
      upowerProvider.select((state) => state.snapshot?.onBattery),
    );
    final plugged = battery.charging || onBattery == false;
    final powerAllowed =
        settings.activityCharging &&
        shellSystemStatusPrefs.isEnabled(SystemStatusCategory.power);
    if (wasPlugged != null && wasPlugged != plugged && powerAllowed) {
      final nowPlugged = plugged;
      scheduleMicrotask(() {
        if (isMounted()) {
          onShow(IslandKind.charging, '$nowPlugged', IslandMetrics.chargeHold);
        }
      });
    }
    wasPlugged = plugged;
    final charge = battery.capacity;
    final before = _wasCharge;
    _wasCharge = charge;
    if (powerAllowed) {
      final milestone = checkBatteryThresholdEvent(
        previous: before,
        current: charge,
        plugged: plugged,
      );
      if (milestone != BatteryThresholdEvent.none) {
        final key = switch (milestone) {
          BatteryThresholdEvent.low20 => 'low20',
          BatteryThresholdEvent.low10 => 'low10',
          BatteryThresholdEvent.full => 'full',
          BatteryThresholdEvent.none => '',
        };
        final hold = milestone == BatteryThresholdEvent.full
            ? IslandMetrics.chargeHold
            : IslandMetrics.lowHold;
        scheduleMicrotask(() {
          if (isMounted()) onShow(IslandKind.charging, key, hold);
        });
      }
    }
    return plugged;
  }
}
