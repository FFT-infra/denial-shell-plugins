import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_l10n.dart' show kitLocaleOverride;
import 'package:denial_design/kit_layer.dart' show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show desktopPackRuntime;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_ipc_config_ops.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_wallpaper_strip.dart';
import '../launcher/launchpad_model.dart';
import '../launcher/launchpad_prefs.dart';
import '../launcher/omni_launcher_models.dart';
import '../launcher/omni_spotlight_prefs.dart';
import '../panels/wallpaper_rotation_controller.dart';
import 'denial_shortcut_bridge.dart';
import 'shell_ime_switch_hud.dart'
    show ImeSwitchHudStyle, kitImeSwitchHudStyle, setKitImeSwitchHudStyle;
import 'window_switcher_overlay.dart'
    show
        WindowSwitcherGroupOverride,
        WindowSwitcherStyleOverride,
        setKitWindowSwitcherGroup,
        setKitWindowSwitcherStyle;
import 'ipc_pure_handlers.dart';

/// Live Flutter + Riverpod execution layer for Wave 3B IPC commands
/// (`config`, `pack`, `palette`, `usb`, `launcher`, `wallpaper`), keeping
/// `bar_ipc_commands.dart` compact and below 600 LOC.
Future<String?> dispatchExtraIpcCommand(
  KitIpcCommand cmd, {
  required WidgetRef ref,
  required int monitorId,
  required String outputName,
  required bool Function(String slot) openSlot,
}) async {
  switch (cmd.verb) {
    case 'config':
      return _handleConfig(cmd, ref);
    case 'pack':
      return handlePureIpcPackCommand(
        cmd.args,
        shellNativeExtensions,
        packRuntime: desktopPackRuntime,
      );
    case 'palette':
      return handlePureIpcPaletteCommand(
        cmd.args,
        onExport: () => _exportPaletteNow(ref),
        onRestore: KitPaletteExport.restoreLastBackup,
      );
    case 'usb':
      return handlePureIpcUsbCommand(cmd.args, shellRemovableStorage);
    case 'launcher':
      return _handleLauncher(cmd, outputName: outputName, openSlot: openSlot);
    case 'spotlight':
      return _handleSpotlightPrefs(cmd.args);
    case 'shortcut':
      return DenialShortcutBridge.handleIpc(cmd.args, ref);
    case 'wallpaper':
      return _handleWallpaper(cmd, ref);
    case 'switcher':
      if (cmd.args.isEmpty) return 'err: usage switcher <style|group> <value>';
      final sub = cmd.args.first.toLowerCase();
      final val = cmd.args.length > 1 ? cmd.args[1] : 'auto';
      if (sub == 'style') {
        final next = WindowSwitcherStyleOverride.parse(val);
        setKitWindowSwitcherStyle(next);
        return 'ok: switcher style ${next.id}';
      }
      if (sub == 'group') {
        final next = WindowSwitcherGroupOverride.parse(val);
        setKitWindowSwitcherGroup(next);
        return 'ok: switcher group ${next.id}';
      }
      return 'err: unknown switcher subcommand $sub';
    default:
      return null;
  }
}

Future<bool> _exportPaletteNow(WidgetRef ref) async {
  final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
  final style = kitStyle.value;
  final scheme =
      (dark
          ? BarWallpaperStripCache.latestHctDark
          : BarWallpaperStripCache.latestHctLight) ??
      WallpaperHctScheme.fromSeed(
        (style.fixedAccent?.toARGB32() ?? 0xff0a84ff),
        dark: dark,
      );
  final tokens = KitPaletteTokens(
    dark: dark,
    accentHex: KitPaletteTokens.hexRgb(scheme.primary),
    accentTextHex: KitPaletteTokens.hexRgb(scheme.onPrimary),
    surfaceHex: KitPaletteTokens.hexRgb(scheme.surface),
    panelHex: KitPaletteTokens.hexRgb(scheme.surfaceContainer),
    inkHex: KitPaletteTokens.hexRgb(scheme.onSurface),
    mutedHex: KitPaletteTokens.hexRgb(scheme.onSurfaceVariant),
    borderHex: KitPaletteTokens.hexRgb(scheme.outlineVariant),
    lookId: style.id,
  );
  final rawHook = kitPaletteExportHook.value.trim();
  final rawCustomDir = kitPaletteCustomTemplatesDir.value.trim();
  return KitPaletteExport.exportIfEnabled(
    enabled: true,
    tokens: tokens,
    hct: scheme,
    customTemplatesDir: rawCustomDir.isEmpty ? null : Directory(rawCustomDir),
    deployApps: kitPaletteDeployApps.value,
    injectApps: kitPaletteInjectApps.value,
    useSymlink: kitPaletteDeployUseSymlink.value,
    syncGsettings: kitPaletteSyncGsettings.value,
    reloadSignals: kitPaletteReloadSignals.value,
    hookCommandString: rawHook.isEmpty ? null : rawHook,
  );
}

