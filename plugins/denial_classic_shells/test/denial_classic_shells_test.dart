import 'dart:io';

import 'package:denial_classic_shells/denial_classic_shells.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_manifest_guard.dart';
import 'package:denial_module_engine/shell_pack_sdk.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('denial_classic_shells_test failed: $msg');
}

const List<({String presetId, String lookId, String zhLabel, KitShellArchetype archetype})>
_packs = <({String presetId, String lookId, String zhLabel, KitShellArchetype archetype})>[
  (
    presetId: 'taskbar',
    lookId: 'windows',
    zhLabel: 'Windows 11 任务栏',
    archetype: KitShellArchetype.windows,
  ),
  (
    presetId: 'gnome',
    lookId: 'gnome',
    zhLabel: 'GNOME Adwaita 桌面',
    archetype: KitShellArchetype.gnome,
  ),
  (
    presetId: 'plasma',
    lookId: 'plasma',
    zhLabel: 'KDE Plasma Breeze',
    archetype: KitShellArchetype.plasma,
  ),
  (
    presetId: 'cosmic',
    lookId: 'cosmic',
    zhLabel: 'COSMIC 桌面',
    archetype: KitShellArchetype.cosmic,
  ),
  (
    presetId: 'omarchy',
    lookId: 'omarchy',
    zhLabel: 'Omarchy 极简平铺',
    archetype: KitShellArchetype.omarchy,
  ),
  (
    presetId: 'capsule',
    lookId: 'noctalia',
    zhLabel: '极简悬浮胶囊',
    archetype: KitShellArchetype.noctalia,
  ),
];

const Map<String, String> _aliases = <String, String>{
  'windows': 'taskbar',
  'noctalia': 'capsule',
  'caelestia': 'capsule',
  'hyprpanel': 'capsule',
  'axshell': 'capsule',
  'clavis': 'capsule',
};

void _cleanup() {
  for (final pack in _packs) {
    ShellPreset.unregisterBuiltin(pack.presetId);
    KitLook.unregisterBuiltin(pack.lookId);
  }
}

void main() {
  shellNativeExtensions.resetForTest();
  _cleanup();

  const ext = DenialClassicShellsExtension();
  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ext.register(ctx);

  for (final pack in _packs) {
    final look = KitLook.builtin(pack.lookId);
    _expect(
      look != null && look.id == pack.lookId && look.archetype == pack.archetype,
      'registers look ${pack.lookId} with archetype ${pack.archetype}',
    );

    final preset = ShellPreset.byId(pack.presetId);
    _expect(
      preset.id == pack.presetId &&
          preset.look == pack.lookId &&
          preset.zhLabel == pack.zhLabel &&
          preset.settingsBlueprint != null,
      'registers preset ${pack.presetId} with zhLabel and settingsBlueprint',
    );

    final manifest = shellManifestRegistry.resolve(pack.presetId);
    _expect(
      manifest != null &&
          manifest.id == pack.presetId &&
          manifest.look == pack.lookId &&
          manifest.settingsBlueprint != null &&
          !manifest.capabilities.desktopWidgets &&
          !manifest.capabilities.desktopRevealOnClick &&
          !manifest.capabilities.stageManager &&
          !manifest.capabilities.launchpad &&
          !manifest.capabilities.hotCorners,
      'registers manifest ${pack.presetId} with nonMacDefaults capabilities',
    );

    final roundTrip = ShellManifestGuard.parseJsonString(
      manifest!.toJsonString(),
      resolveFallback: shellManifestRegistry.resolve,
    );
    _expect(
      roundTrip.manifest != null &&
          !roundTrip.usedFallback &&
          !roundTrip.shouldQuarantineSource &&
          roundTrip.manifest!.id == pack.presetId,
      'manifest ${pack.presetId} passes ShellManifestGuard JSON round-trip',
    );
  }

  final taskbarManifest = shellManifestRegistry.resolve('taskbar');
  _expect(
    taskbarManifest?.surfaceBySlot('primaryOsd')?.id == 'windows.osd' &&
        taskbarManifest?.surfaceBySlot('primaryOsd')?.root.atomId ==
            'fluent.osd' &&
        taskbarManifest?.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough ==
            true &&
        taskbarManifest
                ?.surfaceBySlot('primaryOsd')
                ?.lifecycle
                .hideOnFullscreen ==
            false,
    'taskbar primaryOsd wires windows.osd with clickThrough and hideOnFullscreen=false',
  );
  _expect(
    taskbarManifest?.surfaceBySlot('omniLauncher')?.id ==
            'windows.omni_launcher' &&
        taskbarManifest?.surfaceBySlot('omniLauncher')?.root.atomId ==
            'start.menu' &&
        taskbarManifest
                ?.surfaceBySlot('omniLauncher')
                ?.root
                .atomOptions['autoFocusSearch'] ==
            true,
    'taskbar omniLauncher wires windows.omni_launcher with autoFocusSearch',
  );

  for (final entry in _aliases.entries) {
    _expect(
      shellManifestRegistry.resolve(entry.key)?.id == entry.value,
      'alias ${entry.key} resolves to ${entry.value}',
    );
  }

  _cleanup();
  stdout.writeln('denial_classic_shells_test passed');
}
