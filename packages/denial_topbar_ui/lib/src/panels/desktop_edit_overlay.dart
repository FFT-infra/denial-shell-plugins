import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/shell_desktop_widgets_store.dart';
import '../surface/shell_manifest_work_area.dart' show BarSideEdge;
import 'desktop_widget_picker_bar.dart';

/// Compact live Desktop Edit Mode overlay across Top Bar, Dock, and Desktop
/// Layer Widgets.
///
/// Renders only while [kitDesktopEditMode] is true (zero overhead when off).
/// Provides a streamlined floating toolbar (`Desktop Edit Mode` badge +
/// `Add Desktop Widget` + `Customize Panel` dropdown for Bar/Dock/CC/NC/
/// Appearance/Studio + Undo/Redo + Done) plus a contextual right-hand drawer.
class DesktopEditOverlay extends ConsumerStatefulWidget {
  const DesktopEditOverlay({
    required this.settings,
    required this.effectiveBarSide,
    required this.barHeight,
    required this.onClose,
    super.key,
  });

  final BarSettings settings;
  final PanelEdge effectiveBarSide;
  final double barHeight;
  final VoidCallback onClose;

  @override
  ConsumerState<DesktopEditOverlay> createState() => _DesktopEditOverlayState();
}

class _DesktopEditOverlayState extends ConsumerState<DesktopEditOverlay> {
  late final KitDesktopEditHistory _history;
  bool _draggingSurface = false;
  bool _customizeMenuOpen = false;
  KitEditSnapEdge? _hoverSnapEdge;
  bool _applyingSnapshot = false;

  @override
  void initState() {
    super.initState();
    _history = KitDesktopEditHistory(
      _captureSnapshot(ref.read(barSettingsProvider).value ?? widget.settings),
    );
    kitDesktopEditSelected.addListener(_onExternalChange);
    shellSurfaceRuntime.dockRuntime().addListener(_onExternalChange);
    shellSurfaceRuntime.barModeState.addListener(_onExternalChange);
    kitDockEnabled.addListener(_onExternalChange);
    userDesktopWidgets.addListener(_onDesktopLayerMutation);
    desktopSurfaceGeoVersion.addListener(_onDesktopLayerMutation);
  }

  @override
  void dispose() {
    kitDesktopEditSelected.removeListener(_onExternalChange);
    shellSurfaceRuntime.dockRuntime().removeListener(_onExternalChange);
    shellSurfaceRuntime.barModeState.removeListener(_onExternalChange);
    kitDockEnabled.removeListener(_onExternalChange);
    userDesktopWidgets.removeListener(_onDesktopLayerMutation);
    desktopSurfaceGeoVersion.removeListener(_onDesktopLayerMutation);
    super.dispose();
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
  }

  void _onDesktopLayerMutation() {
    if (!_applyingSnapshot) {
      _recordMutation();
    } else if (mounted) {
      setState(() {});
    }
  }

  KitDesktopEditSnapshot _captureSnapshot(BarSettings settings) {
    final dock = shellSurfaceRuntime.dockRuntime();
    return KitDesktopEditSnapshot(
      barModeKey: shellSurfaceRuntime.barMode.key,
      dockEnabled: kitDockEnabled.value,
      barLayout: settings.layoutJson(),
      dockLayout: <String, Object?>{...?dock.layout, ...dock.extras},
      desktopWidgets: snapshotUserDesktopWidgetsJson(),
      desktopGeo: snapshotAllDesktopSurfaceGeo(),
    );
  }

  void _applySnapshot(KitDesktopEditSnapshot snap) {
    _applyingSnapshot = true;
    try {
      shellSurfaceRuntime.setBarMode(KitBarMode.parse(snap.barModeKey));
      kitDockEnabled.value = snap.dockEnabled;
      ref
          .read(barSettingsProvider.notifier)
          .save((cur) => cur.withLayout(snap.barLayout));
      if (snap.dockLayout.isNotEmpty) {
        shellSurfaceRuntime.dockRuntime().apply(snap.dockLayout);
      }
      restoreUserDesktopWidgetsJson(snap.desktopWidgets);
      restoreAllDesktopSurfaceGeo(snap.desktopGeo);
    } finally {
      _applyingSnapshot = false;
      if (mounted) setState(() {});
    }
  }

