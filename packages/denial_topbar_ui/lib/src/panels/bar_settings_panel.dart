import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart' show KitPartGestures;
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:flutter/material.dart'
    show Colors, Icons, Material;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import '../bar_preferences.dart';
import '../bar_segments.dart';
import '../bar_settings.dart';
import '../surface/shell_manifest_work_area.dart';
import '../tray_fold_bar.dart'
    show canonicalTrayItemKey, showTrayItemTierMenu, trayFoldModeLabel;
import '../bar_tokens.dart';
import '../island/island.dart'
    show
        islandHomeActionCatalog,
        islandHomeActions,
        islandHomeModuleId,
        setIslandHomeActions,
        setIslandHomeModuleId;
import '../island/island_options.dart';
import '../l10n.dart';
import '../system_menu_icon.dart';
import 'package:denial_services/tray_names.dart';
import 'look_page.dart';
import 'package:denial_design/mac_kit.dart' show macBlue, macOrange, macPurple;
import 'part_drop.dart';
import 'script_packs_page.dart';

part 'bar_layout_page.dart';
part 'bar_island_workspaces_page.dart';
part 'bar_items_page.dart';
part 'bar_settings_parts.dart';

/// Canonical page ids registered by `denial_topbar` inside Shell Settings.
///
/// `bar.clock` was merged into `bar.items` (`kitSettingsPageAliases` preserves
/// deep links to `'bar.clock'`).
const List<String> barSettingsPageIds = <String>[
  'bar.appearance',
  'bar.layout',
  'bar.items',
  'bar.island',
  'bar.workspaces',
];

const List<(String, String, List<String>, int)> _barPageMeta =
    <(String, String, List<String>, int)>[
      (
        'General',
        'Choose presets, visual looks, surface materials, motion speed and shell scale.',
        <String>[
          'appearance',
          'look',
          'theme',
          'preset',
          'speed',
          'motion',
          'glass',
          'scale',
          'saturate',
          'dock',
          '外观',
          '预设',
          '主题',
          '动效',
          '玻璃',
          '缩放',
          '饱和度',
          '程序坞',
        ],
        100,
      ),
      (
        'Menu Bar',
        'Set bar edge, auto-hide, zone layout, shape, measures and shared Dock parts.',
        <String>[
          'layout',
          'position',
          'edge',
          'side',
          'autohide',
          'dodge',
          'reveal',
          'hide',
          'delay',
          'shape',
          'strip',
          'floating',
          'islands',
          'zones',
          'parts',
          'options',
          'custom module',
          'waybar',
          'script',
          'compact',
          'windowTitle',
          'taskbar',
          'privacy',
          'caffeine',
          'vitals',
          'media',
          'clipboard',
          'system menu',
          'about',
          'status scroll',
          'gesture',
          'double click',
          'middle click',
          'height',
          '布局',
          '位置',
          '自动隐藏',
          '避让',
          '延迟',
          '形状',
          '通栏',
          '灵动群岛',
          '部件',
          '选项',
          '自定义模块',
          '脚本',
          '紧凑',
          '窗口标题',
          '任务栏',
          '防休眠',
          '系统监测',
          '系统菜单',
          '关于本机',
          '空白处',
          '手势',
          '双击',
          '中键',
          '高度',
        ],
        110,
      ),
      (
        'Menu Bar',
        'Configure bar items, clock format, Notification Center and system tray folding.',
        <String>[
          'tray',
          'items',
          'status',
          'clock',
          '24h',
          'seconds',
          'format',
          'date',
          'weekday',
          'notification',
          'control center',
          'columns',
          'dnd',
          'custom tile',
          'quick actions',
          'app icon',
          'tooltip',
          'widget',
          'vitals',
          'cpu',
          'ram',
          'gpu',
          'temp',
          'net',
          'window title',
          'scroll',
          'keyboard',
          'system menu',
          'about',
          'apple',
          'colorful',
          '系统菜单',
          '关于本机',
          '图标',
          '彩色图标',
          'unread',
          'wifi',
          'bluetooth',
          'volume',
          'battery',
          'clipboard',
          'popover animation',
          'status popover',
          '弹窗动效',
          'fold',
          'collapse',
          'divider',
          'highlight',
          'inline',
          'drawer',
          'shelf',
          'hover pill',
          'always hidden',
          'arrange',
          'tier',
          'reorder',
          'builtin status',
          '托盘',
          '收纳',
          '折叠',
          '分隔线',
          '高亮',
          '抽屉',
          '悬浮条',
          '始终隐藏',
          '排列',
          '层级',
          '排序',
          '状态图标',
          '状态',
          '时钟',
          '24小时',
          '秒',
          '自定义格式',
          '日期',
          '通知中心',
          '控制中心',
          '自定义磁贴',
          '快捷操作',
          '应用图标',
          '悬停提示',
          '系统监测',
          '滚动',
          '电量',
          '剪贴板',
          '命令面板',
          '搜索',
          '启动器',
          '计算器',
          '手势',
          '空白处',
        ],
        120,
      ),
      (
        'Menu Bar',
        'Control Dynamic Island triggers, live activities and multi-tasking gestures.',
        <String>[
          'island',
          'activity',
          'media',
          'lyrics',
          'timer',
          'notification',
          'charging',
          'notch',
          'label',
          'hover',
          'intent',
          'grace',
          'hud',
          'scroll',
          '灵动岛',
          '实时活动',
          '播放',
          '歌词',
          '计时器',
          '充电',
          '刘海',
          '悬停',
          '缓冲',
        ],
        130,
      ),
      (
        'Menu Bar',
        'Configure the workspace switcher, overview gestures and virtual desktops.',
        <String>[
          'workspace',
          'desktop',
          'overview',
          'preview',
          'tooltip',
          'hover',
          'delay',
          'grace',
          'dots',
          'numbers',
          'roman',
          'kanji',
          'pills',
          'names',
          'scroll',
          'wrap',
          'reverse',
          'wallpaper',
          'minimised',
          '工作区',
          '桌面',
          '总览',
          '预览',
          '名称',
          '罗马数字',
          '汉字',
          '壁纸',
        ],
        140,
      ),
    ];

