import 'package:denial_design/kit_color_math.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/shell_data_bus.dart' show shellDataBus;
import 'package:denial_services/tray_names.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'l10n.dart';

/// Whether [modifier] is currently held on [HardwareKeyboard.instance].
bool isTrayDragModifierPressed(BarTrayDragModifier modifier) {
  final kb = HardwareKeyboard.instance;
  return switch (modifier) {
    BarTrayDragModifier.alt => kb.isAltPressed,
    BarTrayDragModifier.shift => kb.isShiftPressed,
    BarTrayDragModifier.superKey => kb.isMetaPressed,
    BarTrayDragModifier.ctrl => kb.isControlPressed,
    BarTrayDragModifier.none => false,
  };
}

/// Whether the secondary reveal modifier (Alt / Option or Shift) is pressed.
bool isTrayAlwaysHiddenModifierPressed() =>
    HardwareKeyboard.instance.isAltPressed ||
    HardwareKeyboard.instance.isShiftPressed;

/// One collapsible item (either a live SNI tray item or a built-in `'status.*'`
/// item) rendered inside `TrayFoldBar` or `TrayPopover`.
class TrayFoldEntry {
  const TrayFoldEntry({
    required this.key,
    required this.instanceId,
    required this.title,
    required this.builder,
    this.sniId,
  });

  /// Persistent rule key (`trayNames.of(id).key` or `'status.<id>'`).
  final String key;

  /// Unique key within a single frame (`id` or `'status.<id>'`).
  final String instanceId;

  /// Human-readable name shown in menus, tooltips, and labeled drawers.
  final String title;

  /// Backing SNI service/path id when this is a system-tray icon.
  final String? sniId;

  /// Builds the bar cell widget for this entry.
  final Widget Function(BuildContext context) builder;

  bool get isStatusItem => sniId == null && key.startsWith('status.');
}

/// Normalizes known `'status.bell'` aliases to `'status.notifications'`.
String canonicalTrayItemKey(String key) =>
    key == 'status.bell' ? 'status.notifications' : key;

/// Monochrome luminance-preserving colour matrix for non-colour SNI icons.
List<double> _trayTemplateMatrix(Color ink, {bool accentTint = false}) =>
    kitMonochromeTintMatrix(
      r: ink.r,
      g: ink.g,
      b: ink.b,
      alpha: ink.a,
      accentTint: accentTint,
    );

/// Draws [itemIds] from the system tray with the bar's icon tinting rule.
Widget buildTrayIcons(
  BuildContext context, {
  required ShellServices services,
  required BarSettings settings,
  required Color ink,
  required List<String> itemIds,
  bool horizontal = true,
  double maxExtent = 240,
  double crossExtent = BarTokens.height,
  bool? forceColor,
}) {
  final style = KitStyle.of(context);
  final accentTint = style.look.iconTint == KitIconTint.accent;
  final Color tintColor = switch (style.look.iconTint) {
    KitIconTint.accent => style.accent(context.shellTheme),
    KitIconTint.original || KitIconTint.mono => ink,
  };
  Widget buildSingle(String id, {Color? foreground}) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => trayUsage.record(trayNames.of(id).key),
    child: services.buildSystemTray(
      context,
      horizontal: horizontal,
      foregroundColor: foreground,
      itemIds: <String>[id],
    ),
  );
  Widget build({Color? foreground}) {
    if (itemIds.length > 1) {
      return Flex(
        direction: horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final id in itemIds) buildSingle(id, foreground: foreground),
        ],
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (itemIds.length == 1) {
          trayUsage.record(trayNames.of(itemIds.first).key);
        }
      },
      child: services.buildSystemTray(
        context,
        horizontal: horizontal,
        foregroundColor: foreground,
        itemIds: itemIds,
      ),
    );
  }

  return ConstrainedBox(
    constraints: horizontal
        ? BoxConstraints(maxWidth: maxExtent)
        : BoxConstraints(maxHeight: maxExtent, maxWidth: crossExtent),
    child: (forceColor ?? settings.trayColour)
        ? build()
        : ColorFiltered(
            colorFilter: ColorFilter.matrix(
              _trayTemplateMatrix(tintColor, accentTint: accentTint),
            ),
            child: build(foreground: tintColor),
          ),
  );
}

