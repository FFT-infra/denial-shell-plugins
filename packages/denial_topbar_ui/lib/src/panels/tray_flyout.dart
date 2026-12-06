import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import '../island/island_parts.dart' show BatteryGlyph;
import '../l10n.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/signal.dart';
import '../tray_fold_bar.dart';
import 'package:denial_services/tray_names.dart';
import 'package:denial_design/mac_kit.dart' show macRed;
import 'popovers.dart' show showClipboardPopover;
import 'tray_motion_widgets.dart';

/// Optional builder supplied by the bar host to render a collapsible built-in
/// `'status.<id>'` item inside [TrayPopover].
typedef TrayStatusItemBuilder =
    Widget? Function(BuildContext context, String statusKey, Color ink);

class _FlyoutEntry {
  const _FlyoutEntry({
    required this.key,
    required this.instanceId,
    required this.title,
    required this.tier,
    this.subtitle,
    this.sniId,
  });

  final String key;
  final String instanceId;
  final String title;
  final String? subtitle;
  final String? sniId;
  final TrayItemTier tier;

  bool get isStatusItem => sniId == null && key.startsWith('status.');
}

/// Multi-mode tray & status overflow surface supporting:
/// - **Ice Bar Floating Shelf (`BarTrayFold.floatingBar`)**
/// - **Windows 11 Grid Flyout (`BarTrayFold.popover`)**
/// - **KDE Plasma Labeled Drawer (`BarTrayFold.labeledDrawer`)**
///
/// Hosts both hidden SNI tray icons and collapsed built-in `'status.*'` items,
/// secondary `alwaysHidden` items, in-surface drag-reorder, and quick tier
/// actions (`Keep Shown`, `Hide`, `Always Hide`, `Never`, `Auto`).
class TrayPopover extends ConsumerStatefulWidget {
  const TrayPopover({
    required this.services,
    required this.settings,
    required this.onClose,
    this.statusItemBuilder,
    this.onActivateStatus,
    this.onOpenSettings,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final VoidCallback onClose;
  final TrayStatusItemBuilder? statusItemBuilder;
  final ValueChanged<String>? onActivateStatus;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<TrayPopover> createState() => _TrayPopoverState();
}

class _TrayPopoverState extends ConsumerState<TrayPopover> {
  final Map<String, GlobalKey> _tileKeys = <String, GlobalKey>{};

  Timer? _autoClose;
  bool _hovered = false;
  bool _showAlwaysHidden = false;
  bool _shiftDown = false;
  bool _dragModifierDown = false;

  String? _draggingKey;
  TrayItemTier? _dropTier;
  int? _dropIndex;

  // Snapshot-frozen item order while Labeled List is open so mutating a
  // tier pill inside the drawer does not abruptly yank the card out from under
  // the user's pointer.
  List<String>? _frozenKeys;
  int _lastAlwaysHiddenRev = 0;
  int _lastFocusRev = 0;
  bool _lastArrangeMode = false;

  void _onTrayStateChanged() {
    final tray = shellSurfaceRuntime.trayState();
    if (_lastAlwaysHiddenRev != tray.alwaysHiddenRev) {
      _lastAlwaysHiddenRev = tray.alwaysHiddenRev;
      _onAlwaysHiddenSignal();
    }
    if (_lastFocusRev != tray.focusRev) {
      _lastFocusRev = tray.focusRev;
      _onFocusChanged();
    }
    if (_lastArrangeMode != tray.arrangeMode) {
      _lastArrangeMode = tray.arrangeMode;
      _onArrangeChanged();
    }
  }

  @override
  void initState() {
    super.initState();
    final tray = shellSurfaceRuntime.trayState();
    _showAlwaysHidden =
        tray.popupAlwaysHidden && widget.settings.trayEnableAlwaysHidden;
    _lastAlwaysHiddenRev = tray.alwaysHiddenRev;
    _lastFocusRev = tray.focusRev;
    _lastArrangeMode = tray.arrangeMode;
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    tray.addListener(_onTrayStateChanged);
    _syncModifierFlags();
    _arm();
  }

  @override
  void didUpdateWidget(TrayPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.collapseAutoSeconds !=
            widget.settings.collapseAutoSeconds ||
        oldWidget.settings.trayRehideStrategy !=
            widget.settings.trayRehideStrategy) {
      _arm();
    }
    if (oldWidget.settings.trayDragModifier !=
        widget.settings.trayDragModifier) {
      _syncModifierFlags();
    }
  }

  @override
  void dispose() {
    _autoClose?.cancel();
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    final tray = shellSurfaceRuntime.trayState();
    tray.removeListener(_onTrayStateChanged);
    tray.setPopupAlwaysHidden(false);
    super.dispose();
  }

  void _onArrangeChanged() {
    if (mounted) setState(() {});
  }

  void _onAlwaysHiddenSignal() {
    if (!mounted) return;
    final settings = ref.read(barSettingsProvider).value ?? widget.settings;
    if (!settings.trayEnableAlwaysHidden) return;
    setState(() {
      _showAlwaysHidden = !_showAlwaysHidden;
      shellSurfaceRuntime.trayState().setPopupAlwaysHidden(_showAlwaysHidden);
    });
    _arm();
  }

  void _onFocusChanged() {
    if (!mounted || _hovered || _draggingKey != null) return;
    final settings = ref.read(barSettingsProvider).value ?? widget.settings;
    if (settings.trayRehideStrategy == BarTrayRehideStrategy.focusedApp ||
        settings.trayRehideStrategy == BarTrayRehideStrategy.smart) {
      widget.onClose();
    }
  }

  void _syncModifierFlags() {
    final settings = ref.read(barSettingsProvider).value ?? widget.settings;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final dragMod = isTrayDragModifierPressed(settings.trayDragModifier);
    if (shift != _shiftDown || dragMod != _dragModifierDown) {
      _shiftDown = shift;
      _dragModifierDown = dragMod;
      if (mounted) setState(() {});
    }
  }

  bool _onHardwareKey(KeyEvent event) {
    _syncModifierFlags();
    return false;
  }

  GlobalKey _keyFor(String instanceId) =>
      _tileKeys.putIfAbsent(instanceId, GlobalKey.new);

  void _arm() {
    _autoClose?.cancel();
    final settings = ref.read(barSettingsProvider).value ?? widget.settings;
    if (settings.trayRehideStrategy == BarTrayRehideStrategy.focusedApp) return;
    final seconds = settings.collapseAutoSeconds;
    if (seconds <= 0 || _hovered || _draggingKey != null) return;
    _autoClose = Timer(Duration(seconds: seconds), () {
      if (mounted && !_hovered && _draggingKey == null) {
        widget.onClose();
      }
    });
  }

  void _openSettings() {
    widget.onClose();
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
    } else {
      showKitSettings(ref: ref, page: 'bar.items');
    }
  }