String _handleLauncher(
  KitIpcCommand cmd, {
  required String outputName,
  required bool Function(String slot) openSlot,
}) {
  final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
  final surface = shellManifestRegistry.resolveSurfaceForSlot(
    activeId,
    'omniLauncher',
    fallbackArchetype: kitStyle.value.archetype.name,
  );
  if (surface == null) return 'err: omniLauncher surface unavailable';

  if (cmd.args.length == 1 && cmd.args.first.toLowerCase() == 'toggle') {
    if (kitOpenPanel.value == surface.id) {
      closeKitPanel();
      return 'ok: closed';
    }
    return openSlot('omniLauncher')
        ? 'ok: opened'
        : 'err: failed to open launcher';
  }

  OmniLauncherMode? mode;
  var query = '';
  if (cmd.args.isNotEmpty) {
    final maybeMode = OmniLauncherMode.tryParse(cmd.args.first);
    if (maybeMode != null) {
      mode = maybeMode;
      query = cmd.args.skip(1).join(' ');
    } else {
      query = cmd.args.join(' ');
    }
  } else if (kitOpenPanel.value == surface.id) {
    closeKitPanel();
    return 'ok: closed';
  }

  if (mode != null) {
    shellSurfaceRuntime.setLocalState(
      outputName,
      surface.id,
      'mode',
      mode.name,
    );
  }
  if (query.isNotEmpty) {
    shellSurfaceRuntime.setLocalState(outputName, surface.id, 'query', query);
  }
  return openSlot('omniLauncher')
      ? 'ok: opened'
      : 'err: failed to open launcher';
}

Future<String> _handleWallpaper(KitIpcCommand cmd, WidgetRef ref) async {
  final sub = cmd.args.isEmpty ? 'next' : cmd.args.first.trim().toLowerCase();
  if (sub == 'next' || sub == 'rotate') {
    final ok = await WallpaperRotationController.rotateOnce(ref);
    return ok ? 'ok: rotated' : 'err: no wallpaper candidates';
  }
  return 'err: usage: wallpaper next';
}