List<KitSettingsPage>? _barPages;

/// Offers the bar's pages to the shell's settings window.
void registerBarSettingsPages(ShellServices services) {
  final pages = _barPages ??= <KitSettingsPage>[
    for (var index = 0; index < barSettingsPageIds.length; index++)
      KitSettingsPage(
        id: barSettingsPageIds[index],
        title: (context) =>
            context.tr(_BarSettingsPanelState._pages[index].$1),
        group: (context) => context.tr(_barPageMeta[index].$1),
        subtitle: (context) => context.tr(_barPageMeta[index].$2),
        keywords: _barPageMeta[index].$3,
        icon: _BarSettingsPanelState._pages[index].$2,
        colour: _BarSettingsPanelState._pages[index].$3,
        order: _barPageMeta[index].$4,
        builder: (context) =>
            BarSettingsPanel(services: services, pageIndex: index),
      ),
    KitSettingsPage(
      id: 'shell.scripts',
      title: (context) => kitIsChinese(context) ? '壳包与扩展' : 'Shell Packs & Extensions',
      group: (context) => context.tr('General'),
      subtitle: (context) => kitIsChinese(context)
          ? '管理 QuickJS-ng 壳包、后台服务、权限与配置表单，一键克隆预设并支持 15 秒试穿回滚。'
          : 'Manage QuickJS-ng shell packs, extensions, permissions, schemas, cloning, and 15s Try-On.',
      keywords: const <String>[
        'script',
        'scripts',
        'shell',
        'extension',
        'quickjs',
        'clone',
        'tryon',
        '脚本',
        '壳包',
        '扩展',
        '插件',
        '克隆',
        '试穿',
      ],
      icon: Icons.extension_outlined,
      colour: macPurple,
      order: 106,
      builder: (_) => const ScriptPacksPage(),
    ),
  ];
  kitSettingsPages.register(pages);
  registerLookPage();
}

typedef _Save = void Function(BarSettings Function(BarSettings) change);

/// One page of the bar & shell settings embedded inside [showKitSettings].
class BarSettingsPanel extends ConsumerStatefulWidget {
  const BarSettingsPanel({
    required this.pageIndex,
    this.services,
    super.key,
  });

  final ShellServices? services;
  final int pageIndex;

  @override
  ConsumerState<BarSettingsPanel> createState() => _BarSettingsPanelState();
}

class _BarSettingsPanelState extends ConsumerState<BarSettingsPanel> {
  static const List<(String, IconData, Color)> _pages =
      <(String, IconData, Color)>[
        ('Appearance', BarIcons.paintbrushFill, macBlue),
        ('Layout', BarIcons.rectangle3, Color(0xff30a46c)),
        ('Menu Bar Items', BarIcons.appBadgeFill, macOrange),
        ('Dynamic Island', BarIcons.capsuleFill, macPurple),
        ('Workspaces', BarIcons.squareGrid, Color(0xff32ade6)),
      ];

