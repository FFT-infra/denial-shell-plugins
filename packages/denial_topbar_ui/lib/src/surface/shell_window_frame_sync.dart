import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:denial_flutter_sdk/window_frames.dart'
    show DenialWindowFrameMargins;
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show
        DesktopAppThemeLinker,
        DesktopPackBundle,
        DesktopPackRuntime,
        desktopPackRuntime,
        desktopSlotOverrides,
        migrateLegacyUserPresetsToDesktopPacks;
import 'package:denial_module_engine/kit_presets.dart'
    show kitPreset, kitPresets;
import 'package:denial_module_engine/manifest_settings_form.dart'
    show syncShellSettingsBlueprint;
import 'package:denial_module_engine/mod_font_loader.dart' show KitModFontLoader;
import 'package:denial_module_engine/shell_preset.dart'
    show ShellPreset, ShellPresetGroup;
import 'package:denial_module_engine/shell_preset_catalog.dart'
    show kShellPresetDefaultDock, shellPresetBarWith;
import 'package:denial_module_engine/shell_script_runtime.dart'
    show shellScriptManager;
import 'package:denial_module_engine/shell_settings_blueprint.dart'
    show manifestSlotUsesBuiltinAtom;
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_services/gtk_window_controls_sync.dart';
import 'package:denial_services/shell_ui_sounds.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opt-in preference controlling whether the active style's window controls
/// (e.g. macOS red/yellow/green traffic lights & left button layout) are synced
/// into GTK3/GTK4 CSS and `gsettings` for CSD apps (Nautilus, Chrome GTK, etc.).
///
/// Strictly OFF by default so fresh installs never modify external GTK configs.
final ValueNotifier<bool> kitGtkWindowControlsSync = ValueNotifier<bool>(
  kitStore.read()['gtkWindowControlsSyncEnabled'] == true,
);

void setKitGtkWindowControlsSync(bool enabled) {
  kitStore.put('gtkWindowControlsSyncEnabled', enabled);
  if (kitGtkWindowControlsSync.value != enabled) {
    kitGtkWindowControlsSync.value = enabled;
  }
}

Map<String, Object?> _readStyleMemoryMap() {
  final stored = kitStore.read()['presets'];
  return <String, Object?>{
    if (stored is Map)
      for (final entry in stored.entries)
        if (entry.key is String) entry.key as String: entry.value,
  };
}

/// Clears saved per-style bar/dock tweak overrides for [styleId] (e.g. after
/// editing a style's 5-slot Composer recipe or resetting a style to fresh).
void clearStyleTweakMemory(String styleId) {
  final memory = _readStyleMemoryMap();
  if (memory.remove(styleId) != null) {
    kitStore.put('presets', memory);
  }
}

/// Builds a baseline [ShellPreset] representing a directory style's declared
/// `manifest.defaults` so user tweaks can be diffed and recalled with the exact
/// same memory engine and taskbar-pollution guard as official styles.
ShellPreset? _baselinePresetForManifest(ShellManifest manifest) {
  final defs = manifest.defaults;
  if (defs.isEmpty) return null;
  final rawBar = defs['bar'];
  final rawDock = defs['dock'];
  final barMap = rawBar is Map
      ? shellPresetBarWith(<String, Object?>{
          for (final e in rawBar.entries)
            if (e.key is String) e.key as String: e.value,
        })
      : shellPresetBarWith(const <String, Object?>{});
  final dockMap = rawDock is Map
      ? <String, Object?>{
          for (final e in rawDock.entries)
            if (e.key is String) e.key as String: e.value,
        }
      : kShellPresetDefaultDock;
  final rawBarMode = defs['barMode'];
  final barMode = rawBarMode is String && rawBarMode.trim().isNotEmpty
      ? rawBarMode.trim()
      : (manifest.surfaceBySlot('primaryBar') == null ? 'hidden' : 'shown');
  final rawDockVisible = defs['dockVisible'];
  final dockVisible = rawDockVisible is bool
      ? rawDockVisible
      : manifest.surfaceBySlot('primaryDock') != null;
  final usesTaskbar = manifestSlotUsesBuiltinAtom(
    manifest,
    'primaryDock',
    'taskbar.surface',
  );
  return ShellPreset(
    id: manifest.id,
    label: manifest.name ?? manifest.id,
    // Keep non-taskbar directory styles protected against taskbar.* dock
    // memory pollution while allowing taskbar-based styles to store taskbar.*.
    group: usesTaskbar ? ShellPresetGroup.user : ShellPresetGroup.builtin,
    look: manifest.look ?? manifest.id,
    barMode: barMode,
    dockVisible: dockVisible,
    bar: barMap,
    dock: dockMap,
  );
}

