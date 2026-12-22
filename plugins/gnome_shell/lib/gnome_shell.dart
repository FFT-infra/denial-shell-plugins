/// Standalone installable Denial plugin providing GNOME 46/47/48 Adwaita
/// (`id: 'gnome'`, look `'gnome'`) through Denial's `@Plugin()` /
/// `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/gnome_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'gnome_manifest.dart';
import 'src/gnome_bar.dart';
import 'src/gnome_date_menu.dart';
import 'src/gnome_osd.dart';
import 'src/gnome_overview.dart';
import 'src/gnome_quick_settings.dart';

export 'gnome_manifest.dart';

/// Compiled native Dart desktop pack plugin for GNOME 46/47/48 Adwaita.
@Provides(ShellNativeExtension)
final class GnomeShellNativeExtension implements ShellNativeUiExtension {
  const GnomeShellNativeExtension();

  @override
  String get id => 'gnome_shell';

  @override
  String get name => 'GNOME Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kGnomeWindowFrameSpec);
    context.registerLook(kGnomeLook);
    context.registerPreset(kGnomePreset);
    ShellPreset.registerAlias('adwaita', 'gnome');
    ShellPreset.registerAlias('gnome_shell', 'gnome');
    context.manifests
      ..registerBuiltin(gnomeShellManifest)
      ..registerAlias('adwaita', 'gnome')
      ..registerAlias('gnome_shell', 'gnome');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    final services = context.services;
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'gnome.bar',
        label: 'GNOME Adwaita Top Bar',
        zhLabel: 'GNOME Adwaita 顶栏',
        icon: 'menubar.rectangle',
        description:
            'Solid 32px GNOME 46+ top bar with Activities dynamic workspace dots, centered Date and Clock pill with unread dot, and unified System Indicators pill',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return GnomeBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'gnome.quick_settings',
        label: 'GNOME Quick Settings',
        zhLabel: 'GNOME 快捷设置',
        icon: 'switch.2',
        description:
            'Adwaita Quick Settings popover with battery pill, circular utility buttons, volume and brightness sliders, 2-column pill toggles, and in-place accordion submenus',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return GnomeQuickSettingsPanel(
            services: services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'gnome.date_menu',
        label: 'GNOME Date & Notifications Popover',
        zhLabel: 'GNOME 日期与通知双栏面板',
        icon: 'bell.badge',
        description:
            'Centered 640px dual-pane GNOME DateMenu with live notification list, Do Not Disturb switch, Clear button, interactive Month Calendar, and weather summary',
        builder: (ctx, {required host, required options, required compact}) =>
            GnomeDateMenuPanel(options: options),
      ),
      KitModAtomSpec(
        id: 'gnome.overview',
        label: 'GNOME Activities Overview',
        zhLabel: 'GNOME 活动概览与应用网格',
        icon: 'magnifyingglass',
        description:
            'Full-screen GNOME Activities Overview with pill search field, workspace strip, running window chips, and 6-column application grid',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return GnomeOverviewSurface(
            monitorId: panelScope.output?.monitorId ?? 0,
            services: services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'gnome.osd',
        label: 'GNOME Adwaita OSD Pill',
        zhLabel: 'GNOME Adwaita 胶囊 OSD',
        icon: 'speaker.wave.3.fill',
        description:
            'Bottom-center Adwaita OSD pill for volume, brightness, mic, DND, keep awake, night light, and power mode with a tight ShellInputRegion and 2-second cold-boot guard',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return GnomeOsdHost(
            services: scope.services,
            environment: scope.environment,
          );
        },
      ),
    ]);
  }
}
