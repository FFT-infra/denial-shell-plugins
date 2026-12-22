import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_theme.dart';

/// One deduplicated dock app: the app id, its representative window, and
/// whether that window holds focus.
class _DuxDockApp {
  const _DuxDockApp({
    required this.appId,
    required this.name,
    required this.windowId,
    required this.focused,
  });

  final String appId;
  final String name;
  final int windowId;
  final bool focused;
}

/// 1:1 translation of `Modules/Dock/Dock.qml` + `DockBody.qml` +
/// `DockAppButton.qml` and `ARCHIVE/.../dock.js` as a native 120Hz surface.
///
/// Centered M3 capsule dock: 44px primary-container launcher, 1x28 separators,
/// 46px app buttons with 30px icons and the exact 16/6x3 focus indicator,
/// then 44px dashboard and settings buttons. Bound to atom `dux.dock`.
class DuxDockSurface extends ConsumerWidget {
  const DuxDockSurface({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  void _dispatch(String id, [Map<String, Object?> params = const {}]) {
    unawaited(
      shellActions.dispatch(ShellActionEnvelope(id: id, params: params)),
    );
  }

  List<_DuxDockApp> _apps(List<DenialWindow> windows, int? foregroundId) {
    final byAppId = <String, _DuxDockApp>{};
    for (final win in windows) {
      final appId = win.appId.trim();
      final key = appId.isEmpty ? 'win_${win.windowId}' : appId;
      final focused = win.windowId == foregroundId;
      final existing = byAppId[key];
      final name = win.title.trim();
      final next = _DuxDockApp(
        appId: appId,
        name: name.isEmpty ? (appId.isEmpty ? key : appId) : name,
        windowId: win.windowId,
        focused: focused,
      );
      if (existing == null) {
        byAppId[key] = next;
      } else if (focused || !existing.focused) {
        byAppId[key] = _DuxDockApp(
          appId: existing.appId,
          name: existing.name,
          windowId: next.windowId,
          focused: existing.focused || focused,
        );
      }
    }
    return byAppId.values.take(10).toList(growable: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final windows = ref.watch(
      shellControllerProvider.select((s) => s.openAppWindows),
    );
    final foregroundId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.windowId),
    );
    final apps = _apps(windows, foregroundId);

    final nodes = <Widget>[
      _launcherButton(context, c, zh),
      if (apps.isNotEmpty) _separator(c),
      for (final app in apps) _appButton(context, c, app),
      _separator(c),
      _iconButton(
        context,
        c,
        icon: KitIcons.squareGrid,
        label: zh ? '仪表盘' : 'Dashboard',
        onTap: () => _dispatch(
          'surface.toggle',
          const <String, Object?>{'surfaceId': 'dux.dash'},
        ),
      ),
      _iconButton(
        context,
        c,
        icon: KitIcons.gear,
        label: zh ? '设置' : 'Settings',
        onTap: () => _dispatch(
          'dialog.open',
          const <String, Object?>{'kind': 'settings'},
        ),
      ),
    ];

    // The host already positions the edge box at the bottom; center the
    // capsule horizontally and leave the 6px floor gap `dock.js` draws.
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Center(
        child: DuxPopoutSurface(
          radius: 22,
          padding: const EdgeInsets.all(7),
          child: Row(mainAxisSize: MainAxisSize.min, children: _spaced(nodes)),
        ),
      ),
    );
  }

  List<Widget> _spaced(List<Widget> nodes) {
    final out = <Widget>[];
    for (var i = 0; i < nodes.length; i++) {
      if (i > 0) out.add(const SizedBox(width: 6));
      out.add(nodes[i]);
    }
    return out;
  }

  Widget _launcherButton(BuildContext context, DuxThemeColors c, bool zh) {
    return Semantics(
      button: true,
      label: zh ? '应用抽屉' : 'App drawer',
      child: GestureDetector(
        onTap: () => _dispatch(
          'surface.toggle',
          const <String, Object?>{'surfaceId': 'dux.launcher'},
        ),
        onSecondaryTap: () => _dispatch('omni_launcher.toggle'),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: c.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: DuxDistroEmblem(size: 22, tint: c.onPrimaryContainer),
          ),
        ),
      ),
    );
  }

  Widget _separator(DuxThemeColors c) {
    return Container(
      width: 1,
      height: 28,
      decoration: BoxDecoration(
        color: c.outlineLight,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }

  Widget _appButton(BuildContext context, DuxThemeColors c, _DuxDockApp app) {
    return Semantics(
      button: true,
      selected: app.focused,
      label: app.name,
      child: GestureDetector(
        onTap: () => services.activateWindow(app.windowId),
        child: AnimatedContainer(
          duration: DuxBarMetrics.fastSpatial,
          curve: DuxBarMetrics.fastSpatialCurve,
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: app.focused
                ? c.surfaceContainerHighest
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (app.appId.isNotEmpty)
                SizedBox.square(
                  dimension: 30,
                  child: services.buildApplicationIcon(context, app.appId),
                )
              else
                BarGlyph(KitIcons.macwindow, size: 26, color: c.text),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: DuxBarMetrics.fastSpatial,
                curve: DuxBarMetrics.fastSpatialCurve,
                width: app.focused ? 16 : 6,
                height: 3,
                decoration: BoxDecoration(
                  color: app.focused
                      ? c.primary
                      : c.textMuted.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconButton(
    BuildContext context,
    DuxThemeColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: c.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(child: BarGlyph(icon, size: 18, color: c.text)),
        ),
      ),
    );
  }
}