  int get _page => widget.pageIndex.clamp(0, _pages.length - 1);

  final TextEditingController _trayFilterCtrl = TextEditingController();
  String _trayFilter = '';
  bool _glassTuningExpanded = false;
  bool _glassSurfaceTuningExpanded = false;
  KitTier _selectedGlassTier = KitTier.menu;

  void _changed() {
    if (mounted) setState(() {});
  }

  void _restoreBarDefaults() {
    kitSaturate.value = true;
    kitGlassRefraction.value = 1.0;
    kitGlassRim.value = 1.0;
    kitGlassBlur.value = 1.0;
    kitGlassSurfaces.clearAll();
    kitModules.loadJson(const <Object>[], persist: true);
    setIslandHomeActions(const <String>[]);
    ref
        .read(barSettingsProvider.notifier)
        .save((s) => BarSettings(recentsClearedAt: s.recentsClearedAt));
  }

  @override
  void initState() {
    super.initState();
    trayNames.addListener(_changed);
    trayUsage.addListener(_changed);
    kitShellScale.addListener(_changed);
    kitSurfaceMode.addListener(_changed);
    kitSaturate.addListener(_changed);
    kitGlassPreset.addListener(_changed);
    kitGlassFrost.addListener(_changed);
    kitGlassFollowSystem.addListener(_changed);
    kitGlassOpacity.addListener(_changed);
    kitGlassRefraction.addListener(_changed);
    kitGlassRim.addListener(_changed);
    kitGlassBlur.addListener(_changed);
    kitDockGlassRefraction.addListener(_changed);
    kitGlassSurfaces.addListener(_changed);
    kitGlassTint.addListener(_changed);
    kitGlassBatterySaver.addListener(_changed);
    kitSpeed.addListener(_changed);
    kitPanelStyle.addListener(_changed);
    kitWidgetStyle.addListener(_changed);
    shellSurfaceRuntime.barModeState.addListener(_changed);
    shellSurfaceRuntime.dockRuntime().addListener(_changed);
    shellSurfaceRuntime.trayState().addListener(_changed);
    kitDockEnabled.addListener(_changed);
  }

  @override
  void dispose() {
    _trayFilterCtrl.dispose();
    trayNames.removeListener(_changed);
    trayUsage.removeListener(_changed);
    kitShellScale.removeListener(_changed);
    kitSurfaceMode.removeListener(_changed);
    kitSaturate.removeListener(_changed);
    kitGlassPreset.removeListener(_changed);
    kitGlassFrost.removeListener(_changed);
    kitGlassFollowSystem.removeListener(_changed);
    kitGlassOpacity.removeListener(_changed);
    kitGlassRefraction.removeListener(_changed);
    kitGlassRim.removeListener(_changed);
    kitGlassBlur.removeListener(_changed);
    kitDockGlassRefraction.removeListener(_changed);
    kitGlassSurfaces.removeListener(_changed);
    kitGlassTint.removeListener(_changed);
    kitGlassBatterySaver.removeListener(_changed);
    kitSpeed.removeListener(_changed);
    kitPanelStyle.removeListener(_changed);
    kitWidgetStyle.removeListener(_changed);
    shellSurfaceRuntime.barModeState.removeListener(_changed);
    shellSurfaceRuntime.dockRuntime().removeListener(_changed);
    shellSurfaceRuntime.trayState().removeListener(_changed);
    kitDockEnabled.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    void save(BarSettings Function(BarSettings) change) =>
        ref.read(barSettingsProvider.notifier).save(change);

    final body = switch (_page) {
      0 => _appearance(context, settings, save),
      1 => <Widget>[_LayoutPage(settings: settings, save: save)],
      2 => _itemsAndClock(context, settings, save),
      3 => _island(context, settings, save),
      _ => _workspaces(context, settings, save),
    };

    return KitSettingsScrollView(children: body);
  }

