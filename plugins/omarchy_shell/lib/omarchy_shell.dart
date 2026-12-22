/// Standalone installable Denial plugin providing Omarchy Shell
/// (`id: 'omarchy'`, look `'omarchy'`) through Denial's `@Plugin()` /
/// `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/omarchy_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'omarchy_manifest.dart';
import 'src/omarchy_bar.dart';
import 'src/omarchy_control_center.dart';
import 'src/omarchy_menu.dart';
import 'src/omarchy_notifications.dart';
import 'src/omarchy_osd.dart';

export 'omarchy_manifest.dart';

/// Compiled native Dart desktop pack plugin for Omarchy Shell.
@Provides(ShellNativeExtension)
final class OmarchyShellNativeExtension implements ShellNativeUiExtension {
  const OmarchyShellNativeExtension();

  @override
  String get id => 'omarchy_shell';

  @override
  String get name => 'Omarchy Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kOmarchyWindowFrameSpec);
    context.registerLook(kOmarchyLook);
    context.registerPreset(kOmarchyPreset);
    ShellPreset.registerAlias('waybar', 'omarchy');
    ShellPreset.registerAlias('hyprland', 'omarchy');
    context.manifests
      ..registerBuiltin(omarchyShellManifest)
      ..registerAlias('waybar', 'omarchy')
      ..registerAlias('hyprland', 'omarchy')
      ..registerAlias('omarchy_shell', 'omarchy');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    final services = context.services;
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'omarchy.bar',
        label: 'Omarchy Waybar Strip',
        zhLabel: 'Omarchy 状态栏',
        icon: 'menubar.rectangle',
        description:
            'Opaque edge-to-edge 26px strip with the Omarchy mark, numbered monospace workspaces, focused title, geometric center clock, telemetry, network, audio with scroll, battery, tray, and the [SYS] menu trigger',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return OmarchyBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'omarchy.control_center',
        label: 'Omarchy Control Center',
        zhLabel: 'Omarchy 控制中心',
        icon: 'switch.2',
        description:
            'Square popup card with the OMARCHY // THEME header, quick actions, ten-theme strip, [x] toggle grid with inline Wi-Fi, Bluetooth and audio selectors, volume and brightness rails, and telemetry',
        builder: (ctx, {required host, required options, required compact}) {
          final panel = KitModPanelScope.of(ctx);
          return OmarchyControlCenterPanel(
            services: services,
            output: panel.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'omarchy.notifications',
        label: 'Omarchy Notification Center',
        zhLabel: 'Omarchy 通知中心',
        icon: 'bell.badge',
        description:
            'Mako-inspired zero-radius cards with a 2px urgency bar, DND toggle, Clear All, stacked notification counts, and a monospace month calendar',
        builder: (ctx, {required host, required options, required compact}) =>
            const OmarchyNotificationSurface(),
      ),
      KitModAtomSpec(
        id: 'omarchy.menu',
        label: 'Omarchy Walker Menu',
        zhLabel: 'Omarchy 菜单',
        icon: 'magnifyingglass',
        description:
            'Keyboard-first omarchy-menu with a > prompt, instant filtering, APPS / THEMES / SYSTEM / POWER tabs, and Up/Down/Enter/Esc/Tab navigation',
        builder: (ctx, {required host, required options, required compact}) {
          return OmarchyMenuSurface(
            services: services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'omarchy.osd',
        label: 'Omarchy SwayOSD Bar',
        zhLabel: 'Omarchy OSD 条',
        icon: 'speaker.wave.3.fill',
        description:
            'Bottom-center zero-radius [VOL] block bar for volume, brightness, DND, caffeine, and night light with a tight input region and a two second cold-boot guard',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return OmarchyOsdHost(
            services: scope.services,
            environment: scope.environment,
          );
        },
      ),
    ]);
  }
}