/// Persists user bar/dock tweaks made while [pack] was active into the unified
/// `presets.<pack.id>` store so switching away and back restores them cleanly.
void rememberDirectoryStyleState(
  DesktopPackBundle pack, {
  required Map<String, Object?>? barLayout,
}) {
  final manifest = pack.manifest;
  if (manifest == null) return;
  final baseline = _baselinePresetForManifest(manifest);
  if (baseline == null) return;

  final primaryBar = manifest.surfaceBySlot('primaryBar');
  final usesBuiltinBar =
      primaryBar != null &&
      manifestSlotUsesBuiltinAtom(manifest, 'primaryBar', 'bar.strip');
  final primaryDock = manifest.surfaceBySlot('primaryDock');
  final usesBuiltinDock =
      primaryDock != null &&
      (manifestSlotUsesBuiltinAtom(manifest, 'primaryDock', 'dock.surface') ||
          manifestSlotUsesBuiltinAtom(
            manifest,
            'primaryDock',
            'taskbar.surface',
          ));
  if (!usesBuiltinBar && !usesBuiltinDock) return;

  final memory = _readStyleMemoryMap();
  final dockLayout = usesBuiltinDock
      ? shellSurfaceRuntime.dockRuntime().layout
      : null;
  final diff = baseline.remember(
    look: baseline.look,
    barMode: usesBuiltinBar
        ? shellSurfaceRuntime.barMode.key
        : baseline.barMode,
    dockVisible: usesBuiltinDock
        ? kitDockEnabled.value
        : (baseline.dockVisible ?? true),
    bar: usesBuiltinBar && barLayout != null ? barLayout : baseline.bar,
    dock: dockLayout,
    before: memory[pack.id],
  );
  if (diff.isNotEmpty) {
    memory[pack.id] = diff;
  } else {
    memory.remove(pack.id);
  }
  kitStore.put('presets', memory);
}

