import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_color_math.dart';
import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'package:denial_design/kit_icons.dart';
import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellTrayFoldState, shellSurfaceRuntime;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'l10n.dart';
import 'panels/tray_overflow_grid_popover.dart';
import 'package:denial_services/tray_names.dart';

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
  final showKeyboardCell =
      settings.showKeyboard &&
      layouts.isNotEmpty &&
      (settings.keyboardAlwaysShow || layouts.length > 1);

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
            showKitSettings(ref: ref, page: 'bar.items');
          }
        },
      ),
    ],
  );
}

/// Interactive menu-bar & tray collapse host supporting:
/// - Inline expansion (`BarTrayFold.inline`) & Hover Pill (`BarTrayFold.hover`)
/// - Unified Shown host & popup trigger (`popupMode: true`) for Floating Shelf,
///   Grid Popover, and Labeled List
/// - Ice/Thaw modifier-gated bar dragging without wireframe skeletons:
///   holding the drag modifier reveals all real sections and section dividers
///   directly on the bar while dragging, then collapses back cleanly on drop
/// - Smart / Timed / Focus re-hide strategies & Always-Hidden reveal triggers.
class TrayFoldBar extends ConsumerStatefulWidget {
  const TrayFoldBar({
    required this.ink,
    required this.settings,
    required this.hiddenEntries,
    required this.alwaysHiddenEntries,
    required this.shownEntries,
    this.horizontal = true,
    this.hostEdge = TrayHostEdge.top,
    this.crossExtent = BarTokens.height,
    this.spacing = BarTokens.statusSpacing,
    this.hoverDrawer = false,
    this.popupMode = false,
    this.popupOpen = false,
    this.popupAnchorKey,
    this.onPopupTap,
    this.showCollapseControls = true,
    this.onOpenSettings,
    this.surfaceId = 'primary',
    super.key,
  });

  final Color ink;
  final BarSettings settings;
  final List<TrayFoldEntry> hiddenEntries;
  final List<TrayFoldEntry> alwaysHiddenEntries;
  final List<TrayFoldEntry> shownEntries;
  final bool horizontal;
  final TrayHostEdge hostEdge;
  final double crossExtent;
  final double spacing;
  final bool hoverDrawer;
  final bool popupMode;
  final bool popupOpen;
  final GlobalKey? popupAnchorKey;
  final VoidCallback? onPopupTap;
  final bool showCollapseControls;
  final VoidCallback? onOpenSettings;
  final String surfaceId;

  @override
  ConsumerState<TrayFoldBar> createState() => _TrayFoldBarState();
}

