import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show desktopPackRuntime;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_module_engine/manifest_settings_form.dart'
    show syncShellSettingsBlueprint;
import 'package:denial_module_engine/shell_persona_transaction.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_settings.dart';
import 'surface/shell_window_frame_sync.dart' show rememberDirectoryStyleState;

// The layout page is a part of the settings panel, which imports this file;
// the preset tools reach it from here.
export 'package:denial_module_engine/kit_presets.dart' show kitPresets;
export 'panels/preset_tools.dart' show PresetTools;

/// Persisted bar preferences. Reads once, writes are serialized so two quick
/// toggles cannot interleave their temp files.
final barSettingsProvider =
    AsyncNotifierProvider<BarSettingsController, BarSettings>(
      BarSettingsController.new,
    );

class BarSettingsController extends AsyncNotifier<BarSettings> {
  BarPreferencesStore? _store;
  Future<void> _writes = Future<void>.value();

  @override
  Future<BarSettings> build() async {
    final store = BarPreferencesStore(BarPreferencesStore.defaultFile());
    _store = store;
    return store.read();
  }

  /// Applies [change] to the current value and persists the result.
  Future<void> save(BarSettings Function(BarSettings current) change) async {
    final current = state.value ?? BarSettings.defaults;
    final next = change(current);
    state = AsyncData(next);
    final store = _store;
    if (store == null) return;
    _writes = _writes.then((_) => store.write(next)).catchError((_) {});
    await _writes;
  }
}

/// Applies [preset]: the look for the whole shell, the bar's layout, how
/// much of itself the bar draws, and the dock's layout. Every other setting
/// of the bar and the dock stays as it is. With no dock running the dock's
/// part waits in the kit until one starts.
///
/// Each preset remembers how the user left it: going to another keeps the
/// one in force under its name, and coming back brings it out again. With
/// [fresh] the preset is applied as it ships and its memory is dropped.
void applyShellPreset(WidgetRef ref, ShellPreset preset, {bool fresh = false}) {
  final settings = ref.read(barSettingsProvider).value;
  final leaving = ShellPreset.byId(kitPreset.value);
  final known = ShellPreset.everything.any(
    (one) => one.id == kitPreset.value,
  );
  final dockRuntime = shellSurfaceRuntime.dockRuntime();
  final leavingPack = desktopPackRuntime.activePack;
  final leavingExternalOverride =
      leavingPack != null ||
      shellManifestRegistry.activeOverrideId != null;
  if (leavingPack != null && leavingPack.id != preset.id) {
    rememberDirectoryStyleState(
      leavingPack,
      barLayout: settings?.layoutJson(),
    );
  }
  final stored = kitStore.read()['presets'];
  final effectiveMemory = <String, Object?>{
    if (stored is Map)
      for (final entry in stored.entries)
        if (entry.key is String) entry.key as String: entry.value,
  };
  if (leavingPack == null &&
      settings != null &&
      known &&
      !leavingExternalOverride &&
      leaving.id != preset.id) {
    final diff = leaving.remember(
      look: kitStyle.chosen,
      barMode: shellSurfaceRuntime.barMode.key,
      dockVisible: kitDockEnabled.value,
      bar: settings.layoutJson(),
      dock: (leaving.dockVisible ?? true) ? dockRuntime.layout : null,
      before: effectiveMemory[leaving.id],
    );
    if (diff.isNotEmpty) {
      effectiveMemory[leaving.id] = diff;
    } else {
      effectiveMemory.remove(leaving.id);
    }
  }
  if (fresh) {
    effectiveMemory.remove(preset.id);
    kitPaletteOverride.set(null);
    kitSurfaceMode.value = null;
    kitPanelStyle.value = null;
    kitWidgetStyle.value = null;
    kitGlassPreset.value = KitGlassPreset.system;
    kitGlassFrost.value = KitGlassFrostNotifier.defaultValue;
    kitGlassFollowSystem.value = false;
    kitGlassRefraction.value = 1.0;
    kitGlassRim.value = 1.0;
    kitGlassBlur.value = 1.0;
    kitGlassConvexity.value = 1.0;
    kitGlassDispersion.value = 0.0;
    kitGlassSaturation.value = 1.0;
    kitGlassSurfaces.clearAll();
  } else if (effectiveMemory.containsKey(preset.id)) {
    final migrated = preset.migrateMemory(effectiveMemory[preset.id]);
    if (migrated.isEmpty) {
      effectiveMemory.remove(preset.id);
    } else {
      effectiveMemory[preset.id] = migrated;
    }
  }
  kitStore.put('presets', effectiveMemory);
  final next = preset.recall(effectiveMemory[preset.id]);
  if (shellScriptManager.tryOn.isActive) {
    shellScriptManager.tryOn.dispose();
  }
  // If the user created a directory override pack under shells/<preset.id>/,
  // activate that user override directly through the unified folder runtime.
  final userBuiltinOverride = desktopPackRuntime.userOverrideForBuiltin(
    preset.id,
  );
  if (userBuiltinOverride != null) {
    shellScriptManager.deactivateShell(persist: true);
    kitPreset.value = preset.id;
    desktopPackRuntime.activate(userBuiltinOverride, persist: true);
    return;
  }
  desktopPackRuntime.deactivate(persist: true, clearManifestOverride: true);
  shellScriptManager.deactivateShell(persist: true);
  shellManifestRegistry.clearActiveOverride(persist: true);
  final beforeSnapshot = ShellPersonaSnapshot(
    presetId: kitPreset.value,
    lookId: kitStyle.chosen,
    barMode: shellSurfaceRuntime.barMode.key,
    dockVisible: kitDockEnabled.value,
    barLayout: settings?.layoutJson(),
    dockLayout: dockRuntime.layout,
  );
  executeShellPersonaTransaction(
    before: beforeSnapshot,
    target: preset,
    targetState: ShellPersonaTargetState(
      lookId: next.look,
      barMode: next.barMode,
      dockVisible: next.dockVisible,
      barLayout: next.bar,
      dockLayout: next.dock,
    ),
    registry: shellManifestRegistry,
    dismissOverlays: closeKitPanel,
    applyLook: (lookId) => kitStyle.choose(KitStyle.byId(lookId)),
    applyPresetId: (id) => kitPreset.value = id,
    applyDockVisible: (visible) => kitDockEnabled.value = visible,
    applyBarMode: (mode) =>
        shellSurfaceRuntime.setBarMode(KitBarMode.parse(mode)),
    applyDockLayout: dockRuntime.apply,
    applyBarLayout: (barLayout) {
      ref
          .read(barSettingsProvider.notifier)
          .save((current) => current.withLayout(barLayout));
    },
    afterApply: syncShellSettingsBlueprint,
  );
}

