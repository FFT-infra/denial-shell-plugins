import 'dart:async';

import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show closeKitDialog;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput, PanelEdge;
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/desktop_widget_inline_editor.dart'
    show desktopWidgetInlineEditorLayerKey;
import '../surface/shell_desktop_widgets_store.dart';
import '../surface/shell_manifest_work_area.dart' show BarSideEdge;
import 'desktop_edit_context_drawer.dart';
import 'desktop_edit_profile_bar.dart';
import 'desktop_widget_picker_bar.dart';

/// Compact live Desktop Edit Mode overlay across Top Bar, Dock, Multi-Display
/// Overrides, Surface Instances, Panels, and Desktop Layer Widgets.
class DesktopEditOverlay extends ConsumerStatefulWidget {
  const DesktopEditOverlay({
    required this.settings,
    required this.effectiveBarSide,
    required this.barHeight,
    required this.onClose,
    this.isMainOutput = true,
    super.key,
  });

  final BarSettings settings;
  final PanelEdge effectiveBarSide;
  final double barHeight;
  final VoidCallback onClose;
  final bool isMainOutput;

  @override
  ConsumerState<DesktopEditOverlay> createState() => _DesktopEditOverlayState();
}

class _DesktopEditOverlayState extends ConsumerState<DesktopEditOverlay> {
  late final KitDesktopEditHistory _history;
  bool _draggingSurface = false;
  bool _customizeMenuOpen = false;
  bool _profilesMenuOpen = false;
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

  @override
  void initState() {
    super.initState();
    _history = KitDesktopEditHistory(
      _captureSnapshot(ref.read(barSettingsProvider).value ?? widget.settings),
    );
    _bindListeners(listen: true);
  }

  @override
  void dispose() {
    _recordDebounceTimer?.cancel();
    _recordDebounceTimer = null;
    _pendingRecord = null;
    _bindListeners(listen: false);
    closeKitDialog(desktopWidgetInlineEditorLayerKey);
    activeDesktopSnapGuides.value = const [];
    activeDesktopGroupDrag.value = null;
    clearDesktopWidgetSelection();
    super.dispose();
  }