class _TrayFoldBarState extends ConsumerState<TrayFoldBar>
    with TickerProviderStateMixin {
  static const KitSpringTuning _openSpringTuning = KitSpringTuning(285, 0.98);
  static const KitSpringTuning _closeSpringTuning = KitSpringTuning(350, 1.0);

  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _alwaysHiddenDividerKey = GlobalKey();
  final GlobalKey _dividerKey = GlobalKey();
  final GlobalKey _shownZoneKey = GlobalKey();
  final Map<String, GlobalKey> _itemKeys = <String, GlobalKey>{};

  late final AnimationController _arrangePulse;
  late final KitSpring _expandSpring;
  late final KitSpring _alwaysSpring;
  late final KitSprings _expandSprings;
  StreamSubscription<Object?>? _outsideSub;
  OverlayEntry? _dragGhostEntry;

  bool _open = false;
  bool _lastOpenNow = false;
  bool _lastAlwaysNow = false;
  bool _showAlwaysHidden = false;
  bool _hovered = false;
  bool _shiftDown = false;
  bool _dragModifierDown = false;

  Timer? _autoHideTimer;
  Timer? _hoverTimer;
  DateTime _lastScroll = DateTime(0);

  // Active drag state.
  String? _draggingKey;
  String? _draggingTitle;
  bool _draggingDivider = false;
  bool _draggingAlwaysDivider = false;
  double _dividerDragAccum = 0;
  TrayItemTier? _dropTier;
  int? _dropIndexInTier;
  Offset? _lastPointerGlobal;
  int _lastToggleRev = 0;
  int _lastAlwaysHiddenRev = 0;
  int _lastFocusRev = 0;
  bool _lastArrangeMode = false;

  ShellTrayFoldState get _trayState =>
      shellSurfaceRuntime.trayState(widget.surfaceId);

  bool get _arrangeMode => _trayState.arrangeMode;

  void _onActiveOverflowDragChanged() {
    if (mounted) setState(() {});
  }

  void _onTrayStateChanged() {
    final s = _trayState;
    if (_lastToggleRev != s.toggleRev) {
      _lastToggleRev = s.toggleRev;
      _onToggleSignal();
    }
    if (_lastAlwaysHiddenRev != s.alwaysHiddenRev) {
      _lastAlwaysHiddenRev = s.alwaysHiddenRev;
      _onAlwaysHiddenSignal();
    }
    if (_lastFocusRev != s.focusRev) {
      _lastFocusRev = s.focusRev;
      _onFocusChangedSignal();
    }
    if (_lastArrangeMode != s.arrangeMode) {
      _lastArrangeMode = s.arrangeMode;
      _onArrangeModeChanged();
    }
  }

  bool get _isDragRevealing =>
      (_draggingKey != null || _draggingDivider || _draggingAlwaysDivider) &&
      widget.settings.trayShowAllOnDrag;

  bool get _canDragNow => _arrangeMode || _dragModifierDown;

  @override
  void initState() {
    super.initState();
    _arrangePulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _expandSpring = KitSpring(
      _arrangeMode ? 1.0 : 0.0,
      _openSpringTuning,
    );
    final initAlways =
        widget.settings.trayEnableAlwaysHidden && _arrangeMode;
    _alwaysSpring = KitSpring(
      initAlways ? 1.0 : 0.0,
      _openSpringTuning,
    );
    _expandSprings = KitSprings(
      this,
      <KitSpring>[_expandSpring, _alwaysSpring],
      tolerance: 0.001,
    )..onRest = _onExpandRest;
    _lastOpenNow = _arrangeMode;
    _lastAlwaysNow = initAlways;
    if (_arrangeMode) _arrangePulse.repeat(reverse: true);

    final s = _trayState;
    _lastToggleRev = s.toggleRev;
    _lastAlwaysHiddenRev = s.alwaysHiddenRev;
    _lastFocusRev = s.focusRev;
    _lastArrangeMode = s.arrangeMode;
    s.addListener(_onTrayStateChanged);
    activeTrayOverflowDrag.addListener(_onActiveOverflowDragChanged);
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
        oldWidget.settings.trayRehideStrategy !=
            widget.settings.trayRehideStrategy ||
        oldWidget.hoverDrawer != widget.hoverDrawer ||
        oldWidget.popupMode != widget.popupMode) {
      _armAutoHide();
    }
    if (oldWidget.settings.trayDragModifier !=
        widget.settings.trayDragModifier) {
      _syncModifiers();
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
    _removeDragGhost();
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    _outsideSub?.cancel();
    _trayState.removeListener(_onTrayStateChanged);
    activeTrayOverflowDrag.removeListener(_onActiveOverflowDragChanged);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    if (_trayState.inlineExpanded) {
      _trayState.setInlineExpanded(false);
    }
    if (_trayState.draggingActive) {
      _trayState.setDraggingActive(false);
    }
    _arrangePulse.dispose();
    _expandSprings.dispose();
    super.dispose();
  }

  bool get _computedOpenNow {
    final inlineExpandable = !widget.popupMode || _isDragRevealing || _arrangeMode;
    return inlineExpandable && (_open || _arrangeMode || _isDragRevealing);
  }

  bool get _computedAlwaysNow =>
      widget.settings.trayEnableAlwaysHidden &&
      (_showAlwaysHidden || _isDragRevealing || _arrangeMode);

  void _onExpandRest() {
    if (!mounted) return;
    if (!_computedOpenNow &&
        _expandSpring.value <= 0.001 &&
        !_computedAlwaysNow) {
      _alwaysSpring
        ..target = 0.0
        ..settle();
    }
    setState(() {});
  }

  void _syncExpandCtrl({
    required bool openNow,
    required bool alwaysNow,
    required bool reduced,
  }) {
    if (!mounted) return;
    final wasOpen = _lastOpenNow;
    _lastOpenNow = openNow;
    _lastAlwaysNow = alwaysNow;
    _expandSpring
      ..tune(openNow ? _openSpringTuning : _closeSpringTuning)
      ..target = openNow ? 1.0 : 0.0;
    if (!wasOpen && openNow && alwaysNow) {
      _alwaysSpring
        ..target = 1.0
        ..settle();
    } else if (openNow) {
      _alwaysSpring
        ..tune(alwaysNow ? _openSpringTuning : _closeSpringTuning)
        ..target = alwaysNow ? 1.0 : 0.0;
    } else if (reduced) {
      _alwaysSpring
        ..target = 0.0
        ..settle();
    }
    _expandSprings.kick(reduceMotion: reduced);
  }

  void _syncExpandNow() {
    if (!mounted) return;
    final openNow = _computedOpenNow;
    final alwaysNow = _computedAlwaysNow;
    if (_lastOpenNow == openNow && _lastAlwaysNow == alwaysNow) return;
    _syncExpandCtrl(
      openNow: openNow,
      alwaysNow: alwaysNow,
      reduced: KitMotion.reduced(context),
    );
  }

  GlobalKey _keyForEntry(TrayFoldEntry entry) =>
      _itemKeys.putIfAbsent(entry.instanceId, GlobalKey.new);

  void _syncModifiers() {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final dragMod = isTrayDragModifierPressed(widget.settings.trayDragModifier);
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
        (_open || _arrangeMode || _draggingKey != null)) {
      if (_draggingKey != null) _endItemDrag(false);
      if (_arrangeMode) _trayState.setArrangeMode(false);
      _collapse();
    }
    return false;
  }

  void _onToggleSignal() {
    if (!mounted) return;
    if (widget.popupMode) {
      widget.onPopupTap?.call();
      return;
    }
    _toggle(forceSecondary: false);
  }

  void _onAlwaysHiddenSignal() {
    if (!mounted || !widget.settings.trayEnableAlwaysHidden) return;
    if (widget.popupMode) return;
    if (_open && _showAlwaysHidden) {
      _collapse();
    } else {
      setState(() {
        _open = true;
        _showAlwaysHidden = true;
      });
      _syncExpandNow();
      _armAutoHide();
    }
  }

  void _onFocusChangedSignal() {
    if (!mounted || !_open || widget.popupMode) return;
    if (_arrangeMode ||
        _draggingKey != null ||
        _draggingDivider ||
        _draggingAlwaysDivider ||
        _hovered) {
      return;
    }
    final strategy = widget.settings.trayRehideStrategy;
    if (strategy == BarTrayRehideStrategy.focusedApp ||
        strategy == BarTrayRehideStrategy.smart) {
      if (kitOpenPanel.value == null) _collapse();
    }
  }

  void _onArrangeModeChanged() {
    if (!mounted) return;
    final arranging = _arrangeMode;
    if (arranging) {
      _arrangePulse.repeat(reverse: true);
      _autoHideTimer?.cancel();
      if (widget.popupOpen) closeKitPanel('tray');
      setState(() {
        _open = true;
        _showAlwaysHidden = widget.settings.trayEnableAlwaysHidden;
      });
      _syncExpandNow();
    } else {
      _arrangePulse.stop();
      _arrangePulse.value = 0;
      setState(() {
        if (widget.popupMode) {
          _open = false;
          _showAlwaysHidden = false;
        }
      });
      _syncExpandNow();
      _armAutoHide();
    }
  }

  void _armAutoHide() {
    _autoHideTimer?.cancel();
    final seconds = widget.settings.collapseAutoSeconds;
    final strategy = widget.settings.trayRehideStrategy;
    // Focus-only strategy relies on focus/outside events rather than a timer.
    if (strategy == BarTrayRehideStrategy.focusedApp && seconds <= 0) return;
    if (!_open ||
        seconds <= 0 ||
        _hovered ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider ||
        _draggingAlwaysDivider) {
      return;
    }
    if (strategy == BarTrayRehideStrategy.focusedApp) return;
    _autoHideTimer = Timer(Duration(seconds: seconds), () {
      if (mounted &&
          !_hovered &&
          !_arrangeMode &&
          _draggingKey == null &&
          !_draggingDivider &&
          !_draggingAlwaysDivider) {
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
    _syncExpandNow();
  }

  void _toggle({required bool forceSecondary}) {
    _hoverTimer?.cancel();
    final hasAlways =
        widget.settings.trayEnableAlwaysHidden &&
        widget.alwaysHiddenEntries.isNotEmpty;
    if (forceSecondary && hasAlways) {
      if (_open && _showAlwaysHidden) {
        _collapse();
      } else {
        setState(() {
          _open = true;
          _showAlwaysHidden = true;
        });
        _syncExpandNow();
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
      _syncExpandNow();
      _armAutoHide();
    }
  }

  void _onHandleTap() {
    final secMod =
        widget.settings.trayModClickAlwaysHidden &&
        isTrayAlwaysHiddenModifierPressed();
    if (widget.popupMode) {
      if (secMod &&
          widget.settings.trayEnableAlwaysHidden &&
          widget.alwaysHiddenEntries.isNotEmpty) {
        if (!widget.popupOpen) {
          _trayState.setPopupAlwaysHidden(true);
          widget.onPopupTap?.call();
        } else {
          _trayState.toggleAlwaysHidden();
        }
      } else {
        if (!widget.popupOpen) {
          _trayState.setPopupAlwaysHidden(
            widget.hiddenEntries.isEmpty &&
                widget.settings.trayEnableAlwaysHidden &&
                widget.alwaysHiddenEntries.isNotEmpty,
          );
        }
        widget.onPopupTap?.call();
      }
      return;
    }
    _toggle(forceSecondary: secMod);
  }

  void _onHandleDoubleTap() {
    if (!widget.settings.trayDoubleClickAlwaysHidden ||
        !widget.settings.trayEnableAlwaysHidden ||
        widget.alwaysHiddenEntries.isEmpty) {
      return;
    }
    if (widget.popupMode) {
      if (!widget.popupOpen) {
        _trayState.setPopupAlwaysHidden(true);
        widget.onPopupTap?.call();
      } else if (!_trayState.popupAlwaysHidden) {
        _trayState.toggleAlwaysHidden();
      } else {
        closeKitPanel('tray');
      }
      return;
    }
    _toggle(forceSecondary: true);
  }

  void _onHoverChanged(bool inside) {
    if (_hovered == inside) return;
    _hovered = inside;
    if (widget.hoverDrawer ||
        widget.settings.trayDividerStyle == BarTrayDividerStyle.none) {
      setState(() {});
    }
    if (widget.popupMode) return;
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
        final configuredMs = widget.settings.trayHoverDelayMs;
        final delay = Duration(
          milliseconds: configuredMs > 0 ? configuredMs : 40,
        );
        _hoverTimer = Timer(delay, () {
          if (mounted && _hovered) {
            setState(() => _open = true);
            _syncExpandNow();
          }
        });
      }
    } else if (_open &&
        !_arrangeMode &&
        _draggingKey == null &&
        !_draggingDivider &&
        !_draggingAlwaysDivider) {
      final grace = widget.hoverDrawer
          ? const Duration(milliseconds: 420)
          : const Duration(milliseconds: 360);
      _hoverTimer = Timer(grace, () {
        if (mounted &&
            !_hovered &&
            !_arrangeMode &&
            _draggingKey == null &&
            !_draggingDivider &&
            !_draggingAlwaysDivider) {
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
    if (widget.popupMode) {
      if (delta < 0 && !widget.popupOpen) {
        widget.onPopupTap?.call();
      } else if (delta > 0 && widget.popupOpen) {
        closeKitPanel('tray');
      }
      return;
    }
    if (delta < 0) {
      if (!_open) {
        setState(() => _open = true);
        _syncExpandNow();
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
        widget.popupMode ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider ||
        _draggingAlwaysDivider ||
        kitOpenPanel.value != null) {
      return;
    }
    if (widget.settings.trayRehideStrategy == BarTrayRehideStrategy.timed) {
      return;
    }
    _collapse();
  }

  void _onGlobalPointer(PointerEvent event) {
    _trayState.setLastPointerGlobal(event.position.dx, event.position.dy);
    if (event is! PointerDownEvent ||
        !mounted ||
        !widget.settings.trayAutoRehideOnOutsideClick ||
        !_open ||
        widget.popupMode ||
        _arrangeMode ||
        _draggingKey != null ||
        _draggingDivider ||
        _draggingAlwaysDivider) {
      return;
    }
    if (widget.settings.trayRehideStrategy == BarTrayRehideStrategy.timed) {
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

  // ---- Drag-to-organize helpers (Ice / Thaw real-bar architecture) ----

  void _showOrUpdateDragGhost(Offset globalPos, String label) {
    _lastPointerGlobal = globalPos;
    if (_dragGhostEntry != null) {
      _dragGhostEntry!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _dragGhostEntry = OverlayEntry(
      builder: (ctx) {
        final at = _lastPointerGlobal;
        if (at == null) return const SizedBox.shrink();
        final style = KitStyle.of(ctx);
        final theme = ctx.shellTheme;
        final accent = style.accent(theme);
        final dark = theme.brightness == Brightness.dark;
        final tierLabel = switch (_dropTier) {
          TrayItemTier.alwaysHidden => ctx.tr('Always Hidden'),
          TrayItemTier.hidden => ctx.tr('Hidden'),
          TrayItemTier.shown => ctx.tr('Shown'),
          _ => '',
        };
        return Positioned(
          left: (at.dx - 48).clamp(4.0, double.infinity),
          top: at.dy + 14,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: dark
                    ? const Color(0xe624262c)
                    : const Color(0xf0f4f6fa),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(
                  color: accent.withValues(alpha: 0.72),
                  width: 1,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (tierLabel.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      tierLabel,
                      maxLines: 1,
                      style: BarType.caption.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: accent,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_dragGhostEntry!);
  }

  void _removeDragGhost() {
    _dragGhostEntry?.remove();
    _dragGhostEntry = null;
  }

  void _startItemDrag(TrayFoldEntry entry, Offset globalPos) {
    if (!_canDragNow) return;
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    // Mirror Ice showAllSectionsOnUserDrag: temporarily close popup shelf/grid
    // and reveal real sections right on the bar while dragging.
    if (widget.popupOpen) {
      closeKitPanel('tray');
    }
    final showAll = widget.settings.trayShowAllOnDrag;
    _trayState.setDraggingActive(true);
    setState(() {
      _draggingKey = entry.key;
      _draggingTitle = entry.title;
      if (showAll) {
        _open = true;
        _showAlwaysHidden = widget.settings.trayEnableAlwaysHidden;
      }
      _lastPointerGlobal = globalPos;
      _updateDropTarget(globalPos);
    });
    _syncExpandNow();
    _showOrUpdateDragGhost(globalPos, entry.title);
  }

  void _updateItemDrag(Offset globalPos) {
    if (_draggingKey == null) return;
    setState(() {
      _lastPointerGlobal = globalPos;
      _updateDropTarget(globalPos);
    });
    _showOrUpdateDragGhost(globalPos, _draggingTitle ?? '');
  }

  void _endItemDrag(bool commit) {
    final key = _draggingKey;
    final tier = _dropTier;
    final indexInTier = _dropIndexInTier;
    final wasShowingAlways =
        widget.settings.trayEnableAlwaysHidden &&
        (_showAlwaysHidden || _isDragRevealing || _arrangeMode);
    _removeDragGhost();
    _trayState.setDraggingActive(false);
    setState(() {
      _draggingKey = null;
      _draggingTitle = null;
      _dropTier = null;
      _dropIndexInTier = null;
      _lastPointerGlobal = null;
      if (widget.popupMode && !_arrangeMode) {
        _open = false;
        _showAlwaysHidden = false;
      }
    });
    _syncExpandNow();
    _armAutoHide();
    if (!commit || key == null || tier == null || indexInTier == null) return;

    final alwaysKeys = wasShowingAlways
        ? <String>[for (final e in widget.alwaysHiddenEntries) e.key]
        : const <String>[];
    final hiddenKeys = <String>[for (final e in widget.hiddenEntries) e.key];
    final shownKeys = <String>[for (final e in widget.shownEntries) e.key];
    final combinedKeys = <String>[...alwaysKeys, ...hiddenKeys, ...shownKeys];
    final targetGlobalIndex = switch (tier) {
      TrayItemTier.alwaysHidden => indexInTier,
      TrayItemTier.hidden => alwaysKeys.length + indexInTier,
      _ => alwaysKeys.length + hiddenKeys.length + indexInTier,
    };
    final effectiveTier =
        isTrayNonCollapsibleKey(key) &&
            (tier == TrayItemTier.hidden || tier == TrayItemTier.alwaysHidden)
        ? TrayItemTier.shown
        : (!widget.settings.trayEnableAlwaysHidden &&
                  tier == TrayItemTier.alwaysHidden
              ? TrayItemTier.hidden
              : tier);
    updateTrayOrder(
      ref,
      key: key,
      targetIndex: targetGlobalIndex,
      targetTier: effectiveTier,
      currentKeys: combinedKeys,
    );
  }

  void _updateDropTarget(Offset globalPos) {
    final ahDivBox =
        _alwaysHiddenDividerKey.currentContext?.findRenderObject() as RenderBox?;
    final divBox =
        _dividerKey.currentContext?.findRenderObject() as RenderBox?;
    final horizontal = widget.horizontal;
    final pointerCoord = horizontal ? globalPos.dx : globalPos.dy;
    final sectionsExpanded = _open || _arrangeMode || _isDragRevealing;
    final showAlwaysTier =
        widget.settings.trayEnableAlwaysHidden &&
        (_showAlwaysHidden || _arrangeMode || _isDragRevealing);

    TrayItemTier targetTier;
    if (!sectionsExpanded) {
      targetTier = TrayItemTier.shown;
    } else if (showAlwaysTier &&
        ahDivBox != null &&
        ahDivBox.hasSize &&
        pointerCoord <
            (horizontal
                ? ahDivBox.localToGlobal(ahDivBox.size.center(Offset.zero)).dx
                : ahDivBox.localToGlobal(ahDivBox.size.center(Offset.zero)).dy)) {
      targetTier = TrayItemTier.alwaysHidden;
    } else if (divBox != null && divBox.hasSize) {
      final divCenter = divBox.localToGlobal(divBox.size.center(Offset.zero));
      final beforeMain = pointerCoord < (horizontal ? divCenter.dx : divCenter.dy);
      targetTier = beforeMain ? TrayItemTier.hidden : TrayItemTier.shown;
    } else {
      final shownBox =
          _shownZoneKey.currentContext?.findRenderObject() as RenderBox?;
      if (shownBox != null &&
          shownBox.hasSize &&
          (shownBox.localToGlobal(Offset.zero) & shownBox.size).contains(
            globalPos,
          )) {
        targetTier = TrayItemTier.shown;
      } else {
        targetTier = TrayItemTier.hidden;
      }
    }

    final bucket = switch (targetTier) {
      TrayItemTier.alwaysHidden => widget.alwaysHiddenEntries,
      TrayItemTier.hidden => widget.hiddenEntries,
      _ => widget.shownEntries,
    };
    var index = bucket.length;
    for (var i = 0; i < bucket.length; i++) {
      final box =
          _itemKeys[bucket[i].instanceId]?.currentContext?.findRenderObject()
              as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      final centerCoord = horizontal ? center.dx : center.dy;
      if (pointerCoord < centerCoord) {
        index = i;
        break;
      }
    }
    _dropTier = targetTier;
    _dropIndexInTier = index;
  }

  void _startDividerDrag({required bool alwaysHiddenBoundary}) {
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
    setState(() {
      _draggingDivider = !alwaysHiddenBoundary;
      _draggingAlwaysDivider = alwaysHiddenBoundary;
      _dividerDragAccum = 0;
    });
  }

  void _updateDividerDrag(Offset delta) {
    if (!_draggingDivider && !_draggingAlwaysDivider) return;
    _dividerDragAccum += widget.horizontal ? delta.dx : delta.dy;
    const stepPx = 24.0;
    if (_dividerDragAccum.abs() < stepPx) return;
    final steps = (_dividerDragAccum / stepPx).truncate();
    _dividerDragAccum -= steps * stepPx;
    if (_draggingAlwaysDivider) {
      ref.read(barSettingsProvider.notifier).save(
            (cur) => cur.withTrayRulesUpdate(
              shiftTrayAlwaysHiddenDivider(
                delta: steps,
                alwaysHiddenKeys: <String>[
                  for (final e in widget.alwaysHiddenEntries) e.key,
                ],
                hiddenKeys: <String>[for (final e in widget.hiddenEntries) e.key],
                order: cur.trayOrder,
                shown: cur.trayShown,
                hidden: cur.trayHidden.toSet(),
                alwaysHidden: cur.trayAlwaysHidden,
                never: cur.trayNever.toSet(),
              ),
            ),
          );
    } else {
      shiftTrayBarDivider(
        ref,
        delta: steps,
        shownKeys: <String>[for (final e in widget.shownEntries) e.key],
        hiddenKeys: <String>[for (final e in widget.hiddenEntries) e.key],
      );
    }
  }

  void _endDividerDrag() {
    if (!_draggingDivider && !_draggingAlwaysDivider) return;
    setState(() {
      _draggingDivider = false;
      _draggingAlwaysDivider = false;
      _dividerDragAccum = 0;
    });
    _armAutoHide();
  }

  // ---- Build helpers ----

  Widget _wrapItem(TrayFoldEntry entry, int index, TrayItemTier zoneTier) {
    final key = _keyForEntry(entry);
    final isDragging = _draggingKey == entry.key;
    // Strict modifier gating: normal clicks/interactions pass cleanly through
    // even when sections are expanded.
    final canDrag = _canDragNow;
    final absorbChild = _arrangeMode || _dragModifierDown || _shiftDown;

    Widget child = KeyedSubtree(
      key: key,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: isDragging ? 0.28 : 1.0,
        child: AbsorbPointer(
          absorbing: absorbChild,
          child: entry.builder(context),
        ),
      ),
    );

    child = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _armAutoHide();
        if (event.kind != PointerDeviceKind.mouse ||
            (event.buttons & kSecondaryMouseButton) == 0) {
          return;
        }
        final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
        // Built-in status items own their native macOS right-click menu
        // ("Remove" or Always/When Active/Never); keep Shift+Right-click for
        // folding tier management on both tray and collapsible status icons.
        if (shiftHeld) {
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
      child = MouseRegion(
        cursor: _draggingKey != null
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        child: GestureDetector(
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
        ),
      );
    } else if (widget.popupMode &&
        zoneTier == TrayItemTier.shown &&
        !isTrayNonCollapsibleKey(entry.key)) {
      final dragPayload = TrayOverflowDragItem(
        key: entry.key,
        title: entry.title,
        fromOverflow: false,
        sniId: entry.sniId,
      );
      child = Draggable<TrayOverflowDragItem>(
        data: dragPayload,
        maxSimultaneousDrags: 1,
        onDragStarted: () => activeTrayOverflowDrag.value = dragPayload,
        onDragEnd: (_) {
          if (activeTrayOverflowDrag.value?.key == dragPayload.key) {
            activeTrayOverflowDrag.value = null;
          }
        },
        feedback: IgnorePointer(
          child: Opacity(opacity: 0.9, child: entry.builder(context)),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: child),
        child: child,
      );
    }

    final showCaretBefore =
        _draggingKey != null &&
        _dropTier == zoneTier &&
        _dropIndexInTier == index;
    if (!showCaretBefore) return child;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final caret = Container(
      width: widget.horizontal ? 2.5 : 14,
      height: widget.horizontal ? 14 : 2.5,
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
          ? const EdgeInsets.symmetric(horizontal: 2)
          : const EdgeInsets.symmetric(vertical: 2),
      child: Container(
        width: widget.horizontal ? 2.5 : 14,
        height: widget.horizontal ? 14 : 2.5,
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildSectionDivider(
    BuildContext context, {
    required Key? dividerKey,
    required bool alwaysHiddenBoundary,
    required bool visible,
  }) {
    if (!visible) return const SizedBox.shrink();
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);
    final activeDrag = alwaysHiddenBoundary
        ? _draggingAlwaysDivider
        : _draggingDivider;
    final targeted =
        _draggingKey != null &&
        ((alwaysHiddenBoundary && _dropTier == TrayItemTier.alwaysHidden) ||
            (!alwaysHiddenBoundary && _dropTier == TrayItemTier.hidden));

    // Real section divider marker (mirrors Ice ControlItem section delimiters),
    // never a fake skeleton placeholder.
    final lineColor = activeDrag || targeted
        ? accent
        : widget.ink.withValues(alpha: alwaysHiddenBoundary ? 0.55 : 0.44);

    Widget glyph;
    if (widget.settings.trayDividerStyle == BarTrayDividerStyle.dot) {
      glyph = Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: lineColor,
          borderRadius: style.disc(5),
        ),
      );
    } else if (alwaysHiddenBoundary) {
      final icon = Icon(BarIcons.chevronLeft, size: 11, color: lineColor);
      glyph = horizontal ? icon : RotatedBox(quarterTurns: 1, child: icon);
    } else {
      glyph = AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fill),
        width: horizontal ? (activeDrag ? 2.5 : 1.5) : 14,
        height: horizontal ? 14 : (activeDrag ? 2.5 : 1.5),
        decoration: BoxDecoration(
          color: lineColor,
          borderRadius: BorderRadius.circular(1),
        ),
      );
    }

    return KeyedSubtree(
      key: dividerKey,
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
            onPanStart: (_) => _startDividerDrag(
              alwaysHiddenBoundary: alwaysHiddenBoundary,
            ),
            onPanUpdate: (d) => _updateDividerDrag(d.delta),
            onPanEnd: (_) => _endDividerDrag(),
            onPanCancel: _endDividerDrag,
            child: SizedBox(
              width: horizontal ? 12 : widget.crossExtent,
              height: horizontal ? widget.crossExtent : 12,
              child: Center(child: glyph),
            ),
          ),
        ),
      ),
    );
  }

  void _openHandleMenu(Offset globalPos) {
    final alwaysRevealed = widget.popupMode
        ? _trayState.popupAlwaysHidden
        : _showAlwaysHidden;
    showTrayHandleMenu(
      ref: ref,
      settings: widget.settings,
      globalPosition: globalPos,
      hasHidden: widget.hiddenEntries.isNotEmpty,
      hasAlwaysHidden: widget.alwaysHiddenEntries.isNotEmpty,
      expanded: widget.popupMode ? widget.popupOpen : _open,
      alwaysHiddenRevealed: alwaysRevealed,
      onToggleExpand: () {
        if (widget.popupMode) {
          widget.onPopupTap?.call();
        } else {
          _toggle(forceSecondary: false);
        }
      },
      onToggleAlwaysHidden: () {
        if (widget.popupMode) {
          if (!widget.popupOpen) {
            _trayState.setPopupAlwaysHidden(true);
            widget.onPopupTap?.call();
          } else {
            _trayState.toggleAlwaysHidden();
          }
        } else {
          _toggle(forceSecondary: true);
        }
      },
      vertical: !widget.horizontal,
      onOpenSettings: widget.onOpenSettings,
    );
  }

  Widget _buildHandle(BuildContext context, {required bool isPopupButton}) {
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final accent = style.accent(theme);
    final divStyle = widget.settings.trayDividerStyle;
    final activeOpen = isPopupButton ? widget.popupOpen : _open;
    final chevronStyle = resolveEffectiveTrayChevronStyle(
      presetId: kitPreset.value,
      popupMode: isPopupButton,
      userOverride: widget.settings.trayChevronStyle,
      legacyDividerStyleKey: divStyle.key,
    );
    final resolved = resolveTrayChevronGlyph(
      edge: widget.hostEdge,
      chevronStyle: chevronStyle,
      expanded: activeOpen,
    );
    final showNoneHidden =
        resolved.autoHideWhenIdle &&
        !activeOpen &&
        !_hovered &&
        !_arrangeMode &&
        !_dragModifierDown &&
        _draggingKey == null;
    final iconColor = (_showAlwaysHidden && !isPopupButton)
        ? accent
        : widget.ink.withValues(alpha: 0.86);

    IconData iconFor(TrayChevronGlyphKind kind) => switch (kind) {
      TrayChevronGlyphKind.chevronUp => BarIcons.chevronUp,
      TrayChevronGlyphKind.chevronDown => BarIcons.chevronDown,
      TrayChevronGlyphKind.chevronLeft => BarIcons.chevronLeft,
      TrayChevronGlyphKind.chevronRight => BarIcons.chevronRight,
      TrayChevronGlyphKind.doubleChevronLeft => BarIcons.chevronLeft2,
      TrayChevronGlyphKind.doubleChevronRight => BarIcons.chevronRight2,
      TrayChevronGlyphKind.dots => BarIcons.ellipsis,
    };

    Widget glyph;
    if (resolved.baseGlyph == TrayChevronGlyphKind.dots) {
      glyph = isPopupButton
          ? BarGlyph(BarIcons.ellipsis, size: 12, color: iconColor)
          : AnimatedScale(
              duration: KitMotion.duration(context, KitMotion.tap),
              scale: activeOpen ? 1.25 : 1.0,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: iconColor,
                  borderRadius: style.disc(6),
                ),
              ),
            );
    } else if (chevronStyle == BarTrayChevronStyle.doubleChevron) {
      final chevron = Icon(
        iconFor(resolved.effectiveGlyph),
        size: 12,
        color: iconColor,
      );
      glyph = resolved.quarterTurns == 0
          ? chevron
          : RotatedBox(quarterTurns: resolved.quarterTurns, child: chevron);
    } else {
      glyph = AnimatedRotation(
        duration: KitMotion.duration(
          context,
          const Duration(milliseconds: 200),
        ),
        curve: KitMotion.outCubic,
        turns: activeOpen ? resolved.openTurns : 0.0,
        child: BarGlyph(iconFor(resolved.baseGlyph), size: 12, color: iconColor),
      );
    }

    if (resolved.autoHideWhenIdle) {
      glyph = AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.tap),
        curve: KitMotion.outCubic,
        opacity: showNoneHidden ? 0.0 : 1.0,
        child: glyph,
      );
    }

    final tooltip = _showAlwaysHidden && !isPopupButton
        ? context.tr('Hide Always Hidden')
        : (widget.alwaysHiddenEntries.isNotEmpty &&
                  widget.settings.trayEnableAlwaysHidden
              ? '${context.tr(activeOpen ? 'Collapse' : 'Expand')} (${context.tr('Shift+Click for Always Hidden')})'
              : context.tr(activeOpen ? 'Collapse' : 'Expand'));

    Widget handle = KeyedSubtree(
      key: isPopupButton ? null : _dividerKey,
      child: Listener(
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
                key: isPopupButton ? widget.popupAnchorKey : null,
                onTap: _onHandleTap,
                open: isPopupButton ? widget.popupOpen : false,
                ink: widget.ink,
                width: horizontal ? (isPopupButton ? 26 : 22) : widget.crossExtent,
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
      ),
    );
    if (isPopupButton) {
      final baseHandle = handle;
      handle = DragTarget<TrayOverflowDragItem>(
        onWillAcceptWithDetails: (details) =>
            !details.data.fromOverflow &&
            !isTrayNonCollapsibleKey(details.data.key),
        onAcceptWithDetails: (details) =>
            persistFoldTrayItemToOverflow(ref, details.data.key),
        builder: (context, candidates, _) {
          final active = candidates.isNotEmpty;
          if (!active) return baseHandle;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(style.corner(6)),
              border: Border.all(color: accent.withValues(alpha: 0.78), width: 1),
            ),
            child: baseHandle,
          );
        },
      );
    }
    return handle;
  }

  Widget _buildRealTierItems(
    BuildContext context,
    List<TrayFoldEntry> entries,
    TrayItemTier tier,
  ) {
    final horizontal = widget.horizontal;
    final effectiveGap = (widget.spacing + widget.settings.trayItemSpacingOffset)
        .clamp(1.0, 14.0);
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) SizedBox.square(dimension: effectiveGap),
          _wrapItem(entries[i], i, tier),
        ],
        _buildDropEndCaret(tier, entries.length),
      ],
    );
  }

  Widget _buildSlideReveal({
    required double t,
    required bool opening,
    required bool active,
    required bool moving,
    required bool horizontal,
    required Widget child,
  }) {
    if (t <= 0.001 && !active && !moving) {
      return Offstage(offstage: true, child: child);
    }
    if (t >= 0.999 && active && !moving) {
      return child;
    }
    if (t <= 0.001) {
      return Offstage(offstage: true, child: child);
    }
    final scale = 0.85 + 0.15 * t;
    final opacity = opening
        ? (t / 0.45).clamp(0.0, 1.0)
        : (t / 0.65).clamp(0.0, 1.0);
    final edgeAlpha = ((t - 0.72) / 0.28).clamp(0.0, 1.0);
    final slideChild = Transform.scale(
      scale: scale,
      alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
      child: Opacity(opacity: opacity, child: child),
    );
    final aligned = Align(
      alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
      widthFactor: horizontal ? t : null,
      heightFactor: horizontal ? null : t,
      child: slideChild,
    );
    final Widget feathered = edgeAlpha >= 0.995
        ? aligned
        : ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (Rect bounds) {
              final extent = horizontal ? bounds.width : bounds.height;
              if (extent <= 1.0) {
                return const LinearGradient(
                  colors: <Color>[Colors.white, Colors.white],
                ).createShader(bounds);
              }
              final stop = (1.0 - math.min(28.0 / extent, 0.6)).clamp(
                0.0,
                0.99,
              );
              return LinearGradient(
                begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
                end: horizontal
                    ? Alignment.centerRight
                    : Alignment.bottomCenter,
                stops: <double>[0.0, stop, 1.0],
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: edgeAlpha),
                ],
              ).createShader(bounds);
            },
            child: aligned,
          );
    return ClipRect(child: feathered);
  }

  Widget _buildExpandedSectionsBand(BuildContext context) {
    final horizontal = widget.horizontal;
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final showAlwaysTier = _computedAlwaysNow;
    final highlight = widget.settings.trayHighlightHidden;
    final keepAlwaysWarm =
        widget.settings.trayEnableAlwaysHidden &&
        (widget.alwaysHiddenEntries.isNotEmpty || showAlwaysTier);
    final hasAnySectionContent =
        widget.hiddenEntries.isNotEmpty ||
        (showAlwaysTier && widget.alwaysHiddenEntries.isNotEmpty);

    final Widget? alwaysTierChild = keepAlwaysWarm
        ? Flex(
            direction: horizontal ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.alwaysHiddenEntries.isNotEmpty)
                _buildRealTierItems(
                  context,
                  widget.alwaysHiddenEntries,
                  TrayItemTier.alwaysHidden,
                )
              else
                _buildDropEndCaret(TrayItemTier.alwaysHidden, 0),
              _buildSectionDivider(
                context,
                dividerKey: _alwaysHiddenDividerKey,
                alwaysHiddenBoundary: true,
                visible:
                    widget.alwaysHiddenEntries.isNotEmpty ||
                    _isDragRevealing ||
                    _arrangeMode,
              ),
            ],
          )
        : null;

    // Real icons only — never draw fake wireframe skeleton placeholders.
    final row = Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (alwaysTierChild != null)
          AnimatedBuilder(
            animation: _expandSprings,
            child: alwaysTierChild,
            builder: (context, child) => _buildSlideReveal(
              t: _alwaysSpring.value.clamp(0.0, 1.0),
              opening: _alwaysSpring.target >= 0.5,
              active: showAlwaysTier,
              moving: _expandSprings.moving,
              horizontal: horizontal,
              child: child!,
            ),
          ),
        if (widget.hiddenEntries.isNotEmpty)
          _buildRealTierItems(context, widget.hiddenEntries, TrayItemTier.hidden)
        else
          _buildDropEndCaret(TrayItemTier.hidden, 0),
      ],
    );

    if (!hasAnySectionContent && !_isDragRevealing && !_arrangeMode) {
      return const SizedBox.shrink();
    }

    if (!highlight) return row;

    return Padding(
      padding: horizontal
          ? const EdgeInsets.only(left: 2, right: 2)
          : const EdgeInsets.only(top: 2, bottom: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.ink.withValues(alpha: dark ? 0.11 : 0.08),
          borderRadius: BorderRadius.circular(style.corner(8)),
        ),
        child: Padding(
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
              : const EdgeInsets.symmetric(horizontal: 1, vertical: 4),
          child: row,
        ),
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
    final hasAlwaysHidden =
        widget.settings.trayEnableAlwaysHidden &&
        widget.alwaysHiddenEntries.isNotEmpty;
    final hasFolded = hasHidden || hasAlwaysHidden;
    final inlineExpandable = !widget.popupMode || _isDragRevealing || _arrangeMode;
    final showInlineControls =
        (widget.showCollapseControls || _isDragRevealing || _arrangeMode) &&
        inlineExpandable &&
        (hasFolded || _arrangeMode || _isDragRevealing || widget.settings.collapseItems);
    final draggingVisibleForOverflow =
        activeTrayOverflowDrag.value != null &&
        !activeTrayOverflowDrag.value!.fromOverflow;
    final showPopupButton =
        widget.popupMode &&
        !_isDragRevealing &&
        !_arrangeMode &&
        (hasFolded || draggingVisibleForOverflow);

    final openNow =
        inlineExpandable && (_open || _arrangeMode || _isDragRevealing);
    final alwaysNow = _computedAlwaysNow;

    if (_lastOpenNow != openNow || _lastAlwaysNow != alwaysNow) {
      _lastOpenNow = openNow;
      _lastAlwaysNow = alwaysNow;
      final reduced = KitMotion.reduced(context);
      scheduleMicrotask(() {
        _syncExpandCtrl(
          openNow: openNow,
          alwaysNow: alwaysNow,
          reduced: reduced,
        );
      });
    }

    final nextInlineExpanded = !widget.popupMode && openNow;
    if (_trayState.inlineExpanded != nextInlineExpanded) {
      scheduleMicrotask(() {
        if (mounted) _trayState.setInlineExpanded(nextInlineExpanded);
      });
    }

    final showChevronDivider =
        (widget.settings.trayShowDivider || _isDragRevealing || _arrangeMode) &&
        widget.settings.trayDividerStyle == BarTrayDividerStyle.chevron;
    final Widget? expandedChild = showInlineControls
        ? RepaintBoundary(
            child: showChevronDivider
                ? Flex(
                    direction: horizontal ? Axis.horizontal : Axis.vertical,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _buildExpandedSectionsBand(context),
                      _buildSectionDivider(
                        context,
                        dividerKey: null,
                        alwaysHiddenBoundary: false,
                        visible: hasFolded || _arrangeMode || _isDragRevealing,
                      ),
                    ],
                  )
                : _buildExpandedSectionsBand(context),
          )
        : null;

    Widget row = Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showPopupButton) _buildHandle(context, isPopupButton: true),
        if (showInlineControls) ...<Widget>[
          AnimatedBuilder(
            animation: _expandSprings,
            child: expandedChild ?? const SizedBox.shrink(),
            builder: (context, child) => _buildSlideReveal(
              t: _expandSpring.value.clamp(0.0, 1.0),
              opening: _expandSpring.target >= 0.5,
              active: openNow,
              moving: _expandSprings.moving,
              horizontal: horizontal,
              child: child!,
            ),
          ),
          _buildHandle(context, isPopupButton: false),
        ],
        KeyedSubtree(
          key: _shownZoneKey,
          child: DragTarget<TrayOverflowDragItem>(
            onWillAcceptWithDetails: (details) =>
                widget.popupMode && details.data.fromOverflow,
            onAcceptWithDetails: (details) =>
                persistPromoteTrayItemToBar(ref, details.data.key),
            builder: (context, candidates, _) {
              final promoting = candidates.isNotEmpty;
              final content = widget.shownEntries.isNotEmpty
                  ? _buildRealTierItems(
                      context,
                      widget.shownEntries,
                      TrayItemTier.shown,
                    )
                  : _buildDropEndCaret(TrayItemTier.shown, 0);
              if (!promoting) return content;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(style.corner(6)),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.72),
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: content,
                ),
              );
            },
          ),
        ),
      ],
    );

    if (widget.hoverDrawer && showInlineControls) {
      final dark = theme.brightness == Brightness.dark;
      row = AnimatedBuilder(
        animation: _expandSprings,
        child: Padding(
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: 2, vertical: 1)
              : const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
          child: row,
        ),
        builder: (context, child) {
          final t = _expandSpring.value.clamp(0.0, 1.0);
          final idleAlpha = dark
              ? (_hovered ? 0.07 : 0.045)
              : (_hovered ? 0.055 : 0.035);
          final openAlpha = dark ? 0.105 : 0.075;
          final fillAlpha = idleAlpha + (openAlpha - idleAlpha) * t;
          final borderAlpha = (dark ? 0.14 : 0.10) * t;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: widget.ink.withValues(alpha: fillAlpha),
              borderRadius: BorderRadius.circular(style.corner(10)),
              border: borderAlpha > 0.005
                  ? Border.all(
                      color: widget.ink.withValues(alpha: borderAlpha),
                      width: 0.75,
                    )
                  : null,
            ),
            child: child,
          );
        },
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
