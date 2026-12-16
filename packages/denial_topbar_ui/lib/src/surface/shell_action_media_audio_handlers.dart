import 'dart:ui' show Offset;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/kit_mpris.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../shell_power_profiles.dart';

/// Registration callback used by [registerShellMediaAudioActionHandlers].
typedef ShellActionBinder =
    void Function(String id, ShellActionEnvelopeHandler handler);

/// Registers media, lyrics, audio/mic, network, bluetooth, power, display,
/// tray, and notifications canonical `ShellActionEnvelope` handlers.
void registerShellMediaAudioActionHandlers({
  required ShellActionBinder bind,
  required WidgetRef ref,
  required ShellServices services,
  required DisplayOutput output,
  required bool Function() isMounted,
  required void Function(SessionPowerAction action)? openConfirmPower,
  required void Function(WifiNetwork network)? openJoinWifi,
}) {
  var preMuteVolume = 0.5;

  // ---------------------------------------------------------------------------
  // Media & Lyrics
  // ---------------------------------------------------------------------------
  bind('media.play_pause', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final svc = env.stringParam('serviceName');
    if (svc != null) {
      await KitMprisControl.sendCommand(svc, 'PlayPause');
    } else {
      await ref.read(services.mediaCommands).playPause();
    }
    return ShellActionResult.okResult;
  });
  bind('media.next', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final svc = env.stringParam('serviceName');
    if (svc != null) {
      await KitMprisControl.sendCommand(svc, 'Next');
    } else {
      await ref.read(services.mediaCommands).next();
    }
    return ShellActionResult.okResult;
  });
  bind('media.prev', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final svc = env.stringParam('serviceName');
    if (svc != null) {
      await KitMprisControl.sendCommand(svc, 'Previous');
    } else {
      await ref.read(services.mediaCommands).previous();
    }
    return ShellActionResult.okResult;
  });
  bind('media.seek', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final posMs = env.intParam('positionMs', fallbackToArg: true);
    if (posMs == null || posMs < 0) {
      return ShellActionResult.error('missing positionMs');
    }
    final svc = env.stringParam('serviceName');
    final trackId = env.stringParam('trackId');
    if (svc != null && trackId != null) {
      await KitMprisControl.seekTo(
        serviceName: svc,
        trackId: trackId,
        target: Duration(milliseconds: posMs),
      );
    } else {
      await ref
          .read(services.mediaCommands)
          .seek(Duration(milliseconds: posMs));
    }
    return ShellActionResult.okResult;
  });
  bind('media.choose_player', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final svc = env.stringParam('serviceName', fallbackToArg: true);
    await ref.read(services.mediaCommands).choosePlayer(svc);
    return ShellActionResult.okResult;
  });
  bind('media.raise', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final svc =
        env.stringParam('serviceName', fallbackToArg: true) ??
        ref.read(services.media).value?.serviceName;
    if (svc == null || svc.isEmpty) {
      return ShellActionResult.error('no active player');
    }
    await KitMprisControl.raise(svc);
    return ShellActionResult.okResult;
  });
  bind('lyrics.refresh', (_) async {
    await shellLyricService.refresh();
    return ShellActionResult.okResult;
  });

  // ---------------------------------------------------------------------------
  // Audio & Microphone
  // ---------------------------------------------------------------------------
  bind('audio.set_volume', (env) {
    if (!isMounted() || !ref.read(services.volumeAvailable)) {
      return ShellActionResult.error('audio unavailable');
    }
    final raw = env.doubleParam('volume', fallbackToArg: true);
    if (raw == null) return ShellActionResult.error('missing volume');
    final next = (raw > 1.0 ? raw / 100.0 : raw).clamp(0.0, 1.0).toDouble();
    services.beginVolumeInteraction();
    services.setVolume(next);
    services.commitVolume(next);
    return ShellActionResult.okResult;
  });
  bind('audio.adjust_volume', (env) {
    if (!isMounted() || !ref.read(services.volumeAvailable)) {
      return ShellActionResult.error('audio unavailable');
    }
    final deltaPct = env.doubleParam('delta', fallbackToArg: true) ?? 5.0;
    final next = (ref.read(services.volume) + deltaPct / 100.0)
        .clamp(0.0, 1.0)
        .toDouble();
    services.beginVolumeInteraction();
    services.setVolume(next);
    services.commitVolume(next);
    return ShellActionResult.okResult;
  });
  bind('system.volume_up', (_) {
    if (!isMounted() || !ref.read(services.volumeAvailable)) {
      return ShellActionResult.error('audio unavailable');
    }
    final s = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final next = (ref.read(services.volume) + s.statusScrollVolumeStep)
        .clamp(0.0, 1.0)
        .toDouble();
    services.beginVolumeInteraction();
    services.setVolume(next);
    services.commitVolume(next);
    return ShellActionResult.okResult;
  });
  bind('system.volume_down', (_) {
    if (!isMounted() || !ref.read(services.volumeAvailable)) {
      return ShellActionResult.error('audio unavailable');
    }
    final s = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final next = (ref.read(services.volume) - s.statusScrollVolumeStep)
        .clamp(0.0, 1.0)
        .toDouble();
    services.beginVolumeInteraction();
    services.setVolume(next);
    services.commitVolume(next);
    return ShellActionResult.okResult;
  });
  bind('audio.toggle_mute', (env) {
    if (!isMounted() || !ref.read(services.volumeAvailable)) {
      return ShellActionResult.error('audio unavailable');
    }
    final explicit = env.boolParam('muted', fallbackToArg: true);
    if (explicit != null) {
      services.setMuted(explicit);
      return ShellActionResult.okResult;
    }
    final curMuted = ref.read(services.muted);
    final curVol = ref.read(services.volume);
    if (curMuted) {
      services.setMuted(false);
      if (curVol <= 0.001) {
        final restore = preMuteVolume > 0.05 ? preMuteVolume : 0.5;
        services.beginVolumeInteraction();
        services.setVolume(restore);
        services.commitVolume(restore);
      }
    } else {
      if (curVol > 0.001) preMuteVolume = curVol;
      services.setMuted(true);
    }
    return ShellActionResult.okResult;
  });
  bind('audio.select_output', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final name = env.stringParam('name', fallbackToArg: true);
    if (name == null) return ShellActionResult.error('missing output name');
    ref.read(audioDevicesProvider.notifier).select(name);
    return ShellActionResult.okResult;
  });
  bind('audio.app_set_volume', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final streamId = env.intParam('streamId');
    final vol = env.doubleParam('volume');
    if (streamId == null || vol == null) {
      return ShellActionResult.error('missing streamId or volume');
    }
    final norm = (vol > 1.0 ? vol / 100.0 : vol).clamp(0.0, 1.0).toDouble();
    ref.read(appAudioProvider.notifier).commitVolume(streamId, norm);
    return ShellActionResult.okResult;
  });
  bind('audio.app_toggle_mute', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final streamId = env.intParam('streamId', fallbackToArg: true);
    if (streamId == null) return ShellActionResult.error('missing streamId');
    final explicit = env.boolParam('muted');
    final cur = ref
        .read(appAudioProvider)
        .streams
        .where((s) => s.id == streamId)
        .firstOrNull;
    ref
        .read(appAudioProvider.notifier)
        .setMuted(streamId, explicit ?? !(cur?.muted ?? false));
    return ShellActionResult.okResult;
  });
  bind('audio.app_route', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final streamId = env.intParam('streamId');
    final outName = env.stringParam('outputName');
    if (streamId == null || outName == null) {
      return ShellActionResult.error('missing streamId or outputName');
    }
    final target = ref
        .read(audioDevicesProvider)
        .devices
        .where((d) => d.name == outName)
        .firstOrNull;
    if (target == null) return ShellActionResult.error('output not found');
    ref.read(appAudioProvider.notifier).sendTo(streamId, target);
    return ShellActionResult.okResult;
  });
  bind('audio.mic_set_volume', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final vol = env.doubleParam('volume', fallbackToArg: true);
    if (vol == null) return ShellActionResult.error('missing volume');
    final norm = (vol > 1.0 ? vol / 100.0 : vol).clamp(0.0, 1.0).toDouble();
    ref.read(microphonesProvider.notifier).setLevel(norm);
    return ShellActionResult.okResult;
  });
  bind('audio.mic_toggle_mute', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final mic = ref.read(microphonesProvider);
    if (mic == null) return ShellActionResult.error('microphone unavailable');
    final explicit = env.boolParam('muted', fallbackToArg: true);
    ref.read(microphonesProvider.notifier).setMuted(explicit ?? !mic.muted);
    return ShellActionResult.okResult;
  });
  bind('audio.mic_select', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final name = env.stringParam('name', fallbackToArg: true);
    final mic = ref.read(microphonesProvider);
    if (name == null || mic == null) {
      return ShellActionResult.error('missing microphone name');
    }
    final dev = mic.devices.where((d) => d.name == name).firstOrNull;
    if (dev == null) return ShellActionResult.error('microphone not found');
    ref.read(microphonesProvider.notifier).select(dev);
    return ShellActionResult.okResult;
  });

  // ---------------------------------------------------------------------------
  // Network & Bluetooth
  // ---------------------------------------------------------------------------
  bind('network.wifi_toggle', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final cur = ref.read(networkConnectivityProvider).snapshot.wirelessEnabled;
    final next = env.boolParam('enabled', fallbackToArg: true) ?? !cur;
    await ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(next);
    return ShellActionResult.okResult;
  });
  bind('network.airplane_toggle', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final cur = ref.read(airplaneModeProvider).enabled;
    final next = env.boolParam('enabled', fallbackToArg: true) ?? !cur;
    await ref.read(airplaneModeProvider.notifier).setEnabled(next);
    return ShellActionResult.okResult;
  });
  bind('network.wifi_scan', (_) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    await ref.read(networkConnectivityProvider.notifier).scan();
    return ShellActionResult.okResult;
  });
  bind('network.wifi_connect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final ssid = env.stringParam('ssid', fallbackToArg: true);
    if (ssid == null) return ShellActionResult.error('missing ssid');
    final net = ref
        .read(networkConnectivityProvider)
        .snapshot
        .networks
        .where((n) => n.ssid == ssid)
        .firstOrNull;
    if (net == null) return ShellActionResult.error('network not found');
    await ref
        .read(networkConnectivityProvider.notifier)
        .connect(net, password: env.stringParam('password'));
    return ShellActionResult.okResult;
  });
  bind('network.wifi_disconnect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final ssid = env.stringParam('ssid', fallbackToArg: true);
    final snap = ref.read(networkConnectivityProvider).snapshot;
    final net = ssid == null
        ? snap.connectedNetwork
        : snap.networks.where((n) => n.ssid == ssid).firstOrNull;
    if (net == null) return ShellActionResult.error('network not found');
    await ref.read(networkConnectivityProvider.notifier).disconnect(net);
    return ShellActionResult.okResult;
  });
  bind('network.open_join_dialog', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final identity = env.stringParam('identity');
    final ssid = env.stringParam('ssid', fallbackToArg: true);
    if ((identity == null || identity.isEmpty) && ssid == null) {
      return ShellActionResult.error('missing ssid');
    }
    final networks = ref.read(networkConnectivityProvider).snapshot.networks;
    final net =
        (identity != null && identity.isNotEmpty
            ? networks.where((n) => n.identity == identity).firstOrNull
            : null) ??
        (ssid != null
            ? networks.where((n) => n.ssid == ssid).firstOrNull
            : null);
    if (net == null) return ShellActionResult.error('network not found');
    openJoinWifi?.call(net);
    return ShellActionResult.okResult;
  });

  bind('bluetooth.toggle', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final explicit = env.boolParam('powered', fallbackToArg: true);
    final powered = ref.read(bluetoothProvider).powered;
    if (explicit == null || explicit != powered) {
      await ref.read(bluetoothProvider.notifier).togglePower();
    }
    return ShellActionResult.okResult;
  });
  bind('bluetooth.scan', (_) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    await ref.read(bluetoothProvider.notifier).scan();
    return ShellActionResult.okResult;
  });
  bind('bluetooth.connect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final addr = env.stringParam('address', fallbackToArg: true);
    if (addr == null) return ShellActionResult.error('missing address');
    final dev = ref
        .read(bluetoothProvider)
        .devices
        .where((d) => d.address == addr)
        .firstOrNull;
    if (dev == null) return ShellActionResult.error('device not found');
    if (!dev.connected) {
      await ref.read(bluetoothProvider.notifier).toggleConnection(dev);
    }
    return ShellActionResult.okResult;
  });
  bind('bluetooth.disconnect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final addr = env.stringParam('address', fallbackToArg: true);
    if (addr == null) return ShellActionResult.error('missing address');
    final dev = ref
        .read(bluetoothProvider)
        .devices
        .where((d) => d.address == addr)
        .firstOrNull;
    if (dev == null) return ShellActionResult.error('device not found');
    if (dev.connected) {
      await ref.read(bluetoothProvider.notifier).toggleConnection(dev);
    }
    return ShellActionResult.okResult;
  });

  // ---------------------------------------------------------------------------
  // Power, Display, Tray & Notifications
  // ---------------------------------------------------------------------------
  Future<ShellActionResult> setPowerProfile(String raw) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final power = ref.read(desktopPowerModesProvider);
    if (!power.systemAvailable) {
      return ShellActionResult.error('power profile unavailable');
    }
    final available =
        ref.read(availablePowerProfilesProvider).asData?.value ??
        const <String>[];
    final target = switch (raw.trim().toLowerCase()) {
      'performance' || 'high' => PowerProfile.performance,
      'power-saver' || 'powersave' || 'low' || 'saver' =>
        PowerProfile.powerSave,
      'balanced' => PowerProfile.balanced,
      _ => nextAvailablePowerProfile(power.systemProfile, available),
    };
    await ref
        .read(desktopPowerModesProvider.notifier)
        .selectSystemProfile(target);
    return ShellActionResult.okResult;
  }

  bind('power.set_profile', (env) => setPowerProfile(
    env.stringParam('profile', fallbackToArg: true) ?? 'next',
  ));
  bind('system.power_performance', (_) => setPowerProfile('performance'));
  bind('system.power_balanced', (_) => setPowerProfile('balanced'));
  bind('system.power_saver', (_) => setPowerProfile('power-saver'));
  bind('power.set_gpu_preset', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final preset = env.stringParam('preset', fallbackToArg: true);
    if (preset == null) return ShellActionResult.error('missing preset');
    await ref
        .read(desktopPowerModesProvider.notifier)
        .selectGpuPerformancePreset(preset);
    return ShellActionResult.okResult;
  });
  bind('power.set_pbo', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final profile = env.stringParam('profile', fallbackToArg: true);
    if (profile == null) return ShellActionResult.error('missing profile');
    await ref
        .read(desktopPowerModesProvider.notifier)
        .selectPboProfile(profile);
    return ShellActionResult.okResult;
  });
  bind('power.caffeine_toggle', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final sec = env.intParam('durationSec');
    await ref
        .read(caffeineProvider.notifier)
        .toggle(
          duration: sec != null && sec > 0 ? Duration(seconds: sec) : null,
        );
    return ShellActionResult.okResult;
  });
  bind('power.caffeine_set', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final sec = env.intParam('durationSec');
    final enabled = env.boolParam('enabled');
    if (enabled == false) {
      await ref.read(caffeineProvider.notifier).disable();
    } else {
      await ref
          .read(caffeineProvider.notifier)
          .enable(
            duration: sec != null && sec > 0 ? Duration(seconds: sec) : null,
          );
    }
    return ShellActionResult.okResult;
  });
  Future<ShellActionResult> runImmediatePower(
    SessionPowerAction action, {
    bool confirm = false,
  }) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final power = ref.read(sessionPowerProvider.notifier);
    await power.request(action);
    if (confirm) await power.confirm();
    return ShellActionResult.okResult;
  }

  bind('power.lock', (_) => runImmediatePower(SessionPowerAction.lock));
  bind('power.suspend', (_) => runImmediatePower(SessionPowerAction.suspend));
  bind(
    'power.reboot',
    (_) => runImmediatePower(SessionPowerAction.reboot, confirm: true),
  );
  bind(
    'power.poweroff',
    (_) => runImmediatePower(SessionPowerAction.powerOff, confirm: true),
  );
  bind(
    'power.shutdown',
    (_) => runImmediatePower(SessionPowerAction.powerOff, confirm: true),
  );
  bind(
    'power.logout',
    (_) => runImmediatePower(SessionPowerAction.logout, confirm: true),
  );
  bind('power.confirm_action', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final raw = (env.stringParam('action', fallbackToArg: true) ?? '')
        .toLowerCase();
    final action = switch (raw) {
      'reboot' => SessionPowerAction.reboot,
      'shutdown' || 'poweroff' => SessionPowerAction.powerOff,
      'logout' => SessionPowerAction.logout,
      'suspend' || 'sleep' => SessionPowerAction.suspend,
      'lock' => SessionPowerAction.lock,
      _ => null,
    };
    if (action == null) return ShellActionResult.error('unknown power action');
    openConfirmPower?.call(action);
    return ShellActionResult.okResult;
  });

  DisplayOutput resolveTargetOutput(ShellActionEnvelope env) {
    final layout = ref.read(displayLayoutProvider);
    final targetName = env.stringParam('outputName') ?? env.target?.outputName;
    if (targetName != null && targetName.isNotEmpty && layout != null) {
      for (final o in layout.outputs) {
        if (o.name == targetName) return o;
      }
    }
    return layout?.mainOutput ?? output;
  }

  bind('display.set_brightness', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final out = resolveTargetOutput(env);
    final raw = env.doubleParam('level', fallbackToArg: true) ?? 70.0;
    final next = (raw > 1.0 ? raw / 100.0 : raw).clamp(0.05, 1.0).toDouble();
    final ctrl = ref.read(displayBrightnessProvider.notifier);
    ctrl.setLevel(out, next);
    ctrl.commitLevel(out, next);
    return ShellActionResult.okResult;
  });
  bind('display.adjust_brightness', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final out = resolveTargetOutput(env);
    final cur =
        ref.read(displayBrightnessProvider).levels[out.monitorId] ?? 1.0;
    final delta = env.doubleParam('delta', fallbackToArg: true) ?? 5.0;
    final next = (cur + delta / 100.0).clamp(0.05, 1.0).toDouble();
    final ctrl = ref.read(displayBrightnessProvider.notifier);
    ctrl.setLevel(out, next);
    ctrl.commitLevel(out, next);
    return ShellActionResult.okResult;
  });
  bind('display.toggle_night_light', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final explicit = env.boolParam('enabled', fallbackToArg: true);
    if (explicit == null || explicit != NightLight.enabled.value) {
      await NightLight.toggle();
    }
    return ShellActionResult.okResult;
  });
  bind('display.toggle_dark_mode', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
    final next = env.boolParam('enabled', fallbackToArg: true) ?? !cur;
    setKitSystemDarkMode(ref, next);
    return ShellActionResult.okResult;
  });

  bind('tray.activate', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.stringParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing tray id');
    final item = ref.read(systemTrayProvider).where((i) => i.id == id).firstOrNull;
    if (item == null) return ShellActionResult.error('tray item not found');
    await ref.read(systemTrayProvider.notifier).invoke(
      item,
      SystemTrayAction.activate,
      Offset(env.doubleParam('x') ?? 0, env.doubleParam('y') ?? 0),
    );
    return ShellActionResult.okResult;
  });
  bind('tray.secondary_activate', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.stringParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing tray id');
    final item = ref.read(systemTrayProvider).where((i) => i.id == id).firstOrNull;
    if (item == null) return ShellActionResult.error('tray item not found');
    await ref.read(systemTrayProvider.notifier).invoke(
      item,
      SystemTrayAction.secondaryActivate,
      Offset(env.doubleParam('x') ?? 0, env.doubleParam('y') ?? 0),
    );
    return ShellActionResult.okResult;
  });
  bind('tray.activate_menu_entry', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.stringParam('id');
    final entryId = env.intParam('entryId');
    if (id == null || entryId == null) {
      return ShellActionResult.error('missing id or entryId');
    }
    final item = ref.read(systemTrayProvider).where((i) => i.id == id).firstOrNull;
    if (item == null) return ShellActionResult.error('tray item not found');
    await ref.read(systemTrayProvider.notifier).activateMenuEntry(item, entryId);
    return ShellActionResult.okResult;
  });
  bind('tray.open_search', (_) {
    shellSurfaceRuntime.trayState().openSearch();
    return ShellActionResult.okResult;
  });

  bind('notifications.toggle_dnd', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final explicit = env.boolParam('enabled', fallbackToArg: true);
    final ctrl = ref.read(desktopNotificationsProvider.notifier);
    if (explicit != null) {
      ctrl.setDoNotDisturb(explicit);
    } else {
      ctrl.toggleDoNotDisturb();
    }
    return ShellActionResult.okResult;
  });
  bind('notifications.mark_all_read', (_) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    ref.read(desktopNotificationsProvider.notifier).markAllRead();
    return ShellActionResult.okResult;
  });
  bind('notifications.clear_all', (_) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    ref.read(desktopNotificationsProvider.notifier).clearAll();
    return ShellActionResult.okResult;
  });
  bind('notifications.dismiss', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.intParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing notification id');
    ref.read(desktopNotificationsProvider.notifier).dismissFromHistory(id);
    return ShellActionResult.okResult;
  });
  bind('notifications.dismiss_group', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final key = env.stringParam('groupKey', fallbackToArg: true);
    if (key == null) return ShellActionResult.error('missing groupKey');
    ref.read(desktopNotificationsProvider.notifier).dismissGroupFromHistory(key);
    return ShellActionResult.okResult;
  });
  bind('notifications.invoke_action', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.intParam('id');
    final actionKey = env.stringParam('actionKey');
    if (id == null || actionKey == null) {
      return ShellActionResult.error('missing id or actionKey');
    }
    ref.read(desktopNotificationsProvider.notifier).invokeAction(id, actionKey);
    return ShellActionResult.okResult;
  });
  bind('notifications.open_default', (env) {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.intParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing id');
    ref.read(desktopNotificationsProvider.notifier).invokeDefaultAction(id);
    return ShellActionResult.okResult;
  });
}
