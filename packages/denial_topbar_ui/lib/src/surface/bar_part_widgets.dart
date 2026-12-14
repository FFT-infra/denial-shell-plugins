import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kMiddleMouseButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../active_window.dart';
import '../app_menu.dart';
import '../app_menus.dart';
import '../bar_button.dart';
import '../bar_mac_menu_strip.dart';
import '../bar_menu.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';

typedef ActiveBarApp = ({
  int id,
  String appId,
  String title,
  DenialWindow? window,
});

ActiveBarApp? resolveActiveBarApp(
  WidgetRef ref,
  ShellServices services,
  int monitorId, {
  required bool watch,
}) {
  final desktopVisible = watch
      ? ref.watch(services.desktopVisible)
      : ref.read(services.desktopVisible);
  final picked = watch
      ? ref.watch(
          services.windows(monitorId).select(
            (windows) => resolveActiveBarWindow(
              monitorWindows: <ActiveWindowCandidate>[
                for (final w in windows)
                  ActiveWindowCandidate(
                    id: w.id,
                    appId: w.appId,
                    title: w.title,
                    active: w.active,
                    minimized: w.minimized,
                  ),
              ],
              desktopVisible: desktopVisible,
            ),
          ),
        )
      : resolveActiveBarWindow(
          monitorWindows: <ActiveWindowCandidate>[
            for (final w in ref.read(services.windows(monitorId)))
              ActiveWindowCandidate(
                id: w.id,
                appId: w.appId,
                title: w.title,
                active: w.active,
                minimized: w.minimized,
              ),
          ],
          desktopVisible: desktopVisible,
        );
  if (picked == null) return null;
  final canOpen = watch
      ? ref.watch(
          shellControllerProvider.select((s) {
            final raw = s.windowByObjectId(picked.id);
            return raw != null && raw.isUserApp && !raw.minimized;
          }),
        )
      : true;
  final raw = ref.read(shellControllerProvider).windowByObjectId(picked.id);
  final DenialWindow? window =
      canOpen && raw != null && raw.isUserApp && !raw.minimized ? raw : null;
  return (
    id: picked.id,
    appId: picked.appId,
    title: picked.title,
    window: window,
  );
}

String resolveBarAppName(
  Iterable<LaunchableApplication> applications,
  DenialWindow window,
) => resolveBarAppNameForId(applications, window.appId);

String resolveBarAppNameForId(
  Iterable<LaunchableApplication> applications,
  String appId,
) {
  if (appId.isEmpty) return 'Denial';
  final match = applications.firstWhere(
    (application) =>
        application.appId == appId || application.windowAppIds.contains(appId),
    orElse: () => LaunchableApplication(
      id: appId,
      appId: appId,
      name: '',
      windowAppIds: const <String>[],
    ),
  );
  if (match.name.isNotEmpty) return match.name;
  final segment = appId.split('.').last;
  if (segment.isEmpty) return 'Denial';
  return segment[0].toUpperCase() + segment.substring(1);
}

class _TrayCrowdedHide extends StatefulWidget {
  const _TrayCrowdedHide({required this.trayState, required this.child});

  final ShellTrayFoldState trayState;
  final Widget child;

  @override
  State<_TrayCrowdedHide> createState() => _TrayCrowdedHideState();
}

class _TrayCrowdedHideState extends State<_TrayCrowdedHide> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.trayState.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant _TrayCrowdedHide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.trayState, widget.trayState)) {
      oldWidget.trayState.removeListener(_onChanged);
      widget.trayState.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.trayState.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hideForTray =
        widget.trayState.inlineExpanded || widget.trayState.draggingActive;
    final d = KitMotion.duration(context, const Duration(milliseconds: 220));
    return ClipRect(
      child: AnimatedAlign(
        duration: d,
        curve: KitMotion.outCubic,
        alignment: Alignment.centerLeft,
        widthFactor: hideForTray ? 0 : 1,
        child: AnimatedOpacity(
          duration: d,
          curve: KitMotion.out,
          opacity: hideForTray ? 0 : 1,
          child: IgnorePointer(ignoring: hideForTray, child: widget.child),
        ),
      ),
    );
  }
}

