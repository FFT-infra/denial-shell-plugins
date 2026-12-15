import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_desktop_widgets.dart' show KitDesktopWidgetKind;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellLayoutProfile,
        shellCrossSurfaceDragBus;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import '../surface/bar_surface_edit_ops.dart';
import 'desktop_edit_profile_bar.dart';
import 'desktop_widget_picker_bar.dart';

/// Active tab inside [DesktopEditComponentDrawer].
enum DesktopEditDrawerTab { widgets, barModules, layouts }

/// KDE Plasma-inspired dockable side drawer for Live Desktop Edit Mode.
///
/// Non-blocking (`ShellInputRegion(childBounds)`), stays open while dragging
/// desktop widgets onto the wallpaper or dragging bar modules directly into
/// Top Bar zones via [shellCrossSurfaceDragBus].
class DesktopEditComponentDrawer extends ConsumerStatefulWidget {
  const DesktopEditComponentDrawer({
    required this.activeTab,
    required this.availableOutputs,
    required this.liveSettings,
    required this.onSelectTab,
    required this.onWidgetAdded,
    required this.onWidgetRemoved,
    required this.onBarModuleMutated,
    required this.onApplyProfile,
    required this.onSaveProfile,
    required this.onOpenFullSettings,
    required this.onClose,
    super.key,
  });

  final DesktopEditDrawerTab activeTab;
  final List<String> availableOutputs;
  final BarSettings liveSettings;
  final ValueChanged<DesktopEditDrawerTab> onSelectTab;
  final ValueChanged<KitDesktopWidgetKind> onWidgetAdded;
  final ValueChanged<String> onWidgetRemoved;
  final VoidCallback onBarModuleMutated;
  final ValueChanged<ShellLayoutProfile> onApplyProfile;
  final ValueChanged<String> onSaveProfile;
  final VoidCallback onOpenFullSettings;
  final VoidCallback onClose;

  @override
  ConsumerState<DesktopEditComponentDrawer> createState() =>
      _DesktopEditComponentDrawerState();
}

