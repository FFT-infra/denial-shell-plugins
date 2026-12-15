import 'dart:async';

import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions, shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'l10n.dart';

/// Handles primary left-click on any Menu Bar Clock widget:
/// - Holding `Alt` (Option+Click) toggles Focus / Do Not Disturb immediately.
/// - Plain click delegates to [onOpenNotifications].
void handleBarClockPrimaryTap(
  WidgetRef ref, {
  required VoidCallback onOpenNotifications,
}) {
  if (HardwareKeyboard.instance.isAltPressed) {
    ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
    return;
  }
  onOpenNotifications();
}

/// Opens a compact glass context menu for binary status items (`wifi`,
/// `bluetooth`, `battery`, `search`, `clipboard`, `notifications`, `settings`).
void showStatusRemoveContextMenu({
  required WidgetRef ref,
  required String itemId,
  required Offset at,
  bool vertical = false,
}) {
  showBarMenu(
    ref: ref,
    panelId: 'status-item-menu:$itemId',
    at: at,
    vertical: vertical,
    minWidth: 132,
    entries: (ctx) => <BarMenuEntry>[
      BarMenuItem(
        label: ctx.tr('Remove from Menu Bar'),
        onSelected: () => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withStatusItemVisible(itemId, false)),
      ),
    ],
  );
}

/// Opens the 3-way macOS Menu Bar visibility menu (`Always Show in Menu Bar`,
/// `Show When Active`, `Don't Show in Menu Bar`) for contextual status icons.
void showStatusVisibilityContextMenu({
  required WidgetRef ref,
  required String panelId,
  required Offset at,
  required BarStatusVisibility current,
  required ValueChanged<BarStatusVisibility> onSelect,
  bool vertical = false,
}) {
  showBarMenu(
    ref: ref,
    panelId: panelId,
    at: at,
    vertical: vertical,
    minWidth: 168,
    entries: (ctx) => <BarMenuEntry>[
      BarMenuItem(
        label: ctx.tr('Always Show in Menu Bar'),
        checked: current == BarStatusVisibility.always,
        onSelected: () => onSelect(BarStatusVisibility.always),
      ),
      BarMenuItem(
        label: ctx.tr('Show When Active'),
        checked: current == BarStatusVisibility.whenActive,
        onSelected: () => onSelect(BarStatusVisibility.whenActive),
      ),
      BarMenuItem(
        label: ctx.tr("Don't Show in Menu Bar"),
        checked: current == BarStatusVisibility.never,
        onSelected: () => onSelect(BarStatusVisibility.never),
      ),
    ],
  );
}

/// Opens the right-click context menu for the Control Centre Menu Bar icon
/// outside its transient volume-morph window.
void showControlCenterIconContextMenu({
  required WidgetRef ref,
  required Offset at,
  required BarSettings settings,
  required VoidCallback onEditControls,
  required VoidCallback onOpenBarSettings,
  VoidCallback? onOpenControlCenterSettings,
  bool vertical = false,
}) {
  showBarMenu(
    ref: ref,
    panelId: 'status-item-menu:controlcenter',
    at: at,
    vertical: vertical,
    minWidth: 206,
    entries: (ctx) => <BarMenuEntry>[
      BarMenuItem(
        label: ctx.tr('Edit Controls…'),
        onSelected: onEditControls,
      ),
      const BarMenuSeparator(),
      BarMenuHeader(ctx.tr('Show Sound in Menu Bar')),
      BarMenuItem(
        label: ctx.tr('Always Show'),
        checked: settings.volumeVisibility == BarStatusVisibility.always,
        onSelected: () => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withVolumeVisibility(BarStatusVisibility.always)),
      ),
      BarMenuItem(
        label: ctx.tr('Show When Active'),
        checked: settings.volumeVisibility == BarStatusVisibility.whenActive,
        onSelected: () => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withVolumeVisibility(BarStatusVisibility.whenActive)),
      ),
      BarMenuItem(
        label: ctx.tr("Don't Show"),
        checked: settings.volumeVisibility == BarStatusVisibility.never,
        onSelected: () => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withVolumeVisibility(BarStatusVisibility.never)),
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: ctx.tr('Control Center Settings…'),
        onSelected:
            onOpenControlCenterSettings ??
            () => showKitSettings(ref: ref, page: 'control_center'),
      ),
      BarMenuItem(
        label: ctx.tr('Menu Bar Settings…'),
        onSelected: onOpenBarSettings,
      ),
    ],
  );
}

/// Opens the right-click context menu for the Menu Bar Clock (`Do Not Disturb`
/// toggle, `Clock Settings…`, `Menu Bar Settings…`).
void showClockContextMenu({
  required WidgetRef ref,
  required Offset at,
  required VoidCallback onOpenClockSettings,
  required VoidCallback onOpenBarSettings,
  bool vertical = false,
}) {
  showBarMenu(
    ref: ref,
    panelId: 'status-item-menu:clock',
    at: at,
    vertical: vertical,
    minWidth: 186,
    watchEntries: (ctx, menuRef) {
      final dnd = menuRef.watch(
        desktopNotificationsProvider.select((s) => s.doNotDisturb),
      );
      return <BarMenuEntry>[
        BarMenuItem(
          label: ctx.tr('Do Not Disturb'),
          checked: dnd,
          onSelected: () => menuRef
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb(),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: ctx.tr('Clock Settings…'),
          onSelected: onOpenClockSettings,
        ),
        BarMenuItem(
          label: ctx.tr('Menu Bar Settings…'),
          onSelected: onOpenBarSettings,
        ),
      ];
    },
  );
}

/// Opens Control Centre directly into Edit Controls mode via declarative
/// actions (used by standalone declarative status atoms).
void openControlCenterEditModeFromAtom() {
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
          unawaited(
            shellActions.dispatch(
              ShellActionEnvelope(
                id: 'surface.set_editing',
                params: <String, Object?>{'surfaceId': ccId, 'editing': true},
              ),
            ),
          );
        }),
  );
}

/// Convenience settings launcher for declarative bar atoms without a
/// [BarPopoverLauncher] mixin.
void openBarSettingsFromAtom(WidgetRef ref, {String? pageId}) {
  showKitSettings(ref: ref, page: pageId ?? 'bar');
}
