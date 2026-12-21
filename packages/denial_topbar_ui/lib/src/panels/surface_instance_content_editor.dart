import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options_ui.dart'
    show KitOptionChipGroupRow;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

const List<String> _kDockEmbeddedWidgetIds = <String>[
  'clock',
  'media',
  'vitals',
  'caffeine',
  'privacy',
  'clipboard',
  'workspaces',
  'spectrum',
  'status',
];

const List<String> _kIslandCardModules = <String>[
  'media',
  'timer',
  'notifications',
  'charging',
  'home',
];

String _dockOrderItemLabel(DockOrderItem item, {required bool zh}) {
  return switch (item.kind) {
    DockOrderItemKind.app =>
      '${zh ? '应用' : 'App'}: ${item.refId.split('.').first}',
    DockOrderItemKind.appGroup =>
      '${zh ? '分组' : 'Group'}: ${item.refId}',
    DockOrderItemKind.widget =>
      '${zh ? '组件' : 'Widget'}: ${item.refId}',
    DockOrderItemKind.launcher => zh ? '启动台' : 'Launcher',
    DockOrderItemKind.runningApps => zh ? '运行中应用流' : 'Running Apps',
    DockOrderItemKind.stacks => zh ? '叠放文件夹' : 'Stacks',
    DockOrderItemKind.minimized => zh ? '最小化窗口' : 'Minimized',
    DockOrderItemKind.trash => zh ? '废纸篓' : 'Trash',
    DockOrderItemKind.divider => zh ? '分隔线' : 'Divider',
    DockOrderItemKind.spacer => zh ? '弹性空白' : 'Spacer',
  };
}

/// Per-instance material, per-`surfaceId` glass optics, and kind-specific
/// content editor (Bar zones/options reset, Dock mixed `dockOrder`, Island cards).
class SurfaceInstanceContentEditor extends StatelessWidget {
  const SurfaceInstanceContentEditor({
    required this.inst,
    required this.zh,
    required this.onUpsert,
    super.key,
  });

  final ShellSurfaceInstanceConfig inst;
  final bool zh;
  final ValueChanged<ShellSurfaceInstanceConfig> onUpsert;