class _DesktopEditComponentDrawerState
    extends ConsumerState<DesktopEditComponentDrawer> {
  final TextEditingController _barSearchCtrl = TextEditingController();
  String _barQuery = '';

  @override
  void initState() {
    super.initState();
    _barSearchCtrl.addListener(() {
      final q = _barSearchCtrl.text.trim().toLowerCase();
      if (q != _barQuery && mounted) setState(() => _barQuery = q);
    });
  }

  @override
  void dispose() {
    _barSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return SizedBox(
      width: 320,
      child: GlassCard(
        radius: style.corner(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.widgets_rounded, size: 16, color: accent),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      zh ? '组件库' : 'Component Drawer',
                      style: KitTypography.caption.copyWith(
                        fontSize: 13.5 * style.fontScale,
                        fontWeight: FontWeight.w700,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: widget.onClose,
                    scale: Pressable.small,
                    wash: true,
                    semanticLabel: kitTr(context, 'Close'),
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(Icons.close_rounded, size: 15, color: ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _DrawerTabStrip(
                activeTab: widget.activeTab,
                onSelect: widget.onSelectTab,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: switch (widget.activeTab) {
                  DesktopEditDrawerTab.widgets => SingleChildScrollView(
                    child: DesktopWidgetPickerSection(
                      availableOutputs: widget.availableOutputs,
                      onAdded: widget.onWidgetAdded,
                      onRemoved: widget.onWidgetRemoved,
                    ),
                  ),
                  DesktopEditDrawerTab.barModules => _BarModulesPalette(
                    queryController: _barSearchCtrl,
                    query: _barQuery,
                    settings: widget.liveSettings,
                    onInserted: widget.onBarModuleMutated,
                  ),
                  DesktopEditDrawerTab.layouts => SingleChildScrollView(
                    child: DesktopLayoutProfilesMenu(
                      onApplyProfile: widget.onApplyProfile,
                      onSaveCurrentAs: widget.onSaveProfile,
                    ),
                  ),
                },
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: theme.colors.hairlineSoft),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      zh
                          ? '直接拖出到桌面或顶栏即可放置'
                          : 'Drag directly onto desktop or bar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.caption(context),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '完整设置' : 'Settings',
                    icon: Icons.tune_rounded,
                    onTap: widget.onOpenFullSettings,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerTabStrip extends StatelessWidget {
  const _DrawerTabStrip({
    required this.activeTab,
    required this.onSelect,
  });

  final DesktopEditDrawerTab activeTab;
  final ValueChanged<DesktopEditDrawerTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget tabBtn(DesktopEditDrawerTab tab, String label) {
      final selected = activeTab == tab;
      return Expanded(
        child: Pressable(
          onTap: () => onSelect(tab),
          scale: 0.96,
          wash: !selected,
          semanticSelected: selected,
          shape: BorderRadius.circular(style.corner(8)),
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? accent : ink.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(style.corner(8)),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11.5 * style.fontScale,
                fontWeight: FontWeight.w600,
                color: selected ? style.onAccent(theme) : ink,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        tabBtn(DesktopEditDrawerTab.widgets, zh ? '桌面小组件' : 'Widgets'),
        const SizedBox(width: 5),
        tabBtn(DesktopEditDrawerTab.barModules, zh ? '顶栏模块' : 'Bar Parts'),
        const SizedBox(width: 5),
        tabBtn(DesktopEditDrawerTab.layouts, zh ? '布局方案' : 'Layouts'),
      ],
    );
  }
}

class _BarModuleEntry {
  const _BarModuleEntry({
    required this.id,
    required this.zhLabel,
    required this.enLabel,
    required this.icon,
    required this.iconName,
    required this.defaultZone,
    this.repeatable = false,
  });

  final String id;
  final String zhLabel;
  final String enLabel;
  final IconData icon;
  final String iconName;
  final int defaultZone;
  final bool repeatable;
}

const List<_BarModuleEntry> _barModuleCatalog = <_BarModuleEntry>[
  _BarModuleEntry(
    id: BarPart.system,
    zhLabel: '系统菜单',
    enLabel: 'System Menu',
    icon: Icons.apps_rounded,
    iconName: 'apple.logo',
    defaultZone: 0,
  ),
  _BarModuleEntry(
    id: BarPart.workspaces,
    zhLabel: '工作区指示',
    enLabel: 'Workspaces',
    icon: Icons.view_carousel_rounded,
    iconName: 'square.grid.2x2',
    defaultZone: 0,
  ),
  _BarModuleEntry(
    id: BarPart.app,
    zhLabel: '当前应用名',
    enLabel: 'Active App',
    icon: Icons.web_asset_rounded,
    iconName: 'macwindow',
    defaultZone: 0,
  ),
  _BarModuleEntry(
    id: BarPart.windowTitle,
    zhLabel: '窗口标题',
    enLabel: 'Window Title',
    icon: Icons.title_rounded,
    iconName: 'text.alignleft',
    defaultZone: 0,
  ),
  _BarModuleEntry(
    id: BarPart.taskbar,
    zhLabel: '窗口任务栏',
    enLabel: 'Taskbar',
    icon: Icons.view_week_rounded,
    iconName: 'dock.rectangle',
    defaultZone: 1,
  ),
  _BarModuleEntry(
    id: BarPart.island,
    zhLabel: '灵动岛',
    enLabel: 'Dynamic Island',
    icon: Icons.panorama_horizontal_rounded,
    iconName: 'capsule',
    defaultZone: 1,
  ),
  _BarModuleEntry(
    id: BarPart.clock,
    zhLabel: '日期与时钟',
    enLabel: 'Clock & Date',
    icon: Icons.schedule_rounded,
    iconName: 'clock',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.status,
    zhLabel: '完整状态组',
    enLabel: 'Status Cluster',
    icon: Icons.tune_rounded,
    iconName: 'switch.2',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.media,
    zhLabel: '媒体播放',
    enLabel: 'Now Playing',
    icon: Icons.music_note_rounded,
    iconName: 'music.note',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.vitals,
    zhLabel: '系统监控',
    enLabel: 'System Vitals',
    icon: Icons.memory_rounded,
    iconName: 'cpu',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.caffeine,
    zhLabel: '防休眠',
    enLabel: 'Caffeine',
    icon: Icons.coffee_rounded,
    iconName: 'cup.and.saucer',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.clipboard,
    zhLabel: '剪贴板',
    enLabel: 'Clipboard',
    icon: Icons.content_paste_rounded,
    iconName: 'doc.on.clipboard',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.privacy,
    zhLabel: '隐私指示',
    enLabel: 'Privacy',
    icon: Icons.visibility_rounded,
    iconName: 'hand.raised',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.wifi',
    zhLabel: '独立 Wi-Fi',
    enLabel: 'Wi-Fi Item',
    icon: Icons.wifi_rounded,
    iconName: 'wifi',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.bluetooth',
    zhLabel: '独立蓝牙',
    enLabel: 'Bluetooth Item',
    icon: Icons.bluetooth_rounded,
    iconName: 'bluetooth',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.volume',
    zhLabel: '独立音量',
    enLabel: 'Volume Item',
    icon: Icons.volume_up_rounded,
    iconName: 'speaker.wave.2',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.battery',
    zhLabel: '独立电池',
    enLabel: 'Battery Item',
    icon: Icons.battery_std_rounded,
    iconName: 'battery.100',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.search',
    zhLabel: '独立搜索',
    enLabel: 'Search Item',
    icon: Icons.search_rounded,
    iconName: 'magnifyingglass',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: 'status.controlcenter',
    zhLabel: '控制中心按钮',
    enLabel: 'Control Center',
    icon: Icons.dashboard_customize_rounded,
    iconName: 'switch.2',
    defaultZone: 2,
  ),
  _BarModuleEntry(
    id: BarPart.spacer,
    zhLabel: '弹性空白',
    enLabel: 'Flexible Spacer',
    icon: Icons.space_bar_rounded,
    iconName: 'arrow.left.and.right',
    defaultZone: 1,
    repeatable: true,
  ),
  _BarModuleEntry(
    id: BarPart.fixedSpacer,
    zhLabel: '固定间距',
    enLabel: 'Fixed Spacer',
    icon: Icons.linear_scale_rounded,
    iconName: 'minus',
    defaultZone: 1,
    repeatable: true,
  ),
  _BarModuleEntry(
    id: BarPart.separator,
    zhLabel: '分隔线',
    enLabel: 'Separator',
    icon: Icons.more_vert_rounded,
    iconName: 'line.diagonal',
    defaultZone: 2,
    repeatable: true,
  ),
];

class _BarModulesPalette extends ConsumerWidget {
  const _BarModulesPalette({
    required this.queryController,
    required this.query,
    required this.settings,
    required this.onInserted,
  });

  final TextEditingController queryController;
  final String query;
  final BarSettings settings;
  final VoidCallback onInserted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final layout = readBarSurfaceLayout(ref, 'primary');
    final zones = layout.zones;

    final filtered = <_BarModuleEntry>[
      for (final m in _barModuleCatalog)
        if (query.isEmpty ||
            m.id.toLowerCase().contains(query) ||
            m.zhLabel.toLowerCase().contains(query) ||
            m.enLabel.toLowerCase().contains(query))
          m,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          zh
              ? '拖入顶栏任意区域即可排序或合并胶囊，也可点击直接加入。'
              : 'Drag into any bar zone to insert or merge, or click + to add.',
          style: KitSettingsType.note(context),
        ),
        const SizedBox(height: 8),
        KitTextField(
          controller: queryController,
          hintText: zh ? '搜索顶栏模块...' : 'Search bar modules...',
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (context, idx) {
              final entry = filtered[idx];
              final label = zh ? entry.zhLabel : entry.enLabel;
              final present = !entry.repeatable && zones.contains(entry.id);
              final payload = ShellDragPayload(
                kind: ShellDragPayloadKind.barPart,
                id: entry.id,
                label: label,
                iconName: entry.iconName,
                sourceSurfaceId: 'palette',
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
                  onPanEnd: (_) =>
                      shellCrossSurfaceDragBus.endDrag(commit: true),
                  onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colors.textPrimary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: present
                            ? Border.all(
                                color: accent.withValues(alpha: 0.32),
                                width: 0.8,
                              )
                            : null,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.drag_indicator_rounded,
                            size: 13,
                            color: theme.colors.textSecondary.withValues(
                              alpha: 0.55,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(entry.icon, size: 14, color: accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitSettingsType.rowLabel(
                                context,
                              ).copyWith(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (present)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                zh ? '已在顶栏' : 'Active',
                                style: KitSettingsType.caption(
                                  context,
                                  color: accent,
                                ).copyWith(fontSize: 10.5),
                              ),
                            )
                          else
                            Pressable(
                              onTap: () {
                                final zoneItems = zones.zone(entry.defaultZone);
                                moveOrInsertBarPart(
                                  ref,
                                  targetSurfaceId: 'primary',
                                  targetZoneIndex: entry.defaultZone,
                                  targetInsertIndex: zoneItems.length,
                                  partId: entry.id,
                                  sourceSurfaceId: 'palette',
                                );
                                onInserted();
                              },
                              wash: true,
                              semanticLabel: label,
                              shape: BorderRadius.circular(7),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 15,
                                  color: accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
