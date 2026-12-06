import 'dart:async';
import 'dart:ui' show Offset;

import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_mpris.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../tray_fold_bar.dart';
import '../panels/weather_widget.dart' show setWidgetWeatherCity;

/// Host UI callbacks needed by modal/dialog/navigation actions registered in
/// [ShellActionHandlersHost]. Kept strictly at Layer 4 so Layer 2/3 remain
/// pure JSON.
class ShellActionUiHooks {
  const ShellActionUiHooks({
    required this.stepWorkspace,
    required this.openSettings,
    required this.applyPreset,
    this.openAbout,
    this.openWidgetGallery,
    this.openForceQuit,
    this.openConfirmPower,
    this.openJoinWifi,
    this.openDeclarativeSurface,
    this.exportPalette,
  });

  final void Function(int delta) stepWorkspace;
  final void Function({String? pageId}) openSettings;
  final void Function(ShellPreset preset) applyPreset;
  final void Function()? openAbout;
  final void Function()? openWidgetGallery;
  final void Function()? openForceQuit;
  final void Function(SessionPowerAction action)? openConfirmPower;
  final void Function(WifiNetwork network)? openJoinWifi;
  final bool Function(String surfaceId)? openDeclarativeSurface;
  final void Function()? exportPalette;
}

/// Registers the canonical §4.2 [ShellActionEnvelope] handler table onto
/// [shellActions] for the active Denial shell host, cleanly unregistering by
/// handler identity on dispose so multi-output or hot-reload turnovers never
/// clobber newer registrations.
class ShellActionHandlersHost {
  ShellActionHandlersHost({
    required this.ref,
    required this.services,
    required this.output,
    required this.isMounted,
    required this.hooks,
    ShellActionDispatcher? dispatcher,
  }) : _dispatcher = dispatcher ?? shellActions;

  final WidgetRef ref;
  final ShellServices services;
  final DisplayOutput output;
  final bool Function() isMounted;
  final ShellActionUiHooks hooks;
  final ShellActionDispatcher _dispatcher;

  final Map<String, ShellActionEnvelopeHandler> _registered =
      <String, ShellActionEnvelopeHandler>{};
  double _preMuteVolume = 0.5;

  void _bind(String id, ShellActionEnvelopeHandler handler) {
    _registered[id] = handler;
    _dispatcher.registerHandler(id, handler);
  }