/// Partitions combined SNI + collapsible `'status.*'` [itemKeys] while
/// normalizing any `'status.bell'` alias in settings to `'status.notifications'`.
TrayPartitionResult partitionTrayAndStatusItems(
  BarSettings settings,
  List<String> itemKeys, {
  Map<String, int> usageCounts = const <String, int>{},
}) => partitionCollapsibleItems(
  itemKeys: itemKeys.map(canonicalTrayItemKey).toList(growable: false),
  collapseItems: settings.collapseItems,
  shownPins: settings.trayShown.map(canonicalTrayItemKey).toSet(),
  hiddenSet: settings.trayHidden.map(canonicalTrayItemKey).toSet(),
  alwaysHiddenSet: settings.trayAlwaysHidden.map(canonicalTrayItemKey).toSet(),
  neverSet: settings.trayNever.map(canonicalTrayItemKey).toSet(),
  customOrder: settings.trayOrder
      .map(canonicalTrayItemKey)
      .toList(growable: false),
  autoHideByFreq: settings.trayAutoHideByFreq,
  usageCounts: usageCounts,
  freqThreshold: settings.trayAutoHideThreshold,
);

/// Localized human-readable title for a built-in `'status.<id>'` item.
String trayStatusDisplayTitle(BuildContext context, String statusKey) =>
    switch (canonicalTrayItemKey(statusKey)) {
      'status.wifi' => context.tr('Wi-Fi'),
      'status.bluetooth' => context.tr('Bluetooth'),
      'status.volume' => context.tr('Sound'),
      'status.display' => context.tr('Display'),
      'status.battery' => context.tr('Battery'),
      'status.keyboard' => context.tr('Keyboard'),
      'status.focus' => context.tr('Focus'),
      'status.search' => context.tr('Search'),
      'status.clipboard' => context.tr('Clipboard History'),
      'status.notifications' => context.tr('Notifications'),
      'status.controlcenter' => context.tr('Control Centre'),
      'status.settings' => context.tr('Menu Bar Settings'),
      'status.mic' => context.tr('Microphone'),
      'status.recording' => context.tr('Screen Recording'),
      _ => statusKey.replaceFirst('status.', ''),
    };

/// Built-in status keys currently active on the bar that can participate in
/// selective collapse (when [BarSettings.trayCollapseBuiltinStatus] is on).
List<String> collectCollapsibleStatusKeys(
  WidgetRef ref,
  ShellServices services,
  BarSettings settings, {
  Set<String> omit = const <String>{},
}) {
  if (!settings.trayCollapseBuiltinStatus) return const <String>[];
  final hasBattery =
      settings.showBattery &&
      ref.watch(services.battery.select((b) => b.capacity != null));
  final btAvailable =
      settings.showBluetooth &&
      ref.watch(bluetoothProvider.select((b) => b.available));
  final keyboard = settings.showKeyboard
      ? ref.watch(
          keyboardConfigurationProvider.select((state) => state.configuration),
        )
      : null;
  final layouts = keyboard?.layouts ?? const [];
  final kbSnap = settings.showKeyboard
      ? shellDataBus.readTopic('keyboard')
      : const <String, Object?>{};
  final imeAvailable =
      kbSnap['imeAvailable'] == true ||
      kbSnap['fcitxAvailable'] == true ||
      kbSnap['ibusAvailable'] == true;
  final showKeyboardCell =
      settings.showKeyboard &&
      layouts.isNotEmpty &&
      (settings.keyboardAlwaysShow || layouts.length > 1 || imeAvailable);

  final active = <String>{
    if (settings.showWifi && !omit.contains('wifi')) 'status.wifi',
    if (btAvailable && !omit.contains('bluetooth')) 'status.bluetooth',
    if (settings.showVolume && !omit.contains('volume')) 'status.volume',
    if (hasBattery && !omit.contains('battery')) 'status.battery',
    if (showKeyboardCell && !omit.contains('keyboard')) 'status.keyboard',
    if (settings.showSearch && !omit.contains('search')) 'status.search',
    if (settings.showClipboard && !omit.contains('clipboard'))
      'status.clipboard',
    if (settings.showNotifications &&
        !settings.mergedNotificationCenter &&
        !omit.contains('notifications'))
      'status.notifications',
    if (settings.showSettingsButton && !omit.contains('settings'))
      'status.settings',
  };

  final ordered = <String>[];
  final emitted = <String>{};
  for (final id in settings.statusOrder) {
    final key = 'status.$id';
    if (active.contains(key) && emitted.add(key)) {
      ordered.add(key);
    }
  }
  for (final key in active) {
    if (emitted.add(key)) ordered.add(key);
  }
  return ordered;
}