  void _activateBuiltInFallback(String statusKey, GlobalKey anchor) {
    final canonical = canonicalTrayItemKey(statusKey);
    if (widget.onActivateStatus != null) {
      widget.onClose();
      widget.onActivateStatus!(canonical);
      return;
    }
    switch (canonical) {
      case 'status.keyboard':
        ref.read(denialBridgeProvider).nextKeyboardLayout();
      case 'status.bluetooth':
        ref.read(bluetoothProvider.notifier).togglePower();
      case 'status.notifications':
        ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
      case 'status.clipboard':
        showClipboardPopover(
          ref: ref,
          anchor: anchor,
          maxItems: (ref.read(barSettingsProvider).value ?? widget.settings)
              .clipboardLimit,
        );
      case 'status.settings':
        _openSettings();
      case 'status.wifi':
        widget.onClose();
        ref
            .read(denialBridgeProvider)
            .launchApplication(
              kitSystemSettingsCommand(page: KitSystemSettingsPages.wifi),
            );
      case 'status.volume':
        final cur = ref.read(widget.services.volume);
        final next = cur > 0.001 ? 0.0 : 0.5;
        widget.services.beginVolumeInteraction();
        widget.services.setVolume(next);
        widget.services.commitVolume(next);
      case 'status.battery':
        widget.onClose();
        ref
            .read(denialBridgeProvider)
            .launchApplication(
              kitSystemSettingsCommand(page: KitSystemSettingsPages.battery),
            );
      default:
        _openSettings();
    }
  }

