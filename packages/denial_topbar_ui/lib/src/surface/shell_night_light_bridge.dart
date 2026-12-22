import 'dart:async';

import 'package:denial_flutter_sdk/settings.dart'
    show
        ShellNightLightSchedule,
        ShellNightLightSettings,
        settingsStoreProvider,
        shellSettingsProvider;
import 'package:denial_services/night_light.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bridges [NightLight] directly to Denial 0.7.7's native `display.nightLight`
/// settings document so Control Center, Dux, Plasma, GNOME, COSMIC, Noctalia,
/// and Denial Settings share one authoritative state with smooth flip-driven
/// gamma/CTM fades and zero `.cube` LUT double-tinting.
class ShellNightLightBridge {
  ShellNightLightBridge({
    required this.ref,
    required this.isMounted,
  });

  final WidgetRef ref;
  final bool Function() isMounted;

  ProviderSubscription<ShellNightLightSettings>? _sub;

  void start() {
    NightLight.ensureHydrated();
    NightLight.attachNativeBackend(_applyNativeConfig);
    _mirrorNative(ref.read(shellSettingsProvider).display.nightLight);
    _sub = ref.listenManual<ShellNightLightSettings>(
      shellSettingsProvider.select((s) => s.display.nightLight),
      (_, next) {
        if (!isMounted()) return;
        _mirrorNative(next);
      },
    );
    unawaited(NightLight.clearLegacyLutIfOwned());
  }

  void dispose() {
    _sub?.close();
    _sub = null;
    NightLight.detachNativeBackend(_applyNativeConfig);
  }

  void _mirrorNative(ShellNightLightSettings native) {
    final start = NightLightSchedule.tryParseTime(native.from);
    final end = NightLightSchedule.tryParseTime(native.to);
    final currentSched = NightLight.schedule.value;
    final mirroredSchedule = NightLightSchedule(
      enabled: native.schedule != ShellNightLightSchedule.always,
      startHour: start?.$1 ?? currentSched.startHour,
      startMinute: start?.$2 ?? currentSched.startMinute,
      endHour: end?.$1 ?? currentSched.endHour,
      endMinute: end?.$2 ?? currentSched.endMinute,
    );
    NightLight.syncFromNative(
      enabled: native.enabled,
      kelvin: nightLightWarmthToKelvin(native.warmth),
      schedule: mirroredSchedule,
    );
  }

  Future<bool> _applyNativeConfig(NightLightConfig cfg) async {
    if (!isMounted()) return false;
    final currentSettings = ref.read(shellSettingsProvider);
    final currentNl = currentSettings.display.nightLight;
    final nextWarmth = nightLightKelvinToWarmth(cfg.kelvin);
    final nextFrom = cfg.schedule.startTimeString;
    final nextTo = cfg.schedule.endTimeString;
    final nextSchedule = cfg.schedule.enabled
        ? (currentNl.schedule == ShellNightLightSchedule.sun &&
                  nextFrom == currentNl.from &&
                  nextTo == currentNl.to
              ? ShellNightLightSchedule.sun
              : ShellNightLightSchedule.times)
        : ShellNightLightSchedule.always;

    final onlyToggleChanged =
        (nextWarmth - currentNl.warmth).abs() < 0.004 &&
        nextSchedule == currentNl.schedule &&
        nextFrom == currentNl.from &&
        nextTo == currentNl.to;

    final notifier = ref.read(shellSettingsProvider.notifier);
    if (onlyToggleChanged) {
      notifier.setNightLight(cfg.enabled);
      return true;
    }

    final nextNl = ShellNightLightSettings(
      enabled: cfg.enabled,
      schedule: nextSchedule,
      from: nextFrom,
      to: nextTo,
      warmth: nextWarmth,
    );
    if (cfg.enabled != currentNl.enabled) {
      notifier.setNightLight(cfg.enabled);
    }
    try {
      await ref.read(settingsStoreProvider).write(
        currentSettings.copyWith(
          display: currentSettings.display.copyWith(nightLight: nextNl),
        ),
      );
      return true;
    } on Object {
      return false;
    }
  }
}
