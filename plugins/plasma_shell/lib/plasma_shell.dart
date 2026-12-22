/// Standalone installable Denial plugin providing KDE Plasma 6 Breeze
/// (`id: 'plasma'`) through Denial's `@Plugin()` /
/// `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/plasma_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'plasma_manifest.dart';
import 'src/plasma_kickoff.dart';
import 'src/plasma_krunner.dart';
import 'src/plasma_notifications.dart';
import 'src/plasma_osd.dart';
import 'src/plasma_panel.dart';
import 'src/plasma_system_tray.dart';

export 'plasma_manifest.dart';

/// Compiled native Dart desktop pack plugin for KDE Plasma 6 Breeze.
@Provides(ShellNativeExtension)
final class PlasmaShellNativeExtension implements ShellNativeUiExtension {
  const PlasmaShellNativeExtension();

  @override
  String get id => 'plasma_shell';

  @override
  String get name => 'KDE Plasma Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kPlasmaWindowFrameSpec);
    context.registerLook(kPlasmaLook);
    context.registerPreset(kPlasmaPreset);
    ShellPreset.registerAlias('kde', 'plasma');
    ShellPreset.registerAlias('breeze', 'plasma');
    context.manifests
      ..registerBuiltin(plasmaShellManifest)
      ..registerAlias('kde', 'plasma')
      ..registerAlias('breeze', 'plasma')
      ..registerAlias('plasma_shell', 'plasma');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    final services = context.services;
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'plasma.panel',
        label: 'Plasma Floating Bottom Panel',
        zhLabel: 'Plasma 底部悬浮面板',
        icon: 'menubar.rectangle',
        description:
            'Floating Breeze bottom panel with Kickoff launcher, workspace pager, icon-only task manager with a 3px active bar, system tray with volume wheel, network, Bluetooth, battery, notifications, and the clock, defloating flush when a maximized window touches it',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return PlasmaPanelSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'plasma.system_tray',
        label: 'Breeze System Tray Flyout',
        zhLabel: 'Breeze 系统托盘弹出页',
        icon: 'slider.horizontal.3',
        description:
            'Breeze system tray flyout with Overview, Networks, Audio, Bluetooth, Power and Brightness, and Clipboard applet tabs, live Wi-Fi connect, audio sinks, Bluetooth pairing, Night Color, Caffeine, and clipboard history',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return PlasmaSystemTrayPanel(
            services: services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'plasma.notifications',
        label: 'Breeze Notifications & Calendar',
        zhLabel: 'Breeze 通知与日历',
        icon: 'bell.badge',
        description:
            'Breeze notification feed with Do Not Disturb and Clear History, grouped cards, and a month calendar with a large time and date header, Today, and a blue selected date',
        builder: (ctx, {required host, required options, required compact}) =>
            const PlasmaNotificationPanel(),
      ),
      KitModAtomSpec(
        id: 'plasma.kickoff',
        label: 'Plasma Kickoff Launcher',
        zhLabel: 'Plasma Kickoff 启动器',
        icon: 'square.grid.2x2',
        description:
            'Breeze Kickoff launcher with avatar and account name, search field, category rail, application grid, keyboard navigation, and a session footer',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          final resolved = scope?.services ?? services;
          return PlasmaKickoffSurface(services: resolved, options: options);
        },
      ),
      KitModAtomSpec(
        id: 'plasma.krunner',
        label: 'Plasma KRunner Command Bar',
        zhLabel: 'Plasma KRunner 快捷命令栏',
        icon: 'magnifyingglass',
        description:
            'Breeze top-center KRunner quick-command bar with instant application search, a live arithmetic calculator with Enter-to-copy, and Plasma system/session commands',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          final resolved = scope?.services ?? services;
          return PlasmaKRunnerSurface(services: resolved, options: options);
        },
      ),
      KitModAtomSpec(
        id: 'plasma.osd',
        label: 'Breeze Bottom-Center OSD',
        zhLabel: 'Breeze 底部 OSD',
        icon: 'speaker.wave.3.fill',
        description:
            'Breeze bottom-center OSD for volume, brightness, Night Color, Caffeine, and Do Not Disturb with a thin blue progress bar, the upstream 1800 ms timeout, and a two second cold-boot guard',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return PlasmaOsdHost(
            services: scope.services,
            environment: scope.environment,
          );
        },
      ),
    ]);
  }
}
