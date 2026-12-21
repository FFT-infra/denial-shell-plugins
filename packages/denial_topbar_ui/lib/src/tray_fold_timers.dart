import 'dart:async';

import 'package:denial_design/kit_layer.dart' show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_look_motion.dart' show KitSpringTuning;
import 'package:denial_design/kit_springs.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellTrayFoldState;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'bar_settings.dart';
import 'tray_fold_ops.dart';

const KitSpringTuning trayOpenSpringTuning = KitSpringTuning(285, 0.98);
const KitSpringTuning trayCloseSpringTuning = KitSpringTuning(350, 1.0);

/// Drives expand & always-hidden [KitSpring] targets cleanly on motion changes.
void syncTrayExpandSprings({
  required KitSpring expandSpring,
  required KitSpring alwaysSpring,
  required KitSprings expandSprings,
  required bool wasOpen,
  required bool openNow,
  required bool alwaysNow,
  required bool reduced,
}) {
  expandSpring
    ..tune(openNow ? trayOpenSpringTuning : trayCloseSpringTuning)
    ..target = openNow ? 1.0 : 0.0;
  if (!wasOpen && openNow && alwaysNow) {
    alwaysSpring
      ..target = 1.0
      ..settle();
  } else if (openNow) {
    alwaysSpring
      ..tune(alwaysNow ? trayOpenSpringTuning : trayCloseSpringTuning)
      ..target = alwaysNow ? 1.0 : 0.0;
  } else if (reduced) {
    alwaysSpring
      ..target = 0.0
      ..settle();
  }
  expandSprings.kick(reduceMotion: reduced);
}

/// Computes next `(open, showAlwaysHidden)` flags for an inline handle toggle.
({bool open, bool showAlwaysHidden, bool shouldCollapse})
computeTrayToggleOutcome({
  required bool forceSecondary,
  required bool hasAlways,
  required bool open,
  required bool showAlwaysHidden,
  required bool hiddenEmpty,
}) {
  if (forceSecondary && hasAlways) {
    if (open && showAlwaysHidden) {
      return (open: false, showAlwaysHidden: false, shouldCollapse: true);
    }
    return (open: true, showAlwaysHidden: true, shouldCollapse: false);
  }
  if (open) {
    return (open: false, showAlwaysHidden: false, shouldCollapse: true);
  }
  return (
    open: true,
    showAlwaysHidden: hiddenEmpty && hasAlways,
    shouldCollapse: false,
  );
}

/// Evaluates whether an outside pointer tap should collapse an open inline tray.
bool shouldTrayRehideOnGlobalPointer({
  required PointerEvent event,
  required GlobalKey rootKey,
  required BarSettings settings,
  required bool open,
  required bool popupMode,
  required bool arrangeMode,
  required bool draggingAny,
}) {
  if (event is! PointerDownEvent ||
      !settings.trayAutoRehideOnOutsideClick ||
      !open ||
      popupMode ||
      arrangeMode ||
      draggingAny) {
    return false;
  }
  if (settings.trayRehideStrategy == BarTrayRehideStrategy.timed) return false;
  if (kitOpenPanel.value == 'tray-handle-menu' ||
      kitOpenPanel.value == 'tray-tier-menu') {
    return false;
  }
  final box = rootKey.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return false;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return !rect.contains(event.position);
}

/// Evaluates whether a client window outside click should collapse inline tray.
bool shouldTrayRehideOnOutsidePointer({
  required BarSettings settings,
  required bool open,
  required bool popupMode,
  required bool arrangeMode,
  required bool draggingAny,
}) {
  if (!settings.trayAutoRehideOnOutsideClick ||
      !open ||
      popupMode ||
      arrangeMode ||
      draggingAny ||
      kitOpenPanel.value != null) {
    return false;
  }
  return settings.trayRehideStrategy != BarTrayRehideStrategy.timed;
}

/// Handles tap on a `TrayFoldBar` collapse handle for popup or inline mode.
void dispatchTrayHandleTap({
  required BarSettings settings,
  required bool popupMode,
  required bool popupOpen,
  required ShellTrayFoldState trayState,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required VoidCallback? onPopupTap,
  required void Function({required bool forceSecondary}) onToggleInline,
}) {
  final secMod =
      settings.trayModClickAlwaysHidden && isTrayAlwaysHiddenModifierPressed();
  if (!popupMode) {
    onToggleInline(forceSecondary: secMod);
    return;
  }
  if (secMod &&
      settings.trayEnableAlwaysHidden &&
      alwaysHiddenEntries.isNotEmpty) {
    if (!popupOpen) {
      trayState.setPopupAlwaysHidden(true);
      onPopupTap?.call();
    } else {
      trayState.toggleAlwaysHidden();
    }
    return;
  }
  if (!popupOpen) {
    trayState.setPopupAlwaysHidden(
      hiddenEntries.isEmpty &&
          settings.trayEnableAlwaysHidden &&
          alwaysHiddenEntries.isNotEmpty,
    );
  }
  onPopupTap?.call();
}

