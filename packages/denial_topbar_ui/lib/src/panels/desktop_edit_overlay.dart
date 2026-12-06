import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/shell_manifest_work_area.dart' show BarSideEdge;

/// KDE Plasma 6-inspired live Desktop Edit Mode overlay across Top Bar & Dock.
///
/// Renders only while [kitDesktopEditMode] is true (zero runtime overhead when
/// inactive). Provides:
/// - Floating Liquid Glass edit toolbar (`Menu Bar` / `Dock` selector, quick
///   jumps to Module Studio & Appearance, Undo / Redo / Revert / Done);
/// - Interactive 4-edge drag-to-snap canvas zones & live dimension badge;
/// - Right-hand contextual drawer editing Top Bar (`barSettingsProvider`) and
///   Dock (`kitDock`) directly through their canonical controllers.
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
  KitEditSnapEdge? _hoverSnapEdge;
  bool _applyingSnapshot = false;

  @override
  void initState() {
    super.initState();
    _history = KitDesktopEditHistory(_captureSnapshot(widget.settings));
    kitDesktopEditSelected.addListener(_onExternalChange);
    shellSurfaceRuntime.dockRuntime().addListener(_onExternalChange);
    shellSurfaceRuntime.barModeState.addListener(_onExternalChange);
    kitDockEnabled.addListener(_onExternalChange);
  }

  @override
  void dispose() {
    kitDesktopEditSelected.removeListener(_onExternalChange);
    shellSurfaceRuntime.dockRuntime().removeListener(_onExternalChange);
    shellSurfaceRuntime.barModeState.removeListener(_onExternalChange);
    kitDockEnabled.removeListener(_onExternalChange);
    super.dispose();
  }

  void _onExternalChange() {
    if (mounted) setState(() {});
  }

  KitDesktopEditSnapshot _captureSnapshot(BarSettings settings) {
    final dock = shellSurfaceRuntime.dockRuntime();
    return KitDesktopEditSnapshot(
      barModeKey: shellSurfaceRuntime.barMode.key,
      dockEnabled: kitDockEnabled.value,
      barLayout: settings.layoutJson(),
      dockLayout: <String, Object?>{
        ...?dock.layout,
        ...dock.extras,
      },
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
    final bar = nextBar ?? widget.settings;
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
      ),
    );
    if (mounted) setState(() {});
  }

  void _saveBar(BarSettings Function(BarSettings) change) {
    final next = change(widget.settings);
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
    final activeDimensionText = isDock
        ? '${zh ? '程序坞' : 'Dock'}: $dockEdgeLabel, ${dockIconSize.round()} px'
        : '${zh ? '菜单栏' : 'Menu Bar'}: $barEdgeLabel, ${liveBarHeight.round()} px';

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
          const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: <Widget>[
              // Soft edge-snap drop targets while dragging the active handle.
              if (_draggingSurface) ...<Widget>[
                snapZone(KitEditSnapEdge.top),
                snapZone(KitEditSnapEdge.bottom),
                snapZone(KitEditSnapEdge.left),
                snapZone(KitEditSnapEdge.right),
              ],

              // Top floating KDE-style Liquid Glass Edit Mode toolbar.
              Positioned(
                top: liveSide == PanelEdge.top ? liveBarHeight + 14 : 18,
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
                          vertical: 8,
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.dashboard_customize_rounded,
                                  size: 16,
                                  color: accent,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  zh ? '桌面编辑模式' : 'Desktop Edit Mode',
                                  style: KitSettingsType.rowLabel(
                                    context,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            KitSettingsChip(
                              label: zh ? '菜单栏' : 'Menu Bar',
                              selected: !isDock,
                              onTap: () =>
                                  kitDesktopEditSelected.value = 'bar',
                            ),
                            KitSettingsChip(
                              label: zh ? '程序坞' : 'Dock',
                              selected: isDock,
                              onTap: () =>
                                  kitDesktopEditSelected.value = 'dock',
                            ),
                            // Drag handle to snap active surface to any of the 4 screen edges.
                            GestureDetector(
                              onPanStart: (_) => setState(() {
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
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.open_with_rounded,
                                        size: 14,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        zh ? '拖到屏幕边停靠' : 'Drag to edge',
                                        style: KitSettingsType.caption(
                                          context,
                                          color: accent,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            KitSettingsButton(
                              label: zh ? '模块工坊' : 'Modules',
                              icon: Icons.widgets_rounded,
                              onTap: () =>
                                  showKitSettings(ref: ref, page: 'shell.modules'),
                            ),
                            KitSettingsButton(
                              label: zh ? '定制控制中心' : 'Edit CC',
                              icon: Icons.tune_rounded,
                              onTap: () {
                                registerCoreShellManifests();
                                shellManifestRegistry.cloneSurfaceToUser(
                                  style.archetype.name,
                                  'primaryPanel',
                                );
                                widget.onClose();
                                showKitSettings(ref: ref, page: 'shell.modules');
                              },
                            ),
                            KitSettingsButton(
                              label: zh ? '定制通知中心' : 'Edit NC',
                              icon: Icons.notifications_outlined,
                              onTap: () {
                                registerCoreShellManifests();
                                shellManifestRegistry.cloneSurfaceToUser(
                                  style.archetype.name,
                                  'notificationPanel',
                                );
                                widget.onClose();
                                showKitSettings(ref: ref, page: 'shell.modules');
                              },
                            ),
                            KitSettingsButton(
                              label: zh ? '外观' : 'Appearance',
                              icon: Icons.palette_outlined,
                              onTap: () => showKitSettings(
                                ref: ref,
                                page: 'bar.appearance',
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
                                  onTap: () => showKitSettings(
                                    ref: ref,
                                    page: isDock
                                        ? 'dock.behavior'
                                        : 'bar.layout',
                                  ),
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
                            if (!isDock) ...<Widget>[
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
                                value: liveBarHeight.clamp(22.0, 44.0).toDouble(),
                                min: 22.0,
                                max: 44.0,
                                step: 1.0,
                                commitOnRelease: false,
                                text: (v) => '${v.round()} px',
                                onChanged: (v) => _saveBar(
                                  (s) => s.copyWith(barHeight: v),
                                ),
                              ),
                              KitSettingsSlider(
                                label: zh ? '底板透明度' : 'Ground opacity',
                                value: liveSettings.groundOpacity,
                                min: 0.0,
                                max: 1.0,
                                step: 0.05,
                                commitOnRelease: false,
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
                            ] else ...<Widget>[
                              KitSettingsToggle(
                                label: zh ? '显示程序坞' : 'Show Dock',
                                value: kitDockEnabled.value,
                                onChanged: (v) {
                                  kitDockEnabled.value = v;
                                  _recordMutation(nextDockEnabled: v);
                                },
                              ),
                              KitSettingsSegmentedRow<String>(
                                label: zh ? '停靠边' : 'Edge',
                                expanded: true,
                                value: dockPosName,
                                options: <KitSegmentOption<String>>[
                                  KitSegmentOption(
                                    value: 'left',
                                    label: zh ? '左' : 'Left',
                                  ),
                                  KitSegmentOption(
                                    value: 'bottom',
                                    label: zh ? '底' : 'Bot',
                                  ),
                                  KitSegmentOption(
                                    value: 'top',
                                    label: zh ? '顶' : 'Top',
                                  ),
                                  KitSegmentOption(
                                    value: 'right',
                                    label: zh ? '右' : 'Right',
                                  ),
                                ],
                                onChanged: (pos) =>
                                    _applyDock(<String, Object?>{'position': pos}),
                              ),
                              KitSettingsSegmentedRow<String>(
                                label: zh ? '显示方式' : 'Visibility',
                                expanded: true,
                                value: dockVis,
                                options: <KitSegmentOption<String>>[
                                  KitSegmentOption(
                                    value: 'always',
                                    label: zh ? '常驻' : 'Always',
                                  ),
                                  KitSegmentOption(
                                    value: 'smart',
                                    label: zh ? '智能' : 'Smart',
                                  ),
                                  KitSegmentOption(
                                    value: 'persistent',
                                    label: zh ? '自动隐藏' : 'Auto',
                                  ),
                                ],
                                onChanged: (vis) => _applyDock(
                                  <String, Object?>{'visibility': vis},
                                ),
                              ),
                              KitSettingsSegmentedRow<String>(
                                label: zh ? '底板形状' : 'Shape',
                                expanded: true,
                                value: dockShape,
                                options: <KitSegmentOption<String>>[
                                  KitSegmentOption(
                                    value: 'floating',
                                    label: zh ? '悬浮胶囊' : 'Floating',
                                  ),
                                  KitSegmentOption(
                                    value: 'bar',
                                    label: zh ? '任务栏' : 'Bar',
                                  ),
                                ],
                                onChanged: (shape) =>
                                    _applyDock(<String, Object?>{'shape': shape}),
                              ),
                              KitSettingsSlider(
                                label: zh ? '图标大小' : 'Icon size',
                                value: dockIconSize.clamp(28.0, 72.0).toDouble(),
                                min: 28.0,
                                max: 72.0,
                                step: 2.0,
                                commitOnRelease: false,
                                text: (v) => '${v.round()} px',
                                onChanged: (v) =>
                                    _applyDock(<String, Object?>{'iconSize': v}),
                              ),
                              KitSettingsToggle(
                                label: zh ? '悬停放大' : 'Hover magnification',
                                value: dockMag,
                                onChanged: (v) => _applyDock(
                                  <String, Object?>{'magnification': v},
                                ),
                              ),
                              if (dockMag)
                                KitSettingsSlider(
                                  label: zh ? '放大强度' : 'Magnification',
                                  value: dockMagAmt.clamp(0.0, 1.0).toDouble(),
                                  min: 0.0,
                                  max: 1.0,
                                  step: 0.1,
                                  commitOnRelease: false,
                                  text: (v) => '${(v * 100).round()}%',
                                  onChanged: (v) => _applyDock(
                                    <String, Object?>{'magnificationAmount': v},
                                  ),
                                ),
                              KitSettingsToggle(
                                label: zh ? '最小化窗口缩略图' : 'Minimized thumbnails',
                                value: dockShowMin,
                                onChanged: (v) => _applyDock(
                                  <String, Object?>{'showMinimizedWindows': v},
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              zh
                                  ? '面板与弹窗直达工坊'
                                  : 'Panel & Popover Studio',
                              style: KitSettingsType.sectionTitle(context),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: <Widget>[
                                KitSettingsButton(
                                  label: zh ? '控制中心布局' : 'Control Centre',
                                  onTap: () {
                                    registerCoreShellManifests();
                                    shellManifestRegistry.cloneSurfaceToUser(
                                      style.archetype.name,
                                      'primaryPanel',
                                    );
                                    widget.onClose();
                                    showKitSettings(
                                      ref: ref,
                                      page: 'shell.modules',
                                    );
                                  },
                                ),
                                KitSettingsButton(
                                  label: zh ? '通知与侧栏' : 'Notifications / Drawer',
                                  onTap: () {
                                    registerCoreShellManifests();
                                    shellManifestRegistry.cloneSurfaceToUser(
                                      style.archetype.name,
                                      'notificationPanel',
                                    );
                                    widget.onClose();
                                    showKitSettings(
                                      ref: ref,
                                      page: 'shell.modules',
                                    );
                                  },
                                ),
                              ],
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
