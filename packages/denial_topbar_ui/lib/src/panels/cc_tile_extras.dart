import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show logindServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/tray_names.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import '../bar_status.dart' show buildTrayIcons;
import '../l10n.dart';
import '../tray_fold_bar.dart' show showTrayItemTierMenu;
import 'cc_tile_primitives.dart';
import 'tray_motion_widgets.dart' show TrayInteractiveSlot, TrayStaggerReveal;

/// Folded tray shelf rendered inside Control Centre when trayFold targets CC.
class CcTrayShelf extends ConsumerWidget {
  const CcTrayShelf({
    required this.services,
    required this.settings,
    required this.itemIds,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final List<String> itemIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    return CcTileSurface(
      radius: style.corner(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            Text(
              context.tr('System tray'),
              style: BarType.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < itemIds.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 5),
                        TrayStaggerReveal(
                          axis: Axis.horizontal,
                          index: i,
                          stepMs: 12,
                          maxDelayMs: 72,
                          slideOffset: 4.0,
                          child: GestureDetector(
                            onSecondaryTapUp: (details) => showTrayItemTierMenu(
                              context: context,
                              ref: ref,
                              key: trayNames.of(itemIds[i]).key,
                              title: trayNames.of(itemIds[i]).title,
                              settings: settings,
                              globalPosition: details.globalPosition,
                            ),
                            child: Tooltip(
                              message: trayNames.of(itemIds[i]).title,
                              child: TrayInteractiveSlot(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                radius: style.corner(8),
                                baseColor: ink.withValues(alpha: 0.08),
                                hoverColor: ink.withValues(alpha: 0.15),
                                pressColor: ink.withValues(alpha: 0.21),
                                hoverScale: 1.05,
                                pressScale: 0.91,
                                child: buildTrayIcons(
                                  context,
                                  services: services,
                                  settings: settings,
                                  ink: ink,
                                  itemIds: <String>[itemIds[i]],
                                  maxExtent: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 4x1 session power row dispatching pure [ShellActionEnvelope] actions.
class CcPowerRow extends ConsumerWidget {
  const CcPowerRow({super.key});

  void _triggerPower(String actionName, {bool confirm = true}) {
    unawaited(
      shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
    );
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: confirm ? 'power.confirm_action' : 'power.$actionName',
          params: confirm
              ? <String, Object?>{'action': actionName}
              : const <String, Object?>{},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionPowerProvider);
    final logind = ref.watch(logindServiceProvider);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final ink = theme.colors.textPrimary;
    final radius = floating ? style.corner(20) : style.radius(theme, 14);
    final shape = BorderRadius.circular(radius);

    bool can(SessionPowerAction action) =>
        session.busyAction == null && session.availabilityFor(action).enabled;
    final canLogOut =
        session.busyAction == null &&
        (session.availabilityFor(SessionPowerAction.logout).enabled ||
            logind.currentSnapshot.serviceAvailable);

    Widget btn(
      String label,
      IconData icon,
      VoidCallback? onTap, {
      VoidCallback? onLongPress,
    }) {
      Widget item = Pressable(
        onTap: onTap,
        scale: floating ? 1.0 : Pressable.large,
        wash: !floating,
        darken: true,
        shape: shape,
        child: CcTileSurface(
          radius: radius,
          interactive: onTap != null,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                BarGlyph(
                  icon,
                  size: 17,
                  color: onTap == null
                      ? ink.withValues(alpha: 0.35)
                      : ink.withValues(alpha: 0.9),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: onTap == null
                        ? ink.withValues(alpha: 0.35)
                        : ink.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (onLongPress != null) {
        item = GestureDetector(onLongPress: onLongPress, child: item);
      }
      return Expanded(child: item);
    }

    final buttons = <Widget>[
      if (session.availabilityFor(SessionPowerAction.suspend).enabled)
        btn(
          context.tr('Sleep'),
          BarIcons.moonFill,
          can(SessionPowerAction.suspend)
              ? () => _triggerPower('suspend', confirm: false)
              : null,
        ),
      btn(
        context.tr('Restart'),
        BarIcons.arrowClockwise,
        can(SessionPowerAction.reboot)
            ? () => _triggerPower(
                'reboot',
                confirm: !HardwareKeyboard.instance.isAltPressed,
              )
            : null,
        onLongPress: can(SessionPowerAction.reboot)
            ? () => _triggerPower('reboot', confirm: false)
            : null,
      ),
      btn(
        context.tr('Shut Down'),
        BarIcons.power,
        can(SessionPowerAction.powerOff)
            ? () => _triggerPower(
                'poweroff',
                confirm: !HardwareKeyboard.instance.isAltPressed,
              )
            : null,
        onLongPress: can(SessionPowerAction.powerOff)
            ? () => _triggerPower('poweroff', confirm: false)
            : null,
      ),
      if (canLogOut)
        btn(
          context.tr('Log Out'),
          BarIcons.arrowUp,
          () => _triggerPower(
            'logout',
            confirm: !HardwareKeyboard.instance.isAltPressed,
          ),
          onLongPress: () => _triggerPower('logout', confirm: false),
        ),
      btn(
        context.tr('Lock'),
        BarIcons.lockFill,
        can(SessionPowerAction.lock)
            ? () => _triggerPower('lock', confirm: false)
            : null,
      ),
    ];

    return Row(
      children: <Widget>[
        for (var i = 0; i < buttons.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          buttons[i],
        ],
      ],
    );
  }
}