  void _recordMutation({
    BarSettings? nextBar,
    KitBarMode? nextBarMode,
    bool? nextDockEnabled,
    Map<String, Object?>? dockPatch,
  }) {
    if (_applyingSnapshot) return;
    final bar = nextBar ?? ref.read(barSettingsProvider).value ?? widget.settings;
    final barMode = nextBarMode ?? shellSurfaceRuntime.barMode;
    final dockOn = nextDockEnabled ?? kitDockEnabled.value;
    final dock = shellSurfaceRuntime.dockRuntime();
    final dockState = <String, Object?>{
      ...?dock.layout,
      ...dock.extras,
      ...?dockPatch,
    };
    _history.record(
      KitDesktopEditSnapshot(
        barModeKey: barMode.key,
        dockEnabled: dockOn,
        barLayout: bar.layoutJson(),
        dockLayout: dockState,
        desktopWidgets: snapshotUserDesktopWidgetsJson(),
        desktopGeo: snapshotAllDesktopSurfaceGeo(),
      ),
    );
    if (mounted) setState(() {});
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
    setState(() => _customizeMenuOpen = false);
    widget.onClose();
    showKitSettings(
      ref: ref,
      page: 'shell.extensions',
      tab: cloned != null ? 'studio' : 'panels',
      focusId: cloned?.id,
    );
  }

  String _edgeLabel(KitEditSnapEdge edge, bool zh) => switch (edge) {
    KitEditSnapEdge.top => zh ? '顶部' : 'Top',
    KitEditSnapEdge.bottom => zh ? '底部' : 'Bottom',
    KitEditSnapEdge.left => zh ? '左侧' : 'Left',
    KitEditSnapEdge.right => zh ? '右侧' : 'Right',
  };

