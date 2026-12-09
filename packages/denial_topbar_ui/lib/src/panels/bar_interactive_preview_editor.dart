/// WYSIWYG interactive Top Bar preview + click-to-configure inline module
/// options editor.
///
/// Users see a live schematic of Left / Center / Right zones, click any capsule
/// to tune that module's options right underneath (Clock, Workspaces, Dynamic
/// Island, Status/Tray, Window Title, Vitals, Media), reorder capsules inline,
/// or tap `+` to add built-in modules without ever touching a node tree IDE.
library;

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';

class _BuiltInBarModuleSpec {
  const _BuiltInBarModuleSpec({
    required this.id,
    required this.en,
    required this.zh,
    required this.icon,
    required this.defaultZone,
  });

  final String id;
  final String en;
  final String zh;
  final IconData icon;
  final String defaultZone;
}

const List<_BuiltInBarModuleSpec> _kBuiltInBarModules = <_BuiltInBarModuleSpec>[
  _BuiltInBarModuleSpec(
    id: BarPart.system,
    en: 'System',
    zh: '系统菜单',
    icon: Icons.apps_rounded,
    defaultZone: 'start',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.workspaces,
    en: 'Workspaces',
    zh: '工作区',
    icon: Icons.grid_view_rounded,
    defaultZone: 'start',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.app,
    en: 'Active App',
    zh: '当前应用',
    icon: Icons.web_asset_rounded,
    defaultZone: 'start',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.windowTitle,
    en: 'Window Title',
    zh: '窗口标题',
    icon: Icons.title_rounded,
    defaultZone: 'start',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.island,
    en: 'Dynamic Island',
    zh: '灵动岛',
    icon: Icons.radio_button_checked_rounded,
    defaultZone: 'center',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.clock,
    en: 'Clock',
    zh: '时钟',
    icon: Icons.schedule_rounded,
    defaultZone: 'end',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.media,
    en: 'Now Playing',
    zh: '正在播放',
    icon: Icons.music_note_rounded,
    defaultZone: 'center',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.vitals,
    en: 'System Vitals',
    zh: '系统监测',
    icon: Icons.speed_rounded,
    defaultZone: 'end',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.caffeine,
    en: 'Caffeine',
    zh: '防休眠',
    icon: Icons.coffee_rounded,
    defaultZone: 'end',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.clipboard,
    en: 'Clipboard',
    zh: '剪贴板',
    icon: Icons.content_paste_rounded,
    defaultZone: 'end',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.status,
    en: 'Status & Tray',
    zh: '状态与托盘',
    icon: Icons.tune_rounded,
    defaultZone: 'end',
  ),
  _BuiltInBarModuleSpec(
    id: BarPart.separator,
    en: 'Divider',
    zh: '分隔线',
    icon: Icons.more_vert_rounded,
    defaultZone: 'end',
  ),
];

/// Interactive Top Bar schematic placed at the top of the `bar` settings page.
class BarInteractivePreviewEditor extends ConsumerStatefulWidget {
  const BarInteractivePreviewEditor({
    this.initialSelectedPart,
    super.key,
  });

  final String? initialSelectedPart;

  @override
  ConsumerState<BarInteractivePreviewEditor> createState() =>
      _BarInteractivePreviewEditorState();
}

