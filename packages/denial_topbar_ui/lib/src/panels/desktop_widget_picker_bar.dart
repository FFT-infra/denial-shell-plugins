import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import '../panels/widgets.dart' show widgetIconFor;
import '../surface/desktop_widget_inline_editor.dart';
import '../surface/shell_desktop_widgets_store.dart';

/// Contextual drawer panel inside [DesktopEditOverlay] letting users add
/// quick widgets or ANY widget from [KitWidgetRegistry] (28+ built-in &
/// QuickJS custom desktop widgets), inspect, configure, and remove them.
class DesktopWidgetPickerSection extends ConsumerStatefulWidget {
  const DesktopWidgetPickerSection({
    required this.onAdded,
    required this.onRemoved,
    this.availableOutputs = const <String>[],
    super.key,
  });

  final ValueChanged<KitDesktopWidgetKind> onAdded;
  final ValueChanged<String> onRemoved;
  final List<String> availableOutputs;

  @override
  ConsumerState<DesktopWidgetPickerSection> createState() =>
      _DesktopWidgetPickerSectionState();
}

class _DesktopWidgetPickerSectionState
    extends ConsumerState<DesktopWidgetPickerSection> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  KitWidgetCategory? _category;
  String _targetOutput = '';

  @override
  void initState() {
    super.initState();
    kitWidgetRegistry.addListener(_onCatalogChanged);
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q != _query && mounted) setState(() => _query = q);
    });
  }

  @override
  void dispose() {
    kitWidgetRegistry.removeListener(_onCatalogChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onCatalogChanged() {
    if (mounted) setState(() {});
  }

  String _effectiveTargetOutput() {
    if (_targetOutput.isNotEmpty &&
        widget.availableOutputs.contains(_targetOutput)) {
      return _targetOutput;
    }
    return widget.availableOutputs.isNotEmpty ? widget.availableOutputs.first : '';
  }

  void _addKind(KitDesktopWidgetKind kind) {
    final targetOut = _effectiveTargetOutput();
    if (targetOut.isEmpty) {
      widget.onAdded(kind);
    } else {
      addUserDesktopWidget(kind, outputName: targetOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final targetOut = _effectiveTargetOutput();
    final specs = <KitWidgetSpec>[
      for (final spec in kitWidgetRegistry.all)
        if ((_category == null || spec.category == _category) &&
            (_query.isEmpty ||
                spec.id.toLowerCase().contains(_query) ||
                spec.title.toLowerCase().contains(_query) ||
                context.tr(spec.title).toLowerCase().contains(_query) ||
                spec.description.toLowerCase().contains(_query)))
          spec,
    ];

    return ValueListenableBuilder<List<KitDesktopWidgetItem>>(
      valueListenable: userDesktopWidgets,
      builder: (context, items, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              zh ? '快速添加桌面小组件' : 'Quick Add Desktop Widgets',
              style: KitSettingsType.sectionTitle(context),
            ),
            const SizedBox(height: 4),
            Text(
              zh
                  ? '点击添加到桌面或拖入画布。支持智能对齐、框选与 15° 旋转。'
                  : 'Click or drag onto any display. Supports smart guides, lasso select, and 15-deg rotation.',
              style: KitSettingsType.note(context),
            ),
            if (widget.availableOutputs.length > 1) ...<Widget>[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final out in widget.availableOutputs)
                    KitSettingsChip(
                      label: out,
                      selected: targetOut == out,
                      onTap: () => setState(() => _targetOutput = out),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final kind in KitDesktopWidgetKind.values)
                  _DraggableDesktopWidgetChip(
                    label: zh ? kind.zhLabel : kind.label,
                    icon: kitIconForName(kind.iconName),
                    payload: ShellDragPayload(
                      kind: ShellDragPayloadKind.desktopWidget,
                      id: kind.id,
                      label: zh ? kind.zhLabel : kind.label,
                      iconName: kind.iconName,
                      extra: <String, Object?>{'kind': kind.id},
                    ),
                    onTap: () => _addKind(kind),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              zh
                  ? '全部小组件库 (${kitWidgetRegistry.all.length})'
                  : 'All Widgets Catalog (${kitWidgetRegistry.all.length})',
              style: KitSettingsType.sectionTitle(context),
            ),
            const SizedBox(height: 6),
            KitTextField(
              controller: _searchCtrl,
              hintText: zh ? '搜索全部内置与自定义小组件...' : 'Search built-in & custom widgets...',
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  KitSettingsChip(
                    label: zh ? '全部' : 'All',
                    selected: _category == null,
                    onTap: () => setState(() => _category = null),
                  ),
                  for (final cat in KitWidgetCategory.values) ...<Widget>[
                    const SizedBox(width: 5),
                    KitSettingsChip(
                      label: context.tr(cat.label),
                      selected: _category == cat,
                      onTap: () => setState(() => _category = cat),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: specs.length,
                itemBuilder: (context, idx) {
                  final spec = specs[idx];
                  return _CatalogWidgetRow(
                    spec: spec,
                    accent: accent,
                    zh: zh,
                    onAdd: () => addRegistryDesktopWidget(
                      spec.id,
                      outputName: targetOut,
                    ),
                  );
                },
              ),
            ),
            if (items.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                zh
                    ? '当前桌面小组件 (${items.length})'
                    : 'Active Desktop Widgets (${items.length})',
                style: KitSettingsType.sectionTitle(context),
              ),
              const SizedBox(height: 6),
              for (final item in items)
                _ActiveDesktopWidgetRow(
                  item: item,
                  accent: accent,
                  zh: zh,
                  availableOutputs: widget.availableOutputs,
                  onRemoved: () => widget.onRemoved(item.id),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _DraggableDesktopWidgetChip extends StatelessWidget {
  const _DraggableDesktopWidgetChip({
    required this.label,
    required this.icon,
    required this.payload,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final ShellDragPayload payload;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
      payload,
      ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
    ),
    onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
      ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
    ),
    onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
    onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
    child: KitSettingsButton(label: label, icon: icon, onTap: onTap),
  );
}

class _CatalogWidgetRow extends StatelessWidget {
  const _CatalogWidgetRow({
    required this.spec,
    required this.accent,
    required this.zh,
    required this.onAdd,
  });

  final KitWidgetSpec spec;
  final Color accent;
  final bool zh;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final payload = ShellDragPayload(
      kind: ShellDragPayloadKind.desktopWidget,
      id: spec.id,
      label: context.tr(spec.title),
      iconName: spec.iconName,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: GestureDetector(
        onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
          payload,
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
        onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              Icon(widgetIconFor(spec.id), size: 14, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      context.tr(spec.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.rowLabel(
                        context,
                      ).copyWith(fontSize: 12),
                    ),
                    if (spec.description.isNotEmpty)
                      Text(
                        context.tr(spec.description),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitSettingsType.caption(context),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: onAdd,
                wash: true,
                shape: BorderRadius.circular(7),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  child: Icon(Icons.add_rounded, size: 15, color: accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveDesktopWidgetRow extends ConsumerWidget {
  const _ActiveDesktopWidgetRow({
    required this.item,
    required this.accent,
    required this.zh,
    required this.availableOutputs,
    required this.onRemoved,
  });

  final KitDesktopWidgetItem item;
  final Color accent;
  final bool zh;
  final List<String> availableOutputs;
  final VoidCallback onRemoved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final label = item.title.isNotEmpty
        ? item.title
        : (zh ? item.kind.zhLabel : item.kind.label);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              item.widgetId.isNotEmpty
                  ? widgetIconFor(item.widgetId)
                  : kitIconForName(item.kind.iconName),
              size: 14,
              color: accent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.outputName.isNotEmpty
                    ? '$label (${item.outputName})'
                    : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitSettingsType.rowLabel(context),
              ),
            ),
            Pressable(
              onTap: () {
                selectDesktopWidget(item.id);
                final box = context.findRenderObject() as RenderBox?;
                final anchor = box != null && box.hasSize
                    ? box.localToGlobal(Offset.zero) & box.size
                    : const Rect.fromLTWH(200, 200, 240, 120);
                showDesktopWidgetInlineEditor(
                  ref: ref,
                  widgetId: item.id,
                  anchorScreenRect: anchor,
                  availableOutputs: availableOutputs,
                );
              },
              wash: true,
              shape: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.tune_rounded,
                  size: 13.5,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Pressable(
              onTap: onRemoved,
              wash: true,
              shape: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  KitIcons.trash,
                  size: 13,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dock contextual controls extracted from [DesktopEditOverlay] to keep both
/// files well below the 800 LOC ceiling.
class DesktopEditDockControls extends StatelessWidget {
  const DesktopEditDockControls({
    required this.dockPosName,
    required this.dockVis,
    required this.dockShape,
    required this.dockIconSize,
    required this.dockMag,
    required this.dockMagAmt,
    required this.dockShowMin,
    required this.onToggleDock,
    required this.onApplyDock,
    super.key,
  });

  final String dockPosName;
  final String dockVis;
  final String dockShape;
  final double dockIconSize;
  final bool dockMag;
  final double dockMagAmt;
  final bool dockShowMin;
  final ValueChanged<bool> onToggleDock;
  final ValueChanged<Map<String, Object?>> onApplyDock;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '显示程序坞' : 'Show Dock',
          value: kitDockEnabled.value,
          onChanged: onToggleDock,
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '停靠边' : 'Edge',
          expanded: true,
          value: dockPosName,
          options: <KitSegmentOption<String>>[
            KitSegmentOption(value: 'left', label: zh ? '左' : 'Left'),
            KitSegmentOption(value: 'bottom', label: zh ? '底' : 'Bot'),
            KitSegmentOption(value: 'top', label: zh ? '顶' : 'Top'),
            KitSegmentOption(value: 'right', label: zh ? '右' : 'Right'),
          ],
          onChanged: (pos) => onApplyDock(<String, Object?>{'position': pos}),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '显示方式' : 'Visibility',
          expanded: true,
          value: dockVis,
          options: <KitSegmentOption<String>>[
            KitSegmentOption(value: 'always', label: zh ? '常驻' : 'Always'),
            KitSegmentOption(value: 'smart', label: zh ? '智能' : 'Smart'),
            KitSegmentOption(value: 'persistent', label: zh ? '自动隐藏' : 'Auto'),
          ],
          onChanged: (vis) => onApplyDock(<String, Object?>{'visibility': vis}),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '底板形状' : 'Shape',
          expanded: true,
          value: dockShape,
          options: <KitSegmentOption<String>>[
            KitSegmentOption(value: 'floating', label: zh ? '悬浮胶囊' : 'Floating'),
            KitSegmentOption(value: 'bar', label: zh ? '贴边通栏' : 'Bar'),
          ],
          onChanged: (shape) => onApplyDock(<String, Object?>{'shape': shape}),
        ),
        KitSettingsSlider(
          label: zh ? '图标大小' : 'Icon size',
          value: dockIconSize.clamp(28.0, 72.0).toDouble(),
          min: 28.0,
          max: 72.0,
          step: 2.0,
          text: (v) => '${v.round()} px',
          onChanged: (v) => onApplyDock(<String, Object?>{'iconSize': v}),
        ),
        KitSettingsToggle(
          label: zh ? '悬停放大' : 'Hover magnification',
          value: dockMag,
          onChanged: (v) => onApplyDock(<String, Object?>{'magnification': v}),
        ),
        if (dockMag)
          KitSettingsSlider(
            label: zh ? '放大强度' : 'Magnification',
            value: dockMagAmt.clamp(0.0, 1.0).toDouble(),
            min: 0.0,
            max: 1.0,
            step: 0.1,
            text: (v) => '${(v * 100).round()}%',
            onChanged: (v) =>
                onApplyDock(<String, Object?>{'magnificationAmount': v}),
          ),
        KitSettingsToggle(
          label: zh ? '最小化窗口缩略图' : 'Minimized thumbnails',
          value: dockShowMin,
          onChanged: (v) =>
              onApplyDock(<String, Object?>{'showMinimizedWindows': v}),
        ),
      ],
    );
  }
}

/// Compact "Customize Panel" dropdown rendered under the streamlined
/// [DesktopEditOverlay] toolbar.
class DesktopEditCustomizeMenu extends StatelessWidget {
  const DesktopEditCustomizeMenu({
    required this.isBarActive,
    required this.isDockActive,
    required this.onSelectBar,
    required this.onSelectDock,
    required this.onCustomizeCc,
    required this.onCustomizeNc,
    required this.onOpenAppearance,
    required this.onOpenPanelsStudio,
    super.key,
  });

  final bool isBarActive;
  final bool isDockActive;
  final VoidCallback onSelectBar;
  final VoidCallback onSelectDock;
  final VoidCallback onCustomizeCc;
  final VoidCallback onCustomizeNc;
  final VoidCallback onOpenAppearance;
  final VoidCallback onOpenPanelsStudio;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    Widget item({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool active = false,
    }) => Pressable(
      onTap: onTap,
      scale: 0.98,
      shape: BorderRadius.circular(style.corner(8)),
      builder: (context, hovered, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.16)
              : hovered
              ? theme.colors.textPrimary.withValues(alpha: 0.08)
              : const Color(0x00000000),
          borderRadius: BorderRadius.circular(style.corner(8)),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 14,
              color: active ? accent : theme.colors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitSettingsType.rowLabel(
                  context,
                  color: active ? accent : theme.colors.textPrimary,
                ).copyWith(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
      child: const SizedBox.shrink(),
    );

    return SizedBox(
      width: 248,
      child: GlassCard(
        radius: 14,
        tier: KitTier.menu,
        minOpacity: theme.brightness == Brightness.dark ? 0.72 : 0.84,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              item(
                icon: Icons.view_stream_outlined,
                label: zh ? '调整顶栏属性' : 'Edit Top Bar',
                active: isBarActive,
                onTap: onSelectBar,
              ),
              item(
                icon: Icons.dock_rounded,
                label: zh ? '调整程序坞属性' : 'Edit Dock',
                active: isDockActive,
                onTap: onSelectDock,
              ),
              item(
                icon: Icons.tune_rounded,
                label: zh ? '定制控制中心' : 'Customize Control Center',
                onTap: onCustomizeCc,
              ),
              item(
                icon: Icons.notifications_outlined,
                label: zh ? '定制通知中心' : 'Customize Notification Center',
                onTap: onCustomizeNc,
              ),
              item(
                icon: Icons.palette_outlined,
                label: zh ? '外观与主题' : 'Appearance & Theme',
                onTap: onOpenAppearance,
              ),
              item(
                icon: Icons.widgets_rounded,
                label: zh ? '全部面板与弹层工坊' : 'Panels & Studio',
                onTap: onOpenPanelsStudio,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
