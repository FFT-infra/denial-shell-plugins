import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../launcher/omni_launcher_sources.dart' show readOmniDockPinnedAppIds;
import 'fluent_taskbar_atoms.dart';
import 'fluent_taskbar_model.dart';

/// Dedicated independent Windows 11 48px Fluent bottom taskbar surface
/// (`taskbar.surface`), completely decoupled from `denial_dock_ui`'s macOS
/// wave-magnified Dock.
///
/// Layout:
/// - Far left: Weather / Widgets board trigger (`TaskbarWidgetsButtonAtom`)
/// - Center: Fluent Start button (left-click Start Menu, right-click Win+X),
///   Search pill, Task View, and flat 40x40 Windows 11 app buttons with bottom
///   active/running/attention indicator pills
/// - Far right: System tray overflow chevron, IME indicator, Quick Settings
///   pill, 2-line stacked clock with unread badge, and Show Desktop sliver
class FluentTaskbarSurface extends ConsumerStatefulWidget {
  const FluentTaskbarSurface({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<FluentTaskbarSurface> createState() =>
      _FluentTaskbarSurfaceState();
}

class _FluentTaskbarSurfaceState extends ConsumerState<FluentTaskbarSurface> {
  List<String> _pinnedIds = const <String>[];

  @override
  void initState() {
    super.initState();
    _reloadPinned();
    shellSurfaceInstances.addListener(_reloadPinned);
    shellSurfaceRuntime.dockRuntime('primary').attach(_onDockLayout);
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_reloadPinned);
    scheduleMicrotask(
      () => shellSurfaceRuntime.dockRuntime('primary').detach(_onDockLayout),
    );
    super.dispose();
  }

  void _onDockLayout(Map<String, Object?> _) {
    // Independent Windows 11 Taskbar owns its own Fluent layout; attaching to
    // the primary dock runtime signals to the anti-brick bar guard that the
    // taskbar is live so the hidden top bar does not rescue-render beneath it.
  }

  void _reloadPinned() {
    final ids = readOmniDockPinnedAppIds().toList(growable: false);
    if (mounted) {
      setState(() => _pinnedIds = ids);
    } else {
      _pinnedIds = ids;
    }
  }

  void _toggleSlot(String slot, {String? fallbackActionId}) {
    final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    final sid = shellManifestRegistry.resolveSurfaceForSlot(activeId, slot)?.id;
    if (sid != null && sid.isNotEmpty) {
      unawaited(
        shellActions.dispatch(
          ShellActionEnvelope(
            id: 'surface.toggle',
            params: <String, Object?>{'surfaceId': sid},
          ),
        ),
      );
      return;
    }
    if (fallbackActionId != null) {
      unawaited(shellActions.dispatch(ShellActionEnvelope(id: fallbackActionId)));
    }
  }

  void _handleAppClick(
    FluentTaskbarAppItem item,
    List<DenialWindow> allWindows,
    Map<String, LaunchableApplication> appByKey,
  ) {
    final decision = resolveFluentTaskbarClick(item);
    switch (decision.kind) {
      case FluentTaskbarClickKind.launch:
        final app = appByKey[item.appId.toLowerCase()];
        if (app != null) {
          unawaited(widget.services.launchApplication(app.id));
        }
      case FluentTaskbarClickKind.activate:
        final id = decision.targetWindowId;
        if (id != null) {
          widget.services.activateWindow(id);
        }
      case FluentTaskbarClickKind.minimize:
        final id = decision.targetWindowId;
        if (id != null) {
          final target = allWindows.where((w) => w.objectId == id).firstOrNull;
          if (target != null) {
            ref.read(denialBridgeProvider).minimizeWindow(target);
          }
        }
    }
  }

  void _launchNewInstance(
    FluentTaskbarAppItem item,
    Map<String, LaunchableApplication> appByKey,
  ) {
    final app = appByKey[item.appId.toLowerCase()];
    if (app != null) {
      unawaited(widget.services.launchApplication(app.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = KitStyle.of(context).accent(theme);
    final zh = kitIsChinese(context);

    final shellState = ref.watch(shellControllerProvider);
    final apps = ref.watch(widget.services.applications);
    final trayItems = ref.watch(widget.services.trayItemIds);

    final appByKey = <String, LaunchableApplication>{};
    final appLabels = <String, String>{};
    for (final app in apps) {
      final k1 = app.id.trim().toLowerCase();
      final k2 = app.appId.trim().toLowerCase();
      if (k1.isNotEmpty) {
        appByKey[k1] = app;
        appLabels[k1] = app.name;
      }
      if (k2.isNotEmpty) {
        appByKey[k2] = app;
        appLabels[k2] = app.name;
      }
    }

    final activeWinId = shellState.foregroundWindow?.objectId;
    final openWindows = shellState.openAppWindows
        .where((w) => w.isUserApp)
        .toList(growable: false);
    final windowRefs = <FluentTaskbarWindowRef>[
      for (final w in openWindows)
        FluentTaskbarWindowRef(
          objectId: w.objectId,
          appId: w.appId,
          title: w.title,
          isActive: w.objectId == activeWinId,
          isMinimized: w.minimized,
          wantsAttention: w.wantsAttention,
        ),
    ];

    final effectivePins = _pinnedIds.isNotEmpty
        ? _pinnedIds
        : <String>[
            for (final app in apps.take(5))
              app.appId.isNotEmpty ? app.appId : app.id,
          ];
    final items = buildFluentTaskbarItems(
      pinnedAppIds: effectivePins,
      openWindows: windowRefs,
      appLabels: appLabels,
    );

    return Container(
      height: 48,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: ink.withValues(alpha: dark ? 0.14 : 0.10),
            width: 0.8,
          ),
        ),
      ),
      padding: const EdgeInsets.only(left: 10, right: 4),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          // Left: Weather & Widgets board button
          const Align(
            alignment: Alignment.centerLeft,
            child: TaskbarWidgetsButtonAtom(),
          ),
          // Center: Start, Search pill, Task View, and flat Windows 11 app buttons
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 210),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _WindowsStartButton(
                    accent: accent,
                    dark: dark,
                    ink: ink,
                    zh: zh,
                    onTap: () => _toggleSlot(
                      'launcherPanel',
                      fallbackActionId: 'omni_launcher.toggle',
                    ),
                    onSecondaryTap: () => _toggleSlot('launcherContextMenu'),
                  ),
                  const SizedBox(width: 4),
                  const TaskbarSearchPillAtom(),
                  const SizedBox(width: 4),
                  const TaskbarTaskViewAtom(),
                  const SizedBox(width: 4),
                  for (final item in items) ...<Widget>[
                    _FluentTaskbarAppButton(
                      item: item,
                      services: widget.services,
                      accent: accent,
                      dark: dark,
                      ink: ink,
                      onTap: () =>
                          _handleAppClick(item, openWindows, appByKey),
                      onMiddleTap: () => _launchNewInstance(item, appByKey),
                    ),
                    const SizedBox(width: 2),
                  ],
                ],
              ),
            ),
          ),
          // Right: Tray overflow chevron, IME, Quick Settings pill, Stacked clock, Show Desktop
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (trayItems.isNotEmpty)
                  Pressable(
                    onTap: () => unawaited(
                      shellActions.dispatch(
                        const ShellActionEnvelope(id: 'tray.open_search'),
                      ),
                    ),
                    scale: 0.94,
                    wash: true,
                    shape: BorderRadius.circular(5),
                    semanticLabel: zh ? '显示隐藏的系统托盘图标' : 'Show hidden tray icons',
                    child: SizedBox(
                      width: 28,
                      height: 38,
                      child: Center(
                        child: Icon(
                          KitIcons.chevronUp,
                          size: 13,
                          color: ink.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  ),
                const TaskbarImeAtom(),
                const SizedBox(width: 2),
                TaskbarQuickPillAtom(services: widget.services),
                const SizedBox(width: 2),
                const TaskbarClockStackedAtom(),
                const SizedBox(width: 4),
                const TaskbarShowDesktopAtom(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowsStartButton extends StatelessWidget {
  const _WindowsStartButton({
    required this.accent,
    required this.dark,
    required this.ink,
    required this.zh,
    required this.onTap,
    required this.onSecondaryTap,
  });

  final Color accent;
  final bool dark;
  final Color ink;
  final bool zh;
  final VoidCallback onTap;
  final VoidCallback onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final active = openId == 'windows.start_menu';
        return Listener(
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                event.buttons == kSecondaryMouseButton) {
              onSecondaryTap();
            }
          },
          child: Pressable(
            onTap: onTap,
            scale: 0.94,
            wash: true,
            shape: BorderRadius.circular(5),
            semanticLabel: zh ? '开始菜单（右键打开 Win+X）' : 'Start (right-click for Win+X)',
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: active
                    ? ink.withValues(alpha: dark ? 0.13 : 0.08)
                    : null,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Center(
                child: SizedBox.square(
                  dimension: 18,
                  child: CustomPaint(
                    painter: _FluentStartLogoPainter(accent: accent),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FluentStartLogoPainter extends CustomPainter {
  const _FluentStartLogoPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.6;
    final cell = (size.width - gap) / 2;
    final colors = <Color>[
      accent,
      accent.withValues(alpha: 0.88),
      accent.withValues(alpha: 0.82),
      accent.withValues(alpha: 0.72),
    ];
    final offsets = <Offset>[
      Offset.zero,
      Offset(cell + gap, 0),
      Offset(0, cell + gap),
      Offset(cell + gap, cell + gap),
    ];
    for (var i = 0; i < 4; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          offsets[i] & Size(cell, cell),
          const Radius.circular(1.4),
        ),
        Paint()..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(_FluentStartLogoPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class _FluentTaskbarAppButton extends StatelessWidget {
  const _FluentTaskbarAppButton({
    required this.item,
    required this.services,
    required this.accent,
    required this.dark,
    required this.ink,
    required this.onTap,
    required this.onMiddleTap,
  });

  final FluentTaskbarAppItem item;
  final ShellServices services;
  final Color accent;
  final bool dark;
  final Color ink;
  final VoidCallback onTap;
  final VoidCallback onMiddleTap;

  @override
  Widget build(BuildContext context) {
    final attentionColor = const Color(0xFFFFB900);
    final bg = item.wantsAttention
        ? attentionColor.withValues(alpha: dark ? 0.22 : 0.18)
        : item.isActive
        ? ink.withValues(alpha: dark ? 0.13 : 0.085)
        : null;
    final border = item.isActive
        ? Border.all(
            color: ink.withValues(alpha: dark ? 0.12 : 0.09),
            width: 0.7,
          )
        : null;
    final pillWidth = item.isActive
        ? 16.0
        : item.wantsAttention
        ? 12.0
        : 6.0;
    final pillColor = item.wantsAttention
        ? attentionColor
        : item.isActive
        ? accent
        : ink.withValues(alpha: dark ? 0.48 : 0.42);

    return Listener(
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            event.buttons == kMiddleMouseButton) {
          onMiddleTap();
        }
      },
      child: Pressable(
        onTap: onTap,
        scale: 0.94,
        wash: true,
        shape: BorderRadius.circular(5),
        semanticLabel: item.windowCount > 1
            ? '${item.title} (${item.windowCount})'
            : item.title,
        semanticSelected: item.isActive,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(5),
            border: border,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SizedBox.square(
                dimension: 24,
                child: services.buildApplicationIcon(context, item.appId),
              ),
              if (item.windowCount > 1)
                Positioned(
                  right: 3,
                  top: 3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3.5,
                      vertical: 0.5,
                    ),
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: dark ? 0.22 : 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${item.windowCount}',
                      style: KitTypography.caption.copyWith(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: ink.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ),
              if (item.isRunning)
                Positioned(
                  bottom: 2.5,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: pillWidth,
                    height: 3,
                    decoration: BoxDecoration(
                      color: pillColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