  Widget _buildStatusGlyph(
    BuildContext context,
    String statusKey,
    Color ink, {
    double size = 16,
  }) {
    final canonical = canonicalTrayItemKey(statusKey);
    switch (canonical) {
      case 'status.wifi':
        final wifi = ref.watch(widget.services.connectedWifi);
        return wifi == null
            ? BarGlyph(
                BarIcons.wifiSlash,
                size: size,
                color: ink.withValues(alpha: 0.55),
              )
            : WifiGlyph(
                size: size,
                color: ink,
                strength: wifiSignalArcs(wifi.strength),
              );
      case 'status.bluetooth':
        final powered = ref.watch(
          bluetoothProvider.select((state) => state.powered),
        );
        return BarGlyph(
          BarIcons.bluetooth,
          size: size,
          color: ink.withValues(alpha: powered ? 1 : 0.45),
        );
      case 'status.volume':
        final volume = ref.watch(widget.services.volume);
        final audible = ref.watch(widget.services.volumeAvailable);
        final icon = volume <= 0.001
            ? BarIcons.speakerSlashFill
            : (volume < 0.34 ? BarIcons.volumeDown : BarIcons.volumeUp);
        return BarGlyph(
          icon,
          size: size,
          color: audible ? ink : ink.withValues(alpha: 0.45),
        );
      case 'status.battery':
        final battery = ref.watch(widget.services.battery);
        final plugged = ref.watch(
          upowerProvider.select((state) => state.snapshot?.onBattery == false),
        );
        return BatteryGlyph(
          level: (battery.capacity ?? 0) / 100,
          colour: ink,
          charging: battery.charging || plugged,
        );
      case 'status.notifications':
        final unread = ref.watch(
          desktopNotificationsProvider.select((state) => state.unreadCount),
        );
        final dnd = ref.watch(
          desktopNotificationsProvider.select((state) => state.doNotDisturb),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            BarGlyph(
              dnd
                  ? BarIcons.bellSlash
                  : (unread > 0 ? BarIcons.bellFill : BarIcons.bell),
              size: size,
              color: dnd ? ink.withValues(alpha: 0.55) : ink,
            ),
            if (unread > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: macRed,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        );
      case 'status.clipboard':
        return BarGlyph(BarIcons.clipboard, size: size, color: ink);
      case 'status.search':
        return BarGlyph(BarIcons.search, size: size, color: ink);
      case 'status.settings':
        return BarGlyph(BarIcons.gear, size: size, color: ink);
      case 'status.keyboard':
        return BarGlyph(BarIcons.globe, size: size, color: ink);
      default:
        return BarGlyph(BarIcons.appBadgeFill, size: size, color: ink);
    }
  }

  String? _statusSubtitle(BuildContext context, String statusKey) {
    final canonical = canonicalTrayItemKey(statusKey);
    switch (canonical) {
      case 'status.wifi':
        final wifi = ref.watch(widget.services.connectedWifi);
        return wifi?.ssid ?? context.tr('Off');
      case 'status.bluetooth':
        final powered = ref.watch(
          bluetoothProvider.select((state) => state.powered),
        );
        return context.tr(powered ? 'On' : 'Off');
      case 'status.volume':
        final volume = ref.watch(widget.services.volume);
        final audible = ref.watch(widget.services.volumeAvailable);
        return audible ? '${(volume * 100).round()}%' : '--';
      case 'status.battery':
        final battery = ref.watch(widget.services.battery);
        return battery.capacity == null ? null : '${battery.capacity}%';
      case 'status.notifications':
        final unread = ref.watch(
          desktopNotificationsProvider.select((state) => state.unreadCount),
        );
        final dnd = ref.watch(
          desktopNotificationsProvider.select((state) => state.doNotDisturb),
        );
        if (dnd) return context.tr('Do Not Disturb');
        return unread > 0 ? '$unread' : null;
      default:
        return null;
    }
  }

  // ---- Drag-reorder inside flyout ----

  void _startDrag(_FlyoutEntry entry, List<_FlyoutEntry> list, Offset pos) {
    if (!_dragModifierDown && !shellSurfaceRuntime.trayState().arrangeMode) {
      return;
    }
    _autoClose?.cancel();
    setState(() {
      _draggingKey = entry.key;
      _dropIndex = _hitTestIndex(list, pos);
      _dropTier = (_dropIndex != null && _dropIndex! < list.length)
          ? list[_dropIndex!].tier
          : entry.tier;
    });
  }

  void _updateDrag(List<_FlyoutEntry> list, Offset pos) {
    if (_draggingKey == null) return;
    final idx = _hitTestIndex(list, pos);
    final tier = list.isEmpty
        ? TrayItemTier.hidden
        : list[idx.clamp(0, list.length - 1)].tier;
    if (idx != _dropIndex || tier != _dropTier) {
      setState(() {
        _dropIndex = idx;
        _dropTier = tier;
      });
    }
  }

  void _endDrag(
    bool commit,
    List<_FlyoutEntry> bucketEntries,
    List<String> allPartitionedOrder,
  ) {
    final draggedKey = _draggingKey;
    final idx = _dropIndex;
    final tier = _dropTier;
    setState(() {
      _draggingKey = null;
      _dropIndex = null;
      _dropTier = null;
    });
    _arm();
    if (!commit || draggedKey == null || idx == null || bucketEntries.isEmpty) {
      return;
    }
    final clamped = idx.clamp(0, bucketEntries.length);
    final anchorKey = clamped < bucketEntries.length
        ? bucketEntries[clamped].key
        : bucketEntries.last.key;
    final combinedIdx = allPartitionedOrder.indexOf(anchorKey);
    final targetGlobal = combinedIdx < 0
        ? allPartitionedOrder.length
        : (clamped >= bucketEntries.length ? combinedIdx + 1 : combinedIdx);
    final targetTier = (tier == TrayItemTier.alwaysHidden || tier == TrayItemTier.hidden)
        ? tier
        : null;
    updateTrayOrder(
      ref,
      key: draggedKey,
      targetIndex: targetGlobal,
      targetTier: isTrayNonCollapsibleKey(draggedKey) ? null : targetTier,
      currentKeys: allPartitionedOrder,
    );
  }

  int _hitTestIndex(List<_FlyoutEntry> list, Offset globalPos) {
    if (list.isEmpty) return 0;
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < list.length; i++) {
      final box =
          _tileKeys[list[i].instanceId]?.currentContext?.findRenderObject()
              as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      final dist = (center - globalPos).distanceSquared;
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    final bestBox =
        _tileKeys[list[bestIdx].instanceId]?.currentContext?.findRenderObject()
            as RenderBox?;
    if (bestBox != null && bestBox.hasSize) {
      final center = bestBox.localToGlobal(bestBox.size.center(Offset.zero));
      if (globalPos.dx > center.dx + 6 &&
          (globalPos.dy - center.dy).abs() < bestBox.size.height * 0.6) {
        return bestIdx + 1;
      }
    }
    return bestIdx;
  }

  // ---- Item widget wrappers ----

  Widget _buildIconContent(
    BuildContext context,
    _FlyoutEntry entry,
    BarSettings settings,
    Color ink, {
    double maxExtent = 24,
  }) {
    if (entry.sniId != null) {
      return buildTrayIcons(
        context,
        services: widget.services,
        settings: settings,
        ink: ink,
        itemIds: <String>[entry.sniId!],
        maxExtent: maxExtent,
      );
    }
    final built = widget.statusItemBuilder?.call(context, entry.key, ink);
    if (built != null) return built;
    final anchor = _keyFor(entry.instanceId);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _activateBuiltInFallback(entry.key, anchor),
      child: Center(
        child: _buildStatusGlyph(
          context,
          entry.key,
          ink,
          size: math.min(17, maxExtent * 0.78),
        ),
      ),
    );
  }

