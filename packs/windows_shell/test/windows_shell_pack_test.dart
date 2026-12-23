import 'dart:io';

import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_module_engine/shell_manifest_guard.dart';
import 'package:denial_module_engine/shell_pack_sdk.dart';
import 'package:windows_shell/windows_shell.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('windows_shell_pack_test failed: $msg');
}

void main() {
  shellNativeExtensions.resetForTest();
  ShellPreset.unregisterBuiltin('taskbar');
  KitLook.unregisterBuiltin('windows');

  const ext = WindowsShellNativeExtension();
  final ctx = ShellNativeExtensionContext(
    manifests: shellManifestRegistry,
    widgets: kitWidgetRegistry,
    tiles: kitTileRegistry,
    registerShaderAsset: shellNativeExtensions.registerShaderAsset,
  );
  ext.register(ctx);

  final look = KitLook.builtin('windows');
  _expect(
    look != null &&
        look.id == 'windows' &&
        look.archetype == KitShellArchetype.windows,
    'registers Windows 11 Fluent look',
  );

  final preset = ShellPreset.byId('taskbar');
  _expect(
    preset.id == 'taskbar' &&
        preset.look == 'windows' &&
        preset.zhLabel == 'Windows 11 任务栏' &&
        preset.settingsBlueprint != null,
    'registers taskbar preset with zhLabel and settingsBlueprint',
  );

  final manifest = shellManifestRegistry.resolve('taskbar');
  _expect(
    manifest != null &&
        manifest.id == 'taskbar' &&
        manifest.look == 'windows' &&
        manifest.settingsBlueprint != null &&
        !manifest.capabilities.desktopWidgets &&
        !manifest.capabilities.desktopRevealOnClick &&
        !manifest.capabilities.stageManager &&
        !manifest.capabilities.launchpad &&
        !manifest.capabilities.hotCorners,
    'registers taskbar manifest with nonMacDefaults capabilities',
  );

  _expect(
    manifest!.surfaceBySlot('primaryOsd')?.id == 'windows.osd' &&
        manifest.surfaceBySlot('primaryOsd')?.root.atomId == 'fluent.osd' &&
        manifest.surfaceBySlot('primaryOsd')?.lifecycle.clickThrough == true &&
        manifest.surfaceBySlot('primaryOsd')?.lifecycle.hideOnFullscreen ==
            false,
    'taskbar primaryOsd wires windows.osd with clickThrough and hideOnFullscreen=false',
  );
  _expect(
    manifest.surfaceBySlot('omniLauncher')?.id == 'windows.omni_launcher' &&
        manifest.surfaceBySlot('omniLauncher')?.root.atomId == 'start.menu' &&
        manifest
                .surfaceBySlot('omniLauncher')
                ?.root
                .atomOptions['autoFocusSearch'] ==
            true,
    'taskbar omniLauncher wires windows.omni_launcher with autoFocusSearch',
  );

  final roundTrip = ShellManifestGuard.parseJsonString(
    manifest.toJsonString(),
    resolveFallback: shellManifestRegistry.resolve,
  );
  _expect(
    roundTrip.manifest != null &&
        !roundTrip.usedFallback &&
        !roundTrip.shouldQuarantineSource &&
        roundTrip.manifest!.id == 'taskbar',
    'taskbar manifest passes ShellManifestGuard JSON round-trip',
  );

  for (final alias in const <String>['windows', 'windows_shell']) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'taskbar',
      'alias $alias resolves to taskbar',
    );
  }

  ShellPreset.unregisterBuiltin('taskbar');
  KitLook.unregisterBuiltin('windows');
  stdout.writeln('windows_shell_pack_test passed');
}
