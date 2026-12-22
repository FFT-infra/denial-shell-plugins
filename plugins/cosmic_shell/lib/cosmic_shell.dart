/// Standalone installable Denial plugin providing the Pop!_OS COSMIC desktop
/// (`id: 'cosmic'`, look `'cosmic'`) through Denial's `@Plugin()` /
/// `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/cosmic_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    hide kCosmicWindowFrameSpec;
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'cosmic_manifest.dart';
import 'src/cosmic_applets_panel.dart';
import 'src/cosmic_bar.dart';
import 'src/cosmic_date_notifications.dart';
import 'src/cosmic_launcher.dart';
import 'src/cosmic_osd.dart';

export 'cosmic_manifest.dart';

/// Compiled native Dart desktop pack plugin for Pop!_OS COSMIC (libcosmic).
@Provides(ShellNativeExtension)
final class CosmicShellNativeExtension implements ShellNativeUiExtension {
  const CosmicShellNativeExtension();

  @override
  String get id => 'cosmic_shell';

  @override
  String get name => 'COSMIC Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kCosmicWindowFrameSpec);
    context.registerLook(kCosmicLook);
    context.registerPreset(kCosmicPreset);
    ShellPreset.registerAlias('pop_os', 'cosmic');
    ShellPreset.registerAlias('cosmic_shell', 'cosmic');
    context.manifests
      ..registerBuiltin(cosmicShellManifest)
      ..registerAlias('pop_os', 'cosmic')
      ..registerAlias('cosmic_shell', 'cosmic');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    final services = context.services;
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'cosmic.bar',
        label: 'COSMIC System Panel',
        zhLabel: 'COSMIC 系统顶栏',
        icon: 'menubar.rectangle',
        description:
            'Flat 32px libcosmic system panel with workspaces button, applications button, numbered workspace pills, a true geometric centered date and time button, and the COSMIC applet cluster (tiling, audio with wheel volume, network, Bluetooth, battery, notifications, power)',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return CosmicBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'cosmic.applets_panel',
        label: 'COSMIC Applet Quick Panel',
        zhLabel: 'COSMIC 小程序快捷面板',
        icon: 'slider.horizontal.3',
        description:
            'Rounded 16px libcosmic applet panel with Quick/Audio/Network/Bluetooth/Power tabs, audio and mic and brightness sliders, tiling and night light and dark mode and DND and caffeine and airplane toggles, output device picker, Wi-Fi and Bluetooth lists, power profiles, and the session row',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return CosmicAppletsPanel(
            services: services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'cosmic.date_notifications',
        label: 'COSMIC Date & Notifications',
        zhLabel: 'COSMIC 日期与通知',
        icon: 'bell.badge',
        description:
            'Centered libcosmic month calendar with Monday-first day grid above a live notification feed with DND toggle, Clear All, unread markers, and inline notification actions',
        builder: (ctx, {required host, required options, required compact}) =>
            CosmicDateNotifications(options: options),
      ),
      KitModAtomSpec(
        id: 'cosmic.launcher',
        label: 'COSMIC Application Library',
        zhLabel: 'COSMIC 应用库',
        icon: 'magnifyingglass',
        description:
            'Floating rounded 16px COSMIC application library with a Type to search apps field, Library/Home/Office/System/Utilities chips, instant search results, an icon grid, and Up/Down/Enter/Escape navigation',
        builder: (ctx, {required host, required options, required compact}) {
          return CosmicLauncher(services: services, options: options);
        },
      ),
      KitModAtomSpec(
        id: 'cosmic.osd',
        label: 'COSMIC OSD Pill',
        zhLabel: 'COSMIC OSD 胶囊',
        icon: 'speaker.wave.3.fill',
        description:
            'Bottom-center libcosmic OSD pill with teal accent fill for volume, brightness, mute, DND, caffeine, night light, and power profiles, using a tight ShellInputRegion above windows with a two second cold-boot guard',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return CosmicOsdHost(
            services: scope.services,
            environment: scope.environment,
          );
        },
      ),
    ]);
  }
}