/// Focused application name menu trigger (`BarPart.app`).
class BarAppMenuPart extends ConsumerWidget {
  const BarAppMenuPart({
    required this.services,
    required this.monitorId,
    required this.horizontal,
    required this.side,
    required this.openPanelId,
    required this.appKey,
    required this.traySurfaceId,
    required this.ink,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final bool horizontal;
  final PanelEdge side;
  final String? openPanelId;
  final GlobalKey appKey;
  final String traySurfaceId;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final showIcon = options['showIcon'] is bool
        ? options['showIcon'] as bool
        : settings.barShowAppIcon;
    final bold = options['bold'] is bool ? options['bold'] as bool : true;
    final maxWidth =
        (options['maxWidth'] as num?)?.toDouble().clamp(80.0, 420.0) ?? 220.0;
    final compact = settings.barCompactMode;
    final active = resolveActiveBarApp(ref, services, monitorId, watch: true);
    Widget appWidget;
    if (active == null) {
      appWidget = horizontal
          ? BarTitle(label: 'Denial', ink: ink, bold: bold)
          : const SizedBox.shrink();
    } else {
      final appName = resolveBarAppNameForId(
        ref.watch(services.applications),
        active.appId,
      );
      final window = active.window;
      final VoidCallback? onTap = window == null
          ? null
          : () {
              final latest =
                  ref.read(shellControllerProvider).windowByObjectId(active.id) ??
                  window;
              _openMenu(context, ref, latest, appName);
            };
      final Widget? icon =
          !horizontal ? services.buildApplicationIcon(context, active.appId) : null;
      if (horizontal && showIcon) {
        appWidget = KeyedSubtree(
          key: appKey,
          child: BarButton(
            open: openPanelId == 'app',
            ink: ink,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 6 : BarTokens.itemPadding,
            ),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox.square(
                    dimension: 15,
                    child: services.buildApplicationIcon(context, active.appId),
                  ),
                  SizedBox(width: compact ? 4 : 6),
                  Flexible(
                    child: Text(
                      appName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (bold ? BarType.appName : BarType.item).copyWith(
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        appWidget = KeyedSubtree(
          key: appKey,
          child: BarTitle(
            label: appName,
            ink: ink,
            bold: bold,
            icon: icon,
            maxWidth: horizontal ? maxWidth : null,
            open: openPanelId == 'app',
            onTap: onTap,
          ),
        );
      }
    }
    Widget combined = appWidget;
    if (horizontal) {
      combined = ValueListenableBuilder<bool>(
        valueListenable: kitMacHorizontalMenuBar,
        builder: (context, showMacMenu, _) {
          if (!showMacMenu) return appWidget;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              appWidget,
              BarMacMenuStrip(
                services: services,
                monitorId: monitorId,
                side: side,
                ink: ink,
                compact: compact,
              ),
            ],
          );
        },
      );
    }
    if (!horizontal || !settings.trayHideAppMenusWhenCrowded) {
      return combined;
    }
    return _TrayCrowdedHide(
      trayState: shellSurfaceRuntime.trayState(traySurfaceId),
      child: combined,
    );
  }

  void _openMenu(
    BuildContext context,
    WidgetRef ref,
    DenialWindow window,
    String appName,
  ) {
    showBarMenu(
      ref: ref,
      panelId: 'app',
      anchor: appKey,
      vertical: !horizontal,
      fromRight: side == PanelEdge.right,
      entries: (context) => appMenuEntries(
        context,
        ref,
        window: window,
        appName: appName,
        services: services,
      ),
    );
  }
}

/// Focused window title bar module (`BarPart.windowTitle`).
class BarWindowTitlePart extends ConsumerWidget {
  const BarWindowTitlePart({
    required this.services,
    required this.monitorId,
    required this.horizontal,
    required this.side,
    required this.openPanelId,
    required this.windowTitleKey,
    required this.ink,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final bool horizontal;
  final PanelEdge side;
  final String? openPanelId;
  final GlobalKey windowTitleKey;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final maxWidth =
        (options['maxWidth'] as num?)?.toDouble().clamp(
          BarMetric.windowTitleMaxWidthMin,
          BarMetric.windowTitleMaxWidthMax,
        ) ??
        settings.windowTitleMaxWidth;
    final showIcon = options['showIcon'] is bool
        ? options['showIcon'] as bool
        : settings.windowTitleShowIcon;
    final clickAction = options['clickAction'] is String
        ? options['clickAction'] as String
        : 'menu';
    final active = resolveActiveBarApp(ref, services, monitorId, watch: true);
    if (active == null) return const SizedBox.shrink();
    final appName = resolveBarAppNameForId(
      ref.watch(services.applications),
      active.appId,
    );
    final title = active.title.trim().isNotEmpty ? active.title.trim() : appName;
    final window = active.window;

    void openWindowMenu() {
      if (window == null) return;
      final latest =
          ref.read(shellControllerProvider).windowByObjectId(active.id) ??
          window;
      showBarMenu(
        ref: ref,
        panelId: 'windowTitle',
        anchor: windowTitleKey,
        vertical: !horizontal,
        fromRight: side == PanelEdge.right,
        entries: (context) => appMenuEntries(
          context,
          ref,
          window: latest,
          appName: appName,
          services: services,
        ),
      );
    }

    final VoidCallback? onTap = switch (clickAction) {
      'menu' => window == null ? null : openWindowMenu,
      'minimize' => () => services.minimizeWindow(active.id),
      'close' => window == null
          ? null
          : () {
              final latest =
                  ref.read(shellControllerProvider).windowByObjectId(active.id) ??
                  window;
              ref.read(shellControllerProvider.notifier).closeWindow(latest);
            },
      _ => null,
    };

    return KeyedSubtree(
      key: windowTitleKey,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if (event.kind == PointerDeviceKind.mouse &&
              (event.buttons & kMiddleMouseButton) != 0) {
            services.minimizeWindow(active.id);
          }
        },
        child: BarButton(
          open: openPanelId == 'windowTitle',
          ink: ink,
          tooltip: title,
          onTap: onTap,
          onSecondaryTap: window == null ? null : openWindowMenu,
          padding: horizontal
              ? EdgeInsets.symmetric(horizontal: settings.barCompactMode ? 5 : 8)
              : EdgeInsets.zero,
          width: horizontal ? null : 30,
          child: !horizontal
              ? SizedBox.square(
                  dimension: 16,
                  child: services.buildApplicationIcon(context, active.appId),
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (showIcon) ...<Widget>[
                        SizedBox.square(
                          dimension: 14,
                          child: services.buildApplicationIcon(
                            context,
                            active.appId,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.item.copyWith(color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Compact running-window taskbar chips (`BarPart.taskbar`).
class BarTaskbarPart extends ConsumerWidget {
  const BarTaskbarPart({
    required this.services,
    required this.monitorId,
    required this.horizontal,
    required this.ink,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final bool horizontal;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentWorkspaceOnly = options['currentWorkspaceOnly'] is bool
        ? options['currentWorkspaceOnly'] as bool
        : true;
    final showTitle = options['showTitle'] is bool
        ? options['showTitle'] as bool
        : true;
    final maxItems = (options['maxItems'] as num?)?.round().clamp(2, 16) ?? 8;
    final shell = ref.watch(shellControllerProvider);
    final compact =
        (ref.watch(barSettingsProvider).value ?? BarSettings.defaults)
            .barCompactMode;
    final activeSpace = ref.watch(services.workspace(monitorId)).active;
    final apps = ref.watch(services.applications);
    final windows = <DenialWindow>[
      for (final w in shell.openAppWindows)
        if (w.isUserApp &&
            w.monitorId == monitorId &&
            (!currentWorkspaceOnly || w.workspaceId == activeSpace))
          w,
    ].take(maxItems).toList(growable: false);
    if (windows.isEmpty) return const SizedBox.shrink();
    final fgId = shell.foregroundWindow?.objectId;

    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < windows.length; i++) ...<Widget>[
          if (i > 0) const SizedBox.square(dimension: 2),
          () {
            final win = windows[i];
            final focused = win.objectId == fgId && !win.minimized;
            final urgent = win.wantsAttention && !focused;
            final appName = resolveBarAppName(apps, win);
            final label = win.title.trim().isNotEmpty
                ? win.title.trim()
                : appName;
            return Listener(
              key: ValueKey<int>(win.objectId),
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) {
                if (event.kind == PointerDeviceKind.mouse &&
                    (event.buttons & kMiddleMouseButton) != 0) {
                  ref.read(shellControllerProvider.notifier).closeWindow(win);
                }
              },
              child: Opacity(
                opacity: win.minimized && !urgent ? 0.55 : 1.0,
                child: DecoratedBox(
                  decoration: urgent
                      ? BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: const Color(0xFFFF8C00).withValues(alpha: 0.72),
                            width: 1,
                          ),
                        )
                      : const BoxDecoration(),
                  child: BarButton(
                    ink: ink,
                    open: focused,
                    tooltip: label,
                    width: !horizontal ? 30 : (!showTitle ? 28 : null),
                    padding: horizontal && showTitle
                        ? EdgeInsets.symmetric(horizontal: compact ? 5 : 7)
                        : EdgeInsets.zero,
                    onTap: () {
                      if (focused) {
                        services.minimizeWindow(win.windowId);
                      } else {
                        if (win.workspaceId != activeSpace) {
                          services.switchWorkspace(
                            monitorId: monitorId,
                            workspaceId: win.workspaceId,
                          );
                        }
                        services.activateWindow(win.objectId);
                      }
                    },
                    child: horizontal && showTitle
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 112),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                SizedBox.square(
                                  dimension: 14,
                                  child: services.buildApplicationIcon(
                                    context,
                                    win.appId,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: BarType.caption.copyWith(
                                      color: ink,
                                      fontWeight: focused || urgent
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (urgent) ...<Widget>[
                                  const SizedBox(width: 4),
                                  Container(
                                    width: 5,
                                    height: 5,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFF8C00),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: <Widget>[
                              SizedBox.square(
                                dimension: 15,
                                child: services.buildApplicationIcon(
                                  context,
                                  win.appId,
                                ),
                              ),
                              if (urgent)
                                Positioned(
                                  right: -2,
                                  top: -2,
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFF8C00),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            );
          }(),
        ],
      ],
    );
  }
}
