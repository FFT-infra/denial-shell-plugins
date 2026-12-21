import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart' show kitSettingsRoute;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_surface_outline.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options_ui.dart'
    show KitOptionChipGroupRow;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'surface_instance_content_editor.dart';
import 'surface_monitor_override_controls.dart';

/// Dual-track Surface Instances + Per-Display Override manager card for Bars,
/// Docks, and Standalone Dynamic Islands.
class SurfaceInstancesManagerCard extends ConsumerStatefulWidget {
  const SurfaceInstancesManagerCard({
    this.compactInLayout = true,
    super.key,
  });

  final bool compactInLayout;

  @override
  ConsumerState<SurfaceInstancesManagerCard> createState() =>
      _SurfaceInstancesManagerCardState();
}

class _SurfaceInstancesManagerCardState
    extends ConsumerState<SurfaceInstancesManagerCard> {
  String? _selectedId;
  bool _expanded = false;
  bool _showCorners = false;
  int _lastRouteNonce = -1;

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Sidebar shortcuts for Bars, Docks and Islands deep link with
  /// `focusId: 'instance.<surfaceId>'`. Selecting and expanding the matching
  /// instance here makes the anchor below actually exist before it scrolls.
  void _onRouteChanged() {
    if (!mounted) return;
    final route = kitSettingsRoute.value;
    final focus = route?.focusId;
    if (route == null ||
        focus == null ||
        route.nonce == _lastRouteNonce ||
        !focus.startsWith('instance.')) {
      return;
    }
    final id = focus.substring('instance.'.length);
    if (id.isEmpty) return;
    _lastRouteNonce = route.nonce;
    if (_selectedId == id && _expanded) return;
    // The route may be published from inside a build; defer the state change
    // one frame so this listener stays legal.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedId = id;
        _expanded = true;
      });
    });
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRouteChanged());
    shellSurfaceInstances.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
    kitMonitorSyncEnabled.addListener(_changed);
    kitBarMonitorOverrides.addListener(_changed);
    kitDockMonitorOverrides.addListener(_changed);
    kitIslandMonitorOverrides.addListener(_changed);
    kitGlassSurfaces.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    shellSurfaceInstances.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    kitMonitorSyncEnabled.removeListener(_changed);
    kitBarMonitorOverrides.removeListener(_changed);
    kitDockMonitorOverrides.removeListener(_changed);
    kitIslandMonitorOverrides.removeListener(_changed);
    kitGlassSurfaces.removeListener(_changed);
    super.dispose();
  }

  List<ShellSurfaceInstanceConfig> _collectAllInstances(
    ShellManifest? manifest,
  ) {
    final list = <ShellSurfaceInstanceConfig>[];
    final seen = <String>{};
    if (manifest != null) {
      for (final s in manifest.surfaces) {
        if (s.role != ShellSurfaceRole.bar &&
            s.role != ShellSurfaceRole.dock &&
            s.role != ShellSurfaceRole.island) {
          continue;
        }
        if (!seen.add(s.id)) continue;
        list.add(
          shellSurfaceInstances.byId(s.id) ??
              ShellSurfaceInstanceConfig.fromManifestSurface(s),
        );
      }
    }
    for (final inst in shellSurfaceInstances.instances) {
      if (seen.add(inst.surfaceId)) {
        list.add(inst);
      }
    }
    return list;
  }

  IconData _iconForKind(ShellSurfaceInstanceKind kind) => switch (kind) {
    ShellSurfaceInstanceKind.bar => Icons.horizontal_rule_rounded,
    ShellSurfaceInstanceKind.dock => Icons.dock_rounded,
    ShellSurfaceInstanceKind.island => Icons.podcasts_rounded,
  };

  void _upsertInstance(ShellSurfaceInstanceConfig next) {
    shellSurfaceInstances.upsert(next);
  }

  void _addBar(bool zh) {
    final created = shellSurfaceInstances.createBar(
      name: zh
          ? '附加边栏 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.bar).length + 1}'
          : null,
      edge: ShellSurfaceEdge.bottom,
      thickness: 32,
      reserveWorkArea: true,
    );
    setState(() {
      _selectedId = created.surfaceId;
      _expanded = true;
    });
  }

  void _addDock(bool zh) {
    final created = shellSurfaceInstances.createDock(
      name: zh
          ? '附加程序坞 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.dock).length + 1}'
          : null,
      edge: ShellSurfaceEdge.bottom,
      thickness: 68,
      iconSize: 42,
    );
    setState(() {
      _selectedId = created.surfaceId;
      _expanded = true;
    });
  }

  void _addIsland(bool zh) {
    final created = shellSurfaceInstances.createIsland(
      name: zh
          ? '独立灵动岛 ${shellSurfaceInstances.ofKind(ShellSurfaceInstanceKind.island).length + 1}'
          : null,
      islandMode: 'edgeNotch',
      height: 34,
    );
    setState(() {
      _selectedId = created.surfaceId;
      _expanded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final allInstances = _collectAllInstances(manifest);
    final layout = ref.watch(displayLayoutProvider);
    final outputNames = <String>[
      for (final o in layout?.outputs ?? const [])
        if (!o.inputOnly && o.name.trim().isNotEmpty) o.name.trim(),
    ];
    final primaryOutputName = layout?.mainOutput?.name;
    final selected =
        allInstances.where((i) => i.surfaceId == _selectedId).firstOrNull ??
        allInstances.firstOrNull;
    final syncEnabled = kitMonitorSyncEnabled.value;

    final Widget content = KitSettingsSection(
      title: zh ? '多实例与分屏配置' : 'Surface Instances & Multi-Display',
      note: zh
          ? '可同时挂载多个边栏、程序坞或独立灵动岛，并切换“跨屏同步”或按单个显示器独立覆盖样式与工作区留空。'
          : 'Run multiple Bars, Docks, and Standalone Islands simultaneously, or turn off display sync to customize any screen independently.',
      bottomGap: widget.compactInLayout ? 10 : 18,
      trailing: KitSettingsButton(
        label: _expanded
            ? (zh ? '收起详情' : 'Collapse')
            : (zh ? '展开配置' : 'Configure'),
        onTap: () => setState(() => _expanded = !_expanded),
      ),
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '跨屏同步主配置' : 'Sync Primary Config Across Displays',
          note: syncEnabled
              ? (zh
                    ? '已开启跨屏同步；仍可通过新增多实例按屏幕筛选显示。'
                    : 'Primary appearance syncs across displays.')
              : (zh
                    ? '已关闭全局同步，下方分屏覆盖生效。'
                    : 'Per-display overrides active for every screen.'),
          value: syncEnabled,
          onChanged: (v) {
            kitMonitorSyncEnabled.value = v;
            if (!v && !_expanded) setState(() => _expanded = true);
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '+ 新增边栏' : '+ Add Bar',
                icon: Icons.add_rounded,
                onTap: () => _addBar(zh),
              ),
              KitSettingsButton(
                label: zh ? '+ 新增程序坞' : '+ Add Dock',
                icon: Icons.add_rounded,
                onTap: () => _addDock(zh),
              ),
              KitSettingsButton(
                label: zh ? '+ 新增灵动岛' : '+ Add Island',
                icon: Icons.add_rounded,
                onTap: () => _addIsland(zh),
              ),
            ],
          ),
        ),
        if (allInstances.isNotEmpty)
          KitOptionChipGroupRow(
            label: zh ? '当前桌面实例' : 'Active Surface Instances',
            children: <Widget>[
              for (final inst in allInstances)
                KitSettingsChip(
                  icon: _iconForKind(inst.kind),
                  label: inst.enabled
                      ? inst.name
                      : '${inst.name} (${zh ? '已禁用' : 'Off'})',
                  selected: selected?.surfaceId == inst.surfaceId,
                  onTap: () => setState(() {
                    _selectedId = inst.surfaceId;
                    _expanded = true;
                  }),
                ),
            ],
          ),
        if (_expanded && selected != null)
          // Anchor the whole editor block, outside the nested scroll view, so
          // a sidebar `instance.<surfaceId>` deep link scrolls this page and
          // not the editor's own 280px viewport.
          KitSettingsAnchor(
            anchorId: 'instance.${selected.surfaceId}',
            child: _wrapScrollableIfCompact(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildInstanceEditor(context, selected, outputNames, zh),
                  SurfaceInstanceContentEditor(
                    inst: selected,
                    zh: zh,
                    onUpsert: _upsertInstance,
                  ),
                  if (!syncEnabled)
                    SurfacePerDisplayOverridePanel(
                      kind: selected.kind,
                      outputNames: outputNames,
                      primaryOutputName: primaryOutputName,
                      selectedInstance: selected,
                      onUpsertInstance: _upsertInstance,
                    ),
                ],
              ),
            ),
          ),
      ],
    );

    return widget.compactInLayout
        ? Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
            child: content,
          )
        : content;
  }

  Widget _wrapScrollableIfCompact(Widget child) {
    if (!widget.compactInLayout) return child;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: SingleChildScrollView(child: child),
    );
  }

  Widget _buildInstanceEditor(
    BuildContext context,
    ShellSurfaceInstanceConfig inst,
    List<String> outputNames,
    bool zh,
  ) {
    final storedOverride = shellSurfaceInstances.byId(inst.surfaceId) != null;
    final maxThick = inst.kind == ShellSurfaceInstanceKind.island
        ? 56.0
        : (inst.kind == ShellSurfaceInstanceKind.dock ? 110.0 : 72.0);
    final minThick = inst.kind == ShellSurfaceInstanceKind.island ? 24.0 : 22.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh
              ? '启用实例 ${inst.name}'
              : 'Enable ${inst.kind.label(chinese: false)} ${inst.name}',
          value: inst.enabled,
          onChanged: (v) => _upsertInstance(inst.copyWith(enabled: v)),
        ),
        if (inst.kind == ShellSurfaceInstanceKind.island)
          KitSettingsSegmentedRow<String>(
            label: zh ? '灵动岛模式' : 'Island Mode',
            expanded: true,
            value: inst.islandMode ?? 'edgeNotch',
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'edgeNotch',
                label: zh ? '刘海' : 'Notch',
              ),
              KitSegmentOption<String>(
                value: 'topFloating',
                label: zh ? '顶浮' : 'Top',
              ),
              KitSegmentOption<String>(
                value: 'bottomFloating',
                label: zh ? '底浮' : 'Bottom',
              ),
              KitSegmentOption<String>(
                value: 'cornerHud',
                label: zh ? '角标' : 'Corner',
              ),
              KitSegmentOption<String>(value: 'bar', label: zh ? '栏内' : 'Bar'),
            ],
            onChanged: (m) =>
                _upsertInstance(inst.copyWith(islandMode: () => m)),
          )
        else
          KitSettingsSegmentedRow<ShellSurfaceEdge>(
            label: zh ? '停靠边缘' : 'Screen Edge',
            expanded: true,
            value: inst.edge,
            options: <KitSegmentOption<ShellSurfaceEdge>>[
              KitSegmentOption<ShellSurfaceEdge>(
                value: ShellSurfaceEdge.top,
                label: zh ? '顶边' : 'Top',
              ),
              KitSegmentOption<ShellSurfaceEdge>(
                value: ShellSurfaceEdge.bottom,
                label: zh ? '底边' : 'Bottom',
              ),
              KitSegmentOption<ShellSurfaceEdge>(
                value: ShellSurfaceEdge.left,
                label: zh ? '左侧' : 'Left',
              ),
              KitSegmentOption<ShellSurfaceEdge>(
                value: ShellSurfaceEdge.right,
                label: zh ? '右侧' : 'Right',
              ),
            ],
            onChanged: (e) => _upsertInstance(inst.copyWith(edge: e)),
          ),
        KitSettingsSlider(
          label: inst.kind == ShellSurfaceInstanceKind.island
              ? (zh ? '灵动岛高度' : 'Island Height')
              : (zh ? '厚度尺寸' : 'Thickness'),
          value: inst.thickness.clamp(minThick, maxThick).toDouble(),
          min: minThick,
          max: maxThick,
          step: 1,
          text: (v) => '${v.round()} px',
          onChanged: (v) =>
              _upsertInstance(inst.copyWith(thickness: v.roundToDouble())),
        ),
        if (inst.kind == ShellSurfaceInstanceKind.dock)
          KitSettingsSlider(
            label: zh ? '程序坞图标尺寸' : 'Dock Icon Size',
            value: inst.iconSize ?? 42.0,
            min: 24,
            max: 88,
            step: 2,
            text: (v) => '${v.round()} px',
            onChanged: (v) => _upsertInstance(
              inst.copyWith(iconSize: () => v.roundToDouble()),
            ),
          ),
        if (inst.kind == ShellSurfaceInstanceKind.bar)
          KitSettingsSegmentedRow<String>(
            label: zh ? '形态样式' : 'Bar Shape',
            expanded: true,
            value: inst.shape.isEmpty ? 'strip' : inst.shape,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'strip',
                label: zh ? '贴边条' : 'Strip',
              ),
              KitSegmentOption<String>(
                value: 'floating',
                label: zh ? '悬浮舱' : 'Floating',
              ),
              KitSegmentOption<String>(
                value: 'islands',
                label: zh ? '分段岛' : 'Islands',
              ),
            ],
            onChanged: (sh) => _upsertInstance(inst.copyWith(shape: sh)),
          )
        else if (inst.kind == ShellSurfaceInstanceKind.dock)
          KitSettingsSegmentedRow<String>(
            label: zh ? '程序坞形态' : 'Dock Shape',
            expanded: true,
            value: inst.shape.isEmpty ? 'floating' : inst.shape,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'floating',
                label: zh ? '悬浮胶囊' : 'Floating',
              ),
              KitSegmentOption<String>(
                value: 'strip',
                label: zh ? '贴边任务栏' : 'Edge Bar',
              ),
            ],
            onChanged: (sh) => _upsertInstance(inst.copyWith(shape: sh)),
          ),
        if (inst.kind == ShellSurfaceInstanceKind.bar ||
            inst.kind == ShellSurfaceInstanceKind.island)
          KitCapsGate.withAction(
            supported:
                inst.kind != ShellSurfaceInstanceKind.island ||
                (inst.material != null &&
                    inst.material != ShellSurfaceMaterial.frameless),
            icon: Icons.rounded_corner_rounded,
            title: zh ? '无边框灵动岛不使用几何轮廓' : 'Frameless Island ignores outline shapes',
            message: zh
                ? '切换为玻璃或半透明底板后即可启用斜切、切角等自定义轮廓。'
                : 'Switch this Island to glass or translucent chrome to enable custom silhouettes.',
            actionLabel: zh ? '切换为液态玻璃' : 'Use Liquid Glass',
            onAction: () => _upsertInstance(
              inst.copyWith(material: () => ShellSurfaceMaterial.liquidGlass),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: KitBarShapeBoard(
                spec: KitSurfaceOutlineSpec.fromJson(inst.outline),
                onChanged: (nextSpec) => _upsertInstance(
                  inst.copyWith(
                    outline: () =>
                        nextSpec.isStandard ? null : nextSpec.shape.name,
                  ),
                ),
              ),
            ),
          ),
        if (inst.kind != ShellSurfaceInstanceKind.island) ...<Widget>[
          KitSettingsToggle(
            label: zh ? '自动隐藏' : 'Auto-hide',
            value: inst.autoHide != ShellAutoHideMode.never,
            onChanged: (v) => _upsertInstance(
              inst.copyWith(
                autoHide: v ? ShellAutoHideMode.smart : ShellAutoHideMode.never,
                reserveWorkArea: v ? false : inst.reserveWorkArea,
              ),
            ),
          ),
          KitSettingsToggle(
            label: zh ? '预留窗口工作区' : 'Reserve Work Area',
            value: inst.reserveWorkArea,
            onChanged: (v) =>
                _upsertInstance(inst.copyWith(reserveWorkArea: v)),
          ),
        ],
        KitSettingsSlider(
          label: zh ? '实例背景不透明度' : 'Background Opacity',
          value: inst.backgroundOpacity ?? 0.65,
          min: 0.0,
          max: 1.0,
          step: 0.05,
          text: (v) => inst.backgroundOpacity == null
              ? (zh ? '默认' : 'Default')
              : '${(v * 100).round()}%',
          onReset: inst.backgroundOpacity != null
              ? () => _upsertInstance(
                  inst.copyWith(backgroundOpacity: () => null),
                )
              : null,
          onChanged: (v) =>
              _upsertInstance(inst.copyWith(backgroundOpacity: () => v)),
        ),
        KitSettingsActionRow(
          label: zh ? '实例四角独立圆角' : '4-Corner Independent Radii',
          trailingText: inst.hasCustomCorners
              ? (zh ? '已定制' : 'Custom')
              : (zh ? '默认' : 'Default'),
          onTap: () => setState(() => _showCorners = !_showCorners),
        ),
        if (_showCorners)
          SurfaceCornerRadiiControls(
            zh: zh,
            topLeft: inst.radiusTopLeft,
            topRight: inst.radiusTopRight,
            bottomLeft: inst.radiusBottomLeft,
            bottomRight: inst.radiusBottomRight,
            onChanged: ({tl, tr, bl, br, bool resetAll = false}) =>
                _upsertInstance(
                  inst.copyWith(
                    radiusTopLeft: tl == null && !resetAll ? null : () => tl,
                    radiusTopRight: tr == null && !resetAll ? null : () => tr,
                    radiusBottomLeft: bl == null && !resetAll
                        ? null
                        : () => bl,
                    radiusBottomRight: br == null && !resetAll
                        ? null
                        : () => br,
                  ),
                ),
          ),
        KitSettingsSegmentedRow<ShellOutputScope>(
          label: zh ? '显示屏幕范围' : 'Target Displays',
          expanded: true,
          value: inst.outputs.scope,
          options: <KitSegmentOption<ShellOutputScope>>[
            KitSegmentOption<ShellOutputScope>(
              value: ShellOutputScope.all,
              label: zh ? '全部' : 'All',
            ),
            KitSegmentOption<ShellOutputScope>(
              value: ShellOutputScope.primary,
              label: zh ? '主屏' : 'Primary',
            ),
            KitSegmentOption<ShellOutputScope>(
              value: ShellOutputScope.include,
              label: zh ? '指定' : 'Specific',
            ),
          ],
          onChanged: (scope) => _upsertInstance(
            inst.copyWith(
              outputs: ShellOutputSelector(
                scope: scope,
                names: scope == ShellOutputScope.include
                    ? (inst.outputs.names.isNotEmpty
                          ? inst.outputs.names
                          : (outputNames.isNotEmpty
                                ? <String>[outputNames.first]
                                : const <String>[]))
                    : const <String>[],
              ),
            ),
          ),
        ),
        if (inst.outputs.scope == ShellOutputScope.include &&
            outputNames.isNotEmpty)
          KitOptionChipGroupRow(
            label: zh ? '指定输出屏幕' : 'Included Displays',
            children: <Widget>[
              for (final out in outputNames)
                KitSettingsChip(
                  label: out,
                  selected: inst.outputs.names.contains(out),
                  onTap: () {
                    final nextNames = Set<String>.of(inst.outputs.names);
                    if (!nextNames.add(out) && nextNames.length > 1) {
                      nextNames.remove(out);
                    }
                    _upsertInstance(
                      inst.copyWith(
                        outputs: ShellOutputSelector(
                          scope: ShellOutputScope.include,
                          names: nextNames.toList(),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        if (inst.userCreated || storedOverride)
          KitSettingsRow(
            label: inst.userCreated
                ? (zh ? '删除自建实例' : 'Remove Custom Instance')
                : (zh ? '还原预设默认实例' : 'Reset Preset Instance'),
            trailing: KitSettingsButton(
              label: inst.userCreated
                  ? (zh ? '删除实例' : 'Delete')
                  : (zh ? '还原默认' : 'Reset'),
              danger: inst.userCreated,
              onTap: () {
                shellSurfaceInstances.remove(inst.surfaceId);
                if (inst.userCreated) _selectedId = null;
              },
            ),
          ),
      ],
    );
  }
}