  void registerAll() {
    if (_registered.isNotEmpty) return;

    // -------------------------------------------------------------------------
    // Surface lifecycle
    // -------------------------------------------------------------------------
    _bind('surface.close', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      closeKitPanel();
      return ShellActionResult.okResult;
    });
    _bind('surface.open', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final sid = env.stringParam('surfaceId', fallbackToArg: true);
      if (sid == null) return ShellActionResult.error('missing surfaceId');
      final opened = hooks.openDeclarativeSurface?.call(sid) ?? false;
      return opened
          ? ShellActionResult.okResult
          : ShellActionResult.error('surface not found: $sid');
    });
    _bind('surface.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final sid = env.stringParam('surfaceId', fallbackToArg: true);
      if (sid == null) return ShellActionResult.error('missing surfaceId');
      if (kitOpenPanel.value == sid) {
        closeKitPanel();
        return ShellActionResult.okResult;
      }
      final opened = hooks.openDeclarativeSurface?.call(sid) ?? false;
      return opened
          ? ShellActionResult.okResult
          : ShellActionResult.error('surface not found: $sid');
    });
    _bind('surface.push_subpage', (env) {
      final sub = env.stringParam('subpageId', fallbackToArg: true);
      final sid = env.stringParam('surfaceId') ?? env.target?.surfaceId ?? '';
      if (sub == null || sid.isEmpty) {
        return ShellActionResult.error('missing surfaceId or subpageId');
      }
      shellSurfaceRuntime.pushSubpage(
        sid,
        sub,
        outputName: env.target?.outputName ?? output.name,
      );
      return ShellActionResult.okResult;
    });
    _bind('surface.pop_subpage', (env) {
      final sid = env.stringParam('surfaceId') ?? env.target?.surfaceId ?? '';
      if (sid.isEmpty) return ShellActionResult.error('missing surfaceId');
      final popped = shellSurfaceRuntime.popSubpage(
        sid,
        outputName: env.target?.outputName ?? output.name,
      );
      return popped
          ? ShellActionResult.okResult
          : ShellActionResult.error('subpage stack empty');
    });

    // -------------------------------------------------------------------------
    // Workspaces
    // -------------------------------------------------------------------------
    _bind('workspace.switch', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final rawId = env.intParam('workspaceId', fallbackToArg: true);
      if (rawId != null && rawId > 0) {
        services.switchWorkspace(
          monitorId: env.target?.monitorId ?? output.monitorId,
          workspaceId: rawId,
        );
        return ShellActionResult.okResult;
      }
      final rawStr = (env.stringParam('workspaceId', fallbackToArg: true) ?? '')
          .toLowerCase();
      if (rawStr == 'prev' || rawStr == '-1') {
        hooks.stepWorkspace(-1);
      } else {
        hooks.stepWorkspace(1);
      }
      return ShellActionResult.okResult;
    });
    _bind('workspace.next', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      hooks.stepWorkspace(1);
      return ShellActionResult.okResult;
    });
    _bind('workspace.prev', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      hooks.stepWorkspace(-1);
      return ShellActionResult.okResult;
    });
    _bind('workspace.overview', (env) {
      KitRequests.send(
        KitRequests.workspaceOverview,
        monitorId: env.target?.monitorId ?? output.monitorId,
      );
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Windows & Desktop
    // -------------------------------------------------------------------------
    _bind('window.activate', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      services.activateWindow(wid);
      return ShellActionResult.okResult;
    });
    _bind('window.minimize', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      services.minimizeWindow(wid);
      return ShellActionResult.okResult;
    });
    _bind('window.launch_app', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final appId = env.stringParam('appId', fallbackToArg: true);
      if (appId == null) return ShellActionResult.error('missing appId');
      final ok = await services.launchApplication(
        appId,
        monitorId: env.target?.monitorId ?? output.monitorId,
      );
      return ok
          ? ShellActionResult.okResult
          : ShellActionResult.error('launch failed');
    });
    _bind('window.toggle_desktop', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      services.toggleDesktop();
      return ShellActionResult.okResult;
    });
    _bind('window.toggle_launcher', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      KitRequests.triggerSearch(
        fallback: services.toggleLauncher,
        monitorId: env.target?.monitorId ?? output.monitorId,
      );
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Media & Lyrics
    // -------------------------------------------------------------------------
    _bind('media.play_pause', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final svc = env.stringParam('serviceName');
      if (svc != null) {
        await KitMprisControl.sendCommand(svc, 'PlayPause');
      } else {
        await ref.read(services.mediaCommands).playPause();
      }
      return ShellActionResult.okResult;
    });
    _bind('media.next', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final svc = env.stringParam('serviceName');
      if (svc != null) {
        await KitMprisControl.sendCommand(svc, 'Next');
      } else {
        await ref.read(services.mediaCommands).next();
      }
      return ShellActionResult.okResult;
    });
    _bind('media.prev', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final svc = env.stringParam('serviceName');
      if (svc != null) {
        await KitMprisControl.sendCommand(svc, 'Previous');
      } else {
        await ref.read(services.mediaCommands).previous();
      }
      return ShellActionResult.okResult;
    });
    _bind('media.seek', (env) async {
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
    _bind('media.choose_player', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final svc = env.stringParam('serviceName', fallbackToArg: true);
      await ref.read(services.mediaCommands).choosePlayer(svc);
      return ShellActionResult.okResult;
    });
    _bind('media.raise', (env) async {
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
    _bind('lyrics.refresh', (_) async {
      await shellLyricService.refresh();
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Audio & Microphone
    // -------------------------------------------------------------------------
    _bind('audio.set_volume', (env) {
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
    _bind('audio.adjust_volume', (env) {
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
    _bind('system.volume_up', (_) {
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
    _bind('system.volume_down', (_) {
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
    _bind('audio.toggle_mute', (env) {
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
          final restore = _preMuteVolume > 0.05 ? _preMuteVolume : 0.5;
          services.beginVolumeInteraction();
          services.setVolume(restore);
          services.commitVolume(restore);
        }
      } else {
        if (curVol > 0.001) _preMuteVolume = curVol;
        services.setMuted(true);
      }
      return ShellActionResult.okResult;
    });
    _bind('audio.select_output', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final name = env.stringParam('name', fallbackToArg: true);
      if (name == null) return ShellActionResult.error('missing output name');
      ref.read(audioDevicesProvider.notifier).select(name);
      return ShellActionResult.okResult;
    });
    _bind('audio.app_set_volume', (env) {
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
    _bind('audio.app_toggle_mute', (env) {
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
    _bind('audio.app_route', (env) {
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
    _bind('audio.mic_set_volume', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final vol = env.doubleParam('volume', fallbackToArg: true);
      if (vol == null) return ShellActionResult.error('missing volume');
      final norm = (vol > 1.0 ? vol / 100.0 : vol).clamp(0.0, 1.0).toDouble();
      ref.read(microphonesProvider.notifier).setLevel(norm);
      return ShellActionResult.okResult;
    });
    _bind('audio.mic_toggle_mute', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final mic = ref.read(microphonesProvider);
      if (mic == null) return ShellActionResult.error('microphone unavailable');
      final explicit = env.boolParam('muted', fallbackToArg: true);
      ref.read(microphonesProvider.notifier).setMuted(explicit ?? !mic.muted);
      return ShellActionResult.okResult;
    });
    _bind('audio.mic_select', (env) {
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

    // -------------------------------------------------------------------------
    // Network & Bluetooth
    // -------------------------------------------------------------------------
    _bind('network.wifi_toggle', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final cur = ref.read(networkConnectivityProvider).snapshot.wirelessEnabled;
      final next = env.boolParam('enabled', fallbackToArg: true) ?? !cur;
      await ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(next);
      return ShellActionResult.okResult;
    });
    _bind('network.wifi_scan', (_) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      await ref.read(networkConnectivityProvider.notifier).scan();
      return ShellActionResult.okResult;
    });
    _bind('network.wifi_connect', (env) async {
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
    _bind('network.wifi_disconnect', (env) async {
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
    _bind('network.open_join_dialog', (env) {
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
      hooks.openJoinWifi?.call(net);
      return ShellActionResult.okResult;
    });

    _bind('bluetooth.toggle', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final explicit = env.boolParam('powered', fallbackToArg: true);
      final powered = ref.read(bluetoothProvider).powered;
      if (explicit == null || explicit != powered) {
        await ref.read(bluetoothProvider.notifier).togglePower();
      }
      return ShellActionResult.okResult;
    });
    _bind('bluetooth.scan', (_) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      await ref.read(bluetoothProvider.notifier).scan();
      return ShellActionResult.okResult;
    });
    _bind('bluetooth.connect', (env) async {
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
    _bind('bluetooth.disconnect', (env) async {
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

    // -------------------------------------------------------------------------
    // Power, Caffeine & Display
    // -------------------------------------------------------------------------
    Future<ShellActionResult> setPowerProfile(String raw) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final power = ref.read(desktopPowerModesProvider);
      if (!power.systemAvailable) {
        return ShellActionResult.error('power profile unavailable');
      }
      final target = switch (raw.trim().toLowerCase()) {
        'performance' || 'high' => PowerProfile.performance,
        'power-saver' || 'powersave' || 'low' || 'saver' =>
          PowerProfile.powerSave,
        'balanced' => PowerProfile.balanced,
        _ => PowerProfile.next(power.systemProfile),
      };
      await ref
          .read(desktopPowerModesProvider.notifier)
          .selectSystemProfile(target);
      return ShellActionResult.okResult;
    }

    _bind('power.set_profile', (env) => setPowerProfile(
      env.stringParam('profile', fallbackToArg: true) ?? 'next',
    ));
    _bind('system.power_performance', (_) => setPowerProfile('performance'));
    _bind('system.power_balanced', (_) => setPowerProfile('balanced'));
    _bind('system.power_saver', (_) => setPowerProfile('power-saver'));
    _bind('power.set_gpu_preset', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final preset = env.stringParam('preset', fallbackToArg: true);
      if (preset == null) return ShellActionResult.error('missing preset');
      await ref
          .read(desktopPowerModesProvider.notifier)
          .selectGpuPerformancePreset(preset);
      return ShellActionResult.okResult;
    });
    _bind('power.set_pbo', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final profile = env.stringParam('profile', fallbackToArg: true);
      if (profile == null) return ShellActionResult.error('missing profile');
      await ref
          .read(desktopPowerModesProvider.notifier)
          .selectPboProfile(profile);
      return ShellActionResult.okResult;
    });
    _bind('power.caffeine_toggle', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final sec = env.intParam('durationSec');
      await ref
          .read(caffeineProvider.notifier)
          .toggle(duration: sec != null && sec > 0 ? Duration(seconds: sec) : null);
      return ShellActionResult.okResult;
    });
    _bind('power.caffeine_set', (env) async {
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
    _bind('power.lock', (_) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      await ref
          .read(sessionPowerProvider.notifier)
          .request(SessionPowerAction.lock);
      return ShellActionResult.okResult;
    });
    _bind('power.confirm_action', (env) {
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
      hooks.openConfirmPower?.call(action);
      return ShellActionResult.okResult;
    });

    DisplayOutput resolveTargetOutput(ShellActionEnvelope env) {
      final layout = ref.read(displayLayoutProvider);
      final targetName =
          env.stringParam('outputName') ?? env.target?.outputName;
      if (targetName != null && targetName.isNotEmpty && layout != null) {
        for (final o in layout.outputs) {
          if (o.name == targetName) return o;
        }
      }
      return layout?.mainOutput ?? output;
    }

    _bind('display.set_brightness', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final out = resolveTargetOutput(env);
      final raw = env.doubleParam('level', fallbackToArg: true) ?? 70.0;
      final next = (raw > 1.0 ? raw / 100.0 : raw).clamp(0.05, 1.0).toDouble();
      final ctrl = ref.read(displayBrightnessProvider.notifier);
      ctrl.setLevel(out, next);
      ctrl.commitLevel(out, next);
      return ShellActionResult.okResult;
    });
    _bind('display.adjust_brightness', (env) {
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
    _bind('display.toggle_night_light', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final explicit = env.boolParam('enabled', fallbackToArg: true);
      if (explicit == null || explicit != NightLight.enabled.value) {
        await NightLight.toggle();
      }
      return ShellActionResult.okResult;
    });
    _bind('display.toggle_dark_mode', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
      final next = env.boolParam('enabled', fallbackToArg: true) ?? !cur;
      setKitSystemDarkMode(ref, next);
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Tray & Notifications
    // -------------------------------------------------------------------------
    _bind('tray.activate', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.stringParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing tray id');
      final item = ref
          .read(systemTrayProvider)
          .where((i) => i.id == id)
          .firstOrNull;
      if (item == null) return ShellActionResult.error('tray item not found');
      final x = env.doubleParam('x') ?? 0;
      final y = env.doubleParam('y') ?? 0;
      await ref
          .read(systemTrayProvider.notifier)
          .invoke(item, SystemTrayAction.activate, Offset(x, y));
      return ShellActionResult.okResult;
    });
    _bind('tray.secondary_activate', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.stringParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing tray id');
      final item = ref
          .read(systemTrayProvider)
          .where((i) => i.id == id)
          .firstOrNull;
      if (item == null) return ShellActionResult.error('tray item not found');
      final x = env.doubleParam('x') ?? 0;
      final y = env.doubleParam('y') ?? 0;
      await ref
          .read(systemTrayProvider.notifier)
          .invoke(item, SystemTrayAction.secondaryActivate, Offset(x, y));
      return ShellActionResult.okResult;
    });
    _bind('tray.activate_menu_entry', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.stringParam('id');
      final entryId = env.intParam('entryId');
      if (id == null || entryId == null) {
        return ShellActionResult.error('missing id or entryId');
      }
      final item = ref
          .read(systemTrayProvider)
          .where((i) => i.id == id)
          .firstOrNull;
      if (item == null) return ShellActionResult.error('tray item not found');
      await ref
          .read(systemTrayProvider.notifier)
          .activateMenuEntry(item, entryId);
      return ShellActionResult.okResult;
    });
    _bind('tray.open_search', (_) {
      TrayFoldBus.openSearch();
      return ShellActionResult.okResult;
    });

    _bind('notifications.toggle_dnd', (env) {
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
    _bind('notifications.mark_all_read', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      ref.read(desktopNotificationsProvider.notifier).markAllRead();
      return ShellActionResult.okResult;
    });
    _bind('notifications.clear_all', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      ref.read(desktopNotificationsProvider.notifier).clearAll();
      return ShellActionResult.okResult;
    });
    _bind('notifications.dismiss', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing notification id');
      ref.read(desktopNotificationsProvider.notifier).dismissFromHistory(id);
      return ShellActionResult.okResult;
    });
    _bind('notifications.dismiss_group', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final key = env.stringParam('groupKey', fallbackToArg: true);
      if (key == null) return ShellActionResult.error('missing groupKey');
      ref
          .read(desktopNotificationsProvider.notifier)
          .dismissGroupFromHistory(key);
      return ShellActionResult.okResult;
    });
    _bind('notifications.invoke_action', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id');
      final actionKey = env.stringParam('actionKey');
      if (id == null || actionKey == null) {
        return ShellActionResult.error('missing id or actionKey');
      }
      ref
          .read(desktopNotificationsProvider.notifier)
          .invokeAction(id, actionKey);
      return ShellActionResult.okResult;
    });
    _bind('notifications.open_default', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing id');
      ref.read(desktopNotificationsProvider.notifier).invokeDefaultAction(id);
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Weather, Palette, Dialogs, Capture & System
    // -------------------------------------------------------------------------
    _bind('weather.set_city', (env) async {
      final city = env.stringParam('city', fallbackToArg: true);
      if (city == null) return ShellActionResult.error('missing city');
      setWidgetWeatherCity(city);
      await shellWeatherService.fetch(city: city, force: true);
      return ShellActionResult.okResult;
    });
    _bind('weather.refresh', (env) async {
      final force = env.boolParam('force') ?? true;
      await shellWeatherService.fetch(force: force);
      return ShellActionResult.okResult;
    });
    _bind('palette.export', (_) {
      hooks.exportPalette?.call();
      return ShellActionResult.okResult;
    });
    _bind('dialog.open', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final kind = (env.stringParam('kind', fallbackToArg: true) ?? '')
          .toLowerCase();
      switch (kind) {
        case 'settings':
          hooks.openSettings(pageId: env.stringParam('page'));
        case 'about':
          hooks.openAbout?.call();
        case 'widgetgallery':
          hooks.openWidgetGallery?.call();
        case 'forcequit':
          hooks.openForceQuit?.call();
        default:
          return ShellActionResult.error('unknown dialog kind: $kind');
      }
      return ShellActionResult.okResult;
    });
    _bind('panel.settings', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      hooks.openSettings(pageId: env.stringParam('page', fallbackToArg: true));
      return ShellActionResult.okResult;
    });
    _bind('capture.region', (_) async {
      await ScreenTools.captureRegion();
      return ShellActionResult.okResult;
    });
    _bind('capture.full', (_) async {
      await ScreenTools.captureFull();
      return ShellActionResult.okResult;
    });
    _bind('capture.color_picker', (_) async {
      await ScreenTools.pickColor();
      return ShellActionResult.okResult;
    });
    _bind('shell.apply_manifest', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.stringParam('manifestId', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing manifestId');
      final preset = ShellPreset.everything
          .where((p) => p.id == id)
          .firstOrNull;
      if (preset == null) {
        return ShellActionResult.error('unknown manifest/preset: $id');
      }
      hooks.applyPreset(preset);
      return ShellActionResult.okResult;
    });
    _bind('shell.toggle_edit_mode', (env) {
      final explicit = env.boolParam('enabled', fallbackToArg: true);
      kitDesktopEditMode.value = explicit ?? !kitDesktopEditMode.value;
      return ShellActionResult.okResult;
    });
    _bind('system.exec', (env) async {
      final cmd = env.stringParam('command', fallbackToArg: true);
      if (cmd == null) return ShellActionResult.error('missing command');
      final res = await runDetached('sh', <String>['-c', cmd]);
      return res.exitCode == 0
          ? ShellActionResult.okResult
          : ShellActionResult.error('exit ${res.exitCode}');
    });
    _bind('system.open_url', (env) async {
      final url = env.stringParam('url', fallbackToArg: true);
      if (url == null) return ShellActionResult.error('missing url');
      final res = await runDetached(
        'xdg-open',
        <String>[url],
        timeout: const Duration(seconds: 5),
      );
      return res.exitCode == 0
          ? ShellActionResult.okResult
          : ShellActionResult.error('exit ${res.exitCode}');
    });
  }

  void dispose() {
    for (final entry in _registered.entries) {
      _dispatcher.unregisterHandler(entry.key, entry.value);
    }
    _registered.clear();
  }
}
