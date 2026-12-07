/// Pure-Dart coordinate clamping and lifecycle helpers for panel-scoped
/// Liquid Glass context menus (zero Flutter imports so pure-Dart unit tests
/// run directly under `dart test`).
library;

import 'dart:math' as math;

/// Computed top-left coordinates for a panel-scoped context menu inside its
/// host panel layer.
class PanelContextMenuOrigin {
  const PanelContextMenuOrigin({required this.left, required this.top});

  final double left;
  final double top;
}

/// Clamps a context menu of size ([menuWidth], [menuHeight]) anchored near
/// ([anchorX], [anchorY]) so it stays fully visible inside a scene of size
/// ([sceneWidth], [sceneHeight]) with [margin] breathing room on every edge.
///
/// Prefers opening down-right of the pointer; flips horizontally or vertically
/// when space on the preferred side is insufficient.
PanelContextMenuOrigin clampPanelContextMenuOrigin({
  required double anchorX,
  required double anchorY,
  required double menuWidth,
  required double menuHeight,
  required double sceneWidth,
  required double sceneHeight,
  double margin = 8.0,
  double offsetX = 4.0,
  double offsetY = 4.0,
}) {
  final maxLeft = math.max(margin, sceneWidth - menuWidth - margin);
  final maxTop = math.max(margin, sceneHeight - menuHeight - margin);

  var left = anchorX + offsetX;
  if (left + menuWidth > sceneWidth - margin) {
    final flippedLeft = anchorX - menuWidth - offsetX;
    left = flippedLeft >= margin ? flippedLeft : maxLeft;
  }

  var top = anchorY + offsetY;
  if (top + menuHeight > sceneHeight - margin) {
    final flippedTop = anchorY - menuHeight - offsetY;
    top = flippedTop >= margin ? flippedTop : maxTop;
  }

  return PanelContextMenuOrigin(
    left: left.clamp(margin, maxLeft).toDouble(),
    top: top.clamp(margin, maxTop).toDouble(),
  );
}

/// Tracks open/dismiss lifecycle of a panel-scoped context menu, guaranteeing
/// deterministic teardown whenever the host panel closes, navigates subpages,
/// or receives Escape.
class PanelContextMenuLifecycle<T> {
  T? _active;
  int _generation = 0;

  T? get active => _active;
  bool get isOpen => _active != null;
  int get generation => _generation;

  /// Opens [menu], superseding any previously open menu inside the same host.
  int open(T menu) {
    _active = menu;
    return ++_generation;
  }

  /// Dismisses the active menu if one is open; returns true when state changed.
  bool dismiss() {
    if (_active == null) return false;
    _active = null;
    _generation++;
    return true;
  }

  /// Handles Escape or stepped back: consumes the event when a menu is open.
  bool handleBack() => dismiss();

  /// Tears down any open menu when the hosting panel closes or disposes.
  bool onHostClosed() => dismiss();
}