class _BarInteractivePreviewEditorState
    extends ConsumerState<BarInteractivePreviewEditor> {
  String? _selectedPart;
  String? _addingToZone;

  @override
  void initState() {
    super.initState();
    _selectedPart = widget.initialSelectedPart ?? BarPart.clock;
  }

  String _labelForPart(String partId, bool zh) {
    for (final spec in _kBuiltInBarModules) {
      if (spec.id == partId) return zh ? spec.zh : spec.en;
    }
    if (partId == BarPart.spacer) return zh ? '弹性留白' : 'Spacer';
    if (partId == BarPart.gap) return zh ? '间距' : 'Gap';
    if (partId.startsWith('status.')) {
      return partId.substring('status.'.length);
    }
    return partId;
  }

  IconData _iconForPart(String partId) {
    for (final spec in _kBuiltInBarModules) {
      if (spec.id == partId) return spec.icon;
    }
    return Icons.tune_rounded;
  }

  Future<void> _mutateZones(BarZones Function(BarZones z) fn) async {
    await ref.read(barSettingsProvider.notifier).save((cur) {
      final nextZones = fn(cur.zones).sanitized();
      return cur.copyWith(zones: nextZones);
    });
  }

  void _movePart(BarZones zones, String zone, int index, int delta) {
    final list = List<String>.of(switch (zone) {
      'start' => zones.start,
      'center' => zones.center,
      _ => zones.end,
    });
    final nextIdx = index + delta;
    if (nextIdx < 0 || nextIdx >= list.length) return;
    final item = list.removeAt(index);
    list.insert(nextIdx, item);
    _mutateZones(
      (z) => switch (zone) {
        'start' => z.copyWith(start: list),
        'center' => z.copyWith(center: list),
        _ => z.copyWith(end: list),
      },
    );
  }

  void _removePart(BarZones zones, String zone, int index) {
    final list = List<String>.of(switch (zone) {
      'start' => zones.start,
      'center' => zones.center,
      _ => zones.end,
    });
    if (index < 0 || index >= list.length) return;
    final removed = list.removeAt(index);
    if (_selectedPart == removed) {
      setState(() => _selectedPart = null);
    }
    _mutateZones(
      (z) => switch (zone) {
        'start' => z.copyWith(start: list),
        'center' => z.copyWith(center: list),
        _ => z.copyWith(end: list),
      },
    );
  }

  static bool _isRepeatable(String partId) =>
      partId == BarPart.separator ||
      partId == BarPart.spacer ||
      partId == BarPart.fixedSpacer ||
      partId == BarPart.gap;

  void _addPartToZone(BarZones zones, String zone, String partId) {
    final list = List<String>.of(switch (zone) {
      'start' => zones.start,
      'center' => zones.center,
      _ => zones.end,
    });
    final allParts = <String>[...zones.start, ...zones.center, ...zones.end];
    if (!_isRepeatable(partId) && allParts.contains(partId)) {
      // Move existing module cleanly into target zone.
      final s = List<String>.of(zones.start)..remove(partId);
      final c = List<String>.of(zones.center)..remove(partId);
      final e = List<String>.of(zones.end)..remove(partId);
      switch (zone) {
        case 'start':
          s.add(partId);
        case 'center':
          c.add(partId);
        default:
          e.add(partId);
      }
      _mutateZones((z) => z.copyWith(start: s, center: c, end: e));
    } else {
      list.add(partId);
      _mutateZones(
        (z) => switch (zone) {
          'start' => z.copyWith(start: list),
          'center' => z.copyWith(center: list),
          _ => z.copyWith(end: list),
        },
      );
    }
    setState(() {
      _selectedPart = partId;
      _addingToZone = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings = ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final zones = settings.zones;

    return KitSettingsSection(
      title: zh ? '交互式顶栏预览（点选即调）' : 'Interactive Top Bar (Click Any Module)',
      note: zh
          ? '点击任意胶囊立即在下方调整该模块专属设置，可左右移动或点 + 添加内置模块。'
          : 'Click any capsule to edit its options right below, reorder inline, or tap + to add modules.',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Interactive bar schematic
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colors.surfaceContainerHigh.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(style.corner(14)),
                  border: Border.all(
                    color: theme.colors.hairline.withValues(alpha: 0.8),
                    width: 0.9,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _zoneRow(
                      context,
                      zh: zh,
                      zoneKey: 'start',
                      zoneTitle: zh ? '左侧区' : 'Left',
                      parts: zones.start,
                      zones: zones,
                      accent: accent,
                      style: style,
                      theme: theme,
                    ),
                    const SizedBox(height: 8),
                    _zoneRow(
                      context,
                      zh: zh,
                      zoneKey: 'center',
                      zoneTitle: zh ? '居中区' : 'Center',
                      parts: zones.center,
                      zones: zones,
                      accent: accent,
                      style: style,
                      theme: theme,
                    ),
                    const SizedBox(height: 8),
                    _zoneRow(
                      context,
                      zh: zh,
                      zoneKey: 'end',
                      zoneTitle: zh ? '右侧区' : 'Right',
                      parts: zones.end,
                      zones: zones,
                      accent: accent,
                      style: style,
                      theme: theme,
                    ),
                  ],
                ),
              ),
              if (_addingToZone != null) ...<Widget>[
                const SizedBox(height: 10),
                _buildModulePicker(
                  context,
                  zh: zh,
                  zone: _addingToZone!,
                  zones: zones,
                  accent: accent,
                  style: style,
                  theme: theme,
                ),
              ],
              if (_selectedPart != null) ...<Widget>[
                const SizedBox(height: 12),
                _buildSelectedModuleInspector(
                  context,
                  zh: zh,
                  partId: _selectedPart!,
                  settings: settings,
                  accent: accent,
                  style: style,
                  theme: theme,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _zoneRow(
    BuildContext context, {
    required bool zh,
    required String zoneKey,
    required String zoneTitle,
    required List<String> parts,
    required BarZones zones,
    required Color accent,
    required KitStyle style,
    required ShellThemeData theme,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 52,
          child: Text(
            zoneTitle,
            style: KitSettingsType.caption(
              context,
              color: theme.colors.textTertiary,
            ),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (var i = 0; i < parts.length; i++)
                _buildCapsule(
                  context,
                  zh: zh,
                  zoneKey: zoneKey,
                  index: i,
                  total: parts.length,
                  partId: parts[i],
                  zones: zones,
                  selected: _selectedPart == parts[i],
                  accent: accent,
                  style: style,
                  theme: theme,
                ),
              Pressable(
                onTap: () => setState(
                  () => _addingToZone =
                      _addingToZone == zoneKey ? null : zoneKey,
                ),
                semanticLabel: zh ? '添加模块到$zoneTitle' : 'Add module to $zoneTitle',
                shape: BorderRadius.circular(style.corner(8)),
                wash: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(8)),
                    border: Border.all(
                      color: theme.colors.hairline,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.add_rounded,
                        size: 13,
                        color: theme.colors.textSecondary,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        zh ? '添加' : 'Add',
                        style: KitSettingsType.caption(
                          context,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCapsule(
    BuildContext context, {
    required bool zh,
    required String zoneKey,
    required int index,
    required int total,
    required String partId,
    required BarZones zones,
    required bool selected,
    required Color accent,
    required KitStyle style,
    required ShellThemeData theme,
  }) {
    final bg = selected
        ? accent.withValues(alpha: 0.18)
        : theme.colors.surfaceContainer.withValues(alpha: 0.9);
    final fg = selected ? accent : theme.colors.textPrimary;
    return Pressable(
      onTap: () => setState(() => _selectedPart = partId),
      semanticLabel: _labelForPart(partId, zh),
      shape: BorderRadius.circular(style.corner(9)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(style.corner(9)),
          border: Border.all(
            color: selected ? accent : theme.colors.hairline,
            width: selected ? 1.2 : 0.75,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(_iconForPart(partId), size: 13, color: fg),
            const SizedBox(width: 5),
            Text(
              _labelForPart(partId, zh),
              style: KitSettingsType.caption(context, color: fg).copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            if (selected && index > 0) ...<Widget>[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => _movePart(zones, zoneKey, index, -1),
                child: Icon(Icons.chevron_left_rounded, size: 14, color: fg),
              ),
            ],
            if (selected && index < total - 1) ...<Widget>[
              const SizedBox(width: 2),
              GestureDetector(
                onTap: () => _movePart(zones, zoneKey, index, 1),
                child: Icon(Icons.chevron_right_rounded, size: 14, color: fg),
              ),
            ],
            if (selected) ...<Widget>[
              const SizedBox(width: 3),
              GestureDetector(
                onTap: () => _removePart(zones, zoneKey, index),
                child: Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: theme.colors.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildModulePicker(
    BuildContext context, {
    required bool zh,
    required String zone,
    required BarZones zones,
    required Color accent,
    required KitStyle style,
    required ShellThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colors.surfaceContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(style.corner(10)),
        border: Border.all(color: accent.withValues(alpha: 0.28), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            zh ? '选择要添加的内置模块' : 'Add Built-In Module',
            style: KitSettingsType.caption(
              context,
              color: theme.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final spec in _kBuiltInBarModules)
                Pressable(
                  onTap: () => _addPartToZone(zones, zone, spec.id),
                  shape: BorderRadius.circular(style.corner(8)),
                  wash: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(spec.icon, size: 13, color: accent),
                        const SizedBox(width: 5),
                        Text(
                          zh ? spec.zh : spec.en,
                          style: KitSettingsType.caption(
                            context,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedModuleInspector(
    BuildContext context, {
    required bool zh,
    required String partId,
    required BarSettings settings,
    required Color accent,
    required KitStyle style,
    required ShellThemeData theme,
  }) {
    final ctrl = ref.read(barSettingsProvider.notifier);
    final rows = <Widget>[];

    switch (partId) {
      case BarPart.clock:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '24 小时制' : '24-Hour Format',
            trailing: KitSwitch(
              value: settings.clockFormat24h,
              onChanged: (v) => ctrl.save((s) => s.copyWith(clockFormat24h: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '显示秒数' : 'Show Seconds',
            trailing: KitSwitch(
              value: settings.clockShowSeconds,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(clockShowSeconds: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '显示日期' : 'Show Date',
            trailing: KitSwitch(
              value: settings.clockShowDate,
              onChanged: (v) => ctrl.save((s) => s.copyWith(clockShowDate: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '显示星期' : 'Show Weekday',
            trailing: KitSwitch(
              value: settings.clockShowWeekday,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(clockShowWeekday: v)),
            ),
          ),
        ]);
      case BarPart.workspaces:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '指示器样式' : 'Indicator Style',
            trailing: KitSegmentedControl<WorkspaceLabelStyle>(
              value: settings.workspaceIndicatorStyle,
              options: <KitSegmentOption<WorkspaceLabelStyle>>[
                KitSegmentOption<WorkspaceLabelStyle>(
                  value: WorkspaceLabelStyle.dots,
                  label: zh ? '圆点' : 'Dots',
                ),
                KitSegmentOption<WorkspaceLabelStyle>(
                  value: WorkspaceLabelStyle.numbers,
                  label: zh ? '数字' : 'Numbers',
                ),
                KitSegmentOption<WorkspaceLabelStyle>(
                  value: WorkspaceLabelStyle.pills,
                  label: zh ? '胶囊' : 'Pills',
                ),
              ],
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(workspaceIndicatorStyle: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '显示空工作区' : 'Show Empty Workspaces',
            trailing: KitSwitch(
              value: settings.workspaceShowEmpty,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(workspaceShowEmpty: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '滚轮切换工作区' : 'Scroll to Switch Workspaces',
            trailing: KitSwitch(
              value: settings.workspaceScroll,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(workspaceScroll: v)),
            ),
          ),
        ]);
      case BarPart.island:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '启用灵动岛' : 'Enable Dynamic Island',
            trailing: KitSwitch(
              value: settings.islandEnabled,
              onChanged: (v) => ctrl.save((s) => s.copyWith(islandEnabled: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '悬停轻预览' : 'Hover Peek',
            trailing: KitSwitch(
              value: settings.islandHoverPeek,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(islandHoverPeek: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '刘海贴边造型' : 'Notch Top Attachment',
            trailing: KitSwitch(
              value: settings.islandNotch,
              onChanged: (v) => ctrl.save((s) => s.copyWith(islandNotch: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '静息宽度' : 'Resting Width',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 136,
                  child: KitSlider(
                    value: ((settings.islandWidth - 70) / 80).clamp(0.0, 1.0),
                    onChanged: (t) => ctrl.save(
                      (s) => s.copyWith(islandWidth: (70 + t * 80).round()),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${settings.islandWidth}%',
                  style: KitSettingsType.caption(
                    context,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ]);
      case BarPart.status:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '折叠托盘图标' : 'Collapse Tray Items',
            trailing: KitSwitch(
              value: settings.collapseItems,
              onChanged: (v) => ctrl.save((s) => s.copyWith(collapseItems: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '显示电量百分比' : 'Show Battery Percentage',
            trailing: KitSwitch(
              value: settings.showBatteryPercent,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(showBatteryPercent: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '滚轮调节音量/亮度' : 'Scroll Volume / Brightness',
            trailing: KitSwitch(
              value: settings.barStatusScrollActions,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(barStatusScrollActions: v)),
            ),
          ),
        ]);
      case BarPart.windowTitle:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '显示应用图标' : 'Show Window Icon',
            trailing: KitSwitch(
              value: settings.windowTitleShowIcon,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(windowTitleShowIcon: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '最大标题宽度' : 'Max Title Width',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 136,
                  child: KitSlider(
                    value: ((settings.windowTitleMaxWidth - 100) / 320).clamp(
                      0.0,
                      1.0,
                    ),
                    onChanged: (t) => ctrl.save(
                      (s) => s.copyWith(
                        windowTitleMaxWidth: (100 + t * 320).roundToDouble(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${settings.windowTitleMaxWidth.round()}px',
                  style: KitSettingsType.caption(
                    context,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ]);
      case BarPart.media:
        rows.addAll(<Widget>[
          KitSettingsRow(
            label: zh ? '显示时机' : 'Visibility',
            trailing: KitSegmentedControl<BarStatusVisibility>(
              value: settings.mediaVisibility,
              options: <KitSegmentOption<BarStatusVisibility>>[
                KitSegmentOption<BarStatusVisibility>(
                  value: BarStatusVisibility.always,
                  label: zh ? '始终' : 'Always',
                ),
                KitSegmentOption<BarStatusVisibility>(
                  value: BarStatusVisibility.whenActive,
                  label: zh ? '播放时' : 'Active',
                ),
                KitSegmentOption<BarStatusVisibility>(
                  value: BarStatusVisibility.never,
                  label: zh ? '隐藏' : 'Off',
                ),
              ],
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(mediaVisibility: v)),
            ),
          ),
          KitSettingsRow(
            label: zh ? '灵动岛同步歌词' : 'Island Synced Lyrics',
            trailing: KitSwitch(
              value: settings.islandLyricsEnabled,
              onChanged: (v) =>
                  ctrl.save((s) => s.copyWith(islandLyricsEnabled: v)),
            ),
          ),
        ]);
      default:
        rows.add(
          KitSettingsRow(
            label: zh ? '紧凑模式' : 'Compact Bar Spacing',
            trailing: KitSwitch(
              value: settings.barCompactMode,
              onChanged: (v) => ctrl.save((s) => s.copyWith(barCompactMode: v)),
            ),
          ),
        );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colors.surfaceContainer.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(color: accent.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 4),
            child: Row(
              children: <Widget>[
                Icon(_iconForPart(partId), size: 14, color: accent),
                const SizedBox(width: 6),
                Text(
                  zh
                      ? '${_labelForPart(partId, true)} 专属选项'
                      : '${_labelForPart(partId, false)} Options',
                  style: KitSettingsType.caption(
                    context,
                    color: accent,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          ...rows,
        ],
      ),
    );
  }
}
