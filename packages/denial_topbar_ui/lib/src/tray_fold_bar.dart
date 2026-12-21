import 'dart:async';

import 'package:denial_design/kit_layer.dart' show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellTrayFoldState, shellSurfaceRuntime;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'panels/tray_overflow_grid_popover.dart';
import 'tray_fold_ops.dart';
import 'tray_fold_surface.dart';
import 'tray_fold_timers.dart';

export 'tray_fold_ops.dart';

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
  final GlobalKey _rootKey = GlobalKey();
  final TrayFoldDragSession _drag = TrayFoldDragSession();

  late final AnimationController _arrangePulse;
  late final KitSpring _expandSpring;
  late final KitSpring _alwaysSpring;
  late final KitSprings _expandSprings;
  StreamSubscription<Object?>? _outsideSub;

  bool _open = false;
  bool _lastOpenNow = false;
  bool _lastAlwaysNow = false;
  bool _showAlwaysHidden = false;
  bool _hovered = false;
  bool _shiftDown = false;
  bool _dragModifierDown = false;

  final TrayFoldRehideController _timers = TrayFoldRehideController();

  int _lastToggleRev = 0;
  int _lastAlwaysHiddenRev = 0;
  int _lastFocusRev = 0;
  bool _lastArrangeMode = false;

  ShellTrayFoldState get _trayState =>
      shellSurfaceRuntime.trayState(widget.surfaceId);

  bool get _arrangeMode => _trayState.arrangeMode;

  bool get _isDragRevealing =>
      _drag.isDraggingAny && widget.settings.trayShowAllOnDrag;

  bool get _canDragNow => _arrangeMode || _dragModifierDown;

  bool get _computedOpenNow {
    final inlineExpandable =
        !widget.popupMode || _isDragRevealing || _arrangeMode;
    return inlineExpandable && (_open || _arrangeMode || _isDragRevealing);
  }

  bool get _computedAlwaysNow =>
      widget.settings.trayEnableAlwaysHidden &&
      (_showAlwaysHidden || _isDragRevealing || _arrangeMode);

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

  @override
  void initState() {
    super.initState();
    _arrangePulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _expandSpring = KitSpring(_arrangeMode ? 1.0 : 0.0, trayOpenSpringTuning);
    final initAlways = widget.settings.trayEnableAlwaysHidden && _arrangeMode;
    _alwaysSpring = KitSpring(initAlways ? 1.0 : 0.0, trayOpenSpringTuning);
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
    _drag.pruneItemKeys(
      hiddenEntries: widget.hiddenEntries,
      alwaysHiddenEntries: widget.alwaysHiddenEntries,
      shownEntries: widget.shownEntries,
    );
  }

  @override
  void dispose() {
    _drag.removeGhost();
    _timers.dispose();
    _outsideSub?.cancel();
    _trayState.removeListener(_onTrayStateChanged);
    activeTrayOverflowDrag.removeListener(_onActiveOverflowDragChanged);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    if (_trayState.inlineExpanded) _trayState.setInlineExpanded(false);
    if (_trayState.draggingActive) _trayState.setDraggingActive(false);
    _arrangePulse.dispose();
    _expandSprings.dispose();
    super.dispose();
  }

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
    syncTrayExpandSprings(
      expandSpring: _expandSpring,
      alwaysSpring: _alwaysSpring,
      expandSprings: _expandSprings,
      wasOpen: wasOpen,
      openNow: openNow,
      alwaysNow: alwaysNow,
      reduced: reduced,
    );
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
        (_open || _arrangeMode || _drag.draggingKey != null)) {
      if (_drag.draggingKey != null) _endItemDrag(false);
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
    if (_arrangeMode || _drag.isDraggingAny || _hovered) return;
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
      _timers.cancelAutoHide();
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

  bool get _canCollapseFromTimer =>
      mounted && !_hovered && !_arrangeMode && !_drag.isDraggingAny;

  void _armAutoHide() => _timers.armAutoHide(
    settings: widget.settings,
    open: _open,
    hovered: _hovered,
    arrangeMode: _arrangeMode,
    draggingAny: _drag.isDraggingAny,
    canCollapseNow: () => _canCollapseFromTimer,
    onCollapse: _collapse,
  );

  void _collapse() {
    _timers.cancelAll();
    if (!_open && !_showAlwaysHidden) return;
    setState(() {
      _open = false;
      _showAlwaysHidden = false;
    });
    _syncExpandNow();
  }

  void _toggle({required bool forceSecondary}) {
    _timers.cancelHover();
    final hasAlways =
        widget.settings.trayEnableAlwaysHidden &&
        widget.alwaysHiddenEntries.isNotEmpty;
    final outcome = computeTrayToggleOutcome(
      forceSecondary: forceSecondary,
      hasAlways: hasAlways,
      open: _open,
      showAlwaysHidden: _showAlwaysHidden,
      hiddenEmpty: widget.hiddenEntries.isEmpty,
    );
    if (outcome.shouldCollapse) {
      _collapse();
      return;
    }
    setState(() {
      _open = outcome.open;
      _showAlwaysHidden = outcome.showAlwaysHidden;
    });
    _syncExpandNow();
    _armAutoHide();
  }

  void _onHandleTap() => dispatchTrayHandleTap(
    settings: widget.settings,
    popupMode: widget.popupMode,
    popupOpen: widget.popupOpen,
    trayState: _trayState,
    hiddenEntries: widget.hiddenEntries,
    alwaysHiddenEntries: widget.alwaysHiddenEntries,
    onPopupTap: widget.onPopupTap,
    onToggleInline: _toggle,
  );

  void _onHandleDoubleTap() => dispatchTrayHandleDoubleTap(
    settings: widget.settings,
    popupMode: widget.popupMode,
    popupOpen: widget.popupOpen,
    trayState: _trayState,
    alwaysHiddenEntries: widget.alwaysHiddenEntries,
    onPopupTap: widget.onPopupTap,
    onToggleInline: _toggle,
  );

  void _onHoverChanged(bool inside) {
    if (_hovered == inside) return;
    _hovered = inside;
    if (widget.hoverDrawer ||
        widget.settings.trayDividerStyle == BarTrayDividerStyle.none) {
      setState(() {});
    }
    _timers.handleHoverChanged(
      inside: inside,
      popupMode: widget.popupMode,
      hoverDrawer: widget.hoverDrawer,
      settings: widget.settings,
      open: _open,
      arrangeMode: _arrangeMode,
      draggingAny: _drag.isDraggingAny,
      isStillHovered: () => mounted && _hovered,
      canCollapseAfterGrace: () => _canCollapseFromTimer,
      onOpen: () {
        setState(() => _open = true);
        _syncExpandNow();
      },
      onCollapse: _collapse,
    );
  }

  void _onScrollHandle(PointerSignalEvent event) => _timers.handleScrollSignal(
    event: event,
    settings: widget.settings,
    horizontal: widget.horizontal,
    popupMode: widget.popupMode,
    popupOpen: widget.popupOpen,
    open: _open,
    onPopupTap: widget.onPopupTap,
    onOpenInline: () {
      setState(() => _open = true);
      _syncExpandNow();
      _armAutoHide();
    },
    onCollapseInline: _collapse,
  );

  void _onOutsidePointer() {
    if (!mounted) return;
    if (shouldTrayRehideOnOutsidePointer(
      settings: widget.settings,
      open: _open,
      popupMode: widget.popupMode,
      arrangeMode: _arrangeMode,
      draggingAny: _drag.isDraggingAny,
    )) {
      _collapse();
    }
  }

  void _onGlobalPointer(PointerEvent event) {
    _trayState.setLastPointerGlobal(event.position.dx, event.position.dy);
    if (!mounted) return;
    if (shouldTrayRehideOnGlobalPointer(
      event: event,
      rootKey: _rootKey,
      settings: widget.settings,
      open: _open,
      popupMode: widget.popupMode,
      arrangeMode: _arrangeMode,
      draggingAny: _drag.isDraggingAny,
    )) {
      _collapse();
    }
  }

  void _startItemDrag(TrayFoldEntry entry, Offset globalPos) {
    if (!_canDragNow) return;
    _timers.cancelAll();
    late ({bool open, bool showAlwaysHidden}) next;
    setState(() {
      next = _drag.startItemDrag(
        context: context,
        entry: entry,
        globalPos: globalPos,
        horizontal: widget.horizontal,
        open: _open,
        arrangeMode: _arrangeMode,
        isDragRevealing: _isDragRevealing,
        showAlwaysHidden: _showAlwaysHidden,
        popupOpen: widget.popupOpen,
        settings: widget.settings,
        trayState: _trayState,
        alwaysHiddenEntries: widget.alwaysHiddenEntries,
        hiddenEntries: widget.hiddenEntries,
        shownEntries: widget.shownEntries,
      );
      _open = next.open;
      _showAlwaysHidden = next.showAlwaysHidden;
    });
    _syncExpandNow();
  }

  void _updateItemDrag(Offset globalPos) {
    if (_drag.draggingKey == null) return;
    setState(() {
      _drag.updateItemDrag(
        context: context,
        globalPos: globalPos,
        horizontal: widget.horizontal,
        open: _open,
        arrangeMode: _arrangeMode,
        isDragRevealing: _isDragRevealing,
        showAlwaysHidden: _showAlwaysHidden,
        settings: widget.settings,
        alwaysHiddenEntries: widget.alwaysHiddenEntries,
        hiddenEntries: widget.hiddenEntries,
        shownEntries: widget.shownEntries,
      );
    });
  }

  void _endItemDrag(bool commit) {
    final wasShowingAlways =
        widget.settings.trayEnableAlwaysHidden &&
        (_showAlwaysHidden || _isDragRevealing || _arrangeMode);
    setState(() {
      _drag.finishItemDrag(
        ref,
        commit: commit,
        wasShowingAlways: wasShowingAlways,
        settings: widget.settings,
        trayState: _trayState,
        alwaysHiddenEntries: widget.alwaysHiddenEntries,
        hiddenEntries: widget.hiddenEntries,
        shownEntries: widget.shownEntries,
      );
      if (widget.popupMode && !_arrangeMode) {
        _open = false;
        _showAlwaysHidden = false;
      }
    });
    _syncExpandNow();
    _armAutoHide();
  }

  void _startDividerDrag({required bool alwaysHiddenBoundary}) {
    _timers.cancelAll();
    setState(() {
      _drag.startDividerDrag(alwaysHiddenBoundary: alwaysHiddenBoundary);
    });
  }

  void _updateDividerDrag(Offset delta) {
    _drag.stepDividerDrag(
      ref,
      delta: delta,
      horizontal: widget.horizontal,
      alwaysHiddenEntries: widget.alwaysHiddenEntries,
      hiddenEntries: widget.hiddenEntries,
      shownEntries: widget.shownEntries,
    );
  }

  void _endDividerDrag() {
    if (!_drag.draggingDivider && !_drag.draggingAlwaysDivider) return;
    setState(_drag.clearDividerDrag);
    _armAutoHide();
  }

  void _openHandleMenu(Offset globalPos) => openTrayBarHandleMenu(
    ref: ref,
    settings: widget.settings,
    globalPosition: globalPos,
    popupMode: widget.popupMode,
    popupOpen: widget.popupOpen,
    open: _open,
    showAlwaysHidden: _showAlwaysHidden,
    popupAlwaysHidden: _trayState.popupAlwaysHidden,
    horizontal: widget.horizontal,
    hiddenEntries: widget.hiddenEntries,
    alwaysHiddenEntries: widget.alwaysHiddenEntries,
    onPopupTap: widget.onPopupTap,
    onToggleInline: () => _toggle(forceSecondary: false),
    onToggleInlineAlwaysHidden: () => _toggle(forceSecondary: true),
    onEnablePopupAlwaysHidden: () => _trayState.setPopupAlwaysHidden(true),
    onTogglePopupAlwaysHidden: _trayState.toggleAlwaysHidden,
    onOpenSettings: widget.onOpenSettings,
  );

  @override
  Widget build(BuildContext context) {
    final hasFolded =
        widget.hiddenEntries.isNotEmpty ||
        (widget.settings.trayEnableAlwaysHidden &&
            widget.alwaysHiddenEntries.isNotEmpty);
    final inlineExpandable =
        !widget.popupMode || _isDragRevealing || _arrangeMode;
    final showInlineControls =
        (widget.showCollapseControls || _isDragRevealing || _arrangeMode) &&
        inlineExpandable &&
        (hasFolded ||
            _arrangeMode ||
            _isDragRevealing ||
            widget.settings.collapseItems);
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

    final absorbChild = _arrangeMode || _dragModifierDown || _shiftDown;
    return buildTrayFoldBarShell(
      rootKey: _rootKey,
      horizontal: widget.horizontal,
      crossExtent: widget.crossExtent,
      spacing: widget.spacing,
      ink: widget.ink,
      settings: widget.settings,
      hostEdge: widget.hostEdge,
      alwaysHiddenEntries: widget.alwaysHiddenEntries,
      hiddenEntries: widget.hiddenEntries,
      shownEntries: widget.shownEntries,
      drag: _drag,
      expandSprings: _expandSprings,
      expandSpring: _expandSpring,
      alwaysSpring: _alwaysSpring,
      arrangePulse: _arrangePulse,
      open: _open,
      openNow: openNow,
      alwaysNow: alwaysNow,
      popupMode: widget.popupMode,
      popupOpen: widget.popupOpen,
      popupAnchorKey: widget.popupAnchorKey,
      showAlwaysHidden: _showAlwaysHidden,
      hovered: _hovered,
      hoverDrawer: widget.hoverDrawer,
      arrangeMode: _arrangeMode,
      dragModifierDown: _dragModifierDown,
      isDragRevealing: _isDragRevealing,
      canDrag: _canDragNow,
      absorbChild: absorbChild,
      hasFolded: hasFolded,
      showPopupButton: showPopupButton,
      showInlineControls: showInlineControls,
      onHandleTap: _onHandleTap,
      onHandleDoubleTap: _onHandleDoubleTap,
      onArmAutoHide: _armAutoHide,
      onHoverChanged: _onHoverChanged,
      onStartDrag: _startItemDrag,
      onUpdateDrag: _updateItemDrag,
      onEndDrag: _endItemDrag,
      onScrollHandle: _onScrollHandle,
      onOpenHandleMenu: _openHandleMenu,
      onStartDividerDrag: _startDividerDrag,
      onUpdateDividerDrag: _updateDividerDrag,
      onEndDividerDrag: _endDividerDrag,
    );
  }
}
