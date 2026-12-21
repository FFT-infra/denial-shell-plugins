import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show KitLayer, isKitDialogOpen;
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput, PanelEdge;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/shell_desktop_widgets_store.dart';
import '../surface/shell_manifest_work_area.dart' show BarSideEdge;
import '../surface/shell_toast_host.dart';
import 'desktop_edit_drawer.dart';
import 'desktop_edit_micro_inspector.dart';
import 'desktop_edit_profile_bar.dart';
import 'desktop_edit_snapshot_io.dart';
import 'desktop_edit_studio_bar.dart';

/// KDE Plasma-inspired free-canvas Live Desktop Edit Mode overlay across
/// Top Bar, Dynamic Island, Dock, Bar Modules, and Desktop Layer Widgets.
///
/// Automatically reveals the desktop canvas on entry (and restores windows on
/// exit), supports direct drag-to-any-edge relocation for Top Bar and Dock,
/// contextual in-place surface toolbars, a non-blocking draggable Component
/// Drawer for Desktop Widgets and Bar Modules, and peaceful coexistence with
/// the non-modal Settings floating window.
class DesktopEditOverlay extends ConsumerStatefulWidget {
  const DesktopEditOverlay({
    required this.settings,
    required this.services,
    required this.effectiveBarSide,
    required this.barHeight,
    required this.onOpenSettings,
    required this.onClose,
    this.isMainOutput = true,
    super.key,
  });

  final BarSettings settings;
  final ShellServices services;
  final PanelEdge effectiveBarSide;
  final double barHeight;
  final void Function({required String page, String? tab}) onOpenSettings;
  final VoidCallback onClose;
  final bool isMainOutput;

  @override
  ConsumerState<DesktopEditOverlay> createState() => _DesktopEditOverlayState();
}

class _DesktopEditOverlayState extends ConsumerState<DesktopEditOverlay> {
  late final KitDesktopEditHistory _history;
  bool _autoRevealedDesktop = false;
  bool _lastDesktopVisible = false;
  bool _drawerOpen = false;
  DesktopEditDrawerTab _drawerTab = DesktopEditDrawerTab.widgets;
  bool _toolbarVisible = false;
  bool _onlyCurrentOutput = false;
  Offset _canvasBarOffset = Offset.zero;

  String? _draggingKind; // 'bar' | 'dock'
  KitEditSnapEdge? _hoverSnapEdge;
  bool _applyingSnapshot = false;
  Timer? _recordDebounceTimer;
  ({
    BarSettings? nextBar,
    KitBarMode? nextBarMode,
    bool? nextDockEnabled,
    Map<String, Object?>? dockPatch,
  })?
  _pendingRecord;

  bool get _draggingSurface => _draggingKind != null;