/// Persists a single item's visibility [tier] into [barSettingsProvider].
void updateTrayItemTier(
  WidgetRef ref, {
  required String key,
  required TrayItemTier tier,
}) {
  final canonical = canonicalTrayItemKey(key);
  ref
      .read(barSettingsProvider.notifier)
      .save((cur) => cur.withTrayItemTier(canonical, tier));
}

/// Persists an item reorder (and optional tier move) into [barSettingsProvider].
void updateTrayOrder(
  WidgetRef ref, {
  required String key,
  required int targetIndex,
  TrayItemTier? targetTier,
  List<String> currentKeys = const <String>[],
}) {
  final canonical = canonicalTrayItemKey(key);
  ref.read(barSettingsProvider.notifier).save(
        (cur) => cur.withTrayRulesUpdate(
          reorderTrayItem(
            key: canonical,
            targetIndex: targetIndex,
            targetTier: targetTier,
            currentKeys: currentKeys,
            order: cur.trayOrder,
            shown: cur.trayShown,
            hidden: cur.trayHidden.toSet(),
            alwaysHidden: cur.trayAlwaysHidden,
            never: cur.trayNever.toSet(),
          ),
        ),
      );
}

/// Shifts the inline `[hidden] | [shown]` divider boundary by [delta] slots.
void shiftTrayBarDivider(
  WidgetRef ref, {
  required int delta,
  required List<String> shownKeys,
  required List<String> hiddenKeys,
}) {
  if (delta == 0) return;
  ref.read(barSettingsProvider.notifier).save(
        (cur) => cur.withTrayRulesUpdate(
          shiftTrayDivider(
            delta: delta,
            shownKeys: shownKeys,
            hiddenKeys: hiddenKeys,
            order: cur.trayOrder,
            shown: cur.trayShown,
            hidden: cur.trayHidden.toSet(),
            alwaysHidden: cur.trayAlwaysHidden,
            never: cur.trayNever.toSet(),
          ),
        ),
      );
}

/// Cycles cleanly through quick visibility tiers (used in Labeled List).
TrayItemTier nextTrayItemTier(TrayItemTier current) => switch (current) {
  TrayItemTier.auto => TrayItemTier.shown,
  TrayItemTier.shown => TrayItemTier.hidden,
  TrayItemTier.hidden => TrayItemTier.alwaysHidden,
  TrayItemTier.alwaysHidden => TrayItemTier.never,
  TrayItemTier.never => TrayItemTier.auto,
};

/// Returns the right-click tier menu entries for one item [key].
List<BarMenuEntry> buildTrayItemTierMenuEntries(
  BuildContext context,
  WidgetRef ref, {
  required String key,
  required String title,
  required BarSettings settings,
}) {
  final canonical = canonicalTrayItemKey(key);
  final nonCollapsible = isTrayNonCollapsibleKey(canonical);
  final current = effectiveTrayItemTier(
    canonical,
    shownPins: settings.trayShown,
    hiddenSet: settings.trayHidden.toSet(),
    alwaysHiddenSet: settings.trayAlwaysHidden,
    neverSet: settings.trayNever.toSet(),
  );
  return <BarMenuEntry>[
    BarMenuHeader(title),
    BarMenuItem(
      label: context.tr('Keep Shown'),
      checked: current == TrayItemTier.shown,
      onSelected: () =>
          updateTrayItemTier(ref, key: canonical, tier: TrayItemTier.shown),
    ),
    BarMenuItem(
      label: context.tr('Auto'),
      checked: current == TrayItemTier.auto,
      onSelected: () =>
          updateTrayItemTier(ref, key: canonical, tier: TrayItemTier.auto),
    ),
    if (!nonCollapsible) ...<BarMenuEntry>[
      BarMenuItem(
        label: context.tr('Hide'),
        checked: current == TrayItemTier.hidden,
        onSelected: () =>
            updateTrayItemTier(ref, key: canonical, tier: TrayItemTier.hidden),
      ),
      BarMenuItem(
        label: context.tr('Always Hide'),
        checked: current == TrayItemTier.alwaysHidden,
        onSelected: () => updateTrayItemTier(
          ref,
          key: canonical,
          tier: TrayItemTier.alwaysHidden,
        ),
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: context.tr('Never'),
        checked: current == TrayItemTier.never,
        onSelected: () =>
            updateTrayItemTier(ref, key: canonical, tier: TrayItemTier.never),
      ),
    ],
  ];
}