  @override
  Widget build(BuildContext context) {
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
    final dockMag = (dockLayout['magnification'] as bool?) ?? true;
    final dockMagAmt =
        (dockExtras['magnificationAmount'] as num?)?.toDouble() ?? 0.5;
    final dockVis = (dockLayout['visibility'] as String?) ?? 'always';
    final dockShape = (dockLayout['shape'] as String?) ?? 'floating';
    final dockShowMin = (dockLayout['showMinimizedWindows'] as bool?) ?? true;

    final barEdgeLabel = switch (liveSide) {
      PanelEdge.top => zh ? '顶部' : 'Top',
      PanelEdge.bottom => zh ? '底部' : 'Bottom',
      PanelEdge.left => zh ? '左侧' : 'Left',
      PanelEdge.right => zh ? '右侧' : 'Right',
      PanelEdge.hidden => zh ? '隐藏' : 'Hidden',
    };
    final dockEdgeLabel = switch (dockPosName) {
      'top' => zh ? '顶部' : 'Top',
      'left' => zh ? '左侧' : 'Left',
      'right' => zh ? '右侧' : 'Right',
      _ => zh ? '底部' : 'Bottom',
    };
    final activeDimensionText = isWidgets
        ? (zh
              ? '桌面小组件 (${userDesktopWidgets.value.length})'
              : 'Desktop Widgets (${userDesktopWidgets.value.length})')
        : isDock
        ? '${zh ? '程序坞' : 'Dock'}: $dockEdgeLabel, ${dockIconSize.round()} px'
        : '${zh ? '顶栏' : 'Top Bar'}: $barEdgeLabel, ${liveBarHeight.round()} px';
    final topOffset = liveSide == PanelEdge.top ? liveBarHeight + 14 : 18.0;

    Widget snapZone(KitEditSnapEdge edge) {
      final active = _hoverSnapEdge == edge;
      final horiz =
          edge == KitEditSnapEdge.top || edge == KitEditSnapEdge.bottom;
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
              _edgeLabel(edge, zh),
              style: KitSettingsType.caption(
                context,
                color: active
                    ? const Color(0xffffffff)
                    : theme.colors.textPrimary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    return SizedBox.expand(
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_customizeMenuOpen) {
              setState(() => _customizeMenuOpen = false);
            } else {
              widget.onClose();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: <Widget>[
              if (_draggingSurface) ...<Widget>[
                snapZone(KitEditSnapEdge.top),
                snapZone(KitEditSnapEdge.bottom),
                snapZone(KitEditSnapEdge.left),
                snapZone(KitEditSnapEdge.right),
              ],

              // Streamlined contextual floating bar (fits effortlessly on 720p/1080p).
              Positioned(
                top: topOffset,
                left: 16,
                right: 16,
                child: Center(
                  child: ShellInputRegion(
                    debugLabel: 'Desktop Edit Toolbar',
                    child: GlassCard(
                      radius: 18,
                      tier: KitTier.popover,
                      minOpacity:
                          theme.brightness == Brightness.dark ? 0.62 : 0.72,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.dashboard_customize_rounded,
                                    size: 14,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    zh ? '桌面编辑模式' : 'Desktop Edit Mode',
                                    style: KitSettingsType.caption(
                                      context,
                                      color: accent,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            KitSettingsChip(
                              label: zh ? '添加桌面小组件' : 'Add Desktop Widget',
                              icon: Icons.add_box_outlined,
                              selected: isWidgets,
                              onTap: () {
                                setState(() => _customizeMenuOpen = false);
                                kitDesktopEditSelected.value = isWidgets
                                    ? 'bar'
                                    : 'widgets';
                              },
                            ),
                            KitSettingsButton(
                              label: zh ? '定制面板 ▾' : 'Customize Panel ▾',
                              icon: Icons.tune_rounded,
                              primary: _customizeMenuOpen,
                              onTap: () => setState(
                                () => _customizeMenuOpen = !_customizeMenuOpen,
                              ),
                            ),
                            if (!isWidgets)
                              GestureDetector(
                                onPanStart: (_) => setState(() {
                                  _customizeMenuOpen = false;
                                  _draggingSurface = true;
                                  _hoverSnapEdge = null;
                                }),
                                onPanUpdate: (details) {
                                  final edge = kitSnapEdgeFromPoint(
                                    x: details.globalPosition.dx,
                                    y: details.globalPosition.dy,
                                    width: size.width,
                                    height: size.height,
                                  );
                                  if (edge != _hoverSnapEdge) {
                                    setState(() => _hoverSnapEdge = edge);
                                  }
                                },
                                onPanEnd: (_) {
                                  final target = _hoverSnapEdge;
                                  setState(() {
                                    _draggingSurface = false;
                                    _hoverSnapEdge = null;
                                  });
                                  if (target != null) _snapSelectedTo(target);
                                },
                                onPanCancel: () => setState(() {
                                  _draggingSurface = false;
                                  _hoverSnapEdge = null;
                                }),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.grab,
                                  child: Container(
                                    height: 30,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colors.textPrimary
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(
                                        style.corner(8),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Icon(
                                          Icons.open_with_rounded,
                                          size: 13.5,
                                          color: theme.colors.textSecondary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          zh ? '拖边停靠' : 'Snap Edge',
                                          style: KitSettingsType.caption(
                                            context,
                                            color: theme.colors.textPrimary,
                                          ).copyWith(fontWeight: FontWeight.w500),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            KitSettingsButton(
                              label: zh ? '撤销' : 'Undo',
                              icon: Icons.undo_rounded,
                              onTap: _history.canUndo
                                  ? () {
                                      final prev = _history.undo();
                                      if (prev != null) _applySnapshot(prev);
                                    }
                                  : null,
                            ),
                            KitSettingsButton(
                              label: zh ? '重做' : 'Redo',
                              icon: Icons.redo_rounded,
                              onTap: _history.canRedo
                                  ? () {
                                      final next = _history.redo();
                                      if (next != null) _applySnapshot(next);
                                    }
                                  : null,
                            ),
                            if (_history.isDirty)
                              KitSettingsButton(
                                label: zh ? '还原' : 'Revert',
                                onTap: () {
                                  final base = _history.revertToBaseline();
                                  if (base != null) _applySnapshot(base);
                                },
                              ),
                            KitSettingsButton(
                              label: zh ? '完成' : 'Done',
                              primary: true,
                              onTap: widget.onClose,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Dropdown menu for "Customize Panel" (Bar / Dock / CC / NC / Appearance / Studio).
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

              // Right-hand floating contextual drawer editing the selected surface.
              Positioned(
                top: liveSide == PanelEdge.top ? liveBarHeight + 76 : 80,
                right: 16,
                bottom: 78,
                width: 328,
                child: Align(
                  alignment: Alignment.topRight,
                  child: ShellInputRegion(
                    debugLabel: 'Desktop Edit Contextual Drawer',
                    child: GlassCard(
                      radius: 18,
                      tier: KitTier.popover,
                      minOpacity:
                          theme.brightness == Brightness.dark ? 0.66 : 0.76,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    activeDimensionText,
                                    style: KitSettingsType.rowLabel(
                                      context,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Pressable(
                                  onTap: () {
                                    widget.onClose();
                                    showKitSettings(
                                      ref: ref,
                                      page: isDock
                                          ? 'shell.dock'
                                          : 'shell.bar',
                                      tab: isWidgets
                                          ? 'surfaces'
                                          : (isDock ? 'behavior' : 'layout'),
                                    );
                                  },
                                  scale: 0.96,
                                  child: Text(
                                    zh ? '全部设置…' : 'All Settings…',
                                    style: KitSettingsType.caption(
                                      context,
                                      color: accent,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (isWidgets)
                              DesktopWidgetPickerSection(
                                onAdded: (kind) => addUserDesktopWidget(kind),
                                onRemoved: (id) => removeUserDesktopWidget(id),
                              )
                            else if (!isDock) ...<Widget>[
                              KitSettingsSegmentedRow<BarSide>(
                                label: zh ? '停靠边' : 'Edge',
                                expanded: true,
                                value: liveSettings.barSide,
                                options: <KitSegmentOption<BarSide>>[
                                  KitSegmentOption(
                                    value: BarSide.top,
                                    label: zh ? '顶' : 'Top',
                                  ),
                                  KitSegmentOption(
                                    value: BarSide.bottom,
                                    label: zh ? '底' : 'Bot',
                                  ),
                                  KitSegmentOption(
                                    value: BarSide.left,
                                    label: zh ? '左' : 'Left',
                                  ),
                                  KitSegmentOption(
                                    value: BarSide.right,
                                    label: zh ? '右' : 'Right',
                                  ),
                                ],
                                onChanged: (side) =>
                                    _saveBar((s) => s.copyWith(barSide: side)),
                              ),
                              KitSettingsSegmentedRow<KitBarMode>(
                                label: zh ? '顶栏模式' : 'Mode',
                                expanded: true,
                                value: shellSurfaceRuntime.barMode,
                                options: <KitSegmentOption<KitBarMode>>[
                                  KitSegmentOption(
                                    value: KitBarMode.shown,
                                    label: zh ? '显示' : 'Shown',
                                  ),
                                  KitSegmentOption(
                                    value: KitBarMode.islandOnly,
                                    label: zh ? '仅灵动岛' : 'Island',
                                  ),
                                  KitSegmentOption(
                                    value: KitBarMode.hidden,
                                    label: zh ? '隐藏' : 'Hidden',
                                  ),
                                ],
                                onChanged: (mode) {
                                  shellSurfaceRuntime.setBarMode(mode);
                                  _recordMutation(nextBarMode: mode);
                                },
                              ),
                              KitSettingsSegmentedRow<BarShape>(
                                label: zh ? '外观形状' : 'Shape',
                                expanded: true,
                                value: liveSettings.shape,
                                options: <KitSegmentOption<BarShape>>[
                                  KitSegmentOption(
                                    value: BarShape.strip,
                                    label: zh ? '通栏' : 'Strip',
                                  ),
                                  KitSegmentOption(
                                    value: BarShape.floating,
                                    label: zh ? '悬浮' : 'Floating',
                                  ),
                                  KitSegmentOption(
                                    value: BarShape.islands,
                                    label: zh ? '多岛' : 'Islands',
                                  ),
                                ],
                                onChanged: (shape) =>
                                    _saveBar((s) => s.copyWith(shape: shape)),
                              ),
                              KitSettingsSlider(
                                label: zh ? '顶栏高度' : 'Bar thickness',
                                value: liveBarHeight
                                    .clamp(22.0, 44.0)
                                    .toDouble(),
                                min: 22.0,
                                max: 44.0,
                                step: 1.0,
                                text: (v) => '${v.round()} px',
                                onChanged: (v) =>
                                    _saveBar((s) => s.copyWith(barHeight: v)),
                              ),
                              KitSettingsSlider(
                                label: zh ? '底板透明度' : 'Ground opacity',
                                value: liveSettings.groundOpacity,
                                min: 0.0,
                                max: 1.0,
                                step: 0.05,
                                text: (v) => '${(v * 100).round()}%',
                                onChanged: (v) => _saveBar(
                                  (s) => s.copyWith(groundOpacity: v),
                                ),
                              ),
                              KitSettingsToggle(
                                label: zh ? '开启灵动岛' : 'Dynamic Island',
                                value: liveSettings.islandEnabled,
                                onChanged: (v) => _saveBar(
                                  (s) => s.copyWith(islandEnabled: v),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  zh
                                      ? '提示：编辑模式下无需按修饰键，可直接拖动顶栏右侧状态图标调整顺序。'
                                      : 'Tip: Drag right-side status icons directly on the bar to reorder without holding a modifier key.',
                                  style: KitSettingsType.note(context),
                                ),
                              ),
                            ] else
                              DesktopEditDockControls(
                                dockPosName: dockPosName,
                                dockVis: dockVis,
                                dockShape: dockShape,
                                dockIconSize: dockIconSize,
                                dockMag: dockMag,
                                dockMagAmt: dockMagAmt,
                                dockShowMin: dockShowMin,
                                onToggleDock: (v) {
                                  kitDockEnabled.value = v;
                                  _recordMutation(nextDockEnabled: v);
                                },
                                onApplyDock: _applyDock,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