  @override
  void initState() {
    super.initState();
    _history = KitDesktopEditHistory(
      _captureSnapshot(ref.read(barSettingsProvider).value ?? widget.settings),
    );
    _bindListeners(listen: true);
    if (widget.isMainOutput) {
      final initialSel = kitDesktopEditSelected.value;
      _toolbarVisible =
          initialSel == 'bar' || initialSel == 'island' || initialSel == 'dock';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        KitLayer.of(context).interceptBack?.call(_handleEscapeStep);
        final currentlyVisible = ref.read(widget.services.desktopVisible);
        _lastDesktopVisible = currentlyVisible;
        if (!currentlyVisible) {
          _autoRevealedDesktop = true;
          _lastDesktopVisible = true;
          widget.services.toggleDesktop();
        }
      });
    }
  }

  @override
  void dispose() {
    _recordDebounceTimer?.cancel();
    _recordDebounceTimer = null;
    _pendingRecord = null;
    _bindListeners(listen: false);
    _restoreDesktopIfNeeded();
    if (widget.isMainOutput) {
      kitDesktopEditSelected.value = '';
    }
    activeDesktopInlineEditorId.value = null;
    activeDesktopSnapGuides.value = const [];
    activeDesktopGroupDrag.value = null;
    clearDesktopWidgetSelection();
    super.dispose();
  }

  void _restoreDesktopIfNeeded() {
    if (!_autoRevealedDesktop) return;
    _autoRevealedDesktop = false;
    if (_lastDesktopVisible) {
      _lastDesktopVisible = false;
      widget.services.toggleDesktop();
    }
  }

  void _bindListeners({required bool listen}) {
    void bind(Listenable l, VoidCallback cb) =>
        listen ? l.addListener(cb) : l.removeListener(cb);
    void bindMod<T>(dynamic store, VoidCallback cb) =>
        listen ? store.addListener(cb) : store.removeListener(cb);

    bind(kitDesktopEditSelected, _onSelectionChanged);
    bind(desktopEditGridEnabled, _onExternalChange);
    bind(selectedDesktopWidgetIds, _onExternalChange);
    bindMod(shellLayoutProfiles, _onExternalChange);

    bindMod(shellSurfaceRuntime.dockRuntime(), _onAnyLayoutMutation);
    bindMod(shellSurfaceRuntime.barModeState, _onAnyLayoutMutation);
    bindMod(shellSurfaceInstances, _onAnyLayoutMutation);
    bind(kitDockEnabled, _onAnyLayoutMutation);
    bind(kitMonitorSyncEnabled, _onAnyLayoutMutation);
    bind(kitBarMonitorScope, _onAnyLayoutMutation);
    bind(kitBarMonitorOverrides, _onAnyLayoutMutation);
    bind(kitDockMonitorOverrides, _onAnyLayoutMutation);
    bind(kitIslandMonitorOverrides, _onAnyLayoutMutation);
    bind(kitSurfaceMode, _onAnyLayoutMutation);
    bind(kitPanelStyle, _onAnyLayoutMutation);
    bind(kitWidgetStyle, _onAnyLayoutMutation);
    bind(kitGlassPreset, _onAnyLayoutMutation);
    bind(kitGlassFrost, _onAnyLayoutMutation);
    bind(kitGlassRefraction, _onAnyLayoutMutation);
    bind(kitGlassRim, _onAnyLayoutMutation);
    bind(kitGlassBlur, _onAnyLayoutMutation);
    bind(kitGlassConvexity, _onAnyLayoutMutation);
    bind(kitGlassDispersion, _onAnyLayoutMutation);
    bind(kitGlassSaturation, _onAnyLayoutMutation);
    bind(kitGlassFollowSystem, _onAnyLayoutMutation);
    bind(kitGlassSurfaces, _onAnyLayoutMutation);
    bind(userDesktopWidgets, _onAnyLayoutMutation);
    bind(desktopSurfaceGeoVersion, _onAnyLayoutMutation);
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
  }

  void _onSelectionChanged() {
    if (!mounted) return;
    final sel = kitDesktopEditSelected.value;
    setState(() {
      _toolbarVisible = sel == 'bar' || sel == 'island' || sel == 'dock';
    });
  }

  void _onAnyLayoutMutation() {
    if (!_applyingSnapshot) {
      _recordMutation();
    } else if (mounted) {
      setState(() {});
    }
  }

  KitDesktopEditSnapshot _captureSnapshot(
    BarSettings settings, {
    KitBarMode? barModeOverride,
    bool? dockEnabledOverride,
    Map<String, Object?>? dockPatch,
  }) => captureDesktopEditSnapshot(
    settings,
    barModeOverride: barModeOverride,
    dockEnabledOverride: dockEnabledOverride,
    dockPatch: dockPatch,
  );

  void _applySnapshot(KitDesktopEditSnapshot snap) {
    _recordDebounceTimer?.cancel();
    _recordDebounceTimer = null;
    _pendingRecord = null;
    _applyingSnapshot = true;
    try {
      applyDesktopEditSnapshot(ref, snap);
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _applyingSnapshot = false;
        if (mounted) setState(() {});
      });
      if (mounted) setState(() {});
    }
  }

  void _flushPendingRecord() {
    _recordDebounceTimer?.cancel();
    _recordDebounceTimer = null;
    final pending = _pendingRecord;
    _pendingRecord = null;
    if (pending == null || _applyingSnapshot) return;
    final bar =
        pending.nextBar ?? ref.read(barSettingsProvider).value ?? widget.settings;
    _history.record(
      _captureSnapshot(
        bar,
        barModeOverride: pending.nextBarMode,
        dockEnabledOverride: pending.nextDockEnabled,
        dockPatch: pending.dockPatch,
      ),
    );
    if (mounted) setState(() {});
  }

  void _recordMutation({
    BarSettings? nextBar,
    KitBarMode? nextBarMode,
    bool? nextDockEnabled,
    Map<String, Object?>? dockPatch,
  }) {
    if (_applyingSnapshot || !widget.isMainOutput) return;
    _pendingRecord = (
      nextBar: nextBar ?? _pendingRecord?.nextBar,
      nextBarMode: nextBarMode ?? _pendingRecord?.nextBarMode,
      nextDockEnabled: nextDockEnabled ?? _pendingRecord?.nextDockEnabled,
      dockPatch: dockPatch ?? _pendingRecord?.dockPatch,
    );
    _recordDebounceTimer?.cancel();
    _recordDebounceTimer = Timer(
      const Duration(milliseconds: 350),
      _flushPendingRecord,
    );
  }

  void _undo() {
    _flushPendingRecord();
    final prev = _history.undo();
    if (prev != null) _applySnapshot(prev);
  }

  void _redo() {
    _flushPendingRecord();
    final next = _history.redo();
    if (next != null) _applySnapshot(next);
  }

  void _saveBar(BarSettings Function(BarSettings) change) {
    final current = ref.read(barSettingsProvider).value ?? widget.settings;
    final next = change(current);
    ref.read(barSettingsProvider.notifier).save(change);
    _recordMutation(nextBar: next);
  }

  void _applyDock(Map<String, Object?> patch) {
    shellSurfaceRuntime.dockRuntime().apply(patch);
    _recordMutation(dockPatch: patch);
  }

  void _snapSurfaceTo(String kind, KitEditSnapEdge edge) {
    if (kind == 'dock') {
      final resolved = edge == KitEditSnapEdge.top
          ? KitEditSnapEdge.bottom
          : edge;
      _applyDock(<String, Object?>{'position': resolved.name});
    } else {
      final side = switch (edge) {
        KitEditSnapEdge.top => BarSide.top,
        KitEditSnapEdge.bottom => BarSide.bottom,
        KitEditSnapEdge.left => BarSide.left,
        KitEditSnapEdge.right => BarSide.right,
      };
      _saveBar((s) => s.copyWith(barSide: side));
    }
  }

  KitEditSnapEdge _resolveDragEdge(String kind, Offset globalPosition) {
    final size = MediaQuery.sizeOf(context);
    var edge = kitSnapEdgeFromPoint(
      x: globalPosition.dx,
      y: globalPosition.dy,
      width: size.width,
      height: size.height,
    );
    if (kind == 'dock' && edge == KitEditSnapEdge.top) {
      final nx = (globalPosition.dx / math.max(1.0, size.width))
          .clamp(0.0, 1.0)
          .toDouble();
      if (nx < 0.25) {
        edge = KitEditSnapEdge.left;
      } else if (nx > 0.75) {
        edge = KitEditSnapEdge.right;
      } else {
        edge = KitEditSnapEdge.bottom;
      }
    }
    return edge;
  }

  void _beginEdgeDrag(String kind, DragStartDetails d) {
    kitDesktopEditSelected.value = kind;
    setState(() {
      _draggingKind = kind;
      _hoverSnapEdge = _resolveDragEdge(kind, d.globalPosition);
    });
  }

  void _updateEdgeDrag(String kind, DragUpdateDetails d) {
    if (_draggingKind != kind) return;
    final next = _resolveDragEdge(kind, d.globalPosition);
    if (next != _hoverSnapEdge) {
      setState(() => _hoverSnapEdge = next);
    }
  }

  void _endEdgeDrag(String kind) {
    final edge = _hoverSnapEdge;
    setState(() {
      _draggingKind = null;
      _hoverSnapEdge = null;
      _toolbarVisible = true;
    });
    if (edge != null) _snapSurfaceTo(kind, edge);
  }

  void _cancelEdgeDrag() {
    if (_draggingKind == null) return;
    setState(() {
      _draggingKind = null;
      _hoverSnapEdge = null;
    });
  }

  void _openCoexistingSettings({required String page, String? tab}) {
    // Stage 1 made Settings a non-modal draggable floating window, so keep
    // Live Desktop Edit Mode open side-by-side for true live preview.
    widget.onOpenSettings(page: page, tab: tab);
  }

  void _revertChanges() {
    _flushPendingRecord();
    if (!_history.isDirty) return;
    final base = _history.revertToBaseline();
    if (base != null) _applySnapshot(base);
    shellToastStore.show(
      title: kitTr(context, 'Reverted layout changes'),
      icon: 'arrow.uturn.backward',
    );
  }

  void _finishAndClose() {
    _flushPendingRecord();
    _restoreDesktopIfNeeded();
    widget.onClose();
  }

  void _deleteSelectedWithUndo() {
    final ids = Set<String>.of(selectedDesktopWidgetIds.value);
    if (ids.isEmpty) return;
    removeDesktopWidgets(ids);
    _recordMutation();
    shellToastStore.show(
      title: kitTr(context, 'Removed {} desktop widget(s)', '${ids.length}'),
      icon: 'trash',
      actionLabel: kitTr(context, 'Undo'),
      onAction: _undo,
    );
  }

  bool _isEditableTextFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Stepped Escape handler: closes inline editor -> drawer -> active selection
  /// before exiting Edit Mode cleanly (keeping work intact; explicit Revert
  /// restores baseline).
  bool _handleEscapeStep() {
    if (isKitDialogOpen(kitSettingsKey)) return false;
    if (_draggingSurface) {
      _cancelEdgeDrag();
      return true;
    }
    if (activeDesktopInlineEditorId.value != null) {
      activeDesktopInlineEditorId.value = null;
      return true;
    }
    if (_drawerOpen) {
      setState(() => _drawerOpen = false);
      return true;
    }
    if (_toolbarVisible || kitDesktopEditSelected.value.isNotEmpty) {
      kitDesktopEditSelected.value = '';
      setState(() => _toolbarVisible = false);
      return true;
    }
    if (selectedDesktopWidgetIds.value.isNotEmpty) {
      clearDesktopWidgetSelection();
      return true;
    }
    _finishAndClose();
    return true;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (isKitDialogOpen(kitSettingsKey)) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      return _handleEscapeStep()
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (_isEditableTextFocused()) return KeyEventResult.ignored;

    final mod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.tab && !mod) {
      const order = <String>['bar', 'dock', ''];
      final idx = order.indexOf(kitDesktopEditSelected.value);
      final nextIdx = shift
          ? (idx <= 0 ? order.length - 1 : idx - 1)
          : (idx + 1) % order.length;
      kitDesktopEditSelected.value = order[nextIdx];
      return KeyEventResult.handled;
    }
    if (mod && key == LogicalKeyboardKey.keyZ) {
      shift ? _redo() : _undo();
      return KeyEventResult.handled;
    }
    if (mod && key == LogicalKeyboardKey.keyY) {
      _redo();
      return KeyEventResult.handled;
    }
    if (mod && key == LogicalKeyboardKey.keyC) {
      copySelectedDesktopWidgets();
      return KeyEventResult.handled;
    }
    if (mod && key == LogicalKeyboardKey.keyV) {
      pasteDesktopWidgets();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace) &&
        selectedDesktopWidgetIds.value.isNotEmpty) {
      _deleteSelectedWithUndo();
      return KeyEventResult.handled;
    }
    final step = shift ? 8.0 : 1.0;
    if (selectedDesktopWidgetIds.value.isNotEmpty) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        nudgeSelectedDesktopWidgets(-step, 0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        nudgeSelectedDesktopWidgets(step, 0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        nudgeSelectedDesktopWidgets(0, -step);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        nudgeSelectedDesktopWidgets(0, step);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Widget _buildSnapZone(
    BuildContext context,
    KitEditSnapEdge edge,
    Color accent,
  ) {
    final theme = context.shellTheme;
    final active = _hoverSnapEdge == edge;
    final horiz = edge == KitEditSnapEdge.top || edge == KitEditSnapEdge.bottom;
    final targetLabel = _draggingKind == 'dock'
        ? kitTr(context, 'Dock')
        : kitTr(context, 'Bar');
    final edgeLabel = switch (edge) {
      KitEditSnapEdge.top => kitTr(context, 'Snap Top'),
      KitEditSnapEdge.bottom => kitTr(context, 'Snap Bottom'),
      KitEditSnapEdge.left => kitTr(context, 'Snap Left'),
      KitEditSnapEdge.right => kitTr(context, 'Snap Right'),
    };
    return Positioned(
      top: edge == KitEditSnapEdge.top ? 12 : (horiz ? null : 84),
      bottom: edge == KitEditSnapEdge.bottom ? 12 : (horiz ? null : 84),
      left: edge == KitEditSnapEdge.left ? 12 : (horiz ? 120 : null),
      right: edge == KitEditSnapEdge.right ? 12 : (horiz ? 120 : null),
      height: horiz ? 48 : null,
      width: horiz ? null : 68,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: active ? 0.34 : 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: accent.withValues(alpha: active ? 0.95 : 0.44),
              width: active ? 2.4 : 1.2,
            ),
          ),
          child: Text(
            active ? '$targetLabel: $edgeLabel' : edgeLabel,
            textAlign: TextAlign.center,
            style: KitSettingsType.caption(
              context,
              color: active ? const Color(0xffffffff) : theme.colors.textPrimary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _buildSurfaceHandle({
    required String kind,
    required String label,
    required IconData icon,
    required bool selected,
    required double? top,
    required double? bottom,
    required double? left,
    required double? right,
  }) => Positioned(
    top: top,
    bottom: bottom,
    left: left,
    right: right,
    child: ShellInputRegion(
      debugLabel: 'Desktop Edit Handle ($kind)',
      child: DesktopEditSurfaceHandleChip(
        label: label,
        icon: icon,
        selected: selected,
        onTap: () {
          if (kitDesktopEditSelected.value == kind && _toolbarVisible) {
            kitDesktopEditSelected.value = '';
            setState(() => _toolbarVisible = false);
          } else {
            kitDesktopEditSelected.value = kind;
            setState(() => _toolbarVisible = true);
          }
        },
        onEdgeDragStart: (d) => _beginEdgeDrag(kind, d),
        onEdgeDragUpdate: (d) => _updateEdgeDrag(kind, d),
        onEdgeDragEnd: (_) => _endEdgeDrag(kind),
        onEdgeDragCancel: _cancelEdgeDrag,
      ),
    ),
  );

  Widget _buildContextualToolbar({
    required BuildContext context,
    required String activeKind,
    required BarSettings liveSettings,
    required PanelEdge liveSide,
    required double liveBarHeight,
    required String dockPosName,
    required Map<String, Object?> dockLayout,
    required double dockIconSize,
    required double drawerLeftClearance,
    required double drawerRightClearance,
  }) {
    final toolbar = ShellInputRegion(
      debugLabel: 'Desktop Edit Context Toolbar ($activeKind)',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: DesktopEditSurfaceToolbar(
          selectionKind: activeKind,
          barEdge: liveSide,
          barShape: liveSettings.shape,
          barHeight: liveBarHeight,
          islandVisible: liveSettings.islandEnabled,
          islandHoverExpand: liveSettings.islandHoverPeek,
          dockEnabled: kitDockEnabled.value,
          dockPosition: dockPosName,
          dockVisibility: (dockLayout['visibility'] as String?) ?? 'always',
          dockShape: (dockLayout['shape'] as String?) ?? 'floating',
          dockIconSize: dockIconSize,
          selectedWidgetCount: selectedDesktopWidgetIds.value.length,
          gridEnabled: desktopEditGridEnabled.value,
          onBarEdgeChanged: (edge) {
            final snap = switch (edge) {
              PanelEdge.top || PanelEdge.hidden => KitEditSnapEdge.top,
              PanelEdge.bottom => KitEditSnapEdge.bottom,
              PanelEdge.left => KitEditSnapEdge.left,
              PanelEdge.right => KitEditSnapEdge.right,
            };
            _snapSurfaceTo('bar', snap);
          },
          onBarShapeChanged: (shape) => _saveBar((s) => s.copyWith(shape: shape)),
          onBarHeightChanged: (h) => _saveBar((s) => s.copyWith(barHeight: () => h)),
          onToggleIsland: (v) => _saveBar((s) => s.copyWith(islandEnabled: v)),
          onToggleIslandHover: (v) =>
              _saveBar((s) => s.copyWith(islandHoverPeek: v)),
          onOpenBarModulesDrawer: () => setState(() {
            _drawerOpen = true;
            _drawerTab = DesktopEditDrawerTab.barModules;
          }),
          onToggleDock: (v) {
            kitDockEnabled.value = v;
            _recordMutation(nextDockEnabled: v);
          },
          onDockPositionChanged: (pos) =>
              _applyDock(<String, Object?>{'position': pos}),
          onDockShapeChanged: (sh) => _applyDock(<String, Object?>{'shape': sh}),
          onDockVisibilityChanged: (vis) =>
              _applyDock(<String, Object?>{'visibility': vis}),
          onDockIconSizeChanged: (sz) =>
              _applyDock(<String, Object?>{'iconSize': sz}),
          onToggleGrid: () =>
              setDesktopEditGridEnabled(!desktopEditGridEnabled.value),
          onDuplicateSelectedWidgets: () {
            copySelectedDesktopWidgets();
            pasteDesktopWidgets();
          },
          onDeleteSelectedWidgets: _deleteSelectedWithUndo,
          onEdgeDragStart: (d) =>
              _beginEdgeDrag(activeKind == 'dock' ? 'dock' : 'bar', d),
          onEdgeDragUpdate: (d) =>
              _updateEdgeDrag(activeKind == 'dock' ? 'dock' : 'bar', d),
          onEdgeDragEnd: (_) =>
              _endEdgeDrag(activeKind == 'dock' ? 'dock' : 'bar'),
          onEdgeDragCancel: _cancelEdgeDrag,
          onOpenMoreSettings: () => _openCoexistingSettings(
            page: activeKind == 'dock'
                ? 'dock'
                : activeKind == 'widgets'
                ? 'desktop'
                : 'bar',
            tab: activeKind == 'island' ? 'island' : null,
          ),
          onClose: () {
            if (activeKind == 'widgets') {
              clearDesktopWidgetSelection();
            } else {
              kitDesktopEditSelected.value = '';
            }
            setState(() => _toolbarVisible = false);
          },
        ),
      ),
    );

    if (activeKind == 'dock') {
      final dockThick = dockIconSize + 38.0;
      if (dockPosName == 'left') {
        return Positioned(
          left: dockThick + 12,
          top: 96,
          bottom: 96,
          child: Center(child: toolbar),
        );
      }
      if (dockPosName == 'right') {
        return Positioned(
          right: dockThick + 12,
          top: 96,
          bottom: 96,
          child: Center(child: toolbar),
        );
      }
      return Positioned(
        bottom: dockThick + 12,
        left: 16 + drawerLeftClearance,
        right: 16 + drawerRightClearance,
        child: Center(child: toolbar),
      );
    }

    if (activeKind == 'widgets') {
      return Positioned(
        bottom: 96,
        left: 16 + drawerLeftClearance,
        right: 16 + drawerRightClearance,
        child: Center(child: toolbar),
      );
    }

    // 'bar' or 'island': anchor directly adjacent to the active bar edge.
    if (liveSide == PanelEdge.bottom) {
      return Positioned(
        bottom: liveBarHeight + 16,
        left: 16 + drawerLeftClearance,
        right: 16 + drawerRightClearance,
        child: Center(child: toolbar),
      );
    }
    if (liveSide == PanelEdge.left) {
      return Positioned(
        left: liveBarHeight + 16,
        top: 84,
        bottom: 84,
        child: Center(child: toolbar),
      );
    }
    if (liveSide == PanelEdge.right) {
      return Positioned(
        right: liveBarHeight + 16,
        top: 84,
        bottom: 84,
        child: Center(child: toolbar),
      );
    }
    return Positioned(
      top: liveBarHeight + 68,
      left: 16 + drawerLeftClearance,
      right: 16 + drawerRightClearance,
      child: Center(child: toolbar),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isMainOutput) {
      return SizedBox.expand(
        child: Focus(
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: const SizedBox.shrink(),
        ),
      );
    }
    ref.listen<AsyncValue<BarSettings>>(barSettingsProvider, (_, next) {
      if (!_applyingSnapshot && next.hasValue) {
        _recordMutation(nextBar: next.value);
      }
    });

    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final screen = MediaQuery.sizeOf(context);
    final liveSettings = ref.watch(barSettingsProvider).value ?? widget.settings;
    final liveSide = liveSettings.barSide.resolve(widget.effectiveBarSide);
    final liveBarHeight = liveSettings.barHeight ?? widget.barHeight;
    final desktopRevealed = ref.watch(widget.services.desktopVisible);
    _lastDesktopVisible = desktopRevealed;

    final dock = shellSurfaceRuntime.dockRuntime();
    final dockLayout = dock.layout ?? const <String, Object?>{};
    final dockExtras = dock.extras;
    final dockPosName = (dockExtras['position'] as String?) ?? 'bottom';
    final dockIconSize = (dockExtras['iconSize'] as num?)?.toDouble() ?? 42.0;

    final layouts =
        ref.watch(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[];
    final availableOutputs = <String>[
      for (final o in layouts)
        if (!o.inputOnly) o.name,
    ];
    final primaryOutputName = availableOutputs.isNotEmpty
        ? availableOutputs.first
        : 'primary';

    final selected = kitDesktopEditSelected.value;
    final multiWidgetsSelected = selectedDesktopWidgetIds.value.length > 1;
    final activeToolbarKind =
        _toolbarVisible && (selected == 'bar' || selected == 'island' || selected == 'dock')
        ? selected
        : (multiWidgetsSelected ? 'widgets' : null);

    final drawerOnRight = liveSide == PanelEdge.left || dockPosName == 'left';
    final drawerLeftClearance = _drawerOpen && !drawerOnRight ? 336.0 : 0.0;
    final drawerRightClearance = _drawerOpen && drawerOnRight ? 336.0 : 0.0;
    final topAnchor = liveSide == PanelEdge.top ? liveBarHeight + 12 : 16.0;
    final bottomAnchor = liveSide == PanelEdge.bottom
        ? liveBarHeight + 12
        : (kitDockEnabled.value && dockPosName == 'bottom'
              ? dockIconSize + 40.0
              : 16.0);

    final snapEdges = _draggingKind == 'dock'
        ? const <KitEditSnapEdge>[
            KitEditSnapEdge.bottom,
            KitEditSnapEdge.left,
            KitEditSnapEdge.right,
          ]
        : KitEditSnapEdge.values;

    final settingsOpen = isKitDialogOpen(kitSettingsKey);

    return SizedBox.expand(
      child: Focus(
        autofocus: !settingsOpen,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: <Widget>[
            if (_draggingSurface)
              for (final e in snapEdges) _buildSnapZone(context, e, accent),
            // Compact draggable Canvas Action Pill.
            Positioned(
              top: topAnchor,
              left: 16 + drawerLeftClearance,
              right: 16 + drawerRightClearance,
              child: Center(
                child: Transform.translate(
                  offset: _canvasBarOffset,
                  child: ShellInputRegion(
                    debugLabel: 'Desktop Edit Canvas Bar',
                    keyboardPolicy: settingsOpen
                        ? ShellKeyboardPolicy.none
                        : ShellKeyboardPolicy.capture,
                    child: DesktopEditCanvasBar(
                      drawerOpen: _drawerOpen,
                      gridEnabled: desktopEditGridEnabled.value,
                      desktopRevealed: desktopRevealed,
                      multiOutput: availableOutputs.length > 1,
                      scopeOutputName: primaryOutputName,
                      onlyCurrentOutput: _onlyCurrentOutput,
                      canUndo: _history.canUndo,
                      canRedo: _history.canRedo,
                      isDirty: _history.isDirty,
                      onToggleDrawer: () =>
                          setState(() => _drawerOpen = !_drawerOpen),
                      onToggleGrid: () => setDesktopEditGridEnabled(
                        !desktopEditGridEnabled.value,
                      ),
                      onToggleDesktopPeek: () {
                        widget.services.toggleDesktop();
                      },
                      onToggleScope: () => setState(
                        () => _onlyCurrentOutput = !_onlyCurrentOutput,
                      ),
                      onUndo: _undo,
                      onRedo: _redo,
                      onRevert: _revertChanges,
                      onDone: _finishAndClose,
                      onDragDelta: (delta) {
                        setState(() {
                          _canvasBarOffset = Offset(
                            (_canvasBarOffset.dx + delta.dx)
                                .clamp(-screen.width * 0.35, screen.width * 0.35),
                            (_canvasBarOffset.dy + delta.dy)
                                .clamp(-16.0, screen.height * 0.72),
                          );
                        });
                      },
                    ),
                  ),
                ),
              ),
            ),
            // Direct grab/select handles on Top Bar & Dock edges.
            if (!_draggingSurface) ...<Widget>[
              _buildSurfaceHandle(
                kind: 'bar',
                label: kitTr(context, 'Bar'),
                icon: Icons.web_asset_rounded,
                selected: activeToolbarKind == 'bar',
                top: liveSide == PanelEdge.top ? liveBarHeight + 10 : null,
                bottom: liveSide == PanelEdge.bottom ? liveBarHeight + 10 : null,
                left: liveSide == PanelEdge.left
                    ? liveBarHeight + 10
                    : (liveSide == PanelEdge.right
                          ? null
                          : 16 + drawerLeftClearance),
                right: liveSide == PanelEdge.right ? liveBarHeight + 10 : null,
              ),
              _buildSurfaceHandle(
                kind: 'dock',
                label: kitTr(context, 'Dock'),
                icon: Icons.dock_rounded,
                selected: activeToolbarKind == 'dock',
                top: dockPosName == 'left' || dockPosName == 'right'
                    ? math.max(topAnchor + 56, screen.height * 0.46)
                    : null,
                bottom: dockPosName == 'bottom'
                    ? (kitDockEnabled.value ? dockIconSize + 36 : 16)
                    : null,
                left: dockPosName == 'left'
                    ? (kitDockEnabled.value ? dockIconSize + 36 : 16)
                    : null,
                right: dockPosName == 'right'
                    ? (kitDockEnabled.value ? dockIconSize + 36 : 16)
                    : (dockPosName == 'bottom'
                          ? 16 + drawerRightClearance
                          : null),
              ),
            ],
            // Contextual in-place floating toolbar beside selected surface.
            if (!_draggingSurface && activeToolbarKind != null)
              _buildContextualToolbar(
                context: context,
                activeKind: activeToolbarKind,
                liveSettings: liveSettings,
                liveSide: liveSide,
                liveBarHeight: liveBarHeight,
                dockPosName: dockPosName,
                dockLayout: dockLayout,
                dockIconSize: dockIconSize,
                drawerLeftClearance: drawerLeftClearance,
                drawerRightClearance: drawerRightClearance,
              ),
            // Non-blocking side Component Drawer (Widgets, Bar Modules, Layouts).
            if (_drawerOpen)
              Positioned(
                top: topAnchor,
                bottom: bottomAnchor,
                left: drawerOnRight ? null : 14,
                right: drawerOnRight ? 14 : null,
                child: ShellInputRegion(
                  debugLabel: 'Desktop Edit Component Drawer',
                  child: DesktopEditComponentDrawer(
                    activeTab: _drawerTab,
                    availableOutputs: availableOutputs,
                    liveSettings: liveSettings,
                    onSelectTab: (tab) => setState(() => _drawerTab = tab),
                    onWidgetAdded: (_) => _recordMutation(),
                    onWidgetRemoved: (_) => _recordMutation(),
                    onBarModuleMutated: () => _recordMutation(),
                    onApplyProfile: (profile) {
                      applyShellLayoutProfileSnapshot(ref, profile);
                      _recordMutation();
                    },
                    onSaveProfile: (name) {
                      shellLayoutProfiles.saveProfile(
                        name: name,
                        snapshot: captureShellLayoutProfileSnapshot(
                          barSettings: liveSettings,
                        ),
                      );
                    },
                    onOpenFullSettings: () => _openCoexistingSettings(
                      page: _drawerTab == DesktopEditDrawerTab.barModules
                          ? 'bar'
                          : 'desktop',
                    ),
                    onClose: () => setState(() => _drawerOpen = false),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
