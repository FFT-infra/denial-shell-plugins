import 'dart:async';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart'
    show kitOpenPanel, kitOpenPanelForMonitor, kitOpenPanelsByMonitor;
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_services/clock_label.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_button.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status_menus.dart';
import '../bar_tokens.dart';
import '../dux/dux_bar_surface.dart';
import '../dux/dux_control_center.dart';
import '../dux/dux_notifications.dart';
import '../dux/dux_osd.dart';
import '../dux/dux_qr_code.dart';
import '../l10n.dart';
import '../system_menu.dart';
import '../system_menu_icon.dart';
import 'bar_chrome_shell.dart';
import 'bar_strip_surface.dart';
import 'shell_bar_status_atoms.dart';
import 'shell_osd_host.dart';

bool _barAtomsRegistered = false;

Color _barInk(BuildContext context) =>
    BarChromeInkScope.maybeInkOf(context) ??
    context.shellTheme.colors.textPrimary;

int _monitorIdFor(BuildContext context, WidgetRef ref) =>
    ShellSurfaceHostScope.maybeOf(context)?.output.monitorId ??
    KitModPanelScope.of(context).output?.monitorId ??
    ref.read(displayLayoutProvider)?.mainOutput?.monitorId ??
    0;

String _outputNameFor(BuildContext context) =>
    ShellSurfaceHostScope.maybeOf(context)?.output.name ??
    KitModPanelScope.of(context).output?.name ??
    '';

/// Resolves the canonical open panel ID and active primary-panel subpage ID
/// on the atom's output so declarative `BarButton` atoms stay highlighted
/// while their popover or subpage is open.
Widget _watchAtomOpenState(
  BuildContext context,
  WidgetRef ref,
  Widget Function(String? openPanelId, String? activeSubpageId) builder,
) => _BarAtomOpenScope(
  monitorId: _monitorIdFor(context, ref),
  outputName: _outputNameFor(context),
  builder: builder,
);

class _BarAtomOpenScope extends StatefulWidget {
  const _BarAtomOpenScope({
    required this.monitorId,
    required this.outputName,
    required this.builder,
  });

  final int monitorId;
  final String outputName;
  final Widget Function(String? openPanelId, String? activeSubpageId) builder;

  @override
  State<_BarAtomOpenScope> createState() => _BarAtomOpenScopeState();
}

class _BarAtomOpenScopeState extends State<_BarAtomOpenScope> {
  @override
  void initState() {
    super.initState();
    kitOpenPanelsByMonitor.addListener(_onChanged);
    kitOpenPanel.addListener(_onChanged);
    shellSurfaceRuntime.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitOpenPanelsByMonitor.removeListener(_onChanged);
    kitOpenPanel.removeListener(_onChanged);
    shellSurfaceRuntime.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final raw = kitOpenPanelForMonitor(widget.monitorId);
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final ccId = manifest?.surfaceBySlot('primaryPanel')?.id;
    final ncId = manifest?.surfaceBySlot('notificationPanel')?.id;
    final String? openId;
    if (raw == null) {
      openId = null;
    } else if (ccId != null && raw == ccId) {
      openId = 'controlcenter';
    } else if (ncId != null && raw == ncId) {
      openId = 'clock';
    } else {
      openId = raw;
    }
    final activeSub = openId == 'controlcenter' && ccId != null
        ? shellSurfaceRuntime.activeSubpage(ccId, outputName: widget.outputName)
        : null;
    return widget.builder(openId, activeSub);
  }
}