/// Whether the shell has been changed since [preset] was applied. The dock
/// counts while one runs.
bool shellPresetModified(ShellPreset preset, BarSettings settings) =>
    !preset.matches(
      look: kitStyle.chosen,
      bar: settings.layoutJson(),
      dock: shellSurfaceRuntime.dockRuntime().layout,
      barMode: shellSurfaceRuntime.barMode.key,
      dockVisible: kitDockEnabled.value,
    );

/// The shell as it stands as a preset of the user's: the look in force, how
/// much of itself the bar draws, the bar's layout and the dock's. With no
/// dock running the dock's part is the one of the preset in force.
ShellPreset snapshotShellPreset(
  BarSettings settings, {
  required String id,
  required String label,
}) => ShellPreset.fromJson(<String, Object?>{
  'label': label,
  'look': kitStyle.chosen,
  'barMode': shellSurfaceRuntime.barMode.key,
  'bar': settings.layoutJson(),
  'dock':
      shellSurfaceRuntime.dockRuntime().layout ??
      ShellPreset.byId(kitPreset.value).dock,
}, id: id)!;

/// Saves the shell as it stands as a new preset called [label] and makes it
/// the preset in force.
ShellPreset saveShellPresetAs(BarSettings settings, String label) {
  final preset = snapshotShellPreset(
    settings,
    id: kitPresets.freshId(),
    label: label,
  );
  kitPresets.save(preset);
  kitPreset.value = preset.id;
  return preset;
}

/// Reads a preset from [text] and keeps it; see [KitPresetsNotifier.import].
/// The bar's part is passed through the bar's own settings first, so every
/// value is one the bar can draw and the preset matches the shell once it
/// is applied.
ShellPreset importShellPreset(String text) {
  final read = kitPresets.import(text);
  final sound = ShellPreset.fromJson(<String, Object?>{
    ...read.toJson(),
    'bar': BarSettings.defaults.withLayout(read.bar).layoutJson(),
  }, id: read.id)!;
  kitPresets.save(sound);
  return sound;
}
