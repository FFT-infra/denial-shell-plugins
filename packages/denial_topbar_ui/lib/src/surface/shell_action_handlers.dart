import 'dart:ui' show Offset;

import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/calendar_agenda_service.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:denial_services/weather_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../desktop/desktop_icons_prefs.dart'
    show effectiveDesktopIconsEnabled, setKitDesktopIconsEnabled;
import '../launcher/launchpad_warm_host.dart' show shellLaunchpadRuntime;
import '../panels/weather_widget.dart' show setWidgetWeatherCity;
import 'shell_action_extra_handlers.dart';
import 'shell_action_media_audio_handlers.dart';
import 'shell_tile_grid_bindings.dart' show openControlCenterTileContextMenu;
import 'window_switcher_overlay.dart' show shellWindowSwitcher;

/// Host UI callbacks needed by modal/dialog/navigation actions registered in
/// [ShellActionHandlersHost]. Kept strictly at Layer 4 so Layer 2/3 remain
/// pure JSON.
class ShellActionUiHooks {
  const ShellActionUiHooks({
    required this.stepWorkspace,
    required this.openSettings,
    required this.applyPreset,
    this.openSystemSettings,
    this.openAbout,
    this.openWidgetGallery,
    this.openControlGallery,
    this.openWorldClockCities,
    this.openForceQuit,
    this.openConfirmPower,
    this.openJoinWifi,
    this.openDeclarativeSurface,
    this.exportPalette,
  });

  final void Function(int delta) stepWorkspace;
  final void Function({String? pageId, String? tab, String? focusId})
  openSettings;
  final void Function(ShellPreset preset) applyPreset;
  final void Function([String? page])? openSystemSettings;
  final void Function()? openAbout;
  final void Function()? openWidgetGallery;
  final void Function()? openControlGallery;
  final void Function()? openWorldClockCities;
  final void Function()? openForceQuit;
  final void Function(SessionPowerAction action)? openConfirmPower;
  final void Function(WifiNetwork network)? openJoinWifi;
  final bool Function(String surfaceId, {int? monitorId})?
  openDeclarativeSurface;
  final void Function()? exportPalette;
}