  void _bindListeners({required bool listen}) {
    void bind(Listenable l, VoidCallback cb) =>
        listen ? l.addListener(cb) : l.removeListener(cb);
    void bindMod<T>(dynamic store, VoidCallback cb) =>
        listen ? store.addListener(cb) : store.removeListener(cb);

    bind(kitDesktopEditSelected, _onExternalChange);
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
    bind(kitGlassFollowSystem, _onAnyLayoutMutation);
    bind(kitGlassSurfaces, _onAnyLayoutMutation);
    bind(userDesktopWidgets, _onAnyLayoutMutation);
    bind(desktopSurfaceGeoVersion, _onAnyLayoutMutation);
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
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
  }) {
    final dock = shellSurfaceRuntime.dockRuntime();
    final dockExtras = <String, Object?>{...dock.extras, ...?dockPatch};
    final dockLayout = <String, Object?>{...?dock.layout, ...dockExtras};
    return KitDesktopEditSnapshot(
      barModeKey: (barModeOverride ?? shellSurfaceRuntime.barMode).key,
      dockEnabled: dockEnabledOverride ?? kitDockEnabled.value,
      barLayout: settings.layoutJson(),
      dockLayout: dockLayout,
      desktopWidgets: snapshotUserDesktopWidgetsJson(),
      desktopGeo: snapshotAllDesktopSurfaceGeo(),
      surfaceInstances: shellSurfaceInstances.toJsonList(),
      monitorOverrides: <String, Object?>{
        'monitorSyncEnabled': kitMonitorSyncEnabled.value,
        'barMonitorScope': kitBarMonitorScope.value.name,
        'barMonitorOverrides': <String, Object?>{
          for (final e in kitBarMonitorOverrides.value.entries)
            e.key: e.value.toJson(),
        },
        'dockMonitorOverrides': <String, Object?>{
          for (final e in kitDockMonitorOverrides.value.entries)
            e.key: e.value.toJson(),
        },
        'islandMonitorOverrides': <String, Object?>{
          for (final e in kitIslandMonitorOverrides.value.entries)
            e.key: e.value.toJson(),
        },
      },
      dockExtraState: dockExtras,
      panelLayoutState: <String, Object?>{
        'controls': List<String>.of(settings.controls),
        'tileSizes': List<String>.of(settings.tileSizes),
        'widgets': List<String>.of(settings.widgets),
        'ncWidgetColumns': settings.ncWidgetColumns,
        'statusOrder': List<String>.of(settings.statusOrder),
        'ncShowDndToggle': settings.ncShowDndToggle,
        'ncShowFilterBar': settings.ncShowFilterBar,
      },
      materialOverrides: <String, Object?>{
        'surfaceMode': kitSurfaceMode.value?.name,
        'panelStyle': kitPanelStyle.value?.name,
        'widgetStyle': kitWidgetStyle.value?.name,
        'glassPreset': kitGlassPreset.value.name,
        'glassFrost': kitGlassFrost.value,
        'glassRefraction': kitGlassRefraction.value,
        'glassRim': kitGlassRim.value,
        'glassBlur': kitGlassBlur.value,
        'glassConvexity': kitGlassConvexity.value,
        'glassFollowSystem': kitGlassFollowSystem.value,
        'glassSurfaces': <String, Object?>{
          for (final e in kitGlassSurfaces.value.entries)
            e.key.name: e.value.toJson(),
        },
        'glassSurfaceById': <String, Object?>{
          for (final sid in kitGlassSurfaces.overriddenSurfaceIds)
            sid: kitGlassSurfaces.rawOfSurface(sid).toJson(),
        },
      },
    );
  }

  void _applySnapshot(KitDesktopEditSnapshot snap) {
    _applyingSnapshot = true;
    try {
      shellSurfaceRuntime.setBarMode(KitBarMode.parse(snap.barModeKey));
      kitDockEnabled.value = snap.dockEnabled;
      ref.read(barSettingsProvider.notifier).save((cur) {
        var next = cur.withLayout(snap.barLayout);
        if (snap.panelLayoutState.isNotEmpty) {
          next = next.applyBundle(snap.panelLayoutState);
        }
        return next;
      });
      final mergedDock = <String, Object?>{
        ...snap.dockLayout,
        ...snap.dockExtraState,
      };
      if (mergedDock.isNotEmpty) {
        shellSurfaceRuntime.dockRuntime().apply(mergedDock);
      }
      if (snap.surfaceInstances.isNotEmpty ||
          shellSurfaceInstances.instances.isNotEmpty) {
        shellSurfaceInstances.loadFromJson(snap.surfaceInstances, persist: true);
      }
      if (snap.monitorOverrides.isNotEmpty) {
        restoreMonitorOverridesSnapshot(snap.monitorOverrides);
      }
      _restoreMaterialOverrides(snap.materialOverrides);
      restoreUserDesktopWidgetsJson(snap.desktopWidgets);
      restoreAllDesktopSurfaceGeo(snap.desktopGeo);
    } finally {
      _applyingSnapshot = false;
      if (mounted) setState(() {});
    }
  }

  void _restoreMaterialOverrides(Map<String, Object?> mat) {
    if (mat.isEmpty) return;
    if (mat.containsKey('surfaceMode')) {
      kitSurfaceMode.value = KitSurfaceMode.tryParse(mat['surfaceMode']);
    }
    if (mat.containsKey('panelStyle')) {
      kitPanelStyle.value = KitPanelStyle.tryParse(mat['panelStyle']);
    }
    if (mat.containsKey('widgetStyle')) {
      kitWidgetStyle.value = KitWidgetStyle.tryParse(mat['widgetStyle']);
    }
    if (mat.containsKey('glassPreset')) {
      kitGlassPreset.value =
          KitGlassPreset.tryParse(mat['glassPreset']) ?? KitGlassPreset.system;
    }
    if (mat['glassFrost'] is num) {
      kitGlassFrost.value = (mat['glassFrost'] as num).toDouble();
    }
    if (mat['glassRefraction'] is num) {
      kitGlassRefraction.value = (mat['glassRefraction'] as num).toDouble();
    }
    if (mat['glassRim'] is num) {
      kitGlassRim.value = (mat['glassRim'] as num).toDouble();
    }
    if (mat['glassBlur'] is num) {
      kitGlassBlur.value = (mat['glassBlur'] as num).toDouble();
    }
    if (mat['glassConvexity'] is num) {
      kitGlassConvexity.value = (mat['glassConvexity'] as num).toDouble();
    }
    if (mat['glassFollowSystem'] is bool) {
      kitGlassFollowSystem.value = mat['glassFollowSystem'] as bool;
    }
    if (mat['glassSurfaces'] is Map) {
      final raw = mat['glassSurfaces'] as Map;
      final next = <KitTier, KitGlassSurfaceOverride>{};
      for (final tier in KitTier.values) {
        final ov = KitGlassSurfaceOverride.fromJson(raw[tier.name]);
        if (ov.hasOverrides) next[tier] = ov;
      }
      kitGlassSurfaces.value = next;
    }
    if (mat['glassSurfaceById'] is Map) {
      final rawById = mat['glassSurfaceById'] as Map;
      final wanted = <String>{
        for (final k in rawById.keys)
          if (k != null) k.toString(),
      };
      for (final existingId in kitGlassSurfaces.overriddenSurfaceIds) {
        if (!wanted.contains(existingId)) {
          kitGlassSurfaces.clearSurface(existingId);
        }
      }
      for (final entry in rawById.entries) {
        final sid = entry.key?.toString().trim() ?? '';
        if (sid.isEmpty) continue;
        final ov = KitGlassSurfaceOverride.fromJson(entry.value);
        kitGlassSurfaces.updateSurface(sid, (_) => ov);
      }
    } else {
      for (final existingId in kitGlassSurfaces.overriddenSurfaceIds) {
        kitGlassSurfaces.clearSurface(existingId);
      }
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
      const Duration(milliseconds: 400),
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

  void _snapSelectedTo(KitEditSnapEdge edge) {
    if (kitDesktopEditSelected.value == 'dock') {
      _applyDock(<String, Object?>{'position': edge.name});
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

  void _openPanelStudio(KitStyle style, String slot) {
    registerCoreShellManifests();
    final cloned = shellManifestRegistry.cloneSurfaceToUser(
      style.archetype.name,
      slot,
    );
    setState(() {
      _customizeMenuOpen = false;
      _profilesMenuOpen = false;
    });
    widget.onClose();
    showKitSettings(
      ref: ref,
      page: 'shell.extensions',
      tab: cloned != null ? 'studio' : 'panels',
      focusId: cloned?.id,
    );
  }

  bool _isEditableTextFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (activeDesktopInlineEditorId.value != null) {
        closeKitDialog(desktopWidgetInlineEditorLayerKey);
        activeDesktopInlineEditorId.value = null;
      } else if (_customizeMenuOpen || _profilesMenuOpen) {
        setState(() {
          _customizeMenuOpen = false;
          _profilesMenuOpen = false;
        });
      } else if (selectedDesktopWidgetIds.value.isNotEmpty) {
        clearDesktopWidgetSelection();
      } else {
        widget.onClose();
      }
      return KeyEventResult.handled;
    }
    if (_isEditableTextFocused()) return KeyEventResult.ignored;

    final mod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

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
      removeDesktopWidgets(selectedDesktopWidgetIds.value);
      return KeyEventResult.handled;
    }
    final step = shift ? 16.0 : 1.0;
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
    bool zh,
  ) {
    final theme = context.shellTheme;
    final active = _hoverSnapEdge == edge;
    final horiz = edge == KitEditSnapEdge.top || edge == KitEditSnapEdge.bottom;
    final label = switch (edge) {
      KitEditSnapEdge.top => zh ? '顶部' : 'Top',
      KitEditSnapEdge.bottom => zh ? '底部' : 'Bottom',
      KitEditSnapEdge.left => zh ? '左侧' : 'Left',
      KitEditSnapEdge.right => zh ? '右侧' : 'Right',
    };
    return Positioned(
      top: edge == KitEditSnapEdge.top ? 12 : (horiz ? null : 96),
      bottom: edge == KitEditSnapEdge.bottom ? 12 : (horiz ? null : 96),
      left: edge == KitEditSnapEdge.left ? 12 : (horiz ? 140 : null),
      right: edge == KitEditSnapEdge.right ? 12 : (horiz ? 140 : null),
      height: horiz ? 42 : null,
      width: horiz ? null : 56,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: active ? 0.30 : 0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withValues(alpha: active ? 0.92 : 0.40),
              width: active ? 2.2 : 1.2,
            ),
          ),
          child: Text(
            label,
            style: KitSettingsType.caption(
              context,
              color: active ? const Color(0xffffffff) : theme.colors.textPrimary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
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

    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final liveSettings = ref.watch(barSettingsProvider).value ?? widget.settings;
    final liveSide = liveSettings.barSide.resolve(widget.effectiveBarSide);
    final liveBarHeight = liveSettings.barHeight ?? widget.barHeight;
    final accent = style.accent(theme);
    final selected = kitDesktopEditSelected.value;
    final isDock = selected == 'dock';
    final isWidgets = selected == 'widgets';
    final size = MediaQuery.sizeOf(context);
    final dock = shellSurfaceRuntime.dockRuntime();
    final dockLayout = dock.layout ?? const <String, Object?>{};
    final dockExtras = dock.extras;
    final dockPosName = (dockExtras['position'] as String?) ?? 'bottom';
    final dockIconSize = (dockExtras['iconSize'] as num?)?.toDouble() ?? 42.0;
    final layouts = ref.watch(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[];
    final availableOutputs = <String>[
      for (final o in layouts)
        if (!o.inputOnly) o.name,
    ];
    final activeDimensionText = isWidgets
        ? (zh
              ? '桌面小组件 (${userDesktopWidgets.value.length})'
              : 'Desktop Widgets (${userDesktopWidgets.value.length})')
        : isDock
        ? '${zh ? '程序坞' : 'Dock'}: ${dockPosName.toUpperCase()}, ${dockIconSize.round()} px'
        : '${zh ? '顶栏' : 'Top Bar'}: ${liveSide.name.toUpperCase()}, ${liveBarHeight.round()} px';
    final topOffset = liveSide == PanelEdge.top ? liveBarHeight + 14 : 18.0;

    return SizedBox.expand(
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: <Widget>[
            if (_draggingSurface)
              for (final e in KitEditSnapEdge.values)
                _buildSnapZone(context, e, accent, zh),
            Positioned(
              top: topOffset,
              left: 16,
              right: 16,
              child: Center(
                child: ShellInputRegion(
                  debugLabel: 'Desktop Edit Toolbar',
                  child: DesktopEditFloatingToolbar(
                    isWidgets: isWidgets,
                    gridEnabled: desktopEditGridEnabled.value,
                    customizeMenuOpen: _customizeMenuOpen,
                    profilesMenuOpen: _profilesMenuOpen,
                    canUndo: _history.canUndo,
                    canRedo: _history.canRedo,
                    isDirty: _history.isDirty,
                    onToggleWidgets: () {
                      setState(() {
                        _customizeMenuOpen = false;
                        _profilesMenuOpen = false;
                      });
                      kitDesktopEditSelected.value = isWidgets
                          ? 'bar'
                          : 'widgets';
                    },
                    onToggleGrid: () => setDesktopEditGridEnabled(
                      !desktopEditGridEnabled.value,
                    ),
                    onToggleCustomizeMenu: () => setState(() {
                      _customizeMenuOpen = !_customizeMenuOpen;
                      _profilesMenuOpen = false;
                    }),
                    onToggleProfilesMenu: () => setState(() {
                      _profilesMenuOpen = !_profilesMenuOpen;
                      _customizeMenuOpen = false;
                    }),
                    onSnapStart: (_) => setState(() {
                      _customizeMenuOpen = false;
                      _profilesMenuOpen = false;
                      _draggingSurface = true;
                      _hoverSnapEdge = null;
                    }),
                    onSnapUpdate: (d) {
                      final edge = kitSnapEdgeFromPoint(
                        x: d.globalPosition.dx,
                        y: d.globalPosition.dy,
                        width: size.width,
                        height: size.height,
                      );
                      if (edge != _hoverSnapEdge) {
                        setState(() => _hoverSnapEdge = edge);
                      }
                    },
                    onSnapEnd: (_) {
                      final target = _hoverSnapEdge;
                      setState(() {
                        _draggingSurface = false;
                        _hoverSnapEdge = null;
                      });
                      if (target != null) _snapSelectedTo(target);
                    },
                    onSnapCancel: () => setState(() {
                      _draggingSurface = false;
                      _hoverSnapEdge = null;
                    }),
                    onUndo: _undo,
                    onRedo: _redo,
                    onRevert: () {
                      final base = _history.revertToBaseline();
                      if (base != null) _applySnapshot(base);
                    },
                    onClose: widget.onClose,
                  ),
                ),
              ),
            ),
            if (_profilesMenuOpen)
              Positioned(
                top: topOffset + 52,
                left: 16,
                right: 16,
                child: Center(
                  child: ShellInputRegion(
                    debugLabel: 'Desktop Layout Profiles Menu',
                    child: DesktopLayoutProfilesMenu(
                      onApplyProfile: (profile) {
                        applyShellLayoutProfileSnapshot(ref, profile);
                        setState(() => _profilesMenuOpen = false);
                      },
                      onSaveCurrentAs: (name) {
                        shellLayoutProfiles.saveProfile(
                          name: name,
                          snapshot: captureShellLayoutProfileSnapshot(
                            barSettings: liveSettings,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            if (_customizeMenuOpen)
              Positioned(
                top: topOffset + 52,
                left: 16,
                right: 16,
                child: Center(
                  child: ShellInputRegion(
                    debugLabel: 'Desktop Edit Customize Menu',
                    child: DesktopEditCustomizeMenu(
                      isBarActive: !isDock && !isWidgets,
                      isDockActive: isDock,
                      onSelectBar: () {
                        setState(() => _customizeMenuOpen = false);
                        kitDesktopEditSelected.value = 'bar';
                      },
                      onSelectDock: () {
                        setState(() => _customizeMenuOpen = false);
                        kitDesktopEditSelected.value = 'dock';
                      },
                      onCustomizeCc: () =>
                          _openPanelStudio(style, 'primaryPanel'),
                      onCustomizeNc: () =>
                          _openPanelStudio(style, 'notificationPanel'),
                      onOpenAppearance: () {
                        setState(() => _customizeMenuOpen = false);
                        widget.onClose();
                        showKitSettings(
                          ref: ref,
                          page: 'shell.appearance',
                          tab: 'material',
                        );
                      },
                      onOpenPanelsStudio: () {
                        setState(() => _customizeMenuOpen = false);
                        widget.onClose();
                        showKitSettings(
                          ref: ref,
                          page: 'shell.extensions',
                          tab: 'panels',
                        );
                      },
                    ),
                  ),
                ),
              ),
            Positioned(
              top: liveSide == PanelEdge.top ? liveBarHeight + 76 : 80,
              right: 16,
              bottom: 78,
              width: 328,
              child: Align(
                alignment: Alignment.topRight,
                child: ShellInputRegion(
                  debugLabel: 'Desktop Edit Contextual Drawer',
                  child: DesktopEditContextDrawer(
                    activeDimensionText: activeDimensionText,
                    isWidgets: isWidgets,
                    isDock: isDock,
                    liveSettings: liveSettings,
                    liveBarHeight: liveBarHeight,
                    availableOutputs: availableOutputs,
                    dockPosName: dockPosName,
                    dockVis: (dockLayout['visibility'] as String?) ?? 'always',
                    dockShape: (dockLayout['shape'] as String?) ?? 'floating',
                    dockIconSize: dockIconSize,
                    dockMag: (dockLayout['magnification'] as bool?) ?? true,
                    dockMagAmt:
                        (dockExtras['magnificationAmount'] as num?)?.toDouble() ??
                        0.5,
                    dockShowMin:
                        (dockLayout['showMinimizedWindows'] as bool?) ?? true,
                    onOpenAllSettings: () {
                      widget.onClose();
                      showKitSettings(
                        ref: ref,
                        page: isDock ? 'shell.dock' : 'shell.bar',
                        tab: isWidgets
                            ? 'surfaces'
                            : (isDock ? 'behavior' : 'layout'),
                      );
                    },
                    onSaveBar: _saveBar,
                    onSaveBarMode: (mode) {
                      shellSurfaceRuntime.setBarMode(mode);
                      _recordMutation(nextBarMode: mode);
                    },
                    onToggleDock: (v) {
                      kitDockEnabled.value = v;
                      _recordMutation(nextDockEnabled: v);
                    },
                    onApplyDock: _applyDock,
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