/// Registers generic declarative Bar, Island, Tray Fold, and OSD atoms (`A1`–
/// `A6`, `B1`–`B3`) into [kitModAtoms].
void registerShellBarAtoms(ShellServices services) {
  if (_barAtomsRegistered) return;
  _barAtomsRegistered = true;

  void dispatch(ShellActionEnvelope env) => unawaited(shellActions.dispatch(env));

  void openControlSubpage(String subpageId) {
    final ccId = shellManifestRegistry
            .resolveActive(kitPreset.value)
            ?.surfaceBySlot('primaryPanel')
            ?.id ??
        'mac.control_center';
    unawaited(
      shellActions
          .dispatch(
            ShellActionEnvelope(
              id: 'surface.open',
              params: <String, Object?>{'surfaceId': ccId},
            ),
          )
          .then((res) {
            if (!res.isOk) return;
            dispatch(
              ShellActionEnvelope(
                id: 'surface.push_subpage',
                params: <String, Object?>{
                  'surfaceId': ccId,
                  'subpageId': subpageId,
                },
              ),
            );
          }),
    );
  }

  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'bar.strip',
      label: 'System Menu Bar',
      zhLabel: '系统菜单栏',
      icon: 'menubar.rectangle',
      description: 'Full live top/edge menu bar host inside ShellLayerHost',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        return BarStripSurface(
          monitorId: scope.output.monitorId,
          environment: scope.environment,
          services: scope.services,
          surfaceId: scope.surface.id,
          surface: scope.surface,
        );
      },
    ),
    KitModAtomSpec(
      id: 'bar.pills',
      label: 'Capsule Pill Bar',
      zhLabel: '独立胶囊顶栏',
      icon: 'menubar.rectangle',
      description:
          'JSON-configured translucent capsule/segment/minimal bar with dynamic left/center/right widgets, distro launcher, workspaces, real-icon focused window, seconds clock, notepad, telemetry, battery, control center, and power menu',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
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
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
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
      builder: (context, {required host, required options, required compact}) {
        final panelScope = KitModPanelScope.of(context);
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
      builder: (context, {required host, required options, required compact}) {
        final panelScope = KitModPanelScope.of(context);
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
      builder: (context, {required host, required options, required compact}) =>
          const DuxNotificationCenterPanel(),
    ),
    KitModAtomSpec(
      id: 'dux.notifications',
      label: 'Dux Notification Center (Alias)',
      zhLabel: 'Dux 通知中心（别名）',
      icon: 'bell.badge',
      description: 'Backwards-compatible alias for panel.notifications_grouped',
      builder: (context, {required host, required options, required compact}) =>
          const DuxNotificationCenterPanel(),
    ),
    KitModAtomSpec(
      id: 'osd.capsule',
      label: 'Interactive Capsule OSD',
      zhLabel: '交互式胶囊 OSD',
      icon: 'speaker.wave.3.fill',
      description:
          'Floating translucent capsule OSD for volume, brightness, mic mute, DND, and Keep Awake with live theme tonal adaptation',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        return DuxOsdHost(
          services: scope.services,
          environment: scope.environment,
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
      builder: (context, {required host, required options, required compact}) {
        final data = '${options['data'] ?? ''}'.trim();
        if (data.isEmpty) return const SizedBox.shrink();
        final size = ((options['size'] as num?)?.toDouble() ?? 120.0)
            .clamp(48.0, 260.0);
        return Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: CustomPaint(
            painter: DuxQrCodePainter(data),
          ),
        );
      },
    ),
    KitModAtomSpec(
      id: 'dux.osd',
      label: 'Dux Capsule OSD (Alias)',
      zhLabel: 'Dux 胶囊 OSD（别名）',
      icon: 'speaker.wave.3.fill',
      description: 'Backwards-compatible alias for osd.capsule',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        return DuxOsdHost(
          services: scope.services,
          environment: scope.environment,
        );
      },
    ),
    KitModAtomSpec(
      id: 'bar.zone_layout',
      label: 'Three-Zone Bar Layout',
      zhLabel: '三区溢出布局容器',
      icon: 'rectangle.split.3x1',
      description: 'Responsive 3-zone container with automatic +N overflow fold',
      builder: (context, {required host, required options, required compact}) =>
          buildZoneLayoutAtom(context, host: host, options: options),
    ),
    KitModAtomSpec(
      id: 'bar.system_menu',
      label: 'System Menu Button',
      zhLabel: '系统菜单按钮',
      icon: 'apple.logo',
      description: 'Distro/system logo opening launcher or shell settings',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final ink = _barInk(ctx);
              final bar =
                  ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
              return BarSystemMenu(
                glyph: SystemMenuGlyph(
                  iconId: bar.systemMenuIcon,
                  ink: ink,
                  colorful: bar.systemMenuIconColorful,
                  customImagePath: bar.systemMenuIconPath,
                ),
                open: false,
                ink: ink,
                onToggle: () => dispatch(
                  const ShellActionEnvelope(
                    id: 'dialog.open',
                    params: <String, Object?>{'kind': 'settings'},
                  ),
                ),
                onOpenLauncher: services.toggleLauncher,
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.app_menu',
      label: 'Active Application',
      zhLabel: '当前应用标题',
      icon: 'macwindow',
      description: 'Focused application name on the active display',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final mid = _monitorIdFor(ctx, ref);
              final wins = ref.watch(services.windows(mid));
              final focused = wins.where((w) => w.active).firstOrNull;
              final title = (focused?.appId ?? 'Desktop').trim();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  title.isEmpty ? 'Desktop' : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13,
                    color: _barInk(ctx),
                  ),
                ),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.workspaces',
      label: 'Workspaces Strip',
      zhLabel: '工作区指示条',
      icon: 'squares.leading.rectangle',
      description: 'Interactive workspace switcher pills',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final mid = _monitorIdFor(ctx, ref);
              final ws = ref.watch(services.workspace(mid));
              final ink = _barInk(ctx);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var id = 1; id <= ws.count; id++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: BarButton(
                        onTap: () => services.switchWorkspace(
                          monitorId: mid,
                          workspaceId: id,
                        ),
                        open: ws.active == id,
                        ink: ink,
                        width: 22,
                        padding: EdgeInsets.zero,
                        child: Text(
                          '$id',
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: ws.active == id
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: ink.withValues(
                              alpha: ws.active == id || ws.occupied.contains(id)
                                  ? 1.0
                                  : 0.48,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'app.icon',
      label: 'Application Icon',
      zhLabel: '应用图标',
      icon: 'macwindow',
      description:
          'Renders the native desktop application icon for an appId (or the focused window when omitted)',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final rawId = '${options['appId'] ?? ''}'.trim();
              final size = ((options['size'] as num?)?.toDouble() ?? 15.0)
                  .clamp(10.0, 64.0);
              var appId = rawId;
              if (appId.isEmpty) {
                final mid = _monitorIdFor(ctx, ref);
                final wins = ref.watch(services.windows(mid));
                appId =
                    wins.where((w) => w.active).firstOrNull?.appId.trim() ?? '';
              }
              if (appId.isEmpty) {
                return BarGlyph(
                  KitIcons.macwindow,
                  size: size * 0.9,
                  color: _barInk(ctx),
                );
              }
              return SizedBox.square(
                dimension: size,
                child: services.buildApplicationIcon(ctx, appId),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.window_title',
      label: 'Window Title',
      zhLabel: '窗口标题',
      icon: 'text.alignleft',
      description: 'Focused window title label',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final mid = _monitorIdFor(ctx, ref);
              final wins = ref.watch(services.windows(mid));
              final focused = wins.where((w) => w.active).firstOrNull;
              if (focused == null || focused.title.trim().isEmpty) {
                return const SizedBox.shrink();
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    focused.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(color: _barInk(ctx)),
                  ),
                ),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.taskbar',
      label: 'Window Taskbar',
      zhLabel: '任务栏窗口切换',
      icon: 'rectangle.stack',
      description: 'Clickable running windows on current workspace',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final mid = _monitorIdFor(ctx, ref);
              final wins = ref.watch(services.windows(mid));
              final ink = _barInk(ctx);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final w in wins.take(6))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: BarButton(
                        onTap: () => dispatch(
                          ShellActionEnvelope(
                            id: 'window.activate',
                            params: <String, Object?>{'windowId': w.id},
                            target: ShellActionTarget(monitorId: mid),
                          ),
                        ),
                        open: w.active,
                        ink: ink,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 110),
                          child: Text(
                            w.title.isEmpty ? w.appId : w.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(color: ink),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.clock',
      label: 'Menu Bar Clock',
      zhLabel: '菜单栏时钟',
      icon: 'clock',
      description: 'Live bar clock toggling Notification Centre',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final now = ref.watch(services.clock).value ?? DateTime.now();
              final l10n = ctx.kitL10n;
              final ink = _barInk(ctx);
              final hh = now.hour.toString().padLeft(2, '0');
              final mm = now.minute.toString().padLeft(2, '0');
              final ss = now.second.toString().padLeft(2, '0');
              final timePart = options['showSeconds'] == true
                  ? '$hh:$mm:$ss'
                  : '$hh:$mm';
              final datePart = options['showDate'] != false
                  ? clockDateLabel(
                      weekday: options['showWeekday'] != false
                          ? localizedWeekday(l10n, now.weekday)
                          : '',
                      month: localizedMonth(l10n, now.month),
                      day: now.day,
                      monthNumber: now.month,
                    ).trim()
                  : '';
              final label = datePart.isEmpty ? timePart : '$datePart $timePart';
              return _watchAtomOpenState(
                ctx,
                ref,
                (openId, _) => BarButton(
                  ink: ink,
                  open: openId == 'clock',
                  onTap: () => handleBarClockPrimaryTap(
                    ref,
                    onOpenNotifications: () {
                      final ncId = shellManifestRegistry
                              .resolveActive(kitPreset.value)
                              ?.surfaceBySlot('notificationPanel')
                              ?.id ??
                          'mac.notification_center';
                      dispatch(
                        ShellActionEnvelope(
                          id: 'surface.toggle',
                          params: <String, Object?>{'surfaceId': ncId},
                        ),
                      );
                    },
                  ),
                  onSecondaryTapAt: (pos) => showClockContextMenu(
                    ref: ref,
                    at: pos,
                    onOpenClockSettings: () =>
                        openBarSettingsFromAtom(ref, pageId: 'bar#items'),
                    onOpenBarSettings: () => openBarSettingsFromAtom(ref),
                  ),
                  child: Text(
                    label,
                    style: BarType.clock.copyWith(
                      fontSize: BarTokens.menuFontSize,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.privacy_dots',
      label: 'Privacy Dots',
      zhLabel: '隐私指示点',
      icon: 'mic.fill',
      description: 'Orange/red indicator when mic or screen capture is active',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final rec = ref.watch(screenRecordingProvider).recording;
              if (!rec) return const SizedBox.shrink();
              return Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: const BoxDecoration(
                  color: Color(0xffff9f0a),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_wifi',
      label: 'Status Wi-Fi',
      zhLabel: '状态栏 Wi-Fi',
      icon: 'wifi',
      description: 'Live Wi-Fi indicator opening Wi-Fi subpage',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, activeSub) => buildLiveWifiStatusAtom(
                ctx,
                options: options,
                open:
                    openId == 'wifi' ||
                    (openId == 'controlcenter' && activeSub == 'wifi'),
                onTap: () => openControlSubpage('wifi'),
                onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                  ref: ref,
                  itemId: 'wifi',
                  at: pos,
                ),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_bluetooth',
      label: 'Status Bluetooth',
      zhLabel: '状态栏蓝牙',
      icon: 'bluetooth',
      description: 'Live Bluetooth indicator opening Bluetooth subpage',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, activeSub) => buildLiveBluetoothStatusAtom(
                ctx,
                options: options,
                open:
                    openId == 'bluetooth' ||
                    (openId == 'controlcenter' && activeSub == 'bluetooth'),
                onTap: () => openControlSubpage('bluetooth'),
                onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                  ref: ref,
                  itemId: 'bluetooth',
                  at: pos,
                ),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_bt',
      label: 'Status Bluetooth',
      zhLabel: '状态栏蓝牙',
      icon: 'bluetooth',
      description: 'Live Bluetooth indicator alias opening Bluetooth subpage',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, activeSub) => buildLiveBluetoothStatusAtom(
                ctx,
                options: options,
                open:
                    openId == 'bluetooth' ||
                    (openId == 'controlcenter' && activeSub == 'bluetooth'),
                onTap: () => openControlSubpage('bluetooth'),
                onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                  ref: ref,
                  itemId: 'bluetooth',
                  at: pos,
                ),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_volume',
      label: 'Status Volume',
      zhLabel: '状态栏音量',
      icon: 'speaker.wave.3',
      description: 'Live Volume indicator with wheel adjust opening Audio subpage',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, activeSub) => buildLiveVolumeStatusAtom(
                ctx,
                options: options,
                open:
                    openId == 'volume' ||
                    (openId == 'controlcenter' &&
                        (activeSub == 'sound' || activeSub == 'volume')),
                onTap: () => openControlSubpage('sound'),
                onSecondaryTapAt: (pos) {
                  final settings =
                      ref.read(barSettingsProvider).value ??
                      BarSettings.defaults;
                  showStatusVisibilityContextMenu(
                    ref: ref,
                    panelId: 'status-item-menu:volume',
                    at: pos,
                    current: settings.volumeVisibility,
                    onSelect: (mode) => ref
                        .read(barSettingsProvider.notifier)
                        .save((s) => s.withVolumeVisibility(mode)),
                  );
                },
                dispatch: dispatch,
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_battery',
      label: 'Status Battery',
      zhLabel: '状态栏电池',
      icon: 'battery.100',
      description: 'Live battery percentage pill',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final bat = ref.watch(services.battery);
              if (bat.capacity == null) return const SizedBox.shrink();
              final ink = _barInk(ctx);
              return _watchAtomOpenState(
                ctx,
                ref,
                (openId, activeSub) => BarButton(
                  ink: ink,
                  open:
                      openId == 'battery' ||
                      (openId == 'controlcenter' && activeSub == 'battery'),
                  onTap: () => openControlSubpage('battery'),
                  onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                    ref: ref,
                    itemId: 'battery',
                    at: pos,
                  ),
                  child: Text(
                    '${bat.capacity}%',
                    style: BarType.caption.copyWith(fontSize: 11.5, color: ink),
                  ),
                ),
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_keyboard',
      label: 'Keyboard Layout',
      zhLabel: '输入法指示',
      icon: 'keyboard',
      description: 'Live keyboard layout and IME indicator with tap switch',
      builder: (context, {required host, required options, required compact}) =>
          buildLiveKeyboardStatusAtom(
            context,
            options: options,
            dispatch: dispatch,
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_search',
      label: 'Status Search',
      zhLabel: '状态栏搜索',
      icon: 'magnifyingglass',
      description: 'Triggers application launcher',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, _) => BarButton(
                ink: _barInk(ctx),
                open:
                    openId == 'search' ||
                    openId == 'launcher' ||
                    openId == 'mac.spotlight',
                width: 28,
                padding: EdgeInsets.zero,
                onTap: services.toggleLauncher,
                onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                  ref: ref,
                  itemId: 'search',
                  at: pos,
                ),
                child: Icon(KitIcons.search, size: 14, color: _barInk(ctx)),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_notifications',
      label: 'Status Notifications',
      zhLabel: '状态栏通知开关',
      icon: 'bell',
      description: 'Bell trigger toggling Notification Centre',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, _) => BarButton(
                ink: _barInk(ctx),
                open: openId == 'clock' || openId == 'notifications',
                width: 28,
                padding: EdgeInsets.zero,
                onTap: () => KitRequests.send(KitRequests.notificationCentre),
                onSecondaryTapAt: (pos) => showStatusRemoveContextMenu(
                  ref: ref,
                  itemId: 'notifications',
                  at: pos,
                ),
                child: Icon(KitIcons.bell, size: 14, color: _barInk(ctx)),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_control_center',
      label: 'Status Control Centre',
      zhLabel: '控制中心图标',
      icon: 'switch.2',
      description: 'Control Centre glyph opening primaryPanel',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) => _watchAtomOpenState(
              ctx,
              ref,
              (openId, _) => BarButton(
                ink: _barInk(ctx),
                open: openId == 'controlcenter',
                width: 34,
                padding: EdgeInsets.zero,
                onTap: () => KitRequests.send(KitRequests.controlCentre),
                onSecondaryTapAt: (pos) {
                  final settings =
                      ref.read(barSettingsProvider).value ??
                      BarSettings.defaults;
                  showControlCenterIconContextMenu(
                    ref: ref,
                    at: pos,
                    settings: settings,
                    onEditControls: openControlCenterEditModeFromAtom,
                    onOpenBarSettings: () => openBarSettingsFromAtom(ref),
                  );
                },
                child: ControlCentreGlyph(size: 15, color: _barInk(ctx)),
              ),
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'tray.fold_bar',
      label: 'Collapsible System Tray',
      zhLabel: '可收纳系统托盘',
      icon: 'tray.full',
      description: 'Surface-isolated tray item fold strip',
      builder: (context, {required host, required options, required compact}) =>
          LiveTrayFoldBarAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'island.host',
      label: 'Dynamic Island Host',
      zhLabel: '灵动岛容器',
      icon: 'capsule.portrait.fill',
      description:
          'Standalone SDF morphing pill/notch host bound to per-surface IslandEngine',
      builder: (context, {required host, required options, required compact}) =>
          StandaloneIslandHostAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'osd.watcher',
      label: 'OSD Overlay Watcher',
      zhLabel: 'OSD 浮层监听器',
      icon: 'speaker.wave.3.fill',
      description: 'Passive volume/brightness/charging OSD trigger',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        return ShellOsdHost(
          services: scope.services,
          environment: scope.environment,
        );
      },
    ),
  ]);
}
