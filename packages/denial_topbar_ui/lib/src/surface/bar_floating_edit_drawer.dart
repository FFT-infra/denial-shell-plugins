import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'bar_surface_edit_ops.dart';

/// Plasma 6 / DMS-style floating compact toolbar anchored beside the active
/// menu bar during [kitDesktopEditMode].
class BarFloatingEditDrawer extends ConsumerStatefulWidget {
  const BarFloatingEditDrawer({
    required this.activeSurfaceId,
    required this.barSide,
    required this.barThickness,
    super.key,
  });

  final String activeSurfaceId;
  final PanelEdge barSide;
  final double barThickness;

  @override
  ConsumerState<BarFloatingEditDrawer> createState() =>
      _BarFloatingEditDrawerState();
}

class _BarFloatingEditDrawerState extends ConsumerState<BarFloatingEditDrawer> {
  final TextEditingController _searchCtrl = TextEditingController();
  late String _targetSurfaceId = widget.activeSurfaceId;
  int _targetZone = 2;
  bool _catalogOpen = false;
  bool _surfaceMenuOpen = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    shellSurfaceInstances.addListener(_onExternalChanged);
    kitParts.addListener(_onExternalChanged);
  }

  @override
  void didUpdateWidget(covariant BarFloatingEditDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeSurfaceId != widget.activeSurfaceId &&
        _barOptions().every((e) => e.$1 != _targetSurfaceId)) {
      _targetSurfaceId = widget.activeSurfaceId;
    }
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_onExternalChanged);
    kitParts.removeListener(_onExternalChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onExternalChanged() {
    if (mounted) setState(() {});
  }

  List<(String id, String label)> _barOptions() {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final out = <(String, String)>[];
    final seen = <String>{};
    if (manifest != null) {
      for (final s in manifest.surfaces) {
        if (s.role != ShellSurfaceRole.bar) continue;
        final inst = shellSurfaceInstances.byId(s.id);
        if (inst != null && !inst.enabled) continue;
        if (seen.add(s.id)) {
          out.add((s.id, inst?.name ?? s.id));
        }
      }
    }
    for (final inst in shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.bar)) {
      if (inst.enabled && seen.add(inst.surfaceId)) {
        out.add((inst.surfaceId, inst.name));
      }
    }
    if (out.isEmpty) {
      out.add((widget.activeSurfaceId, 'Top Bar'));
    }
    return out;
  }

  List<String> _collectAddablePartIds(BarZones currentZones) {
    final seen = <String>{};
    final all = <String>[
      ...BarPart.all,
      for (final p in kitParts.partsFor(KitHostKind.bar)) p.id,
      ...BarPart.registeredIds,
    ];
    final needle = _query.trim().toLowerCase();
    final filtered = <String>[];
    final zh = kitIsChinese(context);
    for (final id in all) {
      if (!seen.add(id)) continue;
      if (id == BarPart.gap) continue;
      final label = barPartDisplayLabel(id, chinese: zh).toLowerCase();
      if (needle.isNotEmpty &&
          !label.contains(needle) &&
          !id.toLowerCase().contains(needle)) {
        continue;
      }
      final reg = kitParts[id];
      final single = reg != null ? reg.single : !BarPart.repeats(id);
      if (single && currentZones.contains(id) && id != BarPart.island) {
        continue;
      }
      filtered.add(id);
    }
    return filtered;
  }

  void _insertPart(String partId) {
    final zone = partId == BarPart.island ? 1 : _targetZone;
    final layout = readBarSurfaceLayout(ref, _targetSurfaceId);
    final insertIdx = layout.zones.zone(zone).length;
    moveOrInsertBarPart(
      ref,
      targetSurfaceId: _targetSurfaceId,
      targetZoneIndex: zone,
      targetInsertIndex: insertIdx,
      partId: partId,
      sourceSurfaceId: 'palette',
    );
  }

  Widget _paletteChip({
    required String partId,
    required String label,
    required IconData icon,
    required Color accent,
    required ShellThemeData theme,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _insertPart(partId),
        onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.barPart,
            id: partId,
            sourceSurfaceId: 'palette',
            label: label,
          ),
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
        onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: accent.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 12.5, color: accent),
              const SizedBox(width: 5),
              Text(
                label,
                style: KitSettingsType.caption(
                  context,
                  color: theme.colors.textPrimary,
                ).copyWith(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    ref.watch(barSettingsProvider);
    final layout = readBarSurfaceLayout(ref, _targetSurfaceId);
    final barOptions = _barOptions();
    final addableParts = _catalogOpen
        ? _collectAddablePartIds(layout.zones)
        : const <String>[];

    return SizedBox(
      width: 318,
      child: ShellInputRegion(
        debugLabel: 'Bar Floating Edit Drawer',
        child: GlassCard(
          radius: 16,
          tier: KitTier.popover,
          minOpacity: theme.brightness == Brightness.dark ? 0.72 : 0.84,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.view_column_rounded, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        zh ? '边栏小组件工具箱' : 'Bar Edit Drawer',
                        style: KitSettingsType.rowLabel(
                          context,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    KitSettingsButton(
                      label: zh ? '完成' : 'Done',
                      primary: true,
                      onTap: () => kitDesktopEditMode.value = false,
                    ),
                  ],
                ),
                if (barOptions.length > 1) ...<Widget>[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final (sid, label) in barOptions)
                        KitSettingsChip(
                          label: label,
                          selected: _targetSurfaceId == sid,
                          onTap: () => setState(() => _targetSurfaceId = sid),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                KitSettingsSegmentedRow<int>(
                  label: zh ? '插入区域' : 'Zone',
                  expanded: true,
                  value: _targetZone,
                  options: <KitSegmentOption<int>>[
                    KitSegmentOption(value: 0, label: zh ? '左侧' : 'Left'),
                    KitSegmentOption(value: 1, label: zh ? '居中' : 'Center'),
                    KitSegmentOption(value: 2, label: zh ? '右侧' : 'Right'),
                  ],
                  onChanged: (z) => setState(() => _targetZone = z),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    _paletteChip(
                      partId: BarPart.spacer,
                      label: zh ? '弹性空白' : 'Flex Spacer',
                      icon: Icons.swap_horiz_rounded,
                      accent: accent,
                      theme: theme,
                    ),
                    _paletteChip(
                      partId: BarPart.fixedSpacer,
                      label: zh ? '固定空白' : 'Fixed Spacer',
                      icon: Icons.space_bar_rounded,
                      accent: accent,
                      theme: theme,
                    ),
                    _paletteChip(
                      partId: BarPart.separator,
                      label: zh ? '分隔线' : 'Divider',
                      icon: Icons.vertical_align_center_rounded,
                      accent: accent,
                      theme: theme,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: KitSettingsButton(
                        label: zh ? '+ 添加部件' : '+ Add Widget',
                        icon: Icons.widgets_outlined,
                        primary: _catalogOpen,
                        onTap: () => setState(() {
                          _catalogOpen = !_catalogOpen;
                          if (_catalogOpen) _surfaceMenuOpen = false;
                        }),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: KitSettingsButton(
                        label: zh ? '+ 新增表面' : '+ Add Surface',
                        icon: Icons.add_to_queue_rounded,
                        primary: _surfaceMenuOpen,
                        onTap: () => setState(() {
                          _surfaceMenuOpen = !_surfaceMenuOpen;
                          if (_surfaceMenuOpen) _catalogOpen = false;
                        }),
                      ),
                    ),
                  ],
                ),
                if (_surfaceMenuOpen) ...<Widget>[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      KitSettingsButton(
                        label: zh ? '新增边栏' : 'New Bar',
                        icon: Icons.horizontal_rule_rounded,
                        onTap: () {
                          final created = shellSurfaceInstances.createBar(
                            name: zh
                                ? '附加边栏 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.bar).length + 1}'
                                : null,
                            edge: ShellSurfaceEdge.bottom,
                            thickness: 32,
                          );
                          setState(() {
                            _targetSurfaceId = created.surfaceId;
                            _surfaceMenuOpen = false;
                          });
                        },
                      ),
                      KitSettingsButton(
                        label: zh ? '新增程序坞' : 'New Dock',
                        icon: Icons.dock_rounded,
                        onTap: () {
                          shellSurfaceInstances.createDock(
                            name: zh
                                ? '附加程序坞 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.dock).length + 1}'
                                : null,
                            edge: ShellSurfaceEdge.bottom,
                            thickness: 68,
                          );
                          setState(() => _surfaceMenuOpen = false);
                        },
                      ),
                      KitSettingsButton(
                        label: zh ? '新增灵动岛' : 'New Island',
                        icon: Icons.podcasts_rounded,
                        onTap: () {
                          shellSurfaceInstances.createIsland(
                            name: zh
                                ? '独立灵动岛 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.island).length + 1}'
                                : null,
                            islandMode: 'edgeNotch',
                            height: 34,
                          );
                          setState(() => _surfaceMenuOpen = false);
                        },
                      ),
                    ],
                  ),
                ],
                if (_catalogOpen) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: theme.colors.textPrimary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: KitSettingsType.caption(
                          context,
                          color: theme.colors.textPrimary,
                        ),
                        cursorColor: accent,
                        decoration: InputDecoration(
                          isDense: true,
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: zh
                              ? '搜索部件并点击或拖入顶栏…'
                              : 'Search widgets to click or drag…',
                          hintStyle: KitSettingsType.caption(
                            context,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final id in addableParts)
                            _paletteChip(
                              partId: id,
                              label: barPartDisplayLabel(id, chinese: zh),
                              icon: kitParts[id] != null
                                  ? kitIconForName(kitParts[id]!.iconName)
                                  : Icons.widgets_rounded,
                              accent: accent,
                              theme: theme,
                            ),
                          if (addableParts.isEmpty)
                            Text(
                              zh ? '没有更多可添加的部件' : 'No matching widgets left to add',
                              style: KitSettingsType.caption(context),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Anchored positioning helper returning `[left, top, bottom]` for
/// [BarFloatingEditDrawer] inside a scene stack without overlapping
/// [DesktopEditOverlay].
({double? left, double? top, double? bottom}) barFloatingDrawerOffsets({
  required PanelEdge barSide,
  required double barThickness,
}) => (
  left: switch (barSide) {
    PanelEdge.left => barThickness + 16,
    _ => 16.0,
  },
  top: switch (barSide) {
    PanelEdge.top => barThickness + 76,
    PanelEdge.left || PanelEdge.right => 76.0,
    _ => null,
  },
  bottom: barSide == PanelEdge.bottom ? barThickness + 16 : null,
);

/// Floating cursor-following drag preview pill rendered cleanly inside a
/// full-output `Positioned.fill` in [ShellLayerHost] while
/// [shellCrossSurfaceDragBus.isDragging] is true.
class ShellCrossSurfaceDragGhostOverlay extends StatelessWidget {
  const ShellCrossSurfaceDragGhostOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (overlayCtx, constraints) => ListenableBuilder(
          listenable: kitCrossSurfaceDragListenable,
          builder: (context, _) {
            final payload = shellCrossSurfaceDragBus.activePayload;
            final pt = shellCrossSurfaceDragBus.pointer;
            final hover = shellCrossSurfaceDragBus.hover;
            if (payload == null ||
                pt == null ||
                (payload.kind == ShellDragPayloadKind.ccTile && hover == null)) {
              return const SizedBox.shrink();
            }
            final ro = overlayCtx.findRenderObject();
            if (ro is! RenderBox || !ro.hasSize) {
              return const SizedBox.shrink();
            }
            final local = ro.globalToLocal(Offset(pt.dx, pt.dy));
            final bounds = Offset.zero & ro.size;
            if (!bounds.inflate(32).contains(local)) {
              return const SizedBox.shrink();
            }

            final zh = kitIsChinese(context);
            final theme = context.shellTheme;
            final accent = KitStyle.of(context).accent(theme);
            final isRemove = hover?.isRemoveZone == true;
            final isMerge = hover?.mergeTargetId != null;
            final islandHint = payload.kind == ShellDragPayloadKind.islandHost
                ? payload.extra['snapHint']?.toString()
                : null;

            final String? hint;
            final Color tint;
            if (isRemove) {
              hint = zh ? '松手移除' : 'Release to remove';
              tint = const Color(0xffff453a);
            } else if (isMerge) {
              hint = zh ? '松手合并分组' : 'Merge into group';
              tint = const Color(0xff30d158);
            } else if (islandHint != null && islandHint.isNotEmpty) {
              hint = islandHint;
              tint = accent;
            } else if (hover != null &&
                (hover.targetSurfaceId == 'dock' ||
                    hover.targetSurfaceId.startsWith('dock.'))) {
              hint = payload.kind == ShellDragPayloadKind.launcherApp
                  ? (zh ? '固定到程序坞' : 'Pin to Dock')
                  : (zh ? '嵌入程序坞' : 'Embed in Dock');
              tint = accent;
            } else if (hover != null) {
              hint = zh ? '放置到此处' : 'Drop here';
              tint = accent;
            } else {
              hint = null;
              tint = accent;
            }

            final title = payload.label.isNotEmpty ? payload.label : payload.id;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned(
                  left: (local.dx + 14)
                      .clamp(4.0, (ro.size.width - 140).clamp(4.0, ro.size.width)),
                  top: (local.dy + 14)
                      .clamp(4.0, (ro.size.height - 44).clamp(4.0, ro.size.height)),
                  child: GlassCard(
                    radius: 10,
                    tier: KitTier.popover,
                    minOpacity: 0.85,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tint, width: 1.2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            title,
                            style: KitTypography.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          if (hint != null) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                hint,
                                style: KitTypography.caption.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: tint,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
