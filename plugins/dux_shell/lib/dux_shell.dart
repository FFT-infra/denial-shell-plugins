/// Standalone installable Denial plugin providing Dux Shell (`id: 'dux'`)
/// via Denial's `@Plugin()` / `@Provides(ShellNativeExtension)` composition.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/dux_shell
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'dux_manifest.dart';
import 'src/bar_pills_settings_section.dart';
import 'src/dux_app_drawer.dart';
import 'src/dux_bar_surface.dart';
import 'src/dux_control_center.dart';
import 'src/dux_dash.dart';
import 'src/dux_dock.dart';
import 'src/dux_notifications.dart';
import 'src/dux_osd.dart';
import 'src/dux_qr_code.dart';

export 'dux_manifest.dart';

/// Compiled native Dart desktop pack plugin for Dux Shell.
@Provides(ShellNativeExtension)
final class DuxShellNativeExtension implements ShellNativeUiExtension {
  const DuxShellNativeExtension();

  @override
  String get id => 'dux_shell';

  @override
  String get name => 'Dux Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 20;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context.registerWindowFrame(kDuxWindowFrameSpec);
    context.registerLook(kDuxLook);
    context.registerPreset(kDuxPreset);
    ShellPreset.registerAlias('dux_shell', 'dux');
    ShellPreset.registerAlias('material', 'dux');
    ShellPreset.registerAlias('dms', 'dux');
    // `material` and `dms` keep older DMS/Material presets resolving to the
    // one canonical Dux manifest.
    context.manifests
      ..registerBuiltin(duxShellManifest)
      ..registerAlias('dux_shell', 'dux')
      ..registerAlias('material', 'dux')
      ..registerAlias('dms', 'dux');
  }

  @override
  void registerUi(ShellNativeUiContext context) {
    final services = context.services;
    context.registerAtoms(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'bar.pills',
        label: 'Capsule Pill Bar',
        zhLabel: '独立胶囊顶栏',
        icon: 'menubar.rectangle',
        description:
            'JSON-configured translucent capsule/segment/minimal bar with dynamic left/center/right widgets, distro launcher, workspaces, real-icon focused window, seconds clock, notepad, telemetry, battery, control center, and power menu',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return DuxBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'dux.bar',
        label: 'Dux Pill Bar (Alias)',
        zhLabel: 'Dux 独立胶囊顶栏（别名）',
        icon: 'menubar.rectangle',
        description: 'Backwards-compatible alias for bar.pills',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return DuxBarSurface(
            monitorId: scope.output.monitorId,
            services: scope.services,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'panel.tile_grid_2d',
        label: '7-Column Control Center Grid',
        zhLabel: '7 列网格控制中心',
        icon: 'switch.2',
        description:
            'JSON-configured 7-column Control Center with split icon-box toggles, inline accordion detail views, and live tile editor',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return DuxControlCenterPanel(
            services: services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'dux.control_center',
        label: 'Dux Control Center (Alias)',
        zhLabel: 'Dux 控制中心（别名）',
        icon: 'switch.2',
        description: 'Backwards-compatible alias for panel.tile_grid_2d',
        builder: (ctx, {required host, required options, required compact}) {
          final panelScope = KitModPanelScope.of(ctx);
          return DuxControlCenterPanel(
            services: services,
            output: panelScope.output,
            options: options,
          );
        },
      ),
      KitModAtomSpec(
        id: 'panel.notifications_grouped',
        label: 'Grouped Notification Center',
        zhLabel: '分组通知中心',
        icon: 'bell.badge',
        description:
            'Grouped notification center with DndPresets timed menu, Active/History tabs, and swipe-to-dismiss cards',
        builder: (ctx, {required host, required options, required compact}) =>
            const DuxNotificationCenterPanel(),
      ),
      KitModAtomSpec(
        id: 'dux.notifications',
        label: 'Dux Notification Center (Alias)',
        zhLabel: 'Dux 通知中心（别名）',
        icon: 'bell.badge',
        description: 'Backwards-compatible alias for panel.notifications_grouped',
        builder: (ctx, {required host, required options, required compact}) =>
            const DuxNotificationCenterPanel(),
      ),
      KitModAtomSpec(
        id: 'dux.launcher',
        label: 'Dux App Drawer',
        zhLabel: 'Dux 应用抽屉',
        icon: 'square.grid.2x2',
        description:
            'Native M3 app drawer with rounded search pill, category filter chips, 4-column grid and list views, running-app focus, and keyboard launch',
        builder: (ctx, {required host, required options, required compact}) =>
            DuxAppDrawerPanel(services: services, options: options),
      ),
      KitModAtomSpec(
        id: 'dux.dock',
        label: 'Dux Floating Dock',
        zhLabel: 'Dux 浮动程序坞',
        icon: 'dock.rectangle',
        description:
            'Native Dux M3 capsule dock with launcher, running apps with focus indicators, dashboard and settings actions',
        builder: (ctx, {required host, required options, required compact}) =>
            DuxDockSurface(services: services, options: options),
      ),
      KitModAtomSpec(
        id: 'dux.dash',
        label: 'Dux Dashboard',
        zhLabel: 'Dux 仪表盘',
        icon: 'square.grid.2x2',
        description:
            'Native DDash with Overview, Media, Notifications, Weather, Wallpaper, and Wellbeing tabs in Dark and Light',
        builder: (ctx, {required host, required options, required compact}) {
          // The host passes `initialTab` as surface local state on open, so the
          // clock and weather pills land on their own tab in one click.
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          final panel = KitModPanelScope.of(ctx);
          final sid = panel.surfaceId ?? scope?.surface.id;
          var tab = (options['initialTab'] as num?)?.toInt() ?? 0;
          if (sid != null && scope != null) {
            final live = shellSurfaceRuntime.localState(
              scope.output.name,
              sid,
            )['initialTab'];
            if (live is num) tab = live.toInt();
          }
          return DuxDashPanel(
            services: services,
            initialTab: tab < 0
                ? 0
                : tab > 5
                ? 5
                : tab,
          );
        },
      ),
      KitModAtomSpec(
        id: 'osd.capsule',
        label: 'Interactive Capsule OSD',
        zhLabel: '交互式胶囊 OSD',
        icon: 'speaker.wave.3.fill',
        description:
            'Floating translucent capsule OSD for volume, brightness, mic mute, DND, and Keep Awake with live theme tonal adaptation',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return DuxOsdHost(
            services: scope.services,
            environment: scope.environment,
            showOsd: true,
            showNotifications: options['includeNotifications'] == true,
          );
        },
      ),
      KitModAtomSpec(
        id: 'dux.osd',
        label: 'Dux Capsule OSD (Alias)',
        zhLabel: 'Dux 胶囊 OSD（别名）',
        icon: 'speaker.wave.3.fill',
        description: 'Backwards-compatible alias for osd.capsule',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return DuxOsdHost(
            services: scope.services,
            environment: scope.environment,
            showOsd: true,
            showNotifications: options['includeNotifications'] == true,
          );
        },
      ),
      KitModAtomSpec(
        id: 'dux.notification_banner',
        label: 'Dux Notification Banners',
        zhLabel: 'Dux 通知横幅',
        icon: 'bell.badge.fill',
        description:
            'Top-right floating notification banner stack claiming the notificationBanner slot',
        builder: (ctx, {required host, required options, required compact}) {
          final scope = ShellSurfaceHostScope.maybeOf(ctx);
          if (scope == null) return const SizedBox.shrink();
          return DuxOsdHost(
            services: scope.services,
            environment: scope.environment,
            showOsd: false,
            showNotifications: true,
          );
        },
      ),
      KitModAtomSpec(
        id: 'util.qr_code',
        label: 'QR Code Matrix',
        zhLabel: '二维码渲染器',
        icon: 'qrcode',
        description:
            'Pure-Dart ISO/IEC 18004 QR code renderer for Wi-Fi sharing or URLs',
        builder: (ctx, {required host, required options, required compact}) {
          final data = '${options['data'] ?? ''}'.trim();
          if (data.isEmpty) return const SizedBox.shrink();
          final size = ((options['size'] as num?)?.toDouble() ?? 120.0).clamp(
            48.0,
            260.0,
          );
          return Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: CustomPaint(painter: DuxQrCodePainter(data)),
          );
        },
      ),
    ]);

    context.registerSettingsSection('bar', 'dux.bar_pills', (
      ctx, {
      required hubId,
      required primaryBar,
    }) {
      if (primaryBar == null) return null;
      final atomId = primaryBar.root.atomId;
      if (atomId != 'bar.pills' && atomId != 'dux.bar') return null;
      return BarPillsSettingsSection(
        manifestDefaults: primaryBar.root.atomOptions,
      );
    });
  }
}