  Widget _wrapDragAndMenu(
    BuildContext context, {
    required _FlyoutEntry entry,
    required List<_FlyoutEntry> list,
    required List<String> allOrder,
    required BarSettings settings,
    required Widget child,
  }) {
    final key = _keyFor(entry.instanceId);
    final isDragging = _draggingKey == entry.key;
    final canDrag =
        _dragModifierDown || shellSurfaceRuntime.trayState().arrangeMode;
    final absorbChild =
        _dragModifierDown ||
        _shiftDown ||
        shellSurfaceRuntime.trayState().arrangeMode;

    Widget wrapped = KeyedSubtree(
      key: key,
      child: AnimatedScale(
        duration: KitMotion.duration(context, KitMotion.fill),
        curve: KitMotion.outCubic,
        scale: isDragging ? 0.90 : 1.0,
        child: AnimatedOpacity(
          duration: KitMotion.duration(context, KitMotion.fill),
          opacity: isDragging ? 0.35 : 1.0,
          child: AbsorbPointer(absorbing: absorbChild, child: child),
        ),
      ),
    );

    wrapped = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _arm();
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kSecondaryMouseButton) != 0) {
          if (entry.isStatusItem || HardwareKeyboard.instance.isShiftPressed) {
            showTrayItemTierMenu(
              context: context,
              ref: ref,
              key: entry.key,
              title: entry.title,
              settings: settings,
              globalPosition: event.position,
            );
          }
          return;
        }
        if ((event.buttons & kPrimaryMouseButton) != 0 &&
            !absorbChild &&
            settings.trayTempShowSeconds > 0) {
          trayUsage.record(entry.key);
          shellSurfaceRuntime.trayState().tempShow(
            canonicalTrayItemKey(entry.key),
            settings.trayTempShowSeconds,
          );
        }
      },
      child: wrapped,
    );

    if (!canDrag) return wrapped;
    return MouseRegion(
      cursor: _draggingKey != null
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse},
        onPanStart: (d) => _startDrag(entry, list, d.globalPosition),
        onPanUpdate: (d) => _updateDrag(list, d.globalPosition),
        onPanEnd: (_) => _endDrag(true, list, allOrder),
        onPanCancel: () => _endDrag(false, list, allOrder),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          supportedDevices: const <PointerDeviceKind>{
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
          },
          onLongPressStart: (d) => _startDrag(entry, list, d.globalPosition),
          onLongPressMoveUpdate: (d) => _updateDrag(list, d.globalPosition),
          onLongPressEnd: (_) => _endDrag(true, list, allOrder),
          onLongPressCancel: () => _endDrag(false, list, allOrder),
          child: wrapped,
        ),
      ),
    );
  }

  // ---- 1) Ice Bar Floating Shelf (BarTrayFold.floatingBar) ----

  Widget _buildFloatingShelf(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<_FlyoutEntry> combinedItems,
    required List<String> allOrder,
    required double density,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);

    if (hiddenItems.isEmpty && alwaysHiddenItems.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 10 * density,
          vertical: 6 * density,
        ),
        child: Text(
          context.tr('No folded tray icons.'),
          style: BarType.menuRow.copyWith(color: theme.colors.textTertiary),
        ),
      );
    }

    Widget buildShelfTile(
      _FlyoutEntry entry,
      int globalIndex, {
      required bool stagger,
    }) {
      final tile = _wrapDragAndMenu(
        context,
        entry: entry,
        list: combinedItems,
        allOrder: allOrder,
        settings: settings,
        child: Tooltip(
          message:
              '${entry.title}\n${context.tr('Shift+Right-click to pin or move')}',
          child: TrayInteractiveSlot(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            radius: style.corner(8),
            hoverColor: ink.withValues(alpha: 0.10),
            pressColor: ink.withValues(alpha: 0.16),
            hoverScale: 1.06,
            pressScale: 0.90,
            dropIndicatorEdge: (_draggingKey != null && _dropIndex == globalIndex)
                ? AxisDirection.left
                : null,
            accentColor: accent,
            child: _buildIconContent(
              context,
              entry,
              settings,
              ink,
              maxExtent: 22,
            ),
          ),
        ),
      );
      if (!stagger) return tile;
      return TrayStaggerReveal(
        axis: Axis.horizontal,
        index: globalIndex,
        stepMs: 12,
        maxDelayMs: 72,
        slideOffset: 4.0,
        child: tile,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 10 * density,
        vertical: 5 * density,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < hiddenItems.length; i++) ...<Widget>[
              if (i > 0) SizedBox(width: 4 * density),
              buildShelfTile(hiddenItems[i], i, stagger: true),
            ],
            if (alwaysHiddenItems.isNotEmpty) ...<Widget>[
              TraySpringReveal(
                expanded: _showAlwaysHidden,
                axis: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (hiddenItems.isNotEmpty) ...<Widget>[
                      SizedBox(width: 6 * density),
                      Container(
                        width: 1,
                        height: 16 * density,
                        color: ink.withValues(alpha: 0.14),
                      ),
                      SizedBox(width: 6 * density),
                    ],
                    for (var j = 0; j < alwaysHiddenItems.length; j++) ...<Widget>[
                      if (j > 0) SizedBox(width: 4 * density),
                      buildShelfTile(
                        alwaysHiddenItems[j],
                        hiddenItems.length + j,
                        stagger: false,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 6 * density),
              _AlwaysHiddenToggleChip(
                active: _showAlwaysHidden,
                count: alwaysHiddenItems.length,
                compact: true,
                onTap: () => setState(() {
                  _showAlwaysHidden = !_showAlwaysHidden;
                  shellSurfaceRuntime.trayState().setPopupAlwaysHidden(
                    _showAlwaysHidden,
                  );
                }),
              ),
            ],
            SizedBox(width: 4 * density),
            _SmallIconAction(
              icon: BarIcons.search,
              tooltip: context.tr('Search Menu Bar Icons…'),
              onTap: () {
                widget.onClose();
                shellSurfaceRuntime.trayState().openSearch();
              },
            ),
            SizedBox(width: 4 * density),
            _SmallIconAction(
              icon: BarIcons.gear,
              tooltip: context.tr('Tray Settings…'),
              onTap: _openSettings,
            ),
          ],
        ),
      ),
    );
  }

  // ---- 2) Windows 11 Grid Flyout (BarTrayFold.popover) ----

  Widget _buildGridFlyout(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<_FlyoutEntry> combinedItems,
    required List<String> allOrder,
    required double density,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final arranging = shellSurfaceRuntime.trayState().arrangeMode;

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth.isFinite &&
            constraints.maxWidth < 130;
        final tileSize = 34.0 * density.clamp(0.85, 1.2);

        Widget buildGridTile(
          _FlyoutEntry entry,
          int globalIndex, {
          required bool stagger,
        }) {
          final tile = _wrapDragAndMenu(
            context,
            entry: entry,
            list: combinedItems,
            allOrder: allOrder,
            settings: settings,
            child: Tooltip(
              message:
                  '${entry.title}\n${context.tr('Shift+Right-click to pin or move')}',
              child: TrayInteractiveSlot(
                width: tileSize,
                height: tileSize,
                alignment: Alignment.center,
                radius: style.corner(8),
                baseColor: ink.withValues(alpha: 0.06),
                hoverColor: ink.withValues(alpha: 0.13),
                pressColor: ink.withValues(alpha: 0.19),
                borderColor: arranging ? accent.withValues(alpha: 0.45) : null,
                highlightBorderColor: accent,
                highlighted: _draggingKey != null && _dropIndex == globalIndex,
                hoverScale: 1.04,
                pressScale: 0.92,
                child: _buildIconContent(
                  context,
                  entry,
                  settings,
                  ink,
                  maxExtent: 24,
                ),
              ),
            ),
          );
          if (!stagger) return tile;
          return TrayStaggerReveal(
            axis: Axis.vertical,
            index: globalIndex,
            stepMs: 12,
            maxDelayMs: 72,
            slideOffset: 4.0,
            child: tile,
          );
        }

        return Padding(
          padding: EdgeInsets.all(8 * density),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (hiddenItems.isEmpty && alwaysHiddenItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    context.tr('No folded tray icons.'),
                    style: BarType.menuRow.copyWith(
                      color: theme.colors.textTertiary,
                    ),
                  ),
                )
              else ...<Widget>[
                if (hiddenItems.isNotEmpty)
                  Wrap(
                    spacing: 6 * density,
                    runSpacing: 6 * density,
                    alignment: WrapAlignment.start,
                    children: <Widget>[
                      for (var i = 0; i < hiddenItems.length; i++)
                        buildGridTile(hiddenItems[i], i, stagger: true),
                    ],
                  ),
                if (alwaysHiddenItems.isNotEmpty)
                  TraySpringReveal(
                    expanded: _showAlwaysHidden,
                    axis: Axis.vertical,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (hiddenItems.isNotEmpty) ...<Widget>[
                          SizedBox(height: 8 * density),
                          Container(
                            height: 1,
                            color: ink.withValues(alpha: 0.10),
                          ),
                          SizedBox(height: 6 * density),
                        ],
                        Text(
                          context.tr('Always Hidden'),
                          style: BarType.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textTertiary,
                          ),
                        ),
                        SizedBox(height: 5 * density),
                        Wrap(
                          spacing: 6 * density,
                          runSpacing: 6 * density,
                          alignment: WrapAlignment.start,
                          children: <Widget>[
                            for (var j = 0; j < alwaysHiddenItems.length; j++)
                              buildGridTile(
                                alwaysHiddenItems[j],
                                hiddenItems.length + j,
                                stagger: false,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
              if (!narrow &&
                  (alwaysHiddenItems.isNotEmpty ||
                      hiddenItems.isNotEmpty)) ...<Widget>[
                SizedBox(height: 8 * density),
                Row(
                  children: <Widget>[
                    if (alwaysHiddenItems.isNotEmpty)
                      _AlwaysHiddenToggleChip(
                        active: _showAlwaysHidden,
                        count: alwaysHiddenItems.length,
                        compact: false,
                        onTap: () => setState(() {
                          _showAlwaysHidden = !_showAlwaysHidden;
                          shellSurfaceRuntime
                              .trayState()
                              .setPopupAlwaysHidden(_showAlwaysHidden);
                        }),
                      ),
                    const Spacer(),
                    _SmallIconAction(
                      icon: BarIcons.search,
                      tooltip: context.tr('Search Menu Bar Icons…'),
                      onTap: () {
                        widget.onClose();
                        shellSurfaceRuntime.trayState().openSearch();
                      },
                    ),
                    const SizedBox(width: 4),
                    _SmallIconAction(
                      icon: BarIcons.sliderHorizontal3,
                      tooltip: context.tr('Arrange Icons'),
                      active: arranging,
                      onTap: shellSurfaceRuntime.trayState().toggleArrangeMode,
                    ),
                    const SizedBox(width: 4),
                    _SmallIconAction(
                      icon: BarIcons.gear,
                      tooltip: context.tr('Tray Settings…'),
                      onTap: _openSettings,
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // ---- 3) KDE Plasma Labeled Drawer (BarTrayFold.labeledDrawer) ----

  Widget _buildLabeledDrawer(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<String> allOrder,
    required double density,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final arranging = shellSurfaceRuntime.trayState().arrangeMode;

    Widget buildCardList(
      List<_FlyoutEntry> items,
      bool twoCols, {
      required bool stagger,
    }) {
      final combined = <String>[
        for (final e in hiddenItems) e.key,
        for (final e in alwaysHiddenItems) e.key,
      ];
      return LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
          final gap = 6.0 * density;
          final cols = twoCols && maxW >= 250 ? 2 : 1;
          final cardW = (maxW - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: <Widget>[
              for (var i = 0; i < items.length; i++)
                SizedBox(
                  width: cardW,
                  child: TrayStaggerReveal(
                    axis: Axis.vertical,
                    index: i,
                    enabled: stagger,
                    stepMs: 14,
                    maxDelayMs: 84,
                    slideOffset: 5.0,
                    child: _wrapDragAndMenu(
                      context,
                      entry: items[i],
                      list: items,
                      allOrder: combined.isEmpty ? allOrder : combined,
                      settings: settings,
                      child: _LabeledDrawerCard(
                        entry: items[i],
                        accent: accent,
                        highlighted: _draggingKey != null && _dropIndex == i,
                        iconWidget: _buildIconContent(
                          context,
                          items[i],
                          settings,
                          ink,
                          maxExtent: 20,
                        ),
                        onCycleTier: () => updateTrayItemTier(
                          ref,
                          key: items[i].key,
                          tier: nextTrayItemTier(items[i].tier),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Padding(
      padding: EdgeInsets.all(10 * density),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Tray items'),
                    style: BarType.menuRow.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                _SmallIconAction(
                  icon: BarIcons.search,
                  tooltip: context.tr('Search Menu Bar Icons…'),
                  onTap: () {
                    widget.onClose();
                    shellSurfaceRuntime.trayState().openSearch();
                  },
                ),
                const SizedBox(width: 6),
                _SmallPillButton(
                  label: context.tr(arranging ? 'Done' : 'Arrange Icons'),
                  active: arranging,
                  onTap: shellSurfaceRuntime.trayState().toggleArrangeMode,
                ),
                const SizedBox(width: 6),
                _SmallIconAction(
                  icon: BarIcons.gear,
                  tooltip: context.tr('Tray Settings…'),
                  onTap: _openSettings,
                ),
              ],
            ),
            SizedBox(height: 8 * density),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (hiddenItems.isEmpty && alwaysHiddenItems.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.tr('No folded tray icons.'),
                          textAlign: TextAlign.center,
                          style: BarType.menuRow.copyWith(
                            color: theme.colors.textTertiary,
                          ),
                        ),
                      )
                    else ...<Widget>[
                      if (hiddenItems.isNotEmpty)
                        buildCardList(hiddenItems, true, stagger: true),
                      if (alwaysHiddenItems.isNotEmpty) ...<Widget>[
                        SizedBox(height: hiddenItems.isNotEmpty ? 10 : 0),
                        TrayActionChip(
                          onTap: () => setState(
                            () => _showAlwaysHidden = !_showAlwaysHidden,
                          ),
                          radius: style.corner(7),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          hoverFillColor: ink.withValues(alpha: 0.06),
                          pressFillColor: ink.withValues(alpha: 0.11),
                          hoverScale: 1.0,
                          pressScale: 0.985,
                          child: Row(
                            children: <Widget>[
                              AnimatedRotation(
                                duration: KitMotion.duration(
                                  context,
                                  const Duration(milliseconds: 180),
                                ),
                                curve: KitMotion.outCubic,
                                turns: _showAlwaysHidden ? 0.25 : 0.0,
                                child: Icon(
                                  BarIcons.chevronRight,
                                  size: 11,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                context.tr('Always Hidden'),
                                style: BarType.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '(${alwaysHiddenItems.length})',
                                style: BarType.caption.copyWith(
                                  color: theme.colors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TraySpringReveal(
                          expanded: _showAlwaysHidden,
                          axis: Axis.vertical,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: buildCardList(
                              alwaysHiddenItems,
                              true,
                              stagger: false,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final density = style.density.clamp(0.75, 1.35);
    final trayIds = ref.watch(widget.services.trayItemIds);
    trayNames.resolve(trayIds);
    final settings = ref.watch(barSettingsProvider).value ?? widget.settings;

    // Build combined key pool matching BarStatusCluster.
    final sniIdsByKey = <String, List<String>>{};
    final poolKeys = <String>[];
    for (final id in trayIds) {
      final key = trayNames.of(id).key;
      final list = sniIdsByKey.putIfAbsent(key, () => <String>[]);
      if (list.isEmpty) poolKeys.add(key);
      list.add(id);
    }
    final statusKeys = collectCollapsibleStatusKeys(
      ref,
      widget.services,
      settings,
    );
    poolKeys.addAll(statusKeys);

    final partition = partitionTrayAndStatusItems(
      settings,
      poolKeys,
      usageCounts: trayUsage.counts,
    );

    final mode = settings.trayFoldInForce;
    // Freeze visible key membership inside KDE labeledDrawer while open so
    // cycling a tier badge doesn't make cards vanish underneath the cursor.
    List<String> frozenHiddenKeys = partition.hidden;
    List<String> frozenAlwaysKeys = partition.alwaysHidden;
    if (mode == BarTrayFold.labeledDrawer) {
      _frozenKeys ??= <String>[...partition.hidden, ...partition.alwaysHidden];
      final frozen = _frozenKeys!;
      final hiddenSet = partition.hidden.toSet();
      final alwaysSet = partition.alwaysHidden.toSet();
      final poolSet = poolKeys.toSet();
      frozenHiddenKeys = <String>[
        for (final key in frozen)
          if (poolSet.contains(key) && !alwaysSet.contains(key)) key,
        for (final key in partition.hidden)
          if (!frozen.contains(key)) key,
      ];
      frozenAlwaysKeys = <String>[
        for (final key in frozen)
          if (poolSet.contains(key) &&
              alwaysSet.contains(key) &&
              !hiddenSet.contains(key))
            key,
        for (final key in partition.alwaysHidden)
          if (!frozen.contains(key)) key,
      ];
    } else {
      _frozenKeys = null;
    }

    final consumedSni = <String, int>{};
    List<_FlyoutEntry> materialize(List<String> keys) {
      final out = <_FlyoutEntry>[];
      for (final rawKey in keys) {
        final key = canonicalTrayItemKey(rawKey);
        final tier = effectiveTrayItemTier(
          key,
          shownPins: settings.trayShown.map(canonicalTrayItemKey).toSet(),
          hiddenSet: settings.trayHidden.map(canonicalTrayItemKey).toSet(),
          alwaysHiddenSet: settings.trayAlwaysHidden
              .map(canonicalTrayItemKey)
              .toSet(),
          neverSet: settings.trayNever.map(canonicalTrayItemKey).toSet(),
        );
        final sniList = sniIdsByKey[key];
        if (sniList != null && sniList.isNotEmpty) {
          final cursor = consumedSni[key] ?? 0;
          for (var i = cursor; i < sniList.length; i++) {
            final id = sniList[i];
            out.add(
              _FlyoutEntry(
                key: key,
                instanceId: 'sni:$id',
                title: trayNames.of(id).title,
                sniId: id,
                tier: tier,
              ),
            );
          }
          consumedSni[key] = sniList.length;
        } else if (key.startsWith('status.') && statusKeys.contains(key)) {
          out.add(
            _FlyoutEntry(
              key: key,
              instanceId: key,
              title: trayStatusDisplayTitle(context, key),
              subtitle: _statusSubtitle(context, key),
              tier: tier,
            ),
          );
        }
      }
      return out;
    }

    final hiddenEntries = materialize(frozenHiddenKeys);
    final alwaysHiddenEntries = materialize(frozenAlwaysKeys);
    final visibleInShelfOrGrid = <_FlyoutEntry>[
      ...hiddenEntries,
      if (_showAlwaysHidden) ...alwaysHiddenEntries,
    ];
    final allOrder = <String>[
      ...partition.hidden,
      ...partition.alwaysHidden,
      ...partition.shown,
    ];

    final activeKeys = <String>{
      for (final e in hiddenEntries) e.instanceId,
      for (final e in alwaysHiddenEntries) e.instanceId,
    };
    _tileKeys.removeWhere((k, _) => !activeKeys.contains(k));

    Widget body;
    if (mode == BarTrayFold.floatingBar) {
      body = _buildFloatingShelf(
        context,
        settings: settings,
        hiddenItems: hiddenEntries,
        alwaysHiddenItems: alwaysHiddenEntries,
        combinedItems: visibleInShelfOrGrid,
        allOrder: allOrder,
        density: density,
      );
    } else if (mode == BarTrayFold.labeledDrawer) {
      body = _buildLabeledDrawer(
        context,
        settings: settings,
        hiddenItems: hiddenEntries,
        alwaysHiddenItems: alwaysHiddenEntries,
        allOrder: allOrder,
        density: density,
      );
    } else {
      body = _buildGridFlyout(
        context,
        settings: settings,
        hiddenItems: hiddenEntries,
        alwaysHiddenItems: alwaysHiddenEntries,
        combinedItems: visibleInShelfOrGrid,
        allOrder: allOrder,
        density: density,
      );
    }

    return MouseRegion(
      onEnter: (_) {
        _hovered = true;
        _autoClose?.cancel();
      },
      onExit: (_) {
        _hovered = false;
        _arm();
      },
      child: Listener(
        onPointerDown: (_) => _arm(),
        child: Material(type: MaterialType.transparency, child: body),
      ),
    );
  }
}

class _AlwaysHiddenToggleChip extends StatelessWidget {
  const _AlwaysHiddenToggleChip({
    required this.active,
    required this.count,
    required this.compact,
    required this.onTap,
  });

  final bool active;
  final int count;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      tooltip: context.tr(
        active ? 'Hide Always Hidden' : 'Reveal Always Hidden',
      ),
      onTap: onTap,
      active: active,
      radius: style.corner(8),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 4 : 5,
      ),
      fillColor: ink.withValues(alpha: 0.06),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.17),
      activeFillColor: accent.withValues(alpha: 0.18),
      activeBorderColor: accent.withValues(alpha: 0.45),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            active ? BarIcons.chevronLeft2 : BarIcons.eyeSlash,
            size: 11,
            color: active ? accent : theme.colors.textSecondary,
          ),
          if (!compact) ...<Widget>[
            const SizedBox(width: 4),
            Text(
              context.tr('Always Hidden'),
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: active ? accent : theme.colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(width: 4),
          Text(
            '$count',
            style: BarType.caption.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: active ? accent : theme.colors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallIconAction extends StatelessWidget {
  const _SmallIconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      tooltip: tooltip,
      onTap: onTap,
      active: active,
      width: 24,
      height: 24,
      radius: style.corner(7),
      fillColor: ink.withValues(alpha: 0.05),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.18),
      activeFillColor: accent.withValues(alpha: 0.18),
      pressScale: 0.90,
      hoverScale: 1.04,
      child: Icon(
        icon,
        size: 13,
        color: active ? accent : theme.colors.textSecondary,
      ),
    );
  }
}

class _SmallPillButton extends StatelessWidget {
  const _SmallPillButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      onTap: onTap,
      active: active,
      radius: style.corner(8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      fillColor: ink.withValues(alpha: 0.06),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.17),
      activeFillColor: accent.withValues(alpha: 0.18),
      activeBorderColor: accent.withValues(alpha: 0.45),
      child: Text(
        label,
        style: BarType.caption.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: active ? accent : theme.colors.textSecondary,
        ),
      ),
    );
  }
}

class _LabeledDrawerCard extends StatelessWidget {
  const _LabeledDrawerCard({
    required this.entry,
    required this.accent,
    required this.highlighted,
    required this.iconWidget,
    required this.onCycleTier,
  });

  final _FlyoutEntry entry;
  final Color accent;
  final bool highlighted;
  final Widget iconWidget;
  final VoidCallback onCycleTier;

  String _tierLabel(BuildContext context, TrayItemTier tier) => switch (tier) {
    TrayItemTier.auto => context.tr('Auto'),
    TrayItemTier.shown => context.tr('Shown'),
    TrayItemTier.hidden => context.tr('Hidden'),
    TrayItemTier.alwaysHidden => context.tr('Always Hidden'),
    TrayItemTier.never => context.tr('Never'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final tierText = _tierLabel(context, entry.tier);

    return TrayInteractiveSlot(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      radius: style.corner(10),
      baseColor: ink.withValues(alpha: 0.06),
      hoverColor: ink.withValues(alpha: 0.10),
      pressColor: ink.withValues(alpha: 0.14),
      borderColor: ink.withValues(alpha: 0.06),
      highlightBorderColor: accent,
      highlighted: highlighted,
      hoverScale: 1.0,
      pressScale: 0.985,
      child: Row(
        children: <Widget>[
          SizedBox(width: 24, height: 24, child: Center(child: iconWidget)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
                if (entry.subtitle != null &&
                    entry.subtitle!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1),
                  Text(
                    entry.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 10,
                      color: theme.colors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          TrayActionChip(
            onTap: onCycleTier,
            active: entry.tier == TrayItemTier.shown,
            radius: style.corner(6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            fillColor: ink.withValues(alpha: 0.08),
            hoverFillColor: ink.withValues(alpha: 0.14),
            pressFillColor: ink.withValues(alpha: 0.20),
            activeFillColor: accent.withValues(alpha: 0.18),
            pressScale: 0.92,
            hoverScale: 1.03,
            child: Text(
              tierText,
              style: BarType.caption.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: entry.tier == TrayItemTier.shown
                    ? accent
                    : theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
