/// Standalone installable Denial plugin providing Noctalia Shell
/// (`id: 'capsule'`, look `'noctalia'`) through Denial's `@Plugin()` /
/// `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/noctalia_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'noctalia_manifest.dart';
import 'src/noctalia_bar.dart';
import 'src/noctalia_drawer.dart';
import 'src/noctalia_launcher.dart';
import 'src/noctalia_notifications.dart';
import 'src/noctalia_osd.dart';

export 'noctalia_manifest.dart';

/// Compiled native Dart desktop pack plugin for Noctalia Shell.
@Provides(ShellNativeExtension)
final class NoctaliaShellNativeExtension implements ShellNativeUiExtension {
  const NoctaliaShellNativeExtension();

  @override
  String get id => 'noctalia_shell';

  @override
  String get name => 'Noctalia Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kNoctaliaWindowFrameSpec);
    context.registerLook(kNoctaliaLook);
    context.registerPreset(kNoctaliaPreset);
    ShellPreset.registerAlias('noctalia', 'capsule');
    ShellPreset.registerAlias('caelestia', 'capsule');
    context.manifests
      ..registerBuiltin(noctaliaShellManifest)
      ..registerAlias('noctalia', 'capsule')
      ..registerAlias('caelestia', 'capsule')
      ..registerAlias('hyprpanel', 'capsule')
      ..registerAlias('axshell', 'capsule')
      ..registerAlias('clavis', 'capsule')
      ..registerAlias('noctalia_shell', 'capsule');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'noctalia.bar',
        label: 'Noctalia Concave Capsule Bar',
        zhLabel: 'Noctalia 凹角胶囊顶栏',
        icon: 'menubar.rectangle',
        description: 'Concave fused translucent capsule strip with morphing workspace capsules, focused app pill, clock with live media ticker, telemetry, network, Bluetooth, volume wheel, battery, and drawer trigger',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return NoctaliaBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'noctalia.drawer',
        label: 'Noctalia Attached Drawer',
        zhLabel: 'Noctalia 贴边抽屉',
        icon: 'slider.horizontal.3',
        description: 'Full-height right-edge attached drawer with hero card, Control / Media / System tabs, 2x3 toggle pods, accent sliders, weather and calendar pod, vitals rings, and live notification feed',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return NoctaliaDrawerSurface(
            services: context.services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'noctalia.notifications',
        label: 'Noctalia Notification Drawer',
        zhLabel: 'Noctalia 通知抽屉',
        icon: 'bell.badge',
        description: 'Right-edge notification and calendar drawer with DND toggle, Clear All, grouped accent-bordered cards, and interactive month calendar',
        builder: (ctx, {required host, required options, required compact}) =>
            const NoctaliaNotificationSurface(),
      ),
      KitModAtomSpec(
        id: 'noctalia.launcher',
        label: 'Noctalia Capsule Launcher',
        zhLabel: 'Noctalia 胶囊启动器',
        icon: 'magnifyingglass',
        description: 'Floating rounded capsule launcher with pill search field, Up/Down/Enter/Escape navigation, HCT focus ring, app grid, and quick shell commands',
        builder: (ctx, {required host, required options, required compact}) {
          return NoctaliaLauncherSurface(
            services: context.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'noctalia.osd',
        label: 'Noctalia Glowing Capsule OSD',
        zhLabel: 'Noctalia 发光胶囊 OSD',
        icon: 'speaker.wave.3.fill',
        description: 'Bottom-center glowing capsule OSD for volume, brightness, DND, caffeine, and night light with accent progress fill, spring reveal, and a two second cold-boot guard',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return NoctaliaOsdHost(
            services: scope.services,
            environment: scope.environment,
          );
        },
      ),
    ]);
  }
}