String _handleConfig(KitIpcCommand cmd, WidgetRef ref) {
  final barCur = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final extraRead = <String, Object?>{
    'bar': barCur.toJson(),
    'nightLight': NightLight.snapshotJson(),
    'surfaces': shellSurfaceInstances.toJsonList(),
  };

  return handlePureIpcConfigCommand(
    cmd.args,
    store: kitStore,
    extraReadRoot: extraRead,
    onWriteSpecial: (path, val) {
      if (path == 'preset' && val is String) {
        applyShellPreset(ref, ShellPreset.byId(val));
        return jsonEncode(<String, Object?>{'path': path, 'value': val});
      }
      if (path == 'shellScale') {
        kitShellScale.value = val is num && val.isFinite
            ? val.toDouble()
            : null;
        return jsonEncode(<String, Object?>{
          'path': path,
          'value': kitShellScale.value,
        });
      }
      if (path == 'imeSwitchStyle') {
        final parsed = ImeSwitchHudStyle.parse(val);
        setKitImeSwitchHudStyle(parsed);
        return jsonEncode(<String, Object?>{
          'path': path,
          'value': kitImeSwitchHudStyle.value.id,
        });
      }
      if (path.startsWith('bar.')) {
        final sub = path.substring(4);
        final nextMap = writeDottedPath(barCur.toJson(), sub, val);
        final nextSettings = BarSettings.fromJson(nextMap);
        unawaited(ref.read(barSettingsProvider.notifier).save((_) => nextSettings));
        return jsonEncode(<String, Object?>{'path': path, 'value': val});
      }
      if (path.startsWith('nightLight.')) {
        final sub = path.substring('nightLight.'.length);
        switch (sub) {
          case 'enabled':
            unawaited(NightLight.setConfig(isEnabled: val == true));
          case 'kelvin':
            if (val is num) {
              unawaited(NightLight.setConfig(nextKelvin: val.toDouble()));
            }
          case 'gamma':
            if (val is num) {
              unawaited(NightLight.setConfig(nextGamma: val.toDouble()));
            }
          case 'contrast':
            if (val is num) {
              unawaited(NightLight.setConfig(nextContrast: val.toDouble()));
            }
          default:
            return 'err: unsupported nightLight key $sub';
        }
        return jsonEncode(<String, Object?>{'path': path, 'value': val});
      }
      return null;
    },
    onResetSpecial: (path) {
      if (path == 'shellScale') {
        kitShellScale.value = null;
        return 'ok: reset $path';
      }
      if (path == 'imeSwitchStyle') {
        setKitImeSwitchHudStyle(ImeSwitchHudStyle.capsule);
        return 'ok: reset $path';
      }
      if (path.startsWith('bar.')) {
        final sub = path.substring(4);
        final defVal = readDottedPath(BarSettings.defaults.toJson(), sub);
        final nextMap = writeDottedPath(barCur.toJson(), sub, defVal);
        final nextSettings = BarSettings.fromJson(nextMap);
        unawaited(ref.read(barSettingsProvider.notifier).save((_) => nextSettings));
        return 'ok: reset $path';
      }
      if (path.startsWith('nightLight.')) {
        unawaited(
          NightLight.setConfig(
            isEnabled: false,
            nextKelvin: 4200.0,
            nextGamma: 1.0,
            nextContrast: 1.0,
          ),
        );
        return 'ok: reset $path';
      }
      return null;
    },
    onAfterStoreWrite: _syncLiveKitStoredValue,
  );
}

void _syncLiveKitStoredValue(String rootKey, Object? val) {
  switch (rootKey) {
    case 'dock':
      if (val is bool) kitDockEnabled.value = val;
    case 'glassFrost':
      if (val is num) kitGlassFrost.value = val.toDouble();
    case 'glassFollowSystem':
      if (val is bool) kitGlassFollowSystem.value = val;
    case 'surfaceMode':
      kitSurfaceMode.value = val is String ? KitSurfaceMode.tryParse(val) : null;
    case 'panelStyle':
      kitPanelStyle.value = val is String ? KitPanelStyle.tryParse(val) : null;
    case 'widgetStyle':
      kitWidgetStyle.value = val is String ? KitWidgetStyle.tryParse(val) : null;
    case 'speed':
      if (val is num) kitSpeed.value = val.toDouble();
    case 'saturate':
      if (val is bool) kitSaturate.value = val;
    case 'useBuiltinOmniLauncher':
      kitUseBuiltinOmniLauncher.value = val != false;
    case 'omniLauncherSkin':
      kitOmniLauncherSkin.value = val?.toString() ?? 'auto';
    case 'paletteExport':
      kitPaletteExportEnabled.value = val == true;
    case 'paletteDeployUseSymlink':
      kitPaletteDeployUseSymlink.value = val == true;
    case 'paletteSyncGsettings':
      kitPaletteSyncGsettings.value = val == true;
    case 'paletteReloadSignals':
      kitPaletteReloadSignals.value = val != false;
    case 'paletteDeployApps':
      kitPaletteDeployApps.value = val is List
          ? <String>{for (final e in val) e.toString()}
          : <String>{};
    case 'paletteInjectApps':
      kitPaletteInjectApps.value = val is List
          ? <String>{for (final e in val) e.toString()}
          : <String>{};
    case 'wallpaperRotateEnabled':
      kitWallpaperRotateEnabled.value = val == true;
    case 'wallpaperRotateMinutes':
      if (val is num) kitWallpaperRotateMinutes.value = val.round();
    case 'wallpaperShuffle':
      kitWallpaperShuffle.value = val == true;
    case 'wallpaperTargetOutput':
      kitWallpaperTargetOutput.value = val?.toString() ?? '';
    case 'dynamicWallpaperEnabled':
      kitDynamicWallpaperEnabled.value = val == true;
    case 'localeOverride':
      kitLocaleOverride.value = val?.toString().trim().toLowerCase() ?? '';
    case 'windowSwitcherStyle':
      setKitWindowSwitcherStyle(WindowSwitcherStyleOverride.parse(val));
    case 'windowSwitcherGroup':
      setKitWindowSwitcherGroup(WindowSwitcherGroupOverride.parse(val));
    case 'hotCorners':
      kitHotCorners.value = val is Map
          ? <String, Object?>{
              for (final e in val.entries) e.key.toString(): e.value,
            }
          : const <String, Object?>{};
    case 'classicLaunchpadPages':
    case 'classicLaunchpadLayout':
    case 'classicLaunchpadHiddenApps':
    case 'classicLaunchpadLastPage':
      shellLaunchpadLayout.reloadFromStore();
    case 'classicLaunchpadPrefs':
      shellLaunchpadPrefs.reloadFromStore();
  }
}

