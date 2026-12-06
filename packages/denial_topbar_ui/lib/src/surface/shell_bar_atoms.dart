import 'dart:async';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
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
import 'package:denial_services/tray_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_button.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../island/morphing_blob_container.dart';
import '../system_menu.dart';
import '../system_menu_icon.dart';
import '../tray_fold_bar.dart';
import 'bar_chrome_shell.dart';
import 'bar_strip_surface.dart';
import 'bar_zone_layout.dart';
import 'shell_osd_host.dart';

bool _barAtomsRegistered = false;

Color _barInk(BuildContext context) =>
    BarChromeInkScope.maybeInkOf(context) ??
    context.shellTheme.colors.textPrimary;

String _surfaceIdFor(BuildContext context, [String fallback = 'primary']) =>
    ShellSurfaceHostScope.maybeOf(context)?.surface.id ??
    KitModPanelScope.of(context).surfaceId ??
    fallback;

int _monitorIdFor(BuildContext context, WidgetRef ref) =>
    ShellSurfaceHostScope.maybeOf(context)?.output.monitorId ??
    KitModPanelScope.of(context).output?.monitorId ??
    ref.read(displayLayoutProvider)?.mainOutput?.monitorId ??
    0;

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
      id: 'bar.zone_layout',
      label: 'Three-Zone Bar Layout',
      zhLabel: '三区溢出布局容器',
      icon: 'rectangle.split.3x1',
      description: 'Responsive 3-zone container with automatic +N overflow fold',
      builder: (context, {required host, required options, required compact}) {
        final sid = _surfaceIdFor(context, 'bar');
        final ink = _barInk(context);
        return BarZoneLayout(
          surfaceId: sid,
          ink: ink,
          leading: <Widget>[
            KitModRenderer(
              spec: const KitModSpec(
                id: 'zl_ws',
                name: 'Workspaces',
                root: KitModNode(
                  id: 'zl_ws_n',
                  kind: KitModNodeKind.atom,
                  atomId: 'bar.workspaces',
                ),
              ),
              host: host,
            ),
          ],
          center: KitModRenderer(
            spec: const KitModSpec(
              id: 'zl_clk',
              name: 'Clock',
              root: KitModNode(
                id: 'zl_clk_n',
                kind: KitModNodeKind.atom,
                atomId: 'bar.clock',
              ),
            ),
            host: host,
          ),
          trailing: <Widget>[
            KitModRenderer(
              spec: const KitModSpec(
                id: 'zl_cc',
                name: 'CC',
                root: KitModNode(
                  id: 'zl_cc_n',
                  kind: KitModNodeKind.atom,
                  atomId: 'bar.status_control_center',
                ),
              ),
              host: host,
            ),
          ],
        );
      },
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
              final l10n = ctx.l10n;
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
              return BarButton(
                ink: ink,
                onTap: () {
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
                child: Text(
                  label,
                  style: BarType.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: ink,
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
      description: 'Compact Wi-Fi icon opening Wi-Fi popover',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: () => openControlSubpage('wifi'),
            child: Icon(KitIcons.wifi, size: 15, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_bluetooth',
      label: 'Status Bluetooth',
      zhLabel: '状态栏蓝牙',
      icon: 'bluetooth',
      description: 'Compact Bluetooth icon opening Bluetooth popover',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: () => openControlSubpage('bluetooth'),
            child: Icon(KitIcons.bluetooth, size: 15, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_volume',
      label: 'Status Volume',
      zhLabel: '状态栏音量',
      icon: 'speaker.wave.3',
      description: 'Compact Volume icon opening Audio popover',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: () => openControlSubpage('audio'),
            child: Icon(KitIcons.volumeUp, size: 15, color: _barInk(context)),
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
              return BarButton(
                ink: ink,
                onTap: () => openControlSubpage('battery'),
                child: Text(
                  '${bat.capacity}%',
                  style: BarType.caption.copyWith(fontSize: 11.5, color: ink),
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
      description: 'Quick keyboard/input popover trigger',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: () => openControlSubpage('input'),
            child: Icon(KitIcons.globe, size: 14, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_search',
      label: 'Status Search',
      zhLabel: '状态栏搜索',
      icon: 'magnifyingglass',
      description: 'Triggers application launcher',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: services.toggleLauncher,
            child: Icon(KitIcons.search, size: 14, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_notifications',
      label: 'Status Notifications',
      zhLabel: '状态栏通知开关',
      icon: 'bell',
      description: 'Bell trigger toggling Notification Centre',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 28,
            padding: EdgeInsets.zero,
            onTap: () => KitRequests.send(KitRequests.notificationCentre),
            child: Icon(KitIcons.bell, size: 14, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'bar.status_control_center',
      label: 'Status Control Centre',
      zhLabel: '控制中心图标',
      icon: 'switch.2',
      description: 'Control Centre glyph opening primaryPanel',
      builder: (context, {required host, required options, required compact}) =>
          BarButton(
            ink: _barInk(context),
            width: 34,
            padding: EdgeInsets.zero,
            onTap: () => KitRequests.send(KitRequests.controlCentre),
            child: ControlCentreGlyph(size: 15, color: _barInk(context)),
          ),
    ),
    KitModAtomSpec(
      id: 'tray.fold_bar',
      label: 'Collapsible System Tray',
      zhLabel: '可收纳系统托盘',
      icon: 'tray.full',
      description: 'Surface-isolated tray item fold strip',
      builder: (context, {required host, required options, required compact}) =>
          Consumer(
            builder: (ctx, ref, _) {
              final sid = _surfaceIdFor(ctx, 'primary');
              final trayState = shellSurfaceRuntime.trayState(sid);
              final settings =
                  ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
              final ids = ref.watch(services.trayItemIds);
              trayNames.resolve(ids);
              final part = partitionTrayIds(
                ids,
                settings: settings,
                resolveKey: (id) => trayNames.of(id).key,
                usageCounts: trayUsage.counts,
              );
              final ink = _barInk(ctx);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (part.folded.isNotEmpty)
                    BarButton(
                      ink: ink,
                      width: 24,
                      padding: EdgeInsets.zero,
                      onTap: trayState.toggle,
                      child: Icon(
                        KitIcons.chevronLeft,
                        size: 12,
                        color: ink,
                      ),
                    ),
                  for (final id in part.visible)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: buildTrayIcons(
                        ctx,
                        services: services,
                        settings: settings,
                        ink: ink,
                        itemIds: <String>[id],
                        horizontal: true,
                        crossExtent: BarTokens.height,
                      ),
                    ),
                ],
              );
            },
          ),
    ),
    KitModAtomSpec(
      id: 'island.host',
      label: 'Dynamic Island Host',
      zhLabel: '灵动岛容器',
      icon: 'capsule.portrait.fill',
      description:
          'Standalone SDF morphing pill/notch host bound to per-surface IslandEngine',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        final sid = _surfaceIdFor(context, 'island');
        final outName = scope?.output.name ?? '';
        final engine = shellSurfaceRuntime.islandEngine(
          sid,
          outputName: outName,
        );
        final isNotch = scope?.surface.config['placement'] == 'edgeNotch';
        return Consumer(
          builder: (ctx, ref, _) {
            final media = ref.watch(services.media).value;
            engine.setMedia(media?.playing ?? false);
            final expanded = engine.expanded;
            final w = expanded ? 340.0 : (media?.playing == true ? 176.0 : 124.0);
            final h = expanded ? 92.0 : (isNotch ? 32.0 : 34.0);
            return MorphingBlobContainer(
              targetWidth: w,
              targetHeight: h,
              targetRadius: h / 2,
              notch: isNotch,
              debugLabel: 'denial_shell.island.$sid',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (engine.expanded) {
                    engine.collapse(DateTime.now());
                  } else {
                    engine.expand();
                  }
                  shellSurfaceRuntime.setLocalState(
                    outName,
                    sid,
                    'expanded',
                    engine.expanded,
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        media?.playing == true
                            ? KitIcons.playFill
                            : KitIcons.sparkles,
                        size: 13,
                        color: const Color(0xffffffff),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          media?.playing == true && media!.title.isNotEmpty
                              ? media.title
                              : 'Denial',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 12,
                            color: const Color(0xffffffff),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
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