/// Wires [desktopPackRuntime] to the live shell host (embedded official
/// single-folder styles, user directory styles, manifest override, `look.json`
/// live style override, `window_frame.json`, custom fonts, pack sound cues,
/// unified per-style tweak memory, and opt-in atomic GTK/Qt theme backup &
/// restore) and restores any persisted active directory desktop style on cold
/// start.
void bindDesktopPackRuntimeHost({
  Map<String, Object?>? Function()? readBarLayout,
  void Function(Map<String, Object?> barLayout)? applyBarLayout,
}) {
  final rootDir = kitStore.file?.parent;
  DesktopAppThemeLinker? buildThemeLinker() {
    if (rootDir == null) return null;
    final home = Platform.environment['HOME'] ?? '/';
    final xdgConfig = Platform.environment['XDG_CONFIG_HOME'];
    final configHome = Directory(
      (xdgConfig != null && xdgConfig.trim().isNotEmpty)
          ? xdgConfig.trim()
          : '$home/.config',
    );
    return DesktopAppThemeLinker(
      configHome: configHome,
      backupDir: Directory('${rootDir.path}/pack-backups'),
    );
  }

  desktopPackRuntime.onRegisterBuiltinManifest = (m) {
    shellManifestRegistry.registerBuiltin(m);
  };
  desktopPackRuntime.onRegisterManifest = (m) {
    shellManifestRegistry.setOverride(m, persist: false);
  };
  desktopPackRuntime.onSetActiveManifest = (m, {required bool persist}) {
    shellManifestRegistry.setActiveOverride(m, persist: persist);
  };
  desktopPackRuntime.onClearActiveManifest = ({required bool persist}) {
    shellManifestRegistry.clearActiveOverride(persist: persist);
  };
  desktopPackRuntime.onActivateScriptPack = (packId, {required bool persist}) {
    unawaited(shellScriptManager.activateShell(packId, persist: persist));
  };
  desktopPackRuntime.onDeactivateScriptPack = ({required bool persist}) {
    if (shellScriptManager.activeShellId != null) {
      shellScriptManager.deactivateShell(persist: persist);
    }
  };
  desktopPackRuntime.onBeforeActivate = (next, previous) {
    final curBar = readBarLayout?.call();
    if (previous != null) {
      if (previous.id != next.id) {
        rememberDirectoryStyleState(previous, barLayout: curBar);
      }
      return;
    }
    // Leaving an official built-in style for a user directory style: preserve
    // the official style's user tweaks cleanly before switching away.
    final leaving = ShellPreset.byId(kitPreset.value);
    final known = ShellPreset.everything.any((p) => p.id == kitPreset.value);
    if (known && curBar != null && leaving.id != next.id) {
      final memory = _readStyleMemoryMap();
      final diff = leaving.remember(
        look: kitStyle.chosen,
        barMode: shellSurfaceRuntime.barMode.key,
        dockVisible: kitDockEnabled.value,
        bar: curBar,
        dock: (leaving.dockVisible ?? true)
            ? shellSurfaceRuntime.dockRuntime().layout
            : null,
        before: memory[leaving.id],
      );
      if (diff.isNotEmpty) {
        memory[leaving.id] = diff;
      } else {
        memory.remove(leaving.id);
      }
      kitStore.put('presets', memory);
    }
  };
  desktopPackRuntime.onApplyLookOverride = (look) {
    kitStyle.setManifestOverride(look != null ? KitStyle(look) : null);
  };
  desktopPackRuntime.onApplyWindowFrameOverride = (frame) {
    kitWindowFrameOverride.value = frame;
  };
  desktopPackRuntime.onApplySoundsDir = (dir) {
    ShellUiSounds.packSoundsDir = dir;
  };
  desktopPackRuntime.onLoadFontsDir = (dir) {
    if (dir != null && dir.isNotEmpty) {
      unawaited(KitModFontLoader.loadPackFonts(Directory(dir)));
    }
  };
  desktopPackRuntime.onSyncAppThemes = (DesktopPackBundle? pack) {
    final linker = buildThemeLinker();
    if (linker == null) return;
    if (pack == null) {
      linker.restoreOriginalThemes();
      return;
    }
    final enabled = kitStore.read()['packAppThemeSyncEnabled'] == true;
    if (enabled && pack.appThemes.hasAny) {
      linker.applyPackThemes(packId: pack.id, themes: pack.appThemes);
    }
  };
  desktopPackRuntime.onPlayStartupSound = () {
    ShellUiSounds.play(ShellSoundCue.startup);
  };
  desktopPackRuntime.onDismissOverlays = closeKitPanel;
  desktopPackRuntime.onAfterChange = syncShellSettingsBlueprint;
  desktopPackRuntime.onApplySurfaceDefaults = (ShellManifest manifest) {
    final defs = manifest.defaults;
    if (defs.isEmpty) return;

    final baseline = _baselinePresetForManifest(manifest);
    final memory = _readStyleMemoryMap();
    final saved = memory[manifest.id];
    ({
      String look,
      String barMode,
      bool? dockVisible,
      Map<String, Object?> bar,
      Map<String, Object?> dock,
    })?
    recalled;
    if (baseline != null && saved != null) {
      final migrated = baseline.migrateMemory(saved);
      if (migrated.isEmpty) {
        memory.remove(manifest.id);
        kitStore.put('presets', memory);
      } else {
        if (migrated != saved) {
          memory[manifest.id] = migrated;
          kitStore.put('presets', memory);
        }
        recalled = baseline.recall(migrated);
      }
    }

    final primaryBar = manifest.surfaceBySlot('primaryBar');
    final usesBuiltinBar =
        primaryBar != null &&
        manifestSlotUsesBuiltinAtom(manifest, 'primaryBar', 'bar.strip');
    if (primaryBar == null) {
      shellSurfaceRuntime.setBarMode(KitBarMode.hidden);
    } else if (usesBuiltinBar) {
      final effectiveBarMode = recalled?.barMode ?? defs['barMode']?.toString();
      if (effectiveBarMode != null && effectiveBarMode.trim().isNotEmpty) {
        shellSurfaceRuntime.setBarMode(KitBarMode.parse(effectiveBarMode));
      }
      final effectiveBar = recalled?.bar ?? defs['bar'];
      if (effectiveBar is Map && applyBarLayout != null) {
        applyBarLayout(
          <String, Object?>{
            for (final e in effectiveBar.entries)
              if (e.key is String) e.key as String: e.value,
          },
        );
      }
    }

    final primaryDock = manifest.surfaceBySlot('primaryDock');
    final usesBuiltinDock =
        primaryDock != null &&
        (manifestSlotUsesBuiltinAtom(manifest, 'primaryDock', 'dock.surface') ||
            manifestSlotUsesBuiltinAtom(
              manifest,
              'primaryDock',
              'taskbar.surface',
            ));
    if (primaryDock == null) {
      kitDockEnabled.value = false;
    } else if (usesBuiltinDock) {
      final effectiveDockVisible =
          recalled?.dockVisible ??
          (defs['dockVisible'] is bool ? defs['dockVisible'] as bool : null);
      if (effectiveDockVisible != null) {
        kitDockEnabled.value = effectiveDockVisible;
      }
      final effectiveDock = recalled?.dock ?? defs['dock'];
      if (effectiveDock is Map) {
        shellSurfaceRuntime.dockRuntime().apply(
          <String, Object?>{
            for (final e in effectiveDock.entries)
              if (e.key is String) e.key as String: e.value,
          },
        );
      }
    }
  };

  // Load all 8 embedded official single-folder desktop styles through the exact
  // same pure-JSON pipeline before scanning user overrides on disk.
  desktopPackRuntime.loadBuiltinPacks();

  if (rootDir != null && rootDir.existsSync()) {
    final legacyUserPresets = kitPresets.value;
    if (legacyUserPresets.isNotEmpty) {
      final activeLegacyId = kitPreset.value;
      String? migratedActivePackId;
      for (final legacy in List.of(legacyUserPresets)) {
        final migrated = migrateLegacyUserPresetsToDesktopPacks(
          rootDirectory: rootDir,
          userPresets: <dynamic>[legacy].cast(),
          onMigrated: kitPresets.remove,
        );
        if (legacy.id == activeLegacyId && migrated.isNotEmpty) {
          migratedActivePackId = migrated.first;
        }
      }
      if (migratedActivePackId != null) {
        kitStore.put(
          DesktopPackRuntime.activePackStoreKey,
          migratedActivePackId,
        );
      }
    }
    desktopPackRuntime.scanAndRegister(rootDir, restoreActive: true);
  }
}

