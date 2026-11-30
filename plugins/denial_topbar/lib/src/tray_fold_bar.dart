import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/platform.dart' show DenialTextInputState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_color_math.dart';
import 'package:denial_shell_kit/kit_layer.dart' show kitOpenPanel;
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_settings.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_icons.dart';
import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'l10n.dart';
import 'tray_names.dart';

/// Shared cross-surface coordination signals for menu-bar & tray collapse.
abstract final class TrayFoldBus {
  static final ValueNotifier<int> toggleSignal = ValueNotifier<int>(0);
  static final ValueNotifier<int> alwaysHiddenSignal = ValueNotifier<int>(0);
  static final ValueNotifier<bool> arrangeMode = ValueNotifier<bool>(false);

  static void toggle() => toggleSignal.value++;

  static void toggleAlwaysHidden() => alwaysHiddenSignal.value++;

  static void toggleArrangeMode() => arrangeMode.value = !arrangeMode.value;
}

/// One collapsible item (either a live SNI tray item or a built-in `'status.*'`
/// item) rendered inside [TrayFoldBar] or [TrayPopover].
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
    child: settings.trayColour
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
      'status.battery' => context.tr('Battery'),
      'status.keyboard' => context.tr('Keyboard'),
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
  final textInput = settings.showKeyboard
      ? ref.watch(_foldTextInputProvider).value
      : null;
  final layouts = keyboard?.layouts ?? const [];
  final showKeyboardCell =
      settings.showKeyboard &&
      layouts.isNotEmpty &&
      (settings.keyboardAlwaysShow ||
          layouts.length > 1 ||
          (textInput?.inputMethod ?? false) ||
          (textInput?.active ?? false));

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

final _foldTextInputProvider = StreamProvider.autoDispose<DenialTextInputState>(
  (ref) => ref.watch(denialBridgeProvider).textInputStates,
);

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

/// Cycles cleanly through quick visibility tiers (used in KDE Labeled Drawer).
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
      BarTrayFold.inline => context.tr('macOS 27 Inline'),
      BarTrayFold.hover => context.tr('Waybar Hover Pill'),
      BarTrayFold.floatingBar => context.tr('Floating Shelf'),
      BarTrayFold.popover => context.tr('Windows Grid'),
      BarTrayFold.labeledDrawer => context.tr('KDE Labeled Drawer'),
      BarTrayFold.controlCenter => context.tr('Control Center'),
    };

/// Opens the context menu for the tray collapse handle (`<<`, `|`, or `^`).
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
  final arranging = TrayFoldBus.arrangeMode.value;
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
      if (hasAlwaysHidden)
        BarMenuItem(
          label: ctx.tr(
            alwaysHiddenRevealed ? 'Hide Always Hidden' : 'Reveal Always Hidden',
          ),
          checked: alwaysHiddenRevealed,
          onSelected: onToggleAlwaysHidden,
        ),
      BarMenuItem(
        label: ctx.tr('Arrange Icons'),
        checked: arranging,
        onSelected: TrayFoldBus.toggleArrangeMode,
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
            showKitSettings(ref: ref, page: 'bar.items');
          }
        },
      ),
    ],
  );
}

/// Interactive macOS 27 Inline (`BarTrayFold.inline`) and Waybar
/// Hover Drawer (`BarTrayFold.hover`) bar widget with Wayland-safe drag-reorder,
/// cross-divider dragging, divider shifting, secondary `alwaysHidden` reveal,
/// outside-click auto-rehide, and handle/icon right-click menus.
class TrayFoldBar extends ConsumerStatefulWidget {
  const TrayFoldBar({
    required this.ink,
    required this.settings,
    required this.hiddenEntries,
    required this.alwaysHiddenEntries,
    required this.shownEntries,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.spacing = BarTokens.statusSpacing,
    this.hoverDrawer = false,
    this.showCollapseControls = true,
    this.onOpenSettings,
    super.key,
  });

  final Color ink;
  final BarSettings settings;
  final List<TrayFoldEntry> hiddenEntries;
  final List<TrayFoldEntry> alwaysHiddenEntries;
  final List<TrayFoldEntry> shownEntries;
  final bool horizontal;
  final double crossExtent;
  final double spacing;
  final bool hoverDrawer;
  final bool showCollapseControls;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<TrayFoldBar> createState() => _TrayFoldBarState();
}