/// Registers the canonical §4.2 [ShellActionEnvelope] handler table onto
/// [shellActions] for the active Denial shell host, cleanly unregistering by
/// handler identity on dispose.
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

  void _bind(String id, ShellActionEnvelopeHandler handler) {
    _registered[id] = handler;
    _dispatcher.registerHandler(id, handler);
  }

  void registerAll() {
    if (_registered.isNotEmpty) return;

    // -------------------------------------------------------------------------
    // Surface lifecycle
    // -------------------------------------------------------------------------
    _bind('surface.close', (_) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      shellLaunchpadRuntime.close();
      closeKitPanel();
      return ShellActionResult.okResult;
    });
    void applySurfaceLaunchParams(String sid, ShellActionEnvelope env) {
      final out = env.target?.outputName ?? output.name;
      for (final key in const <String>[
        'autoFocusSearch',
        'initialAllApps',
        'anchorX',
      ]) {
        if (env.params.containsKey(key)) {
          shellSurfaceRuntime.setLocalState(out, sid, key, env.params[key]);
        }
      }
    }

    String canonicalSurfaceId(String sid) {
      final activeManifestId =
          shellManifestRegistry.activeOverrideId ?? kitPreset.value;
      final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
      final byId = manifest?.surfaceById(sid);
      if (byId != null) return byId.id;
      final resolved = shellManifestRegistry.resolveSurfaceForSlot(
        activeManifestId,
        sid,
        fallbackArchetype: kitStyle.value.archetype.name,
      );
      return resolved?.id ?? sid;
    }

    _bind('surface.open', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final sid = env.stringParam('surfaceId', fallbackToArg: true);
      if (sid == null) return ShellActionResult.error('missing surfaceId');
      final canonicalSid = canonicalSurfaceId(sid);
      if (sid == 'launchpad' || canonicalSid.endsWith('.launchpad')) {
        shellLaunchpadRuntime.open(monitorId: env.target?.monitorId);
        return ShellActionResult.okResult;
      }
      applySurfaceLaunchParams(canonicalSid, env);
      final opened =
          hooks.openDeclarativeSurface?.call(
            canonicalSid,
            monitorId: env.target?.monitorId,
          ) ??
          false;
      return opened
          ? ShellActionResult.okResult
          : ShellActionResult.error('surface not found: $sid');
    });
    _bind('surface.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final sid = env.stringParam('surfaceId', fallbackToArg: true);
      if (sid == null) return ShellActionResult.error('missing surfaceId');
      final canonicalSid = canonicalSurfaceId(sid);
      if (sid == 'launchpad' || canonicalSid.endsWith('.launchpad')) {
        shellLaunchpadRuntime.toggle(monitorId: env.target?.monitorId);
        return ShellActionResult.okResult;
      }
      if (kitOpenPanel.value == canonicalSid || kitOpenPanel.value == sid) {
        closeKitPanel();
        return ShellActionResult.okResult;
      }
      applySurfaceLaunchParams(canonicalSid, env);
      final opened =
          hooks.openDeclarativeSurface?.call(
            canonicalSid,
            monitorId: env.target?.monitorId,
          ) ??
          false;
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
    _bind('surface.set_editing', (env) {
      final sid = env.stringParam('surfaceId') ?? env.target?.surfaceId ?? '';
      if (sid.isEmpty) return ShellActionResult.error('missing surfaceId');
      final out = env.target?.outputName ?? output.name;
      final explicit = env.boolParam('editing', fallbackToArg: true);
      final next = explicit ?? !shellSurfaceRuntime.isEditing(out, sid);
      shellSurfaceRuntime.setEditing(out, sid, next);
      return ShellActionResult.okResult;
    });
    _bind('surface.open_tile_menu', (env) {
      final tileId = env.stringParam('tileId', fallbackToArg: true) ?? '';
      if (tileId.isEmpty) return ShellActionResult.error('missing tileId');
      return openControlCenterTileContextMenu(tileId)
          ? ShellActionResult.okResult
          : ShellActionResult.error('tile "$tileId" not mounted');
    });

    // -------------------------------------------------------------------------
    // Workspaces & Windows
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
      hooks.stepWorkspace(rawStr == 'prev' || rawStr == '-1' ? -1 : 1);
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
    _bind('workspaces.toggle_overview', (env) {
      KitRequests.send(
        KitRequests.workspaceOverview,
        monitorId: env.target?.monitorId ?? output.monitorId,
      );
      return ShellActionResult.okResult;
    });

    _bind('window.activate', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      services.activateWindow(wid);
      return ShellActionResult.okResult;
    });
    _bind('window.focus', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      services.activateWindow(wid);
      return ShellActionResult.okResult;
    });
    _bind('window.toggle_minimize', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      final wins = ref.read(services.windows(output.monitorId));
      for (final w in wins) {
        if (w.id == wid) {
          if (w.active && !w.minimized) {
            services.minimizeWindow(wid);
          } else {
            services.activateWindow(wid);
          }
          return ShellActionResult.okResult;
        }
      }
      services.activateWindow(wid);
      return ShellActionResult.okResult;
    });
    _bind('window.close', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wid = env.intParam('windowId', fallbackToArg: true);
      if (wid == null) return ShellActionResult.error('missing windowId');
      final allWins = ref.read(shellControllerProvider).windows;
      for (final w in allWins) {
        if (w.objectId == wid) {
          ref.read(shellControllerProvider.notifier).closeWindow(w);
          return ShellActionResult.okResult;
        }
      }
      return ShellActionResult.error('window not found');
    });
    _bind('window.switcher_next', (_) {
      shellWindowSwitcher.step(1);
      return ShellActionResult.okResult;
    });
    _bind('window.switcher_prev', (_) {
      shellWindowSwitcher.step(-1);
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
    _bind('omni_launcher.open', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final surfaceId = canonicalSurfaceId('omniLauncher');
      final out = env.target?.outputName ?? output.name;
      final mode = env.stringParam('mode');
      final query = env.stringParam('query', fallbackToArg: true);
      if (mode != null && mode.isNotEmpty) {
        shellSurfaceRuntime.setLocalState(out, surfaceId, 'mode', mode);
      }
      if (query != null && query.isNotEmpty) {
        shellSurfaceRuntime.setLocalState(out, surfaceId, 'query', query);
      }
      final opened =
          hooks.openDeclarativeSurface?.call(
            surfaceId,
            monitorId: env.target?.monitorId,
          ) ??
          false;
      return opened
          ? ShellActionResult.okResult
          : ShellActionResult.error('omniLauncher surface not found');
    });
    _bind('omni_launcher.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      if (!kitUseBuiltinOmniLauncher.value) {
        services.toggleLauncher();
        return ShellActionResult.okResult;
      }
      final surfaceId = canonicalSurfaceId('omniLauncher');
      if (kitOpenPanel.value == surfaceId) {
        closeKitPanel();
        return ShellActionResult.okResult;
      }
      final out = env.target?.outputName ?? output.name;
      final mode = env.stringParam('mode');
      final query = env.stringParam('query');
      if (mode != null && mode.isNotEmpty) {
        shellSurfaceRuntime.setLocalState(out, surfaceId, 'mode', mode);
      }
      if (query != null && query.isNotEmpty) {
        shellSurfaceRuntime.setLocalState(out, surfaceId, 'query', query);
      }
      final opened =
          hooks.openDeclarativeSurface?.call(
            surfaceId,
            monitorId: env.target?.monitorId,
          ) ??
          false;
      return opened
          ? ShellActionResult.okResult
          : ShellActionResult.error('omniLauncher surface not found');
    });
    _bind('launchpad.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      shellLaunchpadRuntime.toggle(monitorId: env.target?.monitorId);
      return ShellActionResult.okResult;
    });
    _bind('desktop_icons.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final next = !effectiveDesktopIconsEnabled(kitPreset.value);
      setKitDesktopIconsEnabled(next);
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Clipboard & Wallpaper (Denial 0.6.14 SDK high-value domains)
    // -------------------------------------------------------------------------
    _bind('clipboard.copy', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing clipboard id');
      final ok = await ref.read(clipboardHistoryProvider.notifier).activate(id);
      return ok ? ShellActionResult.okResult : ShellActionResult.error('copy failed');
    });
    _bind('clipboard.pin', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id');
      final pinned = env.boolParam('pinned') ?? true;
      if (id == null) return ShellActionResult.error('missing clipboard id');
      final ok = await ref
          .read(clipboardHistoryProvider.notifier)
          .setPinned(id, pinned: pinned);
      return ok ? ShellActionResult.okResult : ShellActionResult.error('pin failed');
    });
    _bind('clipboard.delete', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.intParam('id', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing clipboard id');
      final ok = await ref.read(clipboardHistoryProvider.notifier).delete(id);
      return ok
          ? ShellActionResult.okResult
          : ShellActionResult.error('delete failed');
    });
    _bind('clipboard.clear', (_) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final ok = await ref.read(clipboardHistoryProvider.notifier).clear();
      return ok
          ? ShellActionResult.okResult
          : ShellActionResult.error('clear failed');
    });

    _bind('wallpaper.set', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final raw = env.stringParam('path', fallbackToArg: true);
      if (raw == null) return ShellActionResult.error('missing wallpaper path');
      final resource = raw.startsWith('file:') || raw.startsWith('asset:')
          ? WallpaperResource.fromPersistenceValue(raw)
          : WallpaperResource.file(raw);
      if (resource == null) return ShellActionResult.error('invalid wallpaper');
      final outName = env.stringParam('outputName');
      final target = outName != null && outName.isNotEmpty
          ? WallpaperTarget.output(outName)
          : const WallpaperTarget.all();
      final candidate = WallpaperCandidate(
        id: resource.path,
        providerId: 'local',
        label: resource.path.split('/').last,
        previewUri: Uri.file(resource.path),
        width: 0,
        height: 0,
        resource: resource,
      );
      ref.read(wallpaperControllerProvider.notifier).commitCandidate(
        candidate,
        resource,
        revealOriginFraction: const Offset(0.5, 0.5),
        target: target,
      );
      return ShellActionResult.okResult;
    });
    _bind('wallpaper.next', (_) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final wp = ref.read(wallpaperControllerProvider);
      if (wp.candidates.isEmpty) {
        return ShellActionResult.error('no wallpaper candidates');
      }
      final currentPath = wp.current.path;
      final idx = wp.candidates.indexWhere(
        (c) => c.resource?.path == currentPath,
      );
      final next = wp.candidates[(idx + 1) % wp.candidates.length];
      final ctrl = ref.read(wallpaperControllerProvider.notifier);
      final resolved = next.resource ?? await ctrl.resolveCandidate(next);
      if (resolved == null) return ShellActionResult.error('resolve failed');
      ctrl.commitCandidate(
        next,
        resolved,
        revealOriginFraction: const Offset(0.5, 0.5),
      );
      return ShellActionResult.okResult;
    });
    _bind('wallpaper.set_darkness', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final val = env.doubleParam('darkness', fallbackToArg: true);
      if (val == null) return ShellActionResult.error('missing darkness');
      ref
          .read(wallpaperControllerProvider.notifier)
          .commitDarkness(val.clamp(0.0, 0.85));
      return ShellActionResult.okResult;
    });

    // -------------------------------------------------------------------------
    // Media / Audio / Network / Bluetooth / Power / Display / Tray / Notif
    // -------------------------------------------------------------------------
    registerShellMediaAudioActionHandlers(
      bind: _bind,
      ref: ref,
      services: services,
      output: output,
      isMounted: isMounted,
      openConfirmPower: hooks.openConfirmPower,
      openJoinWifi: hooks.openJoinWifi,
    );
    registerShellExtraActionHandlers(
      bind: _bind,
      ref: ref,
      isMounted: isMounted,
    );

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
          hooks.openSettings(
            pageId: env.stringParam('page'),
            tab: env.stringParam('tab'),
            focusId: env.stringParam('focusId'),
          );
        case 'systemsettings':
          closeKitPanel();
          hooks.openSystemSettings?.call(env.stringParam('page'));
        case 'about':
          hooks.openAbout?.call();
        case 'widgetgallery':
          hooks.openWidgetGallery?.call();
        case 'controlgallery':
          hooks.openControlGallery?.call();
        case 'worldclockcities':
          hooks.openWorldClockCities?.call();
        case 'forcequit':
          hooks.openForceQuit?.call();
        default:
          return ShellActionResult.error('unknown dialog kind: $kind');
      }
      return ShellActionResult.okResult;
    });
    _bind('panel.settings', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      hooks.openSettings(
        pageId: env.stringParam('page', fallbackToArg: true),
        tab: env.stringParam('tab'),
        focusId: env.stringParam('focusId'),
      );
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
    _bind('shell.apply_manifest', (env) async {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final id = env.stringParam('manifestId', fallbackToArg: true);
      if (id == null) return ShellActionResult.error('missing manifestId');
      if (shellScriptManager.hasShellPack(id)) {
        final ok = await shellScriptManager.activateShell(id);
        return ok
            ? ShellActionResult.ok(<String, Object?>{'manifestId': id})
            : ShellActionResult.error('failed activating script shell: $id');
      }
      final preset = ShellPreset.everything
          .where((p) => p.id == id)
          .firstOrNull;
      if (preset == null) {
        final custom = shellManifestRegistry.resolve(id);
        if (custom != null) {
          shellScriptManager.deactivateShell();
          shellManifestRegistry.setActiveOverride(custom, persist: false);
          return ShellActionResult.ok(<String, Object?>{'manifestId': id});
        }
        return ShellActionResult.error('unknown manifest/preset: $id');
      }
      shellScriptManager.deactivateShell();
      hooks.applyPreset(preset);
      return ShellActionResult.okResult;
    });
    _bind('manifest.load', (env) {
      if (env.verifiedCaller == ShellActionCaller.script) {
        return ShellActionResult.denied(
          'Scripts cannot invoke manifest.load directly',
        );
      }
      final rawJson = env.stringParam('json', fallbackToArg: true);
      final rawObj = env.params['manifest'];
      final String? payload =
          rawJson ?? (rawObj is Map ? ShellManifest.fromJson(rawObj)?.toJsonString() : null);
      if (payload == null || payload.trim().isEmpty) {
        return ShellActionResult.error('missing manifest json');
      }
      final parsed = ShellManifestGuard.parseJsonString(
        payload,
        resolveFallback: shellManifestRegistry.resolve,
      );
      if (parsed.manifest == null || parsed.usedFallback) {
        final detail = parsed.diagnostics.isEmpty
            ? 'invalid manifest'
            : parsed.diagnostics.join('; ');
        return ShellActionResult.error(detail);
      }
      final manifest = parsed.manifest!;
      final activate = env.boolParam('activate') ?? true;
      if (activate) {
        shellManifestRegistry.setActiveOverride(manifest, persist: true);
      } else {
        shellManifestRegistry.setOverride(manifest, persist: true);
      }
      return ShellActionResult.ok(<String, Object?>{
        'manifestId': manifest.id,
        'surfaceCount': manifest.surfaces.length,
        'active': activate,
      });
    });
    _bind('manifest.patch', (env) {
      if (env.verifiedCaller == ShellActionCaller.script) {
        return ShellActionResult.denied(
          'Scripts cannot invoke manifest.patch directly',
        );
      }
      final targetId =
          env.stringParam('manifestId') ??
          shellManifestRegistry.activeOverrideId ??
          kitPreset.value;
      final base = shellManifestRegistry.resolveActive(targetId);
      if (base == null) {
        return ShellActionResult.error('manifest not found: $targetId');
      }
      final rawPatch = env.params['patch'] ?? env.params;
      if (rawPatch is! Map) {
        return ShellActionResult.error('missing patch map');
      }
      final patch = <String, Object?>{
        for (final e in rawPatch.entries)
          if (e.key is String) e.key as String: e.value,
      };
      final res = patchShellManifest(base, patch);
      if (res.errors.isNotEmpty) {
        return ShellActionResult.error(res.errors.join('; '));
      }
      shellManifestRegistry.setActiveOverride(res.manifest, persist: true);
      return ShellActionResult.ok(<String, Object?>{
        'manifestId': res.manifest.id,
        'surfaceCount': res.manifest.surfaces.length,
      });
    });
    _bind('surface.patch', (env) {
      if (env.verifiedCaller == ShellActionCaller.script) {
        return ShellActionResult.denied(
          'Scripts cannot invoke surface.patch directly',
        );
      }
      final sid = env.stringParam('surfaceId') ?? env.target?.surfaceId ?? '';
      final targetManifestId =
          env.stringParam('manifestId') ??
          shellManifestRegistry.activeOverrideId ??
          kitPreset.value;
      final base = shellManifestRegistry.resolveActive(targetManifestId);
      if (base == null) {
        return ShellActionResult.error('manifest not found');
      }
      final rawPatch = env.params['patch'] ?? env.params;
      if (rawPatch is! Map) {
        return ShellActionResult.error('missing patch map');
      }
      final patch = <String, Object?>{
        for (final e in rawPatch.entries)
          if (e.key is String) e.key as String: e.value,
      };
      final res = patchShellSurface(base, sid, patch);
      if (res.manifest == null) {
        return ShellActionResult.error(res.error ?? 'surface.patch failed');
      }
      shellManifestRegistry.setActiveOverride(res.manifest!, persist: true);
      return ShellActionResult.ok(<String, Object?>{
        'manifestId': res.manifest!.id,
        'surfaceId': sid,
      });
    });
    _bind('manifest.set_setting', (env) {
      final manifestId =
          env.stringParam('manifestId') ??
          shellManifestRegistry.activeOverrideId ??
          kitPreset.value;
      final key = env.stringParam('key') ?? '';
      if (key.isEmpty) return ShellActionResult.error('missing setting key');
      shellManifestRegistry.setSetting(manifestId, key, env.params['value']);
      shellDataBus.publish(
        'shell',
        <String, Object?>{
          ...shellDataBus.readTopic('shell'),
          'manifestSettings': shellManifestRegistry.settingsFor(manifestId),
        },
        notify: true,
      );
      return ShellActionResult.okResult;
    });
    _bind('script.publish', (env) {
      final pluginId = env.stringParam('pluginId') ?? '';
      if (env.verifiedCaller == ShellActionCaller.script) {
        final owner = env.verifiedCallerPackId?.trim() ?? '';
        if (owner.isEmpty || pluginId != owner) {
          return ShellActionResult.denied(
            'Script "$owner" cannot publish into script.$pluginId',
          );
        }
      }
      final topic = env.stringParam('topic') ?? env.stringParam('subTopic') ?? '';
      if (!shellDataBus.publishScript(pluginId, topic, env.params['value'])) {
        return ShellActionResult.error(
          'invalid script pluginId "$pluginId" or subTopic "$topic"',
        );
      }
      return ShellActionResult.okResult;
    });
    _bind('script.clear', (env) {
      final pluginId = env.stringParam('pluginId', fallbackToArg: true) ?? '';
      if (pluginId.isEmpty) return ShellActionResult.error('missing pluginId');
      if (env.verifiedCaller == ShellActionCaller.script) {
        final owner = env.verifiedCallerPackId?.trim() ?? '';
        if (owner.isEmpty || pluginId != owner) {
          return ShellActionResult.denied(
            'Script "$owner" cannot clear script.$pluginId',
          );
        }
      }
      shellDataBus.clearScriptPlugin(pluginId);
      return ShellActionResult.okResult;
    });
    _bind('shell.toggle_edit_mode', (env) {
      final explicit = env.boolParam('enabled', fallbackToArg: true);
      kitDesktopEditMode.value = explicit ?? !kitDesktopEditMode.value;
      return ShellActionResult.okResult;
    });
    _bind('theme.toggle', (env) {
      if (!isMounted()) return ShellActionResult.error('unmounted');
      final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
      setKitSystemDarkMode(ref, !cur);
      return ShellActionResult.okResult;
    });
    _bind('system.exec', (env) async {
      final cmd = env.stringParam('command', fallbackToArg: true);
      if (cmd == null) return ShellActionResult.error('missing command');
      final res = await runDetached(
        'sh',
        <String>['-c', cmd],
        timeout: const Duration(seconds: 30),
        maxOutputBytes: 256 * 1024,
      );
      return res.exitCode == 0
          ? ShellActionResult.okResult
          : ShellActionResult.error('exit ${res.exitCode}');
    });
    _bind('calendar.refresh', (_) async {
      await shellCalendarAgendaService.refresh(force: true);
      return ShellActionResult.okResult;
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