String _handleSpotlightPrefs(List<String> args) {
  final prefs = shellSpotlightPrefs;
  if (args.isEmpty) {
    return 'err: usage spotlight <width|glass|fileview|filecols|filegroup|thumbs|badges|filechips|appcols|appview|scopes|completion|preview|spaceql|footer|reset> [value]';
  }
  final sub = args.first.toLowerCase();
  if (sub == 'reset') {
    prefs.resetAll();
    return 'ok: spotlight reset';
  }
  if (args.length < 2) return 'err: missing value for spotlight $sub';
  final val = args[1].toLowerCase();
  bool parseBool(String s) => s == 'true' || s == '1' || s == 'on';
  switch (sub) {
    case 'width':
      prefs.panelWidth = SpotlightPanelWidthPreset.parse(val);
      return 'ok: spotlight width ${prefs.panelWidth.name}';
    case 'glass':
      prefs.glassTone = SpotlightGlassTone.parse(val);
      return 'ok: spotlight glass ${prefs.glassTone.name}';
    case 'fileview':
      prefs.fileViewMode = val;
      return 'ok: spotlight fileview ${prefs.fileViewMode}';
    case 'filecols':
      prefs.fileGridColumns = int.tryParse(val) ?? 5;
      return 'ok: spotlight filecols ${prefs.fileGridColumns}';
    case 'filegroup':
      prefs.fileGrouping = SpotlightFileGrouping.parse(val);
      return 'ok: spotlight filegroup ${prefs.fileGrouping.name}';
    case 'thumbs':
      prefs.fileLiveThumbnails = parseBool(val);
      return 'ok: spotlight thumbs ${prefs.fileLiveThumbnails}';
    case 'badges':
      prefs.fileTypeBadges = parseBool(val);
      return 'ok: spotlight badges ${prefs.fileTypeBadges}';
    case 'filechips':
      prefs.showFileFilterChips = parseBool(val);
      return 'ok: spotlight filechips ${prefs.showFileFilterChips}';
    case 'appcols':
      prefs.appGridColumns = int.tryParse(val) ?? 7;
      return 'ok: spotlight appcols ${prefs.appGridColumns}';
    case 'appview':
      prefs.appViewMode = val;
      return 'ok: spotlight appview ${prefs.appViewMode}';
    case 'scopes':
      prefs.showScopeButtons = parseBool(val);
      return 'ok: spotlight scopes ${prefs.showScopeButtons}';
    case 'completion':
      prefs.showInlineCompletion = parseBool(val);
      return 'ok: spotlight completion ${prefs.showInlineCompletion}';
    case 'preview':
      prefs.autoOpenPreview = parseBool(val);
      return 'ok: spotlight preview ${prefs.autoOpenPreview}';
    case 'spaceql':
      prefs.spaceQuickLook = parseBool(val);
      return 'ok: spotlight spaceql ${prefs.spaceQuickLook}';
    case 'footer':
      prefs.footerMode = SpotlightFooterMode.parse(val);
      return 'ok: spotlight footer ${prefs.footerMode.name}';
    default:
      return 'err: unknown spotlight subcommand $sub';
  }
}