/// Opens the quick tier menu for [key] at [globalPosition].
void showTrayItemTierMenu({
  required BuildContext context,
  required WidgetRef ref,
  required String key,
  required String title,
  required BarSettings settings,
  required Offset globalPosition,
  bool vertical = false,
}) {
  showBarMenu(
    ref: ref,
    panelId: 'tray-tier-menu',
    at: globalPosition,
    vertical: vertical,
    entries: (ctx) => buildTrayItemTierMenuEntries(
      ctx,
      ref,
      key: key,
      title: title,
      settings: settings,
    ),
  );
}

String trayFoldModeLabel(BuildContext context, BarTrayFold mode) =>
    switch (mode) {
      BarTrayFold.inline => context.tr('Inline'),
      BarTrayFold.hover => context.tr('Hover Pill'),
      BarTrayFold.floatingBar => context.tr('Floating Shelf'),
      BarTrayFold.popover => context.tr('Grid Popover'),
      BarTrayFold.labeledDrawer => context.tr('Labeled List'),
      BarTrayFold.controlCenter => context.tr('Control Centre'),
    };

/// Opens the context menu for the tray collapse handle (`<<`, dot, or `^`).
void showTrayHandleMenu({
  required WidgetRef ref,
  required BarSettings settings,
  required Offset globalPosition,
  required bool hasHidden,
  required bool hasAlwaysHidden,
  required bool expanded,
  required bool alwaysHiddenRevealed,
  required VoidCallback onToggleExpand,
  required VoidCallback onToggleAlwaysHidden,
  bool vertical = false,
  VoidCallback? onOpenSettings,
}) {
  final trayState = shellSurfaceRuntime.trayState();
  final arranging = trayState.arrangeMode;
  showBarMenu(
    ref: ref,
    panelId: 'tray-handle-menu',
    at: globalPosition,
    vertical: vertical,
    entries: (ctx) => <BarMenuEntry>[
      if (hasHidden || hasAlwaysHidden)
        BarMenuItem(
          label: ctx.tr(expanded ? 'Collapse' : 'Expand'),
          onSelected: onToggleExpand,
        ),
      if (hasAlwaysHidden && settings.trayEnableAlwaysHidden)
        BarMenuItem(
          label: ctx.tr(
            alwaysHiddenRevealed ? 'Hide Always Hidden' : 'Reveal Always Hidden',
          ),
          checked: alwaysHiddenRevealed,
          onSelected: onToggleAlwaysHidden,
        ),
      BarMenuItem(
        label: ctx.tr('Search Menu Bar Icons…'),
        onSelected: trayState.openSearch,
      ),
      BarMenuItem(
        label: ctx.tr('Arrange Icons'),
        checked: arranging,
        onSelected: trayState.toggleArrangeMode,
      ),
      BarMenuItem(
        label: ctx.tr('Collapse Style'),
        submenu: <BarMenuEntry>[
          for (final mode in BarTrayFold.values)
            BarMenuItem(
              label: trayFoldModeLabel(ctx, mode),
              checked: settings.trayFold == mode,
              onSelected: () => ref
                  .read(barSettingsProvider.notifier)
                  .save((cur) => cur.copyWith(trayFold: mode)),
            ),
        ],
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: ctx.tr('Tray Settings…'),
        onSelected: () {
          if (onOpenSettings != null) {
            onOpenSettings();
          } else {
            showKitSettings(ref: ref, page: 'bar');
          }
        },
      ),
    ],
  );
}