class _TrayFoldBarState extends ConsumerState<TrayFoldBar>
    with SingleTickerProviderStateMixin {
  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _hiddenZoneKey = GlobalKey();
  final GlobalKey _dividerKey = GlobalKey();
  final GlobalKey _shownZoneKey = GlobalKey();
  final Map<String, GlobalKey> _itemKeys = <String, GlobalKey>{};

  late final AnimationController _arrangePulse;
  StreamSubscription<Object?>? _outsideSub;

  bool _open = false;
  bool _showAlwaysHidden = false;
  bool _hovered = false;
  bool _shiftDown = false;
  bool _dragModifierDown = false;

  Timer? _autoHideTimer;
  Timer? _hoverTimer;
  DateTime _lastScroll = DateTime(0);

  // Active drag state.
  String? _draggingKey;
  bool _draggingDivider = false;
  double _dividerDragAccum = 0;
  TrayItemTier? _dropTier;
  int? _dropIndexInTier;
  Offset? _lastPointerGlobal;

  bool get _arrangeMode => TrayFoldBus.arrangeMode.value;

  @override
  void initState() {
    super.initState();
    _arrangePulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    if (_arrangeMode) _arrangePulse.repeat(reverse: true);

    TrayFoldBus.toggleSignal.addListener(_onToggleSignal);
    TrayFoldBus.alwaysHiddenSignal.addListener(_onAlwaysHiddenSignal);
    TrayFoldBus.arrangeMode.addListener(_onArrangeModeChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
    _outsideSub = ref
        .read(denialBridgeProvider)
        .shellActions
        .where((event) => event.action.name == 'clientPointerPressed')
        .listen((_) => _onOutsidePointer());
    _syncModifiers();
  }

  @override
  void didUpdateWidget(TrayFoldBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.collapseAutoSeconds !=
            widget.settings.collapseAutoSeconds ||
        oldWidget.hoverDrawer != widget.hoverDrawer) {
      _armAutoHide();
    }
    final activeIds = <String>{
      for (final e in widget.hiddenEntries) e.instanceId,
      for (final e in widget.alwaysHiddenEntries) e.instanceId,
      for (final e in widget.shownEntries) e.instanceId,
    };
    _itemKeys.removeWhere((key, _) => !activeIds.contains(key));
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    _outsideSub?.cancel();
    TrayFoldBus.toggleSignal.removeListener(_onToggleSignal);
    TrayFoldBus.alwaysHiddenSignal.removeListener(_onAlwaysHiddenSignal);
    TrayFoldBus.arrangeMode.removeListener(_onArrangeModeChanged);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    _arrangePulse.dispose();
    super.dispose();
  }

  GlobalKey _keyForEntry(TrayFoldEntry entry) =>
      _itemKeys.putIfAbsent(entry.instanceId, GlobalKey.new);

  void _syncModifiers() {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final dragMod =
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (shift != _shiftDown || dragMod != _dragModifierDown) {
      _shiftDown = shift;
      _dragModifierDown = dragMod;
      if (mounted) setState(() {});
    }
  }

  bool _onHardwareKey(KeyEvent event) {
    _syncModifiers();
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        (_open || _arrangeMode)) {
      if (_arrangeMode) TrayFoldBus.arrangeMode.value = false;
      _collapse();
    }
    return false;
  }

  void _onToggleSignal() {
    if (!mounted) return;
    _toggle(forceSecondary: false);
  }

  void _onAlwaysHiddenSignal() {
    if (!mounted) return;
    if (_open && _showAlwaysHidden) {
      _collapse();
    } else {
      setState(() {
        _open = true;
        _showAlwaysHidden = true;
      });
      _armAutoHide();
    }
  }

  void _onArrangeModeChanged() {
    if (!mounted) return;
    final arranging = _arrangeMode;
    if (arranging) {
      _arrangePulse.repeat(reverse: true);
      _autoHideTimer?.cancel();
      setState(() => _open = true);
    } else {
      _arrangePulse.stop();
      _arrangePulse.value = 0;
      setState(() {});
      _armAutoHide();
    }
  }

  void _armAutoHide() {
    _autoHideTimer?.cancel();
    final seconds = widget.settings.collapseAutoSeconds;
    if (!_open ||
        seconds <= 0 ||
        _hovered ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider) {
      return;
    }
    _autoHideTimer = Timer(Duration(seconds: seconds), () {
      if (mounted &&
          !_hovered &&
          !_arrangeMode &&
          _draggingKey == null &&
          !_draggingDivider) {
        _collapse();
      }
    });
  }

  void _collapse() {
    _hoverTimer?.cancel();
    _autoHideTimer?.cancel();
    if (!_open && !_showAlwaysHidden) return;
    setState(() {
      _open = false;
      _showAlwaysHidden = false;
    });
  }

  void _toggle({required bool forceSecondary}) {
    _hoverTimer?.cancel();
    final hasAlways = widget.alwaysHiddenEntries.isNotEmpty;
    if (forceSecondary && hasAlways) {
      if (_open && _showAlwaysHidden) {
        _collapse();
      } else {
        setState(() {
          _open = true;
          _showAlwaysHidden = true;
        });
        _armAutoHide();
      }
      return;
    }
    if (_open) {
      _collapse();
    } else {
      setState(() {
        _open = true;
        _showAlwaysHidden = widget.hiddenEntries.isEmpty && hasAlways;
      });
      _armAutoHide();
    }
  }

  void _onHandleTap() {
    final shiftOrAlt =
        HardwareKeyboard.instance.isShiftPressed ||
        HardwareKeyboard.instance.isAltPressed;
    _toggle(forceSecondary: shiftOrAlt);
  }

  void _onHandleDoubleTap() {
    if (widget.alwaysHiddenEntries.isEmpty) {
      _toggle(forceSecondary: false);
      return;
    }
    _toggle(forceSecondary: true);
  }

  void _onHoverChanged(bool inside) {
    _hovered = inside;
    final expandOnHover =
        widget.hoverDrawer || widget.settings.trayInlineHoverExpand;
    if (!expandOnHover) {
      if (inside) {
        _autoHideTimer?.cancel();
      } else {
        _armAutoHide();
      }
      return;
    }
    _hoverTimer?.cancel();
    if (inside) {
      _autoHideTimer?.cancel();
      if (!_open) {
        final delay = widget.hoverDrawer
            ? const Duration(milliseconds: 180)
            : const Duration(milliseconds: 120);
        _hoverTimer = Timer(delay, () {
          if (mounted && _hovered) {
            setState(() => _open = true);
          }
        });
      }
    } else if (_open &&
        !_arrangeMode &&
        _draggingKey == null &&
        !_draggingDivider) {
      final grace = widget.hoverDrawer
          ? const Duration(milliseconds: 420)
          : const Duration(milliseconds: 360);
      _hoverTimer = Timer(grace, () {
        if (mounted &&
            !_hovered &&
            !_arrangeMode &&
            _draggingKey == null &&
            !_draggingDivider) {
          _collapse();
        }
      });
    }
  }

  void _onScrollHandle(PointerSignalEvent event) {
    if (!widget.settings.trayExpandOnScroll || event is! PointerScrollEvent) {
      return;
    }
    final delta = widget.horizontal
        ? (event.scrollDelta.dy != 0
              ? event.scrollDelta.dy
              : event.scrollDelta.dx)
        : event.scrollDelta.dy;
    if (delta == 0) return;
    final now = DateTime.now();
    if (now.difference(_lastScroll) < const Duration(milliseconds: 220)) {
      return;
    }
    _lastScroll = now;
    if (delta < 0) {
      if (!_open) {
        setState(() => _open = true);
        _armAutoHide();
      }
    } else if (_open) {
      _collapse();
    }
  }

  void _onOutsidePointer() {
    if (!mounted ||
        !widget.settings.trayAutoRehideOnOutsideClick ||
        !_open ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider ||
        kitOpenPanel.value != null) {
      return;
    }
    _collapse();
  }

  void _onGlobalPointer(PointerEvent event) {
    if (event is! PointerDownEvent ||
        !mounted ||
        !widget.settings.trayAutoRehideOnOutsideClick ||
        !_open ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider) {
      return;
    }
    if (kitOpenPanel.value == 'tray-handle-menu' ||
        kitOpenPanel.value == 'tray-tier-menu') {
      return;
    }
    final box = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (!rect.contains(event.position)) {
      _collapse();
    }
  }

  // ---- Drag-to-organize helpers ----

  List<TrayFoldEntry> get _revealedHiddenEntries => <TrayFoldEntry>[
    if (_showAlwaysHidden) ...widget.alwaysHiddenEntries,
    ...widget.hiddenEntries,
  ];

  void _startItemDrag(TrayFoldEntry entry, Offset globalPos) {
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    setState(() {
      _draggingKey = entry.key;
      _lastPointerGlobal = globalPos;
      _updateDropTarget(globalPos);
    });
  }

  void _updateItemDrag(Offset globalPos) {
    if (_draggingKey == null) return;
    setState(() {
      _lastPointerGlobal = globalPos;
      _updateDropTarget(globalPos);
    });
  }

  void _endItemDrag(bool commit) {
    final key = _draggingKey;
    final tier = _dropTier;
    final indexInTier = _dropIndexInTier;
    setState(() {
      _draggingKey = null;
      _dropTier = null;
      _dropIndexInTier = null;
      _lastPointerGlobal = null;
    });
    _armAutoHide();
    if (!commit || key == null || tier == null || indexInTier == null) return;

    final hiddenKeys = <String>[
      for (final e in _revealedHiddenEntries) e.key,
    ];
    final shownKeys = <String>[for (final e in widget.shownEntries) e.key];
    final combinedKeys = <String>[...hiddenKeys, ...shownKeys];
    final targetGlobalIndex = tier == TrayItemTier.shown
        ? hiddenKeys.length + indexInTier
        : indexInTier;
    updateTrayOrder(
      ref,
      key: key,
      targetIndex: targetGlobalIndex,
      targetTier: isTrayNonCollapsibleKey(key) && tier == TrayItemTier.hidden
          ? TrayItemTier.shown
          : tier,
      currentKeys: combinedKeys,
    );
  }

  void _updateDropTarget(Offset globalPos) {
    final divBox =
        _dividerKey.currentContext?.findRenderObject() as RenderBox?;
    final hiddenBox =
        _hiddenZoneKey.currentContext?.findRenderObject() as RenderBox?;
    final shownBox =
        _shownZoneKey.currentContext?.findRenderObject() as RenderBox?;
    final hiddenEntries = _revealedHiddenEntries;
    final shownEntries = widget.shownEntries;

    TrayItemTier targetTier;
    if (!_open) {
      targetTier = TrayItemTier.shown;
    } else if (divBox != null && divBox.hasSize) {
      final divCenter = divBox.localToGlobal(divBox.size.center(Offset.zero));
      final beforeDivider = widget.horizontal
          ? globalPos.dx < divCenter.dx
          : globalPos.dy < divCenter.dy;
      targetTier = beforeDivider ? TrayItemTier.hidden : TrayItemTier.shown;
    } else if (hiddenBox != null &&
        hiddenBox.hasSize &&
        (hiddenBox.localToGlobal(Offset.zero) & hiddenBox.size).contains(
          globalPos,
        )) {
      targetTier = TrayItemTier.hidden;
    } else if (shownBox != null &&
        shownBox.hasSize &&
        (shownBox.localToGlobal(Offset.zero) & shownBox.size).contains(
          globalPos,
        )) {
      targetTier = TrayItemTier.shown;
    } else {
      targetTier = hiddenEntries.isNotEmpty
          ? TrayItemTier.hidden
          : TrayItemTier.shown;
    }

    final bucket = targetTier == TrayItemTier.hidden
        ? hiddenEntries
        : shownEntries;
    var index = bucket.length;
    final pointerCoord = widget.horizontal ? globalPos.dx : globalPos.dy;
    for (var i = 0; i < bucket.length; i++) {
      final box =
          _itemKeys[bucket[i].instanceId]?.currentContext?.findRenderObject()
              as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      final centerCoord = widget.horizontal ? center.dx : center.dy;
      if (pointerCoord < centerCoord) {
        index = i;
        break;
      }
    }
    _dropTier = targetTier;
    _dropIndexInTier = index;
  }

  void _startDividerDrag() {
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    setState(() {
      _draggingDivider = true;
      _dividerDragAccum = 0;
    });
  }

  void _updateDividerDrag(Offset delta) {
    if (!_draggingDivider) return;
    _dividerDragAccum += widget.horizontal ? delta.dx : delta.dy;
    const stepPx = 24.0;
    if (_dividerDragAccum.abs() < stepPx) return;
    final steps = (_dividerDragAccum / stepPx).truncate();
    _dividerDragAccum -= steps * stepPx;
    shiftTrayBarDivider(
      ref,
      delta: steps,
      shownKeys: <String>[for (final e in widget.shownEntries) e.key],
      hiddenKeys: <String>[for (final e in widget.hiddenEntries) e.key],
    );
  }

  void _endDividerDrag() {
    if (!_draggingDivider) return;
    setState(() {
      _draggingDivider = false;
      _dividerDragAccum = 0;
    });
    _armAutoHide();
  }

  // ---- Build helpers ----

  Widget _wrapItem(TrayFoldEntry entry, int index, TrayItemTier zoneTier) {
    final key = _keyForEntry(entry);
    final isDragging = _draggingKey == entry.key;
    final canDrag = _arrangeMode || _open || _dragModifierDown;
    final absorbChild = _arrangeMode || _dragModifierDown || _shiftDown;

    Widget child = KeyedSubtree(
      key: key,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: isDragging ? 0.32 : 1.0,
        child: AbsorbPointer(
          absorbing: absorbChild,
          child: entry.builder(context),
        ),
      ),
    );

    // Quick tier menu trigger:
    // - Built-in status items: plain right-click (or Shift+right-click)
    // - SNI items: Shift+right-click (keeps plain right-click for app DBusMenu)
    child = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _armAutoHide();
        if (event.kind != PointerDeviceKind.mouse ||
            (event.buttons & kSecondaryMouseButton) == 0) {
          return;
        }
        final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
        if (entry.isStatusItem || shiftHeld) {
          showTrayItemTierMenu(
            context: context,
            ref: ref,
            key: entry.key,
            title: entry.title,
            settings: widget.settings,
            globalPosition: event.position,
            vertical: !widget.horizontal,
          );
        }
      },
      child: child,
    );

    if (canDrag) {
      child = GestureDetector(
        behavior: HitTestBehavior.translucent,
        supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse},
        onPanStart: (d) => _startItemDrag(entry, d.globalPosition),
        onPanUpdate: (d) => _updateItemDrag(d.globalPosition),
        onPanEnd: (_) => _endItemDrag(true),
        onPanCancel: () => _endItemDrag(false),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          supportedDevices: const <PointerDeviceKind>{
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
          },
          onLongPressStart: (d) => _startItemDrag(entry, d.globalPosition),
          onLongPressMoveUpdate: (d) => _updateItemDrag(d.globalPosition),
          onLongPressEnd: (_) => _endItemDrag(true),
          onLongPressCancel: () => _endItemDrag(false),
          child: child,
        ),
      );
    }

    final showCaretBefore =
        _draggingKey != null &&
        _dropTier == zoneTier &&
        _dropIndexInTier == index;
    if (!showCaretBefore) return child;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final caret = Container(
      width: widget.horizontal ? 2 : 14,
      height: widget.horizontal ? 14 : 2,
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Flex(
      direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        caret,
        SizedBox.square(dimension: math.max(1, widget.spacing * 0.5)),
        child,
      ],
    );
  }

  Widget _buildDropEndCaret(TrayItemTier zoneTier, int count) {
    if (_draggingKey == null ||
        _dropTier != zoneTier ||
        _dropIndexInTier != count) {
      return const SizedBox.shrink();
    }
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return Padding(
      padding: widget.horizontal
          ? const EdgeInsets.only(left: 2)
          : const EdgeInsets.only(top: 2),
      child: Container(
        width: widget.horizontal ? 2 : 14,
        height: widget.horizontal ? 14 : 2,
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildDivider(BuildContext context, {required bool hasFolded}) {
    if (!widget.settings.trayShowDivider || (!hasFolded && !_arrangeMode)) {
      return const SizedBox.shrink();
    }
    final horizontal = widget.horizontal;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final lineColor = _draggingDivider
        ? accent
        : widget.ink.withValues(alpha: 0.44);

    return KeyedSubtree(
      key: _dividerKey,
      child: MouseRegion(
        cursor: horizontal
            ? SystemMouseCursors.resizeLeftRight
            : SystemMouseCursors.resizeUpDown,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: _onScrollHandle,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapUp: (d) => _openHandleMenu(d.globalPosition),
            onPanStart: (_) => _startDividerDrag(),
            onPanUpdate: (d) => _updateDividerDrag(d.delta),
            onPanEnd: (_) => _endDividerDrag(),
            onPanCancel: _endDividerDrag,
            child: SizedBox(
              width: horizontal ? 10 : widget.crossExtent,
              height: horizontal ? widget.crossExtent : 10,
              child: Center(
                child: AnimatedContainer(
                  duration: KitMotion.duration(context, KitMotion.fill),
                  width: horizontal ? (_draggingDivider ? 2.5 : 1.5) : 14,
                  height: horizontal ? 14 : (_draggingDivider ? 2.5 : 1.5),
                  decoration: BoxDecoration(
                    color: lineColor,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openHandleMenu(Offset globalPos) {
    showTrayHandleMenu(
      ref: ref,
      settings: widget.settings,
      globalPosition: globalPos,
      hasHidden: widget.hiddenEntries.isNotEmpty,
      hasAlwaysHidden: widget.alwaysHiddenEntries.isNotEmpty,
      expanded: _open,
      alwaysHiddenRevealed: _showAlwaysHidden,
      onToggleExpand: () => _toggle(forceSecondary: false),
      onToggleAlwaysHidden: () => _toggle(forceSecondary: true),
      vertical: !widget.horizontal,
      onOpenSettings: widget.onOpenSettings,
    );
  }

  Widget _buildHandle(BuildContext context) {
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final accent = style.accent(theme);
    final iconColor = _showAlwaysHidden
        ? accent
        : widget.ink.withValues(alpha: 0.84);
    final iconData = _open ? BarIcons.chevronRight2 : BarIcons.chevronLeft2;
    Widget glyph = Icon(iconData, size: 12, color: iconColor);
    if (!horizontal) {
      glyph = RotatedBox(quarterTurns: 1, child: glyph);
    }

    final tooltip = _showAlwaysHidden
        ? context.tr('Hide Always Hidden')
        : (widget.alwaysHiddenEntries.isNotEmpty
              ? '${context.tr(_open ? 'Collapse' : 'Expand')} · ${context.tr('Shift+Click for Always Hidden')}'
              : context.tr(_open ? 'Collapse' : 'Expand'));

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _onScrollHandle,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: _onHandleDoubleTap,
        onSecondaryTapUp: (d) => _openHandleMenu(d.globalPosition),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            BarButton(
              onTap: _onHandleTap,
              open: _open,
              ink: widget.ink,
              width: horizontal ? 22 : widget.crossExtent,
              tooltip: tooltip,
              padding: EdgeInsets.zero,
              child: glyph,
            ),
            if (_arrangeMode)
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: style.disc(5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHiddenPlate(BuildContext context, List<TrayFoldEntry> entries) {
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final highlight = widget.settings.trayHighlightHidden;
    final accent = style.accent(theme);

    Widget content;
    if (entries.isEmpty) {
      content = _draggingKey != null || _arrangeMode
          ? Container(
              width: horizontal ? 26 : widget.crossExtent - 4,
              height: horizontal ? widget.crossExtent - 6 : 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.corner(7)),
                border: Border.all(
                  color: _dropTier == TrayItemTier.hidden
                      ? accent.withValues(alpha: 0.75)
                      : widget.ink.withValues(alpha: 0.18),
                  width: 1,
                ),
              ),
              child: Icon(
                BarIcons.plus,
                size: 10,
                color: widget.ink.withValues(alpha: 0.45),
              ),
            )
          : const SizedBox.shrink();
    } else {
      content = Flex(
        direction: horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < entries.length; i++) ...<Widget>[
            if (i > 0) SizedBox.square(dimension: widget.spacing),
            _wrapItem(entries[i], i, TrayItemTier.hidden),
          ],
          _buildDropEndCaret(TrayItemTier.hidden, entries.length),
        ],
      );
    }

    if (entries.isEmpty && _draggingKey == null && !_arrangeMode) {
      return const SizedBox.shrink();
    }

    final plateColor = highlight
        ? widget.ink.withValues(alpha: dark ? 0.12 : 0.09)
        : Colors.transparent;

    return KeyedSubtree(
      key: _hiddenZoneKey,
      child: Padding(
        padding: horizontal
            ? const EdgeInsets.only(left: 2, right: 1)
            : const EdgeInsets.only(top: 2, bottom: 1),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: plateColor,
            borderRadius: BorderRadius.circular(style.corner(8)),
            border: _dropTier == TrayItemTier.hidden
                ? Border.all(color: accent.withValues(alpha: 0.55), width: 1)
                : null,
          ),
          child: Padding(
            padding: highlight
                ? (horizontal
                      ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
                      : const EdgeInsets.symmetric(horizontal: 1, vertical: 4))
                : EdgeInsets.zero,
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildShownGroup(BuildContext context) {
    final horizontal = widget.horizontal;
    final entries = widget.shownEntries;
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);

    return KeyedSubtree(
      key: _shownZoneKey,
      child: entries.isEmpty
          ? (_draggingKey != null
                ? Container(
                    width: horizontal ? 24 : widget.crossExtent - 4,
                    height: horizontal ? widget.crossExtent - 6 : 24,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(style.corner(7)),
                      border: Border.all(
                        color: _dropTier == TrayItemTier.shown
                            ? accent.withValues(alpha: 0.7)
                            : widget.ink.withValues(alpha: 0.16),
                      ),
                    ),
                  )
                : const SizedBox.shrink())
          : Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < entries.length; i++) ...<Widget>[
                  if (i > 0) SizedBox.square(dimension: widget.spacing),
                  _wrapItem(entries[i], i, TrayItemTier.shown),
                ],
                _buildDropEndCaret(TrayItemTier.shown, entries.length),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final accent = style.accent(theme);
    final hasHidden = widget.hiddenEntries.isNotEmpty;
    final hasAlwaysHidden = widget.alwaysHiddenEntries.isNotEmpty;
    final hasFolded = hasHidden || hasAlwaysHidden;
    final showControls =
        widget.showCollapseControls &&
        (hasFolded || _arrangeMode || widget.settings.collapseItems);

    final revealedEntries = _revealedHiddenEntries;
    final openNow =
        widget.showCollapseControls &&
        (_open || _arrangeMode || _draggingKey != null);

    Widget row = Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showControls) ...<Widget>[
          _buildHandle(context),
          ClipRect(
            child: AnimatedAlign(
              duration: KitMotion.duration(context, KitMotion.travel),
              curve: KitMotion.outCubic,
              alignment: horizontal
                  ? Alignment.centerRight
                  : Alignment.bottomCenter,
              widthFactor: horizontal ? (openNow ? 1 : 0) : null,
              heightFactor: horizontal ? null : (openNow ? 1 : 0),
              child: AnimatedOpacity(
                duration: KitMotion.duration(context, KitMotion.enter),
                opacity: openNow ? 1 : 0,
                child: _buildHiddenPlate(context, revealedEntries),
              ),
            ),
          ),
          _buildDivider(context, hasFolded: hasFolded || widget.settings.collapseItems),
        ],
        _buildShownGroup(context),
      ],
    );

    // Waybar hover drawer capsule chrome when hoverDrawer is active.
    if (widget.hoverDrawer && showControls) {
      final dark = theme.brightness == Brightness.dark;
      row = DecoratedBox(
        decoration: BoxDecoration(
          color: openNow
              ? widget.ink.withValues(alpha: dark ? 0.08 : 0.06)
              : widget.ink.withValues(alpha: dark ? 0.05 : 0.04),
          borderRadius: BorderRadius.circular(style.corner(10)),
        ),
        child: Padding(
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: 2, vertical: 1)
              : const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
          child: row,
        ),
      );
    }

    if (_arrangeMode) {
      row = AnimatedBuilder(
        animation: _arrangePulse,
        builder: (context, child) {
          final alpha = 0.35 + 0.45 * _arrangePulse.value;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(style.corner(9)),
              border: Border.all(
                color: accent.withValues(alpha: alpha),
                width: 1.2,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              child: child,
            ),
          );
        },
        child: row,
      );
    }

    return KeyedSubtree(
      key: _rootKey,
      child: MouseRegion(
        onEnter: (_) => _onHoverChanged(true),
        onExit: (_) => _onHoverChanged(false),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _armAutoHide(),
          onPointerMove: (event) {
            if (_draggingKey != null &&
                _lastPointerGlobal != event.position) {
              _updateItemDrag(event.position);
            }
          },
          child: row,
        ),
      ),
    );
  }
}