/// Synchronizes the active [KitWindowFrameSpec] (from single-slot override,
/// active [ShellManifest.windowFrame], or active [KitStyle.windowFrame]) with
/// the Denial compositor's live `configureWindowFrame` margins.
class ShellWindowFrameSync {
  ShellWindowFrameSync({
    required this.ref,
    required this.isMounted,
  });

  final WidgetRef ref;
  final bool Function() isMounted;

  bool _queued = false;
  DenialWindowFrameMargins? _lastMargins;
  DenialWindowFrameMargins? _lastMaximized;
  KitWindowFrameSpec? _lastManifestFrame;
  bool _lastGtkSyncEnabled = false;
  String? _lastGtkSyncKey;
  final GtkWindowControlsSync _gtkSync = GtkWindowControlsSync();

  void start() {
    shellManifestRegistry.addListener(schedule);
    desktopSlotOverrides.addListener(schedule);
    kitStyle.addListener(schedule);
    kitWindowFrameOverride.addListener(schedule);
    kitGtkWindowControlsSync.addListener(schedule);
    schedule();
  }

  void dispose() {
    shellManifestRegistry.removeListener(schedule);
    desktopSlotOverrides.removeListener(schedule);
    kitStyle.removeListener(schedule);
    kitWindowFrameOverride.removeListener(schedule);
    kitGtkWindowControlsSync.removeListener(schedule);
  }

  void schedule() {
    if (_queued || !isMounted()) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!isMounted()) return;
      _applyNow();
    });
  }

  void _applyNow() {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final manifestFrame = manifest?.windowFrame;
    if (manifestFrame != _lastManifestFrame) {
      final previousFrame = _lastManifestFrame;
      _lastManifestFrame = manifestFrame;
      if (manifestFrame != null) {
        kitWindowFrameOverride.value = manifestFrame;
      } else if (previousFrame != null &&
          kitWindowFrameOverride.value?.id == previousFrame.id) {
        kitWindowFrameOverride.value = null;
      }
    }

    final spec = kitStyle.value.effectiveWindowFrame;
    final gtkEnabled = kitGtkWindowControlsSync.value;
    final gtkKey =
        '${spec.id}:${spec.buttonStyle.name}:${spec.buttonSide.name}:${spec.buttonOrder.map((e) => e.name).join(",")}';
    if (gtkEnabled) {
      if (!_lastGtkSyncEnabled || _lastGtkSyncKey != gtkKey) {
        _lastGtkSyncEnabled = true;
        _lastGtkSyncKey = gtkKey;
        _gtkSync.sync(enabled: true, spec: spec);
      }
    } else if (_lastGtkSyncEnabled) {
      _lastGtkSyncEnabled = false;
      _lastGtkSyncKey = null;
      _gtkSync.sync(enabled: false, spec: spec);
    }

    final margins = DenialWindowFrameMargins(
      left: spec.borderLeft,
      top: spec.effectiveTopMargin,
      right: spec.borderRight,
      bottom: spec.borderBottom,
    );
    final maxMargins = DenialWindowFrameMargins(
      top: spec.effectiveMaximizedTopMargin,
    );
    if (_lastMargins == margins && _lastMaximized == maxMargins) return;
    _lastMargins = margins;
    _lastMaximized = maxMargins;
    ref.read(denialBridgeProvider).configureWindowFrame(
      margins,
      maximized: maxMargins,
    );
  }
}