  List<Widget> _appearance(BuildContext context, BarSettings s, _Save save) {
    final theme = context.shellTheme;
    final activeStyle = KitStyle.of(context);
    final currentPreset = ShellPreset.byId(kitPreset.value);
    final looks = <KitStyle>[...KitStyle.builtins, ...KitStyle.user];
    final sysOff = theme.transparencyMode == ShellTransparencyMode.off;

    return <Widget>[
      ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          kitPreset,
          kitPresets,
          kitStyle,
        ]),
        builder: (context, _) => _PresetShelf(settings: s),
      ),
      KitSettingsSection(
        title: context.tr('Look only'),
        resetLabel: context.tr('Edit Look…'),
        onReset: () => openKitSettingsPage('bar.look'),
        note: context.tr(
          'A look changes colours, glass, corners, type and motion and leaves the layout where it is. The preset above chose “{}”.',
          kitTr(context, KitStyle.byId(currentPreset.look).label),
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final style in looks)
                  _LookCard(
                    look: style,
                    label: style.custom
                        ? style.label
                        : kitTr(context, style.label),
                    selected: style.id == activeStyle.id,
                    onTap: () => kitStyle.choose(style),
                  ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Surface & Motion'),
        children: <Widget>[
          KitSettingsSegmentedRow<double>(
            label: context.tr('Motion speed'),
            value: kitSpeed.value,
            onReset: kitSpeed.value != 1 ? () => kitSpeed.value = 1 : null,
            options: const <KitSegmentOption<double>>[
              KitSegmentOption<double>(value: 0.5, label: '0.5×'),
              KitSegmentOption<double>(value: 0.75, label: '0.75×'),
              KitSegmentOption<double>(value: 1, label: '1×'),
              KitSegmentOption<double>(value: 1.5, label: '1.5×'),
              KitSegmentOption<double>(value: 2, label: '2×'),
            ],
            onChanged: (speed) => kitSpeed.value = speed,
          ),
          KitSettingsSegmentedRow<KitSurfaceMode>(
            label: context.tr('Surface material'),
            note: sysOff
                ? context.tr(
                    'Denial system transparency is off, so all surfaces stay solid.',
                  )
                : context.tr(
                    'Follow System mirrors Denial; Liquid Glass reads Denial refraction, thickness & quality live. Turning off Denial transparency always falls back to Solid.',
                  ),
            enabled: !sysOff,
            value: activeStyle.surfaceMode,
            onReset: kitSurfaceMode.value != null
                ? () => kitSurfaceMode.value = null
                : null,
            options: <KitSegmentOption<KitSurfaceMode>>[
              KitSegmentOption<KitSurfaceMode>(
                value: KitSurfaceMode.system,
                label: context.tr('Follow system'),
              ),
              KitSegmentOption<KitSurfaceMode>(
                value: KitSurfaceMode.liquidGlass,
                label: context.tr('Liquid Glass'),
              ),
              KitSegmentOption<KitSurfaceMode>(
                value: KitSurfaceMode.glass,
                label: context.tr('Glass'),
              ),
              KitSegmentOption<KitSurfaceMode>(
                value: KitSurfaceMode.blur,
                label: context.tr('Blur'),
              ),
              KitSegmentOption<KitSurfaceMode>(
                value: KitSurfaceMode.solid,
                label: context.tr('Solid'),
              ),
            ],
            onChanged: (mode) => kitSurfaceMode.value = mode,
          ),
          if (!sysOff &&
              activeStyle.surfaceMode == KitSurfaceMode.liquidGlass) ...<Widget>[
            _LiquidGlassPreviewCard(
              frost: kitGlassFrost.value,
              useSystemGlass: activeStyle.usesSystemGlass,
            ),
            if (activeStyle.archetype == KitShellArchetype.denial)
              KitSettingsRow(
                label: context.tr('Liquid Glass'),
                note: context.tr(
                  'Denial look follows Denial system glass settings directly.',
                ),
                trailing: Text(
                  context.tr('Follow system'),
                  style: KitSettingsType.note(context),
                ),
              )
            else ...<Widget>[
              KitSettingsSlider(
                label: context.tr('Liquid Glass'),
                value: kitGlassFrost.value,
                min: 0.0,
                max: 1.0,
                step: 0.0,
                minLabel: context.tr('Clear glass'),
                maxLabel: context.tr('Tinted'),
                enabled: !kitGlassFollowSystem.value,
                commitOnRelease: false,
                text: (v) {
                  final pct = (v * 100).round();
                  if (pct <= 2) return '${context.tr('Clear glass')} (0%)';
                  if (pct >= 98) return '${context.tr('Tinted')} (100%)';
                  return '$pct%';
                },
                resetLabel: context.tr('Reset'),
                onReset:
                    !kitGlassFollowSystem.value &&
                        (kitGlassFrost.value -
                                    KitGlassFrostNotifier.defaultValue)
                                .abs() >
                            0.01
                    ? () => kitGlassFrost.value =
                        KitGlassFrostNotifier.defaultValue
                    : null,
                onChanged: (v) => kitGlassFrost.value = v,
              ),
              KitSettingsToggle(
                label: context.tr('Follow system glass'),
                note: context.tr(
                  'Only affects plugin panels. Turn on to match Denial system glass settings.',
                ),
                value: kitGlassFollowSystem.value,
                onReset: kitGlassFollowSystem.value
                    ? () => kitGlassFollowSystem.value = false
                    : null,
                onChanged: (v) => kitGlassFollowSystem.value = v,
              ),
              if (!kitGlassFollowSystem.value) ...<Widget>[
                KitSettingsActionRow(
                  icon: Icons.tune,
                  label: context.tr('Fine-tune glass optics'),
                  note: context.tr(
                    'Adjust edge refraction, specular rim highlights, and backdrop blur independently.',
                  ),
                  trailingText:
                      (kitGlassRefraction.value - 1.0).abs() > 0.01 ||
                          (kitGlassRim.value - 1.0).abs() > 0.01 ||
                          (kitGlassBlur.value - 1.0).abs() > 0.01
                      ? context.tr('Customized')
                      : context.tr('Default'),
                  onTap: () => setState(
                    () => _glassTuningExpanded = !_glassTuningExpanded,
                  ),
                ),
                if (_glassTuningExpanded) ...<Widget>[
                  KitSettingsSlider(
                    label: context.tr('Edge refraction'),
                    value: kitGlassRefraction.value,
                    min: 0.0,
                    max: 1.5,
                    step: 0.0,
                    commitOnRelease: false,
                    text: (v) => '${(v * 100).round()}%',
                    resetLabel: context.tr('Reset'),
                    onReset: (kitGlassRefraction.value - 1.0).abs() > 0.01
                        ? () => kitGlassRefraction.value = 1.0
                        : null,
                    onChanged: (v) => kitGlassRefraction.value = v,
                  ),
                  KitSettingsSlider(
                    label: context.tr('Rim highlight'),
                    value: kitGlassRim.value,
                    min: 0.0,
                    max: 1.5,
                    step: 0.0,
                    commitOnRelease: false,
                    text: (v) => '${(v * 100).round()}%',
                    resetLabel: context.tr('Reset'),
                    onReset: (kitGlassRim.value - 1.0).abs() > 0.01
                        ? () => kitGlassRim.value = 1.0
                        : null,
                    onChanged: (v) => kitGlassRim.value = v,
                  ),
                  KitSettingsSlider(
                    label: context.tr('Blur strength'),
                    value: kitGlassBlur.value,
                    min: 0.5,
                    max: 1.5,
                    step: 0.0,
                    commitOnRelease: false,
                    text: (v) => '${(v * 100).round()}%',
                    resetLabel: context.tr('Reset'),
                    onReset: (kitGlassBlur.value - 1.0).abs() > 0.01
                        ? () => kitGlassBlur.value = 1.0
                        : null,
                    onChanged: (v) => kitGlassBlur.value = v,
                  ),
                ],
                KitSettingsActionRow(
                  icon: Icons.layers_outlined,
                  label: context.tr('Per-surface glass'),
                  note: context.tr(
                    'Tune Dock, menus, popovers, and cards independently like macOS.',
                  ),
                  trailingText: kitGlassSurfaces.hasAnyOverrides
                      ? context.tr('Customized')
                      : context.tr('Default'),
                  onTap: () => setState(
                    () => _glassSurfaceTuningExpanded =
                        !_glassSurfaceTuningExpanded,
                  ),
                ),
                if (_glassSurfaceTuningExpanded) ...<Widget>[
                  Builder(
                    builder: (context) {
                      final tier = _selectedGlassTier;
                      final ov = kitGlassSurfaces.of(tier);
                      final effFrost = ov.frost;
                      final effRefr = ov.refraction ??
                          (tier == KitTier.dock
                              ? kitDockGlassRefraction.value
                              : null);
                      final effRim = ov.rim;
                      final effBlur = ov.blur;
                      final tierNote = switch (tier) {
                        KitTier.dock => context.tr(
                          'Dock capsule: clear thin-slab glass with low blur by default.',
                        ),
                        KitTier.menu => context.tr(
                          'Dock & menu bar menus: frosted regular glass with minimal corner refraction.',
                        ),
                        KitTier.popover => context.tr(
                          'Wi-Fi, Control Center & HUD: sculptural interactive Liquid Glass.',
                        ),
                        KitTier.card => context.tr(
                          'Desktop widgets, notification cards & glass bar backdrop.',
                        ),
                      };
                      final tierCustomized =
                          ov.hasOverrides ||
                          (tier == KitTier.dock &&
                              kitDockGlassRefraction.value != null);
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          KitSettingsSegmentedRow<KitTier>(
                            label: context.tr('Target surface'),
                            note: tierNote,
                            value: tier,
                            onReset: tierCustomized
                                ? () => kitGlassSurfaces.clearTier(tier)
                                : null,
                            options: <KitSegmentOption<KitTier>>[
                              KitSegmentOption<KitTier>(
                                value: KitTier.dock,
                                label: context.tr('Dock'),
                              ),
                              KitSegmentOption<KitTier>(
                                value: KitTier.menu,
                                label: context.tr('Menus'),
                              ),
                              KitSegmentOption<KitTier>(
                                value: KitTier.popover,
                                label: context.tr('Popovers'),
                              ),
                              KitSegmentOption<KitTier>(
                                value: KitTier.card,
                                label: context.tr('Cards'),
                              ),
                            ],
                            onChanged: (next) =>
                                setState(() => _selectedGlassTier = next),
                          ),
                          KitSettingsSlider(
                            label: context.tr('Frost level'),
                            value: effFrost ?? kitGlassFrost.value,
                            min: 0.0,
                            max: 1.0,
                            step: 0.0,
                            minLabel: context.tr('Clear glass'),
                            maxLabel: context.tr('Tinted'),
                            commitOnRelease: false,
                            text: (v) => effFrost == null
                                ? context.tr('Follow global')
                                : '${(v * 100).round()}%',
                            resetLabel: context.tr('Follow global'),
                            onReset: effFrost != null
                                ? () => kitGlassSurfaces.updateTier(
                                    tier,
                                    (cur) => cur.copyWith(frost: () => null),
                                  )
                                : null,
                            onChanged: (v) => kitGlassSurfaces.updateTier(
                              tier,
                              (cur) => cur.copyWith(frost: () => v),
                            ),
                          ),
                          KitSettingsSlider(
                            label: context.tr('Edge refraction'),
                            value: effRefr ?? kitGlassRefraction.value,
                            min: 0.0,
                            max: 1.5,
                            step: 0.0,
                            commitOnRelease: false,
                            text: (v) => effRefr == null
                                ? context.tr('Follow global')
                                : '${(v * 100).round()}%',
                            resetLabel: context.tr('Follow global'),
                            onReset: effRefr != null
                                ? () => kitGlassSurfaces.updateTier(
                                    tier,
                                    (cur) =>
                                        cur.copyWith(refraction: () => null),
                                  )
                                : null,
                            onChanged: (v) => kitGlassSurfaces.updateTier(
                              tier,
                              (cur) => cur.copyWith(refraction: () => v),
                            ),
                          ),
                          KitSettingsSlider(
                            label: context.tr('Rim highlight'),
                            value: effRim ?? kitGlassRim.value,
                            min: 0.0,
                            max: 1.5,
                            step: 0.0,
                            commitOnRelease: false,
                            text: (v) => effRim == null
                                ? context.tr('Follow global')
                                : '${(v * 100).round()}%',
                            resetLabel: context.tr('Follow global'),
                            onReset: effRim != null
                                ? () => kitGlassSurfaces.updateTier(
                                    tier,
                                    (cur) => cur.copyWith(rim: () => null),
                                  )
                                : null,
                            onChanged: (v) => kitGlassSurfaces.updateTier(
                              tier,
                              (cur) => cur.copyWith(rim: () => v),
                            ),
                          ),
                          KitSettingsSlider(
                            label: context.tr('Blur strength'),
                            value: effBlur ?? kitGlassBlur.value,
                            min: 0.5,
                            max: 1.5,
                            step: 0.0,
                            commitOnRelease: false,
                            text: (v) => effBlur == null
                                ? context.tr('Follow global')
                                : '${(v * 100).round()}%',
                            resetLabel: context.tr('Follow global'),
                            onReset: effBlur != null
                                ? () => kitGlassSurfaces.updateTier(
                                    tier,
                                    (cur) => cur.copyWith(blur: () => null),
                                  )
                                : null,
                            onChanged: (v) => kitGlassSurfaces.updateTier(
                              tier,
                              (cur) => cur.copyWith(blur: () => v),
                            ),
                          ),
                          if (kitGlassSurfaces.hasAnyOverrides)
                            KitSettingsRow(
                              label: context.tr('All surface overrides'),
                              trailing: KitSettingsButton(
                                label: context.tr('Reset all surfaces'),
                                onTap: () => kitGlassSurfaces.clearAll(),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ],
            KitSettingsToggle(
              label: context.tr('Accent-tinted glass'),
              note: context.tr(
                'Neutral clear glass matches macOS 26/27; enable to wash glass panels with the active accent colour.',
              ),
              value: kitGlassTint.value,
              onReset: kitGlassTint.value
                  ? () => kitGlassTint.value = false
                  : null,
              onChanged: (v) => kitGlassTint.value = v,
            ),
          ],
          if (!sysOff &&
              (kitSurfaceMode.value ?? activeStyle.look.effectiveSurfaceMode) ==
                  KitSurfaceMode.liquidGlass)
            KitSettingsToggle(
              label: context.tr('Low-battery glass saver'),
              note: context.tr(
                'Automatically switches Liquid Glass to lighter grouped blur at or below 25% battery while discharging.',
              ),
              value: kitGlassBatterySaver.value,
              onReset: kitGlassBatterySaver.value
                  ? () => kitGlassBatterySaver.value = false
                  : null,
              onChanged: (v) => kitGlassBatterySaver.value = v,
            ),
          KitSettingsToggle(
            label: context.tr('Backdrop saturation'),
            note: context.tr(
              'Boosts wallpaper colours behind frosted glass surfaces.',
            ),
            enabled: !sysOff,
            value: kitSaturate.value,
            onReset: !kitSaturate.value ? () => kitSaturate.value = true : null,
            onChanged: (v) => kitSaturate.value = v,
          ),
          KitSettingsSegmentedRow<KitPanelStyle>(
            label: context.tr('Control Center style'),
            note: context.tr(
              'Floating draws independent glass modules like macOS 26; Framed, Anchored and Attached match classic desktop shells.',
            ),
            value: activeStyle.panelStyle,
            onReset: kitPanelStyle.value != null
                ? () => kitPanelStyle.value = null
                : null,
            options: <KitSegmentOption<KitPanelStyle>>[
              KitSegmentOption<KitPanelStyle>(
                value: KitPanelStyle.floating,
                label: context.tr('Floating'),
              ),
              KitSegmentOption<KitPanelStyle>(
                value: KitPanelStyle.framed,
                label: context.tr('Framed'),
              ),
              KitSegmentOption<KitPanelStyle>(
                value: KitPanelStyle.anchored,
                label: context.tr('Anchored'),
              ),
              KitSegmentOption<KitPanelStyle>(
                value: KitPanelStyle.attached,
                label: context.tr('Attached'),
              ),
            ],
            onChanged: (p) => kitPanelStyle.value = p,
          ),
          KitSettingsSegmentedRow<KitWidgetStyle?>(
            label: context.tr('Widget cards'),
            note: context.tr(
              'Auto follows the active look (e.g. Color cards for macOS, Glass for Denial).',
            ),
            value: kitWidgetStyle.value,
            onReset: kitWidgetStyle.value != null
                ? () => kitWidgetStyle.value = null
                : null,
            options: <KitSegmentOption<KitWidgetStyle?>>[
              KitSegmentOption<KitWidgetStyle?>(
                value: null,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<KitWidgetStyle?>(
                value: KitWidgetStyle.glass,
                label: context.tr('Glass'),
              ),
              KitSegmentOption<KitWidgetStyle?>(
                value: KitWidgetStyle.color,
                label: context.tr('Color'),
              ),
            ],
            onChanged: (w) => kitWidgetStyle.value = w,
          ),
          Builder(
            builder: (context) {
              final layout = ref.watch(displayLayoutProvider);
              final mainId = layout?.mainOutput?.monitorId;
              final hostScale = mainId == null
                  ? 1.0
                  : layout!.shellScaleOf(mainId);
              final hostPct = (hostScale * 100).round();
              final override = kitShellScale.value;
              final effective = resolveKitScale(hostScale, override);
              final note = override == null
                  ? context.tr('System {}% (follow system)', hostPct)
                  : context.tr(
                      'System {}',
                      '$hostPct% × ${(override / hostScale * 100).round()}% → ${(effective * 100).round()}%',
                    );
              return KitSettingsSegmentedRow<double?>(
                label: context.tr('Shell scale'),
                note: note,
                value: override,
                onReset: override != null
                    ? () => kitShellScale.value = null
                    : null,
                options: <KitSegmentOption<double?>>[
                  KitSegmentOption<double?>(
                    value: null,
                    label: context.tr('Follow system'),
                  ),
                  const KitSegmentOption<double?>(value: 0.85, label: '85%'),
                  const KitSegmentOption<double?>(value: 1.0, label: '100%'),
                  const KitSegmentOption<double?>(value: 1.10, label: '110%'),
                  const KitSegmentOption<double?>(value: 1.25, label: '125%'),
                ],
                onChanged: (scale) => kitShellScale.value = scale,
              );
            },
          ),
          if (kitShellScale.value != null)
            KitSettingsSlider(
              label: context.tr('Custom shell scale'),
              value: kitShellScale.value!,
              min: 0.75,
              max: 1.50,
              step: 0.05,
              text: (v) => '${(v * 100).round()}%',
              resetLabel: context.tr('Reset'),
              onReset: () => kitShellScale.value = null,
              onChanged: (v) => kitShellScale.value = v,
            ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Shell Surfaces'),
        note: context.tr(
          'With the bar hidden or reduced to its island, a Dock that always shows keeps its edge free of windows. Presets set their recommended Dock default, and you can override it anytime.',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<KitBarMode>(
            label: context.tr('Top bar'),
            value: shellSurfaceRuntime.barMode,
            options: <KitSegmentOption<KitBarMode>>[
              KitSegmentOption<KitBarMode>(
                value: KitBarMode.shown,
                label: context.tr('Shown'),
              ),
              KitSegmentOption<KitBarMode>(
                value: KitBarMode.islandOnly,
                label: context.tr('Island only'),
              ),
              KitSegmentOption<KitBarMode>(
                value: KitBarMode.hidden,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: shellSurfaceRuntime.setBarMode,
          ),
          KitSettingsToggle(
            label: context.tr('Show the Dock'),
            value: kitDockEnabled.value,
            onChanged: (v) => kitDockEnabled.value = v,
          ),
        ],
      ),
      const KitEventHooksEditor(),
      KitSettingsSection(
        title: context.tr('Reset'),
        note: context.tr(
          'Menu Bar Defaults resets top bar layout and items; Shell Overrides clears surface material, panel style, glass sliders, speed and custom scale.',
        ),
        children: <Widget>[
          KitSettingsRow(
            label: context.tr('Restore defaults'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Reset Shell Overrides'),
                  onTap: () {
                    kitSurfaceMode.value = null;
                    kitPanelStyle.value = null;
                    kitWidgetStyle.value = null;
                    kitSaturate.value = true;
                    kitGlassPreset.value = KitGlassPreset.system;
                    kitGlassFrost.value = KitGlassFrostNotifier.defaultValue;
                    kitGlassFollowSystem.value = false;
                    kitGlassOpacity.value = 0.42;
                    kitGlassRefraction.value = 1.0;
                    kitGlassRim.value = 1.0;
                    kitGlassBlur.value = 1.0;
                    kitGlassSurfaces.clearAll();
                    kitGlassTint.value = false;
                    kitGlassBatterySaver.value = false;
                    kitSpeed.value = 1.0;
                    kitShellScale.value = null;
                  },
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: context.tr('Restore Bar Defaults'),
                  danger: true,
                  onTap: _restoreBarDefaults,
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  static const Map<String, (String, IconData)> _statusItems =
      <String, (String, IconData)>{
        'tray': ('System tray', BarIcons.squareGrid),
        'wifi': ('Wi-Fi', BarIcons.wifi),
        'bluetooth': ('Bluetooth', BarIcons.bluetooth),
        'volume': ('Sound', BarIcons.speaker3Fill),
        'battery': ('Battery', BarIcons.batteryFull),
        'keyboard': ('Keyboard layout', BarIcons.globe),
        'search': ('Search', BarIcons.search),
        'clipboard': ('Clipboard History', BarIcons.clipboard),
        'notifications': ('Notifications', BarIcons.bellFill),
        'controlcenter': ('Control Centre', BarIcons.sliderHorizontal3),
        'settings': ('Menu Bar Settings', BarIcons.gear),
      };

  void _refreshState(VoidCallback fn) => setState(fn);
}