  @override
  Widget build(BuildContext context) {
    final glassOv = kitGlassSurfaces.rawOfSurface(inst.surfaceId);
    final mat = inst.material ?? ShellSurfaceMaterial.inherit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSegmentedRow<ShellSurfaceMaterial>(
          label: zh ? '实例材质覆盖' : 'Surface Material',
          expanded: true,
          value: mat,
          options: <KitSegmentOption<ShellSurfaceMaterial>>[
            KitSegmentOption<ShellSurfaceMaterial>(
              value: ShellSurfaceMaterial.inherit,
              label: zh ? '默认' : 'Default',
            ),
            KitSegmentOption<ShellSurfaceMaterial>(
              value: ShellSurfaceMaterial.liquidGlass,
              label: zh ? '液态玻璃' : 'Liquid',
            ),
            KitSegmentOption<ShellSurfaceMaterial>(
              value: ShellSurfaceMaterial.blur,
              label: zh ? '高斯模糊' : 'Blur',
            ),
            KitSegmentOption<ShellSurfaceMaterial>(
              value: ShellSurfaceMaterial.solid,
              label: zh ? '纯色' : 'Solid',
            ),
            KitSegmentOption<ShellSurfaceMaterial>(
              value: ShellSurfaceMaterial.frameless,
              label: zh ? '无边框' : 'Clear',
            ),
          ],
          onChanged: (next) => onUpsert(
            inst.copyWith(
              material: () =>
                  next == ShellSurfaceMaterial.inherit ? null : next,
            ),
          ),
        ),
        KitSettingsSlider(
          label: zh ? '实例磨砂度' : 'Instance Frost',
          value: glassOv.frost ?? 1.0,
          min: 0.0,
          max: 1.5,
          step: 0.05,
          text: (v) => glassOv.frost == null
              ? (zh ? '跟随层级' : 'Follow')
              : '${(v * 100).round()}%',
          onReset: glassOv.frost != null
              ? () => kitGlassSurfaces.updateSurface(
                  inst.surfaceId,
                  (cur) => cur.copyWith(frost: () => null),
                )
              : null,
          onChanged: (v) => kitGlassSurfaces.updateSurface(
            inst.surfaceId,
            (cur) => cur.copyWith(frost: () => v),
          ),
        ),
        KitSettingsSlider(
          label: zh ? '实例折射强度' : 'Instance Refraction',
          value: glassOv.refraction ?? 1.0,
          min: 0.0,
          max: 1.5,
          step: 0.05,
          text: (v) => glassOv.refraction == null
              ? (zh ? '跟随层级' : 'Follow')
              : '${(v * 100).round()}%',
          onReset: glassOv.refraction != null
              ? () => kitGlassSurfaces.updateSurface(
                  inst.surfaceId,
                  (cur) => cur.copyWith(refraction: () => null),
                )
              : null,
          onChanged: (v) => kitGlassSurfaces.updateSurface(
            inst.surfaceId,
            (cur) => cur.copyWith(refraction: () => v),
          ),
        ),
        if (glassOv.hasOverrides)
          KitSettingsRow(
            label: zh ? '重置实例光学参数' : 'Reset Instance Optics',
            trailing: KitSettingsButton(
              label: zh ? '恢复默认' : 'Reset',
              onTap: () => kitGlassSurfaces.clearSurface(inst.surfaceId),
            ),
          ),
        switch (inst.kind) {
          ShellSurfaceInstanceKind.bar => _buildBarSection(),
          ShellSurfaceInstanceKind.dock => _buildDockSection(),
          ShellSurfaceInstanceKind.island => _buildIslandSection(),
        },
      ],
    );
  }

  Widget _buildBarSection() {
    final leftCount = inst.leftItems?.length ?? 0;
    final centerCount = inst.centerItems?.length ?? 0;
    final rightCount = inst.rightItems?.length ?? 0;
    final hasPartCustom =
        inst.partOptions.isNotEmpty ||
        inst.partGestures.isNotEmpty ||
        inst.capsuleGroups.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsRow(
          label: zh ? '实例区域部件数' : 'Bar Zones (L/C/R)',
          trailing: Text('$leftCount / $centerCount / $rightCount'),
        ),
        if (hasPartCustom)
          KitSettingsRow(
            label: zh
                ? '独立配置 (${inst.partOptions.length} 部件选项 / ${inst.partGestures.length} 手势)'
                : 'Instance Overrides (${inst.partOptions.length} opts / ${inst.partGestures.length} gestures)',
            trailing: KitSettingsButton(
              label: zh ? '清空自定义' : 'Clear',
              onTap: () => onUpsert(
                inst.copyWith(
                  partOptions: const <String, Map<String, Object?>>{},
                  partGestures: const <String, Map<String, Object?>>{},
                  capsuleGroups: const <BarCapsuleGroupSpec>[],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDockSection() {
    final widgets = inst.embeddedWidgets ?? const <String>[];
    final order = inst.dockOrder;
    final seededOrder = order ??
        deriveDefaultDockOrder(
          pinnedAppIds: inst.pinnedApps ?? const <String>[],
          embeddedWidgets: widgets,
          showTrash: inst.showTrash ?? true,
          showRunningApps: inst.showRunningApps ?? true,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '显示运行中未固定应用' : 'Show Running Apps',
          value: inst.showRunningApps ?? true,
          onChanged: (v) => onUpsert(inst.copyWith(showRunningApps: () => v)),
        ),
        KitSettingsToggle(
          label: zh ? '显示废纸篓' : 'Show Trash',
          value: inst.showTrash ?? true,
          onChanged: (v) => onUpsert(inst.copyWith(showTrash: () => v)),
        ),
        KitSettingsToggle(
          label: zh ? '悬停缩放放大' : 'Hover Magnification',
          value: inst.magnification ?? true,
          onChanged: (v) => onUpsert(inst.copyWith(magnification: () => v)),
        ),
        KitOptionChipGroupRow(
          label: zh ? '程序坞嵌入小组件' : 'Embedded Widgets',
          children: <Widget>[
            for (final wid in _kDockEmbeddedWidgetIds)
              KitSettingsChip(
                label: wid,
                selected: widgets.contains(wid),
                onTap: () {
                  final next = List<String>.of(widgets);
                  if (!next.remove(wid)) next.add(wid);
                  onUpsert(inst.copyWith(embeddedWidgets: () => next));
                },
              ),
          ],
        ),
        KitSettingsToggle(
          label: zh ? 'DMS 混合排序序列 (order[])' : 'Unified Mixed Dock Order',
          value: order != null,
          onChanged: (v) => onUpsert(
            inst.copyWith(dockOrder: () => v ? seededOrder : null),
          ),
        ),
        if (order != null) ...<Widget>[
          KitOptionChipGroupRow(
            label: zh ? '插入混排单元' : 'Insert Mixed Item',
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '+ 分隔线' : '+ Divider',
                icon: Icons.add_rounded,
                selected: false,
                onTap: () {
                  final next = insertDockOrderItem(
                    order,
                    DockOrderItem(
                      id: 'divider_${DateTime.now().microsecondsSinceEpoch}',
                      kind: DockOrderItemKind.divider,
                    ),
                    order.length,
                  );
                  onUpsert(inst.copyWith(dockOrder: () => next));
                },
              ),
              KitSettingsChip(
                label: zh ? '+ 空白' : '+ Spacer',
                icon: Icons.add_rounded,
                selected: false,
                onTap: () {
                  final next = insertDockOrderItem(
                    order,
                    DockOrderItem(
                      id: 'spacer_${DateTime.now().microsecondsSinceEpoch}',
                      kind: DockOrderItemKind.spacer,
                    ),
                    order.length,
                  );
                  onUpsert(inst.copyWith(dockOrder: () => next));
                },
              ),
              for (final wid in const <String>['clock', 'media', 'vitals'])
                KitSettingsChip(
                  label: '+ $wid',
                  icon: Icons.widgets_rounded,
                  selected: false,
                  onTap: () {
                    final next = insertDockOrderItem(
                      order,
                      DockOrderItem(
                        id: 'widget:${wid}_${DateTime.now().microsecondsSinceEpoch}',
                        kind: DockOrderItemKind.widget,
                        refId: wid,
                      ),
                      order.length,
                    );
                    onUpsert(inst.copyWith(dockOrder: () => next));
                  },
                ),
            ],
          ),
          for (var i = 0; i < order.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${i + 1}. ${_dockOrderItemLabel(order[i], zh: zh)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (i > 0)
                    KitSettingsButton(
                      label: '↑',
                      onTap: () => onUpsert(
                        inst.copyWith(
                          dockOrder: () => reorderDockOrder(order, i, i - 1),
                        ),
                      ),
                    ),
                  if (i < order.length - 1) ...<Widget>[
                    const SizedBox(width: 4),
                    KitSettingsButton(
                      label: '↓',
                      onTap: () => onUpsert(
                        inst.copyWith(
                          dockOrder: () => reorderDockOrder(order, i, i + 1),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  KitSettingsButton(
                    label: '×',
                    danger: true,
                    onTap: () => onUpsert(
                      inst.copyWith(
                        dockOrder: () => removeDockOrderItem(order, order[i].id),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildIslandSection() {
    final modules = inst.cardModules ?? _kIslandCardModules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitOptionChipGroupRow(
          label: zh ? '实时卡片模块' : 'Live Activity Modules',
          children: <Widget>[
            for (final mod in _kIslandCardModules)
              KitSettingsChip(
                label: mod,
                selected: modules.contains(mod),
                onTap: () {
                  final next = List<String>.of(modules);
                  if (!next.remove(mod)) next.add(mod);
                  onUpsert(inst.copyWith(cardModules: () => next));
                },
              ),
          ],
        ),
        KitSettingsToggle(
          label: zh ? '显示歌词进度' : 'Show Lyrics',
          value: inst.showLyrics ?? true,
          onChanged: (v) => onUpsert(inst.copyWith(showLyrics: () => v)),
        ),
        KitSettingsToggle(
          label: zh ? '显示音频频谱' : 'Show Audio Spectrum',
          value: inst.showSpectrum ?? true,
          onChanged: (v) => onUpsert(inst.copyWith(showSpectrum: () => v)),
        ),
      ],
    );
  }
}