/// Handles double-tap on a `TrayFoldBar` collapse handle to reveal Always Hidden.
void dispatchTrayHandleDoubleTap({
  required BarSettings settings,
  required bool popupMode,
  required bool popupOpen,
  required ShellTrayFoldState trayState,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required VoidCallback? onPopupTap,
  required void Function({required bool forceSecondary}) onToggleInline,
}) {
  if (!settings.trayDoubleClickAlwaysHidden ||
      !settings.trayEnableAlwaysHidden ||
      alwaysHiddenEntries.isEmpty) {
    return;
  }
  if (popupMode) {
    if (!popupOpen) {
      trayState.setPopupAlwaysHidden(true);
      onPopupTap?.call();
    } else if (!trayState.popupAlwaysHidden) {
      trayState.toggleAlwaysHidden();
    } else {
      closeKitPanel('tray');
    }
    return;
  }
  onToggleInline(forceSecondary: true);
}

/// Extracts a debounced scroll delta from [event] for tray handle scrolling.
double? readTrayHandleScrollDelta({
  required PointerSignalEvent event,
  required BarSettings settings,
  required bool horizontal,
  required DateTime lastScroll,
  required void Function(DateTime) setLastScroll,
}) {
  if (!settings.trayExpandOnScroll || event is! PointerScrollEvent) {
    return null;
  }
  final delta = horizontal
      ? (event.scrollDelta.dy != 0
            ? event.scrollDelta.dy
            : event.scrollDelta.dx)
      : event.scrollDelta.dy;
  if (delta == 0) return null;
  final now = DateTime.now();
  if (now.difference(lastScroll) < const Duration(milliseconds: 220)) {
    return null;
  }
  setLastScroll(now);
  return delta;
}

/// Manages hover expand/collapse grace timers, auto-hide rehide timers, and
/// debounced handle-scroll actions for `TrayFoldBar`.
class TrayFoldRehideController {
  Timer? _autoHideTimer;
  Timer? _hoverTimer;
  DateTime _lastScroll = DateTime(0);

  void cancelAll() {
    _autoHideTimer?.cancel();
    _hoverTimer?.cancel();
  }

  void cancelAutoHide() => _autoHideTimer?.cancel();

  void cancelHover() => _hoverTimer?.cancel();

  void dispose() => cancelAll();

  void armAutoHide({
    required BarSettings settings,
    required bool open,
    required bool hovered,
    required bool arrangeMode,
    required bool draggingAny,
    required bool Function() canCollapseNow,
    required VoidCallback onCollapse,
  }) {
    _autoHideTimer?.cancel();
    final seconds = settings.collapseAutoSeconds;
    final strategy = settings.trayRehideStrategy;
    if (strategy == BarTrayRehideStrategy.focusedApp && seconds <= 0) return;
    if (!open || seconds <= 0 || hovered || arrangeMode || draggingAny) return;
    if (strategy == BarTrayRehideStrategy.focusedApp) return;
    _autoHideTimer = Timer(Duration(seconds: seconds), () {
      if (canCollapseNow()) onCollapse();
    });
  }

  void handleHoverChanged({
    required bool inside,
    required bool popupMode,
    required bool hoverDrawer,
    required BarSettings settings,
    required bool open,
    required bool arrangeMode,
    required bool draggingAny,
    required bool Function() isStillHovered,
    required bool Function() canCollapseAfterGrace,
    required VoidCallback onOpen,
    required VoidCallback onCollapse,
  }) {
    if (popupMode) return;
    final expandOnHover = hoverDrawer || settings.trayInlineHoverExpand;
    if (!expandOnHover) {
      if (inside) {
        _autoHideTimer?.cancel();
      } else {
        armAutoHide(
          settings: settings,
          open: open,
          hovered: inside,
          arrangeMode: arrangeMode,
          draggingAny: draggingAny,
          canCollapseNow: canCollapseAfterGrace,
          onCollapse: onCollapse,
        );
      }
      return;
    }
    _hoverTimer?.cancel();
    if (inside) {
      _autoHideTimer?.cancel();
      if (!open) {
        final configuredMs = settings.trayHoverDelayMs;
        final delay = Duration(
          milliseconds: configuredMs > 0 ? configuredMs : 40,
        );
        _hoverTimer = Timer(delay, () {
          if (isStillHovered()) onOpen();
        });
      }
    } else if (open && !arrangeMode && !draggingAny) {
      final grace = hoverDrawer
          ? const Duration(milliseconds: 420)
          : const Duration(milliseconds: 360);
      _hoverTimer = Timer(grace, () {
        if (canCollapseAfterGrace()) onCollapse();
      });
    }
  }

  void handleScrollSignal({
    required PointerSignalEvent event,
    required BarSettings settings,
    required bool horizontal,
    required bool popupMode,
    required bool popupOpen,
    required bool open,
    required VoidCallback? onPopupTap,
    required VoidCallback onOpenInline,
    required VoidCallback onCollapseInline,
  }) {
    if (!settings.trayExpandOnScroll || event is! PointerScrollEvent) return;
    final delta = horizontal
        ? (event.scrollDelta.dy != 0
              ? event.scrollDelta.dy
              : event.scrollDelta.dx)
        : event.scrollDelta.dy;
    if (delta == 0) return;
    final now = DateTime.now();
    if (now.difference(_lastScroll) < const Duration(milliseconds: 220)) return;
    _lastScroll = now;
    if (popupMode) {
      if (delta < 0 && !popupOpen) {
        onPopupTap?.call();
      } else if (delta > 0 && popupOpen) {
        closeKitPanel('tray');
      }
      return;
    }
    if (delta < 0) {
      if (!open) onOpenInline();
    } else if (open) {
      onCollapseInline();
    }
  }
}
